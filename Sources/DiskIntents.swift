import AppIntents

// What the Control Center switch is about and does. Part of the app and of its extension:
// the extension shows the switch, the app does the work.

/// A disk the user picked for a control. The id keeps the name too, for while it is unplugged.
@available(macOS 27, *)
struct DiskEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Disk"
    static let defaultQuery = DiskQuery()

    let uuid: String
    let name: String
    var id: String { "\(uuid) \(name)" }
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(uuid: String, name: String) { (self.uuid, self.name) = (uuid, name) }

    init?(id: String) {
        let parts = id.split(separator: " ", maxSplits: 1)
        guard parts.count == 2 else { return nil }
        self.init(uuid: String(parts[0]), name: String(parts[1]))
    }
}

@available(macOS 27, *)
struct DiskQuery: EntityQuery {
    // Only the app can ask Finder. While it is not running, macOS seems to ask the extension all the same.
    static var allowedExecutionTargets: IntentExecutionTargets { .main }

    func entities(for ids: [String]) async throws -> [DiskEntity] { ids.compactMap(DiskEntity.init(id:)) }

    /// The disks that the list has a switch for; without the app, all external ones.
    /// Switching asks Finder in any case, so one that must stay connected does.
    @MainActor func suggestedEntities() async throws -> [DiskEntity] {
        let store = DiskStore.app ?? DiskStore(asksFinder: false)
        await store.waitUntilKnown()
        return store.volumes
            .filter { !store.asksFinder || !$0.isMounted || store.canDisconnect($0) == true }
            .compactMap { volume in volume.uuid.map { DiskEntity(uuid: $0, name: volume.name) } }
    }
}

@available(macOS 27, *)
struct ChooseDisk: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Disk"
    @Parameter(title: "Disk") var disk: DiskEntity?
}

@available(macOS 27, *)
struct SwitchDisk: SetValueIntent {
    static let title: LocalizedStringResource = "Connect or disconnect a disk"
    static let isDiscoverable = false
    static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Connected") var value: Bool
    @Parameter(title: "Disk") var disk: DiskEntity

    init() {}
    init(disk: DiskEntity) { self.disk = disk }

    @MainActor func perform() async throws -> some IntentResult {
        // Without the app nothing here can switch a disk: the extension may only read.
        guard let store = DiskStore.app else { throw SwitchError(text: String(localized: "DiskSwitch is not running")) }
        if let error = await store.switchDisk(uuid: disk.uuid, on: value) { throw SwitchError(text: error) }
        return .result()
    }
}

@available(macOS 27, *)
struct SwitchError: Error, CustomLocalizedStringResourceConvertible {
    let text: String
    var localizedStringResource: LocalizedStringResource { "\(text)" }
}
