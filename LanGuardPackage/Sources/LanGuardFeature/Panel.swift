import AppKit
import Combine
import PadinaDesignSystem
import SwiftUI

/// All the panel shows, read once per redraw: a plain value, so pictures and tests use made-up networks.
struct PanelState {
    struct Adapter: Identifiable {
        let iface: NetInterface
        /// Link up (wired) or powered on (Wi-Fi).
        var active: Bool
        /// The Settings > Interfaces switch: a wired adapter that turns Wi-Fi off, a Wi-Fi that LanGuard switches.
        var used: Bool
        var id: String { iface.bsdName }
    }

    var adapters: [Adapter]
    var wiredUp: Bool, auto: Bool, switchedToWiFi: Bool
    /// What a running or finished hand-over says.
    var handover: String?
    var protection: String
    var canPanic: Bool, panicked: Bool
    var hotKey: String

    var wifiOn: Bool { adapters.contains { $0.iface.isWiFi && $0.active } }

    /// A Mac has many ports with nothing in them, and virtual adapters: the first two real ones keep a card, the rest fold into one line,
    /// so Wi-Fi and protection stay in view. A link always has a card.
    var shownWired: [Adapter] {
        let wired = adapters.filter { !$0.iface.isWiFi }
        let idle = Set(wired.filter { !$0.active && !($0.iface.isVirtual && !$0.used) }.prefix(max(0, 2 - wired.filter(\.active).count)).map(\.id))
        return wired.filter { $0.active || idle.contains($0.id) }
    }
    var foldedWired: [Adapter] {
        let shown = Set(shownWired.map(\.id))
        return adapters.filter { !$0.iface.isWiFi && !shown.contains($0.id) }
    }

    /// Any real wired link (or a virtual one LanGuard uses), used or not, so the header never contradicts a card.
    /// `wiredUp` is only the used ones: it drives the button.
    var sentence: String {
        let link = adapters.contains { !$0.iface.isWiFi && $0.active && (!$0.iface.isVirtual || $0.used) }
        return switch (link, wifiOn) {
        case (true, true): "LAN and Wi-Fi are on"
        case (true, false): "You're on the LAN"
        case (false, true): "You're on Wi-Fi"
        case (false, false): "No LAN, Wi-Fi is off"
        }
    }

    /// `Protection.status` in a word and a role; `protectionLine` has the rest.
    var protectionPill: PDPill {
        if protection.contains("FAILED") { return PDPill("Failed", symbol: "exclamationmark.triangle.fill", role: .fix) }
        if protection.contains("helper update needed") { return PDPill("Update helper", symbol: "arrow.down.circle", role: .turn) }
        if protection.hasPrefix("On") { return PDPill("On", symbol: "lock.shield.fill", role: .news) }
        if protection.hasPrefix("Off") { return PDPill("Off", symbol: "shield.slash", role: .quiet) }
        return PDPill("Waiting", symbol: "hourglass", role: .waiting)  // Paused until…, Moving…, Waiting for…
    }

    /// The status without the word the pill says: "192.168.1.240 on en7".
    var protectionLine: String {
        guard ["On", "Off"].contains(protectionPill.text) else { return protection }
        if protection == protectionPill.text { return "" }
        guard let sign = ["On · ", "Off — "].first(where: protection.hasPrefix) else { return protection }
        let rest = protection.dropFirst(sign.count)
        return rest.prefix(1).uppercased() + rest.dropFirst()
    }

    static func row(_ adapter: Adapter) -> PDRowContent {
        let iface = adapter.iface
        let state = iface.isWiFi ? (adapter.active ? "On" : "Off") : (adapter.active ? "Link up" : "Link down")
        var row = PDRowContent(iface.name, role: adapter.active ? .news : .quiet,
                               kind: PDKind(iface.isWiFi ? "Wi-Fi" : "Wired", icon: PDIcon(iface.isWiFi ? (adapter.active ? "wifi" : "wifi.slash") : "cable.connector")))
        row.strong = adapter.active
        row.stateSentence = state
        row.place = iface.details
        row.pills = [PDPill(state, symbol: adapter.active ? "circle.fill" : "circle", role: adapter.active ? .news : .quiet)]
        if iface.isVirtual { row.pills.append(PDPill("Virtual", symbol: "square.dashed", role: .quiet)) }
        return row
    }
}

