// GuideKit 1.2.0 — vendored from finalize-app-release/references/guide-kit. Do not edit here.
// The guide + What's New window and launcher (AppKit + SwiftUI). Identical in every app: names only the kit's own
// types, the shared look and the app's `GuideApp`, `GuideArt` and `GuidePicture` (GuideContent.swift). No app code here.
import OSLog
import PadinaDesignSystem
import SwiftUI

/// One page of the tour (the guide for new users) or of the news (What's New after updates). The initializer label
/// says which list it is for; its value is the id. Stamps: `introduced`, and `updated` + one `changed` line when what
/// the page says changed. "NEXT" until the release that ships it.
struct GuidePage: Identifiable, Equatable, GuideStamped {
    enum List: Equatable, Sendable { case tour, news }
    let list: List
    let id: String
    let introduced: String
    var updated: String?
    var changed: String?
    let title: String
    let text: String
    let picture: String  // the picture's one-line VoiceOver label
    let art: GuideArt
    var guide: String?  // news only: the tour page that says more (Show in Guide)

    init(tour id: String, introduced: String, updated: String? = nil, changed: String? = nil,
         title: String, text: String, picture: String, art: GuideArt) {
        (list, self.id, self.introduced, self.updated, self.changed) = (.tour, id, introduced, updated, changed.map(Self.pageText))
        (self.title, self.text, self.picture, self.art, guide) = (Self.pageText(title), Self.pageText(text), Self.pageText(picture), art, nil)
    }

    init(news id: String, introduced: String, updated: String? = nil, changed: String? = nil,
         title: String, text: String, picture: String, art: GuideArt, guide: String? = nil) {
        (list, self.id, self.introduced, self.updated, self.changed) = (.news, id, introduced, updated, changed.map(Self.pageText))
        (self.title, self.text, self.picture, self.art, self.guide) = (Self.pageText(title), Self.pageText(text), Self.pageText(picture), art, guide)
    }

    private static func pageText(_ text: String) -> String {
        Bundle.main.localizedString(forKey: text, value: text, table: nil)
    }
}

/// What one page shows above its title: a news badge ("New in 0.2.0") or a tour capsule ("New"), and for an updated
/// news page its `changed` line.
struct GuidePageLabel: Equatable {
    var badge: String?
    var changed: String?
}

@MainActor
final class GuideModel: ObservableObject {
    @Published var page = 0
    private(set) var forward = true  // which way the pages slide
    let pages: [GuidePage]
    let labels: [GuidePageLabel]
    let isNews: Bool
    let summary: GuideSummary?

    init(pages: [GuidePage], labels: [GuidePageLabel]? = nil, isNews: Bool = false, summary: GuideSummary? = nil) {
        self.pages = pages
        self.summary = summary
        self.labels = labels ?? pages.map { _ in GuidePageLabel() }
        self.isNews = isNews
    }

    private var summaryCount: Int { summary == nil ? 0 : 1 }
    var count: Int { pages.count + summaryCount }
    var isLast: Bool { page == count - 1 }
    func pictureIndex(at index: Int) -> Int? { index < summaryCount ? nil : index - summaryCount }
    func title(at index: Int) -> String {
        pictureIndex(at: index).map { pages[$0].title } ?? summary?.title ?? ""
    }
    func next() { go(to: page + 1) }
    func back() { go(to: page - 1) }
    func go(to index: Int) {
        let target = min(max(index, 0), max(0, count - 1))
        forward = target >= page
        page = target
    }
}

@MainActor
final class GuideWindow: NSWindow {
    private(set) var model = GuideModel(pages: [])
    private static var shown: GuideWindow?
    static var isShowing: Bool { shown?.isVisible == true }

    /// Help › <App> Guide, the ? buttons: the tour, at a page when asked (Show in Guide).
    static func showTour(at id: String? = nil) {
        let store = GuideLauncher.store
        let labels = GuideApp.tour.map { GuidePageLabel(badge: GuideSchedule.tourCapsule($0, tourSeen: store.tourSeenVersion)) }
        let consumeNews = GuideLauncher.autoOpening
        show(GuideApp.tour, labels: labels, page: GuideApp.tour.firstIndex { $0.id == id } ?? 0, title: String(localized: "\(GuideApp.name) Guide")) {
            GuideSchedule.closedTour(store, current: GuideApp.version, consumeNews: consumeNews)
        }
    }

