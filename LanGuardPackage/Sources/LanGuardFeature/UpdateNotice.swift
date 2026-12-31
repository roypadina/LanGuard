// UpdateKit 1.0.0 — vendored from finalize-app-release/references/update-kit.
import PadinaDesignSystem
import Sparkle
import SwiftUI

struct UpdateOffer: Codable, Equatable {
    let version: String
    let notes: String

    func releases(since installed: String) -> [ChangelogSection] {
        Changelog(notes).sections(newerThan: installed, upTo: version)
    }
}

struct UpdateNoticeState: Codable {
    enum Wake: Equatable {
        case hidden, at(Date), now
    }

    private struct Reminder: Codable {
        var snoozedUntil: Date?
        var closed = false
    }

    var offer: UpdateOffer?
    private var reminders: [String: Reminder] = [:]
    private var lastPopUp: Date?

    mutating func removeInstalled(running: String) {
        guard let installed = GuideVersion(running) else { return }
        if let offer, let version = GuideVersion(offer.version), version <= installed { self.offer = nil }
        reminders = reminders.filter { GuideVersion($0.key).map { $0 > installed } ?? true }
    }

    mutating func clear(through version: String) {
        guard let offer, let offered = GuideVersion(offer.version), let cutoff = GuideVersion(version),
              offered <= cutoff else { return }
        self.offer = nil
    }

    private var activeReminder: Reminder {
        get { offer.flatMap { reminders[$0.version] } ?? Reminder() }
        set { if let offer { reminders[offer.version] = newValue } }
    }

    func wake(choice: UpdateChoice, now: Date) -> Wake {
        guard offer != nil, choice != .never, !activeReminder.closed else { return .hidden }
        var due = activeReminder.snoozedUntil
        if due == nil, choice == .weekly { due = lastPopUp?.addingTimeInterval(UpdateChoice.week) }
        return due.map { $0 > now ? .at($0) : .now } ?? .now
    }

    mutating func presented(at now: Date) {
        lastPopUp = now
        activeReminder.snoozedUntil = nil
    }

    mutating func closeForVersion() {
        activeReminder.closed = true
        activeReminder.snoozedUntil = nil
    }

    mutating func snooze(until: Date) {
        activeReminder.closed = false
        activeReminder.snoozedUntil = until
    }
}

