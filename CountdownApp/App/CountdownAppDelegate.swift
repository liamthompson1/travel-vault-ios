import UIKit
import UserNotifications
import Observation

@MainActor
@Observable
final class CountdownNotificationRouter {
    static let shared = CountdownNotificationRouter()

    var pendingEventID: UUID?

    private init() {}
}

private final class NotificationResponseCompletion: @unchecked Sendable {
    private let completion: () -> Void

    init(_ completion: @escaping () -> Void) {
        self.completion = completion
    }

    func call() {
        completion()
    }
}

final class CountdownAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static let launchTimestamp = Date()

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let eventID = response.notification.request.content.userInfo["eventID"] as? String
        let completion = NotificationResponseCompletion(completionHandler)
        Task { @MainActor in
            if let eventID {
                CountdownNotificationRouter.shared.pendingEventID = UUID(uuidString: eventID)
            }
            completion.call()
        }
    }
}
