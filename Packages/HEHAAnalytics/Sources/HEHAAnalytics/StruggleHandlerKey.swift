import SwiftUI

private struct StruggleHandlerKey: EnvironmentKey {
    static let defaultValue: StruggleHandler? = nil
}

public extension EnvironmentValues {
    var struggleHandler: StruggleHandler? {
        get { self[StruggleHandlerKey.self] }
        set { self[StruggleHandlerKey.self] = newValue }
    }
}
