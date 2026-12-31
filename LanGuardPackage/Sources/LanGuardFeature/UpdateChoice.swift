// UpdateKit 1.0.0 — vendored from finalize-app-release/references/update-kit.
import PadinaDesignSystem
import Sparkle
import SwiftUI

enum UpdateChoice: CaseIterable {
    case rightAway, weekly, quiet, never

    static let day: TimeInterval = 86_400
    static let week = 7 * day

    init(checks: Bool?, interval: TimeInterval, quiet: Bool) {
        switch checks {
        case false?: self = .never
        case nil: self = .rightAway
        case true?: self = quiet ? .quiet : interval >= Self.week ? .weekly : .rightAway
        }
    }

    var title: String {
        switch self {
        case .rightAway: String(localized: "Right away")
        case .weekly: String(localized: "Once a week")
        case .quiet: String(localized: "Quietly")
        case .never: String(localized: "Never check")
        }
    }

    @MainActor
    func apply(to settings: UpdateCheckSettings, defaults: UserDefaults) {
        defaults.set(self == .quiet, forKey: UpdatePreferences.quietKey)
        if self != .never {
            settings.updateCheckInterval = self == .weekly ? Self.week : Self.day
        }
        // Setting even the current value answers Sparkle's first-run question.
        settings.automaticallyChecksForUpdates = self != .never
        if self == .quiet { settings.automaticallyDownloadsUpdates = false }
    }
}

@MainActor
protocol UpdateCheckSettings: AnyObject {
    var automaticallyChecksForUpdates: Bool { get set }
    var updateCheckInterval: TimeInterval { get set }
    var automaticallyDownloadsUpdates: Bool { get set }
}

extension SPUUpdater: UpdateCheckSettings {}

enum UpdatePreferences {
    static let quietKey = "updates.quiet"
    static let quietPopUpKey = "updates.quietPopUp"

    /// For the app's anonymous usage settings (key `updateChecks`): the choice's name, or "unset" while Sparkle has not asked yet.
    static func usageValue(info: [String: Any], defaults: UserDefaults) -> String {
        func stored(_ key: String) -> NSNumber? { defaults.object(forKey: key) as? NSNumber ?? info[key] as? NSNumber }
        let interval = stored("SUScheduledCheckInterval")?.doubleValue ?? UpdateChoice.day
        guard interval > 0 else { return String(describing: UpdateChoice.never) }
        guard let checks = stored("SUEnableAutomaticChecks")?.boolValue else { return "unset" }
        return String(describing: UpdateChoice(checks: checks, interval: interval, quiet: defaults.bool(forKey: quietKey)))
    }

    @MainActor
    static func choice(in settings: UpdateCheckSettings, defaults: UserDefaults, bundle: Bundle) -> UpdateChoice {
        let checksKey = "SUEnableAutomaticChecks"
        let interval = settings.updateCheckInterval
        let answered = settings.automaticallyChecksForUpdates || interval == 0
            || defaults.object(forKey: checksKey) != nil || bundle.object(forInfoDictionaryKey: checksKey) != nil
        return UpdateChoice(checks: answered ? settings.automaticallyChecksForUpdates : nil,
                            interval: interval, quiet: defaults.bool(forKey: quietKey))
    }
}

struct UpdateSettingsGroup: View {
    @ObservedObject var notice: UpdateNotice

    var body: some View {
        UpdateSettingsRows(choice: Binding(get: { notice.choice }, set: notice.choose),
                           quietPopUp: Binding(get: { notice.quietPopUp }, set: notice.setQuietPopUp),
                           automaticInstall: notice.automaticInstall, version: notice.offeredVersion,
                           canCheck: notice.canCheck, showWhatsNew: notice.showWhatsNew, check: notice.checkForUpdates)
    }
}

struct UpdateSettingsRows: View {
    @Binding var choice: UpdateChoice
    @Binding var quietPopUp: Bool
    let automaticInstall: Bool
    let version: String?
    let canCheck: Bool
    let showWhatsNew: () -> Void
    let check: () -> Void

    var body: some View {
        PDGroup(String(localized: "Updates"), caption: automaticInstall
                ? String(localized: "Updates install automatically when you quit.") : "") {
            PDPicker(String(localized: "Tell me about new versions"), selection: $choice) {
                ForEach(UpdateChoice.allCases, id: \.self) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            if choice == .quiet {
                PDToggle(String(localized: "Show a small pop-up once for each version"), isOn: $quietPopUp)
            }
            if let version {
                PDLine(String(localized: "Version \(version) is ready")) {
                    Button("What's New and Install…", action: showWhatsNew).disabled(!canCheck)
                }
            }
            PDLine(String(localized: "Manual check")) {
                Button("Check for Updates…", action: check).disabled(!canCheck)
            }
        }
    }
}
