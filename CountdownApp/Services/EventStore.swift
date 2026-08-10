import Observation
import SwiftUI
import UIKit
import WidgetKit

@MainActor
@Observable
final class EventStore {
    private(set) var events: [CountdownEvent]
    private(set) var recentlyCreatedEventID: UUID?
    var activeEventID: UUID?

    private let storage: SharedEventStorage
    private var imageDataCache: [String: Data] = [:]
    @ObservationIgnored private var loadedImageFilenames: Set<String> = []
    @ObservationIgnored private var imageLoadTasks: [String: Task<Void, Never>] = [:]

    init(storage: SharedEventStorage = .shared) {
        self.storage = storage
        var savedEvents = storage.loadEvents()
        var migrationOutcome: LegacyCountdownMigrationOutcome?
        if LegacyCountdownMigration.shouldRun(
            for: savedEvents,
            didInitializeNativeStorage: storage.didCreateInitialEvent
        ) {
            migrationOutcome = LegacyCountdownMigration().migrate(
                into: &savedEvents,
                storage: storage
            )
            if let migrationOutcome {
                CountdownAnalytics.trackLegacyMigration(migrationOutcome)
            }
            if case .migrated = migrationOutcome {
                storage.didCreateInitialEvent = true
            }
        }

        if Self.shouldCreateSample(
            events: savedEvents,
            didInitializeNativeStorage: storage.didCreateInitialEvent,
            migrationOutcome: migrationOutcome
        ) {
            let target = Calendar.current.date(byAdding: .day, value: 90, to: .now) ?? .now
            let sample = CountdownEvent(
                title: "Summer holiday",
                targetDate: Calendar.current.startOfDay(for: target),
                category: .holiday,
                theme: .ocean,
                note: "Your next adventure starts here.",
                isFeatured: true
            )
            events = [sample]
            try? storage.saveEvents(events)
            storage.didCreateInitialEvent = true
        } else {
            events = savedEvents
        }

#if DEBUG
        applyUITestBirthdaySmashFixtureIfNeeded()
        applyUITestPortraitImageIfNeeded()
        applyUITestNavigationFixturesIfNeeded()
        applyUITestHolidayExtrasLinkIfNeeded()
        applyUITestLifecycleFixturesIfNeeded()
        applyUITestActionButtonFixtureIfNeeded()
#endif

        preloadImages(for: events)

        // A widget can retain an empty installation snapshot until its next policy
        // refresh. Refresh whenever the app opens so existing widgets immediately
        // pick up the shared countdowns (and any newly installed app build).
        WidgetCenter.shared.reloadTimelines(ofKind: "CountdownWidget")

        let eventsSnapshot = events
        Task {
            await LocalNotificationService.shared.synchronize(events: eventsSnapshot)
        }
    }

    nonisolated static func shouldCreateSample(
        events: [CountdownEvent],
        didInitializeNativeStorage: Bool,
        migrationOutcome: LegacyCountdownMigrationOutcome?
    ) -> Bool {
        guard events.isEmpty, !didInitializeNativeStorage else { return false }
        if case .failed = migrationOutcome { return false }
        return true
    }

    var sortedEvents: [CountdownEvent] {
        events.sorted {
            let leftDate = $0.nextTargetDate()
            let rightDate = $1.nextTargetDate()
            if leftDate == rightDate { return $0.createdAt < $1.createdAt }
            return leftDate < rightDate
        }
    }

    var primaryEvent: CountdownEvent? {
        if let activeEventID, let active = events.first(where: { $0.id == activeEventID }) {
            return active
        }
        if let featured = events.first(where: \.isFeatured) { return featured }
        return sortedEvents.first(where: { !$0.isPast() }) ?? sortedEvents.last
    }

    func event(id: UUID) -> CountdownEvent? {
        events.first { $0.id == id }
    }

    func imageData(for event: CountdownEvent) -> Data? {
        guard let filename = event.imageFilename else { return nil }
        if let cachedData = imageDataCache[filename] {
            return cachedData
        }
        if loadedImageFilenames.contains(filename) {
            return nil
        }

        loadImageIfNeeded(named: filename)
        return nil
    }

    func image(for event: CountdownEvent) -> UIImage? {
        imageData(for: event).flatMap(UIImage.init(data:))
    }

