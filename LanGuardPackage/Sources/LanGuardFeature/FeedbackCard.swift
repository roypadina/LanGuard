import AppKit
import SwiftUI

// Kit file: no app types. The "tell me what's missing" card: top-right under the menu bar, borderless and
// never key, so no stray keystroke can answer it. The app mirrors the four answers in its status menu
// (keyboard and VoiceOver users) and decides when it may appear (FeedbackPromptState + its own guards).

@MainActor
enum FeedbackCardPanel {
    private static var panel: MovablePromptPanel?
    private static var onAnswer: ((FeedbackPromptState.Answer) -> Void)?
    private static var onClosed: (() -> Void)?
    static var isShowing: Bool { panel != nil }

    /// `giveUp` is polled every 15 s: true (walked off, on a call) closes the card as "not now". 5 min unanswered: same.
    static func show(appName: String, accent: Color, onAccent: Color, hasRelay: Bool,
                     giveUp: @escaping () -> Bool,
                     onAnswer: @escaping (FeedbackPromptState.Answer) -> Void,
                     onClosed: @escaping () -> Void) {
        guard panel == nil else { return }
        let location = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(location) }) ?? NSScreen.main else { return onClosed() }
        let p = MovablePromptPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        p.isReleasedWhenClosed = false
        p.isFloatingPanel = true
        p.level = .floating
        p.hasShadow = false  // the card draws its own
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let host = NSHostingView(rootView: FeedbackCardView(appName: appName, accent: accent, onAccent: onAccent, hasRelay: hasRelay))
        p.contentView = host
        p.place(size: host.fittingSize, insets: FeedbackCardView.insets, visibleFrame: screen.visibleFrame)
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; p.animator().alphaValue = 1 }
        panel = p
        self.onAnswer = onAnswer
        self.onClosed = onClosed
        AccessibilityNotification.Announcement(
            "\(appName): found a bug or missing a feature? Report it from the \(appName) menu."
        ).post()
        Task {
            var ticks = 0
            while ticks < 20 {
                try? await Task.sleep(for: .seconds(15))
                guard panel === p else { return }
                guard p.popupMove?.isDragging != true else { continue }
                ticks += 1
                if giveUp() { break }
            }
            respond(.notNow)
            close()
        }
    }

    /// One answer per card (button or menu).
    static func respond(_ answer: FeedbackPromptState.Answer) {
        onAnswer?(answer)
        onAnswer = nil
    }

    static func close() {
        guard let p = panel else { return }
        panel = nil
        p.stopMoving()
        onAnswer = nil
        let closed = onClosed
        onClosed = nil
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.15; p.animator().alphaValue = 0 }, completionHandler: {
            p.contentView = nil  // a hidden panel keeps rendering otherwise
            p.close()
            Task { @MainActor in closed?() }
        })
    }

    static func answer(_ answer: FeedbackPromptState.Answer) {
        respond(answer)
        close()
    }
}

struct FeedbackCardView: View {
    let appName: String
    let accent: Color
    let onAccent: Color  // text on the accent fill, ≥ 4.5:1 in light and dark
    var hasRelay = true
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    /// Days since this build was made (the executable's date survives zip, ditto and Sparkle); shown only when recent.
    private static var daysSinceBuild: Int? {
        guard let url = Bundle.main.executableURL,
              let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else { return nil }
        return Int(Date().timeIntervalSince(date) / 86400)
    }

