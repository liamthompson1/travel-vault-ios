import Foundation
import HEHAAnalytics
import SwiftUI

@MainActor
enum CountdownAnalytics {
    enum Screen: String, CaseIterable {
        case home
        case countdown
        case past
        case share
        case widget
        case photoCrop = "photo-crop"
        case editor
        case holidayExtras = "holiday-extras"

        var path: String {
            "/countdown/\(rawValue)"
        }

        var pageType: String {
            switch self {
            case .home, .widget:
                "home"
            case .countdown, .share, .photoCrop, .editor:
                "trip_details"
            case .past:
                "your_trips"
            case .holidayExtras:
                "account"
            }
        }
    }

    enum CreationStage: String {
        case type = "stage1-countdown-type"
        case essentials = "stage2-countdown-details"
        case departureAirport = "stage2-departure-airport"
        case departureDate = "stage3-departure-date"
        case returnDate = "stage4-return-date"
        case outboundFlight = "stage5-outbound-flight"
        case returnFlight = "stage6-return-flight"
        case destination = "stage7-destination"
        case style = "stage8-countdown-style"
        case reminders = "stage9-reminders"
        case summary = "stage10-summary"
        case holidayExtras = "stage11-holiday-extras"

        var path: String {
            "/countdown/create/\(rawValue)"
        }
    }

    struct RecordedEvent: Equatable {
        enum Kind: String {
            case page
            case click
            case capture
            case automatic
            case error
        }

        let kind: Kind
        let name: String
        let value: String?
    }

    private enum PendingEvent {
        case page(path: String, pageType: String)
        case click(name: String, value: String?)
        case capture(name: String, value: String?)
        case automatic(name: String, value: String?)
        case error(code: String, component: String, supplier: String?)
    }

    private static var isConfigured = false
    private static var isConfiguring = false
    private static var pendingEvents: [PendingEvent] = []

#if DEBUG
    static var eventObserver: ((RecordedEvent) -> Void)?
#endif

    static func configure() async {
        if isConfigured {
            return
        }

        if isConfiguring {
            while isConfiguring {
                await Task.yield()
            }
            return
        }

        isConfiguring = true
        var handlers: [any AnalyticsHandler] = []
        if !isRunningUnitTests {
            let orion = await OrionAnalyticsHandler.create(
                appGroup: SharedEventStorage.appGroupIdentifier,
                launchTimestamp: CountdownAppDelegate.launchTimestamp,
                isProduction: true,
                authStateProvider: { false }
            )
            handlers.append(orion)
        }
#if DEBUG
        handlers.append(ConsoleAnalyticsHandler())
#endif
        HEHAAnalytics.configure(handlers: handlers)
        isConfigured = true
        isConfiguring = false

        let queuedEvents = pendingEvents
        pendingEvents.removeAll()
        queuedEvents.forEach(send)
    }

    static func trackPage(_ screen: Screen) {
        enqueue(
            .page(path: screen.path, pageType: screen.pageType),
            recorded: RecordedEvent(
                kind: .page,
                name: screen.path,
                value: screen.pageType
            )
        )
    }

    static func trackCreationStage(_ stage: CreationStage) {
        enqueue(
            .page(path: stage.path, pageType: stage.rawValue),
            recorded: RecordedEvent(
                kind: .page,
                name: stage.path,
                value: stage.rawValue
            )
        )
    }

    static func trackClick(_ name: String, value: String? = nil) {
        enqueue(
            .click(name: name, value: value),
            recorded: RecordedEvent(kind: .click, name: name, value: value)
        )
    }

    static func trackCapture(_ name: String, value: String? = nil) {
        enqueue(
            .capture(name: name, value: value),
            recorded: RecordedEvent(kind: .capture, name: name, value: value)
        )
    }

    static func trackAutomatic(_ name: String, value: String? = nil) {
        enqueue(
            .automatic(name: name, value: value),
            recorded: RecordedEvent(kind: .automatic, name: name, value: value)
        )
    }

    static func trackError(
        code: String,
        component: String,
        supplier: String? = nil
    ) {
        enqueue(
            .error(code: code, component: component, supplier: supplier),
            recorded: RecordedEvent(kind: .error, name: code, value: component)
        )
    }

    static func trackCountdownCreated(_ event: CountdownEvent) {
        trackCapture("countdown_created", value: event.category.rawValue)
        trackCountdownState(event)
        if let tripID = event.holidayExtrasTripID {
            trackAutomatic(
                "holiday_extras_trip_created",
                value: tripID
            )
        }
    }

    static func trackCountdownEdited(_ event: CountdownEvent) {
        trackCapture("countdown_edited", value: event.category.rawValue)
        trackCountdownState(event)
    }

