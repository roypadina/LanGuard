import AppKit
import SwiftUI
import XCTest
@testable import LanGuardFeature

/// Leaving the Switching page or the window ends a recording and keeps the old shortcut. No hotkey is registered for real.
@MainActor
final class ShortcutRecorderTests: XCTestCase {
    private let recorder = ShortcutRecorder.shared
    private var registered: [HotKeyCombo] = [], saved: [HotKeyCombo] = []

    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
        recorder.register = { [unowned self] in registered.append($0) }
        recorder.unregister = {}
    }

    override func tearDown() {
        recorder.cancel()
        recorder.register = HotKey.register
        recorder.unregister = HotKey.unregister
        super.tearDown()
    }

    private func record() { recorder.toggle(current: .default) { [unowned self] in saved.append($0) } }

    private func assertOldShortcutKept(line: UInt = #line) {
        XCTAssertFalse(recorder.recording, line: line)
        XCTAssertEqual(registered, [.default], line: line)
        XCTAssertEqual(saved, [], line: line)
    }

    func test_windowLeft() {
        record()
        XCTAssertTrue(recorder.recording)
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: nil)
        assertOldShortcutKept()
        NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: nil)
        recorder.cancel()
        assertOldShortcutKept()  // not recording: nothing more happens
    }

    func test_pageLeft() {
        let host = NSHostingView(rootView: AnyView(ConfigView(model: AppModel(), pane: .switching, adapters: [])))
        host.frame = NSRect(x: 0, y: 0, width: 584, height: 600)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)  // never shown
        window.isReleasedWhenClosed = false
        window.contentView = host
        func wait() { RunLoop.main.run(until: Date().addingTimeInterval(0.3)) }
        wait()
        record()
        host.rootView = AnyView(EmptyView())
        wait()
        assertOldShortcutKept()
        window.contentView = nil
    }
}