    /// Help › What's New in <App>: what is pending, else the last batch, else the newest pages.
    static func showNews() {
        showNews(GuideLauncher.manualBatch)
    }

    /// ⌥ status menu: every news page, unreleased ones too (development and review). Marks nothing.
    static func showAllNews() {
        showNews(GuideBatch(pages: GuideApp.news, from: "0", through: GuideApp.version), marks: false)
    }

    private static func showNews(_ batch: GuideBatch<GuidePage>, marks: Bool) {
        guard !batch.isEmpty else { return }
        let labels = batch.pages.map { page in
            let badge = GuideSchedule.badge(page, seen: batch.from)
            if case .updated = badge { return GuidePageLabel(badge: badge.text, changed: page.changed) }
            return GuidePageLabel(badge: badge.text)
        }
        show(batch.pages, labels: labels, isNews: true, summary: batch.summary, title: String(localized: "What's New in \(GuideApp.name)")) {
            if marks { GuideSchedule.closedNews(GuideLauncher.store, batch: batch) }
        }
    }

    static func showNews(_ batch: GuideBatch<GuidePage>) {
        showNews(batch, marks: true)
    }

    /// Replaces a guide already open. `onUserClose`: Done, Skip, ✕, ⌘W, Esc or Show in Guide; never a close at quit.
    static func show(_ pages: [GuidePage], labels: [GuidePageLabel]? = nil, isNews: Bool = false, page: Int = 0,
                     summary: GuideSummary? = nil, title: String, onUserClose: @escaping () -> Void = {}) {
        let old = shown
        let w = make(pages: pages, labels: labels, isNews: isNews, page: page, summary: summary, title: title)
        // For the app's usage counts (UsageData listens, if the app has it): only opens the user asked for.
        if !GuideLauncher.autoOpening { NotificationCenter.default.post(name: .init("GuideKit.userOpened"), object: nil, userInfo: ["news": isNews]) }
        shown = w
        Task { @MainActor in
            for await _ in NotificationCenter.default.notifications(named: NSWindow.willCloseNotification, object: w) { break }
            if shown === w { shown = nil }
            if w.closedByUser { onUserClose() }
        }
        GuideApp.present(w)
        old?.close()  // after the new one is up: closing an app's only window first can drop its Dock icon for a moment
        // Opened right after a launch the user made, the app may not be active yet: order it in front of every app once
        // the activation has had its turn. Launches the system made open nothing (GuideLauncher).
        DispatchQueue.main.async {
            w.makeKeyAndOrderFront(nil)
            w.orderFrontRegardless()
        }
    }

    static func make(pages: [GuidePage], labels: [GuidePageLabel]? = nil, isNews: Bool = false, page: Int = 0,
                     summary: GuideSummary? = nil, title: String? = nil) -> GuideWindow {
        let w = GuideWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.model = GuideModel(pages: pages, labels: labels, isNews: isNews, summary: summary)
        w.model.page = page
        w.contentViewController = NSHostingController(rootView: GuideView(model: w.model, close: { [weak w] in w?.closeByUser() },
                                                                          showInGuide: { [weak w] id in
                                                                              w?.closedByUser = true  // seen; showTour closes it
                                                                              showTour(at: id)
                                                                          }))
        w.title = title ?? String(localized: "\(GuideApp.name) Guide")  // not a default argument: those run outside the main actor
        w.isReleasedWhenClosed = false
        w.isRestorable = false  // never comes back by itself after a relaunch
        w.titlebarAppearsTransparent = true  // the title bar takes the window's colour
        w.backgroundColor = NSColor(GuideApp.theme.window)
        w.center()
        return w
    }

    /// Done, Skip, ✕, ⌘W, Esc: the user closed it, so everything in it counts as seen. A close at quit is not.
    private(set) var closedByUser = false

    func closeByUser() {
        closedByUser = true
        close()
    }

    override func performClose(_ sender: Any?) {  // ✕ and ⌘W
        closedByUser = true
        super.performClose(sender)
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123: model.back()
        case 124: model.next()
        default:
            if model.pictureIndex(at: model.page) == nil,
               GuideSummaryScroller.find(in: contentView)?.scroll(with: event) == true { return }
            super.keyDown(with: event)
        }
    }

    override func cancelOperation(_ sender: Any?) { closeByUser() }  // Esc
}