extension PanelState {
    init(_ model: AppModel) {
        self.init(adapters: InterfaceCatalog.all().map {
                      Adapter(iface: $0, active: $0.isWiFi ? model.wifiPoweredOn($0.bsdName) : model.linkActive($0.bsdName),
                              used: $0.isWiFi ? model.settings.wifiEnabled($0.bsdName) : model.settings.wiredEnabled($0))
                  },
                  wiredUp: model.engine.wiredUp, auto: model.settings.autoEnabled, switchedToWiFi: model.handover.switchedToWiFi,
                  handover: model.handover.status, protection: model.protection.status,
                  canPanic: NetHelper.installed || NetHelper.state() != nil, panicked: NetHelper.panicked, hotKey: model.settings.hotKey.label)
    }
}

/// What the panel's controls do: the same calls as the menu and Settings.
struct PanelActions {
    var setUsed: (NetInterface, Bool) -> Void = { _, _ in }
    var setAuto: (Bool) -> Void = { _ in }
    var switchToWiFi: () -> Void = {}
    var backToLAN: () -> Void = {}
    var panic: () -> Void = {}
    var rearm: () -> Void = {}
    var settings: () -> Void = {}
    var menu: () -> NSMenu = { NSMenu() }
}

/// What a click on the menu bar icon opens: how the Mac is connected, a card per adapter, auto-toggle, protection, Switch to Wi-Fi.
struct LanPanelView: View {
    static let width: CGFloat = 400

    let state: PanelState, actions: PanelActions
    /// The screen's room under the menu bar.
    var room: CGFloat = 700
    @State var showsFolded = false
    @State private var scroll = PDScroll()
    @State private var barHeight: CGFloat = 0
    private let theme = Theme.look

    private var wired: [PanelState.Adapter] { state.shownWired }
    private var wifi: [PanelState.Adapter] { state.adapters.filter(\.iface.isWiFi) }
    private var folded: [PanelState.Adapter] { state.foldedWired }

    /// At most this high; a test holds it against the real height.
    private var fits: Bool {
        let cards = wired.count + wifi.count + (showsFolded ? folded.count : 0)
        let more = (folded.isEmpty ? 0 : 48) + (state.handover == nil ? 0 : 56) + (state.panicked ? 36 : 0) + (state.protection.count > 50 ? 40 : 0)
        return 440 + CGFloat(cards * 84 + more) <= room
    }

    var body: some View {
        VStack(spacing: 0) {
            if fits {
                PanelHeader(state: state, menu: actions.menu)
                bar
                list
            } else {
                ZStack(alignment: .top) {
                    ScrollView { list.pdScrolls(scroll, bar: barHeight) }.pdUnderHeader(bar: barHeight)
                    VStack(spacing: 0) {
                        PanelHeader(state: state, scroll: scroll, menu: actions.menu)
                        bar.background(theme.window)
                            .background(GeometryReader { g in Color.clear.onAppear { barHeight = g.size.height }.onChange(of: g.size.height) { barHeight = $1 } })
                    }
                }
            }
            footer
        }
        .frame(width: Self.width, height: fits ? nil : room)
        .panelLook()
    }

