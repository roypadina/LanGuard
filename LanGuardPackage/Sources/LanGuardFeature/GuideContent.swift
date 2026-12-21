import SwiftUI

/// The app's side of the guide kit (GuideState.swift + GuideWindow.swift are vendored and identical everywhere): the
/// adapter, the pages and their pictures. A change users can see updates this file in the same change: a `news` page
/// stamped NEXT (or, for a feature that has one, an updated stamp of NEXT plus a changed line), every `tour` page
/// that describes it, and the CHANGELOG.
@MainActor
enum GuideApp {
    static let name = "LanGuard"
    /// The app's site page, else its GitHub releases.
    static let releaseNotes = URL(string: "https://apps.roypadina.synology.me/apps/languard/")!
    /// Marketing version (CFBundleShortVersionString).
    static var version: String { SupportPrompt.appVersion }
    /// Other windows the guide waits for: Welcome, the Ko-fi card, a shortcut being recorded, an alert (Switch to
    /// Wi-Fi's) or a sheet. Not `handover.status`: it stays set after a finished switch.
    static var isBusy: Bool {
        WelcomeWindow.isShowing || SupportPrompt.showing || FeedbackPrompt.showing || ShortcutRecorder.shared.recording
            || NSApp.modalWindow != nil
            || NSApp.windows.contains { $0.attachedSheet != nil }
    }
    /// Like every other LanGuard window: Dock icon while open, brought to the front.
    static func present(_ window: NSWindow) {
        AccessoryWindows.shared.show(window)
    }

    /// A release with Added/Changed entries that deliberately gets no What's New page: set to that version.
    static let reviewedFor = "1.6.0"

    static let tour: [GuidePage] = [
        GuidePage(tour: "menu-bar", introduced: "1.5.0",
                  title: "LanGuard lives in the menu bar",
                  text: "Its icon shows LAN, Wi-Fi or paused. Click it for Settings…, Switch to Wi-Fi (Safe Unplug) and Auto-Toggle Wi-Fi. LanGuard Guide in the same menu opens this guide again.",
                  picture: "The LanGuard menu open under its icon, with LanGuard Guide highlighted.", art: .menuBar),
        GuidePage(tour: "follow-cable", introduced: "1.5.0",
                  title: "Wi-Fi follows your cable",
                  text: "Plug in the LAN and Wi-Fi turns off once the LAN reaches the internet. Unplug it and Wi-Fi comes back on. Turn Wi-Fi on by hand and it stays on until the next unplug.",
                  picture: "A plugged-in LAN with Wi-Fi off, and an unplugged LAN with Wi-Fi on.", art: .followCable),
        GuidePage(tour: "interfaces", introduced: "1.5.0", updated: "1.7.0", changed: "Adapters can be renamed in LanGuard",
                  title: "Choose which adapters count",
                  text: "Settings › Interfaces lists your wired adapters and your Wi-Fi. A checked wired adapter turns Wi-Fi off while its link is up; virtual ones, such as VPN adapters, start unchecked. Click the pencil to rename an adapter in LanGuard only.",
                  picture: "Settings, Interfaces: a renamed USB LAN adapter with its link up, an unchecked virtual adapter and the Wi-Fi, each with a pencil.", art: .interfaces),
        GuidePage(tour: "switch-to-wifi", introduced: "1.5.0",
                  title: "Switch to Wi-Fi before you unplug",
                  text: "Choose Switch to Wi-Fi (Safe Unplug) in the menu or press its shortcut, ⌃⌥⇧⌘L by default. Wi-Fi turns on and, with protection on, traffic moves to it before Safe to unplug LAN shows. Press it again while plugged in to go back to LAN.",
                  picture: "The Safe to unplug LAN alert after a switch to Wi-Fi.", art: .switchToWiFi),
        GuidePage(tour: "protection", introduced: "1.5.0",
                  title: "Keep connections alive",
                  text: "Optional: in Settings › Protection, click Install helper… (admin password once). With Protect connections on, open connections survive plugging and unplugging on networks where LAN and Wi-Fi share a router.",
                  picture: "Settings, Protection: Protect connections and Protect this network on, status On.", art: .protection),
        GuidePage(tour: "panic", introduced: "1.5.0",
                  title: "One click back to normal networking",
                  text: "With the helper installed, Restore Normal Networking (Panic) sits at the top of the menu. It removes everything protection added. Re-Enable Connection Protection in the same menu turns it back on.",
                  picture: "The menu with Restore Normal Networking (Panic) at the top.", art: .panic),
        GuidePage(tour: "settings", introduced: "1.5.0",
                  title: "Make it yours in Settings",
                  text: "In Settings › Switching, click the shortcut to record your own, and turn banners, the progress window and the “Safe to unplug” alert on or off. Settings › General has Open at Login and the menu bar icon style.",
                  picture: "Settings, General: Auto-toggle Wi-Fi, Open at Login and the menu bar icon styles.", art: .settings)
    ]