/// What opens by itself, at most one per launch: the tour on a fresh install (after Welcome), What's New after an
/// update with pages. A launch the system made (login item) opens nothing; the pages wait behind the menus' "New"
/// badge until the user opens the app. It waits while the app is busy or a Sparkle window is up.
@MainActor
enum GuideLauncher {
    static var store = GuideStore()
    /// A launch planned an automatic open (the tour or What's New); at most one per launch.
    private(set) static var openedThisLaunch = false
    /// True while the launcher opens the Guide or What's New on its own (not counted as a user open).
    private(set) static var autoOpening = false
    /// When the guide last opened by itself, so the app's support card can stay away from that moment.
    private(set) static var openedAt: Date? { didSet { store.autoOpenedAt = openedAt } }
    /// The support card's guard: quiet for a day after the guide opened by itself (apps run for weeks, and the
    /// usual relaunch is an update, which is when What's New opens).
    static func quietForSupport(now: Date = Date()) -> Bool {
        store.autoOpenedAt.map { abs(now.timeIntervalSince($0)) < 86_400 } ?? false  // abs: a clock set back can't stretch it
    }
    private static let changelog: Changelog? = {
        guard let url = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return Changelog(text)
    }()
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "GuideKit", category: "guide")

    /// The system started this launch as a login item (the launch Apple event says so). Read it while the app finishes
    /// launching. shortcut: unverified at a real login with SMAppService on macOS 27 (logged at each start); a wrong
    /// "false" only means the old behaviour, the window opens in front.
    static var launchedAtLogin: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent, event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    /// `existingInstall`: this copy ran before the kit arrived (read before the app writes its own first-run flag).
    static func start(existingInstall: Bool, quietLaunch: Bool) {
        log.notice("start: quietLaunch=\(quietLaunch, privacy: .public) version=\(GuideApp.version, privacy: .public)")
        open(GuideSchedule.plan(store, news: GuideApp.news, current: GuideApp.version,
                                existingInstall: existingInstall, quietLaunch: quietLaunch, changelog: changelog))
    }

    /// The user opened the running app again (Finder, Raycast): opens what a quiet launch held back, once per launch.
    static func userOpenedApp() {
        guard !openedThisLaunch, !GuideWindow.isShowing else { return }
        open(GuideSchedule.plan(store, news: GuideApp.news, current: GuideApp.version, existingInstall: false, quietLaunch: false, changelog: changelog))
    }

    static var manualBatch: GuideBatch<GuidePage> {
        GuideSchedule.manual(store, news: GuideApp.news, current: GuideApp.version, changelog: changelog)
    }

    static var hasNews: Bool { !manualBatch.isEmpty }
    static var hasPendingNews: Bool {
        !GuideSchedule.pendingNews(store, news: GuideApp.news, current: GuideApp.version, changelog: changelog).isEmpty
    }

    private static func open(_ plan: GuidePlan<GuidePage>) {
        guard plan != .nothing else { return }
        openedThisLaunch = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))  // Sparkle's own first prompt comes first
            while isBlocked { try? await Task.sleep(for: .seconds(1)) }
            // Planned again: the user may have opened and closed the guide from a menu meanwhile.
            let now = GuideSchedule.plan(store, news: GuideApp.news, current: GuideApp.version, existingInstall: false, quietLaunch: false, changelog: changelog)
            autoOpening = true
            defer { autoOpening = false }
            switch now {
            case .tour: GuideWindow.showTour(); openedAt = Date()
            case let .news(batch): GuideWindow.showNews(batch); openedAt = Date()
            case .nothing: break
            }
        }
    }

    static var isBlocked: Bool {
        GuideApp.isBusy || GuideWindow.isShowing || NSApp.windows.contains { w in
            guard w.isVisible, let owner = w.windowController else { return false }
            let name = String(describing: type(of: owner))  // Sparkle's update and permission windows: SU…, SPU…
            return name.hasPrefix("SU") || name.hasPrefix("SPU")
        }
    }
}

struct GuideView: View {
    @ObservedObject var model: GuideModel
    let close: () -> Void
    var showInGuide: (String) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState

