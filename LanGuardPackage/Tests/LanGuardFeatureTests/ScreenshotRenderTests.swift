import XCTest
import SwiftUI
import AppKit
@testable import LanGuardFeature

/// Dev-only: renders README screenshots offscreen. Skipped unless RENDER_SCREENSHOTS=<output dir>.
/// Usage: RENDER_SCREENSHOTS=$PWD/../docs/screenshots swift test --filter ScreenshotRenderTests
@MainActor
final class ScreenshotRenderTests: XCTestCase {
    private func render<V: View>(_ view: V, size: CGSize, to name: String, dir: String, dark: Bool = false) throws {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height).environment(\.controlActiveState, .key))
        host.frame = NSRect(origin: .zero, size: size)
        let win = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        win.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        win.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
    }

    func test_renderScreenshots() throws {
        guard let dir = ProcessInfo.processInfo.environment["RENDER_SCREENSHOTS"] else {
            throw XCTSkip("set RENDER_SCREENSHOTS=<dir> to render")
        }
        let model = AppModel()
        for (pane, name) in [(ConfigView.Pane.interfaces, "settings-interfaces.png")] {
            try render(ConfigView(model: model, pane: pane), size: CGSize(width: 520, height: 500), to: name, dir: dir)
        }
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
}
