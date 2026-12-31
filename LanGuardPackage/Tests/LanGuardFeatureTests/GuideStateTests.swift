import Foundation
import XCTest
@testable import LanGuardFeature  // apps: @testable import <the app target>

/// GuideKit's version logic (spec §3.5 matrix) with made-up pages and a throwaway UserDefaults suite.
final class GuideStateTests: XCTestCase {
    private struct Page: GuideStamped, Equatable {
        let id: String
        let introduced: String
        var updated: String?
    }

    private let A = Page(id: "A", introduced: "0.5.0")
    private let B = Page(id: "B", introduced: "0.5.0", updated: "0.7.0")
    private let C = Page(id: "C", introduced: "0.6.0")
    private let D = Page(id: "D", introduced: "0.8.0")
    private var news: [Page] { [D, C, B, A] }  // source order differs from version order on purpose
    private var suites: [String] = []

    private func store(seen: String? = nil, tourDue: Bool = false) -> GuideStore {
        let name = "guide-tests-\(UUID().uuidString)"
        suites.append(name)
        let s = GuideStore(UserDefaults(suiteName: name)!)
        if let seen { s.newsSeenVersion = seen; s.tourDue = tourDue }
        return s
    }

    override func tearDown() {
        suites.forEach { UserDefaults().removePersistentDomain(forName: $0) }
    }

    private func plan(_ s: GuideStore, _ cur: String, news: [Page]? = nil, existing: Bool = false, quiet: Bool = false) -> GuidePlan<Page> {
        GuideSchedule.plan(s, news: news ?? self.news, current: cur, existingInstall: existing, quietLaunch: quiet)
    }

    func test_1_freshInstall_tourOnce() {
        let s = store()
        XCTAssertEqual(plan(s, "0.8.0"), .tour)
        XCTAssertTrue(s.tourDue)
        XCTAssertEqual(s.newsSeenVersion, "0.8.0")
        // 1a: not closed (quit, or Welcome still up); the stored answer wins over a later input
        XCTAssertEqual(plan(s, "0.8.0", existing: true), .tour)
        // 1b: still not closed, then an update with a page: the tour, and after it nothing is pending
        let E = Page(id: "E", introduced: "0.9.0")
        XCTAssertEqual(plan(s, "0.9.0", news: news + [E]), .tour)
        GuideSchedule.closedTour(s, current: "0.9.0")
        XCTAssertFalse(s.tourDue)
        XCTAssertEqual(s.tourSeenVersion, "0.9.0")
        XCTAssertEqual(plan(s, "0.9.0", news: news + [E]), .nothing)
    }

    func test_1c_freshInstall_loginLaunch_waits() {
        let s = store()
        XCTAssertEqual(plan(s, "0.8.0", quiet: true), .nothing)
        XCTAssertTrue(s.tourDue)
        XCTAssertEqual(plan(s, "0.8.0"), .tour)  // the next launch the user makes
    }

    func test_2_existingInstall_adoptionPages_neverTheTour() {
        let s = store()
        let G = Page(id: "G", introduced: "0.8.0")
        XCTAssertEqual(plan(s, "0.8.0", news: [G, D], existing: true), .news(GuideBatch(pages: [G, D], from: "0", through: "0.8.0")))
        XCTAssertFalse(s.tourDue)
        XCTAssertEqual(s.newsSeenVersion, "0")
        XCTAssertEqual([G, D].map { GuideSchedule.badge($0, seen: "0") }, [.new("0.8.0"), .new("0.8.0")])
    }

