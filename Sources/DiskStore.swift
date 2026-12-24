import AppKit
import DiskArbitration

struct Volume: Identifiable, Equatable {
    let id: String  // BSD name, e.g. "disk8s1"
    var name: String
    var mountPath: String?
    var size: Int64
    var free: Int64?
    var isMounted: Bool { mountPath != nil }
}

/// External volumes, kept in step with macOS through Disk Arbitration events
/// (the same source Finder uses), so there is no polling.
final class DiskStore: ObservableObject {
    @Published private(set) var volumes: [Volume] = []
    @Published private(set) var busy: Set<String> = []
    @Published private(set) var errors: [String: String] = [:]
    /// Mount path -> whether Finder lets it be ejected.
    @Published private(set) var ejectable: [String: Bool] = [:]
    @Published private(set) var finderNotAllowed = false
    private var isAskingFinder = false

    private let session = DASessionCreate(kCFAllocatorDefault)!
    private static let efiPartition = "C12A7328-F81F-11D2-BA4B-00A0C93EC93B"

    init() {
        let me = Unmanaged.passUnretained(self).toOpaque()
        DARegisterDiskAppearedCallback(session, nil, { disk, ctx in
            DiskStore.from(ctx).update(disk)
        }, me)
        DARegisterDiskDescriptionChangedCallback(session, nil, nil, { disk, _, ctx in
            DiskStore.from(ctx).update(disk)
        }, me)
        DARegisterDiskDisappearedCallback(session, nil, { disk, ctx in
            DiskStore.from(ctx).remove(disk)
        }, me)
        DASessionSetDispatchQueue(session, .main)
    }

    private static func from(_ ctx: UnsafeMutableRawPointer?) -> DiskStore {
        Unmanaged<DiskStore>.fromOpaque(ctx!).takeUnretainedValue()
    }

    private static func bsdName(_ disk: DADisk) -> String? {
        DADiskGetBSDName(disk).map { String(cString: $0) }
    }

    // MARK: - State

    private func update(_ disk: DADisk) {
        guard let id = Self.bsdName(disk) else { return }
        guard let volume = Self.volume(id: id, disk: disk) else { return remove(disk) }
        let mountChanged = volumes.first(where: { $0.id == id })?.mountPath != volume.mountPath
        if mountChanged { errors[id] = nil }
        // Publish once: a row that is removed and re-added flickers.
        let others = volumes.filter { $0.id != id }
        volumes = (others + [volume])
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if mountChanged, let path = volume.mountPath {
            ejectable[path] = nil
            askFinder()
        }
    }

    private func remove(_ disk: DADisk) {
        guard let id = Self.bsdName(disk) else { return }
        volumes.removeAll { $0.id == id }
        busy.remove(id)
        errors[id] = nil
    }

    /// Nil for anything that is not a user volume on a physical external disk.
    private static func volume(id: String, disk: DADisk) -> Volume? {
        guard let info = DADiskCopyDescription(disk) as? [CFString: Any],
            info[kDADiskDescriptionDeviceInternalKey] as? Bool == false,
            info[kDADiskDescriptionVolumeMountableKey] as? Bool == true,
            info[kDADiskDescriptionDeviceProtocolKey] as? String != "Virtual Interface",
            info[kDADiskDescriptionMediaContentKey] as? String != efiPartition
        else { return nil }
        let path = (info[kDADiskDescriptionVolumePathKey] as? URL)?.path
        return Volume(
            id: id,
            name: info[kDADiskDescriptionVolumeNameKey] as? String ?? id,
            mountPath: path,
            size: (info[kDADiskDescriptionMediaSizeKey] as? NSNumber)?.int64Value ?? 0,
            free: path.flatMap(freeSpace))
    }

    private static func freeSpace(_ path: String) -> Int64? {
        let values = try? URL(fileURLWithPath: path)
            .resourceValues(forKeys: [.volumeAvailableCapacityKey])
        return values?.volumeAvailableCapacity.map(Int64.init)
    }

    /// Finder's answer; nil until Finder has given one.
    func canDisconnect(_ volume: Volume) -> Bool? {
        volume.mountPath.flatMap { ejectable[$0] }
    }

    /// Finder learns about a new volume about a second after Disk Arbitration
    /// does, so ask again until it knows every mounted one.
    func askFinder(attempts: Int = 20) {
        guard !isAskingFinder else { return }
        isAskingFinder = true
        Finder.ejectableDisks { [self] result in
            isAskingFinder = false
            switch result {
            case .success(let disks): (ejectable, finderNotAllowed) = (disks, false)
            case .failure(let failure): finderNotAllowed = failure == .notAllowed
            }
            let isWaiting = volumes.contains { $0.isMounted && canDisconnect($0) == nil }
            guard isWaiting, !finderNotAllowed, attempts > 1 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.askFinder(attempts: attempts - 1) }
        }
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
            errors[volume.id] = "访达不允许推出这块盘"
            return
        }
        guard !busy.contains(volume.id),
            let disk = DADiskCreateFromBSDName(kCFAllocatorDefault, session, volume.id)
        else { return }
        busy.insert(volume.id)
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

    private func finish(_ id: String, mounting: Bool, _ dissenter: DADissenter?) {
        busy.remove(id)
        if let dissenter { errors[id] = Self.message(dissenter, mounting: mounting) }
    }

    private static func message(_ dissenter: DADissenter, mounting: Bool) -> String {
        let status = DADissenterGetStatus(dissenter)
        // Disk Arbitration reports either its own code or a wrapped errno.
        let busyCodes = [Int32(truncatingIfNeeded: kDAReturnBusy), Int32(0xC000) | EBUSY]
        if busyCodes.contains(status) { return "有程序正在使用，没有断开" }
        let action = mounting ? "挂载失败" : "断开失败"
        return action + String(format: "（0x%X）", UInt32(bitPattern: status))
    }
}
