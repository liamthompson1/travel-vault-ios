import SwiftUI
import UIKit

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    let onComplete: @MainActor (_ activityType: String?, _ completed: Bool) -> Void

    init(
        items: [Any],
        onComplete: @escaping @MainActor (
            _ activityType: String?,
            _ completed: Bool
        ) -> Void = { _, _ in }
    ) {
        self.items = items
        self.onComplete = onComplete
    }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(
            activityItems: items,
            applicationActivities: nil
        )
        controller.completionWithItemsHandler = {
            activityType,
            completed,
            _,
            _ in
            Task { @MainActor in
                onComplete(activityType?.rawValue, completed)
            }
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
