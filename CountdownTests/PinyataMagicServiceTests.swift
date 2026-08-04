import UIKit
import XCTest
@testable import Countdown

final class PinyataMagicServiceTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        return calendar
    }

    func testTripNamesUseDestinationDatesAndEmoji() throws {
        let parisStart = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 8, day: 7))
        )
        let parisEnd = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 8, day: 10))
        )
        let icelandStart = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 1))
        )
        let icelandEnd = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 4))
        )

        XCTAssertEqual(
            TripNameSuggester.title(
                destination: "Paris",
                startDate: parisStart,
                endDate: parisEnd,
                calendar: calendar
            ),
            "Paris weekend 🇫🇷"
        )
        XCTAssertEqual(
            TripNameSuggester.title(
                destination: "Iceland",
                startDate: icelandStart,
                endDate: icelandEnd,
                calendar: calendar
            ),
            "Iceland in December 🇮🇸"
        )
    }

    func testTripNamesRecogniseSummerAndSpecialDates() throws {
        let summerStart = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2027, month: 7, day: 1))
        )
        let summerEnd = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2027, month: 7, day: 8))
        )
        let christmasStart = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 23))
        )
        let christmasEnd = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 27))
        )

        XCTAssertEqual(
            TripNameSuggester.title(
                destination: "Mallorca",
                arrivalAirport: "PMI",
                startDate: summerStart,
                endDate: summerEnd,
                calendar: calendar
            ),
            "Mallorca summer 🇪🇸"
        )
        XCTAssertEqual(
            TripNameSuggester.title(
                destination: "New York",
                startDate: christmasStart,
                endDate: christmasEnd,
                calendar: calendar
            ),
            "Christmas in New York 🎄"
        )
    }

    func testTripNamesPreferCityOverLongHotelName() throws {
        let start = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 10, day: 6))
        )
        let end = try XCTUnwrap(
            calendar.date(from: DateComponents(year: 2026, month: 10, day: 13))
        )

        XCTAssertEqual(
            TripNameSuggester.title(
                destination: "Hotel Artemide",
                arrivalCity: "Rome",
                arrivalAirport: "FCO",
                startDate: start,
                endDate: end,
                calendar: calendar
            ),
            "Rome in October 🇮🇹"
        )
    }

    func testDraftWithoutTimeUsesDateOnlyCountdown() throws {
        let draft = PinyataMagicDraft(
            title: "Barcelona",
            category: .holiday,
            startDate: "2027-06-18",
            theme: .ocean
        )

        let event = try draft.event(calendar: calendar)

        XCTAssertFalse(event.includesTime)
        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day, .hour], from: event.targetDate),
            DateComponents(year: 2027, month: 6, day: 18, hour: 0)
        )
        XCTAssertEqual(
            calendar.component(.hour, from: event.nextTargetDate(at: event.targetDate.addingTimeInterval(-60))),
            12,
            "Date-only countdowns should still reach zero at midday."
        )
    }

    func testBirthdayAlwaysRepeatsAndIgnoresGeneratedTime() throws {
        let draft = PinyataMagicDraft(
            title: "Sophie’s birthday",
            category: .birthday,
            startDate: "2027-10-12",
            startTime: "19:45",
            repeatsYearly: false,
            theme: .celebration
        )

        let event = try draft.event(calendar: calendar)

        XCTAssertFalse(event.includesTime)
        XCTAssertEqual(event.recurrence, .yearly)
        XCTAssertNil(event.endDate)
        XCTAssertNil(event.travelDetails)
    }

    func testHolidayCanNeverAccidentallyBecomeYearly() throws {
        let draft = PinyataMagicDraft(
            title: "Barcelona holiday",
            category: .holiday,
            startDate: "2027-06-18",
            repeatsYearly: true,
            theme: .ocean
        )

        let event = try draft.event(calendar: calendar)

        XCTAssertFalse(event.repeatsYearly)
        XCTAssertNil(event.recurrence)
    }

    func testRelativeWeekdayTripUsesTheNextLocalMondayThroughFriday() throws {
        let now = try XCTUnwrap(
            calendar.date(
                from: DateComponents(
                    year: 2026,
                    month: 7,
                    day: 31,
                    hour: 16,
                    minute: 45
                )
            )
        )

        let dates = try XCTUnwrap(
            PinyataTripDateResolver.explicitRange(
                in: "I am going Monday and coming back Friday",
                now: now,
                calendar: calendar
            )
        )

        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.outbound),
            DateComponents(year: 2026, month: 8, day: 3)
        )
        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.inbound),
            DateComponents(year: 2026, month: 8, day: 7)
        )
        XCTAssertEqual(calendar.component(.weekday, from: dates.outbound), 2)
        XCTAssertEqual(calendar.component(.weekday, from: dates.inbound), 6)
    }

    func testDictatedWeekdayTripIgnoresPunctuationAndPronouns() throws {
        let now = try XCTUnwrap(
            calendar.date(
                from: DateComponents(
                    year: 2026,
                    month: 7,
                    day: 31,
                    hour: 16,
                    minute: 45
                )
            )
        )

        let dates = try XCTUnwrap(
            PinyataTripDateResolver.explicitRange(
                in: "I’m going to Paris on Monday, and I’m coming back on Friday.",
                now: now,
                calendar: calendar
            )
        )

        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.outbound),
            DateComponents(year: 2026, month: 8, day: 3)
        )
        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.inbound),
            DateComponents(year: 2026, month: 8, day: 7)
        )
    }

    func testPredictedFlightCannotOverwriteAStatedTripDate() throws {
        let json = #"""
        {
          "flight": {
            "reference": "predicted-flight",
            "code": "BA123",
            "number": "123",
            "carrier": {"code": "BA", "name": "British Airways", "tailfinImage": null},
            "codeshares": []
          },
          "departure": {
            "airport_iata": "LGW", "airport_name": "Gatwick", "city": "London",
            "country": "United Kingdom", "date": "2026-08-02", "time": "09:15",
            "terminal": "S"
          },
          "arrival": {
            "airport_iata": "CDG", "airport_name": "Charles de Gaulle", "city": "Paris",
            "country": "France", "date": "2026-08-02", "time": "11:35",
            "terminal": "2"
          },
          "info": {"elapsed": 80}
        }
        """#
        let flight = try JSONDecoder().decode(
            PublicFlight.self,
            from: Data(json.utf8)
        )
        var draft = PinyataMagicDraft(
            title: "Paris",
            category: .holiday,
            startDate: "2026-08-03",
            theme: .ocean
        )

        draft.selectOutboundFlight(flight, calendar: calendar)

        XCTAssertEqual(draft.startDate, "2026-08-03")
        XCTAssertEqual(draft.startTime, "09:15")
    }

    func testPredictedOutboundAvoidsTheEarliestFlight() {
        let flights = [
            flight(code: "BA101", airline: "British Airways", time: "05:30"),
            flight(code: "BA103", airline: "British Airways", time: "09:35"),
            flight(code: "BA105", airline: "British Airways", time: "15:20")
        ]

        let predicted = PinyataFlightPredictor.outbound(from: flights)

        XCTAssertEqual(predicted?.displayNumber, "BA103")
    }

    func testPredictedReturnKeepsTheLastHolidayDayAndSameAirline() {
        let flights = [
            flight(code: "BA200", airline: "British Airways", time: "06:05"),
            flight(code: "U2202", airline: "easyJet", time: "17:30"),
            flight(code: "BA204", airline: "British Airways", time: "16:20")
        ]

        let predicted = PinyataFlightPredictor.returning(
            from: flights,
            outboundAirline: "British Airways"
        )

        XCTAssertEqual(predicted?.displayNumber, "BA204")
    }

    func testPredictedReturnRejectsDawnSameAirlineForGoodLaterOption() {
        let flights = [
            flight(code: "BA300", airline: "British Airways", time: "06:05"),
            flight(code: "U2302", airline: "easyJet", time: "16:45")
        ]

        let predicted = PinyataFlightPredictor.returning(
            from: flights,
            outboundAirline: "British Airways"
        )

        XCTAssertEqual(predicted?.displayNumber, "U2302")
    }

    func testBookingOCRExtractsFlightNumbersAndAirportRoute() {
        let text = """
        Booking reference QW1234
        LGW -> BCN
        Outbound flight VY 7821
        Return flight VY7820
        """

        let flightNumbers = PinyataBookingResolver.flightNumbers(in: text)
        let airportCodes = PinyataBookingResolver.airportCodes(in: text)

        XCTAssertTrue(flightNumbers.contains("VY7821"))
        XCTAssertTrue(flightNumbers.contains("VY7820"))
        XCTAssertEqual(airportCodes.prefix(2), ["LGW", "BCN"])
    }

    func testBookingOCRMatchesRealFlightAfterUnrelatedBookingReference() {
        let flights = [
            flight(code: "VY7821", airline: "Vueling", time: "09:35")
        ]
        let candidates = PinyataBookingResolver.flightNumbers(
            in: "Booking QW1234 · Flight VY 7821"
        )

        let match = PinyataBookingResolver.matchingFlight(
            numbers: candidates,
            in: flights
        )

        XCTAssertEqual(match?.displayNumber, "VY7821")
        XCTAssertEqual(candidates, ["VY7821"])
    }

    func testBookingOCRDoesNotTreatReferenceOrDateAsFlightNumber() {
        let text = """
        Booking reference QW1234
        London Gatwick to Barcelona
        Vueling
        12 AUG 2026
        Outbound 9:10 AM – 12:20 PM
        """

        XCTAssertTrue(PinyataBookingResolver.flightNumbers(in: text).isEmpty)
    }

    func testBookingOCRKeepsStandaloneFlightNumber() {
        let text = """
        YOUR FLIGHTS
        LGW TO BCN
        Vueling VY 7821
        Outbound 9:10 AM – 12:20 PM
        """

        XCTAssertEqual(
            PinyataBookingResolver.flightNumbers(in: text),
            ["VY7821"]
        )
    }

    func testBookingScreenshotOCRMatchesFlightsFromAirlineAndTimes() async throws {
        let image = UIGraphicsImageRenderer(
            size: CGSize(width: 1_200, height: 1_000)
        ).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1_200, height: 1_000))
            let text = """
            YOUR FLIGHTS
            LGW TO BCN
            Vueling
            Outbound 9:10 AM – 12:20 PM
            Return 6:25 PM – 7:45 PM
            """
            text.draw(
                in: CGRect(x: 70, y: 70, width: 1_060, height: 860),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 54, weight: .semibold),
                    .foregroundColor: UIColor.black
                ]
            )
        }
        let data = try XCTUnwrap(image.pngData())

        let recognized = try await BookingTextExtractor.text(from: data)
        let outbound = PinyataBookingResolver.matchingFlight(
            bookingText: recognized,
            in: [
                flight(
                    code: "VY7001",
                    airline: "Vueling",
                    time: "06:15",
                    arrivalTime: "09:25"
                ),
                flight(
                    code: "VY7821",
                    airline: "Vueling",
                    time: "09:10",
                    arrivalTime: "12:20"
                )
            ]
        )
        let returning = PinyataBookingResolver.matchingFlight(
            bookingText: recognized,
            in: [
                flight(
                    code: "VY7820",
                    airline: "Vueling",
                    time: "18:25",
                    arrivalTime: "19:45"
                ),
                flight(
                    code: "VY7002",
                    airline: "Vueling",
                    time: "21:10",
                    arrivalTime: "22:30"
                )
            ]
        )

        XCTAssertEqual(outbound?.displayNumber, "VY7821", recognized)
        XCTAssertEqual(returning?.displayNumber, "VY7820", recognized)
    }

    func testBookingEvidenceDoesNotChooseBetweenEquallyStrongMatches() {
        let flights = [
            flight(
                code: "VY1001",
                airline: "Vueling",
                time: "09:10",
                arrivalTime: "12:20"
            ),
            flight(
                code: "VY1002",
                airline: "Vueling",
                time: "09:10",
                arrivalTime: "12:20"
            )
        ]

        let match = PinyataBookingResolver.matchingFlight(
            bookingText: "Vueling · 09:10–12:20",
            in: flights
        )

        XCTAssertNil(match)
    }

    func testRelativeWeekdayTripRollsReturnIntoFollowingWeek() throws {
        let now = try XCTUnwrap(
            calendar.date(
                from: DateComponents(year: 2026, month: 7, day: 31)
            )
        )

        let dates = try XCTUnwrap(
            PinyataTripDateResolver.explicitRange(
                in: "Going Friday and coming back Monday",
                now: now,
                calendar: calendar
            )
        )

        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.outbound),
            DateComponents(year: 2026, month: 7, day: 31)
        )
        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.inbound),
            DateComponents(year: 2026, month: 8, day: 3)
        )
    }

    private func flight(
        code: String,
        airline: String,
        time: String,
        arrivalTime: String? = nil
    ) -> PublicFlight {
        PublicFlight(
            flight: .init(
                reference: "test-\(code)",
                code: code,
                number: String(code.drop { $0.isLetter }),
                carrier: .init(
                    code: String(code.prefix { $0.isLetter }),
                    name: airline,
                    tailfinImage: nil
                )
            ),
            departure: .init(
                airportIATA: "CDG",
                airportName: "Charles de Gaulle",
                city: "Paris",
                country: "France",
                date: "2026-08-07",
                time: time,
                terminal: "2"
            ),
            arrival: .init(
                airportIATA: "LGW",
                airportName: "Gatwick",
                city: "London",
                country: "United Kingdom",
                date: "2026-08-07",
                time: arrivalTime ?? time,
                terminal: "S"
            ),
            info: .init(elapsed: 80)
        )
    }

    func testCompactDecemberTripRangeUsesOneNearestFutureYear() throws {
        let now = try XCTUnwrap(
            calendar.date(
                from: DateComponents(
                    year: 2026,
                    month: 7,
                    day: 30,
                    hour: 12
                )
            )
        )

        let dates = try XCTUnwrap(
            PinyataTripDateResolver.explicitRange(
                in: "I am flying to Iceland 1-4 Dec",
                now: now,
                calendar: calendar
            )
        )

        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.outbound),
            DateComponents(year: 2026, month: 12, day: 1)
        )
        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.inbound),
            DateComponents(year: 2026, month: 12, day: 4)
        )
    }

    func testTripRangeOnlyRollsTheReturnYearWhenCrossingNewYear() throws {
        let now = try XCTUnwrap(
            calendar.date(
                from: DateComponents(year: 2026, month: 7, day: 30)
            )
        )

        let dates = try XCTUnwrap(
            PinyataTripDateResolver.explicitRange(
                in: "Iceland 28 Dec - 4 Jan",
                now: now,
                calendar: calendar
            )
        )

        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.outbound),
            DateComponents(year: 2026, month: 12, day: 28)
        )
        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.inbound),
            DateComponents(year: 2027, month: 1, day: 4)
        )
    }

    func testTripRangeAfterItHasPassedMovesBothDatesToNextYear() throws {
        let now = try XCTUnwrap(
            calendar.date(
                from: DateComponents(year: 2026, month: 12, day: 10)
            )
        )

        let dates = try XCTUnwrap(
            PinyataTripDateResolver.explicitRange(
                in: "1 to 4 December",
                now: now,
                calendar: calendar
            )
        )

        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.outbound),
            DateComponents(year: 2027, month: 12, day: 1)
        )
        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.inbound),
            DateComponents(year: 2027, month: 12, day: 4)
        )
    }

    func testTripRangeHonoursAnExplicitYearOnBothDates() throws {
        let now = try XCTUnwrap(
            calendar.date(
                from: DateComponents(year: 2026, month: 7, day: 30)
            )
        )

        let dates = try XCTUnwrap(
            PinyataTripDateResolver.explicitRange(
                in: "December 1st–4th 2028",
                now: now,
                calendar: calendar
            )
        )

        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.outbound),
            DateComponents(year: 2028, month: 12, day: 1)
        )
        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.inbound),
            DateComponents(year: 2028, month: 12, day: 4)
        )
    }

    func testTripRangeUnderstandsMonthWrittenOnTheOutboundOnly() throws {
        let now = try XCTUnwrap(
            calendar.date(
                from: DateComponents(year: 2026, month: 7, day: 30)
            )
        )

        let dates = try XCTUnwrap(
            PinyataTripDateResolver.explicitRange(
                in: "Iceland from 1 Dec to 4th",
                now: now,
                calendar: calendar
            )
        )

        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.outbound),
            DateComponents(year: 2026, month: 12, day: 1)
        )
        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.inbound),
            DateComponents(year: 2026, month: 12, day: 4)
        )
    }

    func testTripRangeUnderstandsNextYearWithoutSplittingTheTrip() throws {
        let now = try XCTUnwrap(
            calendar.date(
                from: DateComponents(year: 2026, month: 7, day: 30)
            )
        )

        let dates = try XCTUnwrap(
            PinyataTripDateResolver.explicitRange(
                in: "December 1st to December 4th next year",
                now: now,
                calendar: calendar
            )
        )

        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.outbound),
            DateComponents(year: 2027, month: 12, day: 1)
        )
        XCTAssertEqual(
            calendar.dateComponents([.year, .month, .day], from: dates.inbound),
            DateComponents(year: 2027, month: 12, day: 4)
        )
    }

    func testInvalidCalendarRangeIsRejectedInsteadOfRollingDates() throws {
        let now = try XCTUnwrap(
            calendar.date(
                from: DateComponents(year: 2026, month: 1, day: 1)
            )
        )

        XCTAssertNil(
            PinyataTripDateResolver.explicitRange(
                in: "30-31 February",
                now: now,
                calendar: calendar
            )
        )
    }

    func testIcelandCannotBeTurnedIntoInventedICNAirport() {
        XCTAssertEqual(
            PinyataTravelResolver.explicitAirportCode(
                "ICN",
                in: "I am flying to Iceland in September"
            ),
            ""
        )
        XCTAssertEqual(
            PinyataTravelResolver.explicitAirportCode(
                "KEF",
                in: "I am flying from LGW to KEF in September"
            ),
            "KEF"
        )
    }

    func testNamedDepartureAirportIsResolvedButAmbiguousCityIsNot() {
        XCTAssertEqual(
            PinyataTravelResolver.departureAirport(
                generatedCode: "LHR",
                input: "Flying from Heathrow to Iceland"
            ),
            "LHR"
        )
        XCTAssertEqual(
            PinyataTravelResolver.departureAirport(
                generatedCode: "LHR",
                input: "Flying from London to Iceland"
            ),
            ""
        )
    }

    func testGatwickToParisOverridesAHallucinatedBarcelonaDestination() {
        let input = "Gatwick to Paris 1-4 Dec"

        XCTAssertEqual(
            PinyataTravelResolver.departureAirport(
                generatedCode: "LGW",
                input: input
            ),
            "LGW"
        )
        XCTAssertEqual(
            PinyataTravelResolver.destination(
                generatedDestination: "Barcelona",
                input: input
            ),
            "Paris"
        )
        XCTAssertTrue(
            PinyataTravelResolver.title(
                "Paris holiday",
                matchesDestination: "Paris"
            )
        )
        XCTAssertFalse(
            PinyataTravelResolver.title(
                "Barcelona holiday",
                matchesDestination: "Paris"
            )
        )
    }

    func testDestinationRouteParsingStopsBeforeNaturalDateLanguage() {
        XCTAssertEqual(
            PinyataTravelResolver.explicitDestination(
                in: "Fly from Gatwick to New York next June"
            ),
            "New York"
        )
        XCTAssertEqual(
            PinyataTravelResolver.explicitDestination(
                in: "Flight to Barcelona, returning seven days later"
            ),
            "Barcelona"
        )
        XCTAssertEqual(
            PinyataTravelResolver.explicitDestination(
                in: "I am flying to Iceland 1-4 Dec"
            ),
            "Iceland"
        )
    }

    func testTravellerFlightMatchesIcelandByVerifiedArrivalMetadata() {
        let flight = PublicFlight(
            flight: .init(
                reference: "fi-471",
                code: "FI471",
                number: "471",
                carrier: .init(
                    code: "FI",
                    name: "Icelandair",
                    tailfinImage: nil
                )
            ),
            departure: .init(
                airportIATA: "LGW",
                airportName: "Gatwick",
                city: "London",
                country: "United Kingdom",
                date: "2027-09-10",
                time: "13:05",
                terminal: "N"
            ),
            arrival: .init(
                airportIATA: "KEF",
                airportName: "Keflavík International",
                city: "Reykjavík",
                country: "Iceland",
                date: "2027-09-10",
                time: "15:20",
                terminal: nil
            ),
            info: .init(elapsed: 195)
        )

        XCTAssertTrue(
            PinyataTravelResolver.flight(
                flight,
                matchesDestination: "Iceland"
            )
        )
        XCTAssertFalse(
            PinyataTravelResolver.flight(
                flight,
                matchesDestination: "Icheon"
            )
        )
    }

    func testTripFieldsAreNormalizedWithoutInventingMissingValues() throws {
        let draft = PinyataMagicDraft(
            title: "Rome",
            category: .holiday,
            startDate: "2027-04-03",
            endDate: "2027-04-10",
            theme: .sunset,
            departureAirport: " lhr ",
            arrivalAirport: "fco",
            outboundFlight: "ba 552",
            outboundFlightReference: "outbound-ref",
            returnAirline: "British Airways",
            returnFlight: "ba 553",
            returnFlightReference: "return-ref",
            destination: "Hotel Artemide"
        )

        let event = try draft.event(calendar: calendar)

        XCTAssertEqual(event.travelDetails?.departureAirport, "LHR")
        XCTAssertEqual(event.travelDetails?.arrivalAirport, "FCO")
        XCTAssertEqual(event.travelDetails?.flightNumber, "BA552")
        XCTAssertEqual(event.travelDetails?.airline, "")
        XCTAssertEqual(event.travelDetails?.finalDestination, "Hotel Artemide")
        XCTAssertEqual(event.travelDetails?.flightReference, "outbound-ref")
        XCTAssertEqual(event.travelDetails?.inboundFlightReference, "return-ref")
    }

    func testEndDateBeforeStartIsDropped() throws {
        let draft = PinyataMagicDraft(
            title: "Trip",
            category: .holiday,
            startDate: "2027-07-20",
            endDate: "2027-07-10",
            theme: .lagoon
        )

        XCTAssertNil(try draft.event(calendar: calendar).endDate)
    }

    func testEditPreservesIdentityPhotoAndHolidayExtrasLink() throws {
        let original = CountdownEvent(
            id: UUID(),
            title: "Paris",
            targetDate: calendar.date(from: DateComponents(year: 2027, month: 3, day: 1))!,
            category: .holiday,
            imageFilename: "photo.jpg",
            createdAt: Date(timeIntervalSince1970: 123),
            holidayExtrasTripID: "trip-123",
            holidayExtrasAccountEmail: "person@example.com",
            holidayExtrasLinkedAt: Date(timeIntervalSince1970: 456)
        )
        var draft = PinyataMagicDraft(event: original, calendar: calendar)
        draft.title = "Paris weekend"
        draft.startDate = "2027-03-08"

        let edited = try draft.event(preserving: original, calendar: calendar)

        XCTAssertEqual(edited.id, original.id)
        XCTAssertEqual(edited.createdAt, original.createdAt)
        XCTAssertEqual(edited.imageFilename, "photo.jpg")
        XCTAssertEqual(edited.holidayExtrasTripID, "trip-123")
        XCTAssertEqual(edited.holidayExtrasAccountEmail, "person@example.com")
        XCTAssertEqual(edited.holidayExtrasLinkedAt, original.holidayExtrasLinkedAt)
    }

    func testChangePreviewOnlyIncludesActualChanges() throws {
        let original = CountdownEvent(
            title: "Glastonbury",
            targetDate: calendar.date(from: DateComponents(year: 2027, month: 6, day: 23))!,
            category: .festival,
            theme: .violet,
            notificationSettings: .off
        )
        var draft = PinyataMagicDraft(event: original, calendar: calendar)
        draft.notificationSettings = EventNotificationSettings(
            cadence: .weekly,
            hour: 18,
            minute: 30,
            customIntervalDays: 3
        )

        let changes = try draft.changes(from: original, calendar: calendar)

        XCTAssertEqual(changes, [
            PinyataMagicChange(label: "Reminders", before: "Off", after: "Weekly")
        ])
    }

    func testSmartReminderFallbackCreatesAnEnabledSchedule() throws {
        let now = try XCTUnwrap(
            calendar.date(
                from: DateComponents(year: 2026, month: 7, day: 31)
            )
        )
        let eventDate = try XCTUnwrap(
            calendar.date(
                from: DateComponents(year: 2026, month: 12, day: 1)
            )
        )

        let settings = PinyataReminderResolver.schedule(
            generated: .off,
            input: "Gatwick to Paris 1-4 Dec",
            eventDate: eventDate,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(settings.cadence, .milestones)
        XCTAssertEqual(settings.hour, 9)
        XCTAssertTrue(settings.isEnabled)
    }

    func testExplicitNoRemindersOverridesTheSmartSchedule() throws {
        let now = try XCTUnwrap(
            calendar.date(
                from: DateComponents(year: 2026, month: 7, day: 31)
            )
        )
        let eventDate = try XCTUnwrap(
            calendar.date(
                from: DateComponents(year: 2026, month: 12, day: 1)
            )
        )

        let settings = PinyataReminderResolver.schedule(
            generated: EventNotificationSettings(
                cadence: .weekly,
                hour: 18,
                minute: 30,
                customIntervalDays: 3
            ),
            input: "Gatwick to Paris, no reminders",
            eventDate: eventDate,
            now: now,
            calendar: calendar
        )

        XCTAssertEqual(settings, .off)
    }

    func testPredictedFlightsRemainClearlyMarkedOnTheSavedEvent() throws {
        let draft = PinyataMagicDraft(
            title: "Paris holiday",
            category: .holiday,
            startDate: "2026-12-01",
            endDate: "2026-12-04",
            theme: .ocean,
            departureAirport: "LGW",
            arrivalAirport: "CDG",
            airline: "Air France",
            outboundFlight: "AF1381",
            outboundFlightReference: "outbound-ref",
            returnAirline: "Air France",
            returnFlight: "AF1180",
            returnFlightReference: "return-ref",
            destination: "Paris",
            flightVerification: .predicted
        )

        let event = try draft.event(calendar: calendar)
        XCTAssertEqual(event.travelDetails?.flightsArePredicted, true)

        let restored = PinyataMagicDraft(event: event, calendar: calendar)
        XCTAssertEqual(restored.flightVerification, .predicted)
    }

    func testInvalidGeneratedDateFailsBeforeSaving() {
        let draft = PinyataMagicDraft(
            title: "Mystery",
            category: .other,
            startDate: "next-ish Tuesday",
            theme: .ocean
        )

        XCTAssertThrowsError(try draft.event(calendar: calendar)) { error in
            XCTAssertEqual(error as? PinyataMagicError, .invalidDate)
        }
    }
}