    /// Pages slide the way you go; with Reduce Motion they fade (A11Y-10).
    private var turn: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(insertion: .move(edge: model.forward ? .trailing : .leading).combined(with: .opacity),
                           removal: .move(edge: model.forward ? .leading : .trailing).combined(with: .opacity))
    }

    var body: some View {
        VStack(spacing: 0) {
            if let index = model.pictureIndex(at: model.page), model.pages.indices.contains(index) {
                picturePage(model.pages[index], label: model.labels[index])
            } else if let summary = model.summary {
                GuideSummaryView(summary: summary)
                    .transition(turn)
            }
            ZStack {
                if model.count > 1 { dots.tint(GuideApp.theme.accent) }
                HStack(spacing: 8) {
                    Button("Skip", action: close)
                        .keyboardShortcut(.cancelAction)
                        .help("Close (Esc); the \(GuideApp.name) Guide stays in the app's menus")
                    Spacer()
                    if model.count > 1 {
                        Button("Back") { model.back() }
                            .disabled(model.page == 0)
                            .help("Previous page (←)")
                    }
                    Button { model.isLast ? close() : model.next() } label: {
                        // A pale accent (dark mode) needs dark words; an inactive window draws the button plain.
                        Text(model.isLast ? "Done" : "Next")
                            .foregroundStyle(activeState == .inactive ? AnyShapeStyle(.primary) : AnyShapeStyle(GuideApp.theme.onAccent))
                    }
                        .keyboardShortcut(.defaultAction)
                        .tint(GuideApp.theme.accent)
                        .help(model.isLast ? "Close (Return)" : "Next page (→ or Return)")
                }
            }
            .padding(24)
        }
        .frame(width: 560, height: 520)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.32), value: model.page)
        .onAppear { announce(model.page) }
        .onChange(of: model.page) { _, p in announce(p) }
    }

    private func picturePage(_ page: GuidePage, label: GuidePageLabel) -> some View {
        VStack(spacing: 0) {
            ZStack {
                GuidePicture(art: page.art)
                    .id(model.page)
                    .transition(turn)
                    .allowsHitTesting(false)  // a picture, not controls
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(page.picture)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 250)
            .background(stage)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding([.horizontal, .top], 24)
            ZStack(alignment: .topLeading) {
                GuideText(page: page, label: label, isNews: model.isNews, showInGuide: showInGuide)
                    .id(model.page)
                    .transition(turn)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
            .padding(.horizontal, 24)
            .padding(.top, 20)
        }
    }

    private func announce(_ p: Int) {
        guard p < model.count else { return }
        let title = model.title(at: p)
        let announcement = if let index = model.pictureIndex(at: p), let badge = model.labels[index].badge {
            String(localized: "Page \(p + 1) of \(model.count): \(title). \(badge).")
        } else {
            String(localized: "Page \(p + 1) of \(model.count): \(title).")
        }
        AccessibilityNotification.Announcement(announcement).post()
    }

    /// An inset well under the picture: the shared look's backdrop with a soft inner shadow and a hairline edge.
    private var stage: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return shape
            .fill(GuideApp.theme.hero.shadow(.inner(color: .black.opacity(0.18), radius: 5, y: 2)))
            .overlay(shape.strokeBorder(GuideApp.theme.stroke, lineWidth: 0.5))
    }

    /// The current page is a wider accent capsule, the others secondary dots (shape, not colour alone: CLR-4); a tour
    /// page that is new since the user last closed the tour has a ringed dot.
    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(0..<model.count, id: \.self) { i in
                let current = i == model.page, marked = !model.isNews && model.labels[i].badge != nil
                Button { model.go(to: i) } label: {
                    Capsule()
                        .fill(current ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        .frame(width: current ? 18 : 7, height: 7)
                        .overlay(Capsule().strokeBorder(.tint, lineWidth: marked && !current ? 1.5 : 0).padding(-2.5))
                        .padding(3)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Go to page \(i + 1): \(model.title(at: i))")
                .accessibilityLabel("Page \(i + 1) of \(model.count)")
                .accessibilityAddTraits(current ? .isSelected : [])
            }
        }
    }
}

