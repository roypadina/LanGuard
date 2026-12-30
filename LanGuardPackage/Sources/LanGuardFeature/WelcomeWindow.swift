import PadinaDesignSystem
import ServiceManagement
import SwiftUI

/// First-launch welcome (MBX-18): why LanGuard exists, where the icon is, how to get back in without
/// the icon (MBX-8, MBX-9), and the login item (MBX-17). Shown once from AppDelegate; re-opened from
/// Settings > About.
@MainActor
public enum WelcomeWindow {
    private static var window: NSWindow?
    static var isShowing: Bool { window?.isVisible == true }

    public static func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: WelcomeView(
                model: .shared,
                onOpenSettings: { window?.close(); SettingsWindow.shared.show() },
                onDone: { window?.close() })))
            w.title = "Welcome"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        if let window {
            UsageData.holdUntilClosed(window)
            AccessoryWindows.shared.show(window)
        }
    }
}

struct WelcomeView: View {
    @ObservedObject var model: AppModel
    let onOpenSettings: () -> Void
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Welcome to LanGuard").font(PDType.sentence)
                    Text("macOS keeps Wi-Fi on while you are docked on Ethernet, so traffic can leave by the wrong network. LanGuard turns Wi-Fi off when the cable is in and back on when you unplug.")
                        .foregroundStyle(Theme.look.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            row("cable.connector", "LanGuard lives in the menu bar.",
                "Its icon shows LAN or Wi-Fi, whichever you are on. Click it to see your adapters, switch or pause auto-toggle; right-click or Control-click for the menu.")
            row("wifi", "Wi-Fi follows your cable.",
                "Wi-Fi turns off once the wired link reaches the internet and comes back on when you unplug. Turn Wi-Fi on by hand and it stays on until the next unplug.")
            row("lock.shield", "Switch to Wi-Fi before you unplug.",
                "Press \(model.settings.hotKey.label) or click Switch to Wi-Fi under the icon, so Wi-Fi is up before the cable goes. With connection protection on (Settings > Protection, admin password once), open connections survive too.")
            row("questionmark.circle", "Icon missing?",
                "Open LanGuard again from Applications to get Settings, or check System Settings > Menu Bar.")
            LaunchAtLoginToggle()
            UsageDataWelcomeToggle()
            SupportBox()
            HStack {
                Button("Open Settings", action: onOpenSettings).pdButton(tip: "Choose adapters, the shortcut and protection")
                Spacer()
                Button("Done", action: onDone).keyboardShortcut(.defaultAction).pdButton(.filled, tip: "Close this window (↩)")
            }
        }
        .foregroundStyle(Theme.look.ink)
        .padding(24)
        .frame(width: UsageData.endpoint().isEmpty ? 440 : 480)
        .windowLook()
    }

    private func row(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            PDCircle(.news, icon: PDIcon(symbol), size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(PDType.title)
                Text(detail).foregroundStyle(Theme.look.secondaryInk).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Quiet Ko-fi support box shared by every Padina app's welcome window. Never the filled button:
/// the app's own next step stays the primary action.
struct SupportBox: View {
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Free and open source").font(PDType.title)
                Text("If LanGuard saves you time, a coffee on Ko-fi keeps the next one coming.")
                    .font(PDType.meta).foregroundStyle(Theme.look.secondaryInk).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Link("Support on Ko-fi ☕", destination: AboutInfo.koFi).pdButton(tip: "Open Ko-fi in the browser").fixedSize()
        }
        .padding(12)
        .pdCard()
    }
}

/// Settings > General and the welcome window (MBX-17): user action only, status re-read on activation.
struct LaunchAtLoginToggle: View {
    /// A line of a Settings group; else the welcome window's checkbox.
    var line = false
    @State private var status = LoginItem.status

    private var isOn: Binding<Bool> {
        Binding(get: { status == .enabled },
                set: { on in
                    LoginItem.setEnabled(on)  // keeps the registeredBundlePath self-heal in sync
                    status = LoginItem.status
                })
    }
    private var allow: some View { Button("Allow in Login Items…") { SMAppService.openSystemSettingsLoginItems() } }
    private let move = "Move LanGuard to Applications to open it at login."

    var body: some View {
        VStack(alignment: .leading, spacing: line ? 0 : 4) {
            if line {
                PDToggle("Open at Login", caption: status == .notFound ? move : "", isOn: isOn)
                if status == .requiresApproval {
                    PDBlock { allow.pdButton(small: true, tip: "Open System Settings > Login Items") }
                }
            } else {
                Toggle("Open at Login", isOn: isOn)
                if status == .requiresApproval {
                    allow
                } else if status == .notFound {
                    Text(move).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status = LoginItem.status  // the user may change it in System Settings
        }
    }
}

/// The switch with one short line, for the Welcome window. The same in every app.
private struct UsageDataWelcomeToggle: View {
    @State private var on = UsageData.enabled

    private var binding: Binding<Bool> {
        Binding(get: { on }, set: { value in
            on = value
            UsageData.enabled = value
        })
    }

    var body: some View {
        if !UsageData.endpoint().isEmpty {
            PDGroup {
                PDToggle(
                    "Share anonymous usage data",
                    caption: "Once a day, with a random ID: app and macOS versions, settings, use counts and which of my other apps are installed. Change it later in Settings › General › Usage Data.",
                    isOn: binding
                )
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
                on = UsageData.enabled
            }
        }
    }
}