@MainActor
final class UpdateNotice: NSObject, ObservableObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    private static let stateKey = "updates.notice"
    private static let offerRecorded = NSError(
        domain: "UpdateKit.OfferRecorded", code: 1,
        userInfo: [NSLocalizedDescriptionKey: "An update is ready for a user-initiated check."]
    )

    @Published private(set) var choice: UpdateChoice = .rightAway
    @Published private(set) var checks = false
    @Published private(set) var automaticInstall = false
    @Published private(set) var offeredVersion: String?
    @Published private(set) var canCheck = false

    private let name: String
    private let theme: PDTheme
    private let icon: PDIcon?
    private let releaseNotes: URL
    private let bundle: Bundle
    private let defaults: UserDefaults
    private let runningVersion: String
    private let isBusy: @MainActor () -> Bool
    private let makeWay: @MainActor () -> Void
    private let present: @MainActor (NSPanel) -> Void
    private let userCheck: @MainActor (SPUUpdater) -> Void
    private weak var sparkle: SPUUpdater?
    private var observations: [NSKeyValueObservation] = []
    private var state: UpdateNoticeState
    private var panel: UpdateNoticePanel?
    private var wakeTask: Task<Void, Never>?

    init(name: String, theme: PDTheme, icon: PDIcon? = nil, releaseNotes: URL, bundle: Bundle = .main,
         defaults: UserDefaults = .standard, isBusy: @escaping @MainActor () -> Bool = { false },
         makeWay: @escaping @MainActor () -> Void = {}, present: @escaping @MainActor (NSPanel) -> Void = { $0.orderFrontRegardless() },
         userCheck: @escaping @MainActor (SPUUpdater) -> Void = { $0.checkForUpdates() }) {
        self.name = name
        self.theme = theme
        self.icon = icon
        self.releaseNotes = releaseNotes
        self.bundle = bundle
        self.defaults = defaults
        runningVersion = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        self.isBusy = isBusy
        self.makeWay = makeWay
        self.present = present
        self.userCheck = userCheck
        state = defaults.data(forKey: Self.stateKey).flatMap { try? JSONDecoder().decode(UpdateNoticeState.self, from: $0) }
            ?? UpdateNoticeState()
        super.init()
    }

    deinit { wakeTask?.cancel() }

    func bind(_ updater: SPUUpdater) {
        sparkle = updater
        if defaults.data(forKey: Self.stateKey) != nil {
            state.removeInstalled(running: runningVersion)
            save()
        }
        observations = [
            updater.observe(\.automaticallyChecksForUpdates) { [weak self] _, _ in self?.settingsChanged() },
            updater.observe(\.updateCheckInterval) { [weak self] _, _ in self?.settingsChanged() },
            updater.observe(\.automaticallyDownloadsUpdates) { [weak self] _, _ in self?.settingsChanged() },
            updater.observe(\.canCheckForUpdates) { [weak self] _, _ in self?.settingsChanged() },
            updater.observe(\.sessionInProgress) { [weak self] _, _ in self?.settingsChanged() }
        ]
        refresh()
    }

    private nonisolated func settingsChanged() {
        Task { @MainActor [weak self] in self?.refresh() }
    }

    func choose(_ value: UpdateChoice) {
        defaults.set(value.rawValue, forKey: UpdatePreferences.popUpKey)
        refresh()
    }

    func setChecks(_ on: Bool) {
        guard let sparkle else { return }
        UpdatePreferences.setChecks(on, in: sparkle)
        refresh()
    }

    /// Every version's changes, in the browser.
    func openReleaseNotes() { NSWorkspace.shared.open(releaseNotes) }

    func checkForUpdates() {
        guard let sparkle, sparkle.canCheckForUpdates else { return }
        hidePanel()
        userCheck(sparkle)
    }

    func showWhatsNew() {
        guard sparkle?.canCheckForUpdates == true else { return }
        state.closeForVersion()
        save()
        checkForUpdates()
    }

    func dismiss() {
        state.closeForVersion()
        save()
        hidePanel()
        refresh()
    }

    func snooze(for duration: TimeInterval) {
        state.snooze(until: Date().addingTimeInterval(duration))
        save()
        hidePanel()
        refresh()
    }

    func updater(_ updater: SPUUpdater, shouldProceedWithUpdate item: SUAppcastItem, updateCheck: SPUUpdateCheck) throws {
        guard updateCheck == .updatesInBackground else { return }
        let offer = UpdateOffer(version: item.displayVersionString, notes: item.itemDescription ?? "")
        if state.offer?.version != offer.version { hidePanel() }
        state.offer = offer
        state.removeInstalled(running: runningVersion)
        save()
        // With automatic installs Sparkle goes on, downloads it and installs it when the app quits.
        if !updater.automaticallyDownloadsUpdates { throw Self.offerRecorded }
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        refresh()
    }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handle: Bool, forUpdate item: SUAppcastItem, state: SPUUserUpdateState) {
        if handle { MainActor.assumeIsolated { hidePanel() } }
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
        state.offer = nil
        save()
        refresh()
    }

    func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice,
                 forUpdate item: SUAppcastItem, state: SPUUserUpdateState) {
        switch choice {
        case .skip: self.state.clear(through: item.displayVersionString)
        case .dismiss:  // Remind Me Later: the menu keeps the version, and the pop-up comes back
            self.state.offer = UpdateOffer(version: item.displayVersionString, notes: item.itemDescription ?? "")
            self.state.snooze(until: Date().addingTimeInterval(self.choice == .weekly ? UpdateChoice.week : UpdateChoice.day))
        default: return
        }
        save()
        refresh()
    }

    nonisolated func standardUserDriverWillShowReleaseNotesText(_ original: NSAttributedString, forUpdate item: SUAppcastItem,
                                                                withBundleDisplayVersion installed: String,
                                                                bundleVersion: String) -> NSAttributedString? {
        guard let notes = item.itemDescription else { return nil }
        return Self.releaseNotes(notes, newerThan: installed, upTo: item.displayVersionString)
    }

    nonisolated static func releaseNotes(_ notes: String, newerThan installed: String, upTo offered: String) -> NSAttributedString? {
        let changelog = Changelog(notes)
        // Sparkle has already formatted legacy text and handles HTML in a separate view.
        guard changelog.isVersioned else { return nil }
        let result = NSMutableAttributedString()
        let bodyFont = NSFont.systemFont(ofSize: 13)
        for section in changelog.sections(newerThan: installed, upTo: offered) {
            if result.length > 0 { result.append(NSAttributedString(string: "\n\n")) }
            let title = NSAttributedString(string: section.heading + "\n", attributes: [.font: NSFont.boldSystemFont(ofSize: 15)])
            result.append(title)
            let words = section.body.components(separatedBy: "\n").map { line in
                if line.hasPrefix("### ") { return "**" + line.dropFirst(4) + "**" }
                return line.hasPrefix("- ") ? "• " + line.dropFirst(2) : line
            }.joined(separator: "\n")
            let text = try? AttributedString(markdown: words, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
            let content = text ?? AttributedString(words)
            for run in content.runs {
                let styles = run.inlinePresentationIntent ?? []
                let font = styles.contains(.code) ? NSFont.monospacedSystemFont(ofSize: 13, weight: .regular) : bodyFont
                var traits: NSFontTraitMask = []
                if styles.contains(.stronglyEmphasized) { traits.insert(.boldFontMask) }
                if styles.contains(.emphasized) { traits.insert(.italicFontMask) }
                var attributes: [NSAttributedString.Key: Any] = [
                    .font: traits.isEmpty ? font : NSFontManager.shared.convert(font, toHaveTrait: traits)
                ]
                if let link = run.link { attributes[.link] = link }
                result.append(NSAttributedString(string: String(content.characters[run.range]), attributes: attributes))
            }
        }
        return result
    }

    private func save() {
        defaults.set(try? JSONEncoder().encode(state), forKey: Self.stateKey)
    }

    private func refresh() {
        guard let sparkle else { return }
        checks = sparkle.automaticallyChecksForUpdates
        automaticInstall = sparkle.automaticallyDownloadsUpdates
        choice = UpdatePreferences.choice(in: defaults, automaticInstall: automaticInstall)
        offeredVersion = state.offer?.version
        canCheck = sparkle.canCheckForUpdates

        wakeTask?.cancel()
        wakeTask = nil
        guard let offer = state.offer else { hidePanel(); return }
        let popUp = checks ? choice : .never
        if panel != nil, popUp != .never { return }
        hidePanel()
        guard !sparkle.sessionInProgress else { return }
        let now = Date()
        switch state.wake(choice: popUp, now: now) {
        case .hidden: return
        case let .at(date): wait(.seconds(date.timeIntervalSince(now)))
        case .now:
            guard !isBusy(), let screen = NSScreen.main else { wait(.seconds(1)); return }
            let content = makeUpdateCard(name: name, icon: icon, version: offer.version, count: offer.releases(since: runningVersion).count, automaticInstall: automaticInstall,
                                         showWhatsNew: { [weak self] in self?.showWhatsNew() },
                                         openReleaseNotes: { [weak self] in self?.openReleaseNotes() }, snooze: { [weak self] in self?.snooze(for: $0) })
            let panel = UpdateNoticePanel(content: content, theme: theme, visibleFrame: screen.visibleFrame,
                                          dismiss: { [weak self] in self?.dismiss() })
            self.panel = panel
            makeWay()
            present(panel)
            state.presented(at: now)
            save()
            AccessibilityNotification.Announcement(content.spoken).post()
        }
    }

    private func wait(_ duration: Duration) {
        wakeTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: duration) } catch { return }
            self?.refresh()
        }
    }

    private func hidePanel() {
        panel?.hide()
        panel = nil
    }
}
