// What SwiftPM adds to the module, for a plain swiftc build. No network code runs: AppModel is never started.
import Foundation

extension Bundle { static let module = Bundle.main }
