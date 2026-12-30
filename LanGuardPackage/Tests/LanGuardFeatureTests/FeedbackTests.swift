import AppKit
import XCTest
@testable import LanGuardFeature

final class FeedbackPromptTests: XCTestCase {
    private let day: TimeInterval = 86400
    private let install = Date(timeIntervalSince1970: 1_800_000_000)

    private func may(_ s: FeedbackPromptState, days: Double, uses: Int = 20, other: Date? = nil) -> Bool {
        s.mayAsk(now: install.addingTimeInterval(days * day), installDate: install, uses: uses, otherCardShownAt: other)
    }

    func testFirstAskNeedsSevenDaysAndTenUses() {
        let s = FeedbackPromptState()
        XCTAssertFalse(may(s, days: 6.9))
        XCTAssertFalse(may(s, days: 8, uses: 9))
        XCTAssertTrue(may(s, days: 7, uses: 10))
    }

    func testSentBugHoldsTipAskUntilNewVersionOrThirtyDays() throws {
        var s = FeedbackPromptState()
        XCTAssertFalse(s.holdsSupportAsk(now: install, appVersion: "1.6.0"))
        s.recordBugSent(now: install, appVersion: "1.6.0")
        XCTAssertTrue(s.holdsSupportAsk(now: install.addingTimeInterval(29 * day), appVersion: "1.6.0"))
        XCTAssertFalse(s.holdsSupportAsk(now: install.addingTimeInterval(30 * day), appVersion: "1.6.0"))
        XCTAssertFalse(s.holdsSupportAsk(now: install.addingTimeInterval(day), appVersion: "1.6.1"))
        let decoded = try JSONDecoder().decode(FeedbackPromptState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(decoded, s)
        XCTAssertNil(try JSONDecoder().decode(FeedbackPromptState.self, from: Data("{}".utf8)).bugSentAt)
    }

    func testSixtyDaysBetweenAsksAndQuietAfterAnswers() {
        var s = FeedbackPromptState()
        let shown = install.addingTimeInterval(8 * day)
        s.recordShown(shown)
        s.record(.notNow, now: shown)
        XCTAssertFalse(may(s, days: 8 + 59))
        XCTAssertTrue(may(s, days: 8 + 60))
        s.record(.report(.bug), now: shown)
        XCTAssertFalse(may(s, days: 8 + 119))
        XCTAssertTrue(may(s, days: 8 + 120))
    }

    func testNeverIsForeverAndThreeAsksPerInstall() {
        var s = FeedbackPromptState()
        s.record(.never, now: install)
        XCTAssertFalse(may(s, days: 5000))
        s = FeedbackPromptState()
        for i in 0..<3 { s.recordShown(install.addingTimeInterval(Double(10 + i * 100) * day)) }
        XCTAssertFalse(may(s, days: 1000))
    }

    func testFourteenDaysAwayFromTheOtherCard() {
        let other = install.addingTimeInterval(10 * day)
        XCTAssertFalse(may(FeedbackPromptState(), days: 23.9, other: other))
        XCTAssertTrue(may(FeedbackPromptState(), days: 24, other: other))
    }

    func testLogLinesHideAddressesAndTheUserName() {
        let line = "protection: router 192.168.1.1@aa:bb:cc:dd:ee:ff via /Users/jane/Library/x en8"
        XCTAssertEqual(Log.redact(line), "protection: router <ip>@<mac> via /Users/<user>/Library/x en8")
    }

    func testGitHubFallbackStaysShortForHebrewAndEmoji() {
        let app = FeedbackApp(name: "LanGuard", slug: "languard", repo: "roypadina/LanGuard")
        let url = FeedbackClient.githubURL(app, kind: .bug, title: "באג", details: String(repeating: "רשת 🔌 ", count: 600), diagnostics: ["v1"])
        XCTAssertLessThanOrEqual(url.absoluteString.utf8.count, 6000)
        XCTAssertTrue(url.absoluteString.contains("what-happened="))
    }

    func testGitHubFallbackPrefillsTheTemplateField() {
        let app = FeedbackApp(name: "LanGuard", slug: "languard", repo: "roypadina/LanGuard")
        let url = FeedbackClient.githubURL(app, kind: .feature, title: "Zoom & Meet", details: "x", diagnostics: ["v1"])
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertEqual(items.first { $0.name == "template" }?.value, "feature_request.yml")
        XCTAssertEqual(items.first { $0.name == "title" }?.value, "Zoom & Meet")
        XCTAssertEqual(items.first { $0.name == "problem" }?.value, "x\n\nv1")
    }
}

@MainActor
final class UsageDataTests: XCTestCase {
    func testWelcomeHoldsUsageChecksAndKeepsOptOut() {
        let defaults = UserDefaults.standard
        let keys = ["usageDataEnabled", "usageDataInstallID", "usageDataCounts", "usageDataSentDay",
                    "usageDataLastReport", "usageDataRunning", "usageDataFirstSeen"]
        let saved = keys.map { defaults.object(forKey: $0) }
        let endpoint = UsageData.endpoint
        let blocked = UsageData.blocked
        defer {
            for (key, value) in zip(keys, saved) { defaults.set(value, forKey: key) }
            UsageData.endpoint = endpoint
            UsageData.blocked = blocked
        }
        _ = NSApplication.shared
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        UsageData.endpoint = { "http://127.0.0.1:8787" }
        UsageData.blocked = false
        UsageData.enabled = true
        for key in keys.dropFirst() { defaults.removeObject(forKey: key) }
        let now = Date()

        // With no first-seen date, an eligible check starts the grace period and cannot send.
        UsageData.holdUntilClosed(window)
        XCTAssertTrue(UsageData.awaitingWelcome)
        UsageData.sendIfDue(installDate: nil, settings: [:], now: now)
        XCTAssertNil(defaults.object(forKey: "usageDataFirstSeen"))
        window.close()
        XCTAssertFalse(UsageData.awaitingWelcome)
        UsageData.sendIfDue(installDate: nil, settings: [:], now: now)
        XCTAssertEqual(defaults.object(forKey: "usageDataFirstSeen") as? Date, now)

        UsageData.holdUntilClosed(window)
        UsageData.enabled = false
        window.close()
        XCTAssertFalse(UsageData.enabled)
        defaults.removeObject(forKey: "usageDataFirstSeen")
        UsageData.sendIfDue(installDate: nil, settings: [:], now: now)
        XCTAssertNil(defaults.object(forKey: "usageDataFirstSeen"))
    }

