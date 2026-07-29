/// Prints analytics events to the Xcode console.
public final class ConsoleAnalyticsHandler: AnalyticsHandler {

    public init() {}

    // MARK: - AnalyticsHandler

    public func trackPageLoad(path: String, pageType: String?) {
        print(format("pageLoad", "path=\(path)", pageType.map { "pageType=\($0)" }))
    }

    public func trackClick(name: String, value: String?) {
        print(format("click", "name=\(name)", value.map { "value=\($0)" }))
    }

    public func trackCapture(name: String, value: String?) {
        print(format("capture", "name=\(name)", value.map { "value=\($0)" }))
    }

    public func trackAutoCapture(name: String, value: String?) {
        print(format("autoCapture", "name=\(name)", value.map { "value=\($0)" }))
    }

    public func trackError(message: String, code: String, source: String, severity: String, customerFacing: Bool, recoverable: Bool, component: String, supplier: String?) {
        print(format("error",
            "code=\(code)",
            "severity=\(severity)",
            "source=\(source)",
            "component=\(component)",
            "customerFacing=\(customerFacing)",
            "recoverable=\(recoverable)",
            supplier.map { "supplier=\($0)" },
            "message=\(message)"
        ))
    }

    public func identify(_ id: String?) {
        print(format("identify", id.map { "id=\($0)" } ?? "id=nil"))
    }

    public func trackCustomerState(_ state: CustomerState) {
        print(format("customerState", "state=\(state)"))
    }

    // MARK: - Private

    private func format(_ event: String, _ parts: String?...) -> String {
        let body = (["sessionId=\(HEHAAnalytics.sessionId)"] + parts.compactMap { $0 }).joined(separator: " ")
        return "[Analytics] \(event) \(body)"
    }
}
