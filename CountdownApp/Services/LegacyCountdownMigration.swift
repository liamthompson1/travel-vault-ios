import Foundation

struct LegacyCountdown: Equatable, Sendable {
    let id: String
    let title: String
    let type: String
    let targetDate: Date
    var imageFilename: String?
}

enum LegacyCountdownMigrationFailure: String, Equatable, Sendable {
    case appGroupUnavailable = "app-group-unavailable"
    case invalidJSON = "invalid-json"
    case hiveLocationUnavailable = "hive-location-unavailable"
    case hiveReadFailed = "hive-read-failed"
    case hiveDecodeFailed = "hive-decode-failed"
    case eventSaveFailed = "event-save-failed"
}

enum LegacyCountdownMigrationOutcome: Equatable, Sendable {
    case notRequired
    case noLegacyData(hiveDiscardedCount: Int)
    case migrated(
        count: Int,
        jsonCount: Int,
        hiveCount: Int,
        hiveDiscardedCount: Int,
        photoCount: Int
    )
    case failed(reason: LegacyCountdownMigrationFailure)
}

enum LegacyCountdownLoadResult: Equatable, Sendable {
    case noLegacyData(hiveDiscardedCount: Int)
    case countdowns(
        [LegacyCountdown],
        jsonCount: Int,
        hiveCount: Int,
        hiveDiscardedCount: Int
    )
    case failed(reason: LegacyCountdownMigrationFailure)
}

struct LegacyCountdownMigration {
    private static let countdownsKey = "countdowns"

    private let loadLegacyCountdowns: () -> LegacyCountdownLoadResult

    private struct LegacyJSONCountdown: Decodable {
        let id: String
        let title: String
        let type: String
        let startTime: String
    }

    init(
        loadLegacyCountdowns: (() -> LegacyCountdownLoadResult)? = nil
    ) {
        self.loadLegacyCountdowns = loadLegacyCountdowns
            ?? Self.loadLegacyCountdownsFromDevice
    }

    static func shouldRun(
        for events: [CountdownEvent],
        didInitializeNativeStorage: Bool
    ) -> Bool {
        events.isEmpty && !didInitializeNativeStorage
    }

    func migrate(
        into existingEvents: inout [CountdownEvent],
        storage: SharedEventStorage,
        now: Date = .now
    ) -> LegacyCountdownMigrationOutcome {
        guard Self.shouldRun(
            for: existingEvents,
            didInitializeNativeStorage: storage.didCreateInitialEvent
        ) else { return .notRequired }

        let loadedCountdowns: [LegacyCountdown]
        let jsonCount: Int
        let hiveCount: Int
        let hiveDiscardedCount: Int
        switch loadLegacyCountdowns() {
        case let .failed(reason):
            return .failed(reason: reason)
        case let .noLegacyData(discardedCount):
            return .noLegacyData(hiveDiscardedCount: discardedCount)
        case let .countdowns(
            countdowns,
            loadedJSONCount,
            loadedHiveCount,
            discardedCount
        ):
            loadedCountdowns = countdowns
            jsonCount = loadedJSONCount
            hiveCount = loadedHiveCount
            hiveDiscardedCount = discardedCount
        }

        let countdowns = loadedCountdowns.sorted {
            if $0.targetDate == $1.targetDate { return $0.id < $1.id }
            return $0.targetDate < $1.targetDate
        }

        guard !countdowns.isEmpty else {
            return .noLegacyData(hiveDiscardedCount: hiveDiscardedCount)
        }

        var importedEvents: [CountdownEvent] = []
        var savedImageFilenames: [String] = []
        let featuredIndex = Self.featuredIndex(in: countdowns, now: now)
        importedEvents.reserveCapacity(countdowns.count)

        for (index, countdown) in countdowns.enumerated() {
            let eventID = UUID()
            var event = Self.makeEvent(
                from: countdown,
                id: eventID,
                isFeatured: index == featuredIndex
            )

            if let imageData = Self.legacyImageData(named: countdown.imageFilename),
               let filename = try? storage.saveImage(imageData, for: eventID) {
                event.imageFilename = filename
                savedImageFilenames.append(filename)
            }
            importedEvents.append(event)
        }

        do {
            try storage.saveEvents(importedEvents)
            existingEvents = importedEvents
            return .migrated(
                count: importedEvents.count,
                jsonCount: jsonCount,
                hiveCount: hiveCount,
                hiveDiscardedCount: hiveDiscardedCount,
                photoCount: savedImageFilenames.count
            )
        } catch {
            for filename in savedImageFilenames {
                storage.deleteImage(named: filename)
            }
            return .failed(reason: .eventSaveFailed)
        }
    }