    func save(
        _ event: CountdownEvent,
        newImageData: Data? = nil,
        removesExistingImage: Bool = false
    ) throws {
        var updated = event
        let existingEvent = events.first { $0.id == updated.id }
        let isNewEvent = existingEvent == nil
        let previouslyHadImage = existingEvent?.imageFilename != nil

        if removesExistingImage {
            removeCachedImage(named: updated.imageFilename)
            storage.deleteImage(named: updated.imageFilename)
            updated.imageFilename = nil
        }

        if let newImageData {
            let prepared = try EventImageProcessor.jpegData(from: newImageData)
            removeCachedImage(named: updated.imageFilename)
            storage.deleteImage(named: updated.imageFilename)
            updated.imageFilename = try storage.saveImage(prepared, for: updated.id)
            cacheImageData(prepared, named: updated.imageFilename)
        }

        if updated.isFeatured {
            for index in events.indices { events[index].isFeatured = false }
        }

        if let index = events.firstIndex(where: { $0.id == updated.id }) {
            events[index] = updated
        } else {
            if events.isEmpty { updated.isFeatured = true }
            events.append(updated)
        }

        try persist()
        activeEventID = updated.id
        if isNewEvent {
            recentlyCreatedEventID = updated.id
            CountdownAnalytics.trackCountdownCreated(updated)
        } else if newImageData != nil, !previouslyHadImage {
            CountdownAnalytics.trackClick(
                "countdown_photo_added",
                value: updated.category.rawValue
            )
            CountdownAnalytics.trackCompletion(.photoAdded)
        } else if removesExistingImage, previouslyHadImage {
            CountdownAnalytics.trackClick(
                "countdown_photo_removed",
                value: updated.category.rawValue
            )
        }
    }

    func delete(_ event: CountdownEvent) {
        CountdownAnalytics.trackClick(
            "countdown_deleted",
            value: event.category.rawValue
        )
        removeCachedImage(named: event.imageFilename)
        storage.deleteImage(named: event.imageFilename)
        events.removeAll { $0.id == event.id }
        if activeEventID == event.id { activeEventID = nil }

        if !events.isEmpty, !events.contains(where: \.isFeatured) {
            events[0].isFeatured = true
        }
        do {
            try persist()
            CountdownAnalytics.trackAutomatic(
                "countdown_delete_succeeded",
                value: event.category.rawValue
            )
            CountdownAnalytics.trackCompletion(.countdownDeleted)
        } catch {
            CountdownAnalytics.trackError(
                code: "delete-failed",
                component: "countdown"
            )
        }
    }

    func setFeatured(_ event: CountdownEvent) {
        for index in events.indices {
            events[index].isFeatured = events[index].id == event.id
        }
        activeEventID = event.id
        do {
            try persist()
            CountdownAnalytics.trackAutomatic(
                "main_countdown_updated",
                value: event.category.rawValue
            )
            CountdownAnalytics.trackCompletion(.mainCountdownUpdated)
        } catch {
            CountdownAnalytics.trackError(
                code: "feature-save-failed",
                component: "countdown"
            )
        }
    }

    func open(url: URL) {
        guard url.scheme == "holidaycountdown",
              url.host == "event",
              let id = UUID(uuidString: url.lastPathComponent),
              events.contains(where: { $0.id == id }) else { return }
        open(eventID: id)
    }

    func open(eventID: UUID) {
        guard events.contains(where: { $0.id == eventID }) else { return }
        activeEventID = eventID
    }

    func consumeCelebration(
        for event: CountdownEvent,
        at now: Date = .now,
        calendar: Calendar = .current
    ) -> Bool {
        guard let target = event.celebrationTargetDate(
            at: now,
            calendar: calendar
        ) else {
            return false
        }

        let occurrenceKey = [
            event.id.uuidString,
            String(Int(target.timeIntervalSince1970))
        ].joined(separator: ":")
        let defaults = UserDefaults(
            suiteName: SharedEventStorage.appGroupIdentifier
        ) ?? .standard
        let storageKey = "countdown.celebrated-occurrences.v1"
        var celebrated = Set(defaults.stringArray(forKey: storageKey) ?? [])
        guard celebrated.insert(occurrenceKey).inserted else { return false }

        // Keep the preference small even for long-running yearly countdowns.
        while celebrated.count > 200 {
            celebrated.remove(at: celebrated.startIndex)
        }
        defaults.set(Array(celebrated), forKey: storageKey)
        return true
    }

