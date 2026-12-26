import AppKit
import PadinaDesignSystem
import SwiftUI
import XCTest
@testable import LanGuardFeature

/// The panel under the menu bar icon, the menu and the alert: words, keys, size, contrast. Offscreen, made-up adapters; every action is
/// a closure of the test, so nothing on the network is touched.
@MainActor
final class PanelTests: XCTestCase {
    private final class KeyWindow: NSWindow {
        override var isKeyWindow: Bool { true }
    }

    private var window: NSWindow?
    override func tearDown() async throws { window = nil }

    static func adapter(_ bsd: String, _ name: String, wifi: Bool = false, virtual: Bool = false, active: Bool, used: Bool = true, custom: String? = nil) -> PanelState.Adapter {
        PanelState.Adapter(iface: NetInterface(bsdName: bsd, displayName: name, isWiFi: wifi, isVirtual: virtual, customName: custom), active: active, used: used)
    }

    /// Docked, protected, Wi-Fi off.
    static func docked(_ change: (inout PanelState) -> Void = { _ in }) -> PanelState {
        var state = PanelState(adapters: [adapter("en7", "USB 10/100/1000 LAN", active: true, custom: "Desk dock"),
                                          adapter("en0", "Wi-Fi", wifi: true, active: false),
                                          adapter("bridge0", "Thunderbolt Bridge", virtual: true, active: false, used: false)],
                               wiredUp: true, auto: true, switchedToWiFi: false, handover: nil, protection: "On · 192.168.1.240 on en7",
                               canPanic: true, panicked: false, hotKey: HotKeyCombo.default.label)
        change(&state)
        return state
    }

    private func show(_ view: some View) -> NSHostingView<some View> {
        _ = NSApplication.shared
        let host = NSHostingView(rootView: view)
        let window = KeyWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.window = window
        settle()
        return host
    }

