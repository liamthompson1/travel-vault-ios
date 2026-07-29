import XCTest
@testable import Countdown

final class HolidayExtrasAppLinkTests: XCTestCase {
    func testTripURLUsesProductionHolidayExtrasRouteAndEncodesTheID() throws {
        let url = try XCTUnwrap(HolidayExtrasAppLink.tripURL(id: "trip id/123"))

        XCTAssertEqual(url.scheme, "heha")
        XCTAssertEqual(url.host, "trips")
        XCTAssertEqual(url.path, "/trip id/123")
        XCTAssertTrue(url.absoluteString.contains("trip%20id%2F123"))
    }

    func testBlankTripIDCannotCreateADeepLink() {
        XCTAssertNil(HolidayExtrasAppLink.tripURL(id: "   "))
    }
}
