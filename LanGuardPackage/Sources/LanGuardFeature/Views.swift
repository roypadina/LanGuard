import SwiftUI
import AppKit

// MARK: - Menu bar dropdown

public struct MenuContent: View {
    @ObservedObject var model: AppModel
    @AppStorage("guide.newsSeenVersion") private var guideNewsSeen: String?

    public init(model: AppModel) { self.model = model }

    public var body: some View {
        // Always first and always enabled while the helper exists: one click back to normal networking.
        if NetHelper.installed || NetHelper.state() != nil {
            Button {
                SupportPrompt.switchStarted()
                model.protection.panic()
            } label: {
                Label("Restore Normal Networking (Panic)", systemImage: "exclamationmark.triangle")
                    .labelStyle(.titleAndIcon)
            }
            if NetHelper.panicked {
                Button("Re-Enable Connection Protection") { model.protection.rearm() }
            }
            Divider()
        }

        if SupportPrompt.showing {  // the receipt card is mouse-only; same three answers here
            Section("Support LanGuard") {
                Button("Tip a Coffee on Ko-fi ☕") { SupportPanel.respond(.support); SupportPanel.close() }
                Button("Ask Me in 2 Weeks") { SupportPanel.respond(.snooze); SupportPanel.close() }
                Button("Don't Ask Again") { SupportPanel.respond(.never); SupportPanel.close() }
            }
            Divider()
        }

        if FeedbackPrompt.showing {  // the feedback card is mouse-only too; same four answers here
            Section("Feedback for LanGuard") {
                Button("Report a Bug…") { FeedbackCardPanel.answer(.report(.bug)) }
                Button("Request a Feature…") { FeedbackCardPanel.answer(.report(.feature)) }
                Button("Not Now") { FeedbackCardPanel.answer(.notNow) }
                Button("Don't Ask Again") { FeedbackCardPanel.answer(.never) }
            }
            Divider()
        }

        Text(model.statusLine)
        Text("Protection: \(model.protection.status)")
        if let status = model.handover.status { Text(status) }

        Divider()

        if model.handover.switchedToWiFi {
            Button("Back to LAN   \(model.settings.hotKey.label)") { model.backToLAN() }
        } else {
            Button("Switch to Wi-Fi (Safe Unplug)   \(model.settings.hotKey.label)") { model.switchToWiFi() }
                .disabled(!model.engine.wiredUp)
        }

        Toggle("Auto-Toggle Wi-Fi", isOn: Binding(
            get: { model.settings.autoEnabled },
            set: { model.setAuto($0) }
        ))

        Divider()

        if let check = AboutInfo.checkForUpdates {
            Button(AboutInfo.updateMenuTitle?() ?? "Check for Updates…") { check() }
        }

        Button("Settings…") { SettingsWindow.shared.show() }
            .keyboardShortcut(",", modifiers: .command)

        Button("About LanGuard") {
            AboutWindow.show()
        }

        if #available(macOS 15, *) {  // hold ⌥: every What's New page, unreleased ones too, for review
            Button("LanGuard Guide") { GuideWindow.showTour() }
                .modifierKeyAlternate(.option) {
                    Button("Show All What's New Pages") { GuideWindow.showAllNews() }
                }
        } else {
            Button("LanGuard Guide") { GuideWindow.showTour() }
        }
        if GuideLauncher.hasNews {
            let _ = guideNewsSeen  // read here so SwiftUI tracks it
            // shortcut: "New" in the title, as a SwiftUI menu badge isn't verified to render here; try .badge if it matters.
            Button(GuideLauncher.hasPendingNews ? "What's New in LanGuard · New" : "What's New in LanGuard") { GuideWindow.showNews() }
        }

        if #available(macOS 15, *) {  // hold ⌥: preview the feedback card without recording an ask
            Button(FeedbackKind.bug.menuTitle) { FeedbackWindow.show(.bug) }
                .modifierKeyAlternate(.option) {
                    Button("Show Feedback Prompt Now") { FeedbackPrompt.present(record: false) }
                }
        } else {
            Button(FeedbackKind.bug.menuTitle) { FeedbackWindow.show(.bug) }
        }
        Button(FeedbackKind.feature.menuTitle) { FeedbackWindow.show(.feature) }

        if #available(macOS 15, *) {  // hold ⌥: preview the support card without recording an ask
            Button("Support on Ko-fi ☕") { NSWorkspace.shared.open(AboutInfo.koFi) }
                .modifierKeyAlternate(.option) {
                    Button("Show Support Prompt Now") { SupportPrompt.present(record: false) }
                }
        } else {
            Button("Support on Ko-fi ☕") { NSWorkspace.shared.open(AboutInfo.koFi) }
        }

        Divider()

        Button("Quit LanGuard") { NSApp.terminate(nil) }
            .keyboardShortcut("q", modifiers: .command)
    }
}

