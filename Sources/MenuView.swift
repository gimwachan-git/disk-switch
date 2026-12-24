import SwiftUI

struct MenuView: View {
    @ObservedObject var store: DiskStore
    let update: UpdateState
    /// Shows every icon as if the pointer were on it, for snapshots.
    var showsUsage = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.volumes.isEmpty {
                Text("No external disks").foregroundStyle(.secondary).padding(14)
            }
            ForEach(store.volumes) { VolumeRow(store: store, volume: $0, showsUsage: showsUsage) }
            if store.finderNotAllowed {
                Button("Allow DiskSwitch to control Finder…") { openAutomationSettings() }
                    .buttonStyle(.link)
                    .font(.callout)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
            }
            UpdateSection(state: update)
        }
        .padding(.top, 6)
        .padding(.bottom, 3)
        .frame(width: 210)
    }

    private func openAutomationSettings() {
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
        NSWorkspace.shared.open(URL(string: pane)!)
    }
}

private struct VolumeRow: View {
    @ObservedObject var store: DiskStore
    let volume: Volume
    let showsUsage: Bool

    var body: some View {
        HStack(spacing: 9) {
            VolumeIcon(volume: volume, isLocked: isLocked, showsUsage: showsUsage)
            VStack(alignment: .leading, spacing: 1) {
                Text(volume.name).lineLimit(1)
                if let error = store.errors[volume.id] {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { openInFinder() }
            Spacer(minLength: 0)
            control
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
    }

    private var isLocked: Bool { volume.isMounted && store.canDisconnect(volume) == false }

    @ViewBuilder private var control: some View {
        let isWaitingForFinder = volume.isMounted && store.canDisconnect(volume) == nil
        if isLocked {
            Image(systemName: "lock.fill")
                .foregroundStyle(.tertiary)
                .frame(width: 28)
                .help("Finder does not let you eject this disk")
        } else if !(isWaitingForFinder && store.finderNotAllowed) {
            let isLoading = isWaitingForFinder || store.busy.contains(volume.id)
            Toggle(volume.name, isOn: Binding(
                get: { volume.isMounted }, set: { store.setMounted(volume, $0) }))
                .labelsHidden()
                .toggleStyle(CompactSwitchStyle(isLoading: isLoading))
                .allowsHitTesting(!isLoading)
        }
    }

    private func openInFinder() {
        guard let path = volume.mountPath else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }
}

/// Disk icon inside a ring of its used space; the pointer turns the icon into the percentage.
/// Outline: off. Solid: on. Outline with a bolt: cannot be switched.
private struct VolumeIcon: View {
    let volume: Volume
    let isLocked: Bool
    let showsUsage: Bool
    @State private var isHovered = false

    var body: some View {
        ZStack {
            if let used = volume.used {
                Circle().stroke(.quaternary, lineWidth: 3.5).padding(1.75)
                Circle()
                    .trim(from: 0, to: used)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(1.75)
            }
            if let used = volume.used, isHovered || showsUsage {
                Text(used, format: .percent.precision(.fractionLength(0)))
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .padding(.horizontal, 3)
            } else {
                // Image("DiskOn") finds only asset catalogs, not plain files.
                Image(nsImage: NSImage(named: isLocked ? "DiskLocked" : volume.isMounted ? "DiskOn" : "DiskOff") ?? NSImage())
                    .renderingMode(.template)
                    .foregroundStyle(volume.isMounted ? .primary : .tertiary)
            }
        }
        .frame(width: 30, height: 30)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .accessibilityElement()
        .accessibilityLabel(volume.name)
        .accessibilityValue(volume.used?.formatted(.percent.precision(.fractionLength(0))) ?? "")
    }
}

/// Narrower than the smallest system switch, with a round knob (the owner's reference).
/// While loading, the knob stops in the middle and becomes a spinner.
private struct CompactSwitchStyle: ToggleStyle {
    let isLoading: Bool

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule()
                .fill(configuration.isOn && !isLoading ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
                .frame(width: 28, height: 16)
                .overlay(alignment: isLoading ? .center : configuration.isOn ? .trailing : .leading) {
                    ZStack {
                        if isLoading { Spinner() } else { Circle().fill(.white) }
                    }
                    .frame(width: 12, height: 12)
                    .padding(2)
                }
                .animation(.easeOut(duration: 0.15), value: configuration.isOn)
                .animation(.easeOut(duration: 0.15), value: isLoading)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(configuration) }
    }
}

private struct Spinner: View {
    var body: some View {
        TimelineView(.animation) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.8) / 0.8
            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .padding(1)
                .rotationEffect(.degrees(turn * 360))
        }
    }
}
