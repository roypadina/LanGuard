import Foundation
import Combine

/// Edge-based Wi-Fi toggling logic.
///
/// The engine acts only on **transitions** of the wired-link state:
///  - wired goes up   → turn selected Wi-Fi OFF
///  - wired goes down → turn selected Wi-Fi ON
///
/// Between edges it never touches Wi-Fi, so a manual Wi-Fi change made while the
/// wired state is unchanged is respected until the next unplug/replug. The last
/// wired state is persisted so a transition that happened across sleep is seen
/// as an edge on wake.
///
/// All collaborators are injected, so the core logic is unit-testable without
/// real hardware.
public final class ToggleEngine: ObservableObject {

    public struct Dependencies {
        /// Enabled wired BSD names that currently have an active link.
        public var activeWiredNames: () -> [String]
        /// Enabled Wi-Fi BSD names to control.
        public var wifiTargets: () -> [String]
        /// Apply power to the given Wi-Fi interfaces. `edge` = a wired-link change (automatic switch),
        /// false = enforcement after launch or `reapply()` (user turned auto on, changed adapters, Back to LAN).
        public var setWiFiPower: (_ on: Bool, _ interfaces: [String], _ edge: Bool) -> Void
        /// Whether any controlled Wi-Fi is currently powered on (for status).
        public var anyWiFiOn: () -> Bool
        /// Master switch.
        public var autoEnabled: () -> Bool
        /// Persist / load the last seen wired state across launches.
        public var saveLastWired: (Bool?) -> Void
        public var loadLastWired: () -> Bool?
        /// `reapply()` found no used wired link: a hand-over still waiting for the LAN must end.
        public var lanGone: () -> Void

        public init(
            activeWiredNames: @escaping () -> [String],
            wifiTargets: @escaping () -> [String],
            setWiFiPower: @escaping (Bool, [String], Bool) -> Void,
            anyWiFiOn: @escaping () -> Bool,
            autoEnabled: @escaping () -> Bool,
            saveLastWired: @escaping (Bool?) -> Void,
            loadLastWired: @escaping () -> Bool?,
            lanGone: @escaping () -> Void = {}
        ) {
            self.activeWiredNames = activeWiredNames
            self.wifiTargets = wifiTargets
            self.setWiFiPower = setWiFiPower
            self.anyWiFiOn = anyWiFiOn
            self.autoEnabled = autoEnabled
            self.saveLastWired = saveLastWired
            self.loadLastWired = loadLastWired
            self.lanGone = lanGone
        }
    }

    // Published status for the UI / menu bar.
    @Published public private(set) var wiredUp: Bool = false
    @Published public private(set) var activeWired: [String] = []
    @Published public private(set) var wifiOn: Bool = false

    private let deps: Dependencies
    private var lastWired: Bool?

    public init(dependencies: Dependencies) {
        self.deps = dependencies
        self.lastWired = dependencies.loadLastWired()
    }

    /// React to a network/wake/launch event. Acts only on a wired-state edge.
    public func evaluate() { evaluate(forgetting: false) }

    /// Returns whether a used wired link is up.
    @discardableResult
    private func evaluate(forgetting: Bool) -> Bool {
        let active = deps.activeWiredNames()
        let wired = !active.isEmpty
        // Forget the last state only while a used wired link is up. Without one it is what tells that the link just went
        // (its switch turned off, or the cable pulled and not yet reported), so Wi-Fi comes back on.
        let prev = forgetting && wired ? nil : lastWired
        Log.write("evaluate: wired=\(wired) prev=\(prev.map { $0 ? "true" : "false" } ?? "nil") active=\(active) auto=\(deps.autoEnabled())")

        if deps.autoEnabled() {
            let targets = deps.wifiTargets()
            if prev == nil {
                // First evaluation since (re)start/reapply: enforce only the
                // "wired up → Wi-Fi off" case. If no wired, leave Wi-Fi alone.
                if wired {
                    Log.write("  first-eval wired-up → Wi-Fi OFF \(targets)")
                    deps.setWiFiPower(false, targets, false)
                }
            } else if wired != prev {
                Log.write("  EDGE wired \(prev == true ? "true→false" : "false→true") → set Wi-Fi \(!wired ? "ON" : "OFF") \(targets)")
                deps.setWiFiPower(/* on: */ !wired, targets, true)
            }
        }

        lastWired = wired
        deps.saveLastWired(wired)
        publishStatus(wired: wired, active: active)
        return wired
    }

    /// Force a fresh enforcement (used when auto is re-enabled, the interface
    /// selection changes and on Back to LAN): Wi-Fi goes off again if a used wired link is up.
    public func reapply() {
        if !evaluate(forgetting: true) { deps.lanGone() }
    }

    private func publishStatus(wired: Bool, active: [String]) {
        let on = deps.anyWiFiOn()
        if Thread.isMainThread {
            wiredUp = wired; activeWired = active; wifiOn = on
        } else {
            DispatchQueue.main.async {
                self.wiredUp = wired; self.activeWired = active; self.wifiOn = on
            }
        }
    }
}