// MARK: - About

public enum AboutInfo {
    /// Set by the app target, which owns the Sparkle updater; nil hides the About buttons.
    public static var checkForUpdates: (() -> Void)?
    /// Menu title for the update item ("Install Update X.Y.Z…" once one is found); read each time the menu renders.
    public static var updateMenuTitle: (() -> String)?
    static let koFi = URL(string: "https://ko-fi.com/roypadina")!
    static let github = URL(string: "https://github.com/roypadina/LanGuard")!
    static let issues = URL(string: "https://github.com/roypadina/LanGuard/issues")!
    static let version = "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")"
}

/// Custom About window (the standard panel's fixed-height credits box clips text).
@MainActor
enum AboutWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: AboutView()))
            w.title = "About LanGuard"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        if let window { AccessoryWindows.shared.show(window) }
    }
}

struct AboutView: View {
    private let info = Bundle.main.infoDictionary ?? [:]

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)

            VStack(spacing: 2) {
                Text("LanGuard").font(.title.bold())
                Text("Version \(info["CFBundleShortVersionString"] as? String ?? "") (\(info["CFBundleVersion"] as? String ?? ""))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                HStack {
                    if let check = AboutInfo.checkForUpdates {
                        Button("Check for Updates…") { check() }
                    }
                    Button("LanGuard Guide") { GuideWindow.showTour() }
                        .help("A short tour of what LanGuard does")
                }
                .padding(.top, 4)
            }

            VStack(spacing: 8) {
                Text("Made by Roy Padina").font(.headline)
                Text("I'm a software engineer from Israel who builds small, focused Mac tools to fix the little annoyances in my own day — then shares them free and open source.")
                Text("If this app saves you time, a coffee on Ko-fi keeps the next one coming. ☕")
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                Link(destination: AboutInfo.koFi) {
                    Text("Support on Ko-fi ☕").frame(minWidth: 140)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Link(destination: AboutInfo.github) {
                    Text("GitHub").frame(minWidth: 70)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }

            Link("Report an issue", destination: AboutInfo.issues)
                .font(.callout)

            Divider()

            VStack(spacing: 8) {
                Text("Have an idea, or want to help build it?").font(.headline)
                Text("Feature requests and pull requests are welcome. Ko-fi supporters go to the front of the queue.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    Link(destination: URL(string: "https://github.com/roypadina/LanGuard/issues/new?template=feature_request.yml")!) {
                        Text("Request a feature").frame(minWidth: 120)
                    }
                    .buttonStyle(.bordered)

                    Link(destination: URL(string: "https://github.com/roypadina/LanGuard/blob/main/CONTRIBUTING.md")!) {
                        Text("Contribute").frame(minWidth: 90)
                    }
                    .buttonStyle(.bordered)
                }
            }

            Text("© Roy Padina · MIT")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(width: 380)
    }
}

// MARK: - Settings window

