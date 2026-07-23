import Foundation

struct SharedEventStorage: Sendable {
    static let shared = SharedEventStorage()
    static let appGroupIdentifier = "group.com.holidayextras.countdown"

    private let eventsKey = "countdown.events.v1"
    private let seededKey = "countdown.did-seed.v1"

    func loadEvents() -> [CountdownEvent] {
        guard let data = defaults.data(forKey: eventsKey) else { return [] }
        return (try? JSONDecoder().decode([CountdownEvent].self, from: data)) ?? []
    }

    func saveEvents(_ events: [CountdownEvent]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        defaults.set(try encoder.encode(events), forKey: eventsKey)
    }

    var didCreateInitialEvent: Bool {
        get { defaults.bool(forKey: seededKey) }
        nonmutating set { defaults.set(newValue, forKey: seededKey) }
    }

    func saveImage(_ data: Data, for eventID: UUID) throws -> String {
        let filename = "\(eventID.uuidString).jpg"
        let directory = try imagesDirectory()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: directory.appendingPathComponent(filename), options: .atomic)
        return filename
    }

    func imageData(named filename: String?) -> Data? {
        guard let url = imageURL(named: filename) else { return nil }
        return try? Data(contentsOf: url)
    }

    func imageURL(named filename: String?) -> URL? {
        guard let filename, let directory = try? imagesDirectory() else { return nil }
        let url = directory.appendingPathComponent(filename)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func deleteImage(named filename: String?) {
        guard let filename, let directory = try? imagesDirectory() else { return }
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(filename))
    }

    private var defaults: UserDefaults {
        UserDefaults(suiteName: Self.appGroupIdentifier) ?? .standard
    }

    private func imagesDirectory() throws -> URL {
        if let groupURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier
        ) {
            return groupURL.appendingPathComponent("CountdownImages", isDirectory: true)
        }

        let applicationSupport = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return applicationSupport
            .appendingPathComponent("CountdownShared", isDirectory: true)
            .appendingPathComponent("CountdownImages", isDirectory: true)
    }
}
