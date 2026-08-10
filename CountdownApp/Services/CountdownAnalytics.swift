import Foundation
import HEHAAnalytics
import SwiftUI

@MainActor
enum CountdownAnalytics {
    enum Completion: String {
        case countdownCreated = "countdown-created"
        case countdownEdited = "countdown-edited"
        case countdownDeleted = "countdown-deleted"
        case countdownShared = "countdown-shared"
        case emailCaptured = "email-captured"
        case holidayExtrasAccountCreated = "holiday-extras-account-created"
        case holidayExtrasAuthenticated = "holiday-extras-authenticated"
        case holidayExtrasIdentityResolved = "holiday-extras-identity-resolved"
        case holidayExtrasOTPRequested = "holiday-extras-otp-requested"
        case holidayExtrasOTPVerified = "holiday-extras-otp-verified"
        case holidayExtrasTripCreated = "holiday-extras-trip-created"
        case holidayExtrasTripLinked = "holiday-extras-trip-linked"
        case holidayExtrasOpened = "holiday-extras-opened"
        case mainCountdownUpdated = "main-countdown-updated"
        case photoAdded = "photo-added"
        case photoCropSaved = "photo-crop-saved"
        case pinyataFlightLookup = "pinyata-flight-lookup"
        case pinyataGeneration = "pinyata-generation"
        case pinyataEditApplied = "pinyata-edit-applied"
        case pinyataReminderApplied = "pinyata-reminder-applied"
        case pinyataReminderSuggestion = "pinyata-reminder-suggestion"
        case pinyataScreenshotRead = "pinyata-screenshot-read"
        case remindersSaved = "reminders-saved"
        case widgetInstalled = "widget-installed"
    }

    enum Screen: String, CaseIterable {
        case home
        case countdown
        case past
        case share
        case widget
        case photoCrop = "photo-crop"
        case editor
        case holidayExtras = "holiday-extras"
        case pinyataMagic = "pinyata-magic"

        var path: String {
            "/countdown/\(rawValue)"
        }

