// UpdateKit 1.0.0 — vendored from finalize-app-release/references/update-kit.
import PadinaDesignSystem
import Sparkle
import SwiftUI

/// When the pop-up about a new version comes. The menu and Settings always say that one is ready.
enum UpdateChoice: String, CaseIterable {
    case rightAway, weekly, never

    static let day: TimeInterval = 86_400
    static let week = 7 * day

    var title: String {
        switch self {
        case .rightAway: String(localized: "When it is out")
        case .weekly: String(localized: "Once a week")
        case .never: String(localized: "Never")
        }
    }
}

@MainActor
protocol UpdateCheckSettings: AnyObject {
    var automaticallyChecksForUpdates: Bool { get set }
    var updateCheckInterval: TimeInterval { get set }
}

extension SPUUpdater: UpdateCheckSettings {}

enum UpdatePreferences {
    static let popUpKey = "updates.popUp"

    /// Not chosen yet: no pop-up for someone whose updates install by themselves.
    static func choice(in defaults: UserDefaults, automaticInstall: Bool) -> UpdateChoice {
        defaults.string(forKey: popUpKey).flatMap(UpdateChoice.init) ?? (automaticInstall ? .never : .rightAway)
    }

    /// For the app's anonymous usage settings (key `updateChecks`): "unset" while Sparkle has not asked yet, "off" without checks,
    /// else when the pop-up comes.
    static func usageValue(info: [String: Any], defaults: UserDefaults) -> String {
        func stored(_ key: String) -> NSNumber? { defaults.object(forKey: key) as? NSNumber ?? info[key] as? NSNumber }
        if let interval = stored("SUScheduledCheckInterval")?.doubleValue, interval <= 0 { return "off" }
        guard let checks = stored("SUEnableAutomaticChecks")?.boolValue else { return "unset" }
        guard checks else { return "off" }
        return choice(in: defaults, automaticInstall: stored("SUAutomaticallyUpdate")?.boolValue ?? false).rawValue
    }

    @MainActor
    static func setChecks(_ on: Bool, in settings: UpdateCheckSettings) {
        if on { settings.updateCheckInterval = UpdateChoice.day }
        settings.automaticallyChecksForUpdates = on
    }
}

struct UpdateSettingsGroup: View {
    @ObservedObject var notice: UpdateNotice

    var body: some View {
        UpdateSettingsRows(checks: Binding(get: { notice.checks }, set: notice.setChecks),
                           choice: Binding(get: { notice.choice }, set: notice.choose),
                           automaticInstall: notice.automaticInstall, version: notice.offeredVersion,
                           canCheck: notice.canCheck, showWhatsNew: notice.showWhatsNew,
                           openReleaseNotes: notice.openReleaseNotes, check: notice.checkForUpdates)
    }
}

struct UpdateSettingsRows: View {
    @Binding var checks: Bool
    @Binding var choice: UpdateChoice
    let automaticInstall: Bool
    let version: String?
    let canCheck: Bool
    let showWhatsNew: () -> Void
    let openReleaseNotes: () -> Void
    let check: () -> Void

    private var caption: String {
        guard checks else { return String(localized: "The app looks for a new version only when you ask it to.") }
        let always = String(localized: "A new version always shows in the menu and here.")
        return automaticInstall ? String(localized: "Updates install automatically when you quit.") + " " + always : always
    }

    var body: some View {
        PDGroup(String(localized: "Updates"), caption: caption) {
            if let version {
                PDLine(String(localized: "Version \(version) is ready"), symbol: "arrow.down.circle", strong: true) {
                    Button("What's New and Install…", action: showWhatsNew).disabled(!canCheck)
                }
            }
            PDToggle(String(localized: "Check for new versions every day"), isOn: $checks)
            PDPicker(String(localized: "Pop-up about a new version"), selection: $choice) {
                ForEach(UpdateChoice.allCases, id: \.self) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            .disabled(!checks)
            PDLine(String(localized: "Release notes")) {
                Button("All Versions…", action: openReleaseNotes)
            }
            PDLine(String(localized: "Manual check")) {
                Button("Check for Updates…", action: check).disabled(!canCheck)
            }
        }
    }
}
