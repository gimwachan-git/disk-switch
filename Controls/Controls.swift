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
                    Text(LocalizedStringKey(disk.text(isOn: isOn)))
                } icon: {
                    if disk.isSwitching(to: isOn) {
                        // Apple's guidelines for controls: show that an action is still in progress. The bolt
                        // fills from the bottom and starts again; its parts are in the symbol (icon.swift).
                        Image(disk.icon(isOn: isOn)).symbolEffect(.variableColor.cumulative.nonReversing.dimInactiveLayers)
                    } else {
                        Image(disk.icon(isOn: isOn))
                    }
                }
            }
            .disabled(!disk.canSwitch)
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
    enum State { case on, off, unplugged, notChosen }
    /// The disk the user chose for this switch. A new switch has none yet, nor has the one in the gallery.
    let chosen: DiskEntity?
    let state: State

    var entity: DiskEntity { chosen ?? DiskEntity(uuid: "", name: String(localized: "Choose a disk")) }
    /// Nothing to switch while the disk is not plugged in, or while none is chosen.
    var canSwitch: Bool { state == .on || state == .off }
    /// Control Center keeps the look of both positions, made when it last read the switch, and shows the other
    /// one from a press until it has read the switch again. So the other position is the disk still switching
    /// (ADR-0009).
    func isSwitching(to isOn: Bool) -> Bool { canSwitch && isOn != (state == .on) }
    /// A disk still switching is half off and half on, without letters, and its bolt can fill. Otherwise only
    /// a chosen disk gets letters: "Choose a disk" is not a name.
    func icon(isOn: Bool) -> String {
        isSwitching(to: isOn) ? "disk.switching" : (isOn ? "disk.on" : "disk.off") + (chosen?.letterSuffix ?? "")
    }
    /// The English text, which is the key of the translations.
    func text(isOn: Bool) -> String {
        if state == .unplugged { return "Not plugged in" }
        if isSwitching(to: isOn) { return isOn ? "Connecting…" : "Disconnecting…" }
        return isOn ? "Connected" : "Disconnected"
    }
}

struct DiskProvider: AppIntentControlValueProvider {
    func previewValue(configuration: ChooseDisk) -> ShownDisk {
        ShownDisk(chosen: configuration.disk, state: .on)
    }

    @MainActor func currentValue(configuration: ChooseDisk) async throws -> ShownDisk {
        guard let disk = configuration.disk else { return ShownDisk(chosen: nil, state: .notChosen) }
        // A new store each time: it reads the present state, also right after a change.
        let store = DiskStore(asksFinder: false)
        for _ in 0..<20 {
            if let volume = store.volumes.first(where: { $0.uuid == disk.uuid }) {
                return ShownDisk(chosen: DiskEntity(uuid: disk.uuid, name: volume.name), state: volume.isMounted ? .on : .off)
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        return ShownDisk(chosen: disk, state: .unplugged)
    }
}
