import AppKit
import PadinaDesignSystem
import SwiftUI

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
                Text("LanGuard").font(PDType.sentence)
                Text("Version \(info["CFBundleShortVersionString"] as? String ?? "") (\(info["CFBundleVersion"] as? String ?? ""))")
                    .font(.callout)
                    .foregroundStyle(Theme.look.secondaryInk)
                HStack {
                    if let check = AboutInfo.checkForUpdates {
                        Button("Check for Updates…") { check() }.pdButton(tip: "Look for a newer version")
                    }
                    Button("LanGuard Guide") { GuideWindow.showTour() }
                        .pdButton(tip: "A short tour of what LanGuard does")
                }
                .padding(.top, 4)
            }

            VStack(spacing: 8) {
                Text("Made by Roy Padina").font(PDType.title)
                Text("I'm a software engineer from Israel who builds small, focused Mac tools to fix the little annoyances in my own day — then shares them free and open source.")
                Text("If this app saves you time, a coffee on Ko-fi keeps the next one coming. ☕")
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                Link(destination: AboutInfo.koFi) {
                    Text("Support on Ko-fi ☕").frame(minWidth: 140)
                }
                .pdButton(.filled, tip: "Open Ko-fi in the browser")

                Link(destination: AboutInfo.github) {
                    Text("GitHub").frame(minWidth: 70)
                }
                .pdButton(tip: "Open the source code in the browser")
            }

            Link("Report an issue", destination: AboutInfo.issues)
                .font(.callout).foregroundStyle(Theme.look.accent)

            Divider()

            VStack(spacing: 8) {
                Text("Have an idea, or want to help build it?").font(PDType.title)
                Text("Feature requests and pull requests are welcome. Ko-fi supporters go to the front of the queue.")
                    .font(.callout)
                    .foregroundStyle(Theme.look.secondaryInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    Link(destination: URL(string: "https://github.com/roypadina/LanGuard/issues/new?template=feature_request.yml")!) {
                        Text("Request a feature").frame(minWidth: 120)
                    }
                    .pdButton(tip: "Open the form on GitHub")

                    Link(destination: URL(string: "https://github.com/roypadina/LanGuard/blob/main/CONTRIBUTING.md")!) {
                        Text("Contribute").frame(minWidth: 90)
                    }
                    .pdButton(tip: "How to help, on GitHub")
                }
            }

            Text("© Roy Padina · MIT")
                .font(.caption)
                .foregroundStyle(Theme.look.secondaryInk)
        }
        .foregroundStyle(Theme.look.ink)
        .padding(24)
        .frame(width: 380)
        .windowLook()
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
    /// Read by the caller, never here: a link read can run ifconfig, which runs the run loop under a view that is drawing.
    let adapters: [PanelState.Adapter]

    /// One page of `SettingsWindow`; the raw value is the sidebar name and window title.
    enum Pane: String, CaseIterable, Identifiable {
        case general = "General", interfaces = "Interfaces", switching = "Switching",
             protection = "Protection", about = "About"
        var id: Self { self }
        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .interfaces: "cable.connector"
            case .switching: "arrow.left.arrow.right"
            case .protection: "lock.shield"
            case .about: "info.circle"
            }
        }
    }

    private let refresh = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    init(model: AppModel, pane: Pane, adapters: [PanelState.Adapter]) { self.model = model; self.pane = pane; self.adapters = adapters }

    var body: some View {
        let _ = tick
        PDPane {
            Group {
                switch pane {
                case .general: general
                case .interfaces: interfaces
                case .switching: switching
                case .protection: protection
                case .about: about
                }
            }
            .tint(Theme.controls)  // the system writes white on it, in dark mode too
        }
        // Every 2 s the body re-evaluates (helper/login/hot-key state, status texts);
        // `let _ = tick` ties it to the timer without giving rows a new identity (keeps focus).
        .onReceive(refresh) { _ in tick &+= 1 }
    }

    // MARK: General

    @ViewBuilder private var general: some View {
        PDGroup {
            PDToggle("Auto-toggle Wi-Fi", isOn: Binding(
                get: { model.settings.autoEnabled },
                set: { model.setAuto($0) }
            ))
            LaunchAtLoginToggle(line: true)
            PDLine("Menu bar icon") {
                Picker("Menu bar icon", selection: Binding(
                    get: { model.settings.menuIconStyle },
                    set: { model.settings.menuIconStyle = $0 }
                )) {
                    ForEach(MenuIconStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fontDesign(.rounded)
            }
            PDBlock {
                Button("LanGuard Guide") { GuideWindow.showTour() }
                    .pdButton(small: true, tip: "A short tour of what LanGuard does")
            }
        }

        if !UsageData.endpoint().isEmpty {  // builds without a relay send nothing, so no switch either
            PDGroup("Usage Data", caption: "Once a day: app version, macOS version, how the app was installed, its update settings, which settings are on, counts such as automatic switches, launches and Settings opened, and which of my other apps are installed, with a random ID that isn't tied to you or your Mac. Never network names, addresses, adapter names (including names you give them in LanGuard) or your shortcut. Turning this off deletes the ID.") {
                PDToggle("Share anonymous usage data", isOn: $usageData)
                    .onChange(of: usageData) { _, on in UsageData.enabled = on }
            }
            .onAppear { usageData = UsageData.enabled }
        }
    }

    // MARK: Interfaces

    @ViewBuilder private var interfaces: some View {
        section(
            title: "Wired triggers",
            subtitle: "Wi-Fi turns off when any checked wired link is active. Virtual adapters (bridge/VPN/VM) are off by default.",
            empty: "No wired adapters found. Plug in Ethernet or a dock.",
            adapters: adapters.filter { !$0.iface.isWiFi },
            words: ("Link up", "Link down"),
            isOn: { model.settings.wiredEnabled($0) },
            set: { iface, on in
                model.settings.setWiredEnabled(iface, on)
                model.selectionChanged()
            }
        )
        .sheet(item: $renaming) { iface in
            RenameSheet(iface: iface, name: $draftName, save: { saveName(iface.bsdName, $0); renaming = nil }, cancel: { renaming = nil })
        }

        section(
            title: "Controlled Wi-Fi",
            subtitle: "These adapters get switched on/off.",
            empty: "No Wi-Fi adapter found.",
            adapters: adapters.filter(\.iface.isWiFi),
            words: ("On", "Off"),
            isOn: { model.settings.wifiEnabled($0.bsdName) },
            set: { iface, on in
                model.settings.setWiFiEnabled(iface.bsdName, on)
                model.selectionChanged()
            }
        )
    }

    private func startRename(_ iface: NetInterface) {
        draftName = iface.customName ?? ""
        renaming = iface
    }

    private func saveName(_ bsd: String, _ name: String?) {
        model.settings.setLabel(bsd, name)
    }

    // MARK: Switching

    @ViewBuilder private var switching: some View {
        PDGroup("Switch to Wi-Fi") {
            PDLine("Shortcut", problem: HotKey.inUse ? "Used by another app. Record another." : "") {
                Button(recorder.recording ? "Press keys… (Esc cancels)" : model.settings.hotKey.label) {
                    recorder.toggle(current: model.settings.hotKey, save: model.setHotKey)
                }
                .pdButton(small: true, tip: "Record another shortcut")
                .accessibilityLabel("Shortcut")
                .accessibilityValue(recorder.recording ? "Press keys" : model.settings.hotKey.label)
            }
            .onDisappear { recorder.cancel() }  // another page was opened
            explanation(
                "Before unplugging the LAN: turns Wi-Fi on, checks it reaches the internet, moves traffic to it (connection protection), then tells you it's safe to unplug. Changed your mind? Press it again (or Back to LAN in the menu) while still plugged in.",
                "Global: works in every app and wins over the same keys inside apps (e.g. cmux). Needs ⌃, ⌥ or ⌘.")
        }

        PDGroup("Notifications") {
            PDToggle("Banner when Wi-Fi turns off", isOn: Binding(
                get: { model.settings.notifyMovedToLAN },
                set: { model.settings.notifyMovedToLAN = $0 }
            ))
            PDToggle("Banner when Wi-Fi turns back on", isOn: Binding(
                get: { model.settings.notificationsEnabled },
                set: { model.settings.notificationsEnabled = $0 }
            ))
            PDToggle("Progress window while switching", isOn: Binding(
                get: { model.settings.switchProgressPopup },
                set: { model.settings.switchProgressPopup = $0 }
            ))
            PDToggle("“Safe to unplug” alert", isOn: Binding(
                get: { model.settings.safeToUnplugPopup },
                set: { model.settings.safeToUnplugPopup = $0 }
            ))
        }
    }

    // MARK: Protection

    @ViewBuilder private var protection: some View {
        PDGroup("Connection protection") {
            if NetHelper.installed {
                PDToggle("Protect connections", isOn: Binding(
                    get: { model.settings.protectionEnabled },
                    set: { model.setProtection($0) }
                ))
                if let net = model.protection.currentNetwork {
                    PDToggle("Protect this network (\(net.split(separator: "@").first ?? ""))", isOn: Binding(
                        get: { model.settings.protectedNetworks.contains(net) },
                        set: { model.setProtectThisNetwork($0) }
                    ))
                }
                PDLine("Status") {
                    Text(model.protection.status).foregroundStyle(Theme.look.secondaryInk).textSelection(.enabled)
                }
                PDBlock {
                    HStack {
                        if NetHelper.outdated {
                            Button("Update helper…") { NetHelper.install() }
                                .pdButton(small: true, tip: "Install this version's helper (admin password)")
                        }
                        Button("Uninstall helper…") { model.setProtection(false); NetHelper.remove() }
                            .pdButton(small: true, tip: "Remove the helper (admin password)")
                    }
                }
            } else {
                PDBlock {
                    Button("Install helper… (admin password once)") { NetHelper.install() }
                        .pdButton(small: true, tip: "Install the helper that protects connections")
                }
            }
            explanation(
                "Keeps connections (agents, VPNs, downloads) alive when you plug or unplug the LAN: traffic uses a stable address that moves between LAN and Wi-Fi. Only on networks where LAN and Wi-Fi share a router. IPv4 only. Not for full-tunnel VPNs (\"send all traffic\") — split-tunnel VPNs like Pritunl and Tailscale are fine.",
                "Installs a root helper (\(NetHelper.helperPath)), a guardian that removes everything if the network looks wrong, and a sudo rule for that helper only.")
        }

        PDGroup("Panic") {
            panicLine("In the menu: Restore Normal Networking (Panic).")
            panicLine("In Terminal: sudo \(NetHelper.helperPath) panic")
            panicLine("Without the helper: run `sudo -s`, then paste the one-liner from the README (section “Panic”).")
            panicLine("Or restart the Mac.")
        }
        .textSelection(.enabled)
    }

    /// What LanGuard does to the network, in full: never folded behind "More".
    private func explanation(_ first: String, _ second: String) -> some View {
        PDBlock {
            VStack(alignment: .leading, spacing: 4) {
                Text(first)
                Text(second)
            }
            .font(PDType.font(11.5))
            .foregroundStyle(Theme.look.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func panicLine(_ text: LocalizedStringKey) -> some View {
        PDBlock { Text(text).fixedSize(horizontal: false, vertical: true) }
    }

    // MARK: About

    @ViewBuilder private var about: some View {
        PDGroup {
            PDBlock {
                HStack(spacing: 10) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 40, height: 40).accessibilityHidden(true)
                    VStack(alignment: .leading) {
                        Text("LanGuard").font(PDType.title)
                        Text("Version \(AboutInfo.version)").font(PDType.font(11.5)).foregroundStyle(Theme.look.secondaryInk)
                    }
                    Spacer()
                    Button("About LanGuard") { AboutWindow.show() }
                        .pdButton(small: true, tip: "Version, links and who made it")
                    Button("Welcome Guide…") { WelcomeWindow.show() }
                        .pdButton(small: true, tip: "Show the welcome window again")
                }
            }
            if let check = AboutInfo.checkForUpdates {
                PDBlock {
                    Button("Check for Updates…") { check() }.pdButton(small: true, tip: "Look for a newer version")
                }
            }
            PDBlock {
                Button("Support on Ko-fi ☕") { NSWorkspace.shared.open(AboutInfo.koFi) }
                    .pdButton(.filled, small: true, tip: "Open Ko-fi in the browser")
            }
        }

        PDGroup("Debug", caption: "Writes a log to ~/Library/Logs/LanGuard. Turn this on, reproduce the issue, then send us the log file.") {
            PDToggle("Enable debug logging", isOn: Binding(
                get: { model.settings.debugLoggingEnabled },
                set: {
                    model.settings.debugLoggingEnabled = $0
                    if $0 { Log.write("--- debug logging enabled from Settings ---") }
                }
            ))
            PDBlock {
                HStack {
                    Button("Reveal Logs in Finder") { Log.revealInFinder() }
                        .pdButton(small: true, tip: "Show the log file in Finder")
                    Button("Clear Logs") { Log.clear() }
                        .pdButton(small: true, tip: "Delete the log files")
                }
            }
        }
    }

    private func section(
        title: String,
        subtitle: String,
        empty: String,
        adapters: [PanelState.Adapter],
        words: (active: String, inactive: String),
        isOn: @escaping (NetInterface) -> Bool,
        set: @escaping (NetInterface, Bool) -> Void
    ) -> some View {
        PDGroup(title, caption: subtitle) {
            if adapters.isEmpty {
                PDNothing(empty)
            } else {
                ForEach(adapters) { adapter in
                    let iface = adapter.iface
                    let state = adapter.active ? words.active : words.inactive
                    PDLine(iface.name, caption: iface.details, strong: true) {
                        HStack(spacing: PDSpace.gap) {
                            Group {
                                PDPill(state, symbol: adapter.active ? "circle.fill" : "circle", role: adapter.active ? .news : .quiet)
                                if iface.isVirtual { PDPill("virtual", symbol: "square.dashed", role: .quiet) }
                            }
                            .accessibilityHidden(true)  // the switch says them
                            Button { startRename(iface) } label: { Image(systemName: "pencil") }
                                .pdButton(small: true, tip: "Rename in LanGuard only")
                                .accessibilityLabel("Rename \(iface.name) in LanGuard")
                            Toggle(iface.label, isOn: Binding(
                                get: { isOn(iface) },
                                set: { set(iface, $0) }
                            ))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .accessibilityLabel([iface.label, state, iface.isVirtual ? "virtual" : ""].filter { !$0.isEmpty }.joined(separator: ", "))
                        }
                    }
                    .contentShape(Rectangle())
                    .contextMenu {
                        Button("Rename…") { startRename(iface) }
                        Button("Reset to macOS Name") { saveName(iface.bsdName, nil) }
                            .disabled(iface.customName == nil)
                    }
                }
            }
        }
    }
}

// MARK: - Switch to Wi-Fi: shortcut recorder + progress window

/// Records one key combo for the global shortcut. Shared object, not view-local state, so recording
/// survives the Settings view being rebuilt.
final class ShortcutRecorder: ObservableObject {
    static let shared = ShortcutRecorder()
    @Published private(set) var recording = false
    /// Replaced by tests.
    var register: (HotKeyCombo) -> Void = HotKey.register, unregister: () -> Void = HotKey.unregister
    var beep: () -> Void = { NSSound.beep() }
    private var monitor: Any?
    private var away: NSObjectProtocol?
    private var kept: HotKeyCombo?

    func toggle(current: HotKeyCombo, save: @escaping (HotKeyCombo) -> Void) {
        if recording { return cancel() }
        unregister() // so pressing the current combo records it instead of firing it
        recording = true
        kept = current
        // Another window or app takes the keys: the user left, and the global shortcut must work again.
        away = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: nil) { [weak self] _ in
            self?.cancel()
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 { self.cancel(); return nil } // Esc
            guard let combo = HotKeyCombo(keyCode: event.keyCode, flags: event.modifierFlags,
                                          characters: event.charactersIgnoringModifiers) else {
                self.beep() // needs ⌃, ⌥ or ⌘
                return nil
            }
            self.finish()
            save(combo)
            return nil
        }
    }

    /// Ends recording and keeps the old shortcut. Nothing while not recording.
    func cancel() {
        guard recording, let kept else { return }
        finish()
        register(kept)
    }

    private func finish() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let away { NotificationCenter.default.removeObserver(away) }
        (monitor, away) = (nil, nil)
        recording = false
    }
}

