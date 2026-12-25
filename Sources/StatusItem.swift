import ServiceManagement
import SwiftUI
import WidgetKit

/// The menu bar icon: a click shows the disks, a right click (or Control-click) shows the app menu.
/// SwiftUI's MenuBarExtra has no right click.
@MainActor
final class StatusItem: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let store = DiskStore(memory: SwitchMemory())
    private let update = UpdateState()
    private lazy var updater = Updater(state: update)
    private let popover = NSPopover()
    private var item: NSStatusItem!
    private var closingClick: TimeInterval?
    private var isMenuOpen = false
    /// The owner uses Control Center instead; the icon then shows only while the list is open.
    private var hidesIcon: Bool {
        get { UserDefaults.standard.bool(forKey: "hidesIcon") }
        set { UserDefaults.standard.set(newValue, forKey: "hidesIcon") }
    }
    /// Invisible. A popover is always centered on something, so this gives it something
    /// whose middle is right for a popover that ends at the icon's right edge.
    private let anchor = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)

    override init() {
        super.init()
        DiskStore.app = store
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let content = NSHostingController(rootView: MenuView(store: store, update: update))
        content.sizingOptions = .preferredContentSize
        popover.contentViewController = content
        popover.behavior = .transient
        popover.delegate = self
        // The arrow would point beside the icon. There is no public setting for it.
        if popover.responds(to: Selector(("setShouldHideAnchor:"))) {
            popover.setValue(true, forKey: "shouldHideAnchor")
        }
        anchor.alphaValue = 0
        anchor.ignoresMouseEvents = true
        anchor.level = .statusBar
        anchor.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        _ = updater // starts the daily check

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let icon = NSImage(named: "MenuBarIcon")
        icon?.isTemplate = true
        icon?.accessibilityDescription = "DiskSwitch"
        item.button?.image = icon
        item.button?.target = self
        item.button?.action = #selector(clicked)
        // On mouse up, the press has already closed the open popover and the release would reopen it.
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        item.isVisible = !hidesIcon

        if #available(macOS 27, *) {
            store.reloadControls = { ControlCenter.shared.reloadAllControls() }
        }
    }

    /// Opening the app again shows the list: the way back to it when the icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard !popover.isShown else { return false }
        let wasHidden = !item.isVisible
        item.isVisible = true
        // A new icon needs a moment to get its place.
        DispatchQueue.main.asyncAfter(deadline: .now() + (wasHidden ? 0.3 : 0)) { self.showPopover() }
        return false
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
        if popover.isShown { return popover.performClose(nil) }
        // The same click has just closed the popover: do not reopen it.
        if let closingClick, closingClick == NSApp.currentEvent?.timestamp { return }
        showPopover()
    }

    private func showPopover() {
        guard let button = item.button, let window = button.window, let content = popover.contentViewController else { return }
        store.askFinder()
        store.refreshUsage()
        NSApp.activate()
        // Right edges line up, so the switches are straight below the icon.
        let icon = window.convertToScreen(button.convert(button.bounds, to: nil))
        let width = content.view.fittingSize.width
        let arrowSpace: CGFloat = 8
        anchor.setFrame(NSRect(x: icon.maxX - width, y: icon.minY + arrowSpace,
                               width: width, height: max(icon.height - arrowSpace, 1)), display: false)
        anchor.orderFrontRegardless()
        guard let view = anchor.contentView else { return }
        popover.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
        content.view.window?.makeKey()
    }

    func popoverWillClose(_ notification: Notification) {
        closingClick = NSApp.currentEvent?.type == .leftMouseDown ? NSApp.currentEvent?.timestamp : nil
    }

    /// Gives the focus back to the app the owner was using. Staying active without a
    /// window can keep the menu bar visible over a full-screen app.
    func popoverDidClose(_ notification: Notification) {
        anchor.orderOut(nil)
        updater.listClosed()
        if !isMenuOpen { item.isVisible = !hidesIcon }
        if NSApp.isActive { NSApp.hide(nil) }
    }

    private func showMenu() {
        guard let button = item.button else { return }
        isMenuOpen = true
        popover.performClose(nil)
        let menu = NSMenu()
        let login = menu.addItem(
            withTitle: String(localized: "Open at Login"), action: #selector(toggleOpensAtLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        let icon = menu.addItem(
            withTitle: String(localized: "Show in Menu Bar"), action: #selector(toggleIcon), keyEquivalent: "")
        icon.target = self
        icon.state = hidesIcon ? .off : .on
        let check = menu.addItem(
            withTitle: String(localized: "Check for Updates…"), action: #selector(checkForUpdates), keyEquivalent: "")
        check.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Quit"), action: #selector(NSApplication.terminate), keyEquivalent: "q")
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 5), in: button)
        isMenuOpen = false
        // After the chosen command, which may open the list.
        DispatchQueue.main.async { if !self.popover.isShown { self.item.isVisible = !self.hidesIcon } }
    }

    /// The answer shows in the list.
    @objc private func checkForUpdates() {
        updater.check()
        // Once the menu is gone.
        DispatchQueue.main.async {
            self.update.isOpen = true
            if !self.popover.isShown { self.showPopover() }
        }
    }

    @objc private func toggleIcon() { hidesIcon.toggle() }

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
