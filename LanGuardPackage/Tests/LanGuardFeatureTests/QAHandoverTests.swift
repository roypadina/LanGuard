import Network
import XCTest
@testable import LanGuardFeature

/// The hand-over to the LAN while it waits for the internet, and the banner for Wi-Fi coming back (docs/qa/test-plan.md TE). Made-up
/// adapter names; the internet check, protection and Wi-Fi power are stand-ins, so nothing on this Mac is read or changed.
@MainActor
final class QAHandoverTests: QACase {
    private let suite = "qa.\(UUID())"
    private var wired: [String] = [], saved: Bool?
    private var asked: [Bool] = []  // Wi-Fi power set
    private var waiting: [CheckedContinuation<Bool, Never>] = []

    override func setUp() async throws {
        WiFiController.readPower = { _ in true }
        WiFiController.applyPower = { [unowned self] _, on in asked.append(on) }
    }

    override func tearDown() {
        MainActor.assumeIsolated {
            WiFiController.readPower = { _ in false }
            WiFiController.applyPower = { _, _ in }
            UserDefaults().removePersistentDomain(forName: suite)
        }
        super.tearDown()
    }

    private func settle() async { try? await Task.sleep(for: .milliseconds(100)) }

    /// A LAN that has not reached the internet yet: the hand-over waits and Wi-Fi is still on.
    private func waitingHandover(_ links: [String]) async -> (ToggleEngine, Handover) {
        let settings = AppSettings(defaults: UserDefaults(suiteName: suite)!)
        settings.notifyMovedToLAN = false
        let handover = Handover(settings: settings, protection: Protection(settings: settings))
        handover.reachable = { [unowned self] _ in await withCheckedContinuation { waiting.append($0) } }
        handover.settle = { nil }
        wired = links
        let engine = ToggleEngine(dependencies: .init(
            activeWiredNames: { [unowned self] in wired }, wifiTargets: { ["test-wifi"] },
            setWiFiPower: { on, names, _ in if !on { handover.toLAN(names, edge: false) { "Test LAN" } } },
            anyWiFiOn: { true }, autoEnabled: { true }, saveLastWired: { [unowned self] in saved = $0 },
            loadLastWired: { [unowned self] in saved }, lanGone: { handover.lanUnplugged() }))
        engine.evaluate()
        await settle()
        XCTAssertEqual(waiting.count, 1, "HARNESS: the hand-over waits")
        return (engine, handover)
    }

    private func lanAnswers() async {
        waiting.forEach { $0.resume(returning: true) }
        waiting = []
        await settle()
    }

    func test_TE06_lastLinkSwitchedOffEndsTheWaitingHandover() async {
        let (engine, handover) = await waitingHandover(["test0"])
        wired = []  // its switch is off
        engine.reapply()
        await lanAnswers()
        XCTAssertEqual(asked, [], "Wi-Fi must stay on")
        XCTAssertNil(handover.status)
    }

    func test_TE07_anotherUsedLinkKeepsTheHandover() async {
        let (engine, _) = await waitingHandover(["test0", "test2"])
        wired = ["test2"]
        engine.reapply()
        await settle()
        await lanAnswers()
        XCTAssertEqual(asked, [false])
    }

    func test_TE08_bannerWithTheCableStillIn() {
        XCTAssertEqual(AppModel.wifiBackBody(ok: true, cableIn: true), "Wi-Fi turned back on.")
        XCTAssertEqual(AppModel.wifiBackBody(ok: false, cableIn: true), "Turn Wi-Fi on from Control Center.")
        XCTAssertEqual(AppModel.wifiBackBody(ok: true, cableIn: false), "Wired LAN disconnected — Wi-Fi turned back on.")
        XCTAssertEqual(AppModel.wifiBackBody(ok: false, cableIn: false), "Wired LAN disconnected — turn Wi-Fi on from Control Center.")
    }
}
