/// The analytics backend seam.
///
/// Implement this protocol to provide a custom analytics backend —
/// register it at boot via `HEHAAnalytics.configure(handlers:)`.
/// Multiple handlers can be registered simultaneously (e.g. Orion + console).
@MainActor
public protocol AnalyticsHandler: AnyObject {
    func trackPageLoad(path: String, pageType: String?)
    func trackClick(name: String, value: String?)
    func trackCapture(name: String, value: String?)
    func trackAutoCapture(name: String, value: String?)
    func trackError(message: String, code: String, source: String, severity: String, customerFacing: Bool, recoverable: Bool, component: String, supplier: String?)
    func identify(_ id: String?)
    func identifyAndWait(_ id: String?) async
    func trackCustomerState(_ state: CustomerState)
}

public extension AnalyticsHandler {
    func identifyAndWait(_ id: String?) async {
        identify(id)
    }
}
