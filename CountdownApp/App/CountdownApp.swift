import SwiftUI
import UIKit

@main
struct CountdownApp: App {
    @UIApplicationDelegateAdaptor(CountdownAppDelegate.self) private var appDelegate
    @State private var store = EventStore()
    @State private var widgetInstallationMonitor = WidgetInstallationMonitor()
    @State private var celebrationController = CountdownCelebrationController()
    @State private var didScheduleNotificationProbe = false
#if DEBUG
    @State private var debugPhotoCropRequest: PhotoCropRequest?
    @State private var didPresentDebugPhotoCrop = false
#endif

    init() {
        CountdownTypography.configureUIKit()
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(store)
                .environment(widgetInstallationMonitor)
                .environment(celebrationController)
                .fontDesign(.rounded)
                .preferredColorScheme(nil)
                .onOpenURL { url in
                    CountdownAnalytics.trackClick(
                        "deep_link_opened",
                        value: url.host ?? "countdown"
                    )
                    store.open(url: url)
                }
#if DEBUG
                .fullScreenCover(item: $debugPhotoCropRequest) { request in
                    PhotoCropFlow(
                        imageData: request.imageData,
                        title: request.title,
                        initialCountdownCrop: request.initialCountdownCrop,
                        initialWidgetCrop: request.initialWidgetCrop
                    ) { countdownCrop, widgetCrop in
                        guard var event = store.events.first else { return }
                        event.countdownImageCrop = countdownCrop
                        event.widgetImageCrop = widgetCrop
                        try? store.save(event, newImageData: request.imageData)
                        debugPhotoCropRequest = nil
                    }
                }
                .onAppear {
                    guard ProcessInfo.processInfo.arguments.contains(
                        "-countdown-ui-test-photo-crop"
                    ), !didPresentDebugPhotoCrop else { return }

                    didPresentDebugPhotoCrop = true
                    debugPhotoCropRequest = PhotoCropRequest(
                        imageData: Self.debugCropPhotoData(),
                        title: "Crop preview trip",
                        initialCountdownCrop: .centered,
                        initialWidgetCrop: .centered,
                        replacesImage: true
                    )
                }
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

#if DEBUG
    private static func debugCropPhotoData() -> Data {
        let size = CGSize(width: 1_200, height: 1_600)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            UIColor.systemIndigo.setFill()
            context.fill(CGRect(origin: .zero, size: size))

            UIColor.systemOrange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height / 2))

            UIColor.systemTeal.setFill()
            context.fill(CGRect(
                x: size.width / 2,
                y: size.height / 2,
                width: size.width / 2,
                height: size.height / 2
            ))

            UIColor.white.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 430, y: 570, width: 340, height: 340))
        }
        return image.jpegData(compressionQuality: 0.9) ?? Data()
    }
#endif
}
