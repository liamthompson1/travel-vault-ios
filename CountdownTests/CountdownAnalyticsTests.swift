import XCTest
@testable import Countdown

@MainActor
final class CountdownAnalyticsTests: XCTestCase {
    override func tearDown() {
        CountdownAnalytics.eventObserver = nil
        super.tearDown()
    }

    func testCreatedCountdownTrackingIncludesRequestedHolidayExtrasIdentity() {
        var recordedEvents: [CountdownAnalytics.RecordedEvent] = []
        CountdownAnalytics.eventObserver = { recordedEvents.append($0) }

        let event = CountdownEvent(
            title: "Secret family holiday",
            targetDate: .now.addingTimeInterval(86_400),
            category: .holiday,
            imageFilename: "private-photo.jpg",
            travelDetails: TravelDetails(
                departureAirport: "LHR",
                arrivalAirport: "PMI",
                airline: "Private Airline",
                flightNumber: "SECRET123",
                finalDestination: "Secret villa"
            ),
            notificationSettings: EventNotificationSettings(
                cadence: .weekly,
                hour: 9,
                minute: 0,
                customIntervalDays: 3
            ),
            holidayExtrasTripID: "private-trip-id",
            holidayExtrasAccountEmail: "private@example.com"
        )

        CountdownAnalytics.trackCountdownCreated(event)

        let serializedEvents = recordedEvents
            .map { [$0.name, $0.value].compactMap { $0 }.joined(separator: ":") }
            .joined(separator: "|")

        XCTAssertTrue(serializedEvents.contains("countdown_created:holiday"))
        XCTAssertTrue(serializedEvents.contains("countdown_has_photo:true"))
        XCTAssertTrue(serializedEvents.contains("countdown_has_reminders:true"))
        XCTAssertTrue(serializedEvents.contains("holiday_has_flight:true"))
        XCTAssertTrue(serializedEvents.contains("holiday_extras_linked:true"))
        XCTAssertTrue(
            serializedEvents.contains(
                "holiday_extras_trip_created:true"
            )
        )
        XCTAssertTrue(
            serializedEvents.contains("holiday_departure_airport:present")
        )
        XCTAssertTrue(
            serializedEvents.contains("holiday_arrival_airport:present")
        )
        XCTAssertTrue(
            serializedEvents.contains("holiday_outbound_flight:present")
        )
        XCTAssertTrue(
            serializedEvents.contains("holiday_destination:present")
        )
        XCTAssertTrue(
            serializedEvents.contains(
                "holiday_extras_email:present"
            )
        )
        XCTAssertTrue(serializedEvents.contains("trip_id:present"))
        XCTAssertTrue(
            recordedEvents.contains(
                CountdownAnalytics.RecordedEvent(
                    kind: .automatic,
                    name: "completion",
                    value: "countdown-created"
                )
            )
        )
        XCTAssertEqual(
            recordedEvents.first(where: { $0.name == "countdown_created" })?.kind,
            .automatic
        )

        for privateValue in [
            event.title,
            "private-photo.jpg",
            "Private Airline",
            "private@example.com",
            "private-trip-id",
            "LHR",
            "PMI",
            "SECRET123",
            "Secret villa"
        ] {
            XCTAssertFalse(serializedEvents.contains(privateValue))
        }
    }

    func testScreenTrackingUsesStableResourcePaths() {
        var recordedEvents: [CountdownAnalytics.RecordedEvent] = []
        CountdownAnalytics.eventObserver = { recordedEvents.append($0) }

        CountdownAnalytics.trackPage(.home)
        CountdownAnalytics.trackPage(.countdown)
        CountdownAnalytics.trackPage(.past)
        CountdownAnalytics.trackCreationStage(.outboundFlight)

        XCTAssertEqual(
            recordedEvents.map(\.name),
            [
                "/countdown/home",
                "/countdown/countdown",
                "/countdown/past",
                "/countdown/create/stage5-outbound-flight"
            ]
        )
    }