    private static func trackCountdownState(_ event: CountdownEvent) {
        trackAutomatic(
            "countdown_target_date",
            value: analyticsDate(event.targetDate)
        )
        trackAutomatic(
            "countdown_has_return_date",
            value: String(event.endDate != nil)
        )
        if let endDate = event.endDate {
            trackAutomatic(
                "countdown_return_date",
                value: analyticsDate(endDate)
            )
        }
        trackAutomatic(
            "countdown_includes_time",
            value: String(event.includesTime)
        )
        trackAutomatic(
            "countdown_repeats_yearly",
            value: String(event.repeatsYearly)
        )
        trackAutomatic(
            "countdown_theme",
            value: event.theme.rawValue
        )
        trackAutomatic(
            "countdown_is_main",
            value: String(event.isFeatured)
        )
        trackAutomatic(
            "countdown_has_note",
            value: String(!event.note.isEmpty)
        )
        trackAutomatic(
            "countdown_has_photo",
            value: String(event.imageFilename != nil)
        )
        trackAutomatic(
            "countdown_has_reminders",
            value: String(event.notificationSettings?.isEnabled == true)
        )
        trackAutomatic(
            "countdown_reminder_schedule",
            value: event.notificationSettings?.cadence.rawValue ?? "off"
        )

        guard event.category == .holiday else {
            return
        }

        if let travel = event.travelDetails {
            trackCapture(
                "holiday_departure_airport",
                value: travel.departureAirport
            )
            trackCapture(
                "holiday_arrival_airport",
                value: travel.arrivalAirport
            )
            trackCapture(
                "holiday_outbound_flight",
                value: travel.flightNumber
            )
            if let returnFlightNumber = travel.returnFlightNumber {
                trackCapture(
                    "holiday_return_flight",
                    value: returnFlightNumber
                )
            }
            if let destination = travel.finalDestination {
                trackCapture(
                    "holiday_destination",
                    value: destination
                )
            }
        }

        trackAutomatic(
            "holiday_has_flight",
            value: String(event.travelDetails?.flightText != nil)
        )
        trackAutomatic(
            "holiday_has_return_flight",
            value: String(event.travelDetails?.returnFlightText != nil)
        )
        if let tripID = event.holidayExtrasTripID {
            trackAutomatic("holiday_extras_linked", value: "true")
            trackHolidayExtrasIdentity(
                email: event.holidayExtrasAccountEmail,
                tripID: tripID
            )
        } else {
            trackAutomatic("holiday_extras_linked", value: "false")
            trackHolidayExtrasIdentity(
                email: event.holidayExtrasAccountEmail,
                tripID: nil
            )
        }
    }

    static func trackHolidayExtrasLinked(email: String, tripID: String) {
        trackAutomatic("holiday_extras_linked", value: "true")
        trackAutomatic("holiday_extras_trip_created", value: tripID)
        trackHolidayExtrasIdentity(email: email, tripID: tripID)
    }

    static func trackCountdownViewed(_ event: CountdownEvent) {
        trackAutomatic("countdown_viewed", value: event.category.rawValue)
        guard event.category == .holiday else { return }
        trackAutomatic(
            "holiday_extras_linked",
            value: String(event.holidayExtrasTripID != nil)
        )
        trackHolidayExtrasIdentity(
            email: event.holidayExtrasAccountEmail,
            tripID: event.holidayExtrasTripID
        )
    }

    static func trackHolidayExtrasEmail(_ email: String) {
        let normalizedEmail = email
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !normalizedEmail.isEmpty else { return }
        trackCapture("holiday_extras_email", value: normalizedEmail)
    }

    static func trackHolidayExtrasTripID(_ tripID: String) {
        let normalizedTripID = tripID
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedTripID.isEmpty else { return }
        trackCapture("trip_id", value: normalizedTripID)
    }

    private static func trackHolidayExtrasIdentity(
        email: String?,
        tripID: String?
    ) {
        if let email {
            trackHolidayExtrasEmail(email)
        }

        if let tripID {
            trackHolidayExtrasTripID(tripID)
        }
    }

    private static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    private static func analyticsDate(_ date: Date) -> String {
        String(ISO8601DateFormatter().string(from: date).prefix(10))
    }

    private static func enqueue(
        _ event: PendingEvent,
        recorded: RecordedEvent
    ) {
#if DEBUG
        eventObserver?(recorded)
#endif
        if isConfigured {
            send(event)
        } else {
            pendingEvents.append(event)
        }
    }

    private static func send(_ event: PendingEvent) {
        switch event {
        case .page(let path, let pageType):
            HEHAAnalytics.trackPageLoad(path: path, pageType: pageType)
        case .click(let name, let value):
            HEHAAnalytics.trackClick(name: name, value: value)
        case .capture(let name, let value):
            HEHAAnalytics.trackCapture(name: name, value: value)
        case .automatic(let name, let value):
            HEHAAnalytics.trackAutoCapture(name: name, value: value)
        case .error(let code, let component, let supplier):
            HEHAAnalytics.trackError(
                message: "Countdown operation failed",
                code: code,
                source: "client",
                severity: "error",
                customerFacing: true,
                recoverable: true,
                component: component,
                supplier: supplier
            )
        }
    }
}

private struct CountdownScrollTrackingModifier: ViewModifier {
    let screen: String

    @State private var resetID = UUID()
    @State private var struggleHandler = StruggleHandler()

    func body(content: Content) -> some View {
        content
            .trackScrollDepth(
                resetID: resetID,
                handler: struggleHandler
            )
            .onAppear {
                struggleHandler.reset()
                resetID = UUID()
                CountdownAnalytics.trackAutomatic(
                    "scroll_tracking_started",
                    value: screen
                )
            }
    }
}

extension View {
    func trackCountdownScroll(screen: String) -> some View {
        modifier(CountdownScrollTrackingModifier(screen: screen))
    }

    func trackCountdownRageTaps() -> some View {
        modifier(CountdownRageTrackingModifier())
    }
}

private struct CountdownRageTrackingModifier: ViewModifier {
    @State private var struggleHandler = StruggleHandler()

    func body(content: Content) -> some View {
        content
            .trackRageTap(handler: struggleHandler)
            .onAppear {
                struggleHandler.reset()
            }
    }
}
