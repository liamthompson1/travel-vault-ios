import SwiftUI

struct RootTabView: View {
    @Environment(EventStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = AppTab.home
    @State private var notificationRouter = CountdownNotificationRouter.shared
    @State private var pastPath: [UUID] = []

    var body: some View {
        TabView(selection: $selection) {
            Tab("Home", systemImage: "square.grid.2x2.fill", value: .home) {
                HomeView(onOpenCountdown: showCountdown)
            }

            Tab("Countdown", systemImage: "hourglass", value: .countdown) {
                CountdownPagerView()
            }

            Tab("Past", systemImage: "clock.arrow.circlepath", value: .past) {
                PastEventsView(path: $pastPath)
            }
        }
        .tabBarMinimizeBehavior(.never)
        .onChange(of: store.activeEventID) { _, eventID in
            guard selection == .home,
                  let eventID,
                  let event = store.event(id: eventID) else { return }
            showCountdown(event)
        }
        .onChange(of: notificationRouter.pendingEventID, initial: true) { _, id in
            guard let id else { return }
            open(eventID: id)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, let id = notificationRouter.pendingEventID else { return }
            open(eventID: id)
        }
    }

    private func showCountdown(_ event: CountdownEvent) {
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
}