    private func persist() throws {
        try storage.saveEvents(events)
        WidgetCenter.shared.reloadAllTimelines()
        let eventsSnapshot = events
        Task {
            await LocalNotificationService.shared.synchronize(events: eventsSnapshot)
        }
    }

    private func preloadImages(for events: [CountdownEvent]) {
        Set(events.compactMap(\.imageFilename)).forEach(loadImageIfNeeded)
    }

    private func loadImageIfNeeded(named filename: String) {
        guard !loadedImageFilenames.contains(filename),
              imageLoadTasks[filename] == nil else { return }

        let storage = storage
        imageLoadTasks[filename] = Task { [weak self] in
            let data = await Task.detached(priority: .userInitiated) {
                storage.imageData(named: filename)
            }.value
            guard !Task.isCancelled, let self else { return }

            imageLoadTasks[filename] = nil
            loadedImageFilenames.insert(filename)
            guard events.contains(where: { $0.imageFilename == filename }) else {
                return
            }
            imageDataCache[filename] = data
        }
    }

    private func cacheImageData(_ data: Data, named filename: String?) {
        guard let filename else { return }
        imageLoadTasks.removeValue(forKey: filename)?.cancel()
        loadedImageFilenames.insert(filename)
        imageDataCache[filename] = data
    }

    private func removeCachedImage(named filename: String?) {
        guard let filename else { return }
        imageLoadTasks.removeValue(forKey: filename)?.cancel()
        loadedImageFilenames.remove(filename)
        imageDataCache.removeValue(forKey: filename)
    }

#if DEBUG
    private func applyUITestNavigationFixturesIfNeeded() {
        guard ProcessInfo.processInfo.environment["COUNTDOWN_UI_TEST_NAVIGATION"] == "1" else {
            return
        }

        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: .now)
        let fixtures = [
            CountdownEvent(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000101")!,
                title: "Navigation beach trip",
                targetDate: calendar.date(byAdding: .day, value: 7, to: startOfToday) ?? startOfToday,
                category: .holiday,
                theme: .lagoon
            ),
            CountdownEvent(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000102")!,
                title: "Navigation city break",
                targetDate: calendar.date(byAdding: .day, value: 14, to: startOfToday) ?? startOfToday,
                category: .holiday,
                theme: .sunset
            ),
            CountdownEvent(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000103")!,
                title: "Past navigation countdown",
                targetDate: calendar.date(byAdding: .day, value: -7, to: startOfToday) ?? startOfToday,
                category: .milestone,
                theme: .violet
            )
        ]

