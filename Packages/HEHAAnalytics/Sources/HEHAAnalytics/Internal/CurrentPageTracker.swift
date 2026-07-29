import Foundation
import Orion

@MainActor
final class CurrentPageTracker: OrionEventPageInfoProvider {
    static let shared = CurrentPageTracker()

    private(set) var current: OrionEventPageInfo = OrionEventPageInfo(
        type: .home,
        system: .landing,
        resource: OrionResource(protocol: "https", domain: "heha.ai", path: "/home", search: "", hash: "", params: [])
    )

    private init() {}

    func update(_ pageInfo: OrionEventPageInfo) {
        current = pageInfo
    }

    nonisolated func pageInfo() async -> OrionEventPageInfo? {
        await MainActor.run { current }
    }
}
