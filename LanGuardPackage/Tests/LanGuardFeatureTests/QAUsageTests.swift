import XCTest
import AppKit
@testable import LanGuardFeature

@MainActor
final class QAUsageTests: QACase {
    private var oldSlug = ""
    private var hadInstallID = true
    private let installKey = "usageDataInstallID"  // UsageData.installKey is private

    override func setUp() {
        super.setUp()
        oldSlug = UsageData.slug
        // Under swift test, .standard is the xctest domain, not com.roy.languard; still remove the key we cause.
        hadInstallID = UserDefaults.standard.object(forKey: installKey) != nil
    }

    override func tearDown() {
        MainActor.assumeIsolated {
            UsageData.slug = oldSlug
            if !hadInstallID { UserDefaults.standard.removeObject(forKey: installKey) }
        }
        super.tearDown()
    }

    func test_UD01_otherAppsSortedUniqueKnownAndNotOwn() {
        let known = Set(UsageData.padinaApps.values)
        var log = ""
        for slug in known.sorted() + [""] {
            UsageData.slug = slug
            let r = UsageData.otherApps()
            log += "slug=\(slug.isEmpty ? "(empty)" : slug) -> \(r)\n"
            XCTAssertEqual(r, r.sorted(), slug)
            XCTAssertEqual(Set(r).count, r.count, "duplicates for \(slug)")
            XCTAssertTrue(Set(r).isSubset(of: known), slug)
            XCTAssertFalse(r.contains(slug), "own slug \(slug) listed")
        }
        UsageData.slug = ""
        let installed = UsageData.otherApps()
        evidence("given-slugs.txt", known.sorted().joined(separator: "\n"))
        evidence("then-results.txt", log + "installed here (slug empty): \(installed)")
    }

    func test_UD02_reportOtherAppsIsExactlyInstalledFixedList() throws {
        UsageData.slug = "languard"
        let want = UsageData.padinaApps.filter {
            $0.value != "languard" && NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0.key) != nil
        }.map(\.value).sorted()
        let finderInstalled = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.finder") != nil
        let report = UsageData.report(installDate: nil, settings: [:], counts: [:], now: Date())
        let got = try XCTUnwrap(report["otherApps"] as? [String], "otherApps missing or not [String]")
        XCTAssertTrue(finderInstalled, "HARNESS: control id com.apple.finder not found")
        XCTAssertEqual(got, want)
        XCTAssertFalse(got.contains("finder"))
        XCTAssertTrue(got.allSatisfy { !$0.contains(".") })
        XCTAssertTrue(JSONSerialization.isValidJSONObject(report))
        let body = String(decoding: try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]), as: UTF8.self)
        for id in UsageData.padinaApps.keys { XCTAssertFalse(body.contains(id), "bundle id \(id) leaked") }
        XCTAssertFalse(body.contains("com.apple"))
        evidence("given-oracle.txt", "oracle slugs: \(want)\ncontrol com.apple.finder installed: \(finderInstalled)")
        evidence("then-body.json", body)
    }

    func test_UD03_padinaAppsMatchRelayList() {
        // Copied from app-feedback-relay src/worker.js PADINA_APPS (repo HEAD c0dc425, 2026-12-18). Re-diff on release.
        let relay: Set<String> = ["agentreminders", "agentsmessager", "agentsmonitor", "agentssessionhopper", "keycut", "languard",
                                  "maccyplus", "meetalert", "ntfybar", "obsidianvaultgitwatcher", "pullping", "smarthiddenbar",
                                  "vaultbar", "windoworganizer"]
        let app = Set(UsageData.padinaApps.values)
        evidence("given-relay.txt", relay.sorted().joined(separator: "\n"))
        evidence("then-diff.txt", "only in app: \(app.subtracting(relay).sorted())\nonly in relay: \(relay.subtracting(app).sorted())")
        XCTAssertEqual(app, relay)
        XCTAssertEqual(Set(UsageData.padinaApps.keys).count, UsageData.padinaApps.count)
        XCTAssertEqual(UsageData.padinaApps.count, app.count, "duplicate slug")
        for s in app { XCTAssertNotNil(s.range(of: "^[a-z0-9][a-z0-9-]{0,39}$", options: .regularExpression), s) }
        UsageData.slug = ""
        XCTAssertLessThanOrEqual(UsageData.otherApps().count, relay.count)
    }

    func test_FB01_bugTitleHintIsGeneric() {
        let bug = FeedbackKind.bug.titlePrompt, feature = FeedbackKind.feature.titlePrompt
        evidence("then-prompts.txt", "bug: \(bug)\nfeature: \(feature)")
        XCTAssertEqual(bug, "Short summary of the problem")
        XCTAssertEqual(feature, "Short summary of the idea")
        XCTAssertFalse(bug.contains("\"")); XCTAssertFalse(bug.contains("“")); XCTAssertFalse(bug.contains("'"))
        for w in ["zoom", "meeting", "alert"] { XCTAssertFalse(bug.lowercased().contains(w), w) }
    }
}
