import SwiftUI
import LanGuardFeature
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var isTest: Bool { ProcessInfo.processInfo.environment["LANGUARD_TEST"] == "1" }

    @MainActor func applicationDidFinishLaunching(_ notification: Notification) {
        let quietLaunch = Guide.launchedAtLogin  // guide: read while launching (Open at Login = SMAppService)
        // Ran before: every launch since 1.0 saves lastWired (start → evaluate); didShowWelcome exists since 1.2.0.
        // Read before start() writes them.
        let existingInstall = UserDefaults.standard.object(forKey: "lastWired") != nil
            || UserDefaults.standard.bool(forKey: "didShowWelcome")
        StatusItemController.shared.start()
        AppModel.shared.start()
        AboutInfo.updateMenuTitle = { Updates.menuTitle }
        AboutInfo.checkForUpdates = Updates.check  // Sparkle lives in the app target, the About views in the package
        _ = Updates.controller  // starts the daily update check
        guard !isTest else { return }  // never in the UI-test pipeline
        // First launch only (MBX-18).
        if !UserDefaults.standard.bool(forKey: "didShowWelcome") {
            UserDefaults.standard.set(true, forKey: "didShowWelcome")
            WelcomeWindow.show()
        }
        Guide.start(existingInstall: existingInstall, quietLaunch: quietLaunch)  // waits for Welcome
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Opening LanGuard again (Finder, Raycast) shows Settings: the way in when the icon is hidden (MBX-8).
    @MainActor func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { SettingsWindow.shared.show() }
        if !isTest { Guide.userOpenedApp() }  // opens what a login launch held back
        return true
    }
}

@main
struct LanGuardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        // SwiftUI needs a scene; the app's windows are its own (SettingsWindow), the icon is StatusItemController's.
        Settings { EmptyView() }
        .commands {  // App menu while a window is open (policy .regular)
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { Updates.check() }
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { SettingsWindow.shared.show() }.keyboardShortcut(",")
            }
        }
    }
}
