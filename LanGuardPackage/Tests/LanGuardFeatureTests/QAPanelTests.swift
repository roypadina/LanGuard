import AppKit
import SwiftUI
import XCTest
@testable import LanGuardFeature

/// The panel and the shortcut recorder (docs/qa/test-plan.md PN, SR). Offscreen, made-up adapters; every action is a closure of the
/// test, buttons are pressed through the view's accessibility tree, key events never leave this process.
@MainActor
final class QAPanelTests: QACase {
    private var window: NSWindow?
    private var done: [String] = []
    private var registered: [HotKeyCombo] = [], saved: [HotKeyCombo] = [], beeps = 0
    private let recorder = ShortcutRecorder.shared

    override func setUp() async throws {
        // SwiftUI builds its accessibility tree only for an assistive app; this asks for it in this process alone.
        NSApplication.shared.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        recorder.register = { [unowned self] in registered.append($0) }
        recorder.unregister = {}
        recorder.beep = { [unowned self] in beeps += 1 }
    }

    override func tearDown() {
        MainActor.assumeIsolated {
            recorder.cancel()
            recorder.register = HotKey.register
            recorder.unregister = HotKey.unregister
            recorder.beep = { NSSound.beep() }
            window?.contentView = nil
            window = nil
        }
        super.tearDown()
    }

    // MARK: helpers

    private func wait(_ seconds: TimeInterval = 0.2) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    private var actions: PanelActions {
        PanelActions(setUsed: { [unowned self] in done.append("used \($0.bsdName) \($1)") }, setAuto: { [unowned self] in done.append("auto \($0)") },
                     switchToWiFi: { [unowned self] in done.append("toWiFi") }, backToLAN: { [unowned self] in done.append("toLAN") },
                     panic: { [unowned self] in done.append("panic") }, rearm: { [unowned self] in done.append("rearm") },
                     settings: { [unowned self] in done.append("settings") })
    }

