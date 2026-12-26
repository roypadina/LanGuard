// LanGuard demo: the app's real panel (LanPanelView), progress window (SwitchProgressView's words) and alert (SwitchAlertView), compiled
// from its sources and drawn into bitmaps, never shown. Status item from the real MenuState ("Icon + label" style). Made-up data only:
// wired adapter en7 "USB 10/100/1000 LAN", Wi-Fi en0, stable address 192.168.1.240. Nothing on the network is touched.
import AppKit
import PadinaDesignSystem
import SwiftUI

// MARK: - menu bar: the kit always draws the system Wi-Fi glyph as on; while Wi-Fi is off it is redrawn as wifi.slash

@MainActor private func whiteSymbol(_ name: String) -> CGImage {
    renderView(Image(systemName: name).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.95)))!
}

/// Where the kit put its "wifi" glyph (same walk as Canvas.menuBar: clock, then switch.2, battery.100, wifi, right to left).
@MainActor private let systemWiFiRect: CGRect = {
    let clockW = NSAttributedString(string: Demo.clock, attributes: [.font: NSFont.systemFont(ofSize: 13)]).size().width
    func w(_ n: String) -> CGFloat {
        let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        return NSImage(systemSymbolName: n, accessibilityDescription: nil)!.withSymbolConfiguration(cfg)!.size.width
    }
    let right = Demo.size.width - 16 - clockW - 18 - w("switch.2") - 16 - w("battery.100") - 16
    return CGRect(x: right - w("wifi"), y: 0, width: w("wifi"), height: Demo.barHeight)
}()

@MainActor private func drawBar(_ c: Canvas, _ state: MenuState, wifiOn: Bool, active: Bool = false) -> CGRect {
    let f = c.menuBar(app: StatusItem(symbol: state.symbol, text: state.label), appActive: active)  // StatusItemController.draw, .symbolWithLabel
    if !wifiOn {
        let r = systemWiFiRect.insetBy(dx: -3, dy: 2)
        let px = CGRect(x: r.minX * Demo.scale, y: r.minY * Demo.scale, width: r.width * Demo.scale, height: r.height * Demo.scale)
        c.draw(Wallpaper.image.cropping(to: px.integral)!, in: r)
        let s = whiteSymbol("wifi.slash")
        let sw = CGFloat(s.width) / Demo.scale, sh = CGFloat(s.height) / Demo.scale
        c.draw(s, in: CGRect(x: systemWiFiRect.midX - sw / 2, y: (Demo.barHeight - sh) / 2, width: sw, height: sh))
    }
    return f
}

// MARK: - the app's windows (drawn into bitmaps, never shown)

private let appIcon = NSImage(contentsOfFile: ProcessInfo.processInfo.environment["LANGUARD_ICON"]!)!

/// The "Wi-Fi off" banner Handover.toLAN posts (lanName = the wired adapter's name).
private struct BannerView: View {
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(nsImage: appIcon).resizable().frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                HStack { Text("Wi-Fi off").font(.system(size: 13, weight: .semibold)); Spacer(); Text("now").font(.system(size: 12)).foregroundStyle(.secondary) }
                Text("Traffic is on USB 10/100/1000 LAN — Wi-Fi turned off.").font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.white)
        .padding(12).frame(width: 344, alignment: .leading)
    }
}

/// SwitchProgressView with a fixed status: the real one reads a live hand-over. Status texts from Handover.toWiFi.
private struct ProgressBody: View {
    let status: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Switching to Wi-Fi").font(PDType.title)
            }
            Text(status).font(PDType.rowTitle)
            Text("Keep the LAN cable plugged in. This window closes itself when it's safe to unplug.")
                .font(PDType.meta).foregroundStyle(Theme.look.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.look.ink)
        .padding(16)
        .frame(width: 320, alignment: .leading)
        .windowLook()
    }
}

