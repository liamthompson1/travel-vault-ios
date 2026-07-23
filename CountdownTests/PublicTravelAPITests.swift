import XCTest
@testable import Countdown

final class PublicTravelAPITests: XCTestCase {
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
}