    private func host(_ view: some View, height: CGFloat? = nil) -> NSHostingView<AnyView> {
        let host = NSHostingView(rootView: AnyView(view))
        host.frame = NSRect(origin: .zero, size: NSSize(width: host.fittingSize.width, height: height ?? host.fittingSize.height))
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)  // never shown
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.window = window
        wait()
        return host
    }

    private func panel(_ state: PanelState) -> NSHostingView<AnyView> { host(LanPanelView(state: state, actions: actions, room: 2000)) }

    private func nodes(_ node: Any) -> [NSObject] {
        guard let object = node as? NSObject else { return [] }
        let children = object.responds(to: Selector(("accessibilityChildren"))) ? object.value(forKey: "accessibilityChildren") as? [Any] : nil
        return [object] + (children ?? []).flatMap(nodes)
    }

    private func text(_ node: NSObject, _ key: String) -> String {
        node.responds(to: Selector((key))) ? (node.value(forKey: key).map { "\($0)" } ?? "") : ""
    }

    private func words(_ view: NSView) -> String {
        nodes(view).map { n in ["accessibilityLabel", "accessibilityTitle", "accessibilityValue"].map { text(n, $0) }.joined(separator: " ") }.joined(separator: "\n")
    }

    private func controls(_ view: NSView, _ name: String) -> [NSObject] {
        nodes(view).filter { n in
            ["AXButton", "AXCheckBox"].contains(text(n, "accessibilityRole")) && [text(n, "accessibilityLabel"), text(n, "accessibilityTitle")].contains(name)
        }
    }

    private func press(_ view: NSView, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let found = controls(view, name)
        XCTAssertEqual(found.count, 1, "HARNESS: controls named \(name)", file: file, line: line)
        _ = found.first?.perform(Selector(("accessibilityPerformPress")))
        wait()
    }

    private func state(_ change: (inout PanelState) -> Void = { _ in }) -> PanelState { PanelTests.docked(change) }
    private func adapter(_ bsd: String, _ name: String, wifi: Bool = false, active: Bool, used: Bool = true) -> PanelState.Adapter {
        PanelTests.adapter(bsd, name, wifi: wifi, active: active, used: used)
    }

    private let switchButton = "Switch to Wi-Fi (Safe Unplug)", panicButton = "Restore Normal Networking (Panic)", rearmButton = "Re-Enable Connection Protection"

    // MARK: the panel's state

    func test_PN01_severalWiredAdapters() {
        let view = panel(state { $0.adapters = [adapter("en7", "Dock", active: true), adapter("en8", "Display", active: true),
                                                adapter("en9", "Spare", active: true, used: false), adapter("en0", "Wi-Fi", wifi: true, active: false)] })
        for (name, on) in [("Dock", "1"), ("Display", "1"), ("Spare", "0")] {
            let found = controls(view, "\(name) turns Wi-Fi off")
            XCTAssertEqual(found.count, 1, name)
            XCTAssertEqual(found.first.map { text($0, "accessibilityValue") }, on, name)
        }
        XCTAssertTrue(words(view).contains("You're on the LAN"))
        evidence("then-words.txt", words(view))
    }

    func test_PN02_noWiredAdapter() {
        let view = panel(state { $0.adapters = [adapter("en0", "Wi-Fi", wifi: true, active: true)]; $0.wiredUp = false })
        XCTAssertTrue(words(view).contains("No wired adapters found"))
        XCTAssertTrue(words(view).contains("You're on Wi-Fi"))
        press(view, switchButton)  // no cable: off
        XCTAssertEqual(done, [])
    }

    func test_PN03_wifiOffAndNoLink() {
        let view = panel(state { $0.adapters = [adapter("en7", "Dock", active: false), adapter("en0", "Wi-Fi", wifi: true, active: false)]; $0.wiredUp = false })
        XCTAssertTrue(words(view).contains("No LAN, Wi-Fi is off"))
        XCTAssertTrue(words(view).contains("Link down"))
    }

    /// The open panel follows the model at once, and a change nobody announces (Wi-Fi switched in Control Center) within the 2 s tick.
    func test_PN04_openPanelFollows() {
        let model = AppModel()
        var now = state()
        let feed = PanelFeed(model) { _ in now }
        XCTAssertEqual(feed.state.sentence, "You're on the LAN")
        now = state { $0.wiredUp = false; $0.adapters[0].active = false }
        model.objectWillChange.send()
        wait(0.3)
        XCTAssertEqual(feed.state.sentence, "No LAN, Wi-Fi is off")
        now = state { $0.wiredUp = false; $0.adapters[0].active = false; $0.adapters[1].active = true }
        wait(2.3)
        XCTAssertEqual(feed.state.sentence, "You're on Wi-Fi")
    }

    func test_PN05_cablePulledWhileOpen() {
        let view = panel(state())
        view.rootView = AnyView(LanPanelView(state: state { $0.wiredUp = false; $0.adapters[0].active = false; $0.adapters[1].active = true }, actions: actions, room: 2000))
        wait()
        XCTAssertTrue(words(view).contains("You're on Wi-Fi"))
        XCTAssertFalse(words(view).contains("Link up"))
        press(view, switchButton)
        XCTAssertEqual(done, [])
    }

    func test_PN06_protectionStates() {
        for (status, can, panicked, pill) in [("Off — helper not installed", false, false, "Off"), ("On · 192.168.1.240 on en7", true, false, "On"),
                                              ("Off — panic. Normal networking restored.", true, true, "Off"), ("Panic FAILED — reboot restores networking", true, false, "Failed"),
                                              ("Paused until 10:42", true, false, "Waiting"), ("Off — helper error 1", true, false, "Off")] {
            let view = panel(state { ($0.protection, $0.canPanic, $0.panicked) = (status, can, panicked) })
            XCTAssertEqual(state { $0.protection = status }.protectionPill.text, pill, status)
            XCTAssertEqual(controls(view, panicButton).count, can ? 1 : 0, status)
            XCTAssertEqual(controls(view, rearmButton).count, panicked ? 1 : 0, status)
        }
    }

    /// A real wired link is said in the header whether or not LanGuard uses it; the button still follows the used ones.
    func test_PN09_headerNeverContradictsACard() {
        func sentence(_ used: Bool, virtual: Bool = false) -> String {
            state { $0.wiredUp = false; $0.adapters = [PanelTests.adapter("en7", "Dock", virtual: virtual, active: true, used: used),
                                                       adapter("en0", "Wi-Fi", wifi: true, active: false)] }.sentence
        }
        XCTAssertEqual(sentence(false), "You're on the LAN")
        XCTAssertEqual(sentence(true, virtual: true), "You're on the LAN", "a virtual adapter the user switched on")
        XCTAssertEqual(sentence(false, virtual: true), "No LAN, Wi-Fi is off", "a virtual adapter is not a cable")
        let view = panel(state { $0.wiredUp = false; $0.adapters[0].used = false })
        XCTAssertTrue(words(view).contains("You're on the LAN"))
        press(view, switchButton)
        XCTAssertEqual(done, [])
    }

    // MARK: the panel's controls

    func test_PN07_buttonsActOnce() {
        let view = panel(state { $0.panicked = true })
        for name in [switchButton, panicButton, rearmButton, "Settings"] { press(view, name) }
        view.rootView = AnyView(LanPanelView(state: state { $0.switchedToWiFi = true }, actions: actions, room: 2000))
        wait()
        press(view, "Back to LAN")
        XCTAssertEqual(done, ["toWiFi", "panic", "rearm", "settings", "toLAN"])
    }

    func test_PN08_switchesActOnce() {
        let view = panel(state())
        press(view, "Auto-Toggle Wi-Fi")
        press(view, "Desk dock turns Wi-Fi off")
        press(view, "LanGuard switches Wi-Fi")
        XCTAssertEqual(done, ["auto false", "used en7 false", "used en0 false"])
    }

    // MARK: shortcut recording

    private func record() { recorder.toggle(current: .default) { [unowned self] in saved.append($0) } }

    /// Through `NSApp`, as a real key press goes, so the recorder's event monitor sees it; no window takes it.
    private func key(_ characters: String, code: UInt16, _ flags: NSEvent.ModifierFlags = []) {
        NSApp.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                                         context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!)
        wait(0.05)
    }

    func test_SR01_redrawKeepsRecording() {
        let model = AppModel()
        let page = UserDefaults.standard.string(forKey: "settingsTab")
        defer { UserDefaults.standard.set(page, forKey: "settingsTab") }
        UserDefaults.standard.set(ConfigView.Pane.switching.rawValue, forKey: "settingsTab")
        let view = host(SettingsRoot(model: model, feed: PanelFeed(state: state())).frame(width: 800, height: 600), height: 600)
        press(view, "Shortcut")
        XCTAssertTrue(recorder.recording, "HARNESS: the Shortcut button")
        view.rootView = AnyView(SettingsRoot(model: model, feed: PanelFeed(state: state { $0.adapters[0].active = false })).frame(width: 800, height: 600))
        model.objectWillChange.send()
        wait(2.3)  // past the page's own 2 s refresh
        XCTAssertTrue(recorder.recording)
        XCTAssertEqual(registered, [])
    }

    func test_SR02_savesOnce() {
        record()
        key("k", code: 40, [.control, .command])
        key("j", code: 38, [.control, .command])
        XCTAssertFalse(recorder.recording)
        XCTAssertEqual(saved.map(\.label), ["⌃⌘K"])
        XCTAssertEqual(registered, [], "the old shortcut is not put back")
    }

    func test_SR03_plainKeysAreRefused() {
        record()
        key("\r", code: 36)
        key("a", code: 0, .shift)
        XCTAssertTrue(recorder.recording)
        XCTAssertEqual(saved, [])
        XCTAssertEqual(beeps, 2)
    }

    func test_SR04_escapeKeepsTheOld() {
        record()
        key("\u{1b}", code: 53)
        key("k", code: 40, .command)
        XCTAssertFalse(recorder.recording)
        XCTAssertEqual(registered, [.default])
        XCTAssertEqual(saved, [])
    }
}