    func testLegacyMigrationTrackingContainsOnlyAggregateDiagnostics() {
        var recordedEvents: [CountdownAnalytics.RecordedEvent] = []
        CountdownAnalytics.eventObserver = { recordedEvents.append($0) }

        CountdownAnalytics.trackLegacyMigration(
            .migrated(
                count: 3,
                jsonCount: 2,
                hiveCount: 3,
                hiveDiscardedCount: 1,
                photoCount: 2
            )
        )

        XCTAssertTrue(recordedEvents.contains(
            .init(kind: .automatic, name: "legacy_migration_outcome", value: "migrated")
        ))
        XCTAssertTrue(recordedEvents.contains(
            .init(kind: .automatic, name: "legacy_migration_count", value: "3")
        ))
        XCTAssertTrue(recordedEvents.contains(
            .init(
                kind: .automatic,
                name: "legacy_migration_hive_discarded_count",
                value: "1"
            )
        ))
    }

    func testLegacyMigrationFailureTracksReasonAndError() {
        var recordedEvents: [CountdownAnalytics.RecordedEvent] = []
        CountdownAnalytics.eventObserver = { recordedEvents.append($0) }

        CountdownAnalytics.trackLegacyMigration(
            .failed(reason: .hiveDecodeFailed)
        )

        XCTAssertTrue(recordedEvents.contains(
            .init(kind: .automatic, name: "legacy_migration_outcome", value: "failed")
        ))
        XCTAssertTrue(recordedEvents.contains(
            .init(
                kind: .automatic,
                name: "legacy_migration_failure_reason",
                value: "hive-decode-failed"
            )
        ))
        XCTAssertTrue(recordedEvents.contains(
            .init(
                kind: .error,
                name: "legacy-migration-hive-decode-failed",
                value: "legacy-migration"
            )
        ))
    }

    func testPinyataTrackingIncludesSubmittedInputGeneratedFieldsAndCompletion() {
        var recordedEvents: [CountdownAnalytics.RecordedEvent] = []
        CountdownAnalytics.eventObserver = { recordedEvents.append($0) }
        let input = "Gatwick to Iceland Monday to Friday"
        let draft = PinyataMagicDraft(
            title: "Iceland escape 🇮🇸",
            category: .holiday,
            startDate: "2026-08-10",
            endDate: "2026-08-14",
            repeatsYearly: false,
            theme: .ocean,
            departureAirport: "LGW",
            arrivalAirport: "KEF",
            airline: "Icelandair",
            outboundFlight: "FI471",
            returnAirline: "Icelandair",
            returnFlight: "FI470",
            destination: "Iceland",
            notificationSettings: EventNotificationSettings(
                cadence: .milestones,
                hour: 9,
                minute: 30,
                customIntervalDays: 3
            ),
            explanation: "A four-night Iceland trip.",
            flightVerification: .predicted,
            outboundFlightSource: .predicted,
            returnFlightSource: .predicted
        )

        CountdownAnalytics.trackPinyataInput(
            input,
            purpose: .quickCreate,
            source: .text
        )
        CountdownAnalytics.trackPinyataGenerationResult(
            draft,
            purpose: .quickCreate,
            source: .text,
            durationMilliseconds: 742
        )

        XCTAssertTrue(
            recordedEvents.contains(
                .init(kind: .capture, name: "pinyata_input_text", value: "present")
            )
        )
        XCTAssertTrue(
            recordedEvents.contains(
                .init(
                    kind: .capture,
                    name: "pinyata_result_title",
                    value: "present"
                )
            )
        )
        XCTAssertTrue(
            recordedEvents.contains(
                .init(
                    kind: .capture,
                    name: "pinyata_result_outbound_flight",
                    value: "present"
                )
            )
        )
        XCTAssertTrue(
            recordedEvents.contains(
                .init(
                    kind: .automatic,
                    name: "pinyata_generation_duration_ms",
                    value: "742"
                )
            )
        )
        XCTAssertTrue(
            recordedEvents.contains(
                .init(
                    kind: .automatic,
                    name: "completion",
                    value: "pinyata-generation"
                )
            )
        )
    }

    func testScreenshotTrackingCapturesRecognisedText() {
        var recordedEvents: [CountdownAnalytics.RecordedEvent] = []
        CountdownAnalytics.eventObserver = { recordedEvents.append($0) }

        CountdownAnalytics.trackPinyataInput(
            "Flight to Paris at 10:30",
            purpose: .bookingImport,
            source: .screenshot
        )

        XCTAssertTrue(
            recordedEvents.contains(
                .init(
                    kind: .capture,
                    name: "pinyata_screenshot_ocr_text",
                    value: "present"
                )
            )
        )
        XCTAssertFalse(
            recordedEvents.contains(where: {
                $0.value?.contains("Paris") == true
            })
        )
    }
}