    private static func loadLegacyCountdownsFromDevice() -> LegacyCountdownLoadResult {
        guard let defaults = UserDefaults(
            suiteName: SharedEventStorage.appGroupIdentifier
        ) else { return .failed(reason: .appGroupUnavailable) }

        let jsonCountdowns: [LegacyCountdown]
        if let storedJSON = defaults.object(forKey: countdownsKey) {
            guard let json = storedJSON as? String,
                  let decoded = decodeJSONStrict(json) else {
                return .failed(reason: .invalidJSON)
            }
            jsonCountdowns = decoded
        } else {
            jsonCountdowns = []
        }

        let boxURL: URL
        do {
            boxURL = try LegacyHiveCountdownReader.boxURLInDocuments()
        } catch {
            return .failed(reason: .hiveLocationUnavailable)
        }

        let hiveCountdowns: [LegacyHiveCountdownRecord]
        let hiveDiscardedCount: Int
        if FileManager.default.fileExists(atPath: boxURL.path) {
            do {
                let reader = LegacyHiveCountdownReader()
                let result = try reader.readFromDocuments()
                guard !result.stoppedAtInvalidFrame || result.validFrameCount > 0 else {
                    return .failed(reason: .hiveDecodeFailed)
                }
                hiveCountdowns = result.countdowns
                hiveDiscardedCount = result.discardedValueCount
            } catch {
                return .failed(reason: .hiveReadFailed)
            }
        } else {
            hiveCountdowns = []
            hiveDiscardedCount = 0
        }

        let countdowns = merge(
            jsonCountdowns: jsonCountdowns,
            hiveCountdowns: hiveCountdowns
        )
        return countdowns.isEmpty
            ? .noLegacyData(hiveDiscardedCount: hiveDiscardedCount)
            : .countdowns(
                countdowns,
                jsonCount: jsonCountdowns.count,
                hiveCount: hiveCountdowns.count,
                hiveDiscardedCount: hiveDiscardedCount
            )
    }

    static func decodeJSON(
        _ json: String?,
        timeZone: TimeZone = .current
    ) -> [LegacyCountdown] {
        guard let json else { return [] }
        return decodeJSONStrict(json, timeZone: timeZone) ?? []
    }

    static func decodeJSONStrict(
        _ json: String,
        timeZone: TimeZone = .current
    ) -> [LegacyCountdown]? {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(
                [LegacyJSONCountdown].self,
                from: data
              ) else { return nil }

        var countdowns: [LegacyCountdown] = []
        countdowns.reserveCapacity(decoded.count)
        for countdown in decoded {
            guard let targetDate = parseFlutterDate(
                countdown.startTime,
                timeZone: timeZone
            ) else { return nil }
            countdowns.append(LegacyCountdown(
                id: countdown.id,
                title: countdown.title,
                type: countdown.type,
                targetDate: targetDate,
                imageFilename: nil
            ))
        }
        return countdowns
    }