struct GuideSummaryView: View {
    let summary: GuideSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(summary.title)
                .font(.title.bold())
                .foregroundStyle(GuideApp.theme.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 24)
            GeometryReader { geometry in
                GuideSummaryScroll {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(summary.sections, id: \.version) { section in
                            if section != summary.sections.first { Divider() }
                            VStack(alignment: .leading, spacing: 6) {
                                Text(section.heading)
                                    .font(.headline)
                                    .foregroundStyle(GuideApp.theme.ink)
                                    .accessibilityAddTraits(.isHeader)
                                ForEach(Array(section.body.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                                    changeLine(line)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 4)
                    .frame(width: max(0, geometry.size.width))
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.top, 24)
    }

    @ViewBuilder
    private func changeLine(_ line: String) -> some View {
        if line.hasPrefix("### ") {
            Text(line.dropFirst(4))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GuideApp.theme.ink)
                .accessibilityAddTraits(.isHeader)
        } else if !line.isEmpty {
            let words = line.hasPrefix("- ") ? "• " + line.dropFirst(2) : line
            let text = try? AttributedString(markdown: words, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
            Text(text ?? AttributedString(words))
                .font(.body)
                .foregroundStyle(GuideApp.theme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct GuideSummaryScroll<Content: View>: NSViewRepresentable {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder let content: () -> Content

    func makeNSView(context: Context) -> GuideSummaryScroller {
        let scroll = GuideSummaryScroller()
        scroll.documentView = NSHostingView(rootView: hostedContent)
        return scroll
    }

    func updateNSView(_ scroll: GuideSummaryScroller, context: Context) {
        guard let host = scroll.documentView as? NSHostingView<AnyView> else { return }
        host.rootView = hostedContent
        host.setFrameSize(host.fittingSize)
    }

    private var hostedContent: AnyView { AnyView(content().environment(\.colorScheme, scheme)) }
}

private final class GuideSummaryScroller: NSScrollView {
    init() {
        super.init(frame: .zero)
        drawsBackground = false
        hasVerticalScroller = true
        scrollerStyle = .overlay
        setAccessibilityLabel(String(localized: "Version history"))
    }

    required init?(coder: NSCoder) { nil }

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        if !scroll(with: event) { super.keyDown(with: event) }
    }

    func scroll(with event: NSEvent) -> Bool {
        guard let documentView else { return false }
        let direction: CGFloat = documentView.isFlipped ? 1 : -1
        let page = max(24, contentView.bounds.height - 24)
        let distance: CGFloat
        switch event.keyCode {
        case 125: distance = 24
        case 126: distance = -24
        case 121: distance = page
        case 116: distance = -page
        case 119: distance = documentView.bounds.height
        case 115: distance = -documentView.bounds.height
        default: return false
        }
        let target = contentView.constrainBoundsRect(contentView.bounds.offsetBy(dx: 0, dy: direction * distance))
        contentView.scroll(to: target.origin)
        reflectScrolledClipView(contentView)
        return true
    }

    static func find(in view: NSView?) -> GuideSummaryScroller? {
        guard let view else { return nil }
        return (view as? GuideSummaryScroller) ?? view.subviews.lazy.compactMap { find(in: $0) }.first
    }
}

/// The text block under the picture: badge, title, the `changed` line of an updated page, text, then (news) Show in
/// Guide and All Release Notes.
/// Its own view so the render test can check that it fits.
struct GuideText: View {
    let page: GuidePage
    let label: GuidePageLabel
    var isNews = false
    var showInGuide: (String) -> Void = { _ in }

    static let area = CGSize(width: 512, height: 156)  // what the window leaves for it

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if isNews, let badge = label.badge {
                Text(badge).font(.callout.weight(.semibold)).foregroundStyle(.tint)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(page.title).font(.title.bold()).foregroundStyle(GuideApp.theme.ink).accessibilityAddTraits(.isHeader)
                if !isNews, let capsule = label.badge {
                    Text(capsule).font(.caption.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .overlay(Capsule().strokeBorder(.tint))
                        .foregroundStyle(.tint)
                }
            }
            if let changed = label.changed {
                Text(changed).font(.body).foregroundStyle(GuideApp.theme.ink).fixedSize(horizontal: false, vertical: true)
            }
            Text(page.text).font(.body).foregroundStyle(GuideApp.theme.secondaryInk).fixedSize(horizontal: false, vertical: true)
            if isNews {  // in the text block, not the footer: up to 12 page dots need the footer's middle
                HStack(spacing: 16) {
                    if let guide = page.guide {
                        Button("Show in Guide") { showInGuide(guide) }
                            .buttonStyle(.link)
                            .foregroundStyle(GuideApp.theme.accent)
                            .help("Open the \(GuideApp.name) Guide at the page about this")
                    }
                    Link("All Release Notes", destination: GuideApp.releaseNotes)
                        .foregroundStyle(GuideApp.theme.accent)
                        .help("Every change, fixes too, in the release notes")
                }
            }
        }
        .tint(GuideApp.theme.accent)
    }
}
