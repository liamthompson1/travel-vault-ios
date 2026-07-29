import Observation
import WidgetKit

@MainActor
@Observable
final class WidgetInstallationMonitor {
    private(set) var hasHomeScreenWidget = false
    private(set) var hasChecked = false

    func refresh() async {
#if DEBUG
        switch ProcessInfo.processInfo.environment["COUNTDOWN_UI_TEST_WIDGET_STATUS"] {
        case "installed":
            hasHomeScreenWidget = true
            hasChecked = true
            return
        case "missing":
            hasHomeScreenWidget = false
            hasChecked = true
            return
        default:
            break
        }
#endif

        do {
            let configurations = try await WidgetCenter.shared.currentConfigurations()
            hasHomeScreenWidget = configurations.contains { configuration in
                configuration.kind == "CountdownWidget"
                    && Self.homeScreenFamilies.contains(configuration.family)
            }
        } catch {
            // Keep encouragement hidden until WidgetKit can give us a reliable
            // answer; a transient system error must not create a nagging prompt.
            hasChecked = false
            return
        }
        hasChecked = true
    }

    private static let homeScreenFamilies: Set<WidgetFamily> = [
        .systemSmall,
        .systemMedium,
        .systemLarge,
        .systemExtraLarge
    ]
}
