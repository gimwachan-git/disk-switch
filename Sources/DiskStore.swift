import AppKit
import DiskArbitration

struct Volume: Identifiable, Equatable {
    let id: String  // BSD name, e.g. "disk8s1"
    /// Stays the same across restarts, unlike the BSD name.
    let uuid: String?
    var name: String
    var mountPath: String?
    var size: Int64
    /// Used share of the volume, 0...1.
    var used: Double?
    var isMounted: Bool { mountPath != nil }
}

/// External volumes, kept in step with macOS through Disk Arbitration events
/// (the same source Finder uses), so there is no polling.
final class DiskStore: ObservableObject {
    /// The running app's store, for the switches in Control Center.
    static weak var app: DiskStore?

    @Published private(set) var volumes: [Volume] = [] { didSet { noteControlChanges(since: oldValue) } }
    @Published private(set) var busy: Set<String> = [] { didSet { reloadControlsIfNeeded() } }
    @Published private(set) var errors: [String: String] = [:]
    /// Mount path -> whether Finder lets it be ejected.
    @Published private(set) var ejectable: [String: Bool] = [:]
    @Published private(set) var finderNotAllowed = false
    private var isAskingFinder = false
    /// Nil for terminal checks: they must not change what the app remembers.
    private let memory: SwitchMemory?
    /// Volumes to disconnect again after a restart, once Finder has said that they can be.
    private var toDisconnect: Set<String> = []
    /// For checks: lists disk images instead of external disks.
    private let diskImages: Bool
    /// False in the Control Center extension, which may only read.
    let asksFinder: Bool

    /// Asks Control Center to read its switches again.
    var reloadControls: (() -> Void)?
    private var controlsAreOutdated = false
    /// Being switched in Control Center, which reads that switch again by itself.
    private var switchedByControl: Set<String> = []

    private let session = DASessionCreate(kCFAllocatorDefault)!
    private static let efiPartition = "C12A7328-F81F-11D2-BA4B-00A0C93EC93B"

    init(memory: SwitchMemory? = nil, diskImages: Bool = false, asksFinder: Bool = true) {
        (self.memory, self.diskImages, self.asksFinder) = (memory, diskImages, asksFinder)
        let me = Unmanaged.passUnretained(self).toOpaque()
        DARegisterDiskAppearedCallback(session, nil, { disk, ctx in
            DiskStore.from(ctx).update(disk)
        }, me)
        DARegisterDiskDescriptionChangedCallback(session, nil, nil, { disk, _, ctx in
            DiskStore.from(ctx).update(disk)
        }, me)
        DARegisterDiskDisappearedCallback(session, nil, { disk, ctx in
            DiskStore.from(ctx).disappeared(disk)
        }, me)
        DASessionSetDispatchQueue(session, .main)
    }

    deinit { DASessionSetDispatchQueue(session, nil) }

    private static func from(_ ctx: UnsafeMutableRawPointer?) -> DiskStore {
        Unmanaged<DiskStore>.fromOpaque(ctx!).takeUnretainedValue()
    }

    private static func bsdName(_ disk: DADisk) -> String? {
        DADiskGetBSDName(disk).map { String(cString: $0) }
    }

    // MARK: - State

    private func update(_ disk: DADisk) {
        guard let id = Self.bsdName(disk) else { return }
        guard let volume = Self.volume(id: id, disk: disk, diskImages: diskImages) else { return remove(disk) }
        let mountChanged = volumes.first(where: { $0.id == id })?.mountPath != volume.mountPath
        if mountChanged { errors[id] = nil }
        // Publish once: a row that is removed and re-added flickers.
        let others = volumes.filter { $0.id != id }
        volumes = (others + [volume])
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if mountChanged, let path = volume.mountPath {
            ejectable[path] = nil
            if let uuid = volume.uuid, let memory {
                if memory.wasOffBeforeRestart(uuid) { toDisconnect.insert(id) }
                memory.forget(uuid)
            }
            askFinder()
        }
    }

