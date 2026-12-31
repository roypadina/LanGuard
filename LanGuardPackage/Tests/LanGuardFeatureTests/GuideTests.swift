import AppKit
import SwiftUI
import XCTest
@testable import LanGuardFeature  // apps: @testable import <the app target>

@MainActor
final class GuideTests: XCTestCase {
    private func key(_ code: UInt16) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                         characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)!
    }

    /// ← and → turn pages within the tour; Esc closes the window as the user's close.
    func test_keys() {
        let tour = Array(repeating: GuideApp.tour, count: 3).flatMap { $0 }  // at least three pages, whatever the app has
        let w = GuideWindow.make(pages: tour)
        XCTAssertEqual(w.model.pages.count, tour.count)
        w.keyDown(with: key(123))
        XCTAssertEqual(w.model.page, 0)
        for _ in 0..<(tour.count + 2) { w.keyDown(with: key(124)) }
        XCTAssertEqual(w.model.page, tour.count - 1)
        XCTAssertTrue(w.model.isLast)
        w.keyDown(with: key(123))
        XCTAssertEqual(w.model.page, tour.count - 2)
        let closed = expectation(forNotification: NSWindow.willCloseNotification, object: w)
        w.cancelOperation(nil)
        wait(for: [closed], timeout: 1)
        XCTAssertTrue(w.closedByUser)
        let quit = GuideWindow.make(pages: tour)
        quit.close()  // what quitting does: not the user's close, so not seen
        XCTAssertFalse(quit.closedByUser)
        let commandW = GuideWindow.make(pages: tour)
        commandW.performClose(nil)  // ✕ and ⌘W
        XCTAssertTrue(commandW.closedByUser)
    }

    func testSummaryIsOnePage() {
        let summary = sampleSummary(2)
        let w = GuideWindow.make(pages: GuideApp.news, isNews: true, summary: summary)
        XCTAssertEqual(w.model.count, GuideApp.news.count + 1)
        XCTAssertEqual(w.model.title(at: 0), summary.title)
        w.keyDown(with: key(124))
        XCTAssertEqual(w.model.pictureIndex(at: w.model.page), 0)
        w.keyDown(with: key(123))
        XCTAssertNil(w.model.pictureIndex(at: w.model.page))
        w.close()
        let solo = GuideWindow.make(pages: [], isNews: true, summary: summary)
        XCTAssertEqual(solo.model.count, 1)
        XCTAssertTrue(solo.model.isLast)
        solo.close()
    }

    func testSummaryScrollsWithKeyboard() throws {
        let window = GuideWindow.make(pages: [], isNews: true, summary: sampleSummary(15))
        defer { window.close() }
        window.setContentSize(NSSize(width: 560, height: 520))
        let content = try XCTUnwrap(window.contentView)
        content.layoutSubtreeIfNeeded()
        func findsScrollView(_ view: NSView) -> NSScrollView? {
            (view as? NSScrollView) ?? view.subviews.lazy.compactMap(findsScrollView).first
        }
        let scroll = try XCTUnwrap(findsScrollView(content))
        XCTAssertTrue(window.makeFirstResponder(scroll))
        let start = scroll.contentView.bounds.origin
        let pageDown = String(UnicodeScalar(NSPageDownFunctionKey)!)
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .function,
                                                 timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                                 characters: pageDown, charactersIgnoringModifiers: pageDown,
                                                 isARepeat: false, keyCode: 121))
        window.sendEvent(event)
        XCTAssertNotEqual(scroll.contentView.bounds.origin, start)
    }

    func testOffscreenRenders() throws {
        guard let folder = ProcessInfo.processInfo.environment["RENDER_KIT"] else { return }
        let directory = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (look, appearance, scheme) in [("light", NSAppearance.Name.aqua, ColorScheme.light),
                                           ("dark", .darkAqua, .dark)] {
            for count in [2, 15] {
                let model = GuideModel(pages: count == 2 ? GuideApp.news : [], isNews: true, summary: sampleSummary(count))
                let size = NSSize(width: 560, height: 520)
                let window = NSWindow(contentRect: NSRect(origin: CGPoint(x: -16_000, y: -16_000), size: size),
                                      styleMask: [.borderless], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.appearance = NSAppearance(named: appearance)
                let host = NSHostingView(rootView: GuideView(model: model, close: {})
                    .environment(\.colorScheme, scheme).environment(\.controlActiveState, .key).background(GuideApp.theme.window))
                window.contentView = host
                host.layoutSubtreeIfNeeded()
                let image = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: image)
                try XCTUnwrap(image.representation(using: .png, properties: [:]))
                    .write(to: directory.appendingPathComponent("summary-\(count)-\(look).png"))
                window.close()
            }
        }
    }

    private func sampleSummary(_ count: Int) -> GuideSummary {
        let sections = (1...count).reversed().map { version in
            ChangelogSection(version: "2.\(version).0", date: "2026-01-02",
                             body: "### Changed\n- The menu opens faster.\n- Choose which items appear in the list.\n\n### Fixed\n- Items stay selected after a refresh.")
        }
        return GuideSummary(from: "2.0.0", sections: sections)
    }

    /// The support card's quiet day is persisted (survives a relaunch or a hand-off to another copy).
    func test_quietForSupport_persisted() {
        let saved = GuideLauncher.store
        let store = GuideStore(UserDefaults(suiteName: "guide-quiet-\(UUID().uuidString)")!)
        GuideLauncher.store = store
        defer { GuideLauncher.store = saved }
        let now = Date()
        XCTAssertFalse(GuideLauncher.quietForSupport(now: now))
        store.autoOpenedAt = now.addingTimeInterval(-23 * 3600)
        XCTAssertTrue(GuideLauncher.quietForSupport(now: now))
        store.autoOpenedAt = now.addingTimeInterval(-25 * 3600)
        XCTAssertFalse(GuideLauncher.quietForSupport(now: now))
    }
}