    func test_3to8_versionMath() {
        // 3: 0.4 → 0.8 (versions skipped): all four, by badge version, source order inside one (B before A); B is new here
        XCTAssertEqual(plan(store(seen: "0.4.0"), "0.8.0"), .news(GuideBatch(pages: [B, A, C, D], from: "0.4.0", through: "0.8.0")))
        XCTAssertEqual(GuideSchedule.badge(B, seen: "0.4.0"), .new("0.5.0"))
        XCTAssertEqual(GuideSchedule.pending(news, seen: "0.4.0", current: "0.8.0").map { GuideSchedule.badge($0, seen: "0.4.0").version },
                       ["0.5.0", "0.5.0", "0.6.0", "0.8.0"])
        // 4: 0.6 → 0.8: B as updated (with its changed line), then D
        XCTAssertEqual(GuideSchedule.pending(news, seen: "0.6.0", current: "0.8.0"), [B, D])
        XCTAssertEqual(GuideSchedule.badge(B, seen: "0.6.0"), .updated("0.7.0"))
        // 5, 6, 7
        XCTAssertEqual(GuideSchedule.pending(news, seen: "0.7.0", current: "0.8.0"), [D])
        XCTAssertEqual(plan(store(seen: "0.8.0"), "0.8.0"), .nothing)
        let s7 = store(seen: "0.8.0")
        XCTAssertEqual(plan(s7, "0.8.1"), .nothing)
        XCTAssertEqual(s7.newsSeenVersion, "0.8.1")
        // 8: numbers, not strings
        let E = Page(id: "E", introduced: "0.10.0")
        XCTAssertEqual(plan(store(seen: "0.9.0"), "0.10.0", news: news + [E]), .news(GuideBatch(pages: [E], from: "0.9.0", through: "0.10.0")))
    }

    func test_9_downgrade_10_preRelease() {
        let s = store(seen: "0.8.0")
        XCTAssertEqual(plan(s, "0.6.0"), .nothing)
        XCTAssertEqual(s.newsSeenVersion, "0.8.0")
        XCTAssertEqual(plan(s, "0.8.0"), .nothing)
        let beta = store(seen: "0.7.0")
        XCTAssertEqual(plan(beta, "0.8.0-beta.1"), .news(GuideBatch(pages: [D], from: "0.7.0", through: "0.8.0-beta.1")))
        GuideSchedule.closedNews(beta, batch: GuideSchedule.pendingNews(beta, news: news, current: "0.8.0-beta.1"))
        XCTAssertEqual(plan(beta, "0.8.0"), .nothing)
    }

    func test_11_oldSettingOffIgnored_12_loginLaunch_13_skip() {
        let off = store(seen: "0.4.0")
        off.defaults.set(false, forKey: "guide.autoShowNews")  // left by the Settings switch removed in 1.1.4
        if case let .news(batch) = plan(off, "0.8.0") { XCTAssertEqual(batch.pages.count, 4) } else { XCTFail("What's New is always on") }
        XCTAssertEqual(GuideSchedule.pendingNews(off, news: news, current: "0.8.0").pages.count, 4)  // the menus' "New" badge
        let manual = GuideSchedule.manual(off, news: news, current: "0.8.0")
        XCTAssertEqual(manual.pages.count, 4)
        GuideSchedule.closedNews(off, batch: manual)  // 13: Skip on page 1 of 4 marks all 4
        XCTAssertTrue(GuideSchedule.pendingNews(off, news: news, current: "0.8.0").isEmpty)

        let quiet = store(seen: "0.4.0")
        XCTAssertEqual(plan(quiet, "0.8.0", quiet: true), .nothing)
        XCTAssertEqual(quiet.newsSeenVersion, "0.4.0")  // pending stays
        if case let .news(batch) = plan(quiet, "0.8.0") { XCTAssertEqual(batch.pages.count, 4) } else { XCTFail("user launch shows the pages") }
    }

    func test_15_next_16_removed_18_manualFallback() {
        let F = Page(id: "F", introduced: "NEXT")
        XCTAssertEqual(GuideSchedule.pending(news + [F], seen: "0.4.0", current: "0.8.0").count, 4)  // NEXT is in no batch
        XCTAssertFalse(F.isReleased)
        XCTAssertEqual(GuideSchedule.pending([A, C], seen: "0.4.0", current: "0.8.0"), [A, C])  // a removed page is simply gone
        // 18: nothing pending → the last batch shown, else the newest stamp
        let s = store(seen: "0.8.0")
        s.newsFrom = "0.6.0"
        XCTAssertEqual(GuideSchedule.manual(s, news: news, current: "0.8.0").pages, [B, D])
        let fresh = store(seen: "0.8.0")
        XCTAssertEqual(GuideSchedule.manual(fresh, news: news, current: "0.8.0").pages, [D])
    }