    /// A disk that is plugged in again is there to be used, so macOS may mount it.
    private func disappeared(_ disk: DADisk) {
        if let volume = volumes.first(where: { $0.id == Self.bsdName(disk) }), let uuid = volume.uuid {
            memory?.forget(uuid)
        }
        remove(disk)
    }

    private func remove(_ disk: DADisk) {
        guard let id = Self.bsdName(disk) else { return }
        volumes.removeAll { $0.id == id }
        busy.remove(id)
        toDisconnect.remove(id)
        errors[id] = nil
    }

    /// Nil for anything that is not a user volume on a physical external disk.
    private static func volume(id: String, disk: DADisk, diskImages: Bool) -> Volume? {
        guard let info = DADiskCopyDescription(disk) as? [CFString: Any] else { return nil }
        let isDiskImage = info[kDADiskDescriptionDeviceProtocolKey] as? String == "Virtual Interface"
        guard isDiskImage == diskImages,
            diskImages || info[kDADiskDescriptionDeviceInternalKey] as? Bool == false,
            info[kDADiskDescriptionVolumeMountableKey] as? Bool == true,
            info[kDADiskDescriptionMediaContentKey] as? String != efiPartition
        else { return nil }
        let path = (info[kDADiskDescriptionVolumePathKey] as? URL)?.path
        return Volume(
            id: id,
            uuid: info[kDADiskDescriptionVolumeUUIDKey].map { CFUUIDCreateString(nil, ($0 as! CFUUID)) as String },
            name: info[kDADiskDescriptionVolumeNameKey] as? String ?? id,
            mountPath: path,
            size: (info[kDADiskDescriptionMediaSizeKey] as? NSNumber)?.int64Value ?? 0,
            used: path.flatMap(usedShare))
    }

