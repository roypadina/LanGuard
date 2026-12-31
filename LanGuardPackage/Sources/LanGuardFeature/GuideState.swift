// GuideKit 1.2.0 — vendored from finalize-app-release/references/guide-kit. Do not edit here.
// The guide + What's New version logic, pure Foundation. Identical in every app; no app code here.
import Foundation

/// A page's version stamps: `introduced`, and `updated` once what it says changed. Its stamp is `updated ?? introduced`.
protocol GuideStamped {
    var introduced: String { get }
    var updated: String? { get }
}

extension GuideStamped {
    var stamp: String { updated ?? introduced }
    /// Released: the stamp parses ("NEXT" pages are in no automatic batch).
    var isReleased: Bool { GuideVersion(stamp) != nil }
}

/// What a news page says about itself for this user.
enum GuideBadge: Equatable, Sendable {
    case new(String), updated(String)
    var text: String {
        switch self {
        case let .new(v): String(localized: "New in \(v)")
        case let .updated(v): String(localized: "Updated in \(v)")
        }
    }
    var version: String {
        switch self {
        case let .new(v), let .updated(v): v
        }
    }
}

/// The kit's UserDefaults keys: presentation state, not user data. The suite is injectable for tests.
final class GuideStore: @unchecked Sendable {
    let defaults: UserDefaults
    init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }

    /// Set on the kit's first run: true for a fresh install; cleared when the user closes the tour.
    var tourDue: Bool {
        get { defaults.bool(forKey: "guide.tourDue") }
        set { defaults.set(newValue, forKey: "guide.tourDue") }
    }
    /// App version when the user last closed the tour; nil = never.
    var tourSeenVersion: String? {
        get { defaults.string(forKey: "guide.tourSeenVersion") }
        set { defaults.set(newValue, forKey: "guide.tourSeenVersion") }
    }
    /// Every news page stamped up to here is seen or skipped. Only ever goes up. nil = the kit has not run yet.
    var newsSeenVersion: String? {
        get { defaults.string(forKey: "guide.newsSeenVersion") }
        set { defaults.set(newValue, forKey: "guide.newsSeenVersion") }
    }
    /// The seen version before the last batch: lets Help › What's New show that batch again.
    var newsFrom: String? {
        get { defaults.string(forKey: "guide.newsFrom") }
        set { defaults.set(newValue, forKey: "guide.newsFrom") }
    }
    var newsThrough: String? {
        get { defaults.string(forKey: "guide.newsThrough") }
        set { defaults.set(newValue, forKey: "guide.newsThrough") }
    }
    /// When the guide last opened by itself. Persisted: the support card's quiet day must survive a relaunch or hand-off.
    var autoOpenedAt: Date? {
        get { defaults.object(forKey: "guide.autoOpenedAt") as? Date }
        set { defaults.set(newValue, forKey: "guide.autoOpenedAt") }
    }
}

struct GuideSummary: Equatable {
    let from: String
    let sections: [ChangelogSection]

    var title: String { String(localized: "\(sections.count) updates since \(from)") }
}

struct GuideBatch<Page> {
    let pages: [Page]
    let from: String
    let through: String
    var summary: GuideSummary? = nil
    var isEmpty: Bool { pages.isEmpty && summary == nil }
}

extension GuideBatch: Equatable where Page: Equatable {}

enum GuidePlan<Page: Equatable>: Equatable {
    case nothing, tour
    case news(GuideBatch<Page>)
}

/// The whole version logic (pure; state through `GuideStore`).
enum GuideSchedule {
    /// The higher of two versions; an unparsed `a` never wins.
    static func latest(_ a: String?, _ b: String) -> String {
        guard let a, let va = GuideVersion(a), let vb = GuideVersion(b) else { return b }
        return va > vb ? a : b
    }

    /// "New in X" while the user never had the feature (or the page was never updated), else "Updated in Y".
    static func badge<P: GuideStamped>(_ page: P, seen: String) -> GuideBadge {
        guard let updated = page.updated, let intro = GuideVersion(page.introduced),
              let s = GuideVersion(seen), s >= intro else { return .new(page.introduced) }
        return .updated(updated)
    }

    /// News pages for a user who has seen up to `seen`, running `current`: `seen < stamp <= current`, released only,
    /// ordered by the version in their badge, source order inside one version.
    static func pending<P: GuideStamped>(_ news: [P], seen: String, current: String) -> [P] {
        guard let cur = GuideVersion(current) else { return [] }
        let s = GuideVersion(seen) ?? GuideVersion("0")!
        let hits = news.enumerated().filter { _, page in GuideVersion(page.stamp).map { s < $0 && $0 <= cur } ?? false }
        return hits.sorted { a, b in
            let va = GuideVersion(badge(a.element, seen: seen).version), vb = GuideVersion(badge(b.element, seen: seen).version)
            return va == vb ? a.offset < b.offset : (va ?? s) < (vb ?? s)
        }.map(\.element)
    }

