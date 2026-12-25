import AppIntents
import SwiftUI
import WidgetKit

@main
struct Controls: WidgetBundle {
    var body: some Widget { DiskControl() }
}

/// One switch in Control Center; the user adds it once per disk.
struct DiskControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "disk", provider: DiskProvider()) { disk in
            ControlWidgetToggle(isOn: disk.state == .on, action: SwitchDisk(disk: disk.entity)) {
                Text(disk.entity.name)
            } valueLabel: { isOn in
                Label {
                    disk.state == .unplugged ? Text("Not plugged in") : isOn ? Text("Connected") : Text("Disconnected")
                } icon: {
                    Image((isOn ? "disk.on" : "disk.off") + disk.entity.letterSuffix)
                }
            }
            .disabled(disk.state == .unplugged)
        }
        .displayName("Disk")
        .description("Connects or disconnects an external disk.")
        .promptsForUserConfiguration()
    }
}

extension DiskEntity {
    /// The small size shows only the icon, so that has two letters or digits of the name: the
    /// first of the first two words (Backup 1: B1), or the first two of a single word.
    /// Names without any (Chinese ones, say) get the plain disk.
    var letterSuffix: String {
        let words = name.folding(options: [.diacriticInsensitive, .widthInsensitive, .caseInsensitive], locale: nil)
            .split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        guard let first = words.first else { return "" }
        return "." + (words.count > 1 ? "\(first.prefix(1))\(words[1].prefix(1))" : "\(first.prefix(2))")
    }
}

struct ShownDisk {
    enum State { case on, off, unplugged }
    let entity: DiskEntity
    let state: State
}

struct DiskProvider: AppIntentControlValueProvider {
    private static let noDisk = DiskEntity(uuid: "", name: String(localized: "Choose a disk"))

    func previewValue(configuration: ChooseDisk) -> ShownDisk {
        ShownDisk(entity: configuration.disk ?? Self.noDisk, state: .on)
    }

    @MainActor func currentValue(configuration: ChooseDisk) async throws -> ShownDisk {
        guard let disk = configuration.disk else { return ShownDisk(entity: Self.noDisk, state: .off) }
        // A new store each time: it reads the present state, also right after a change.
        let store = DiskStore(asksFinder: false)
        for _ in 0..<20 {
            if let volume = store.volumes.first(where: { $0.uuid == disk.uuid }) {
                return ShownDisk(entity: DiskEntity(uuid: disk.uuid, name: volume.name), state: volume.isMounted ? .on : .off)
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        return ShownDisk(entity: disk, state: .unplugged)
    }
}
