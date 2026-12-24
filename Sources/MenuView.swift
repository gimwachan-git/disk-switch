import ServiceManagement
import SwiftUI

struct MenuView: View {
    @ObservedObject var store: DiskStore
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.volumes.isEmpty {
                Text("没有外接磁盘").foregroundStyle(.secondary).padding(14)
            }
            ForEach(store.volumes) { VolumeRow(store: store, volume: $0) }
            if store.finderNotAllowed {
                Button("请允许“磁盘开关”控制访达…") { openAutomationSettings() }
                    .buttonStyle(.link)
                    .font(.callout)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
            }
            Divider().padding(.vertical, 4)
            HStack {
                Toggle("开机启动", isOn: $opensAtLogin)
                    .toggleStyle(.checkbox)
                    .onChange(of: opensAtLogin) { _, on in setOpensAtLogin(on) }
                Spacer()
                Button("退出") { NSApp.terminate(nil) }.buttonStyle(.plain)
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
        }
        .padding(.vertical, 6)
        .frame(width: 270)
        .onAppear { store.askFinder() }
    }

    private func openAutomationSettings() {
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
        NSWorkspace.shared.open(URL(string: pane)!)
    }

    private func setOpensAtLogin(_ on: Bool) {
        guard on != (SMAppService.mainApp.status == .enabled) else { return }
        if on { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}

private struct VolumeRow: View {
    @ObservedObject var store: DiskStore
    let volume: Volume

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: volume.isMounted ? "externaldrive.fill" : "externaldrive")
                .font(.title3)
                .foregroundStyle(volume.isMounted ? .primary : .tertiary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(volume.name).lineLimit(1)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(store.errors[volume.id] == nil ? Color.secondary : .red)
            }
            .contentShape(Rectangle())
            .onTapGesture { openInFinder() }
            Spacer()
            control
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
    }

    @ViewBuilder private var control: some View {
        if volume.isMounted, store.canDisconnect(volume) != true {
            if store.canDisconnect(volume) == false {
                Image(systemName: "lock.fill")
                    .foregroundStyle(.tertiary)
                    .help("访达不允许推出这块盘")
            }
        } else if store.busy.contains(volume.id) {
            ProgressView().controlSize(.small)
        } else {
            Toggle(volume.name, isOn: Binding(
                get: { volume.isMounted }, set: { store.setMounted(volume, $0) }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private var detail: String {
        if let error = store.errors[volume.id] { return error }
        guard volume.isMounted else { return "已断开" }
        guard let free = volume.free else { return "已连接" }
        return "剩余 " + ByteCountFormatter.string(fromByteCount: free, countStyle: .file)
    }

    private func openInFinder() {
        guard let path = volume.mountPath else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }
}