/// Floating, closeable progress window for Switch to Wi-Fi. Closing it doesn't stop the switch;
/// the hand-over closes it itself when it's safe to unplug.
@MainActor
enum ProgressPanel {
    private static var panel: NSPanel?

    static func show(_ handover: Handover) {
        StatusItemController.shared.closePanel()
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
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Switching to Wi-Fi").font(PDType.title)
            }
            Text(handover.status ?? "Done").font(PDType.rowTitle)
            Text("Keep the LAN cable plugged in. This window closes itself when it's safe to unplug.")
                .font(PDType.meta).foregroundStyle(Theme.look.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.look.ink)
        .padding(16)
        .frame(width: 320, alignment: .leading)
        .windowLook()
        .onChange(of: handover.status) { _, status in
            if let status { AccessibilityNotification.Announcement(status).post() } // VoiceOver: progress is otherwise silent
        }
    }
}

// MARK: - Alerts and the rename sheet

/// What a hand-over's words mean, for their colour: running, done, or something the user has to know.
enum SwitchText {
    static func role(_ text: String) -> PDRole {
        if text.hasSuffix("…") { return .waiting }
        return switch text { case "Safe to unplug LAN": .ready; case "Wi-Fi connected": .news; default: .fix }
    }

    static func symbol(_ text: String) -> String {
        switch role(text) { case .waiting: "arrow.left.arrow.right"; case .ready: "checkmark"; case .news: "wifi"; default: "exclamationmark.triangle.fill" }
    }
}