    @ViewBuilder private var bar: some View {
        if let text = state.handover {
            PDBanner(text, symbol: SwitchText.symbol(text), role: SwitchText.role(text)) {}
                .padding(.horizontal, PDSpace.edge).padding(.top, 10)
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: PDSpace.gap) {
            PDHeading("Wired").padding(.top, -8)
            if wired.isEmpty {
                Text(folded.isEmpty ? "No wired adapters found. Plug in Ethernet or a dock." : "Nothing is plugged in.").font(PDType.meta).foregroundStyle(theme.secondaryInk).padding(.horizontal, 4)
            }
            ForEach(wired) { AdapterCard(adapter: $0, set: actions.setUsed) }
            if !folded.isEmpty {
                PDFold("\(folded.count) more without a link", role: .quiet, icon: "cable.connector", open: showsFolded, tip: "Show the other wired and virtual adapters") { showsFolded.toggle() }
                    .pdCard()
                if showsFolded { ForEach(folded) { AdapterCard(adapter: $0, set: actions.setUsed) } }
            }
            PDHeading("Wi-Fi")
            if wifi.isEmpty {
                Text("No Wi-Fi adapter found.").font(PDType.meta).foregroundStyle(theme.secondaryInk).padding(.horizontal, 4)
            }
            ForEach(wifi) { AdapterCard(adapter: $0, set: actions.setUsed) }
            PDHeading("LanGuard")
            autoCard
            ProtectionCard(state: state, panic: actions.panic, rearm: actions.rearm)
        }
        .padding(.horizontal, PDSpace.card).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var autoCard: some View {
        var row = PDRowContent("Auto-Toggle Wi-Fi", role: state.auto ? .news : .quiet, kind: PDKind("Setting", icon: PDIcon(state.auto ? "arrow.triangle.2.circlepath" : "pause.fill")))
        row.strong = state.auto
        row.stateSentence = state.auto ? "On" : "Off"
        row.place = state.auto ? "Off when the cable is in, on when it is out" : "Paused: Wi-Fi stays as you set it"
        return PDListRow(row, placeLines: 2) {
            PanelSwitch(label: "Auto-Toggle Wi-Fi", tip: "Turn Wi-Fi off and on with the cable", isOn: state.auto, set: actions.setAuto)
        }
        .pdCard()
    }

    private var footer: some View {
        HStack(spacing: PDSpace.gap) {
            if state.switchedToWiFi {
                Button("Back to LAN", systemImage: "cable.connector", action: actions.backToLAN).keyboardShortcut(.defaultAction)
                    .pdButton(.filled, tip: "Move traffic back to the cable (↩)")
            } else {
                Button("Switch to Wi-Fi (Safe Unplug)", systemImage: "wifi", action: actions.switchToWiFi).keyboardShortcut(.defaultAction)
                    .pdButton(.filled, tip: state.wiredUp ? "Turn Wi-Fi on and move traffic to it before you unplug (↩)" : "Only while a cable is in")
                    .disabled(!state.wiredUp)
            }
            Text(verbatim: state.hotKey).font(PDType.meta).foregroundStyle(theme.secondaryInk).lineLimit(1)
                .pdTip("The same from any app").accessibilityLabel("Shortcut \(state.hotKey)")
            Spacer(minLength: 4)
            Button("Settings", action: actions.settings).keyboardShortcut(",").pdButton(tip: "Open Settings (⌘,)")
        }
        .padding(.horizontal, PDSpace.edge).padding(.vertical, 9)
        .overlay(alignment: .top) { Rectangle().fill(theme.stroke).frame(height: 1) }
    }
}

struct PanelHeader: View {
    let state: PanelState
    var scroll: PDScroll?
    var menu: () -> NSMenu = { NSMenu() }

    var body: some View {
        let active = state.adapters.filter(\.active).count
        PDHeader(state.sentence, counts: [PDCount(.news, active, words: "on"), PDCount(.quiet, state.adapters.count - active, words: "off")],
                 tip: "Your network adapters", status: PDStatus(state.auto ? "Wi-Fi follows the cable" : "Auto-toggle is paused"), scroll: scroll) {
            Text(verbatim: "LanGuard").font(PDType.heading).foregroundStyle(Theme.look.accent)
        } more: {
            PDMenuButton(menu: menu) {
                Image(systemName: "ellipsis.circle").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.look.accent).accessibilityLabel("More")
            }
            .keyboardShortcut("m")
            .pdTip("More: Guide, About, Report a Bug, Quit (⌘M)")
        }
    }
}