    /// What's New pages, one per feature worth showing after an update. The adoption release starts with the
    /// standard page that points existing users at the tour.
    static let news: [GuidePage] = [
        GuidePage(news: "guide", introduced: "1.5.0",
                  title: "New: the LanGuard Guide",
                  text: "A short guide walks through the menu, Switch to Wi-Fi, connection protection and Panic. Open it any time from LanGuard Guide in the menu, in About or in Settings › General.",
                  picture: "The first page of the LanGuard Guide.", art: .menuBar, guide: "menu-bar"),
        GuidePage(news: "rename-adapters", introduced: "1.7.0",
                  title: "Give your adapters your own names",
                  text: "In Settings › Interfaces, click the pencil next to an adapter and type a name. LanGuard uses it in Settings and the Wi-Fi off banner; the name in System Settings › Network stays as it is. Reset to macOS Name undoes it.",
                  picture: "Settings, Interfaces: a USB LAN adapter renamed Desk dock, with a pencil next to every adapter.", art: .interfaces, guide: "interfaces"),
        GuidePage(news: "fixes", introduced: "1.6.1", updated: "1.7.0", changed: "Lists the fixes in this update",
                  title: "Fixes in this update",
                  text: "Settings › Interfaces takes adapter names from your current network Location only, so names from your other Locations stay out of the list.",
                  picture: "Settings, Interfaces: each adapter with its name from the current Location.", art: .interfaces)
    ]
}

/// The app target's way in: the kit's types are internal to this package.
@MainActor
public enum Guide {
    /// Read while the app finishes launching (Open at Login = SMAppService main-app login item).
    public static var launchedAtLogin: Bool { GuideLauncher.launchedAtLogin }
    public static func start(existingInstall: Bool, quietLaunch: Bool) {
        GuideLauncher.start(existingInstall: existingInstall, quietLaunch: quietLaunch)
    }
    public static func userOpenedApp() { GuideLauncher.userOpenedApp() }
}

/// One picture per page; a What's New page adds its case here and its view in `GuidePicture`.
enum GuideArt: CaseIterable { case menuBar, followCable, interfaces, switchToWiFi, protection, panic, settings }

/// One page's picture: drawn copies of LanGuard's menu, Settings panes and alert with the app's real labels and
/// made-up adapters and addresses. Never the user's network, inert, fits 512 × 250. (The real views read live
/// interfaces and the helper, so they are not used here.)
struct GuidePicture: View {
    let art: GuideArt

    var body: some View {
        switch art {
        case .menuBar: menuBar
        case .followCable: followCable
        case .interfaces: interfaces
        case .switchToWiFi: switchToWiFi
        case .protection: protection
        case .panic: panic
        case .settings: settings
        }
    }

    // MARK: menu

    private var menuBar: some View {
        menu(state: .lan) {
            menuRow("Wired: en7  ·  Wi-Fi: off", dim: true)
            menuRow("Protection: Off — helper not installed", dim: true)
            menuDivider
            menuRow("Switch to Wi-Fi (Safe Unplug)   \(HotKeyCombo.default.label)")
            menuRow("Auto-Toggle Wi-Fi", checked: true)
            menuDivider
            menuRow("Settings…", key: "⌘,")
            menuRow("About LanGuard")
            menuRow("LanGuard Guide", highlighted: true)
        }
    }

