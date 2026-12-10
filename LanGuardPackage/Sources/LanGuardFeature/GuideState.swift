// GuideKit 1.1.4 — vendored from finalize-app-release/references/guide-kit. Do not edit here.
// The guide + What's New version logic, pure Foundation. Identical in every app; no app code here.
import Foundation

/// A marketing version as numbers: "v1.2" == "1.2.0" == "1.2.0-beta.1" (a pre-release counts as its release).
/// "NEXT", "" or anything without a leading number does not parse: that page is unreleased.
struct GuideVersion: Comparable, Sendable {
    let parts: [Int]

    init?(_ text: String) {
        var t = Substring(text.trimmingCharacters(in: .whitespaces))
        if t.first == "v" || t.first == "V" { t = t.dropFirst() }
        if let cut = t.firstIndex(where: { $0 == "-" || $0 == "+" }) { t = t[..<cut] }
        let numbers = t.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !numbers.isEmpty, numbers.allSatisfy({ $0 != nil }) else { return nil }
        parts = numbers.compactMap { $0 }
    }

    private func padded(_ count: Int) -> [Int] { parts + Array(repeating: 0, count: max(0, count - parts.count)) }
    static func == (a: Self, b: Self) -> Bool {
        let n = max(a.parts.count, b.parts.count)
        return a.padded(n) == b.padded(n)
    }
    static func < (a: Self, b: Self) -> Bool {
        let n = max(a.parts.count, b.parts.count)
        return a.padded(n).lexicographicallyPrecedes(b.padded(n))
    }
}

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
        case let .new(v): "New in \(v)"
        case let .updated(v): "Updated in \(v)"
        }
    }
    var version: String {
        switch self {
        case let .new(v), let .updated(v): v
        }
    }
}

/// The kit's five UserDefaults keys: presentation state, not user data. The suite is injectable for tests.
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
    /// When the guide last opened by itself. Persisted: the support card's quiet day must survive a relaunch or hand-off.
    var autoOpenedAt: Date? {
        get { defaults.object(forKey: "guide.autoOpenedAt") as? Date }
        set { defaults.set(newValue, forKey: "guide.autoOpenedAt") }
    }
}

enum GuidePlan<Page: Equatable>: Equatable {
    case nothing, tour
    case news([Page], from: String)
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

    /// The launch plan. The first run's classification is written at once, before anything shows; a launch with
    /// nothing pending moves `newsSeenVersion` on.
    static func plan<P: GuideStamped & Equatable>(_ store: GuideStore, news: [P], current: String,
                                                  existingInstall: Bool, quietLaunch: Bool) -> GuidePlan<P> {
        if store.newsSeenVersion == nil {
            store.tourDue = !existingInstall
            store.newsSeenVersion = existingInstall ? "0" : current
        }
        if store.tourDue { return quietLaunch ? .nothing : .tour }
        let seen = store.newsSeenVersion ?? "0"
        let pages = pending(news, seen: seen, current: current)
        guard !pages.isEmpty else {
            store.newsSeenVersion = latest(seen, current)
            return .nothing
        }
        return quietLaunch ? .nothing : .news(pages, from: seen)
    }

    /// What the menus' "New" badge counts.
    static func pendingNews<P: GuideStamped>(_ store: GuideStore, news: [P], current: String) -> [P] {
        guard let seen = store.newsSeenVersion else { return [] }
        return pending(news, seen: seen, current: current)
    }

    /// Help › What's New: the pending pages; else the last batch shown; else the pages of the newest stamp.
    static func manual<P: GuideStamped>(_ store: GuideStore, news: [P], current: String) -> (pages: [P], from: String) {
        let seen = store.newsSeenVersion ?? current
        let waiting = pending(news, seen: seen, current: current)
        if !waiting.isEmpty { return (waiting, seen) }
        if let from = store.newsFrom {
            let last = pending(news, seen: from, current: seen)
            if !last.isEmpty { return (last, from) }
        }
        let released = news.filter(\.isReleased)
        guard let top = released.compactMap({ GuideVersion($0.stamp) }).max() else { return ([], seen) }
        return (released.filter { GuideVersion($0.stamp) == top }, seen)
    }

    /// The user closed the tour (Done, Skip, ✕, ⌘W, Esc).
    static func closedTour(_ store: GuideStore, current: String) {
        store.tourDue = false
        store.tourSeenVersion = current
        store.newsSeenVersion = latest(store.newsSeenVersion, current)
    }

    /// The user closed What's New: everything up to this version counts as seen.
    static func closedNews(_ store: GuideStore, from: String, current: String) {
        store.newsFrom = from
        store.newsSeenVersion = latest(store.newsSeenVersion, current)
    }

    /// A tour page opened again from Help: "New" / "Updated" since the user last closed the tour (nil = never closed).
    static func tourCapsule<P: GuideStamped>(_ page: P, tourSeen: String?) -> String? {
        guard let tourSeen, let seen = GuideVersion(tourSeen), let stamp = GuideVersion(page.stamp), stamp > seen else { return nil }
        return GuideVersion(page.introduced).map { $0 > seen } ?? false ? "New" : "Updated"
    }
}
