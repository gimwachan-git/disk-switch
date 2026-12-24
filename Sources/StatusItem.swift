import ServiceManagement
import SwiftUI

/// The menu bar icon: a click shows the disks, a right click (or Control-click) shows the app menu.
/// SwiftUI's MenuBarExtra has no right click.
final class StatusItem: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let store = DiskStore()
    private let popover = NSPopover()
    private var item: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let content = NSHostingController(rootView: MenuView(store: store))
        content.sizingOptions = .preferredContentSize
        popover.contentViewController = content
        popover.behavior = .transient
        popover.delegate = self

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "externaldrive", accessibilityDescription: "DiskSwitch")
        item.button?.target = self
        item.button?.action = #selector(clicked)
        // On mouse up, the press has already closed the open popover and the release would reopen it.
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        guard let button = item.button else { return }
        if popover.isShown { return popover.performClose(nil) }
        store.askFinder()
        store.refreshUsage()
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    /// Gives the focus back to the app the owner was using. Staying active without a
    /// window can keep the menu bar visible over a full-screen app.
    func popoverDidClose(_ notification: Notification) {
        if NSApp.isActive { NSApp.hide(nil) }
    }

    private func showMenu() {
        guard let button = item.button else { return }
        popover.performClose(nil)
        let menu = NSMenu()
        let login = menu.addItem(
            withTitle: String(localized: "Open at Login"), action: #selector(toggleOpensAtLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Quit"), action: #selector(NSApplication.terminate), keyEquivalent: "q")
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 5), in: button)
    }

    @objc private func toggleOpensAtLogin() {
        let app = SMAppService.mainApp
        do {
            if app.status == .enabled { try app.unregister() } else { try app.register() }
        } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }
}
