import AppKit
import Combine
import SwiftUI

/// Drives the same DiskStore as the menu, for checks from a terminal:
///   --list | --set <name> on|off | --watch <seconds> | --snapshot <file.png>
enum CommandLineTool {
    static func run(_ args: [String]) {
        let store = DiskStore()
        wait(1)
        switch args[0] {
        case "--list":
            break
        case "--set" where args.count == 3:
            let matches = store.volumes.filter { $0.name == args[1] }
            guard matches.count == 1 else { fail("need exactly one volume named \(args[1])") }
            store.setMounted(matches[0], args[2] == "on")
            for _ in 0..<300 where !store.busy.isEmpty { wait(0.1) }
            wait(0.5)
        case "--watch" where args.count == 2:
            let changes = store.$volumes.sink { volumes in
                print(volumes.map { "\($0.name) \($0.isMounted ? "on" : "off") " }.joined(separator: "; "))
            }
            wait(TimeInterval(args[1]) ?? 10)
            changes.cancel()
            exit(0)
        case "--snapshot" where args.count == 2:
            snapshot(store, to: args[1])
        default:
            fail("usage: --list | --set <name> on|off | --watch <seconds> | --snapshot <file.png>")
        }
        for v in store.volumes {
            print(v.id, v.name, v.isMounted ? "on" : "off", v.isLocked ? "locked" : "-",
                store.errors[v.id] ?? "")
        }
        exit(store.errors.isEmpty ? 0 : 1)
    }

    private static func wait(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
    }

    private static func fail(_ text: String) -> Never {
        FileHandle.standardError.write(Data((text + "\n").utf8))
        exit(2)
    }

    private static func snapshot(_ store: DiskStore, to path: String) {
        NSApplication.shared.setActivationPolicy(.accessory)
        let view = NSHostingView(rootView: MenuView(store: store).background(Color(nsColor: .windowBackgroundColor)))
        view.frame.size = view.fittingSize
        let window = NSWindow(
            contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = view
        wait(0.5)
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { fail("no bitmap") }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
