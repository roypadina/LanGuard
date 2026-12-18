import AppKit
import ServiceManagement

/// LanGuard's side of the feedback kit (`FeedbackKit.swift`, `FeedbackCard.swift`, `UsageData.swift` are copied unchanged
/// from MeetAlert): when the card asks, what a bug report carries, and the daily usage snapshot.
@MainActor
enum FeedbackPrompt {
    private static let stateKey = "feedbackPrompt"  // JSON FeedbackPromptState, like SupportPrompt's state
    private static var defaults: UserDefaults { .standard }
    private static var timer: Timer?

    /// Card on screen: mirrored in the status menu (the card never takes keyboard focus).
    static var showing = false {
        didSet { AppModel.shared.objectWillChange.send() }  // re-render the menu
    }

    static var state: FeedbackPromptState {
        defaults.data(forKey: stateKey).flatMap { try? JSONDecoder().decode(FeedbackPromptState.self, from: $0) } ?? FeedbackPromptState()
    }

    private static func save(_ state: FeedbackPromptState) {
        defaults.set(try? JSONEncoder().encode(state), forKey: stateKey)
    }

    /// At launch: the report form, the daily usage report and their switches.
    static func configure(model: AppModel) {
        FeedbackWindow.app = FeedbackApp(
            name: "LanGuard", slug: "languard", repo: "roypadina/LanGuard",
            diagnostics: {
                [model.settings.autoEnabled ? "Auto-toggle: on" : "Auto-toggle: off",
                 "Wired link: \(model.engine.wiredUp ? "up" : "down") · Wi-Fi: \(model.engine.wifiOn ? "on" : "off")",
                 "Connection protection: \(NetHelper.installed ? (model.settings.protectionEnabled ? "on" : "helper installed, off") : "helper not installed")"]
            },
            recentLog: { Log.isEnabled ? Log.recentLog() : [] },
            present: { AccessoryWindows.shared.show($0) },
            supporterNote: "Tipped on Ko-fi? Add your Ko-fi name and your request goes to the front of my queue.",
            onBugSent: { bugSent() })
        UsageData.slug = "languard"
        UsageData.endpoint = { FeedbackWindow.app.endpoint }
        if ProcessInfo.processInfo.environment["LANGUARD_TEST"] == "1" { UsageData.blocked = true }
        UsageData.start()
        // No app tick here: check now and every 15 minutes; it sends at most once per UTC day.
        let due = { UsageData.sendIfDue(installDate: defaults.object(forKey: "installDate") as? Date, settings: model.usageSettings()) }
        due()
        timer = Timer.scheduledTimer(withTimeInterval: 900, repeats: true) { _ in MainActor.assumeIsolated { due() } }
    }

    /// Called by `SupportPrompt.ask` at the settled moment (the same one the Ko-fi card uses). True = the card is up.
    static func askIfAllowed(now: Date, installDate: Date, uses: Int, otherCardShownAt: Date?) -> Bool {
        var s = state
        guard s.mayAsk(now: now, installDate: installDate, uses: uses, otherCardShownAt: otherCardShownAt) else { return false }
        s.recordShown(now)
        save(s)
        present()
        return true
    }

    /// `record: false` = the ⌥ menu preview: the real card, but the ask bookkeeping stays untouched.
    static func present(record: Bool = true) {
        guard !showing, !SupportPrompt.showing else { return }
        showing = true
        FeedbackCardPanel.show(appName: "LanGuard", accent: Theme.accent, onAccent: Theme.onSignal,
                               hasRelay: !FeedbackWindow.app.endpoint.isEmpty,
                               giveUp: { SupportPrompt.idleSeconds() > 120 || SupportPrompt.micInUse() },
                               onAnswer: { answer($0, record: record) },
                               onClosed: { showing = false })
    }

    private static func answer(_ answer: FeedbackPromptState.Answer, record: Bool) {
        showing = false  // first: opening the form calls AccessoryWindows.show, which closes a card still marked showing
        if record {
            let name = switch answer { case .report: "feedbackCard_report"; case .notNow: "feedbackCard_notNow"; case .never: "feedbackCard_never" }
            UsageData.count(name)
            var s = state
            s.record(answer, now: Date())
            save(s)
        }
        if case .report(let kind) = answer { FeedbackWindow.show(kind) }
    }

    /// A bug report reached GitHub: no Ko-fi ask until the next version or 30 days.
    private static func bugSent() {
        var s = state
        s.recordBugSent(now: Date(), appVersion: SupportPrompt.appVersion)
        save(s)
    }
}

/// `UsageData.count` from any thread (the switch machinery runs off the main actor).
enum Usage {
    nonisolated static func count(_ name: String) {
        DispatchQueue.main.async { MainActor.assumeIsolated { UsageData.count(name) } }
    }
}

extension AppModel {
    /// Settings snapshot for the daily usage report: booleans, enums and buckets only. Never network names, addresses,
    /// adapter names (macOS or LanGuard ones: `interfaceLabels` is only how many) or the recorded shortcut.
    @MainActor func usageSettings() -> [String: String] {
        let s = settings
        return [
            "autoToggle": String(s.autoEnabled),
            "launchAtLogin": String(SMAppService.mainApp.status == .enabled),
            "menuIcon": s.menuIconStyle.rawValue,
            "bannerToLAN": String(s.notifyMovedToLAN),
            "bannerToWiFi": String(s.notificationsEnabled),
            "progressPopup": String(s.switchProgressPopup),
            "safeToUnplugAlert": String(s.safeToUnplugPopup),
            "customShortcut": String(s.hotKey != .default),
            "protection": String(s.protectionEnabled),
            "helperInstalled": String(NetHelper.installed),
            "protectedNetworks": UsageData.bucket(s.protectedNetworks.count),
            "wiredTriggers": UsageData.bucket(InterfaceCatalog.wired().filter { s.wiredEnabled($0) }.count),
            "virtualTriggers": UsageData.bucket(s.enabledVirtual.count),
            "wiredExcluded": String(!s.disabledWired.isEmpty),
            "wifiExcluded": String(!s.disabledWiFi.isEmpty),
            "interfaceLabels": UsageData.bucket(s.interfaceLabels.count),
            "debugLogging": String(s.debugLoggingEnabled),
            "protectionOffNets": UsageData.bucket(s.disabledNetworks.count),  // protection switched off by hand, counted
        ]
    }
}
