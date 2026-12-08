import AppKit
import XCTest
@testable import LanGuardFeature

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
}
