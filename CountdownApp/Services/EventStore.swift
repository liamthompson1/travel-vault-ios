import Observation
import SwiftUI
import UIKit
import WidgetKit

@MainActor
@Observable
final class EventStore {
    private(set) var events: [CountdownEvent]
    var activeEventID: UUID?

    private let storage: SharedEventStorage

    init(storage: SharedEventStorage = .shared) {
        self.storage = storage
        let savedEvents = storage.loadEvents()

        if savedEvents.isEmpty, !storage.didCreateInitialEvent {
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
        applyUITestPortraitImageIfNeeded()
        applyUITestNavigationFixturesIfNeeded()
#endif

        // A widget can retain an empty installation snapshot until its next policy
        // refresh. Refresh whenever the app opens so existing widgets immediately
        // pick up the shared countdowns (and any newly installed app build).
        WidgetCenter.shared.reloadTimelines(ofKind: "CountdownWidget")

        let eventsSnapshot = events
        Task {
            await LocalNotificationService.shared.synchronize(events: eventsSnapshot)
        }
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
        return sortedEvents.first(where: { $0.daysRemaining() >= 0 }) ?? sortedEvents.last
    }

    func event(id: UUID) -> CountdownEvent? {
        events.first { $0.id == id }
    }

    func imageData(for event: CountdownEvent) -> Data? {
        storage.imageData(named: event.imageFilename)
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

        if removesExistingImage {
            storage.deleteImage(named: updated.imageFilename)
            updated.imageFilename = nil
        }

        if let newImageData {
            let prepared = try EventImageProcessor.jpegData(from: newImageData)
            storage.deleteImage(named: updated.imageFilename)
            updated.imageFilename = try storage.saveImage(prepared, for: updated.id)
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
    }

    func delete(_ event: CountdownEvent) {
        storage.deleteImage(named: event.imageFilename)
        events.removeAll { $0.id == event.id }
        if activeEventID == event.id { activeEventID = nil }

        if !events.isEmpty, !events.contains(where: \.isFeatured) {
            events[0].isFeatured = true
        }
        try? persist()
    }

    func setFeatured(_ event: CountdownEvent) {
        for index in events.indices {
            events[index].isFeatured = events[index].id == event.id
        }
        activeEventID = event.id
        try? persist()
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

    private func persist() throws {
        try storage.saveEvents(events)
        WidgetCenter.shared.reloadAllTimelines()
        let eventsSnapshot = events
        Task {
            await LocalNotificationService.shared.synchronize(events: eventsSnapshot)
        }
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
