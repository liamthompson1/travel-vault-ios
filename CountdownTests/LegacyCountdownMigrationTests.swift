import XCTest
@testable import Countdown

final class LegacyCountdownMigrationTests: XCTestCase {
    func testHive223GeneratedFixtureDecodesLegacyCountdown() throws {
        let data = try Data(contentsOf: fixtureURL("hive-countdown-storage.hive"))

        let result = try LegacyHiveCountdownReader().decode(data)

        XCTAssertFalse(result.stoppedAtInvalidFrame)
        XCTAssertEqual(result.discardedValueCount, 0)
        XCTAssertEqual(
            result.countdowns,
            [
                LegacyHiveCountdownRecord(
                    id: "fixture-trip",
                    title: "Fixture holiday",
                    type: "trip",
                    startDate: Date(timeIntervalSince1970: 2_066_895_000),
                    imageFilename: "fixture-photo.jpg"
                )
            ]
        )
    }

    func testDartGeneratedLocalJSONDateUsesDeviceTimeZone() throws {
        let json = try String(
            contentsOf: fixtureURL("legacy-countdowns.json"),
            encoding: .utf8
        )
        let timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/London"))

        let countdowns = LegacyCountdownMigration.decodeJSON(
            json,
            timeZone: timeZone
        )

        let countdown = try XCTUnwrap(countdowns.first)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        XCTAssertEqual(
            calendar.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: countdown.targetDate
            ),
            DateComponents(
                year: 2035,
                month: 7,
                day: 1,
                hour: 9,
                minute: 30,
                second: 0
            )
        )
    }

    func testStrictJSONRejectsWholeSourceWhenAnyDateIsInvalid() {
        let json = """
        [
          {
            "id": "valid",
            "title": "Valid holiday",
            "type": "trip",
            "startTime": "2035-07-01 09:30:00.000"
          },
          {
            "id": "invalid",
            "title": "Invalid holiday",
            "type": "trip",
            "startTime": "not-a-date"
          }
        ]
        """

        XCTAssertNil(LegacyCountdownMigration.decodeJSONStrict(json))
    }

    func testHiveDecoderReadsLatestCountdownFrameAndPhotoFilename() throws {
        let initial = HiveFixture.countdownFrame(
            key: "legacy-id",
            id: "legacy-id",
            title: "Old title",
            type: 0,
            startMilliseconds: 1_800_000_000_000,
            imageFilename: nil
        )
        let updated = HiveFixture.countdownFrame(
            key: "legacy-id",
            id: "legacy-id",
            title: "Updated holiday",
            type: 0,
            startMilliseconds: 1_800_000_000_000,
            imageFilename: "/old/container/holiday.jpg"
        )

        let result = try LegacyHiveCountdownReader().decode(initial + updated)

        XCTAssertEqual(result.validFrameCount, 2)
        XCTAssertFalse(result.stoppedAtInvalidFrame)
        XCTAssertEqual(
            result.countdowns,
            [
                LegacyHiveCountdownRecord(
                    id: "legacy-id",
                    title: "Updated holiday",
                    type: "trip",
                    startDate: Date(timeIntervalSince1970: 1_800_000_000),
                    imageFilename: "holiday.jpg"
                )
            ]
        )
    }

    func testHiveDecoderHonoursDeletionFrames() throws {
        let countdown = HiveFixture.countdownFrame(
            key: "legacy-id",
            id: "legacy-id",
            title: "Deleted holiday",
            type: 0,
            startMilliseconds: 1_800_000_000_000,
            imageFilename: "holiday.jpg"
        )
        let deletion = HiveFixture.deletionFrame(key: "legacy-id")

        let result = try LegacyHiveCountdownReader().decode(countdown + deletion)

        XCTAssertEqual(result.validFrameCount, 2)
        XCTAssertTrue(result.countdowns.isEmpty)
    }

    func testHiveDecoderReportsLiveValuesThatDoNotMatchCountdownSchema() throws {
        let result = try LegacyHiveCountdownReader().decode(
            HiveFixture.nonCountdownFrame(key: "unexpected")
        )

        XCTAssertEqual(result.validFrameCount, 1)
        XCTAssertEqual(result.discardedValueCount, 1)
        XCTAssertTrue(result.countdowns.isEmpty)
    }

    func testHiveDecoderKeepsValidFramesBeforeTruncatedTail() throws {
        let countdown = HiveFixture.countdownFrame(
            key: "legacy-id",
            id: "legacy-id",
            title: "Holiday",
            type: 0,
            startMilliseconds: 1_800_000_000_000,
            imageFilename: nil
        )

        let result = try LegacyHiveCountdownReader().decode(countdown + Data([0x10, 0x00]))

        XCTAssertEqual(result.countdowns.count, 1)
        XCTAssertTrue(result.stoppedAtInvalidFrame)
    }

    func testJSONAndHiveRecordsMergeWithoutDuplicates() throws {
        let json = """
        [
          {
            "id": "shared-id",
            "title": "JSON title",
            "type": "birthday",
            "startTime": "2030-05-20 00:00:00.000Z",
            "formattedTime": ""
          }
        ]
        """
        let jsonCountdowns = LegacyCountdownMigration.decodeJSON(json)
        let hiveDate = try XCTUnwrap(
            ISO8601DateFormatter().date(from: "2031-01-01T10:30:00Z")
        )
        let hiveCountdowns = [
            LegacyHiveCountdownRecord(
                id: "shared-id",
                title: "Hive title",
                type: "trip",
                startDate: hiveDate,
                imageFilename: "birthday.jpg"
            ),
            LegacyHiveCountdownRecord(
                id: "hive-only",
                title: "Hive only",
                type: "concert",
                startDate: hiveDate,
                imageFilename: nil
            )
        ]

        let merged = LegacyCountdownMigration.merge(
            jsonCountdowns: jsonCountdowns,
            hiveCountdowns: hiveCountdowns
        )

        XCTAssertEqual(merged.count, 2)
        let shared = try XCTUnwrap(merged.first { $0.id == "shared-id" })
        XCTAssertEqual(shared.title, "JSON title")
        XCTAssertEqual(shared.type, "birthday")
        XCTAssertEqual(shared.imageFilename, "birthday.jpg")
        XCTAssertNotEqual(shared.targetDate, hiveDate)
        XCTAssertNotNil(merged.first { $0.id == "hive-only" })
    }

    func testEventConversionPreservesPastAndFeaturesFirstUpcomingEvent() throws {
        let now = try XCTUnwrap(
            ISO8601DateFormatter().date(from: "2030-01-01T10:00:00Z")
        )
        let midnight = try XCTUnwrap(
            ISO8601DateFormatter().date(from: "2030-02-01T00:00:00Z")
        )
        let preciseTime = try XCTUnwrap(
            ISO8601DateFormatter().date(from: "2030-03-01T18:30:00Z")
        )
        let past = try XCTUnwrap(
            ISO8601DateFormatter().date(from: "2029-12-01T00:00:00Z")
        )
        let countdowns = [
            LegacyCountdown(
                id: "festival",
                title: "Concert",
                type: "concert",
                targetDate: preciseTime,
                imageFilename: nil
            ),
            LegacyCountdown(
                id: "holiday",
                title: "Holiday",
                type: "trip",
                targetDate: midnight,
                imageFilename: nil
            ),
            LegacyCountdown(
                id: "past",
                title: "Past",
                type: "other",
                targetDate: past,
                imageFilename: nil
            )
        ]

        let events = LegacyCountdownMigration.makeEvents(from: countdowns, now: now)

        XCTAssertEqual(events.count, 3)
        XCTAssertEqual(events[0].title, "Past")
        XCTAssertTrue(events[0].isPast(at: now))
        XCTAssertFalse(events[0].isFeatured)
        XCTAssertEqual(events[1].title, "Holiday")
        XCTAssertEqual(events[1].category, .holiday)
        XCTAssertEqual(events[1].theme, .ocean)
        XCTAssertFalse(events[1].includesTime)
        XCTAssertTrue(events[1].isFeatured)
        XCTAssertEqual(events[2].category, .festival)
        XCTAssertEqual(events[2].theme, .sunset)
        XCTAssertTrue(events[2].includesTime)
        XCTAssertFalse(events[2].isFeatured)
    }

    func testPastBirthdayMigratesAsAnUpcomingYearlyCountdown() throws {
        let now = try XCTUnwrap(
            ISO8601DateFormatter().date(from: "2030-08-06T10:00:00Z")
        )
        let birthday = try XCTUnwrap(
            ISO8601DateFormatter().date(from: "2029-02-01T00:00:00Z")
        )

        let events = LegacyCountdownMigration.makeEvents(
            from: [
                LegacyCountdown(
                    id: "birthday",
                    title: "Birthday",
                    type: "birthday",
                    targetDate: birthday,
                    imageFilename: nil
                )
            ],
            now: now
        )

        let event = try XCTUnwrap(events.first)
        XCTAssertTrue(event.repeatsYearly)
        XCTAssertFalse(event.isPast(at: now))
        XCTAssertTrue(event.isFeatured)
    }

    func testMigrationRunsOnlyForEmptyNativeStorage() {
        XCTAssertTrue(
            LegacyCountdownMigration.shouldRun(
                for: [],
                didInitializeNativeStorage: false
            )
        )
        XCTAssertFalse(
            LegacyCountdownMigration.shouldRun(
                for: [],
                didInitializeNativeStorage: true
            )
        )
        XCTAssertFalse(
            LegacyCountdownMigration.shouldRun(
                for: [CountdownEvent(title: "Native", targetDate: .now)],
                didInitializeNativeStorage: false
            )
        )
    }

    func testMigrationFailureSuppressesSampleSoNextLaunchCanRetry() {
        XCTAssertFalse(
            EventStore.shouldCreateSample(
                events: [],
                didInitializeNativeStorage: false,
                migrationOutcome: .failed(reason: .hiveReadFailed)
            )
        )
    }

    func testNoLegacyDataStillCreatesWelcomeSample() {
        XCTAssertTrue(
            EventStore.shouldCreateSample(
                events: [],
                didInitializeNativeStorage: false,
                migrationOutcome: .noLegacyData(hiveDiscardedCount: 0)
            )
        )
    }

    func testExistingOrInitializedStorageNeverCreatesWelcomeSample() {
        XCTAssertFalse(
            EventStore.shouldCreateSample(
                events: [CountdownEvent(title: "Native", targetDate: .now)],
                didInitializeNativeStorage: false,
                migrationOutcome: nil
            )
        )
        XCTAssertFalse(
            EventStore.shouldCreateSample(
                events: [],
                didInitializeNativeStorage: true,
                migrationOutcome: nil
            )
        )
    }

    private func fixtureURL(_ filename: String) -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/LegacyFlutter")
            .appendingPathComponent(filename)
    }
}