    static func batch<P: GuideStamped>(_ news: [P], from: String, through: String,
                                       changelog: Changelog?) -> GuideBatch<P> {
        let pages = pending(news, seen: from, current: through)
        guard let lower = GuideVersion(from), lower > GuideVersion("0")!,
              let sections = changelog?.sections(newerThan: from, upTo: through), sections.count >= 2 else {
            return GuideBatch(pages: pages, from: from, through: through)
        }

        let listed = sections.compactMap { GuideVersion($0.version) }
        let covered = pages.indices.filter { index in
            GuideVersion(pages[index].stamp).map(listed.contains) ?? false
        }
        let newest = covered.sorted { a, b in
            let first = GuideVersion(pages[a].stamp)!, second = GuideVersion(pages[b].stamp)!
            return first == second ? a < b : first > second
        }.prefix(5)
        let omitted = Set(covered).subtracting(newest)
        return GuideBatch(pages: pages.enumerated().filter { !omitted.contains($0.offset) }.map(\.element),
                          from: from, through: through, summary: GuideSummary(from: from, sections: sections))
    }

    static func plan<P: GuideStamped & Equatable>(_ store: GuideStore, news: [P], current: String,
                                                  existingInstall: Bool, quietLaunch: Bool,
                                                  changelog: Changelog? = nil) -> GuidePlan<P> {
        if store.newsSeenVersion == nil {
            store.tourDue = !existingInstall
            store.newsSeenVersion = existingInstall ? "0" : current
        }
        if store.tourDue { return quietLaunch ? .nothing : .tour }
        let waiting = pendingNews(store, news: news, current: current, changelog: changelog)
        guard !waiting.isEmpty else {
            // One release without a page: not shown, so not seen. The next one lists both.
            if let seen = store.newsSeenVersion, let lower = GuideVersion(seen), lower > GuideVersion("0")!,
               changelog?.sections(newerThan: seen, upTo: current).isEmpty == false { return .nothing }
            if store.newsThrough == nil, store.newsFrom != nil {
                // Freeze the legacy replay bound before advancing seen through a release with nothing to show.
                store.newsThrough = store.newsSeenVersion
            }
            store.newsSeenVersion = latest(store.newsSeenVersion, current)
            return .nothing
        }
        return quietLaunch ? .nothing : .news(waiting)
    }

    static func pendingNews<P: GuideStamped>(_ store: GuideStore, news: [P], current: String,
                                             changelog: Changelog? = nil) -> GuideBatch<P> {
        batch(news, from: store.newsSeenVersion ?? current, through: current, changelog: changelog)
    }

    static func manual<P: GuideStamped>(_ store: GuideStore, news: [P], current: String,
                                        changelog: Changelog? = nil) -> GuideBatch<P> {
        let waiting = pendingNews(store, news: news, current: current, changelog: changelog)
        if !waiting.isEmpty { return waiting }
        guard let running = GuideVersion(current) else { return waiting }
        if let from = store.newsFrom,
           let upper = store.newsThrough ?? store.newsSeenVersion, let version = GuideVersion(upper) {
            let last = batch(news, from: from, through: version <= running ? upper : current, changelog: changelog)
            if !last.isEmpty { return last }
        }
        let released = news.filter { page in GuideVersion(page.stamp).map { $0 <= running } ?? false }
        guard let top = released.compactMap({ GuideVersion($0.stamp) }).max() else { return waiting }
        return GuideBatch(pages: released.filter { GuideVersion($0.stamp) == top }, from: waiting.from, through: current)
    }

    static func closedTour(_ store: GuideStore, current: String, consumeNews: Bool = true) {
        store.tourDue = false
        store.tourSeenVersion = current
        if consumeNews { store.newsSeenVersion = latest(store.newsSeenVersion, current) }
    }

    static func closedNews<P>(_ store: GuideStore, batch: GuideBatch<P>) {
        guard let upper = GuideVersion(batch.through),
              store.newsSeenVersion.flatMap(GuideVersion.init).map({ $0 < upper }) ?? true else { return }
        store.newsFrom = batch.from
        store.newsThrough = batch.through
        store.newsSeenVersion = batch.through
    }

    /// A tour page opened again from Help: "New" / "Updated" since the user last closed the tour (nil = never closed).
    static func tourCapsule<P: GuideStamped>(_ page: P, tourSeen: String?) -> String? {
        guard let tourSeen, let seen = GuideVersion(tourSeen), let stamp = GuideVersion(page.stamp), stamp > seen else { return nil }
        return GuideVersion(page.introduced).map { $0 > seen } ?? false ? String(localized: "New") : String(localized: "Updated")
    }
}