    static func merge(
        jsonCountdowns: [LegacyCountdown],
        hiveCountdowns: [LegacyHiveCountdownRecord]
    ) -> [LegacyCountdown] {
        var byID: [String: LegacyCountdown] = [:]
        for jsonCountdown in jsonCountdowns {
            byID[jsonCountdown.id] = jsonCountdown
        }
        for hiveCountdown in hiveCountdowns {
            if var jsonCountdown = byID[hiveCountdown.id] {
                jsonCountdown.imageFilename = hiveCountdown.imageFilename
                byID[hiveCountdown.id] = jsonCountdown
            } else {
                byID[hiveCountdown.id] = LegacyCountdown(
                    id: hiveCountdown.id,
                    title: hiveCountdown.title,
                    type: hiveCountdown.type,
                    targetDate: hiveCountdown.startDate,
                    imageFilename: hiveCountdown.imageFilename
                )
            }
        }
        return Array(byID.values)
    }

    static func makeEvents(
        from countdowns: [LegacyCountdown],
        now: Date
    ) -> [CountdownEvent] {
        let sortedCountdowns = countdowns.sorted {
            if $0.targetDate == $1.targetDate { return $0.id < $1.id }
            return $0.targetDate < $1.targetDate
        }
        let featuredIndex = featuredIndex(in: sortedCountdowns, now: now)
        return sortedCountdowns.enumerated().map { index, countdown in
            makeEvent(
                from: countdown,
                isFeatured: index == featuredIndex
            )
        }
    }

    private static func featuredIndex(
        in countdowns: [LegacyCountdown],
        now: Date
    ) -> Int? {
        countdowns.firstIndex { countdown in
            !makeEvent(from: countdown, isFeatured: false).isPast(at: now)
        } ?? countdowns.indices.last
    }

    private static func makeEvent(
        from countdown: LegacyCountdown,
        id: UUID = UUID(),
        isFeatured: Bool
    ) -> CountdownEvent {
        CountdownEvent(
            id: id,
            title: countdown.title,
            targetDate: countdown.targetDate,
            includesTime: !isMidnight(countdown.targetDate),
            category: category(for: countdown.type),
            theme: theme(for: countdown.type),
            isFeatured: isFeatured
        )
    }

    private static func legacyImageData(named filename: String?) -> Data? {
        guard let filename,
              let documents = try? FileManager.default.url(
                for: .documentDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: false
              ) else { return nil }

        let safeFilename = URL(fileURLWithPath: filename).lastPathComponent
        let imageURL = documents.appendingPathComponent(safeFilename)
        guard let data = try? Data(contentsOf: imageURL), !data.isEmpty else { return nil }
        return data
    }

    private static func category(for type: String) -> EventCategory {
        switch type {
        case "trip": .holiday
        case "birthday": .birthday
        case "concert", "party": .festival
        default: .other
        }
    }

    private static func theme(for type: String) -> EventTheme {
        switch category(for: type) {
        case .holiday: .ocean
        case .birthday: .celebration
        case .festival: .sunset
        case .wedding: .violet
        case .milestone: .forest
        case .other: .lagoon
        }
    }

    static func parseFlutterDate(
        _ value: String,
        timeZone: TimeZone = .current
    ) -> Date? {
        let isoValue = value.replacingOccurrences(of: " ", with: "T")
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractionalFormatter.date(from: isoValue)
            ?? ISO8601DateFormatter().date(from: isoValue) {
            return date
        }

        // Dart's DateTime.toString() and toIso8601String() omit a time-zone
        // designator for local values. Date pickers normally create local
        // DateTimes, so interpret those values in the device's current zone.
        let localFormatter = DateFormatter()
        localFormatter.locale = Locale(identifier: "en_US_POSIX")
        localFormatter.calendar = Calendar(identifier: .gregorian)
        localFormatter.timeZone = timeZone
        localFormatter.isLenient = false
        localFormatter.dateFormat = isoValue.contains(".")
            ? "yyyy-MM-dd'T'HH:mm:ss.SSSSSS"
            : "yyyy-MM-dd'T'HH:mm:ss"
        return localFormatter.date(from: isoValue)
    }

    private static func isMidnight(_ date: Date) -> Bool {
        let components = Calendar.current.dateComponents(
            [.hour, .minute, .second],
            from: date
        )
        return components.hour == 0
            && components.minute == 0
            && components.second == 0
    }
}
