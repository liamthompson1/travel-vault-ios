import SwiftUI

// MARK: - Scroll Depth
//
// Tracks 25 / 50 / 75 / 100 % milestones per screen view.
// Apply to the ScrollView: .trackScrollDepth(resetID: scrollDepthResetKey, handler: struggle)
// Pass a new UUID to resetID every time the screen content changes.

struct ScrollDepthModifier: ViewModifier {
    let resetID: UUID
    var handler: StruggleHandler?

    @State private var reachedMilestones: Set<Int> = []
    @State private var mountTime = Date()
    @State private var initialGeometryFired = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: ScrollSnapshot.self) { ScrollSnapshot($0) } action: { _, snap in
                if !initialGeometryFired && snap.contentHeight > 0 {
                    initialGeometryFired = true
                    let ratio = snap.contentHeight / max(1, snap.viewportHeight)
                    HEHAAnalytics.trackAutoCapture(
                        name: "page_load_fully_scrolled",
                        value: String(format: "%.2f", ratio)
                    )
                    if snap.scrollPct >= 100 {
                        HEHAAnalytics.trackAutoCapture(name: "page_fully_scrolled", value: "true")
                    }
                }
                trackMilestones(snap.scrollPct)
            }
            .onChange(of: resetID) {
                reachedMilestones = []
                mountTime = Date()
                initialGeometryFired = false
            }
    }

    private func trackMilestones(_ pct: CGFloat) {
        for milestone in [25, 50, 75, 100] {
            guard !reachedMilestones.contains(milestone), pct >= CGFloat(milestone) else { continue }
            reachedMilestones.insert(milestone)
            HEHAAnalytics.trackCapture(name: "scroll_depth_reached", value: String(milestone))
            if milestone == 25 {
                handler?.reachedScrollDepth25 = true
            }
            if milestone == 100 {
                let elapsed = Int(Date().timeIntervalSince(mountTime))
                HEHAAnalytics.trackCapture(name: "time_to_full_scroll_time", value: String(elapsed))
                HEHAAnalytics.trackAutoCapture(name: "page_fully_scrolled", value: "true")
            }
        }
    }
}

private struct ScrollSnapshot: Equatable {
    let contentHeight: CGFloat
    let viewportHeight: CGFloat
    let scrollPct: CGFloat

    init(_ g: ScrollGeometry) {
        contentHeight = g.contentSize.height
        viewportHeight = g.containerSize.height
        let scrollable = max(0, contentHeight - viewportHeight)
        scrollPct = scrollable > 0 ? min(100, max(0, g.contentOffset.y / scrollable * 100)) : 100
    }
}

public extension View {
    func trackScrollDepth(resetID: UUID, handler: StruggleHandler? = nil) -> some View {
        modifier(ScrollDepthModifier(resetID: resetID, handler: handler))
    }
}
