import Foundation

struct LegacyCountdownMigration {
    private static let countdownsKey = "countdowns"
    private static let migratedIDsKey = "countdown.migrated-flutter-ids.v1"
    private static let migratedEventIDsKey = "countdown.migrated-flutter-event-ids.v1"

    private struct LegacyJSONCountdown: Decodable {
        let id: String
        let title: String
        let type: String
        let startTime: String
    }

    private struct LegacyCountdown {
        let id: String
        let title: String
        let type: String
        let targetDate: Date
        var imageFilename: String?
    }

    func migrate(
        into existingEvents: inout [CountdownEvent],
        storage: SharedEventStorage,
        now: Date = .now
    ) -> String {
        let defaults = UserDefaults(
            suiteName: SharedEventStorage.appGroupIdentifier
        ) ?? .standard

        let jsonCountdowns = Self.readJSONCountdowns(from: defaults)
        let hiveResult = try? LegacyHiveCountdownReader().readFromDocuments()
        let countdowns = Self.merge(
            jsonCountdowns: jsonCountdowns,
            hiveCountdowns: hiveResult?.countdowns ?? []
        )

        guard !countdowns.isEmpty else {
            return "No Flutter countdowns could be decoded from JSON or Hive."
        }

        let activeCountdowns = countdowns.filter { $0.targetDate > now }
        let migratedIDs = Set(defaults.stringArray(forKey: Self.migratedIDsKey) ?? [])
        var migratedEventIDs = defaults.dictionary(forKey: Self.migratedEventIDsKey)
            as? [String: String] ?? [:]
        var mergedEvents = existingEvents
        var importedCount = 0
        var importedPhotoCount = 0
        var failedPhotoCount = 0

        for countdown in activeCountdowns {
            let eventIndex = Self.existingEventIndex(
                for: countdown,
                events: mergedEvents,
                migratedEventIDs: migratedEventIDs
            )

            if let eventIndex {
                migratedEventIDs[countdown.id] = mergedEvents[eventIndex].id.uuidString
                if mergedEvents[eventIndex].imageFilename == nil,
                   countdown.imageFilename != nil {
                    if let savedFilename = Self.importImage(
                        named: countdown.imageFilename,
                        for: mergedEvents[eventIndex].id,
                        storage: storage
                    ) {
                        mergedEvents[eventIndex].imageFilename = savedFilename
                        importedPhotoCount += 1
                    } else {
                        failedPhotoCount += 1
                    }
                }
                continue
            }

            guard !migratedIDs.contains(countdown.id) else { continue }

            let newID = UUID()
            var event = CountdownEvent(
                id: newID,
                title: countdown.title,
                targetDate: countdown.targetDate,
                includesTime: !Self.isMidnight(countdown.targetDate),
                category: Self.category(for: countdown.type),
                theme: Self.theme(for: countdown.type),
                isFeatured: !mergedEvents.contains(where: \.isFeatured)
            )

            if countdown.imageFilename != nil {
                if let savedFilename = Self.importImage(
                    named: countdown.imageFilename,
                    for: newID,
                    storage: storage
                ) {
                    event.imageFilename = savedFilename
                    importedPhotoCount += 1
                } else {
                    failedPhotoCount += 1
                }
            }

            mergedEvents.append(event)
            migratedEventIDs[countdown.id] = newID.uuidString
            importedCount += 1
        }

        guard mergedEvents != existingEvents else {
            return Self.debugMessage(
                activeCount: activeCountdowns.count,
                importedCount: 0,
                importedPhotoCount: 0,
                failedPhotoCount: failedPhotoCount,
                jsonCount: jsonCountdowns.count,
                hiveResult: hiveResult
            )
        }

        do {
            try storage.saveEvents(mergedEvents)
            existingEvents = mergedEvents
            defaults.set(
                Array(migratedIDs.union(activeCountdowns.map(\.id))),
                forKey: Self.migratedIDsKey
            )
            defaults.set(migratedEventIDs, forKey: Self.migratedEventIDsKey)
            return Self.debugMessage(
                activeCount: activeCountdowns.count,
                importedCount: importedCount,
                importedPhotoCount: importedPhotoCount,
                failedPhotoCount: failedPhotoCount,
                jsonCount: jsonCountdowns.count,
                hiveResult: hiveResult
            )
        } catch {
            return "Found \(activeCountdowns.count) active Flutter countdown"
                + "\(activeCountdowns.count == 1 ? "" : "s"), but could not save them."
        }
    }

    private static func readJSONCountdowns(from defaults: UserDefaults) -> [LegacyCountdown] {
        guard let json = defaults.string(forKey: countdownsKey),
              let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([LegacyJSONCountdown].self, from: data) else {
            return []
        }
        return decoded.compactMap { countdown in
            guard let targetDate = parseFlutterDate(countdown.startTime) else { return nil }
            return LegacyCountdown(
                id: countdown.id,
                title: countdown.title,
                type: countdown.type,
                targetDate: targetDate,
                imageFilename: nil
            )
        }
    }

    private static func merge(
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

    private static func existingEventIndex(
        for countdown: LegacyCountdown,
        events: [CountdownEvent],
        migratedEventIDs: [String: String]
    ) -> Int? {
        if let idString = migratedEventIDs[countdown.id],
           let eventID = UUID(uuidString: idString),
           let index = events.firstIndex(where: { $0.id == eventID }) {
            return index
        }

        let matchingIndices = events.indices.filter { index in
            let event = events[index]
            return event.title == countdown.title
                && event.category == category(for: countdown.type)
                && abs(event.targetDate.timeIntervalSince(countdown.targetDate)) < 1
        }
        return matchingIndices.count == 1 ? matchingIndices[0] : nil
    }

    private static func importImage(
        named filename: String?,
        for eventID: UUID,
        storage: SharedEventStorage
    ) -> String? {
        guard let filename else { return nil }
        guard let documents = try? FileManager.default.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        ) else { return nil }

        let safeFilename = URL(fileURLWithPath: filename).lastPathComponent
        let imageURL = documents.appendingPathComponent(safeFilename)
        guard let data = try? Data(contentsOf: imageURL), !data.isEmpty else { return nil }
        return try? storage.saveImage(data, for: eventID)
    }

    private static func debugMessage(
        activeCount: Int,
        importedCount: Int,
        importedPhotoCount: Int,
        failedPhotoCount: Int,
        jsonCount: Int,
        hiveResult: LegacyHiveCountdownReadResult?
    ) -> String {
        let hiveSummary: String
        if let hiveResult {
            hiveSummary = "Hive decoded \(hiveResult.countdowns.count) countdown"
                + "\(hiveResult.countdowns.count == 1 ? "" : "s")"
                + (hiveResult.stoppedAtInvalidFrame ? " before an invalid frame" : "")
                + "."
        } else {
            hiveSummary = "Hive data was unavailable or could not be decoded."
        }

        return "JSON decoded \(jsonCount). \(hiveSummary) "
            + "Found \(activeCount) active; imported \(importedCount) countdown"
            + "\(importedCount == 1 ? "" : "s") and \(importedPhotoCount) photo"
            + "\(importedPhotoCount == 1 ? "" : "s")"
            + (failedPhotoCount > 0 ? "; \(failedPhotoCount) photo file(s) were missing" : "")
            + "."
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

    private static func parseFlutterDate(_ value: String) -> Date? {
        let isoValue = value.replacingOccurrences(of: " ", with: "T")
        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractionalFormatter.date(from: isoValue)
            ?? ISO8601DateFormatter().date(from: isoValue)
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
