import AppKit
import SwiftUI
import XCTest
@testable import LanGuardFeature

/// The app's guide pages (template: copy once, then fix the source path below) against the kit's rules: ids, stamps, copy lengths, pictures, the one-line source form the
/// release script reads, and text that fits its block.
@MainActor
final class GuideContentTests: XCTestCase {
    private var all: [GuidePage] { GuideApp.tour + GuideApp.news }

    func test_lists() {
        XCTAssertFalse(GuideApp.tour.isEmpty)
        XCTAssertLessThanOrEqual(GuideApp.news.count, 12)
        XCTAssertTrue(GuideApp.tour.allSatisfy { $0.list == .tour })
        XCTAssertTrue(GuideApp.news.allSatisfy { $0.list == .news })
        XCTAssertEqual(Set(GuideApp.tour.map(\.id)).count, GuideApp.tour.count)
        XCTAssertEqual(Set(GuideApp.news.map(\.id)).count, GuideApp.news.count)
        let tourIDs = Set(GuideApp.tour.map(\.id))
        XCTAssertTrue(GuideApp.news.allSatisfy { $0.guide.map(tourIDs.contains) ?? true }, "Show in Guide points at a tour page")
        XCTAssertEqual(Set(all.map(\.art)), Set(GuideArt.allCases), "every picture is used")
        XCTAssertNotNil(GuideVersion(GuideApp.reviewedFor))
    }

    func test_stampsAndCopy() {
        for page in all {
            for stamp in [page.introduced] + (page.updated.map { [$0] } ?? []) {
                XCTAssertTrue(stamp == "NEXT" || GuideVersion(stamp) != nil, "\(page.id): \(stamp)")
            }
            if let intro = GuideVersion(page.introduced), let updated = page.updated.flatMap(GuideVersion.init) {
                XCTAssertLessThanOrEqual(intro, updated, page.id)
            }
            XCTAssertEqual(page.changed != nil, page.updated != nil, "\(page.id): changed exactly when updated")
            XCTAssertLessThanOrEqual(page.title.count, 40, page.id)
            XCTAssertLessThanOrEqual(page.text.count, 240, page.id)
            XCTAssertLessThanOrEqual(page.changed?.count ?? 0, 90, page.id)
            XCTAssertFalse(page.picture.isEmpty, page.id)
        }
    }

    /// Each page opens with its list label, id and stamps on one line, as the release script greps them.
    func test_sourceForm() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/LanGuardFeature/GuideContent.swift")
        let source = try String(contentsOf: file, encoding: .utf8)
        let line = try NSRegularExpression(pattern: #"GuidePage\((tour|news): "([^"]+)", introduced: "[^"]+"(, updated: "[^"]+")?"#)
        let ids = line.matches(in: source, range: NSRange(source.startIndex..., in: source)).map {
            String(source[Range($0.range(at: 2), in: source)!])
        }
        XCTAssertEqual(ids, all.map(\.id))
        XCTAssertTrue(source.contains("static let reviewedFor = \"\(GuideApp.reviewedFor)\""))
    }

    /// The text block fits the space the window leaves (news pages measured with their badge and changed line).
    func test_textFits() {
        for page in all {
            let label = page.list == .news ? GuidePageLabel(badge: "Updated in 0.10.0", changed: page.changed) : GuidePageLabel(badge: "Updated")
            let view = NSHostingView(rootView: GuideText(page: page, label: label, isNews: page.list == .news)
                .frame(width: GuideText.area.width, alignment: .leading))
            XCTAssertLessThanOrEqual(view.fittingSize.height, GuideText.area.height, page.id)
        }
        // and the check can fail: a made-up page far over the copy limits does not fit
        let long = GuidePage(news: "too-long", introduced: "0.1.0", title: "A title", text: String(repeating: "Far too many words here. ", count: 30),
                             picture: "x", art: GuideArt.allCases[0], guide: GuideApp.tour[0].id)
        let view = NSHostingView(rootView: GuideText(page: long, label: GuidePageLabel(badge: "New in 0.1.0"), isNews: true)
            .frame(width: GuideText.area.width, alignment: .leading))
        XCTAssertGreaterThan(view.fittingSize.height, GuideText.area.height)
    }

    private func store(seen: String? = nil) -> GuideStore {
        let s = GuideStore(UserDefaults(suiteName: "guide-content-\(UUID().uuidString)")!)
        s.newsSeenVersion = seen
        return s
    }

    /// Pilot check 2: a dry upgrade with a real page stamped 0.1.1 over a user who saw 0.1.0.
    func test_dryUpgrade_realPage() {
        let s = store(seen: "0.1.0")
        let page = GuidePage(news: "dry-run", introduced: "0.1.1", title: "Try it", text: "Made up.", picture: "A picture.",
                             art: GuideArt.allCases[0], guide: GuideApp.tour[0].id)
        XCTAssertEqual(GuideSchedule.plan(s, news: [page], current: "0.1.1", existingInstall: false, quietLaunch: false),
                       .news(GuideBatch(pages: [page], from: "0.1.0", through: "0.1.1")))
        XCTAssertEqual(GuideSchedule.pendingNews(s, news: [page], current: "0.1.1").pages, [page])  // menu badge on
        XCTAssertEqual(GuideSchedule.badge(page, seen: "0.1.0").text, "New in 0.1.1")
    }
}
