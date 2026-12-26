import AppKit
import OSLog
import SwiftUI

/// Real windows from a menu-bar-only app (MBX-15): Dock icon and menu bar while one is open, back to
/// `.accessory` when the last one closes. Alert panels can't become main, so they don't count.
@MainActor
final class AccessoryWindows: NSObject, NSWindowDelegate {
    static let shared = AccessoryWindows()
    static let log = Logger(subsystem: "com.roy.languard", category: "activation")

    func show(_ window: NSWindow) {
        MainActor.assumeIsolated { SupportPrompt.snoozeIfShowing() }  // LanGuard's own UI wins over the Ko-fi card
        StatusItemController.shared.closePanel()
        window.delegate = self
        NSApp.setActivationPolicy(.regular)
        // Forceful: a user action, and on macOS 14+ the front app can refuse the activate() request (window opens behind).
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        keepFront(window)
    }

    /// shortcut: ~0.5 s after the .accessory → .regular switch macOS hands activation back to the previous app (traced:
    /// Settings behind Ghostex, no click). Take it back once, within 1.5 s of the show, and only if there was no click or key
    /// press anywhere since (asked of the window server when activation goes, so no event monitor can lose the race: a click in
    /// Edge stole focus back, traced); drop when macOS stops. nil = Sparkle's update window.
    func keepFront(_ window: NSWindow?) {
        let shown = Date()
        var done = false
        let observer = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                let elapsed = Date().timeIntervalSince(shown)
                let input = [CGEventType.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]
                    .map { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) }.min() ?? 0
                guard !done, elapsed < 1.5, input > elapsed, NSApp.activationPolicy() == .regular, window?.isVisible ?? true else { return }
                done = true
                Self.log.notice("keepFront: took activation back from \(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "-", privacy: .public) \(Int(elapsed * 1000)) ms after showing \(window?.title ?? "the update window", privacy: .public)")
                NSApp.activate(ignoringOtherApps: true)
                window?.makeKeyAndOrderFront(nil)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { NotificationCenter.default.removeObserver(observer) }
    }

    func windowWillClose(_ notification: Notification) {
        let closing = notification.object as? NSWindow
        let others = NSApp.windows.contains { $0 !== closing && $0.isVisible && $0.canBecomeMain }
        if !others { NSApp.setActivationPolicy(.accessory) }
    }
}

/// For the app target's Sparkle delegate: the hand-back guard of `AccessoryWindows`, for the update window.
@MainActor public func keepUpdateWindowFront() { AccessoryWindows.shared.keepFront(nil) }
@MainActor public func supportCardMakeWay() { SupportPrompt.snoozeIfShowing(); StatusItemController.shared.closePanel() }

/// Own Settings window (MBX-16): `SettingsLink`/`openSettings` are unreliable in a menu-bar-only app.
/// `NSTabViewController` keeps the tabs as toolbar icons; a SwiftUI `TabView` in a plain `NSWindow`
/// would draw in-window tabs instead.
@MainActor
public final class SettingsWindow {
    public static let shared = SettingsWindow()
    private var window: NSWindow?

    public func show() {
        if window == nil {
            UsageData.count("settingsOpened")  // the window is released on close: once per open
            let tabs = SettingsTabs()
            tabs.tabStyle = .toolbar
            // Each pane gets its own height (SET-8): grouped forms have no intrinsic height. Measured offscreen
            // (scroll content): General ~260, Interfaces ~190 + 37 per adapter (6 fit, then it scrolls),
            // Switching ~420, Protection ~540 with the helper installed, About ~320.
            add(tabs, .general, "gearshape", height: UsageData.endpoint().isEmpty ? 300 : 400)  // +Usage Data section
            add(tabs, .interfaces, "cable.connector", height: 420)
            add(tabs, .switching, "arrow.left.arrow.right", height: 440)
            add(tabs, .protection, "lock.shield", height: 560)
            add(tabs, .about, "info.circle", height: 320)
            if let last = UserDefaults.standard.string(forKey: SettingsTabs.lastTabKey),  // reopen on the last pane (SET-3)
               let index = tabs.tabViewItems.firstIndex(where: { $0.label == last }) {
                tabs.selectedTabViewItemIndex = index
            }
            let w = NSWindow(contentViewController: tabs)
            w.styleMask = [.titled, .closable, .miniaturizable]  // keep .miniaturizable so the button dims, not vanishes
            w.title = tabs.tabViewItems[tabs.selectedTabViewItemIndex].label
            w.isReleasedWhenClosed = false
            w.standardWindowButton(.miniaturizeButton)?.isEnabled = false
            w.standardWindowButton(.zoomButton)?.isEnabled = false
            w.center()
            w.setFrameAutosaveName("SettingsWindow")
            window = w
            // Release the window on close: a kept-alive one keeps each pane's 2 s refresh timer running.
            // Frame autosave and `settingsTab` restore the size and the pane on the next open.
            Task { @MainActor [weak self] in
                for await _ in NotificationCenter.default.notifications(named: NSWindow.willCloseNotification, object: w) { break }
                self?.window = nil
            }
        }
        if let window { AccessoryWindows.shared.show(window) }
    }

    private func add(_ tabs: NSTabViewController, _ pane: ConfigView.Pane, _ symbol: String, height: CGFloat) {
        let host = NSHostingController(rootView: ConfigView(model: .shared, pane: pane).frame(width: 520, height: height))
        host.sizingOptions = .preferredContentSize  // the window follows the selected pane
        host.title = pane.rawValue
        let item = NSTabViewItem(viewController: host)
        item.label = pane.rawValue
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: pane.rawValue)
        tabs.addTabViewItem(item)
    }
}

/// Title follows the selected pane (SET-2); the pane is remembered for the next open (SET-3).
final class SettingsTabs: NSTabViewController {
    static let lastTabKey = "settingsTab"

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        guard let label = tabViewItem?.label else { return }
        view.window?.title = label
        UserDefaults.standard.set(label, forKey: Self.lastTabKey)
    }
}
