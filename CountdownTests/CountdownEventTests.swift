import XCTest
@testable import Countdown

final class CountdownEventTests: XCTestCase {
    func testDateOnlyCountdownUsesCalendarDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-20T20:00:00Z"))
        let target = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-30T00:00:00Z"))
        let event = CountdownEvent(title: "Holiday", targetDate: target)

        XCTAssertEqual(event.daysRemaining(at: now, calendar: calendar), 10)
        XCTAssertEqual(event.statusText(at: now, calendar: calendar), "10 days to go")
    }

    func testDateOnlyCountdownResolvesToMiddayWithAllTimeComponents() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-20T09:30:00Z"))
        let selectedDate = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-21T00:00:00Z"))
        let event = CountdownEvent(title: "Holiday", targetDate: selectedDate)

        let resolvedTarget = event.nextTargetDate(at: now, calendar: calendar)
        let targetComponents = calendar.dateComponents([.hour, .minute, .second], from: resolvedTarget)
        let countdown = event.countdown(at: now, calendar: calendar)

        XCTAssertEqual(targetComponents.hour, 12)
        XCTAssertEqual(targetComponents.minute, 0)
        XCTAssertEqual(targetComponents.second, 0)
        XCTAssertEqual(countdown.days, 1)
        XCTAssertEqual(countdown.hours, 2)
        XCTAssertEqual(countdown.minutes, 30)
        XCTAssertEqual(countdown.seconds, 0)
    }

    func testPreciseCountdownSplitsTimeComponents() {
        let components = CountdownComponents(interval: 90_061)

        XCTAssertEqual(components.days, 1)
        XCTAssertEqual(components.hours, 1)
        XCTAssertEqual(components.minutes, 1)
        XCTAssertEqual(components.seconds, 1)
    }

    func testTodayAndTomorrowLabels() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let today = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-20T12:00:00Z"))
        let tomorrow = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-21T00:00:00Z"))

        XCTAssertEqual(
            CountdownEvent(title: "Today", targetDate: today).statusText(at: today, calendar: calendar),
            "Today"
        )
        XCTAssertEqual(
            CountdownEvent(title: "Tomorrow", targetDate: tomorrow).statusText(at: today, calendar: calendar),
            "Tomorrow"
        )
    }

    func testOneOffCountdownMovesToPastAfterItsCalendarDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let target = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-19T00:00:00Z"))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-20T09:00:00Z"))

        XCTAssertTrue(
            CountdownEvent(title: "Finished", targetDate: target)
                .isPast(at: now, calendar: calendar)
        )
    }

    func testCountdownRemainsCurrentForItsWholeCalendarDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let target = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-20T00:00:00Z"))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-20T20:00:00Z"))

        XCTAssertFalse(
            CountdownEvent(title: "Today", targetDate: target)
                .isPast(at: now, calendar: calendar)
        )
    }

    func testRecurringCountdownNeverMovesToPast() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let original = try XCTUnwrap(ISO8601DateFormatter().date(from: "2020-03-10T00:00:00Z"))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-20T20:00:00Z"))
        let event = CountdownEvent(
            title: "Birthday",
            targetDate: original,
            category: .birthday
        )

        XCTAssertFalse(event.isPast(at: now, calendar: calendar))
    }

    func testYearlyCountdownRollsForwardAfterThisYearsOccurrence() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let original = try XCTUnwrap(ISO8601DateFormatter().date(from: "2024-09-10T18:30:00Z"))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-09-11T12:00:00Z"))
        let event = CountdownEvent(
            title: "Anniversary",
            targetDate: original,
            includesTime: true,
            recurrence: .yearly
        )

        let nextDate = event.nextTargetDate(at: now, calendar: calendar)
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: nextDate)

        XCTAssertEqual(components.year, 2027)
        XCTAssertEqual(components.month, 9)
        XCTAssertEqual(components.day, 10)
        XCTAssertEqual(components.hour, 18)
        XCTAssertEqual(components.minute, 30)
    }

    func testBirthdayAlwaysRepeatsYearlyAtMidday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let birthday = try XCTUnwrap(ISO8601DateFormatter().date(from: "2020-05-14T00:00:00Z"))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-05-14T13:00:00Z"))
        let event = CountdownEvent(
            title: "Jamie",
            targetDate: birthday,
            category: .birthday
        )

        let nextBirthday = event.nextTargetDate(at: now, calendar: calendar)
        let components = calendar.dateComponents([.year, .month, .day, .hour], from: nextBirthday)

        XCTAssertTrue(event.repeatsYearly)
        XCTAssertEqual(components.year, 2027)
        XCTAssertEqual(components.month, 5)
        XCTAssertEqual(components.day, 14)
        XCTAssertEqual(components.hour, 12)
    }

    func testYearlyDateOnlyCountdownRollsForwardAfterMidday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let original = try XCTUnwrap(ISO8601DateFormatter().date(from: "2024-07-20T00:00:00Z"))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-20T20:00:00Z"))
        let event = CountdownEvent(
            title: "Birthday",
            targetDate: original,
            recurrence: .yearly
        )

        let nextTarget = event.nextTargetDate(at: now, calendar: calendar)
        XCTAssertEqual(calendar.component(.year, from: nextTarget), 2027)
        XCTAssertEqual(calendar.component(.hour, from: nextTarget), 12)
    }

    func testLeapDayYearlyCountdownSkipsToNextValidOccurrence() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let original = try XCTUnwrap(ISO8601DateFormatter().date(from: "2024-02-29T00:00:00Z"))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2027-03-01T12:00:00Z"))
        let event = CountdownEvent(
            title: "Leap day",
            targetDate: original,
            recurrence: .yearly
        )

        let components = calendar.dateComponents(
            [.year, .month, .day],
            from: event.nextTargetDate(at: now, calendar: calendar)
        )

        XCTAssertEqual(components.year, 2028)
        XCTAssertEqual(components.month, 2)
        XCTAssertEqual(components.day, 29)
    }

    func testYearlyTripEndDateMovesWithNextDeparture() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let departure = try XCTUnwrap(ISO8601DateFormatter().date(from: "2024-12-28T00:00:00Z"))
        let returnDate = try XCTUnwrap(ISO8601DateFormatter().date(from: "2025-01-04T00:00:00Z"))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-01-10T12:00:00Z"))
        let event = CountdownEvent(
            title: "New Year trip",
            targetDate: departure,
            endDate: returnDate,
            recurrence: .yearly
        )

        let nextReturn = try XCTUnwrap(event.nextEndDate(at: now, calendar: calendar))
        let components = calendar.dateComponents([.year, .month, .day], from: nextReturn)

        XCTAssertEqual(components.year, 2027)
        XCTAssertEqual(components.month, 1)
        XCTAssertEqual(components.day, 4)
    }

    func testSavedEventWithoutRecurrenceStillDecodes() throws {
        let event = CountdownEvent(
            title: "Existing countdown",
            targetDate: .now,
            recurrence: .yearly
        )
        let encoded = try JSONEncoder().encode(event)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "recurrence")
        let legacyData = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(CountdownEvent.self, from: legacyData)

        XCTAssertEqual(decoded.title, event.title)
        XCTAssertNil(decoded.endDate)
        XCTAssertFalse(decoded.repeatsYearly)
    }

    func testTravelDetailsDescribeFullAndPartialTripsCleanly() {
        let fullTrip = TravelDetails(
            departureAirport: "LHR",
            arrivalAirport: "PMI",
            airline: "British Airways",
            flightNumber: "BA1234",
            finalDestination: "Palma",
            returnAirline: "British Airways",
            returnFlightNumber: "BA4321"
        )
        let originOnly = TravelDetails(
            departureAirport: "LHR",
            arrivalAirport: "",
            airline: "",
            flightNumber: "",
            finalDestination: nil
        )
        let destinationOnly = TravelDetails(
            departureAirport: "",
            arrivalAirport: "",
            airline: "",
            flightNumber: "",
            finalDestination: "Lake District"
        )

        XCTAssertEqual(fullTrip.routeText, "LHR → PMI")
        XCTAssertEqual(fullTrip.flightText, "British Airways BA1234")
        XCTAssertEqual(fullTrip.returnFlightText, "British Airways BA4321")
        XCTAssertEqual(fullTrip.destinationText, "Palma")
        XCTAssertEqual(originOnly.routeText, "From LHR")
        XCTAssertNil(originOnly.flightText)
        XCTAssertNil(originOnly.returnFlightText)
        XCTAssertNil(destinationOnly.routeText)
        XCTAssertEqual(destinationOnly.destinationText, "Lake District")
    }
}
