import XCTest
@testable import LanGuardFeature

/// `ToggleEngine.reapply()`, what a switch, Auto-Toggle and Back to LAN run (docs/qa/test-plan.md TE). Stand-ins only: no adapter,
/// Wi-Fi or saved setting of this Mac is read or changed.
final class QAToggleTests: QACase {
    private var wired: [String] = [], auto = true, saved: Bool?
    private var calls: [Bool] = []  // Wi-Fi power asked for

    private func engine() -> ToggleEngine {
        ToggleEngine(dependencies: .init(activeWiredNames: { [unowned self] in wired }, wifiTargets: { ["en0"] },
                                         setWiFiPower: { [unowned self] on, _, _ in calls.append(on) }, anyWiFiOn: { false },
                                         autoEnabled: { [unowned self] in auto }, saveLastWired: { [unowned self] in saved = $0 },
                                         loadLastWired: { [unowned self] in saved }))
    }

    func test_TE01_switchingOffTheHoldingAdapter() {
        wired = ["en7"]
        let engine = engine()
        engine.evaluate()
        wired = []  // its switch is off: no longer a used link
        engine.reapply()
        XCTAssertEqual(calls, [false, true])
        XCTAssertEqual(saved, false)
    }

    func test_TE02_switchFlippedRightAfterThePull() {
        saved = true
        let engine = engine()
        engine.reapply()   // the cable is out, the monitor has not said so yet
        engine.evaluate()  // now it does
        XCTAssertEqual(calls, [true])
        XCTAssertEqual(saved, false)
    }

    /// Also a launch with nothing saved: without a cable Wi-Fi is left alone.
    func test_TE03_noCableNoEdge() {
        for last in [false, nil] as [Bool?] {
            saved = last
            engine().reapply()
            XCTAssertEqual(calls, [])
            XCTAssertEqual(saved, false)
        }
    }

    func test_TE04_backToLANWithACable() {
        (saved, wired) = (true, ["en7"])
        engine().reapply()
        XCTAssertEqual(calls, [false])
        XCTAssertEqual(saved, true)
    }

    func test_TE05_autoOffNeverTouchesWiFi() {
        auto = false
        for last in [true, false, nil] as [Bool?] {
            for links in [[], ["en7"]] {
                (saved, wired) = (last, links)
                engine().reapply()
                XCTAssertEqual(saved, !links.isEmpty)
            }
        }
        XCTAssertEqual(calls, [])
    }
}
