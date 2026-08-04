// MARK: - HEHAAnalytics
//
// Static entry point for all analytics tracking. Dispatches events to every
// registered handler. No-ops when no handlers are configured — safe to call
// before boot completes.
//
// Boot:
//   let orion = await OrionAnalyticsHandler.create(...)
//   HEHAAnalytics.configure(handlers: [orion])

import Foundation
import Orion

@MainActor
public enum HEHAAnalytics {

    private static var handlers: [any AnalyticsHandler] = []
    private static let bootSessionId = UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "")
    private static var hasConfiguredHandlers = false
    private static var queuedCustomerStatesBeforeConfigure: [CustomerState] = []

    /// Universal app session id attached to analytics events and shared with WebView cookies.
    public static var sessionId: String {
        OrionEngine.currentSessionId ?? bootSessionId
    }

    // MARK: - Configure

    /// Register one or more handlers. Call once at app startup.
    public static func configure(handlers: [any AnalyticsHandler]) {
        hasConfiguredHandlers = true
        self.handlers = handlers
        let queuedCustomerStates = queuedCustomerStatesBeforeConfigure
        queuedCustomerStatesBeforeConfigure.removeAll()
        queuedCustomerStates.forEach { dispatchCustomerState($0) }
    }

    // MARK: - Page load

    public static func trackPageLoad(path: String, pageType: String?) {
        handlers.forEach { $0.trackPageLoad(path: path, pageType: pageType) }
    }

    // MARK: - Click

    public static func trackClick(name: String, value: String?) {
        handlers.forEach { $0.trackClick(name: name, value: value) }
    }

    // MARK: - Capture

    public static func trackCapture(name: String, value: String?) {
        handlers.forEach { $0.trackCapture(name: name, value: value) }
    }

    // MARK: - Auto capture

    public static func trackAutoCapture(name: String, value: String?) {
        handlers.forEach { $0.trackAutoCapture(name: name, value: value) }
    }

    // MARK: - Error

    public static func trackError(
        message: String,
        code: String,
        source: String = "client",
        severity: String = "error",
        customerFacing: Bool = false,
        recoverable: Bool = true,
        component: String = "app",
        supplier: String? = nil
    ) {
        handlers.forEach {
            $0.trackError(
                message: message,
                code: code,
                source: source,
                severity: severity,
                customerFacing: customerFacing,
                recoverable: recoverable,
                component: component,
                supplier: supplier
            )
        }
    }

    // MARK: - Customer state

    public static func trackCustomerState(_ state: CustomerState) {
        guard hasConfiguredHandlers else {
            queuedCustomerStatesBeforeConfigure.append(state)
            return
        }
        dispatchCustomerState(state)
    }

    private static func dispatchCustomerState(_ state: CustomerState) {
        handlers.forEach { $0.trackCustomerState(state) }
    }

    // MARK: - Identify

    public static func identify(_ id: String?) {
        handlers.forEach { $0.identify(id) }
    }

    public static func identifyAndWait(_ id: String?) async {
        for handler in handlers {
            await handler.identifyAndWait(id)
        }
    }

    // MARK: - Agent code

    /// Overrides the session agent code from a raw string (e.g. an affiliate
    /// `agentCode` carried on a deep link). No-ops when analytics aren't
    /// configured yet or the value is `nil`/not a valid agent code. Funnels
    /// through Orion so the app needn't import it directly.
    public static func setSessionAgentCode(_ rawValue: String?) {
        Task { @OrionActor in OrionEngine.setSessionAgentCode(rawValue) }
    }

    /// Sets or clears the screen-scoped agent code (e.g. the trip currently on
    /// screen) carried on subsequent events. Takes precedence over a session
    /// override while set; nil clears it.
    public static func setContextAgentCode(_ rawValue: String?) {
        Task { @OrionActor in OrionEngine.setContextAgentCode(rawValue) }
    }

    // MARK: - Page type helpers

    /// Resolves a path/pageType pair to an Orion page type string without tracking.
    public static func pageTypeString(path: String, pageType: String? = nil) -> String {
        resolvePageInfo(path: path, pageType: pageType).0.rawValue
    }

    /// The page type string of the most recently tracked page load.
    public static var currentPageType: String {
        CurrentPageTracker.shared.current.type.rawValue
    }
}
