// Stand-ins for the app types MenuIcon.swift references. The demo compiles the real MenuState / MenuIconStyle / MenuBarLabel;
// only the model behind the label is faked (no network code is compiled or run).
import SwiftUI

public final class AppModel: ObservableObject {
    struct Settings { var menuIconStyle: MenuIconStyle = .symbolWithLabel }
    var menuState: MenuState = .lan
    var settings = Settings()
}