    private var panic: some View {
        menu(state: .lan) {
            menuRow("Restore Normal Networking (Panic)", symbol: "exclamationmark.triangle", highlighted: true)
            menuDivider
            menuRow("Wired: en7  ·  Wi-Fi: off", dim: true)
            menuRow("Protection: On · 192.168.1.240 on en7", dim: true)
            menuDivider
            menuRow("Switch to Wi-Fi (Safe Unplug)   \(HotKeyCombo.default.label)")
            menuRow("Auto-Toggle Wi-Fi", checked: true)
        }
    }

    /// The menu bar with LanGuard's icon (Icon + label style) and its menu open below it.
    private func menu<Rows: View>(state: MenuState, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 14) {
                HStack(spacing: 3) { Image(systemName: state.symbol); Text(state.label) }
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
                Image(systemName: "wifi.slash")
                Text("Mon 9:41")
            }
            .font(.system(size: 13))
            .padding(.horizontal, 12).frame(height: 24)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .background(.bar)
            VStack(alignment: .leading, spacing: 0) { rows() }
                .padding(5)
                .frame(width: 330)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
                .padding(.trailing, 60)
        }
        .padding(.top, 8)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var menuDivider: some View { Divider().padding(.vertical, 3) }

    private func menuRow(_ title: String, key: String? = nil, symbol: String? = nil, checked: Bool = false, dim: Bool = false,
                         highlighted: Bool = false) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "checkmark").font(.caption.weight(.semibold)).opacity(checked ? 1 : 0).frame(width: 12)
            if let symbol { Image(systemName: symbol) }
            Text(title).foregroundStyle(highlighted ? AnyShapeStyle(.white) : dim ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
            Spacer()
            if let key { Text(key).foregroundStyle(highlighted ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary)) }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 6).frame(height: 20)
        .background(highlighted ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 4))
    }

    // MARK: Wi-Fi follows the cable

    private var followCable: some View {
        VStack(spacing: 18) {
            cableRow(plugged: true, icon: "wifi.slash", wifi: "Wi-Fi off", state: .lan)
            cableRow(plugged: false, icon: "wifi", wifi: "Wi-Fi on", state: .wifi)
        }
        .padding(18)
        .frame(width: 440)
        .background(.background, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
    }

    private func cableRow(plugged: Bool, icon: String, wifi: String, state: MenuState) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "cable.connector").font(.title).frame(width: 36)
                .foregroundStyle(plugged ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            Text(plugged ? "LAN plugged in" : "LAN unplugged").font(.headline).frame(width: 120, alignment: .leading)
            Image(systemName: "arrow.right").foregroundStyle(.secondary)
            Image(systemName: icon).font(.title2).frame(width: 30)
                .foregroundStyle(plugged ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
            Text(wifi).frame(width: 64, alignment: .leading)
            Spacer()
            HStack(spacing: 3) { Image(systemName: state.symbol); Text(state.label) }
                .font(.system(size: 12))
                .fixedSize()
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
                .frame(width: 64, alignment: .trailing)
        }
    }

    // MARK: Settings panes

    private var interfaces: some View {
        pane("Interfaces") {
            Text("Wired triggers").font(.headline)
            adapter("Desk dock  (USB 10/100/1000 LAN, en7)", "Link up", active: true, on: true)
            adapter("Thunderbolt Bridge  (bridge0)", "Link down", active: false, on: false, virtual: true)
            Text("Controlled Wi-Fi").font(.headline).padding(.top, 6)
            adapter("Wi-Fi  (en0)", "Off", active: false, on: true)
        }
    }

    private func adapter(_ name: String, _ word: String, active: Bool, on: Bool, virtual: Bool = false) -> some View {
        HStack(spacing: 8) {
            Image(systemName: active ? "circle.fill" : "circle")
                .foregroundStyle(active ? Color.green : Color.secondary)
                .imageScale(.small)
            Text(name)
            Text(word).foregroundStyle(.secondary)
            if virtual {
                Text("virtual")
                    .font(.caption2)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(Color.secondary.opacity(0.15), in: Capsule())
                    .foregroundStyle(.secondary)
            }
            Image(systemName: "pencil").foregroundStyle(.secondary)
            Spacer()
            toggle(on)
        }
    }

    private var protection: some View {
        pane("Protection") {
            Text("Connection protection").font(.headline)
            row("Protect connections") { toggle(true) }
            row("Protect this network (192.168.1.1)") { toggle(true) }
            row("Status") { Text("On · 192.168.1.240 on en7").foregroundStyle(.secondary) }
            HStack { Spacer(); button("Uninstall helper…") }
        }
    }

    private var settings: some View {
        pane("General") {
            row("Auto-toggle Wi-Fi") { toggle(true) }
            row("Open at Login") { toggle(true) }
            Divider().padding(.vertical, 2)
            row("Menu bar icon") {
                HStack(spacing: 0) {
                    ForEach(MenuIconStyle.allCases) { style in
                        Text(style.title).font(.system(size: 12)).padding(.horizontal, 8).padding(.vertical, 2)
                            .background(style == .symbolWithLabel ? AnyShapeStyle(.background) : AnyShapeStyle(.clear),
                                        in: RoundedRectangle(cornerRadius: 5))
                    }
                }
                .padding(2)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
            }
        }
    }

    /// A Settings window with its toolbar tabs, the named one selected, and a grouped form.
    private func pane<Content: View>(_ selected: String, @ViewBuilder content: () -> Content) -> some View {
        let tabs: [(String, String)] = [("General", "gearshape"), ("Interfaces", "cable.connector"),
                                        ("Switching", "arrow.left.arrow.right"), ("Protection", "lock.shield"), ("About", "info.circle")]
        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(tabs, id: \.0) { tab in
                    VStack(spacing: 2) {
                        Image(systemName: tab.1).font(.system(size: 15))
                        Text(tab.0).font(.system(size: 10))
                    }
                    .frame(width: 66, height: 40)
                    .foregroundStyle(tab.0 == selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .background(tab.0 == selected ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 6))
                }
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(.bar)
            Divider()
            VStack(alignment: .leading, spacing: 8) { content() }
                .font(.system(size: 13))
                .padding(12)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
                .padding(12)
        }
        .frame(width: 460)
        .background(.background, in: RoundedRectangle(cornerRadius: 10))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
    }

    private func row<Value: View>(_ label: String, @ViewBuilder value: () -> Value) -> some View {
        HStack { Text(label); Spacer(); value() }
    }

    private func toggle(_ on: Bool) -> some View {
        Capsule().fill(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
            .frame(width: 26, height: 15)
            .overlay(Circle().fill(.white).padding(1.5).shadow(radius: 0.5), alignment: on ? .trailing : .leading)
    }

    private func button(_ title: String, prominent: Bool = false) -> some View {
        Text(title).font(.system(size: 13))
            .foregroundStyle(prominent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 10).padding(.vertical, 3)
            .background(prominent ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary), in: RoundedRectangle(cornerRadius: 5))
    }

    // MARK: Switch to Wi-Fi

    /// The alert at the end of Switch to Wi-Fi (Handover.toWiFi), with its real title and text.
    private var switchToWiFi: some View {
        VStack(spacing: 10) {
            Image(systemName: "cable.connector").font(.system(size: 34)).foregroundStyle(.tint)
            Text("Safe to unplug LAN").font(.headline)
            Text("Traffic now goes over Wi-Fi. Unplugging the LAN won't drop any connection.")
                .font(.system(size: 12)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            button("OK", prominent: true).frame(maxWidth: .infinity)
        }
        .padding(18)
        .frame(width: 260)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator))
    }
}
