import SwiftUI
import HEHAAnalytics

struct RootTabView: View {
    @Environment(EventStore.self) private var store
    @Environment(WidgetInstallationMonitor.self) private var widgetInstallationMonitor
    @Environment(CountdownCelebrationController.self) private var celebrationController
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = AppTab.home
    @State private var notificationRouter = CountdownNotificationRouter.shared
    @State private var pastPath: [UUID] = []
    @State private var requestedCountdownEventID: UUID?
    @State private var struggleHandler = StruggleHandler()

    var body: some View {
        ZStack {
            TabView(selection: $selection) {
                Tab("Home", systemImage: "square.grid.2x2.fill", value: .home) {
                    HomeView(onOpenCountdown: showCountdown)
                }

                Tab("Countdown", systemImage: "hourglass", value: .countdown) {
                    CountdownPagerView(
                        isActive: selection == .countdown,
                        requestedEventID: requestedCountdownEventID
                    )
                }

                Tab("Past", systemImage: "clock.arrow.circlepath", value: .past) {
                    PastEventsView(path: $pastPath)
                }
            }
            .tabBarMinimizeBehavior(.never)

            if let presentation = celebrationController.presentation {
                CountdownCelebrationOverlay(colors: presentation.colors)
                    .id(presentation.id)
                    .transition(.opacity)
                    .zIndex(1_000)
            }
        }
        .trackRageTap(handler: struggleHandler)
        .environment(\.struggleHandler, struggleHandler)
        .onAppear {
#if DEBUG
            if ProcessInfo.processInfo.environment[
                "COUNTDOWN_UI_TEST_ACTION_BUTTONS"
            ] == "1" {
                selection = .countdown
            }
            if ProcessInfo.processInfo.environment[
                "COUNTDOWN_FORCE_CELEBRATION"
            ] == "1" {
                selection = .countdown
            }
            if ProcessInfo.processInfo.environment[
                "COUNTDOWN_UI_TEST_BIRTHDAY_SMASH"
            ] == "1" {
                selection = .countdown
            }
#endif
        }
        .onChange(of: store.activeEventID) { _, eventID in
            guard let eventID,
                  let event = store.event(id: eventID) else { return }
            requestedCountdownEventID = eventID
            guard selection == .home else { return }
            showCountdown(event)
        }
        .onChange(of: store.recentlyCreatedEventID) { _, eventID in
            guard let eventID,
                  let event = store.event(id: eventID),
                  !event.isPast() else { return }
            showCountdown(event)
        }
        .onChange(of: selection) { _, tab in
            struggleHandler.reset()
            CountdownAnalytics.trackClick(
                "tab_selected",
                value: tab.analyticsScreen.rawValue
            )
            CountdownAnalytics.trackPage(tab.analyticsScreen)
        }
        .onChange(of: notificationRouter.pendingEventID, initial: true) { _, id in
            guard let id else { return }
            CountdownAnalytics.trackClick(
                "notification_opened",
                value: "countdown"
            )
            open(eventID: id)
        }
        .onChange(of: scenePhase) { _, phase in
            CountdownAnalytics.trackAutomatic(
                "app_scene_changed",
                value: phase.analyticsValue
            )
            guard phase == .active else { return }
            Task { await widgetInstallationMonitor.refresh() }
            if let id = notificationRouter.pendingEventID {
                open(eventID: id)
            }
        }
        .task {
            await CountdownAnalytics.configure()
            CountdownAnalytics.trackPage(selection.analyticsScreen)
            await widgetInstallationMonitor.refresh()
        }
    }

    private func showCountdown(_ event: CountdownEvent) {
        requestedCountdownEventID = event.id
        store.open(eventID: event.id)
        if event.isPast() {
            pastPath = [event.id]
            selection = .past
        } else {
            selection = .countdown
        }
    }

    private func open(eventID: UUID) {
        guard let event = store.event(id: eventID) else { return }
        showCountdown(event)
        notificationRouter.pendingEventID = nil
    }
}

private enum AppTab: Hashable {
    case home
    case countdown
    case past

    var analyticsScreen: CountdownAnalytics.Screen {
        switch self {
        case .home:
            .home
        case .countdown:
            .countdown
        case .past:
            .past
        }
    }
}

private extension ScenePhase {
    var analyticsValue: String {
        switch self {
        case .active:
            "active"
        case .inactive:
            "inactive"
        case .background:
            "background"
        @unknown default:
            "unknown"
        }
    }
}
