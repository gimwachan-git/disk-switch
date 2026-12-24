import SwiftUI

struct DiskSwitchApp: App {
    @StateObject private var store = DiskStore()

    var body: some Scene {
        MenuBarExtra("磁盘开关", systemImage: "externaldrive") { MenuView(store: store) }
            .menuBarExtraStyle(.window)
    }
}

if CommandLine.arguments.count > 1 {
    CommandLineTool.run(Array(CommandLine.arguments.dropFirst()))
} else {
    DiskSwitchApp.main()
}
