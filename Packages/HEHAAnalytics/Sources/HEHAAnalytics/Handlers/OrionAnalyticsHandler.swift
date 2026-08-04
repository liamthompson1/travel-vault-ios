import AppTrackingTransparency
import Foundation
import HXFoundation
import Orion
import UIKit

/// Sends analytics events to the Orion engine.
///
/// Create via `OrionAnalyticsHandler.create(...)` at app startup, then pass
/// to `HEHAAnalytics.configure(handlers:)`.
public final class OrionAnalyticsHandler: AnalyticsHandler {

    private var launchTimeTracked = false
    private var deviceContextTracked = false
    private let launchTimestamp: Date
    private let authStateProvider: @MainActor @Sendable () -> Bool
    private let pageSystemOverride: OrionEventPageSystem?

    private init(
        launchTimestamp: Date,
        pageSystemOverride: OrionEventPageSystem?,
        authStateProvider: @MainActor @Sendable @escaping () -> Bool
    ) {
        self.launchTimestamp = launchTimestamp
        self.pageSystemOverride = pageSystemOverride
        self.authStateProvider = authStateProvider
    }

    /// Configures the Orion engine and returns a ready handler.
    /// Call once at app startup — `launchTimestamp` should be captured as
    /// early as possible in `application(_:didFinishLaunchingWithOptions:)`.
    public static func create(
        appGroup: String,
        launchTimestamp: Date,
        isProduction: Bool,
        serviceName: String = "hxmobileapp",
        pageSystem: OrionEventPageSystem? = nil,
        authStateProvider: @MainActor @Sendable @escaping () -> Bool
    ) async -> OrionAnalyticsHandler {
        let environment: OrionEnvironment = isProduction ? .production : .staging
        let initialSessionId = await MainActor.run { HEHAAnalytics.sessionId }
        await OrionEngine.configure(
            OrionConfig(
                environment: environment,
                appGroup: appGroup,
                loggingFlags: ConsoleLoggingFlags(
                    shouldLogErrors: false,
                    shouldLogInfo: false,
                    shouldLogWarnings: false,
                    shouldDebugLog: false
                ),
                initialSessionId: initialSessionId,
                serviceName: serviceName
            )
        )
        if let pageSystem {
            await MainActor.run {
                let current = CurrentPageTracker.shared.current
                CurrentPageTracker.shared.update(
                    OrionEventPageInfo(
                        type: current.type,
                        system: pageSystem,
                        resource: current.resource,
                        productType: current.productType
                    )
                )
            }
        }
        OrionEngine.shared.pageInfoProvider = CurrentPageTracker.shared
        return OrionAnalyticsHandler(
            launchTimestamp: launchTimestamp,
            pageSystemOverride: pageSystem,
            authStateProvider: authStateProvider
        )
    }

    // MARK: - AnalyticsHandler

    public func trackPageLoad(path: String, pageType: String?) {
        let engine = OrionEngine.shared
        let (type, resolvedSystem) = resolvePageInfo(
            path: path,
            pageType: pageType
        )
        let system = pageSystemOverride ?? resolvedSystem
        let cleanPath = path.hasPrefix("/") ? path : "/\(path)"
        let resource = OrionResource(protocol: "https", domain: "heha.ai", path: cleanPath, search: "", hash: "", params: [])

        if type == .home && !launchTimeTracked {
            launchTimeTracked = true
            let elapsed = Int(Date().timeIntervalSince(launchTimestamp) * 1000)
            let isCold = !UserDefaults.standard.bool(forKey: "hxai.app.launched_before")
            UserDefaults.standard.set(true, forKey: "hxai.app.launched_before")
            let launchType = isCold ? "cold" : "warm"
            let launchAction = OrionEventActionObject(name: "app_launch_time", type: "auto_capture", value: "\(launchType):\(elapsed)ms")
            let homePageInfo = OrionEventPageInfo(
                type: .home,
                system: system,
                resource: resource
            )
            Task { @OrionActor in engine.logEvent(.autoCapture(launchAction), pageInfo: homePageInfo) }
            trackDeviceContext()
        }

        if (type == .home || type == .yourTrips) && system == .heha {
            let landingInfo = OrionEventPageInfo(type: type, system: .landing, resource: resource)
            Task { @OrionActor in engine.logEvent(.load, pageInfo: landingInfo) }
        }

        let pageInfo = OrionEventPageInfo(type: type, system: system, resource: resource)
        CurrentPageTracker.shared.update(pageInfo)

        let authState: OrionCustomerState = authStateProvider() ? .authenticated : .unrecognised
        Task { @OrionActor in
            engine.logEvent(.load, pageInfo: pageInfo)
            engine.logEvent(.customerState(authState), pageInfo: pageInfo)
        }
    }

