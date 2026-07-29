import XCTest
@testable import Countdown

final class PublicTravelAPITests: XCTestCase {
    private let endpoint = URL(string: "https://example.test/traveller/graphql")!

    func testFlightSearchDateKeepsTheSelectedLocalCalendarDay() throws {
        var berlinCalendar = Calendar(identifier: .gregorian)
        berlinCalendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        let selectedMidnight = try XCTUnwrap(
            berlinCalendar.date(from: DateComponents(year: 2026, month: 7, day: 29))
        )

        XCTAssertEqual(
            PublicTravelDateFormatter.string(from: selectedMidnight, calendar: berlinCalendar),
            "2026-07-29"
        )
    }

    func testFirstFlightLookupRetriesATransientFailureAndSucceeds() async throws {
        let attempts = FlightRequestCounter()
        let endpoint = endpoint
        let api = PublicTravelAPI(
            travellerEndpoint: endpoint,
            travellerAPIKey: "test-key",
            retryDelays: [.zero]
        ) { request in
            XCTAssertEqual(request.value(forHTTPHeaderField: "X-Apikey"), "test-key")
            let attempt = attempts.increment()
            if attempt == 1 {
                return (
                    Data(#"{"errors":[{"message":"Temporarily unavailable"}]}"#.utf8),
                    Self.httpResponse(url: endpoint, status: 503)
                )
            }
            return (
                Self.travellerFlightResponse,
                Self.httpResponse(url: endpoint, status: 200)
            )
        }

        let flights = try await api.searchFlights(
            origin: " lhr ",
            departureDate: Date(timeIntervalSince1970: 1_785_888_000)
        )

        XCTAssertEqual(attempts.value, 2)
        XCTAssertEqual(flights.first?.displayNumber, "BA1234")
    }

    func testPrefetchAndVisibleLookupShareOneNetworkRequest() async throws {
        let attempts = FlightRequestCounter()
        let endpoint = endpoint
        let api = PublicTravelAPI(
            travellerEndpoint: endpoint,
            travellerAPIKey: "test-key",
            retryDelays: []
        ) { _ in
            attempts.increment()
            try await Task.sleep(for: .milliseconds(100))
            return (
                Self.travellerFlightResponse,
                Self.httpResponse(url: endpoint, status: 200)
            )
        }
        let date = Date(timeIntervalSince1970: 1_785_888_000)

        async let prefetched = api.searchFlights(origin: "LHR", departureDate: date)
        async let visible = api.searchFlights(origin: "LHR", departureDate: date)
        let (prefetchedFlights, visibleFlights) = try await (prefetched, visible)

        XCTAssertEqual(attempts.value, 1)
        XCTAssertEqual(prefetchedFlights, visibleFlights)
        XCTAssertEqual(visibleFlights.first?.displayNumber, "BA1234")
    }

    func testFailedLookupIsNotCachedAsNoFlights() async throws {
        let attempts = FlightRequestCounter()
        let endpoint = endpoint
        let api = PublicTravelAPI(
            travellerEndpoint: endpoint,
            travellerAPIKey: "test-key",
            retryDelays: []
        ) { _ in
            if attempts.increment() == 1 {
                throw URLError(.notConnectedToInternet)
            }
            return (
                Self.travellerFlightResponse,
                Self.httpResponse(url: endpoint, status: 200)
            )
        }
        let date = Date(timeIntervalSince1970: 1_785_888_000)

        do {
            _ = try await api.searchFlights(origin: "LHR", departureDate: date)
            XCTFail("Expected the first transport attempt to fail")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .notConnectedToInternet)
        }

        let flights = try await api.searchFlights(origin: "LHR", departureDate: date)
        XCTAssertEqual(attempts.value, 2)
        XCTAssertEqual(flights.first?.displayNumber, "BA1234")
    }

    func testRealProductionFlightLookupReturnsFlightsOnFirstCall() async throws {
        guard ProcessInfo.processInfo.environment["COUNTDOWN_REAL_PROD_FLIGHTS"] == "1" else {
            throw XCTSkip("Opt-in production flight lookup")
        }
        let date = try XCTUnwrap(
            Calendar.current.date(byAdding: .day, value: 14, to: .now)
        )

        let flights = try await PublicTravelAPI.shared.searchFlights(
            origin: "LHR",
            departureDate: date
        )

        XCTAssertFalse(flights.isEmpty, "The first production lookup returned no flights")
        XCTAssertTrue(flights.allSatisfy { $0.departure.airportIATA == "LHR" })
    }

    func testAnonymousFlightResponseDecodes() throws {
        let json = #"""
        [{
          "flight": {
            "reference": "flight-1",
            "code": "U28523",
            "number": "8523",
            "carrier": {"code": "U2", "name": "easyJet", "tailfinImage": null}
          },
          "departure": {
            "airport_iata": "LGW", "city": "London", "country": "UK",
            "date": "2026-08-15", "time": "05:20", "terminal": "N"
          },
          "arrival": {
            "airport_iata": "OPO", "city": "Porto", "country": "Portugal",
            "date": "2026-08-15", "time": "07:45", "terminal": ""
          },
          "info": {"elapsed": 145}
        }]
        """#

        let flights = try JSONDecoder().decode([PublicFlight].self, from: Data(json.utf8))

        XCTAssertEqual(flights.first?.arrival.city, "Porto")
        XCTAssertEqual(flights.first?.displayNumber, "U28523")
        XCTAssertNotNil(flights.first?.departureDateValue)
    }

    func testPublicDestinationResponseDecodes() throws {
        let json = #"""
        {"results":[{
          "airport":"PMI", "name":"Port d’Alcudia", "code":"71158226",
          "locationType":"TTI", "source":"popular", "lat":39.8, "lng":3.1,
          "driveMinutes":40, "id":"71158226"
        }]}
        """#

        let response = try JSONDecoder().decode(DestinationResponse.self, from: Data(json.utf8))

        XCTAssertEqual(response.results.first?.displayName, "Port d’Alcudia")
        XCTAssertEqual(response.results.first?.driveMinutes, 40)
    }

    private static let travellerFlightResponse = Data(#"""
    {
      "data": {
        "flights": [{
          "reference": "flight-reference-1",
          "code": "BA1234",
          "carrier": {
            "iata": "BA",
            "name": "British Airways",
            "tailfinImage": null
          },
          "alternativeCodes": [],
          "departureSchedule": {
            "date": "2026-08-03",
            "time": "09:20"
          },
          "departureTerminal": "5",
          "departureLocation": {
            "iata": "LHR",
            "name": "London Heathrow",
            "cityName": "London"
          },
          "arrivalSchedule": {
            "date": "2026-08-03",
            "time": "12:45"
          },
          "arrivalTerminal": null,
          "arrivalLocation": {
            "iata": "PMI",
            "name": "Palma de Mallorca",
            "cityName": "Palma"
          },
          "meta": {
            "durationMins": 145
          }
        }]
      }
    }
    """#.utf8)

    private static func httpResponse(url: URL, status: Int) -> HTTPURLResponse {
        HTTPURLResponse(
            url: url,
            statusCode: status,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!
    }
}

private final class FlightRequestCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int {
        lock.withLock { count }
    }

    @discardableResult
    func increment() -> Int {
        lock.withLock {
            count += 1
            return count
        }
    }
}