/// An adapter's state, and whether LanGuard uses it: the switch in Settings > Interfaces. It never turns the adapter itself on or off.
struct AdapterCard: View {
    let adapter: PanelState.Adapter, set: (NetInterface, Bool) -> Void

    var body: some View {
        let iface = adapter.iface
        PDListRow(PanelState.row(adapter)) {
            VStack(alignment: .trailing, spacing: 4) {
                PanelSwitch(label: iface.isWiFi ? "LanGuard switches \(iface.name)" : "\(iface.name) turns Wi-Fi off",
                            tip: iface.isWiFi ? "On: LanGuard turns this Wi-Fi off and on with the cable. Off: it leaves it alone"
                                : "On: Wi-Fi goes off while this link is up. Off: LanGuard ignores this adapter",
                            isOn: adapter.used) { set(iface, $0) }
                Text(iface.isWiFi ? "Follows the cable" : "Turns Wi-Fi off").font(PDType.small).foregroundStyle(Theme.look.secondaryInk).accessibilityHidden(true)
            }
        }
        .pdCard()
    }
}

struct ProtectionCard: View {
    let state: PanelState, panic: () -> Void, rearm: () -> Void

    var body: some View {
        let pill = state.protectionPill
        var row = PDRowContent("Connection Protection", role: pill.role, kind: PDKind("Protection", icon: "lock.shield.fill"))
        row.strong = pill.role != .quiet
        row.stateSentence = pill.text
        row.place = state.protectionLine
        row.pills = [pill]
        return VStack(alignment: .leading, spacing: 0) {
            PDListRow(row, placeLines: 4)
            if state.canPanic {
                PDFlow(spacing: PDSpace.gap) {
                    Button("Restore Normal Networking (Panic)", systemImage: "exclamationmark.triangle", action: panic)
                        .pdButton(tip: "Remove everything protection added, now")
                    if state.panicked {
                        Button("Re-Enable Connection Protection", action: rearm).pdButton(.tinted, tip: "Turn protection back on")
                    }
                }
                .padding(.leading, 50).padding([.trailing, .bottom], PDSpace.inner)
            }
        }
        .pdCard()
        .accessibilityElement(children: .contain)
    }
}

private struct PanelSwitch: View {
    let label: String, tip: String, isOn: Bool, set: (Bool) -> Void

    var body: some View {
        Toggle(label, isOn: Binding(get: { isOn }, set: set)).toggleStyle(.switch).controlSize(.small).labelsHidden().tint(Theme.controls).pdTip(tip)
    }
}

extension View {
    func panelLook() -> some View { foregroundStyle(Theme.look.ink).windowLook() }
}

/// The running app's state for the panel. Read here, never in a view's body: a link read can run `ifconfig`, whose wait turns the run
/// loop, and a redraw inside a redraw ends the app. Every 2 s like Settings: a Wi-Fi switched in Control Center sends no event here.
@MainActor
final class PanelFeed: ObservableObject {
    @Published private(set) var state: PanelState
    private var changes: Set<AnyCancellable> = []
    private var reading = false

    /// A fixed state, for pictures and tests.
    init(state: PanelState) { self.state = state }

    /// `read` is replaced by tests: made-up adapters instead of this Mac's.
    init(_ model: AppModel, read: @escaping (AppModel) -> PanelState = PanelState.init) {
        state = read(model)
        // objectWillChange comes before the change: read a turn later.
        model.objectWillChange.map { _ in }.merge(with: Timer.publish(every: 2, on: .main, in: .common).autoconnect().map { _ in })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, !self.reading else { return }
                    self.reading = true
                    self.state = read(model)
                    self.reading = false
                }
            }
            .store(in: &changes)
    }
}

struct LivePanel: View {
    @ObservedObject var feed: PanelFeed
    let actions: PanelActions, room: CGFloat

    var body: some View { LanPanelView(state: feed.state, actions: actions, room: room) }
}