    public func trackClick(name: String, value: String?) {
        let engine = OrionEngine.shared
        let action = OrionEventActionObject(name: name, type: "link", value: value)
        let pageInfo = CurrentPageTracker.shared.current
        Task { @OrionActor in engine.logEvent(.click(action), pageInfo: pageInfo) }
    }

    public func trackCapture(name: String, value: String?) {
        let engine = OrionEngine.shared
        let action = OrionEventActionObject(name: name, type: "capture", value: value)
        let pageInfo = CurrentPageTracker.shared.current
        Task { @OrionActor in engine.logEvent(.capture(action), pageInfo: pageInfo) }
    }

    public func trackAutoCapture(name: String, value: String?) {
        let engine = OrionEngine.shared
        let action = OrionEventActionObject(name: name, type: "auto_capture", value: value)
        let pageInfo = CurrentPageTracker.shared.current
        Task { @OrionActor in engine.logEvent(.autoCapture(action), pageInfo: pageInfo) }
    }

    public func trackError(message: String, code: String, source: String, severity: String, customerFacing: Bool, recoverable: Bool, component: String, supplier: String?) {
        let engine = OrionEngine.shared
        let infoDict: [String: Any] = [
            "level": severity,
            "customer_facing": customerFacing,
            "recoverable": recoverable,
            "component": component,
        ]
        let info = (try? JSONSerialization.data(withJSONObject: infoDict)).flatMap { String(data: $0, encoding: .utf8) }
        let errorSource: OrionErrorEventSource = source == "server" ? .server : .client
        let event = OrionErrorEvent(message: message, source: errorSource, exception: false, supplier: supplier, code: code, info: info)
        let pageInfo = CurrentPageTracker.shared.current
        Task { @OrionActor in engine.logEvent(.error(event), pageInfo: pageInfo) }
    }

    public func identify(_ id: String?) {
        let engine = OrionEngine.shared
        Task { @OrionActor in engine.identify(id) }
    }

    public func identifyAndWait(_ id: String?) async {
        let engine = OrionEngine.shared
        await engine.identify(id)
    }

    public func trackCustomerState(_ state: CustomerState) {
        let engine = OrionEngine.shared
        let orionState: OrionCustomerState = switch state {
            case .authenticated:         .authenticated
            case .unrecognised:          .unrecognised
            case .recognisedWithEmail:   .recognisedWithEmail
            case .recognisedWithAccount: .recognisedWithAccount
        }
        let pageInfo = CurrentPageTracker.shared.current
        Task { @OrionActor in engine.logEvent(.customerState(orionState), pageInfo: pageInfo) }
    }

    // MARK: - Device context

    private func trackDeviceContext() {
        guard !deviceContextTracked else { return }
        deviceContextTracked = true
        let engine = OrionEngine.shared
        let pageInfo = CurrentPageTracker.shared.current

        func fire(_ name: String, _ value: String) {
            let action = OrionEventActionObject(name: name, type: "auto_capture", value: value)
            Task { @OrionActor in engine.logEvent(.autoCapture(action), pageInfo: pageInfo) }
        }

        fire("device", UIDevice.current.model)
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        fire("app_version", version.isEmpty ? "unknown" : version)
        fire("font_scale", UIApplication.shared.preferredContentSizeCategory.rawValue)
        fire("is_device_rooted", String(isDeviceJailbroken()))
        fire("device_id", UIDevice.current.identifierForVendor?.uuidString ?? "unknown")
        fire("organisation", "Holiday Extras")

        let attValue: String
        switch ATTrackingManager.trackingAuthorizationStatus {
        case .authorized:    attValue = "authorized"
        case .denied:        attValue = "denied"
        case .restricted:    attValue = "restricted"
        case .notDetermined: attValue = "not_determined"
        @unknown default:    attValue = "unknown"
        }
        fire("third_party_tracking_permission_status", attValue)
    }

    private func isDeviceJailbroken() -> Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        let jailbreakPaths = [
            "/Applications/Cydia.app",
            "/Library/MobileSubstrate/MobileSubstrate.dylib",
            "/bin/bash",
            "/usr/sbin/sshd",
            "/etc/apt",
        ]
        if jailbreakPaths.contains(where: { FileManager.default.fileExists(atPath: $0) }) { return true }
        if let url = URL(string: "cydia://package/com.fake") { return UIApplication.shared.canOpenURL(url) }
        return false
        #endif
    }
}
