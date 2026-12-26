import AppKit
import Combine
import SwiftUI

/// The menu bar icon: a click opens the panel, a right-click or Control-click the menu with every command.
@MainActor
public final class StatusItemController: NSObject, NSPopoverDelegate {
    public static let shared = StatusItemController()

    private var model: AppModel { .shared }
    private var item: NSStatusItem?
    private var shown: (MenuState, MenuIconStyle)?
    private var changes: AnyCancellable?
    private let popover = NSPopover()
    /// False from the moment it starts to close, so a second click on a button can't act twice.
    private(set) var isPanelOpen = false
    private var closedAt = Date.distantPast
    private var monitors: [Any] = []
    private var observers: [NSObjectProtocol] = []
    /// Where the icon is; nil before `start`.
    var iconWindow: NSWindow? { item?.button?.window }

    public func start() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.setAccessibilityHelp("Opens your adapters. Right-click or Control-click for the menu.")
        self.item = item
        popover.behavior = .transient
        popover.delegate = self
        update()
        // objectWillChange comes before the change: read the model a turn later.
        changes = model.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in MainActor.assumeIsolated { self?.update() } }
    }

    private func update() {
        let state = model.menuState, style = model.settings.menuIconStyle
        guard let button = item?.button, shown == nil || shown! != (state, style) else { return }
        shown = (state, style)
        Self.draw(state, style, on: button)
    }

    static func draw(_ state: MenuState, _ style: MenuIconStyle, on button: NSButton) {
        button.image = style == .label ? nil : NSImage(systemSymbolName: state.symbol, accessibilityDescription: nil)
        button.title = style == .symbol ? "" : state.label
        button.imagePosition = style == .symbol ? .imageOnly : style == .label ? .noImage : .imageLeading
        button.setAccessibilityLabel(state.accessibilityName)
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true { showMenu() } else { togglePanel() }
    }

    private func showMenu() {
        closePanel()
        // Attached only for this click, so a left click keeps opening the panel.
        item?.menu = makeMenu()
        item?.button?.performClick(nil)
        item?.menu = nil
    }

    // MARK: panel

    func closePanel() {
        guard isPanelOpen else { return }
        isPanelOpen = false
        popover.close()  // not performClose: that one may refuse
    }

    private func togglePanel() {
        if isPanelOpen { return closePanel() }
        // The press on the icon has just closed it (`.transient`): the release must not open it again.
        guard let button = item?.button, Date().timeIntervalSince(closedAt) > 0.3 else { return }
        let height = (button.window?.screen ?? NSScreen.main)?.visibleFrame.height ?? 700
        let host = NSHostingController(rootView: LivePanel(feed: PanelFeed(model), actions: actions, room: min(760, height - 40)))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        isPanelOpen = true
        // A user click. Forceful: on macOS 14+ the front app can refuse activate(), and then the keys don't reach the panel.
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        makeKey()
        watch()
    }

    private var actions: PanelActions {
        let model = model
        return PanelActions(
            setUsed: { iface, on in
                if iface.isWiFi { model.settings.setWiFiEnabled(iface.bsdName, on) } else { model.settings.setWiredEnabled(iface, on) }
                model.selectionChanged()
            },
            setAuto: { model.setAuto($0) },
            switchToWiFi: { [weak self] in self?.closing { model.switchToWiFi() } },
            backToLAN: { [weak self] in self?.closing { model.backToLAN() } },
            panic: { Self.panic(model) },
            rearm: { model.protection.rearm() },
            settings: { SettingsWindow.shared.show() },
            menu: { [weak self] in self?.makeMenu() ?? NSMenu() })
    }

    /// The panel closes first, and a second click while it does is dropped.
    private func closing(_ action: () -> Void) {
        guard isPanelOpen else { return }
        closePanel()
        action()
    }

    private func makeKey() {
        guard isPanelOpen, let window = popover.contentViewController?.view.window, !window.isKeyWindow else { return }
        window.makeKey()
    }

    /// `.transient` alone misses clicks in other apps and Escape without a focused view.
    private func watch() {
        guard monitors.isEmpty else { return }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.closePanel() }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard event.keyCode == 53, let self, self.isPanelOpen else { return event }  // 53 = Escape
            self.closePanel()
            return nil
        }) { monitors.append(local) }
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.closePanel() }
            },
            // Activation lands after show(): key the panel then, or the first click only makes it key.
            center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.makeKey() }
            },
        ]
    }

    public func popoverDidShow(_ notification: Notification) { makeKey() }

    public func popoverWillClose(_ notification: Notification) {
        isPanelOpen = false
        closedAt = Date()
    }

    /// A closed popover drops its view, and with it the 2 s feed.
    public func popoverDidClose(_ notification: Notification) {
        guard !isPanelOpen else { return }
        popover.contentViewController = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    // MARK: menu

    private static func panic(_ model: AppModel) {
        SupportPrompt.switchStarted()
        model.protection.panic()
    }

    /// Every command: the icon's right-click menu, also behind the panel's ⋯.
    func makeMenu() -> NSMenu {
        let model = model, menu = NSMenu()
        menu.autoenablesItems = false
        @discardableResult func add(_ title: String, key: String = "", enabled: Bool = true, _ run: @escaping () -> Void) -> NSMenuItem {
            let item = MenuCommand(title, key: key) { [weak self] in self?.closePanel(); run() }
            item.isEnabled = enabled
            menu.addItem(item)
            return item
        }
        /// Takes the place of the item above it while ⌥ is held.
        func option(_ title: String, _ run: @escaping () -> Void) {
            let item = add(title, run)
            item.isAlternate = true
            item.keyEquivalentModifierMask = .option
        }
        func line(_ text: String) { add(text, enabled: false) {} }
        func separator() { menu.addItem(.separator()) }

        // Always first and always enabled while the helper exists: one click back to normal networking.
        if NetHelper.installed || NetHelper.state() != nil {
            add("Restore Normal Networking (Panic)") { Self.panic(model) }
                .image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
            if NetHelper.panicked { add("Re-Enable Connection Protection") { model.protection.rearm() } }
            separator()
        }
        if SupportPrompt.showing {  // the receipt card is mouse-only; same three answers here
            menu.addItem(.sectionHeader(title: "Support LanGuard"))
            add("Tip a Coffee on Ko-fi ☕") { SupportPanel.respond(.support); SupportPanel.close() }
            add("Ask Me in 2 Weeks") { SupportPanel.respond(.snooze); SupportPanel.close() }
            add("Don't Ask Again") { SupportPanel.respond(.never); SupportPanel.close() }
            separator()
        }
        if FeedbackPrompt.showing {  // the feedback card is mouse-only too; same four answers here
            menu.addItem(.sectionHeader(title: "Feedback for LanGuard"))
            add("Report a Bug…") { FeedbackCardPanel.answer(.report(.bug)) }
            add("Request a Feature…") { FeedbackCardPanel.answer(.report(.feature)) }
            add("Not Now") { FeedbackCardPanel.answer(.notNow) }
            add("Don't Ask Again") { FeedbackCardPanel.answer(.never) }
            separator()
        }
        line(model.statusLine)
        line("Protection: \(model.protection.status)")
        if let status = model.handover.status { line(status) }
        separator()
        if model.handover.switchedToWiFi {
            add("Back to LAN   \(model.settings.hotKey.label)") { model.backToLAN() }
        } else {
            add("Switch to Wi-Fi (Safe Unplug)   \(model.settings.hotKey.label)", enabled: model.engine.wiredUp) { model.switchToWiFi() }
        }
        add("Auto-Toggle Wi-Fi") { model.setAuto(!model.settings.autoEnabled) }.state = model.settings.autoEnabled ? .on : .off
        separator()
        if let check = AboutInfo.checkForUpdates { add(AboutInfo.updateMenuTitle?() ?? "Check for Updates…", check) }
        add("Settings…", key: ",") { SettingsWindow.shared.show() }
        add("About LanGuard") { AboutWindow.show() }
        add("LanGuard Guide") { GuideWindow.showTour() }
        option("Show All What's New Pages") { GuideWindow.showAllNews() }  // unreleased ones too, for review
        if GuideLauncher.hasNews {
            add(GuideLauncher.hasPendingNews ? "What's New in LanGuard · New" : "What's New in LanGuard") { GuideWindow.showNews() }
        }
        add(FeedbackKind.bug.menuTitle) { FeedbackWindow.show(.bug) }
        option("Show Feedback Prompt Now") { FeedbackPrompt.present(record: false) }  // a preview: no ask is recorded
        add(FeedbackKind.feature.menuTitle) { FeedbackWindow.show(.feature) }
        add("Support on Ko-fi ☕") { NSWorkspace.shared.open(AboutInfo.koFi) }
        option("Show Support Prompt Now") { SupportPrompt.present(record: false) }
        separator()
        add("Quit LanGuard", key: "q") { NSApp.terminate(nil) }
        return menu
    }
}

private final class MenuCommand: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, key: String, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
    }

    required init(coder: NSCoder) { fatalError("not from a nib") }
    @objc private func fire() { run() }
}