struct SwitchAlertView: View {
    let title: String, text: String, done: () -> Void

    var body: some View {
        PDSheet(title, text: text, icon: PDIcon(SwitchText.symbol(title)), role: SwitchText.role(title)) {} buttons: {
            Button("OK", action: done).keyboardShortcut(.defaultAction).pdButton(.filled, tip: "Close (↩)")
                .background { Button("Close", action: done).keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true) }
        }
        .textSelection(.enabled)
        .frame(width: 360)
        .windowLook()
    }
}

/// The alert at the end of Switch to Wi-Fi. Modal like an `NSAlert`: `NSApp.abortModal()` closes it when the LAN is unplugged.
@MainActor
enum SwitchAlert {
    static func run(_ title: String, _ text: String) {
        StatusItemController.shared.closePanel()
        let panel = make(title, text)
        panel.center()
        AccessibilityNotification.Announcement("\(title). \(text)").post()
        NSApp.runModal(for: panel)
        panel.orderOut(nil)
    }

    static func make(_ title: String, _ text: String) -> NSPanel {
        let host = NSHostingController(rootView: SwitchAlertView(title: title, text: text) { NSApp.stopModal() })
        let panel = NSPanel(contentViewController: host)
        panel.styleMask = [.titled]
        panel.title = "LanGuard"
        panel.level = .modalPanel
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        return panel
    }
}

/// Settings > Interfaces, the pencil: a name only LanGuard uses.
struct RenameSheet: View {
    let iface: NetInterface
    @Binding var name: String
    /// nil: back to the macOS name.
    let save: (String?) -> Void, cancel: () -> Void

    var body: some View {
        PDSheet("Rename Adapter in LanGuard",
                text: "Only LanGuard uses this name. It doesn't change the adapter's name in macOS (System Settings > Network), which stays \"\(iface.macOSName)\".",
                icon: "pencil") {
            TextField("Name", text: $name, prompt: Theme.look.example(iface.macOSName)).labelsHidden().pdField()
        } buttons: {
            if iface.customName != nil {
                Button("Reset to macOS Name") { save(nil) }.pdButton(tip: "Use \(iface.macOSName) again")
            }
            Button("Cancel", action: cancel).keyboardShortcut(.cancelAction).pdButton(tip: "Keep the name as it is (esc)")
            Button("Rename") { save(name) }.keyboardShortcut(.defaultAction).pdButton(.filled, tip: "Save the name (↩)")
        }
        .frame(width: 420)
        .windowLook()
    }
}
