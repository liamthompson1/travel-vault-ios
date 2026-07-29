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
                "holiday_extras_trip_created:private-trip-id"
            )
        )
        XCTAssertTrue(
            serializedEvents.contains("holiday_departure_airport:LHR")
        )
        XCTAssertTrue(
            serializedEvents.contains("holiday_arrival_airport:PMI")
        )
        XCTAssertTrue(
            serializedEvents.contains("holiday_outbound_flight:SECRET123")
        )
        XCTAssertTrue(
            serializedEvents.contains("holiday_destination:Secret villa")
        )
        XCTAssertTrue(
            serializedEvents.contains(
                "holiday_extras_email:private@example.com"
            )
        )
        XCTAssertTrue(serializedEvents.contains("trip_id:private-trip-id"))

        for privateValue in [
            event.title,
            "private-photo.jpg",
            "Private Airline"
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
}