    static let insets = EdgeInsets(top: 12, leading: 24, bottom: 28, trailing: 12)  // room for the shadow

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 36, height: 36)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(appName) is actively developed").font(.system(size: 13.5, weight: .semibold))
                    Text("Found a bug, or missing a feature? Tell me. Reports are very welcome, and fixes and new features usually ship fast.")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let days = Self.daysSinceBuild, days <= 14 {
                        Text(days == 0 ? "Latest update: today" : days == 1 ? "Latest update: yesterday" : "Latest update: \(days) days ago")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 8) {
                Button { FeedbackCardPanel.answer(.report(.bug)) } label: { Label("Report a Bug", systemImage: "ladybug") }
                    .buttonStyle(CardButtonStyle(accent: accent, onAccent: onAccent, prominent: true))
                Button { FeedbackCardPanel.answer(.report(.feature)) } label: { Label("Request a Feature", systemImage: "sparkles") }
                    .buttonStyle(CardButtonStyle(accent: accent, onAccent: onAccent, prominent: true))
            }
            HStack(spacing: 8) {
                Button("Not Now") { FeedbackCardPanel.answer(.notNow) }.buttonStyle(CardButtonStyle(accent: accent, onAccent: onAccent))
                Button("Don't Ask Again") { FeedbackCardPanel.answer(.never) }.buttonStyle(CardButtonStyle(accent: accent, onAccent: onAccent))
            }
            Text(hasRelay ? "No GitHub account needed. Your report becomes a public GitHub issue."
                          : "Opens GitHub in your browser. A GitHub account is needed.")
                .font(.system(size: 10.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(width: 360)
        .background {
            Group {
                if contrast == .increased || reduceTransparency { shape.fill(Color(nsColor: .windowBackgroundColor)) } else { shape.fill(.regularMaterial) }
            }
            .shadow(color: .black.opacity(0.28), radius: 14, y: 7)
        }
        .overlay(shape.strokeBorder(contrast == .increased ? AnyShapeStyle(.primary) : AnyShapeStyle(Color.primary.opacity(0.12)),
                                    lineWidth: contrast == .increased ? 2 : 1))
        .padding(Self.insets)
    }
}

/// Custom on purpose: the app is never active while the card is up, so bordered system buttons would draw gray.
private struct CardButtonStyle: ButtonStyle {
    let accent: Color
    let onAccent: Color
    var prominent = false

    func makeBody(configuration: Configuration) -> some View { Styled(cfg: configuration, accent: accent, onAccent: onAccent, prominent: prominent) }

    private struct Styled: View {
        let cfg: Configuration
        let accent: Color
        let onAccent: Color
        let prominent: Bool
        @State private var hover = false
        @Environment(\.colorSchemeContrast) private var contrast

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
            cfg.label
                .labelStyle(.titleAndIcon)
                .font(.system(size: 12.5, weight: prominent ? .semibold : .regular))
                .frame(maxWidth: .infinity)
                .frame(height: prominent ? 32 : 26)
                .foregroundStyle(prominent ? AnyShapeStyle(onAccent) : AnyShapeStyle(.primary))
                .background(shape.fill(prominent ? AnyShapeStyle(accent) : AnyShapeStyle(Color.primary.opacity(hover ? 0.14 : 0.08))))
                .overlay { if contrast == .increased, !prominent { shape.strokeBorder(.primary, lineWidth: 1) } }
                .contentShape(shape)
                .opacity(prominent && hover ? 0.9 : 1)
                .scaleEffect(cfg.isPressed ? 0.97 : 1)
                .animation(.easeOut(duration: 0.12), value: hover)
                .onHover { hover = $0 }
        }
    }
}

@MainActor
final class MovablePromptPanel: PopupMovePanel {
    private var screens: NSObjectProtocol?

    func place(size: NSSize, insets: EdgeInsets, visibleFrame: NSRect, move: PopupMove? = nil,
               fallback: @escaping @MainActor () -> NSRect? = { (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame }) {
        let move = move ?? PopupMove()
        let left = insets.leading, top = insets.top, horizontal = insets.leading + insets.trailing
        setFrame(Self.defaultFrame(size, in: visibleFrame), display: false)
        popupMove = move
        move.attach(to: self) { size in
            PopupMove.Card(width: size.width - horizontal, leftInset: left, topInset: top)
        }
        screens = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                                         object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let visibleFrame = fallback() else { return }
                let card = PopupMove.Card(width: size.width - horizontal, leftInset: left, topInset: top)
                move.setFrame(move.placed(Self.defaultFrame(size, in: visibleFrame), card: card), on: self)
            }
        }
    }

    private static func defaultFrame(_ size: NSSize, in visible: NSRect) -> NSRect {
        NSRect(x: visible.maxX - size.width, y: visible.maxY - size.height, width: size.width, height: size.height)
    }

    func stopMoving() {
        if let screens { NotificationCenter.default.removeObserver(screens) }
        screens = nil
        popupMove?.detach()
    }
}