        let fixtureIDs = Set(fixtures.map(\.id))
        events.removeAll { fixtureIDs.contains($0.id) }
        events.append(contentsOf: fixtures)
    }

    private func applyUITestBirthdaySmashFixtureIfNeeded() {
        guard ProcessInfo.processInfo.environment[
            "COUNTDOWN_UI_TEST_BIRTHDAY_SMASH"
        ] == "1" else {
            return
        }

        let id = UUID(
            uuidString: "00000000-0000-0000-0000-000000000107"
        )!
        let event = CountdownEvent(
            id: id,
            title: "Jamie",
            targetDate: Date.now.addingTimeInterval(-3),
            includesTime: true,
            category: .birthday,
            theme: .celebration,
            isFeatured: true
        )

        events = [event]
        activeEventID = id
    }

    private func applyUITestPortraitImageIfNeeded() {
        guard ProcessInfo.processInfo.environment["COUNTDOWN_UI_TEST_PORTRAIT_IMAGE"] == "1",
              !events.isEmpty else { return }

        let size = CGSize(width: 600, height: 1_200)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { context in
            UIColor.systemIndigo.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.systemTeal.withAlphaComponent(0.75).setFill()
            context.fill(CGRect(x: 0, y: size.height * 0.42, width: size.width, height: size.height * 0.58))
            UIColor.systemOrange.withAlphaComponent(0.65).setFill()
            context.fill(CGRect(x: size.width * 0.2, y: 0, width: size.width * 0.8, height: size.height * 0.45))
        }
        guard let data = image.jpegData(compressionQuality: 0.82) else { return }

        for index in events.indices {
            events[index].imageFilename = try? storage.saveImage(data, for: events[index].id)
        }
        try? storage.saveEvents(events)
    }

    private func applyUITestHolidayExtrasLinkIfNeeded() {
        let environment = ProcessInfo.processInfo.environment
        guard !events.isEmpty,
              environment["COUNTDOWN_UI_TEST_HX_LINKED"] == "1"
                || environment["COUNTDOWN_UI_TEST_HX_UNLINKED"] == "1" else { return }

        for index in events.indices where !events[index].isPast() {
            events[index].category = .holiday
            if environment["COUNTDOWN_UI_TEST_HX_LINKED"] == "1" {
                events[index].holidayExtrasTripID = "ui-test-trip-id"
                events[index].holidayExtrasAccountEmail = "person@example.com"
                events[index].holidayExtrasLinkedAt = .now
            } else {
                events[index].holidayExtrasTripID = nil
                events[index].holidayExtrasAccountEmail = nil
                events[index].holidayExtrasLinkedAt = nil
            }
        }
    }

    private func applyUITestLifecycleFixturesIfNeeded() {
        guard ProcessInfo.processInfo.environment[
            "COUNTDOWN_UI_TEST_LIFECYCLE"
        ] == "1" else {
            return
        }

        let calendar = Calendar.current
        let now = Date.now
        let onHolidayID = UUID(
            uuidString: "00000000-0000-0000-0000-000000000104"
        )!
        let welcomeHomeID = UUID(
            uuidString: "00000000-0000-0000-0000-000000000105"
        )!
        let fixtureIDs = Set([onHolidayID, welcomeHomeID])

        for index in events.indices {
            events[index].isFeatured = false
        }
        events.removeAll { fixtureIDs.contains($0.id) }
        events.append(
            CountdownEvent(
                id: onHolidayID,
                title: "Mallorca escape",
                targetDate: now.addingTimeInterval(-3),
                endDate: calendar.date(byAdding: .day, value: 5, to: now),
                includesTime: true,
                category: .holiday,
                theme: .sunset,
                isFeatured: true
            )
        )
        events.append(
            CountdownEvent(
                id: welcomeHomeID,
                title: "Lisbon city break",
                targetDate: calendar.date(byAdding: .day, value: -5, to: now)
                    ?? now,
                endDate: calendar.date(byAdding: .day, value: -1, to: now),
                category: .holiday,
                theme: .lagoon
            )
        )
    }

    private func applyUITestActionButtonFixtureIfNeeded() {
        guard ProcessInfo.processInfo.environment[
            "COUNTDOWN_UI_TEST_ACTION_BUTTONS"
        ] == "1" else {
            return
        }

        let id = UUID(
            uuidString: "00000000-0000-0000-0000-000000000106"
        )!
        let target = Calendar.current.date(
            byAdding: .day,
            value: 7,
            to: .now
        ) ?? .now
        let event = CountdownEvent(
            id: id,
            title: "Action button holiday",
            targetDate: target,
            category: .holiday,
            theme: .lagoon,
            travelDetails: TravelDetails(
                departureAirport: "LHR",
                arrivalAirport: "CDG",
                airline: "Air France",
                flightNumber: "AF1381",
                finalDestination: nil
            ),
            holidayExtrasTripID: "ui-test-trip-id",
            holidayExtrasAccountEmail: "person@example.com",
            holidayExtrasLinkedAt: .now
        )

        events = [event]
        activeEventID = id
    }
#endif
}

private enum EventImageProcessor {
    static func jpegData(from data: Data) throws -> Data {
        guard let image = UIImage(data: data) else { throw EventImageError.invalidImage }
        let maximumDimension: CGFloat = 1_800
        let largestDimension = max(image.size.width, image.size.height)
        let scale = min(1, maximumDimension / largestDimension)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        let resized = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let jpeg = resized.jpegData(compressionQuality: 0.82) else {
            throw EventImageError.encodingFailed
        }
        return jpeg
    }
}

private enum EventImageError: LocalizedError {
    case invalidImage
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .invalidImage: "The selected photo could not be read."
        case .encodingFailed: "The selected photo could not be prepared."
        }
    }
}
