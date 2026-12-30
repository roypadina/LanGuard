import XCTest
import SwiftUI
import AppKit
import PadinaDesignSystem
@testable import LanGuardFeature

/// Dev-only: renders README screenshots offscreen. Skipped unless RENDER_SCREENSHOTS=<output dir>.
/// Usage: RENDER_SCREENSHOTS=$PWD/../docs/screenshots swift test --filter ScreenshotRenderTests
@MainActor
final class ScreenshotRenderTests: XCTestCase {
    /// Drawn as the active window, or switches have no colour.
    private final class ActiveWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        @objc(_hasActiveAppearance) var active: Bool { true }
        @objc(hasKeyAppearance) var keyAppearance: Bool { true }
    }

    private func render<V: View>(_ view: V, size: CGSize, to name: String, dir: String, dark: Bool = false) throws {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height).environment(\.controlActiveState, .key))
        host.frame = NSRect(origin: .zero, size: size)
        let win = ActiveWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        win.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        win.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        // Always 2x: a window's own scale follows the display this runs on.
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4,
                                                 hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
    }

    func test_renderWelcome() throws {
        guard let dir = ProcessInfo.processInfo.environment["RENDER_WELCOME"] else {
            throw XCTSkip("set RENDER_WELCOME=<dir> to render")
        }
        _ = NSApplication.shared
        let icon = NSApp.applicationIconImage
        let endpoint = UsageData.endpoint
        defer {
            NSApp.applicationIconImage = icon
            UsageData.endpoint = endpoint
        }
        let assets = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../LanGuard/Assets.xcassets/AppIcon.appiconset").standardizedFileURL
        NSApp.applicationIconImage = try XCTUnwrap(NSImage(contentsOf: assets.appendingPathComponent("icon_128x128@2x.png")))
        UsageData.endpoint = { "http://127.0.0.1:8787" }
        let stage = ProcessInfo.processInfo.environment["WELCOME_STAGE"] ?? "after"
        for dark in [false, true] {
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let view = WelcomeView(model: AppModel(), onOpenSettings: {}, onDone: {})
            try render(view, size: NSHostingView(rootView: view).fittingSize,
                       to: "LanGuard-\(stage)-\(dark ? "dark" : "light").png", dir: dir, dark: dark)
        }
    }

    func test_renderScreenshots() throws {
        guard let dir = ProcessInfo.processInfo.environment["RENDER_SCREENSHOTS"] else {
            throw XCTSkip("set RENDER_SCREENSHOTS=<dir> to render")
        }
        _ = NSApplication.shared
        PDApp.icon = NSImage(contentsOf: URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../LanGuard/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png").standardizedFileURL)
        for dark in [false, true] {
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let panel = LanPanelView(state: PanelTests.docked(), actions: PanelActions())
            try render(panel, size: NSHostingView(rootView: panel).fittingSize, to: dark ? "panel-dark.png" : "panel.png", dir: dir, dark: dark)
        }
        let was = UserDefaults.standard.string(forKey: "settingsTab")
        defer { UserDefaults.standard.set(was, forKey: "settingsTab") }
        UserDefaults.standard.set("Interfaces", forKey: "settingsTab")
        let settings = SettingsRoot(model: AppModel(), feed: PanelFeed(state: PanelTests.docked())).windowLook()
        try render(settings, size: CGSize(width: 780, height: 480), to: "settings-interfaces.png", dir: dir)
    }

    /// Every Guide and What's New page, light and dark: `tour-<id>.png`, `tour-<id>-dark.png`, `news-<id>…`.
    /// Pictures are drawn with made-up data (no AppModel). Output: $RENDER_GUIDE, else $TMPDIR/guide-renders/LanGuard.
    func test_renderGuide() throws {
        let dir = ProcessInfo.processInfo.environment["RENDER_GUIDE"] ?? NSTemporaryDirectory() + "guide-renders/LanGuard"
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let size = CGSize(width: 560, height: 520)
        func pages(_ list: [GuidePage], _ prefix: String, labels: [GuidePageLabel]? = nil) throws {
            for (i, page) in list.enumerated() {
                for dark in [false, true] {
                    let model = GuideModel(pages: list, labels: labels, isNews: prefix == "news")
                    model.page = i
                    let view = GuideView(model: model, close: {}).background(Color(nsColor: .windowBackgroundColor))
                    try render(view, size: size, to: "\(prefix)-\(page.id)\(dark ? "-dark" : "").png", dir: dir, dark: dark)
                }
            }
        }
        try pages(GuideApp.tour, "tour")
        try pages(GuideApp.news, "news", labels: GuideApp.news.map { GuidePageLabel(badge: GuideSchedule.badge($0, seen: "0").text) })
    }

    /// Review renders of the feedback card, form and Settings › General (Usage Data): `RENDER_FEEDBACK=<dir> swift test --filter test_renderFeedback`.
    func test_renderFeedback() throws {
        guard let dir = ProcessInfo.processInfo.environment["RENDER_FEEDBACK"] else { throw XCTSkip("set RENDER_FEEDBACK=<dir> to render") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let app = FeedbackApp(name: "LanGuard", slug: "languard", repo: "roypadina/LanGuard", compiledEndpoint: "http://127.0.0.1:8787",
                              diagnostics: { ["Auto-toggle: on", "Wired link: up · Wi-Fi: off", "Connection protection: on"] },
                              supporterNote: "Tipped on Ko-fi? Add your Ko-fi name and your request goes to the front of my queue.")
        UsageData.endpoint = { "http://127.0.0.1:8787" }
        defer { UsageData.endpoint = { "" } }
        for dark in [false, true] {
            let mode = dark ? "dark" : "light"
            let window = Color(nsColor: .windowBackgroundColor)
            try render(FeedbackCardView(appName: "LanGuard", accent: Theme.accent, onAccent: Theme.onSignal).background(window),
                       size: CGSize(width: 396, height: 250), to: "card-\(mode).png", dir: dir, dark: dark)
            for kind in FeedbackKind.allCases {
                let model = FeedbackFormModel(app: app, kind: kind)
                if kind == .bug { model.title = "Wi-Fi stayed on after plugging in the dock"; model.details = "The LAN came up but Wi-Fi never turned off." }
                try render(FeedbackForm(model: model).background(window), size: CGSize(width: 500, height: 470), to: "form-\(kind.rawValue)-\(mode).png", dir: dir, dark: dark)
            }
            try render(ConfigView(model: AppModel(), pane: .general, adapters: []).windowLook(), size: CGSize(width: 584, height: 420), to: "settings-general-\(mode).png", dir: dir, dark: dark)
        }
    }
}
