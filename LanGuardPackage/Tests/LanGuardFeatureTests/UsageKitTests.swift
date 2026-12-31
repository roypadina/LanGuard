import XCTest
@testable import LanGuardFeature

/// The kit's install-source, Sparkle and launch counters (same file in every app that has usage data).
@MainActor
final class UsageKitTests: XCTestCase {
    func testInstallSource() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let apps = root.appendingPathComponent("Applications"), room = root.appendingPathComponent("Caskroom")
        let app = apps.appendingPathComponent("Some.app")
        try fm.createDirectory(at: app, withIntermediateDirectories: true)
        try fm.createDirectory(at: room.appendingPathComponent("some/1.0"), withIntermediateDirectories: true)
        XCTAssertEqual(UsageData.installSource(app: app, sandboxed: false, caskrooms: [room.path]), "other")
        XCTAssertEqual(UsageData.installSource(app: app, sandboxed: true, caskrooms: ["/nonexistent"]), "unknown")
        try fm.createSymbolicLink(atPath: room.appendingPathComponent("some/1.0/Some.app").path, withDestinationPath: app.path)
        XCTAssertEqual(UsageData.installSource(app: app, sandboxed: false, caskrooms: [room.path]), "brew")
        XCTAssertEqual(UsageData.installSource(app: app, sandboxed: true, caskrooms: [room.path]), "brew")
        XCTAssertEqual(UsageData.installSource(app: URL(fileURLWithPath: "/Applications/NotInAnyCaskroom.app"), sandboxed: false,
                                               caskrooms: [room.path]), "direct")
    }

    func testUpdateSettings() throws {
        let name = "usage-kit-\(UUID().uuidString)"
        let d = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { d.removePersistentDomain(forName: name) }
        XCTAssertEqual(UsageData.updateSettings(info: [:], defaults: d, sparkle: false), ["updateChecks": "none"])
        XCTAssertEqual(UsageData.updateSettings(info: [:], defaults: d, sparkle: true),
                       ["updateChecks": "unset", "autoInstall": "false", "skippedVersion": "false"])
        XCTAssertEqual(UsageData.updateSettings(info: ["SUEnableAutomaticChecks": true], defaults: d, sparkle: true)["updateChecks"], "rightAway")
        d.set(604_800, forKey: "SUScheduledCheckInterval")
        XCTAssertEqual(UsageData.updateSettings(info: ["SUEnableAutomaticChecks": true], defaults: d, sparkle: true)["updateChecks"], "weekly")
        d.set(true, forKey: "updates.quiet")
        XCTAssertEqual(UsageData.updateSettings(info: ["SUEnableAutomaticChecks": true], defaults: d, sparkle: true)["updateChecks"], "quiet")
        d.set(0, forKey: "SUScheduledCheckInterval")
        XCTAssertEqual(UsageData.updateSettings(info: ["SUEnableAutomaticChecks": true], defaults: d, sparkle: true)["updateChecks"], "never")
        d.removeObject(forKey: "SUScheduledCheckInterval")
        d.set(false, forKey: "SUEnableAutomaticChecks")
        d.set(true, forKey: "SUAutomaticallyUpdate")
        d.set("1.2.3", forKey: "SUSkippedVersion")
        XCTAssertEqual(UsageData.updateSettings(info: ["SUEnableAutomaticChecks": true], defaults: d, sparkle: true),
                       ["updateChecks": "never", "autoInstall": "true", "skippedVersion": "true"])
    }

    func testLaunchCounts() {
        XCTAssertEqual(UsageData.launchCounts(wasRunning: false), ["launches"])
        XCTAssertEqual(UsageData.launchCounts(wasRunning: true), ["launches", "uncleanExits"])
    }

    func testKitValuesFitTheRelay() {
        let ok = try! NSRegularExpression(pattern: "^[A-Za-z0-9+.-]{1,16}$")
        for v in UsageData.kitSettings().values {
            XCTAssertNotNil(ok.firstMatch(in: v, range: NSRange(v.startIndex..., in: v)), v)
        }
    }
}