    private func changelog(_ count: Int) -> Changelog {
        Changelog((1...count).reversed().map { "## [1.\($0)] - 2026-01-01\n\n- Change \($0)." }.joined(separator: "\n\n"))
    }

    func test_summaryRangesAndMissingLog() {
        let pages = [Page(id: "first", introduced: "1.1"), Page(id: "second", introduced: "1.2")]
        let changelog = changelog(2)
        XCTAssertTrue(GuideSchedule.batch(pages, from: "1.2", through: "1.2", changelog: changelog).isEmpty)
        XCTAssertNil(GuideSchedule.batch(pages, from: "1.1", through: "1.2", changelog: changelog).summary)
        XCTAssertNil(GuideSchedule.batch(pages, from: "0", through: "1.2", changelog: changelog).summary)
        XCTAssertNil(GuideSchedule.batch(pages, from: "1.0", through: "1.2", changelog: nil).summary)
        let summaryOnly = GuideSchedule.batch([] as [Page], from: "1.0", through: "1.2-beta.1", changelog: changelog)
        XCTAssertFalse(summaryOnly.isEmpty)
        XCTAssertEqual(summaryOnly.summary?.sections.map(\.version), ["1.2", "1.1"])
    }

    func test_pruningUsesStampAndKeepsUnlistedPictures() {
        let pictures = (1...15).map { Page(id: "p\($0)", introduced: "1.\($0)") }
        let lateStamp = Page(id: "updated", introduced: "1.1", updated: "1.14")
        let missing = Page(id: "unlisted", introduced: "1.4.1")
        let result = GuideSchedule.batch([lateStamp, missing] + pictures, from: "1.0", through: "1.15", changelog: changelog(15))
        XCTAssertEqual(result.summary?.sections.count, 15)
        XCTAssertEqual(Set(result.pages.map(\.id)), ["unlisted", "p12", "p13", "p14", "updated", "p15"])
    }

    func test_batchReplayAndManualTour() {
        let changelog = changelog(3)
        let s = store(seen: "1.0")
        let pending = GuideSchedule.pendingNews(s, news: [] as [Page], current: "1.3", changelog: changelog)
        XCTAssertEqual(pending.summary?.sections.count, 3)
        XCTAssertEqual(GuideSchedule.plan(s, news: [] as [Page], current: "1.3", existingInstall: true,
                                          quietLaunch: true, changelog: changelog), .nothing)
        GuideSchedule.closedTour(s, current: "1.3", consumeNews: false)
        XCTAssertEqual(s.newsSeenVersion, "1.0")
        XCTAssertEqual(GuideSchedule.manual(s, news: [] as [Page], current: "1.3", changelog: changelog), pending)
        GuideSchedule.closedNews(s, batch: pending)
        XCTAssertEqual(GuideSchedule.manual(s, news: [] as [Page], current: "1.3", changelog: changelog), pending)

        let downgraded = GuideSchedule.manual(s, news: [] as [Page], current: "1.2", changelog: changelog)
        XCTAssertEqual(downgraded.through, "1.2")
        XCTAssertEqual(downgraded.summary?.sections.map(\.version), ["1.2", "1.1"])
        GuideSchedule.closedNews(s, batch: downgraded)
        XCTAssertEqual(s.newsSeenVersion, "1.3")
        XCTAssertEqual(s.newsThrough, "1.3")

        _ = GuideSchedule.plan(s, news: [] as [Page], current: "1.5", existingInstall: true, quietLaunch: false)
        XCTAssertEqual(s.newsSeenVersion, "1.5")
        XCTAssertEqual(GuideSchedule.manual(s, news: [] as [Page], current: "1.5", changelog: self.changelog(5)), pending)
    }

    func test_17_parsing() {
        XCTAssertEqual(GuideVersion("1.2"), GuideVersion("1.2.0"))
        XCTAssertEqual(GuideVersion("v1.2.0"), GuideVersion("1.2.0"))
        XCTAssertEqual(GuideVersion("1.2.0-beta.1"), GuideVersion("1.2.0"))
        XCTAssertGreaterThan(GuideVersion("0.10.0")!, GuideVersion("0.9.0")!)
        XCTAssertNil(GuideVersion("NEXT"))
        XCTAssertNil(GuideVersion(""))
    }
}