    func testNeverSendsOrCountsUnderXCTest() {
        XCTAssertTrue(UsageData.blocked)
    }

    /// The report is the whole list of what is ever sent: this pins its keys and the settings snapshot's values.
    func testReportHoldsOnlyTheDocumentedKeys() throws {
        let settings = AppModel().usageSettings()
        let report = UsageData.report(installDate: Date(timeIntervalSinceNow: -10 * 86400), settings: settings,
                                      counts: ["autoToLAN": 3], now: Date())
        XCTAssertEqual(Set(report.keys), ["app", "install", "day", "version", "build", "os", "arch", "lang",
                                          "installAge", "settings", "counts", "otherApps"])
        XCTAssertEqual(Set(settings.keys), ["autoToggle", "launchAtLogin", "menuIcon", "bannerToLAN", "bannerToWiFi",
                                            "progressPopup", "safeToUnplugAlert", "customShortcut", "protection",
                                            "helperInstalled", "protectedNetworks", "wiredTriggers", "virtualTriggers",
                                            "wiredExcluded", "wifiExcluded", "interfaceLabels", "debugLogging",
                                            "protectionOffNets"])
        XCTAssertEqual(report["installAge"] as? String, "8-30")
        XCTAssertTrue(settings.values.allSatisfy { $0.count <= 12 }, "settings carry enums/bools/buckets only")
    }

    func testBuckets() {
        XCTAssertEqual(UsageData.bucket(0), "0")
        XCTAssertEqual(UsageData.bucket(4), "3-5")
        XCTAssertEqual(UsageData.bucket(50), "11+")
    }
}