@MainActor private func window(_ view: some View, title: String, styleMask: NSWindow.StyleMask) -> CGImage {
    let host = NSHostingController(rootView: view.environment(\.colorScheme, .dark))
    host.sizingOptions = .preferredContentSize
    host.view.setFrameSize(host.view.fittingSize)  // offscreen the window never resizes itself to the controller: size the view first
    return captureWindow(controller: host, title: title, styleMask: styleMask)!
}

/// Draws switches in their colours, as the panel's own window does.
private final class ActiveWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    @objc(_hasActiveAppearance) var active: Bool { true }
    @objc(hasKeyAppearance) var keyAppearance: Bool { true }
}

private let panelScale: CGFloat = 0.8

/// What a click on the icon opens: docked, protected, Wi-Fi off. A little smaller than life, to stay clear of the caption.
@MainActor private func panelImage() -> CGImage {
    let state = PanelState(adapters: [.init(iface: NetInterface(bsdName: "en7", displayName: "USB 10/100/1000 LAN", isWiFi: false), active: true, used: true),
                                      .init(iface: NetInterface(bsdName: "en0", displayName: "Wi-Fi", isWiFi: true), active: false, used: true)],
                           wiredUp: true, auto: true, switchedToWiFi: false, handover: nil, protection: "On · 192.168.1.240 on en7",
                           canPanic: true, panicked: false, hotKey: HotKeyCombo.default.label)
    let view = NSHostingView(rootView: LanPanelView(state: state, actions: PanelActions())
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)).environment(\.controlActiveState, .key))
    view.frame.size = view.fittingSize
    let window = ActiveWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .darkAqua)
    (window.isOpaque, window.backgroundColor) = (false, .clear)
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    let size = view.bounds.size
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * Demo.scale * panelScale), pixelsHigh: Int(size.height * Demo.scale * panelScale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    view.cacheDisplay(in: view.bounds, to: rep)
    return rep.cgImage!
}

// MARK: - scenes

private let W = Demo.size.width, H = Demo.size.height

