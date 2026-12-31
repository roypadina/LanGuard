// UpdateKit 1.0.0 — vendored from finalize-app-release/references/update-kit.
import PadinaDesignSystem
import SwiftUI

@MainActor
func makeUpdateCard(name: String, icon: PDIcon?, version: String, count: Int, automaticInstall: Bool,
                    showWhatsNew: @escaping () -> Void, openReleaseNotes: @escaping () -> Void,
                    snooze: @escaping (TimeInterval) -> Void) -> PDNotice {
    let symbol = "arrow.down.circle"
    var notice = PDNotice(String(localized: "Update ready"), role: .news, symbol: symbol)
    if let icon { notice.kind = PDKind("", icon: icon) }
    notice.headline = String(localized: "\(name) \(version) is ready")
    let lines = [count > 1 ? String(localized: "\(count) versions newer than yours") : nil,
                 automaticInstall ? String(localized: "installs when you quit") : nil].compactMap { $0 }
    if !lines.isEmpty { notice.title = lines.joined(separator: " · ") }
    notice.behavior = .alwaysOpen
    let whatsNew = String(localized: "What's New…")
    notice.primary = PDNoticeAction(whatsNew, display: .title, prominent: true,
                                   tip: String(localized: "Read the changes and install the update"), run: showWhatsNew)
    notice.actions = [PDNoticeAction(String(localized: "All Notes"), display: .title,
                                     tip: String(localized: "Open the release notes of every version in the browser"), run: openReleaseNotes),
                      PDNoticeAction(String(localized: "Later"), display: .title,
                                     tip: String(localized: "Remind me later"), menu: [
        PDMenuItem(String(localized: "Tomorrow")) { snooze(UpdateChoice.day) },
        PDMenuItem(String(localized: "In a week")) { snooze(UpdateChoice.week) }
    ])]
    notice.close = PDNoticeAction(String(localized: "Close"), tip: String(localized: "Close the pop-up for this version"))
    return notice
}

@MainActor
final class UpdateNoticePanel: PopupMovePanel {
    private let floats: PDFloatPanels
    private var screenObserver: NSObjectProtocol?
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(content: PDNotice, theme: PDTheme, visibleFrame: NSRect,
         dismiss: @escaping () -> Void) {
        let style = PDNoticeStyle.island
        let frame = Self.frame(in: visibleFrame)
        let floats = PDFloatPanels(theme: theme)
        self.floats = floats
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        let host = PDFirstMouseHostingView(
            rootView: PDNoticeView(content, style: style, onDismiss: dismiss)
                .environment(\.pdTheme, theme)
                .environment(\.pdFloats, floats.floats)
        )
        host.sizingOptions = []
        contentView = host
        floats.attach(self)
        let move = PopupMove()
        popupMove = move
        move.attach(to: self, card: { _ in Self.card })
        // Its display went away: back to the default place. Otherwise it stays where it was put.
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                                object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let move = self.popupMove, let screen = NSScreen.main else { return }
                move.setFrame(move.placed(Self.frame(in: screen.visibleFrame), card: Self.card), on: self)
            }
        }
    }

    private static var card: PopupMove.Card { PopupMove.Card(width: PDNoticeStyle.width, leftInset: PDNoticeStyle.island.inset) }

    private static func frame(in visible: NSRect) -> NSRect {
        let size = PDNoticeStyle.island.windowSize
        return NSRect(x: visible.maxX - size.width, y: visible.maxY - size.height - 8, width: size.width, height: size.height)
    }

    func hide() {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        popupMove?.detach()
        floats.detach(self)
        orderOut(nil)
    }
}
