import XCTest
@testable import Countdown

@MainActor
final class RecentFlightSelectionStoreTests: XCTestCase {
    func testRecentsAreOrderedDeduplicatedAndLimitedPerRoute() {
        let suiteName = "RecentFlightSelectionStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentFlightSelectionStore(defaults: defaults)

        for code in ["BA1", "BA2", "BA3", "BA4", "BA5", "BA6", "BA3"] {
            store.record(code: code, origin: "lhr", direction: "outbound")
        }

        XCTAssertEqual(
            store.recentCodes(origin: "LHR", direction: "outbound"),
            ["BA3", "BA6", "BA5", "BA4", "BA2"]
        )
        XCTAssertEqual(
            store.recentCodes(origin: "PMI", direction: "return"),
            []
        )
    }

    func testRecentsAreSeparateForEachHolidayExtrasAccount() {
        let suiteName = "RecentFlightSelectionStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentFlightSelectionStore(defaults: defaults)

        store.configure(userKey: "first@example.com")
        store.record(code: "BA1234", origin: "LHR", direction: "outbound")

        store.configure(userKey: "second@example.com")
        XCTAssertTrue(store.recentCodes(origin: "LHR", direction: "outbound").isEmpty)
        store.record(code: "BA5678", origin: "LHR", direction: "outbound")

        store.configure(userKey: " FIRST@example.com ")
        XCTAssertEqual(
            store.recentCodes(origin: "LHR", direction: "outbound"),
            ["BA1234"]
        )
    }

    func testRemoveAndClearOnlyAffectTheSelectedRoute() {
        let suiteName = "RecentFlightSelectionStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentFlightSelectionStore(defaults: defaults)

        store.record(code: "BA1234", origin: "LHR", direction: "outbound")
        store.record(code: "BA4321", origin: "PMI", direction: "return")
        store.remove(code: "ba1234", origin: "LHR", direction: "outbound")

        XCTAssertTrue(store.recentCodes(origin: "LHR", direction: "outbound").isEmpty)
        XCTAssertEqual(
            store.recentCodes(origin: "PMI", direction: "return"),
            ["BA4321"]
        )

        store.clear(origin: "PMI", direction: "return")
        XCTAssertTrue(store.recentCodes(origin: "PMI", direction: "return").isEmpty)
    }
}
