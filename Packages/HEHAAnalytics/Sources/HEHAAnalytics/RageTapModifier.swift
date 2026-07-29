import SwiftUI

// MARK: - Rage Tap
//
// Detects 3+ taps within 1.5 s anywhere on the screen.
// Apply to the root ScrollView: .trackRageTap(handler: struggle)

struct RageTapModifier: ViewModifier {
    var handler: StruggleHandler?
    @State private var tapTimes: [Date] = []
    private let window: TimeInterval = 1.5
    private let threshold = 3

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            TapGesture().onEnded { detect() }
        )
    }

    private func detect() {
        let now = Date()
        tapTimes = tapTimes.filter { now.timeIntervalSince($0) < window }
        tapTimes.append(now)
        if tapTimes.count >= threshold {
            HEHAAnalytics.trackClick(
                name: "rage_click",
                value: handler?.lastTappedElement ?? "unknown"
            )
            handler?.hadRageTap = true
            tapTimes = []
        }
    }
}

public extension View {
    func trackRageTap(handler: StruggleHandler? = nil) -> some View {
        modifier(RageTapModifier(handler: handler))
    }
}
