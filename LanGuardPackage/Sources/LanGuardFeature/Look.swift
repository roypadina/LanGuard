import AppKit
import PadinaDesignSystem
import SwiftUI

extension Theme {
    /// The shared look (PadinaDesignSystem) with the blue of the app's icon. Everything but the accent comes from the package.
    static let look = PDTheme(accent: PDAccent(light: 0x1F5AB4, dark: 0x9FC3FB))
    /// The accent for the system's own controls: they put white on it, in dark mode too.
    static let controls = blue(dark: NSColor(red: 0.18, green: 0.42, blue: 0.80, alpha: 1))
    /// In Settings the system also writes with it (a bordered button's words): lighter in dark mode.
    static let settings = blue(dark: NSColor(red: 0.42, green: 0.63, blue: 0.96, alpha: 1))

    private static func blue(dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : NSColor(red: 0.12, green: 0.35, blue: 0.71, alpha: 1) })
    }
}

extension View {
    /// The root of an app window: rounded type and the accent for the system's own controls, the package's background, system tooltips.
    func windowLook() -> some View {
        fontDesign(.rounded).tint(Theme.controls)
            .background(Theme.look.window)
            .environment(\.pdTheme, Theme.look).environment(\.pdFloats, .system)
    }
}