    private static func usedShare(_ path: String) -> Double? {
        let values = try? URL(fileURLWithPath: path)
            .resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeTotalCapacityKey])
        guard let free = values?.volumeAvailableCapacity, let total = values?.volumeTotalCapacity,
              total > 0 else { return nil }
        return 1 - Double(free) / Double(total)
    }

    /// Disk Arbitration does not report changes in used space.
    func refreshUsage() {
        volumes = volumes.map { volume in
            var volume = volume
            volume.used = volume.mountPath.flatMap(Self.usedShare)
            return volume
        }
    }

    /// Finder's answer; nil until Finder has given one.
    func canDisconnect(_ volume: Volume) -> Bool? {
        volume.mountPath.flatMap { ejectable[$0] }
    }

    /// Finder learns about a new volume about a second after Disk Arbitration
    /// does, so ask again until it knows every mounted one.
    func askFinder(attempts: Int = 20) {
        guard asksFinder, !isAskingFinder else { return }
        isAskingFinder = true
        Finder.ejectableDisks { [self] result in
            isAskingFinder = false
            switch result {
            case .success(let disks): (ejectable, finderNotAllowed) = (disks, false)
            case .failure(let failure): finderNotAllowed = failure == .notAllowed
            }
            disconnectAgain()
            let isWaiting = volumes.contains { $0.isMounted && canDisconnect($0) == nil }
            guard isWaiting, !finderNotAllowed, attempts > 1 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.askFinder(attempts: attempts - 1) }
        }
    }

    private func disconnectAgain() {
        for volume in volumes where toDisconnect.contains(volume.id) {
            guard let canDisconnect = canDisconnect(volume) else { continue }
            toDisconnect.remove(volume.id)
            if canDisconnect { setMounted(volume, false) }
        }
    }

    private func noteControlChanges(since old: [Volume]) {
        func shown(_ volumes: [Volume]) -> Set<[String]> {
            Set(volumes.filter { !switchedByControl.contains($0.id) }.map { [$0.id, $0.name, $0.mountPath ?? ""] })
        }
        if shown(old) != shown(volumes) { controlsAreOutdated = true }
        reloadControlsIfNeeded()
    }

    /// Not while a disk is being switched: its switch would read the old state and jump back.
    private func reloadControlsIfNeeded() {
        guard controlsAreOutdated, busy.isEmpty else { return }
        controlsAreOutdated = false
        reloadControls?()
    }

    // MARK: - Actions

    private final class Request {
        let store: DiskStore
        let id: String
        let mounting: Bool
        init(_ store: DiskStore, _ id: String, _ mounting: Bool) {
            (self.store, self.id, self.mounting) = (store, id, mounting)
        }
    }

    /// Mounts or unmounts; never forced, so a volume in use stays connected.
    func setMounted(_ volume: Volume, _ mount: Bool) {
        guard mount || canDisconnect(volume) == true else {
            errors[volume.id] = String(localized: "Finder does not let you eject this disk")
            return
        }
        guard !busy.contains(volume.id),
            let disk = DADiskCreateFromBSDName(kCFAllocatorDefault, session, volume.id)
        else { return }
        busy.insert(volume.id)
        toDisconnect.remove(volume.id)
        if mount, let uuid = volume.uuid { memory?.forget(uuid) }
        errors[volume.id] = nil
        let ctx = Unmanaged.passRetained(Request(self, volume.id, mount)).toOpaque()
        let done: DADiskMountCallback = { _, dissenter, ctx in
            let request = Unmanaged<Request>.fromOpaque(ctx!).takeRetainedValue()
            request.store.finish(request.id, mounting: request.mounting, dissenter)
        }
        if mount {
            DADiskMount(disk, nil, DADiskMountOptions(kDADiskMountOptionDefault), done, ctx)
        } else {
            DADiskUnmount(disk, DADiskUnmountOptions(kDADiskUnmountOptionDefault), done, ctx)
        }
    }

    /// For Control Center: switches and waits. Returns what went wrong.
    @MainActor func switchDisk(uuid: String, on: Bool) async -> String? {
        await waitUntilKnown()
        guard let volume = volumes.first(where: { $0.uuid == uuid }) else { return String(localized: "Not plugged in") }
        // Pressed again while the disk is still switching: that press starts nothing and only waits.
        // Control Center reads the switch as soon as this returns, and would find the old position.
        if busy.contains(volume.id) {
            while busy.contains(volume.id) { try? await Task.sleep(for: .milliseconds(50)) }
            return nil
        }
        guard volume.isMounted != on else { return nil }
        if !on, finderNotAllowed { return String(localized: "Allow DiskSwitch to control Finder…") }
        switchedByControl.insert(volume.id)
        defer { switchedByControl.remove(volume.id) }
        setMounted(volume, on)
        while busy.contains(volume.id) { try? await Task.sleep(for: .milliseconds(50)) }
        return errors[volume.id]
    }

    /// The click may have started the app: the disks and Finder's answers arrive a moment later.
    @MainActor func waitUntilKnown() async {
        for _ in 0..<100 where volumes.isEmpty
            || asksFinder && !finderNotAllowed && volumes.contains(where: { $0.isMounted && canDisconnect($0) == nil }) {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    private func finish(_ id: String, mounting: Bool, _ dissenter: DADissenter?) {
        busy.remove(id)
        if let dissenter {
            errors[id] = Self.message(dissenter, mounting: mounting)
        } else if !mounting, let uuid = volumes.first(where: { $0.id == id })?.uuid {
            memory?.rememberOff(uuid)
        }
    }

    private static func message(_ dissenter: DADissenter, mounting: Bool) -> String {
        let status = DADissenterGetStatus(dissenter)
        // Disk Arbitration reports either its own code or a wrapped errno.
        let busyCodes = [Int32(truncatingIfNeeded: kDAReturnBusy), Int32(0xC000) | EBUSY]
        if busyCodes.contains(status) { return String(localized: "In use by a program, still connected") }
        let code = String(format: "0x%X", UInt32(bitPattern: status))
        return mounting
            ? String(localized: "Could not connect (\(code))")
            : String(localized: "Could not disconnect (\(code))")
    }
}