@MainActor func lanGuardScenes() -> [Scene] {
    let banner = renderView(BannerView())!
    let progress = ["Turning Wi-Fi on…", "Waiting for Wi-Fi to reach the internet…", "Moving traffic to Wi-Fi…"]
        .map { window(ProgressBody(status: $0), title: "Switch to Wi-Fi", styleMask: [.titled, .closable]) }
    let alert = window(SwitchAlertView(title: "Safe to unplug LAN", text: "Traffic now goes over Wi-Fi. Unplugging the LAN won't drop any connection.", done: {}),
                       title: "LanGuard", styleMask: [.titled])
    let panel = panelImage()
    func size(_ i: CGImage) -> CGSize { CGSize(width: CGFloat(i.width) / Demo.scale, height: CGFloat(i.height) / Demo.scale) }
    let progressOrigin = CGPoint(x: (W - size(progress[0]).width) / 2, y: H * 0.30)  // panel.center()
    let alertOrigin = CGPoint(x: (W - size(alert).width) / 2, y: H * 0.18)
    let alertOK = CGPoint(x: alertOrigin.x + size(alert).width - 40, y: alertOrigin.y + size(alert).height - 33)  // OK, bottom right
    let bannerOrigin = CGPoint(x: W - size(banner).width - 10, y: Demo.barHeight + 8)

    let item = Canvas(background: nil).menuBar(app: StatusItem(symbol: MenuState.lan.symbol, text: MenuState.lan.label))
    let panelOrigin = CGPoint(x: min(item.midX - size(panel).width / 2, W - size(panel).width - 10).rounded(), y: Demo.barHeight + 8)
    let switchButton = CGPoint(x: panelOrigin.x + 96, y: panelOrigin.y + size(panel).height - 18)  // the footer's filled button

    // 1. LAN plugged in: link up -> item reads LAN at once; Wi-Fi goes off once the LAN reaches the internet (Handover.toLAN), banner
    let s1 = Scene(name: "plug in", duration: 2.6, caption: "Plug in the LAN: Wi-Fi turns itself off") { t in
        let c = Canvas()
        _ = drawBar(c, t >= 0.4 ? .lan : .wifi, wifiOn: t < 1.1)
        let a = easeOut(ramp(t, 1.1, 1.4)) * (1 - ramp(t, 2.3, 2.55))
        if a > 0 { c.panel(banner, at: CGPoint(x: bannerOrigin.x + 30 * (1 - easeOut(ramp(t, 1.1, 1.4))), y: bannerOrigin.y), radius: 18, alpha: CGFloat(a)) }
        return c.image
    }

    // 2. the panel: click the item, glide to Switch to Wi-Fi (Safe Unplug), click: the panel closes, the progress window opens
    let path2 = CursorPath(start: CGPoint(x: W * 0.55, y: H * 0.45),
                           moves: [.init(t0: 0.10, t1: 0.70, to: CGPoint(x: item.midX, y: Demo.barHeight / 2)),
                                   .init(t0: 1.10, t1: 1.80, to: switchButton)],
                           clicks: [0.80, 2.30])
    let s2 = Scene(name: "panel", duration: 3.0, caption: "Leaving? Click Switch to Wi-Fi (Safe Unplug)") { t in
        let c = Canvas()
        let open = t >= 0.80 && t < 2.42
        _ = drawBar(c, .lan, wifiOn: false, active: open)
        if t >= 2.30 { c.window(progress[0], at: progressOrigin) }
        if open { c.panel(panel, at: panelOrigin, radius: 14, alpha: CGFloat(min(ramp(t, 0.80, 0.90), 1 - ramp(t, 2.30, 2.42)))) }
        let click = path2.click(t)
        c.cursor(at: path2.position(t), alpha: CGFloat(ramp(t, 0, 0.25) * (1 - ramp(t, 2.55, 2.85))), press: click.press, pulse: click.pulse)
        return c.image
    }

    // 3. the switch runs: Wi-Fi on, internet check, traffic moves (the item stays LAN: the cable is still in)
    let s3 = Scene(name: "switch", duration: 2.6, caption: "Wi-Fi comes on, then traffic moves over") { t in
        let c = Canvas()
        _ = drawBar(c, .lan, wifiOn: t >= 0.5)
        c.window(progress[t < 0.5 ? 0 : t < 1.5 ? 1 : 2], at: progressOrigin)
        return c.image
    }

    // 4. done: the progress window closes and the alert shows; OK closes it
    let path4 = CursorPath(start: CGPoint(x: W * 0.70, y: H * 0.70), moves: [.init(t0: 0.60, t1: 1.25, to: alertOK)], clicks: [1.55])
    let s4 = Scene(name: "safe", duration: 2.6, caption: "Then it's safe to unplug. Nothing drops.") { t in
        let c = Canvas()
        _ = drawBar(c, .lan, wifiOn: true)
        let gone = ramp(t, 1.55, 1.67)
        if gone < 1 { c.window(alert, at: alertOrigin, alpha: CGFloat(1 - gone)) }
        let click = path4.click(t)
        c.cursor(at: path4.position(t), alpha: CGFloat(ramp(t, 0.45, 0.7) * (1 - ramp(t, 1.9, 2.2))), press: click.press, pulse: click.pulse)
        return c.image
    }

    // 5. unplugged: the item flips to Wi-Fi; Wi-Fi was already on, so no banner (AppModel setWiFiPower: nothing to change)
    let s5 = Scene(name: "unplug", duration: 2.0, caption: "Unplug it. You stay online over Wi-Fi") { t in
        let c = Canvas()
        _ = drawBar(c, t >= 0.5 ? .wifi : .lan, wifiOn: true)
        return c.image
    }
    return [s1, s2, s3, s4, s5]
}

@main struct LanGuardDemo {
    @MainActor static func main() {
        PDApp.icon = appIcon
        _ = NSApplication.shared
        Demo.run(scenes: lanGuardScenes())
    }
}
