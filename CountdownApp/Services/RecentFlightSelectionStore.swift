import Foundation

@MainActor
final class RecentFlightSelectionStore {
    static let shared = RecentFlightSelectionStore()

    private let defaults: UserDefaults
    private let maximumCodesPerRoute = 5
    private var userKey = "local"
    private var routes: [String: [String]] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        configure(userKey: "local")
    }

    func configure(userKey: String?) {
        let normalized = userKey?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        self.userKey = normalized.flatMap { $0.isEmpty ? nil : $0 } ?? "local"
        routes = load()
    }

    func record(code: String, origin: String, direction: String) {
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !code.isEmpty else { return }

        let key = routeKey(origin: origin, direction: direction)
        var codes = routes[key] ?? []
        codes.removeAll { $0 == code }
        codes.insert(code, at: 0)
        routes[key] = Array(codes.prefix(maximumCodesPerRoute))
        save()
    }

    func recentCodes(origin: String, direction: String) -> [String] {
        routes[routeKey(origin: origin, direction: direction)] ?? []
    }

    func remove(code: String, origin: String, direction: String) {
        let key = routeKey(origin: origin, direction: direction)
        routes[key]?.removeAll { $0 == code.uppercased() }
        save()
    }

    func clear(origin: String, direction: String) {
        routes.removeValue(forKey: routeKey(origin: origin, direction: direction))
        save()
    }

    private func routeKey(origin: String, direction: String) -> String {
        "\(direction.lowercased())|\(origin.uppercased())"
    }

    private var storageKey: String {
        "countdown.recentFlightSelections.\(userKey)"
    }

    private func load() -> [String: [String]] {
        guard let data = defaults.data(forKey: storageKey),
              let stored = try? JSONDecoder().decode([String: [String]].self, from: data) else {
            return [:]
        }
        return stored
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(routes) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
