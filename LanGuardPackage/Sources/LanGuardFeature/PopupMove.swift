import AppKit

@MainActor
public final class PopupMove {
    /// The drawn card's top edge, measured from the window's top left, in points.
    public struct Card {
        public let leftInset: CGFloat
        public let topInset: CGFloat
        public let width: CGFloat

        public init(width: CGFloat, leftInset: CGFloat = 0, topInset: CGFloat = 0) {
            self.width = width
            self.leftInset = leftInset
            self.topInset = topInset
        }

        fileprivate func anchor(in frame: NSRect) -> NSPoint {
            NSPoint(x: frame.minX + leftInset, y: frame.maxY - topInset)
        }

        fileprivate func frame(_ frame: NSRect, at anchor: NSPoint) -> NSRect {
            NSRect(x: anchor.x - leftInset, y: anchor.y + topInset - frame.height,
                   width: frame.width, height: frame.height)
        }
    }

    struct Display {
        let id: CGDirectDisplayID
        let frame: NSRect
        let visibleFrame: NSRect

        fileprivate func clamp(_ anchor: NSPoint, card: Card) -> NSPoint {
            let gripWidth = min(48, card.width, visibleFrame.width)
            let gripHeight = min(24, visibleFrame.height)
            return NSPoint(x: min(max(anchor.x, visibleFrame.minX + gripWidth - card.width), visibleFrame.maxX - gripWidth),
                           y: min(max(anchor.y, visibleFrame.minY + gripHeight), visibleFrame.maxY))
        }

        fileprivate func distance(to point: NSPoint) -> CGFloat {
            hypot(max(frame.minX - point.x, 0, point.x - frame.maxX),
                  max(frame.minY - point.y, 0, point.y - frame.maxY))
        }

        fileprivate static var connected: [Display] {
            NSScreen.screens.compactMap { screen in
                guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
                return Display(id: number.uint32Value, frame: screen.frame, visibleFrame: screen.visibleFrame)
            }
        }
    }

    private struct Placement {
        let anchor: NSPoint
        let displayID: CGDirectDisplayID
    }

    private struct Press {
        let event: NSEvent
        let point: NSPoint
        var grabOffset: NSPoint?
    }

    private let displays: () -> [Display]
    private var saved: Placement?
    private weak var window: NSWindow?
    private var card: ((NSSize) -> Card)?
    private var onDragChange: ((Bool) -> Void)?
    private var press: Press?

    public private(set) var isDragging = false
    public var hasPlacement: Bool { placement() != nil }

    public convenience init() {
        self.init(displays: { Display.connected })
    }

    init(displays: @escaping () -> [Display]) {
        self.displays = displays
    }

    /// Keep the mover for the life of the logical popup. Attach again when its window changes.
    public func attach(to window: NSWindow, card: @escaping (NSSize) -> Card, onDragChange: @escaping (Bool) -> Void = { _ in }) {
        detach()
        self.window = window
        self.card = card
        self.onDragChange = onDragChange
        window.isMovableByWindowBackground = false
    }

    /// Disconnect before closing or parking the window. The placement survives.
    public func detach() {
        let notify = onDragChange
        let wasDragging = isDragging
        window = nil
        card = nil
        onDragChange = nil
        press = nil
        isDragging = false
        if wasDragging { notify?(false) }
    }

    /// Call from the popup's sendEvent override, with that override's super implementation as dispatch.
    public func sendEvent(_ event: NSEvent, in window: NSWindow, dispatch: (NSEvent) -> Void) {
        guard self.window === window, let card else { return dispatch(event) }

        // AppKit's gesture arbitration can leave a SwiftUI Button active even after a drag begins.
        // Giving SwiftUI neither half of a drag prevents it from treating release as a click.
        switch event.type {
        case .leftMouseDown:
            guard let host = window.contentView, host.bounds.contains(host.convert(event.locationInWindow, from: nil)) else {
                return dispatch(event)
            }
            press = Press(event: event, point: window.convertPoint(toScreen: event.locationInWindow))
        case .leftMouseDragged:
            guard press != nil else { return dispatch(event) }
            updateDrag(event, window: window, card: card(window.frame.size))
        case .leftMouseUp:
            guard let press else { return dispatch(event) }
            updateDrag(event, window: window, card: card(window.frame.size))
            guard self.press?.event === press.event else { return }
            self.press = nil
            if isDragging {
                isDragging = false
                onDragChange?(false)
            } else if self.window === window {
                dispatch(press.event)
                if self.window === window { dispatch(event) }
            }
        default:
            dispatch(event)
        }
    }

    public func placed(_ defaultFrame: NSRect, card: Card) -> NSRect {
        guard let (saved, display) = placement() else { return defaultFrame }
        return card.frame(defaultFrame, at: display.clamp(saved.anchor, card: card))
    }

    /// Height available below the visible top edge, before sizing the content.
    public func roomBelow(_ defaultRoom: CGFloat, card: Card, bottomMargin: CGFloat = 0) -> CGFloat {
        guard let (saved, display) = placement() else { return defaultRoom }
        return max(0, display.clamp(saved.anchor, card: card).y - display.visibleFrame.minY - bottomMargin)
    }

    /// Use inside the app's existing animation group. Drag and resize can share this path.
    public func setFrame(_ frame: NSRect, on window: NSWindow, animated: Bool = false) {
        if animated && !isDragging {
            window.animator().setFrame(frame, display: true)
        } else {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0
                window.animator().setFrame(frame, display: true)
            }
        }
    }

    private func placement() -> (Placement, Display)? {
        guard let saved else { return nil }
        guard let display = displays().first(where: { $0.id == saved.displayID }) else {
            self.saved = nil
            return nil
        }
        return (saved, display)
    }

    private func updateDrag(_ event: NSEvent, window: NSWindow, card: Card) {
        guard var press else { return }
        let pointer = window.convertPoint(toScreen: event.locationInWindow)
        if press.grabOffset == nil {
            guard hypot(pointer.x - press.point.x, pointer.y - press.point.y) > 4 else { return }
            let anchor = card.anchor(in: window.frame)
            press.grabOffset = NSPoint(x: anchor.x - press.point.x, y: anchor.y - press.point.y)
            self.press = press
        }
        guard let offset = press.grabOffset else { return }
        let began = !isDragging
        isDragging = true

        let screens = displays()
        let display = screens.first { $0.frame.contains(pointer) }
            ?? screens.first { $0.id == saved?.displayID }
            ?? screens.min { $0.distance(to: pointer) < $1.distance(to: pointer) }
        if let display {
            let anchor = NSPoint(x: pointer.x + offset.x, y: pointer.y + offset.y)
            let clamped = display.clamp(anchor, card: card)
            saved = Placement(anchor: clamped, displayID: display.id)
            setFrame(card.frame(window.frame, at: clamped), on: window)
        }
        if began { onDragChange?(true) }
    }
}

/// A popup can also keep its own NSPanel subclass and forward sendEvent to PopupMove directly.
@MainActor
open class PopupMovePanel: NSPanel {
    public var popupMove: PopupMove?

    open override func sendEvent(_ event: NSEvent) {
        guard let popupMove else { return super.sendEvent(event) }
        popupMove.sendEvent(event, in: self) { super.sendEvent($0) }
    }
}
