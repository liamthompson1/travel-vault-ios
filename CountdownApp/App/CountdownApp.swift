import SwiftUI

@main
struct CountdownApp: App {
    @UIApplicationDelegateAdaptor(CountdownAppDelegate.self) private var appDelegate
    @State private var store = EventStore()
    @State private var didScheduleNotificationProbe = false

    init() {
        CountdownTypography.configureUIKit()
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(store)
                .fontDesign(.rounded)
                .preferredColorScheme(nil)
                .onOpenURL { store.open(url: $0) }
#if DEBUG
                .task {
                    guard ProcessInfo.processInfo.environment["COUNTDOWN_UI_TEST_LOCAL_NOTIFICATION"] == "1",
                          !didScheduleNotificationProbe,
                          let event = store.events.first else { return }
                    didScheduleNotificationProbe = true
                    guard await LocalNotificationService.shared.requestAuthorization() else { return }
                    try? await LocalNotificationService.shared.scheduleDeliveryProbe(for: event)
                }
#endif
        }
    }
}