struct ConfigView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var recorder = ShortcutRecorder.shared
    @State private var tick: Int = 0
    @State private var usageData = UsageData.enabled
    /// Adapter being renamed (Settings > Interfaces) and the name typed so far. Kept here, not per row,
    /// so the 2 s refresh never resets the text field.
    @State private var renaming: NetInterface?
    @State private var draftName = ""
    let pane: Pane

    /// One pane per tab of `SettingsWindow`; the raw value is the tab label and window title.
    enum Pane: String, CaseIterable, Identifiable {
        case general = "General", interfaces = "Interfaces", switching = "Switching",
             protection = "Protection", about = "About"
        var id: Self { self }
    }

    private let refresh = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    init(model: AppModel, pane: Pane) { self.model = model; self.pane = pane }

    private var wired: [NetInterface] { InterfaceCatalog.wired() }
    private var wifi: [NetInterface] { InterfaceCatalog.wifi() }

    var body: some View {
        let _ = tick
        Group {
            switch pane {
            case .general: general
            case .interfaces: interfaces
            case .switching: switching
            case .protection: protection
            case .about: about
            }
        }
        .formStyle(.grouped)
        // Every 2 s the body re-evaluates (helper/login/hot-key state, status texts, link dots);
        // `let _ = tick` ties it to the timer without giving rows a new identity (keeps focus).
        .onReceive(refresh) { _ in tick &+= 1 }
    }

    // MARK: General

    private var general: some View {
        Form {
            Section {
                Toggle("Auto-toggle Wi-Fi", isOn: Binding(
                    get: { model.settings.autoEnabled },
                    set: { model.setAuto($0) }
                ))
                LaunchAtLoginToggle()
            }

            Section {
                Picker("Menu bar icon", selection: Binding(
                    get: { model.settings.menuIconStyle },
                    set: { model.settings.menuIconStyle = $0 }
                )) {
                    ForEach(MenuIconStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section {
                Button("LanGuard Guide") { GuideWindow.showTour() }
                    .help("A short tour of what LanGuard does")
            }

            if !UsageData.endpoint().isEmpty {  // builds without a relay send nothing, so no switch either
                Section {
                    Toggle("Share anonymous usage data", isOn: $usageData)
                        .onChange(of: usageData) { _, on in UsageData.enabled = on }
                } header: {
                    Text("Usage Data")
                } footer: {
                    Text("Once a day: app version, macOS version, how the app was installed, its update settings, which settings are on, counts such as automatic switches, launches and Settings opened, and which of my other apps are installed, with a random ID that isn't tied to you or your Mac. Never network names, addresses, adapter names (including names you give them in LanGuard) or your shortcut. Turning this off deletes the ID.")
                }
            }
        }
        .onAppear { usageData = UsageData.enabled }
    }

    // MARK: Interfaces

    private var interfaces: some View {
        Form {
            section(
                title: "Wired triggers",
                subtitle: "Wi-Fi turns off when any checked wired link is active. Virtual adapters (bridge/VPN/VM) are off by default.",
                empty: "No wired adapters found. Plug in Ethernet or a dock.",
                interfaces: wired,
                isActive: { model.linkActive($0.bsdName) },
                words: ("Link up", "Link down"),
                isOn: { model.settings.wiredEnabled($0) },
                set: { iface, on in
                    model.settings.setWiredEnabled(iface, on)
                    model.selectionChanged()
                }
            )

            section(
                title: "Controlled Wi-Fi",
                subtitle: "These adapters get switched on/off.",
                empty: "No Wi-Fi adapter found.",
                interfaces: wifi,
                isActive: { model.wifiPoweredOn($0.bsdName) },
                words: ("On", "Off"),
                isOn: { model.settings.wifiEnabled($0.bsdName) },
                set: { iface, on in
                    model.settings.setWiFiEnabled(iface.bsdName, on)
                    model.selectionChanged()
                }
            )
        }
        .alert("Rename Adapter in LanGuard", isPresented: Binding(
            get: { renaming != nil },
            set: { if !$0 { renaming = nil } }
        ), presenting: renaming) { iface in
            TextField(iface.macOSName, text: $draftName)
            Button("Rename") { saveName(iface.bsdName, draftName) }
                .keyboardShortcut(.defaultAction)
            if iface.customName != nil {
                Button("Reset to macOS Name") { saveName(iface.bsdName, nil) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { iface in
            Text("Only LanGuard uses this name. It doesn't change the adapter's name in macOS (System Settings > Network), which stays \"\(iface.macOSName)\".")
        }
    }

    private func startRename(_ iface: NetInterface) {
        draftName = iface.customName ?? ""
        renaming = iface
    }

    private func saveName(_ bsd: String, _ name: String?) {
        model.settings.setLabel(bsd, name)
        tick &+= 1 // redraw rows now, not at the next 2 s refresh
    }

    // MARK: Switching

    private var switching: some View {
        Form {
            Section {
                LabeledContent("Shortcut") {
                    HStack {
                        if HotKey.inUse {
                            Label {
                                Text("Used by another app. Record another.").foregroundStyle(.secondary)
                            } icon: {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            }
                            .font(.callout)
                        }
                        Button(recorder.recording ? "Press keys… (Esc cancels)" : model.settings.hotKey.label) {
                            recorder.toggle(current: model.settings.hotKey, save: model.setHotKey)
                        }
                        .accessibilityLabel("Shortcut")
                        .accessibilityValue(recorder.recording ? "Press keys" : model.settings.hotKey.label)
                    }
                }
            } header: {
                Text("Switch to Wi-Fi")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Before unplugging the LAN: turns Wi-Fi on, checks it reaches the internet, moves traffic to it (connection protection), then tells you it's safe to unplug. Changed your mind? Press it again (or Back to LAN in the menu) while still plugged in.")
                    Text("Global: works in every app and wins over the same keys inside apps (e.g. cmux). Needs ⌃, ⌥ or ⌘.")
                }
            }

            Section("Notifications") {
                Toggle("Banner when Wi-Fi turns off", isOn: Binding(
                    get: { model.settings.notifyMovedToLAN },
                    set: { model.settings.notifyMovedToLAN = $0 }
                ))
                Toggle("Banner when Wi-Fi turns back on", isOn: Binding(
                    get: { model.settings.notificationsEnabled },
                    set: { model.settings.notificationsEnabled = $0 }
                ))
                Toggle("Progress window while switching", isOn: Binding(
                    get: { model.settings.switchProgressPopup },
                    set: { model.settings.switchProgressPopup = $0 }
                ))
                Toggle("“Safe to unplug” alert", isOn: Binding(
                    get: { model.settings.safeToUnplugPopup },
                    set: { model.settings.safeToUnplugPopup = $0 }
                ))
            }
        }
    }

    // MARK: Protection

    private var protection: some View {
        Form {
            Section {
                if NetHelper.installed {
                    Toggle("Protect connections", isOn: Binding(
                        get: { model.settings.protectionEnabled },
                        set: { model.setProtection($0) }
                    ))
                    if let net = model.protection.currentNetwork {
                        Toggle("Protect this network (\(net.split(separator: "@").first ?? ""))", isOn: Binding(
                            get: { model.settings.protectedNetworks.contains(net) },
                            set: { model.setProtectThisNetwork($0) }
                        ))
                    }
                    LabeledContent("Status", value: model.protection.status)
                    HStack {
                        if NetHelper.outdated {
                            Button("Update helper…") { NetHelper.install() }
                        }
                        Button("Uninstall helper…") { model.setProtection(false); NetHelper.remove() }
                    }
                } else {
                    Button("Install helper… (admin password once)") { NetHelper.install() }
                }
            } header: {
                Text("Connection protection")
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Keeps connections (agents, VPNs, downloads) alive when you plug or unplug the LAN: traffic uses a stable address that moves between LAN and Wi-Fi. Only on networks where LAN and Wi-Fi share a router. IPv4 only. Not for full-tunnel VPNs (\"send all traffic\") — split-tunnel VPNs like Pritunl and Tailscale are fine.")
                    Text("Installs a root helper (\(NetHelper.helperPath)), a guardian that removes everything if the network looks wrong, and a sudo rule for that helper only.")
                }
            }

            Section("Panic") {
                Text("In the menu: Restore Normal Networking (Panic).")
                Text("In Terminal: sudo \(NetHelper.helperPath) panic")
                Text("Without the helper: run `sudo -s`, then paste the one-liner from the README (section “Panic”).")
                Text("Or restart the Mac.")
            }
            .textSelection(.enabled)
        }
    }

    // MARK: About

    private var about: some View {
        Form {
            Section {
                HStack(spacing: 10) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 40, height: 40).accessibilityHidden(true)
                    VStack(alignment: .leading) {
                        Text("LanGuard").font(.headline)
                        Text("Version \(AboutInfo.version)").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("About LanGuard") { AboutWindow.show() }
                    Button("Welcome Guide…") { WelcomeWindow.show() }
                }
                if let check = AboutInfo.checkForUpdates {
                    Button("Check for Updates…") { check() }
                }
                Button("Support on Ko-fi ☕") { NSWorkspace.shared.open(AboutInfo.koFi) }
                    .buttonStyle(.borderedProminent)
            }

            Section {
                Toggle("Enable debug logging", isOn: Binding(
                    get: { model.settings.debugLoggingEnabled },
                    set: {
                        model.settings.debugLoggingEnabled = $0
                        if $0 { Log.write("--- debug logging enabled from Settings ---") }
                    }
                ))
                HStack {
                    Button("Reveal Logs in Finder") { Log.revealInFinder() }
                    Button("Clear Logs") { Log.clear() }
                }
            } header: {
                Text("Debug")
            } footer: {
                Text("Writes a log to ~/Library/Logs/LanGuard. Turn this on, reproduce the issue, then send us the log file.")
            }
        }
    }

    @ViewBuilder
    private func section(
        title: String,
        subtitle: String,
        empty: String,
        interfaces: [NetInterface],
        isActive: @escaping (NetInterface) -> Bool,
        words: (active: String, inactive: String),
        isOn: @escaping (NetInterface) -> Bool,
        set: @escaping (NetInterface, Bool) -> Void
    ) -> some View {
        Section {
            if interfaces.isEmpty {
                Text(empty).foregroundStyle(.secondary)
            } else {
                ForEach(interfaces) { iface in
                    let active = isActive(iface) // one read per row: it can shell out to ifconfig
                    Toggle(isOn: Binding(
                        get: { isOn(iface) },
                        set: { set(iface, $0) }
                    )) {
                        HStack(spacing: 8) {
                            Image(systemName: active ? "circle.fill" : "circle")
                                .foregroundStyle(active ? Color.green : Color.secondary)
                                .imageScale(.small)
                                .accessibilityHidden(true)
                            Text(iface.label)
                            Text(active ? words.active : words.inactive)
                                .foregroundStyle(.secondary)
                            if iface.isVirtual {
                                Text("virtual")
                                    .font(.caption2)
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(Color.secondary.opacity(0.15), in: Capsule())
                                    .foregroundStyle(.secondary)
                            }
                            Button { startRename(iface) } label: { Image(systemName: "pencil") }
                                .buttonStyle(.borderless)
                                .help("Rename in LanGuard only")
                                .accessibilityLabel("Rename \(iface.name) in LanGuard")
                        }
                    }
                    .contextMenu {
                        Button("Rename…") { startRename(iface) }
                        Button("Reset to macOS Name") { saveName(iface.bsdName, nil) }
                            .disabled(iface.customName == nil)
                    }
                }
            }
        } header: {
            Text(title)
        } footer: {
            Text(subtitle)
        }
    }
}

// MARK: - Switch to Wi-Fi: shortcut recorder + progress window

/// Records one key combo for the global shortcut. Shared object, not view-local state, so recording
/// survives the Settings view being rebuilt.
final class ShortcutRecorder: ObservableObject {
    static let shared = ShortcutRecorder()
    @Published private(set) var recording = false
    private var monitor: Any?

    func toggle(current: HotKeyCombo, save: @escaping (HotKeyCombo) -> Void) {
        if recording { finish(); HotKey.register(current); return }
        HotKey.unregister() // so pressing the current combo records it instead of firing it
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 { self.finish(); HotKey.register(current); return nil } // Esc
            guard let combo = HotKeyCombo(keyCode: event.keyCode, flags: event.modifierFlags,
                                          characters: event.charactersIgnoringModifiers) else {
                NSSound.beep() // needs ⌃, ⌥ or ⌘
                return nil
            }
            self.finish()
            save(combo)
            return nil
        }
    }

    private func finish() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }
}

/// Floating, closeable progress window for Switch to Wi-Fi. Closing it doesn't stop the switch;
/// the hand-over closes it itself when it's safe to unplug.
@MainActor
enum ProgressPanel {
    private static var panel: NSPanel?

    static func show(_ handover: Handover) {
        if panel == nil {
            let p = NSPanel(contentViewController: NSHostingController(rootView: SwitchProgressView(handover: handover)))
            p.title = "Switch to Wi-Fi"
            p.styleMask = [.titled, .closable, .utilityWindow]
            p.level = .floating
            p.hidesOnDeactivate = false
            p.isReleasedWhenClosed = false
            panel = p
        }
        panel?.center()
        panel?.orderFrontRegardless()
    }

    static func close() { panel?.orderOut(nil) }
}

struct SwitchProgressView: View {
    @ObservedObject var handover: Handover

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Switching to Wi-Fi").font(.headline)
            }
            Text(handover.status ?? "Done").font(.callout)
            Text("Keep the LAN cable plugged in. This window closes itself when it's safe to unplug.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 320, alignment: .leading)
        .onChange(of: handover.status) { _, status in
            if let status { AccessibilityNotification.Announcement(status).post() } // VoiceOver: progress is otherwise silent
        }
    }
}