    private func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }

    private func press(_ characters: String, code: UInt16, _ flags: NSEvent.ModifierFlags = []) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window!.windowNumber,
                                     context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
        if !window!.performKeyEquivalent(with: event) { window!.sendEvent(event) }
        settle()
    }

    func test_sentence() {
        func sentence(_ wired: Bool, _ wifi: Bool) -> String {
            Self.docked { $0.adapters[0].active = wired; $0.adapters[1].active = wifi }.sentence
        }
        XCTAssertEqual(sentence(true, false), "You're on the LAN")
        XCTAssertEqual(sentence(true, true), "LAN and Wi-Fi are on")
        XCTAssertEqual(sentence(false, true), "You're on Wi-Fi")
        XCTAssertEqual(sentence(false, false), "No LAN, Wi-Fi is off")
    }

    /// The statuses `Protection` publishes.
    func test_protectionPill() {
        func pill(_ status: String) -> String { Self.docked { $0.protection = status }.protectionPill.text }
        XCTAssertEqual(pill("On · 192.168.1.240 on en7"), "On")
        XCTAssertEqual(pill("Off — helper not installed"), "Off")
        XCTAssertEqual(pill("Off — panic. Normal networking restored."), "Off")
        XCTAssertEqual(pill("Paused until 10:42"), "Waiting")
        XCTAssertEqual(pill("Moving…"), "Waiting")
        XCTAssertEqual(pill("Panic FAILED — reboot restores networking"), "Failed")
        XCTAssertEqual(pill("On · 192.168.1.240 on en7 — helper update needed: Settings › Protection"), "Update helper")
    }

    /// The pill's word is not said twice, and nothing else is lost.
    func test_protectionLine() {
        func line(_ status: String) -> String { Self.docked { $0.protection = status }.protectionLine }
        XCTAssertEqual(line("On · 192.168.1.240 on en7"), "192.168.1.240 on en7")
        XCTAssertEqual(line("Off — helper not installed"), "Helper not installed")
        XCTAssertEqual(line("Off"), "")
        for whole in ["Off on this network", "Paused until 10:42", "Off — guardian not running — helper update needed: Settings › Protection"] { XCTAssertEqual(line(whole), whole) }
    }

    /// One line: two would cut the header's name and status.
    func test_sentenceFits() {
        for wired in [true, false] {
            for wifi in [true, false] {
                let words = Self.docked { $0.adapters[0].active = wired; $0.adapters[1].active = wifi }.sentence
                XCTAssertLessThan(NSHostingView(rootView: Text(words).font(PDType.sentence)).fittingSize.width, LanPanelView.width - 120, words)
            }
        }
    }

    /// The words `Handover` publishes; one it does not know is shown as a problem, never as an all-clear.
    func test_handoverRole() {
        XCTAssertEqual(SwitchText.role("Moving traffic to Wi-Fi…"), .waiting)
        XCTAssertEqual(SwitchText.role("Safe to unplug LAN"), .ready)
        XCTAssertEqual(SwitchText.role("Wi-Fi connected"), .news)
        for text in ["Wi-Fi didn't connect", "Stayed on LAN", "Couldn't turn Wi-Fi off", "Wi-Fi kept on — protection couldn't move to the LAN"] {
            XCTAssertEqual(SwitchText.role(text), .fix, text)
        }
    }

    /// Empty ports fold away after two; a link, wherever it is in the list, never does.
    func test_fold() {
        let ports = (0..<6).map { Self.adapter("en\(20 + $0)", "Port \($0)", active: $0 == 5) }
        let state = Self.docked { $0.adapters += ports }
        XCTAssertEqual(state.shownWired.map(\.id), ["en7", "en25"])
        XCTAssertEqual(state.foldedWired.map(\.id), ["bridge0", "en20", "en21", "en22", "en23", "en24"])
        XCTAssertEqual(Self.docked { $0.adapters[2].used = true }.shownWired.map(\.id), ["en7", "bridge0"], "a virtual adapter in use has its card")
    }

    func test_keys() {
        var done: [String] = []
        let actions = PanelActions(switchToWiFi: { done.append("wifi") }, backToLAN: { done.append("lan") }, panic: { done.append("panic") }, settings: { done.append("settings") })
        _ = show(LanPanelView(state: Self.docked(), actions: actions))
        press("\r", code: 36)
        press(",", code: 43, .command)
        _ = show(LanPanelView(state: Self.docked { $0.switchedToWiFi = true }, actions: actions))
        press("\r", code: 36)
        _ = show(LanPanelView(state: Self.docked { $0.wiredUp = false }, actions: actions))
        press("\r", code: 36)  // no cable: Switch to Wi-Fi is off
        XCTAssertEqual(done, ["wifi", "settings", "lan"])
    }

    /// The panel never passes the room it has, and shows everything without scrolling when it says it fits.
    func test_height() {
        let long = "Off — guardian not running (allow LanGuard in System Settings › General › Login Items) — helper update needed: Settings › Protection"
        for extra in [0, 2, 4, 12] {
            for room in [CGFloat(560), 760, 900] {
                let state = Self.docked {
                    $0.adapters += (0..<extra).map { Self.adapter("en\(20 + $0)", "Thunderbolt Ethernet Slot \($0)", active: true) }
                    ($0.protection, $0.handover, $0.panicked) = (long, "Wi-Fi kept on — protection couldn't move to the LAN", true)
                }
                XCTAssertLessThanOrEqual(show(LanPanelView(state: state, actions: PanelActions(), room: room)).fittingSize.height, room, "\(extra) more, room \(room)")
            }
        }
    }

    /// Every command of the old menu, on a right click and behind the panel's ⋯.
    func test_menuKeepsEveryCommand() {
        let items = StatusItemController.shared.makeMenu().items
        let titles = items.map(\.title)
        for title in ["Auto-Toggle Wi-Fi", "Settings…", "About LanGuard", "LanGuard Guide", "Show All What's New Pages", "Report a Bug…", "Show Feedback Prompt Now",
                      "Request a Feature…", "Support on Ko-fi ☕", "Show Support Prompt Now", "Quit LanGuard"] {
            XCTAssertTrue(titles.contains(title), title)
        }
        XCTAssertTrue(titles.contains { $0.hasPrefix("Switch to Wi-Fi (Safe Unplug)") })
        XCTAssertEqual(items.first { $0.title == "Settings…" }?.keyEquivalent, ",")
        XCTAssertEqual(items.first { $0.title == "Quit LanGuard" }?.keyEquivalent, "q")
        XCTAssertEqual(items.filter(\.isAlternate).count, 3)
    }

    func test_iconStyles() {
        let button = NSButton()
        StatusItemController.draw(.lan, .symbol, on: button)
        XCTAssertTrue(button.image != nil && button.title.isEmpty)
        XCTAssertEqual(button.accessibilityLabel(), "LanGuard, LAN")
        StatusItemController.draw(.wifi, .symbolWithLabel, on: button)
        XCTAssertTrue(button.image != nil && button.title == "Wi-Fi")
        StatusItemController.draw(.paused, .label, on: button)
        XCTAssertTrue(button.image == nil && button.title == "Off")
        XCTAssertEqual(button.accessibilityLabel(), "LanGuard, paused")
    }

    /// OK by Return or Escape ends the alert, and so does `abortModal` when the LAN is unplugged. The panel is invisible and off the screen.
    func test_alertEnds() {
        _ = NSApplication.shared
        func end(_ stop: @escaping (NSPanel) -> Void) -> NSApplication.ModalResponse {
            let panel = SwitchAlert.make("Safe to unplug LAN", "Traffic now goes over Wi-Fi.")
            panel.alphaValue = 0
            panel.setFrameOrigin(NSPoint(x: -20000, y: -20000))
            let timer = Timer(timeInterval: 0.3, repeats: false) { _ in MainActor.assumeIsolated { stop(panel) } }
            RunLoop.main.add(timer, forMode: .common)
            let guardian = Timer(timeInterval: 3, repeats: false) { _ in MainActor.assumeIsolated { NSApp.stopModal(withCode: .continue) } }
            RunLoop.main.add(guardian, forMode: .common)
            defer { panel.orderOut(nil); guardian.invalidate() }
            return NSApp.runModal(for: panel)
        }
        func key(_ characters: String, _ code: UInt16) -> (NSPanel) -> Void {
            { panel in
                _ = panel.performKeyEquivalent(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                                                                      context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!)
            }
        }
        XCTAssertEqual(end { _ in NSApp.abortModal() }, .abort)
        XCTAssertEqual(end(key("\r", 36)), .stop)
        XCTAssertEqual(end(key("\u{1b}", 53)), .stop)
    }

    func test_accentIsReadable() { XCTAssertEqual(Theme.look.contrastProblems(), []) }
}