        var pageType: String {
            switch self {
            case .home, .widget:
                "home"
            case .countdown, .share, .photoCrop, .editor, .pinyataMagic:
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
    private static var hasIdentifiedHolidayExtrasUser = false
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
        let restoredUserExternalID = await HolidayExtrasAuthSession.shared
            .userExternalID()
        hasIdentifiedHolidayExtrasUser = restoredUserExternalID != nil
        var handlers: [any AnalyticsHandler] = []
        if !isRunningUnitTests {
            let orion = await OrionAnalyticsHandler.create(
                appGroup: SharedEventStorage.appGroupIdentifier,
                launchTimestamp: CountdownAppDelegate.launchTimestamp,
                isProduction: analyticsEnvironment == "production",
                serviceName: "countdownapp",
                pageSystem: .countdownApp,
                authStateProvider: { hasIdentifiedHolidayExtrasUser }
            )
            handlers.append(orion)
        }
#if DEBUG
        handlers.append(ConsoleAnalyticsHandler())
#endif
        HEHAAnalytics.configure(handlers: handlers)
        if let restoredUserExternalID {
            await HEHAAnalytics.identifyAndWait(restoredUserExternalID)
            HEHAAnalytics.trackCustomerState(.authenticated)
        }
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
        let redactedValue = redactedCaptureValue(value)
        enqueue(
            .capture(name: name, value: redactedValue),
            recorded: RecordedEvent(
                kind: .capture,
                name: name,
                value: redactedValue
            )
        )
    }

    static func trackAutomatic(_ name: String, value: String? = nil) {
        enqueue(
            .automatic(name: name, value: value),
            recorded: RecordedEvent(kind: .automatic, name: name, value: value)
        )
    }

    static func trackCompletion(_ completion: Completion) {
        trackAutomatic("completion", value: completion.rawValue)
    }

    static func trackLegacyMigration(_ outcome: LegacyCountdownMigrationOutcome) {
        trackAutomatic("legacy_migration_attempted", value: "true")

        switch outcome {
        case .notRequired:
            trackAutomatic("legacy_migration_outcome", value: "not-required")
        case let .noLegacyData(hiveDiscardedCount):
            trackAutomatic("legacy_migration_outcome", value: "no-legacy-data")
            trackAutomatic(
                "legacy_migration_hive_discarded_count",
                value: String(hiveDiscardedCount)
            )
        case let .migrated(
            count,
            jsonCount,
            hiveCount,
            hiveDiscardedCount,
            photoCount
        ):
            trackAutomatic("legacy_migration_outcome", value: "migrated")
            trackAutomatic("legacy_migration_count", value: String(count))
            trackAutomatic(
                "legacy_migration_json_count",
                value: String(jsonCount)
            )
            trackAutomatic(
                "legacy_migration_hive_count",
                value: String(hiveCount)
            )
            trackAutomatic(
                "legacy_migration_hive_discarded_count",
                value: String(hiveDiscardedCount)
            )
            trackAutomatic(
                "legacy_migration_photo_count",
                value: String(photoCount)
            )
        case let .failed(reason):
            trackAutomatic("legacy_migration_outcome", value: "failed")
            trackAutomatic(
                "legacy_migration_failure_reason",
                value: reason.rawValue
            )
            trackError(
                code: "legacy-migration-\(reason.rawValue)",
                component: "legacy-migration"
            )
        }
    }

    static func trackCustomerState(_ state: CustomerState) {
        HEHAAnalytics.trackCustomerState(state)
    }

    @discardableResult
    static func identifyHolidayExtrasUser(
        email: String,
        idToken: String
    ) async -> String? {
        do {
            let userExternalID = try await HolidayExtrasAccountService.shared
                .userExternalID(idToken: idToken)
            await HolidayExtrasAuthSession.shared.storeUserExternalID(
                userExternalID,
                for: email
            )
            hasIdentifiedHolidayExtrasUser = true
            await HEHAAnalytics.identifyAndWait(userExternalID)
            HEHAAnalytics.trackCustomerState(.recognisedWithAccount)
            trackCapture("holiday_extras_user_ext_id", value: userExternalID)
            trackAutomatic(
                "holiday_extras_identity_applied",
                value: "true"
            )
            trackCompletion(.holidayExtrasIdentityResolved)
            return userExternalID
        } catch {
            trackCapture(
                "holiday_extras_identity_error_detail",
                value: String(describing: error)
            )
            trackError(
                code: "holiday-extras-identity-failed",
                component: "holiday-extras",
                supplier: "traveller-api"
            )
            return nil
        }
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

    static func trackPinyataInput(
        _ input: String,
        purpose: PinyataMagicPurpose,
        source: PinyataMagicInputSource
    ) {
        let submittedInput = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let sourceValue = pinyataInputSourceValue(source)
        trackCapture(
            source == .screenshot
                ? "pinyata_screenshot_ocr_text"
                : "pinyata_input_text",
            value: submittedInput
        )
        trackAutomatic("pinyata_input_source", value: sourceValue)
        trackAutomatic("pinyata_input_purpose", value: purpose.rawValue)
        trackAutomatic(
            "pinyata_input_character_count",
            value: String(submittedInput.count)
        )
        trackAutomatic(
            "pinyata_input_word_count",
            value: String(
                submittedInput.split(whereSeparator: { $0.isWhitespace }).count
            )
        )
        trackAutomatic(
            "pinyata_input_line_count",
            value: String(max(submittedInput.split(separator: "\n").count, 1))
        )
    }

    static func trackPinyataGenerationResult(
        _ draft: PinyataMagicDraft,
        purpose: PinyataMagicPurpose,
        source: PinyataMagicInputSource,
        durationMilliseconds: Int,
        previousDraft: PinyataMagicDraft? = nil
    ) {
        trackCompletion(.pinyataGeneration)
        trackAutomatic(
            "pinyata_generation_duration_ms",
            value: String(durationMilliseconds)
        )
        trackAutomatic("pinyata_result_purpose", value: purpose.rawValue)
        trackAutomatic(
            "pinyata_result_input_source",
            value: pinyataInputSourceValue(source)
        )
        trackPinyataDraft(draft)

        if let previousDraft {
            let differences = pinyataDraftDifferences(
                from: previousDraft,
                to: draft
            )
            trackAutomatic(
                "pinyata_revision_changed_field_count",
                value: String(differences.count)
            )
            trackCapture(
                "pinyata_revision_changed_fields",
                value: differences.map(\.field).joined(separator: ",")
            )
            differences.forEach { difference in
                trackCapture(
                    "pinyata_revision_\(difference.field)_before",
                    value: difference.before
                )
                trackCapture(
                    "pinyata_revision_\(difference.field)_after",
                    value: difference.after
                )
            }
        }
    }

    static func trackPinyataGenerationFailure(
        _ error: Error,
        purpose: PinyataMagicPurpose,
        source: PinyataMagicInputSource,
        durationMilliseconds: Int
    ) {
        trackAutomatic(
            "pinyata_generation_duration_ms",
            value: String(durationMilliseconds)
        )
        trackAutomatic("pinyata_generation_failed_purpose", value: purpose.rawValue)
        trackAutomatic(
            "pinyata_generation_failed_input_source",
            value: pinyataInputSourceValue(source)
        )
        trackCapture(
            "pinyata_generation_error_detail",
            value: String(describing: error)
        )
    }

    static func trackPinyataEditChanges(_ changes: [PinyataMagicChange]) {
        trackAutomatic(
            "pinyata_edit_changed_field_count",
            value: String(changes.count)
        )
        trackCapture(
            "pinyata_edit_changed_fields",
            value: changes.map(\.label).joined(separator: ",")
        )
        changes.forEach { change in
            let field = analyticsFieldName(change.label)
            trackCapture(
                "pinyata_edit_\(field)_before",
                value: change.before
            )
            trackCapture(
                "pinyata_edit_\(field)_after",
                value: change.after
            )
        }
    }

    static func trackPinyataFlightLookupResult(
        _ draft: PinyataMagicDraft,
        durationMilliseconds: Int,
        context: String
    ) {
        trackCompletion(.pinyataFlightLookup)
        trackAutomatic(
            "pinyata_flight_lookup_duration_ms",
            value: String(durationMilliseconds)
        )
        trackAutomatic("pinyata_flight_lookup_context", value: context)
        trackPinyataFlightState(draft)
    }

    static func trackPinyataReminderSuggestion(
        _ suggestion: PinyataReminderSuggestion,
        durationMilliseconds: Int
    ) {
        trackCompletion(.pinyataReminderSuggestion)
        trackAutomatic(
            "pinyata_reminder_generation_duration_ms",
            value: String(durationMilliseconds)
        )
        trackCapture(
            "pinyata_reminder_suggestion_reason",
            value: suggestion.reason
        )
        trackAutomatic(
            "pinyata_reminder_suggestion_cadence",
            value: suggestion.settings.cadence.rawValue
        )
        trackAutomatic(
            "pinyata_reminder_suggestion_time",
            value: String(
                format: "%02d:%02d",
                suggestion.settings.hour,
                suggestion.settings.minute
            )
        )
        trackAutomatic(
            "pinyata_reminder_suggestion_interval_days",
            value: String(suggestion.settings.customIntervalDays)
        )
    }

    private static func trackPinyataDraft(_ draft: PinyataMagicDraft) {
        trackCapture("pinyata_result_title", value: draft.title)
        trackAutomatic("pinyata_result_category", value: draft.category.rawValue)
        trackCapture("pinyata_result_start_date", value: draft.startDate)
        trackCapture("pinyata_result_start_time", value: draft.startTime)
        trackCapture("pinyata_result_end_date", value: draft.endDate)
        trackAutomatic(
            "pinyata_result_repeats_yearly",
            value: String(draft.repeatsYearly)
        )
        trackAutomatic("pinyata_result_theme", value: draft.theme.rawValue)
        trackCapture("pinyata_result_note", value: draft.note)
        trackCapture("pinyata_result_explanation", value: draft.explanation)
        trackAutomatic(
            "pinyata_result_reminder_cadence",
            value: draft.notificationSettings.cadence.rawValue
        )
        trackAutomatic(
            "pinyata_result_reminder_time",
            value: String(
                format: "%02d:%02d",
                draft.notificationSettings.hour,
                draft.notificationSettings.minute
            )
        )
        trackAutomatic(
            "pinyata_result_reminder_interval_days",
            value: String(draft.notificationSettings.customIntervalDays)
        )
        trackPinyataFlightState(draft)
    }

    private static func trackPinyataFlightState(_ draft: PinyataMagicDraft) {
        trackCapture(
            "pinyata_result_departure_airport",
            value: draft.departureAirport
        )
        trackCapture(
            "pinyata_result_arrival_airport",
            value: draft.arrivalAirport
        )
        trackCapture("pinyata_result_destination", value: draft.destination)
        trackAutomatic(
            "pinyata_result_requires_destination_match",
            value: String(draft.requiresDestinationMatch)
        )
        trackCapture("pinyata_result_outbound_airline", value: draft.airline)
        trackCapture("pinyata_result_outbound_flight", value: draft.outboundFlight)
        trackCapture(
            "pinyata_result_outbound_flight_reference",
            value: draft.outboundFlightReference
        )
        trackAutomatic(
            "pinyata_result_outbound_flight_source",
            value: pinyataFlightSourceValue(draft.outboundFlightSource)
        )
        trackCapture(
            "pinyata_result_return_airline",
            value: draft.returnAirline
        )
        trackCapture("pinyata_result_return_flight", value: draft.returnFlight)
        trackCapture(
            "pinyata_result_return_flight_reference",
            value: draft.returnFlightReference
        )
        trackAutomatic(
            "pinyata_result_return_flight_source",
            value: pinyataFlightSourceValue(draft.returnFlightSource)
        )
        trackAutomatic(
            "pinyata_result_flight_verification",
            value: draft.flightVerification.analyticsValue
        )
        trackAutomatic(
            "pinyata_result_outbound_option_count",
            value: String(draft.outboundFlightOptions.count)
        )
        trackCapture(
            "pinyata_result_outbound_options",
            value: draft.outboundFlightOptions
                .map(\.displayNumber)
                .joined(separator: ",")
        )
        trackAutomatic(
            "pinyata_result_return_option_count",
            value: String(draft.returnFlightOptions.count)
        )
        trackCapture(
            "pinyata_result_return_options",
            value: draft.returnFlightOptions
                .map(\.displayNumber)
                .joined(separator: ",")
        )
        trackCapture(
            "pinyata_result_explicit_flight_numbers",
            value: draft.explicitFlightNumbers.joined(separator: ",")
        )
        trackCapture(
            "pinyata_result_booking_evidence_text",
            value: draft.bookingEvidenceText
        )
        trackAutomatic(
            "pinyata_result_booking_was_screenshot",
            value: String(draft.bookingWasScreenshot)
        )
    }

    private static func pinyataInputSourceValue(
        _ source: PinyataMagicInputSource
    ) -> String {
        switch source {
        case .text: "text"
        case .screenshot: "screenshot"
        }
    }

    private static func pinyataFlightSourceValue(
        _ source: PinyataFlightSource
    ) -> String {
        switch source {
        case .none: "none"
        case .predicted: "predicted"
        case .screenshot: "screenshot"
        case .confirmed: "confirmed"
        }
    }

    private static func analyticsFieldName(_ value: String) -> String {
        value
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
            .filter { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    private static func pinyataDraftDifferences(
        from old: PinyataMagicDraft,
        to new: PinyataMagicDraft
    ) -> [(field: String, before: String, after: String)] {
        var result: [(field: String, before: String, after: String)] = []
        func append(_ field: String, _ before: String, _ after: String) {
            guard before != after else { return }
            result.append((field, before, after))
        }

        append("title", old.title, new.title)
        append("category", old.category.rawValue, new.category.rawValue)
        append("start_date", old.startDate, new.startDate)
        append("start_time", old.startTime, new.startTime)
        append("end_date", old.endDate, new.endDate)
        append(
            "repeats_yearly",
            String(old.repeatsYearly),
            String(new.repeatsYearly)
        )
        append("theme", old.theme.rawValue, new.theme.rawValue)
        append("note", old.note, new.note)
        append("departure_airport", old.departureAirport, new.departureAirport)
        append("arrival_airport", old.arrivalAirport, new.arrivalAirport)
        append("outbound_airline", old.airline, new.airline)
        append("outbound_flight", old.outboundFlight, new.outboundFlight)
        append("return_airline", old.returnAirline, new.returnAirline)
        append("return_flight", old.returnFlight, new.returnFlight)
        append("destination", old.destination, new.destination)
        append(
            "reminder_cadence",
            old.notificationSettings.cadence.rawValue,
            new.notificationSettings.cadence.rawValue
        )
        append(
            "reminder_time",
            "\(old.notificationSettings.hour):\(old.notificationSettings.minute)",
            "\(new.notificationSettings.hour):\(new.notificationSettings.minute)"
        )
        append(
            "flight_verification",
            old.flightVerification.analyticsValue,
            new.flightVerification.analyticsValue
        )
        return result
    }

    static func trackCountdownCreated(_ event: CountdownEvent) {
        trackAutomatic("countdown_created", value: event.category.rawValue)
        trackCompletion(.countdownCreated)
        trackCountdownState(event)
        if event.holidayExtrasTripID != nil {
            trackAutomatic(
                "holiday_extras_trip_created",
                value: "true"
            )
            trackCompletion(.holidayExtrasTripCreated)
        }
    }

    static func trackCountdownEdited(_ event: CountdownEvent) {
        trackCapture("countdown_edited", value: event.category.rawValue)
        trackCompletion(.countdownEdited)
        trackCountdownState(event)
    }

    private static func trackCountdownState(_ event: CountdownEvent) {
        trackAutomatic(
            "countdown_target_timing",
            value: targetTiming(event.targetDate)
        )
        trackAutomatic(
            "countdown_has_return_date",
            value: String(event.endDate != nil)
        )
        if let endDate = event.endDate {
            trackAutomatic(
                "countdown_duration_days",
                value: String(
                    max(
                        Calendar.current.dateComponents(
                            [.day],
                            from: event.targetDate,
                            to: endDate
                        ).day ?? 0,
                        0
                    )
                )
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
        trackAutomatic("holiday_extras_trip_created", value: "true")
        trackCompletion(.holidayExtrasTripCreated)
        trackCompletion(.holidayExtrasTripLinked)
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

    private static var analyticsEnvironment: String {
        (Bundle.main.object(forInfoDictionaryKey: "ANALYTICS_ENVIRONMENT") as? String)?
            .lowercased() ?? "staging"
    }

    private static func redactedCaptureValue(_ value: String?) -> String? {
        guard let value else { return nil }
        return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "empty"
            : "present"
    }

    private static func targetTiming(_ date: Date, now: Date = .now) -> String {
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) {
            return "today"
        }
        return date < now ? "past" : "future"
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
