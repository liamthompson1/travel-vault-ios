import Observation

@Observable
@MainActor
public final class StruggleHandler {
    public var hadRageTap = false
    public var hadDeadTap = false
    public var reachedScrollDepth25 = false
    public var lastTappedElement: String = "unknown"

    public init() {}

    public func reset() {
        hadRageTap = false
        hadDeadTap = false
        reachedScrollDepth25 = false
        lastTappedElement = "unknown"
    }
}

public func computeStruggleScore(rageTap: Bool, deadTap: Bool, uTurn: Bool, shallowScroll: Bool, quickExit: Bool) -> Int {
    let score = (rageTap ? 0.35 : 0.0)
             + (deadTap ? 0.25 : 0.0)
             + (uTurn  ? 0.25 : 0.0)
             + (shallowScroll ? 0.10 : 0.0)
             + (quickExit ? 0.05 : 0.0)
    return Int(score * 100)
}