private enum HiveFixture {
    static func countdownFrame(
        key: String,
        id: String,
        title: String,
        type: UInt8,
        startMilliseconds: Int64,
        imageFilename: String?
    ) -> Data {
        var value = Data([33]) // CountdownCache adapter: type ID 1 + Hive's 32 offset
        value.appendByte(imageFilename == nil ? 4 : 5)
        value.appendField(0) { $0.appendHiveString(id) }
        value.appendField(1) { $0.appendHiveString(title) }
        value.appendField(2) {
            $0.appendByte(34) // CountdownTypeCache adapter: type ID 2 + 32
            $0.appendByte(type)
        }
        value.appendField(3) {
            $0.appendByte(1)
            $0.appendDouble(Double(startMilliseconds))
        }
        if let imageFilename {
            value.appendField(6) { $0.appendHiveString(imageFilename) }
        }
        return frame(key: key, value: value)
    }

    static func deletionFrame(key: String) -> Data {
        frame(key: key, value: nil)
    }

    static func nonCountdownFrame(key: String) -> Data {
        var value = Data()
        value.appendHiveString("unexpected-value")
        return frame(key: key, value: value)
    }

    private static func frame(key: String, value: Data?) -> Data {
        var frame = Data(repeating: 0, count: 4)
        frame.appendByte(1)
        let keyData = Data(key.utf8)
        frame.appendByte(UInt8(keyData.count))
        frame.append(keyData)
        if let value { frame.append(value) }

        let frameLength = UInt32(frame.count + 4)
        frame.replaceSubrange(0..<4, with: frameLength.littleEndianData)
        frame.appendUInt32(crc32(frame))
        return frame
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var crc = UInt32.max
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = (crc & 1) == 1
                    ? (crc >> 1) ^ 0xEDB8_8320
                    : crc >> 1
            }
        }
        return crc ^ UInt32.max
    }
}

private extension Data {
    mutating func appendByte(_ value: UInt8) {
        append(contentsOf: [value])
    }

    mutating func appendUInt32(_ value: UInt32) {
        append(value.littleEndianData)
    }

    mutating func appendDouble(_ value: Double) {
        var bits = value.bitPattern.littleEndian
        Swift.withUnsafeBytes(of: &bits) { append(contentsOf: $0) }
    }

    mutating func appendHiveString(_ value: String) {
        appendByte(4)
        let bytes = Data(value.utf8)
        appendUInt32(UInt32(bytes.count))
        append(bytes)
    }

    mutating func appendField(_ id: UInt8, value: (inout Data) -> Void) {
        appendByte(id)
        value(&self)
    }
}

private extension UInt32 {
    var littleEndianData: Data {
        var value = littleEndian
        return Swift.withUnsafeBytes(of: &value) { Data($0) }
    }
}
