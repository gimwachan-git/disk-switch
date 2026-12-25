import AppKit
import Combine
import SwiftUI

/// Drives the same DiskStore as the menu, for checks from a terminal:
///   --update [install|cancel] |
///   --restart-test <boot> [<name> on|off] |
///   --list | --set <name> on|off | --watch <seconds> | --snapshot <file.png> [hover|open|<update step>]
enum CommandLineTool {
    static func run(_ args: [String]) {
        if args[0] == "--update" { return update(presses: args.dropFirst().first) }
        if args[0] == "--restart-test", [2, 4].contains(args.count) { return restartTest(Array(args.dropFirst())) }
        let store = DiskStore()
        wait(1)
        waitForFinder(store)
        switch args[0] {
        case "--list":
            break
        case "--set" where args.count == 3:
            let matches = store.volumes.filter { $0.name == args[1] }
            guard matches.count == 1 else { fail("need exactly one volume named \(args[1])") }
            switchDisk(store, matches[0], on: args[2] == "on")
            wait(0.5)
            waitForFinder(store)
        case "--watch" where args.count == 2:
            let changes = store.$volumes.sink { volumes in
                print(volumes.map { "\($0.name) \($0.isMounted ? "on" : "off") " }.joined(separator: "; "))
            }
            wait(TimeInterval(args[1]) ?? 10)
            changes.cancel()
            exit(0)
        case "--snapshot" where args.count == 2 || args.count == 3 && (["hover", "open"].contains(args[2]) || updateSteps[args[2]] != nil):
            snapshot(store, to: args[1], shows: args.count == 3 ? args[2] : "")
        default:
            fail("usage: --list | --set <name> on|off | --watch <seconds> | --snapshot <file.png> [hover|open|\(updateSteps.keys.sorted().joined(separator: "|"))]")
        }
        for v in store.volumes {
            print(v.id, v.name, v.isMounted ? "on" : "off", state(store.canDisconnect(v), v),
                store.errors[v.id] ?? "")
        }
        exit(store.errors.isEmpty ? 0 : 1)
    }

    /// Runs the store like the app does after a start of the Mac named <boot>, with a memory
    /// of its own, for disk images only. verify.sh calls it once per pretended restart.
    private static func restartTest(_ args: [String]) {
        let memory = SwitchMemory(defaults: UserDefaults(suiteName: "com.gimwa.disk-switch.test")!, boot: args[0])
        let store = DiskStore(memory: memory, diskImages: true)
        var reloads = 0
        store.reloadControls = { reloads += 1 }
        wait(1)
        waitForFinder(store)
        if args.count == 3, let volume = store.volumes.first(where: { $0.name == args[1] }) {
            reloads = 0
            switchDisk(store, volume, on: args[2] == "on")
        }
        wait(0.5)
        for _ in 0..<100 where !store.busy.isEmpty { wait(0.1) }
        wait(0.5)
        for volume in store.volumes { print(volume.name, volume.isMounted ? "on" : "off", store.errors[volume.id] ?? "") }
        print("reloads", reloads)
        exit(0)
    }

    /// Checks for an update like the menu does, prints each step and, with "install", presses the button.
    /// "cancel" also cancels the first download, then goes on.
    private static func update(presses: String?) {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let state = UpdateState()
        let updater = MainActor.assumeIsolated { Updater(state: state) }
        var cancels = presses == "cancel"
        let steps = state.$step.compactMap { $0 }.sink { step in
            print(step)
            fflush(stdout)
            switch step {
            case .downloading where cancels:
                cancels = false
                DispatchQueue.main.async { state.act() }
            // Later, because Sparkle first has to finish a cancelled update.
            case .available where presses != nil: DispatchQueue.main.asyncAfter(deadline: .now() + 1) { state.act() }
            case .available, .upToDate: exit(0)
            case .failed: exit(1)
            default: break
            }
        }
        MainActor.assumeIsolated { updater.check() }
        withExtendedLifetime(steps) { NSApplication.shared.run() }
    }

    /// Example update steps, so that every one can be looked at without a real update.
    private static let updateSteps: [String: UpdateStep] = [
        "checking": .checking, "up-to-date": .upToDate, "available": .available,
        "downloading": .downloading(0.45), "installing": .installing,
        "failed": .failed,
    ]

    private static func wait(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
    }

    /// The same way as a switch in Control Center.
    private static func switchDisk(_ store: DiskStore, _ volume: Volume, on: Bool) {
        guard let uuid = volume.uuid else { return store.setMounted(volume, on) }
        var isDone = false
        Task { @MainActor in
            _ = await store.switchDisk(uuid: uuid, on: on)
            isDone = true
        }
        for _ in 0..<600 where !isDone { wait(0.05) }
    }

    private static func waitForFinder(_ store: DiskStore) {
        for _ in 0..<100 where store.volumes.contains(where: { $0.isMounted && store.canDisconnect($0) == nil })
            && !store.finderNotAllowed { wait(0.1) }
    }

    private static func state(_ canDisconnect: Bool?, _ volume: Volume) -> String {
        guard volume.isMounted else { return "-" }
        return canDisconnect.map { $0 ? "-" : "locked" } ?? "unknown"
    }

    private static func fail(_ text: String) -> Never {
        FileHandle.standardError.write(Data((text + "\n").utf8))
        exit(2)
    }

    private static func snapshot(_ store: DiskStore, to path: String, shows: String) {
        NSApplication.shared.setActivationPolicy(.accessory)
        let update = UpdateState()
        update.step = updateSteps[shows]
        if shows == "open" { update.isOpen = true }
        let view = NSHostingView(rootView: MenuView(store: store, update: update, showsUsage: shows == "hover").background(Color(nsColor: .windowBackgroundColor)))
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
