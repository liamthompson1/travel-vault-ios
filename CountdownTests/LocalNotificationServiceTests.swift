import XCTest
@testable import Countdown

final class LocalNotificationServiceTests: XCTestCase {
    func testMilestonesAreScheduledOnDeviceBeforeEvent() async throws {
        let calendar = Calendar.current
        let now = try XCTUnwrap(calendar.date(from: DateComponents(
            year: 2026, month: 7, day: 20, hour: 8
        )))
        let target = try XCTUnwrap(calendar.date(from: DateComponents(
            year: 2026, month: 8, day: 19
        )))
        let event = CountdownEvent(title: "Holiday", targetDate: target)
        let settings = EventNotificationSettings(
            cadence: .milestones,
            hour: 9,
            minute: 0,
            customIntervalDays: 3
        )

        let dates = await LocalNotificationService.shared.notificationDates(
            for: event,
            settings: settings,
            now: now
        )

        XCTAssertEqual(dates.count, 6)
        XCTAssertTrue(dates.allSatisfy { $0 > now })
    }

    func testBudgetAlwaysKeepsFinalReminder() async throws {
        let start = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-20T09:00:00Z"))
        let dates = (1...20).compactMap {
            Calendar(identifier: .gregorian).date(byAdding: .day, value: $0, to: start)
        }

        let selected = await LocalNotificationService.shared.budgetedDates(dates, limit: 5)

        XCTAssertEqual(selected.count, 5)
        XCTAssertEqual(selected.last, dates.last)
    }

    func testGlobalBudgetAllocatesRemindersAcrossEveryEvent() async throws {
        let start = try XCTUnwrap(
            ISO8601DateFormatter().date(from: "2026-07-20T09:00:00Z")
        )
        let calendar = Calendar(identifier: .gregorian)
        let dateGroups = (0..<16).map { eventOffset in
            (1...8).compactMap { reminderOffset in
                calendar.date(
                    byAdding: .day,
                    value: eventOffset + reminderOffset,
                    to: start
                )
            }
        }

        let selected = await LocalNotificationService.shared.fairlyBudgetedDates(
            dateGroups,
            limit: 60
        )

        XCTAssertEqual(selected.flatMap { $0 }.count, 60)
        XCTAssertTrue(selected.allSatisfy { !$0.isEmpty })
        XCTAssertLessThanOrEqual(
            (selected.map(\.count).max() ?? 0) - (selected.map(\.count).min() ?? 0),
            1
        )
        for (original, budgeted) in zip(dateGroups, selected) {
            XCTAssertEqual(budgeted.last, original.last)
        }
    }

    func testGlobalBudgetPrioritisesSoonestEventsWhenEventCountExceedsLimit() async throws {
        let start = try XCTUnwrap(
            ISO8601DateFormatter().date(from: "2026-07-20T09:00:00Z")
        )
        let calendar = Calendar(identifier: .gregorian)
        let dateGroups = (1...61).compactMap { dayOffset in
            calendar.date(byAdding: .day, value: dayOffset, to: start).map { [$0] }
        }

        let selected = await LocalNotificationService.shared.fairlyBudgetedDates(
            dateGroups,
            limit: 60
        )

        XCTAssertEqual(selected.flatMap { $0 }.count, 60)
        XCTAssertTrue(selected.prefix(60).allSatisfy { $0.count == 1 })
        XCTAssertTrue(selected[60].isEmpty)
    }

    func testYearlyCountdownSchedulesAgainstNextOccurrence() async throws {
        let calendar = Calendar.current
        let now = try XCTUnwrap(calendar.date(from: DateComponents(
            year: 2026, month: 7, day: 20, hour: 8
        )))
        let original = try XCTUnwrap(calendar.date(from: DateComponents(
            year: 2024, month: 8, day: 19
        )))
        let event = CountdownEvent(
            title: "Birthday",
            targetDate: original,
            recurrence: .yearly
        )
        let settings = EventNotificationSettings(
            cadence: .milestones,
            hour: 9,
            minute: 0,
            customIntervalDays: 3
        )

        let dates = await LocalNotificationService.shared.notificationDates(
            for: event,
            settings: settings,
            now: now
        )

        XCTAssertFalse(dates.isEmpty)
        XCTAssertEqual(calendar.component(.year, from: dates.last ?? now), 2026)
        XCTAssertTrue(dates.allSatisfy { $0 > now })
    }
}
