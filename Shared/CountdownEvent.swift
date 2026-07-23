import Foundation

struct CountdownEvent: Codable, Hashable, Identifiable, Sendable {
    var id: UUID
    var title: String
    var targetDate: Date
    var endDate: Date?
    var includesTime: Bool
    var category: EventCategory
    var theme: EventTheme
    var note: String
    var imageFilename: String?
    var isFeatured: Bool
    var createdAt: Date
    var recurrence: EventRecurrence?
    var travelDetails: TravelDetails?
    var notificationSettings: EventNotificationSettings?
    var holidayExtrasTripID: String?

    init(
        id: UUID = UUID(),
        title: String,
        targetDate: Date,
        endDate: Date? = nil,
        includesTime: Bool = false,
        category: EventCategory = .holiday,
        theme: EventTheme = .ocean,
        note: String = "",
        imageFilename: String? = nil,
        isFeatured: Bool = false,
        createdAt: Date = .now,
        recurrence: EventRecurrence? = nil,
        travelDetails: TravelDetails? = nil,
        notificationSettings: EventNotificationSettings? = nil,
        holidayExtrasTripID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.targetDate = targetDate
        self.endDate = endDate
        self.includesTime = includesTime
        self.category = category
        self.theme = theme
        self.note = note
        self.imageFilename = imageFilename
        self.isFeatured = isFeatured
        self.createdAt = createdAt
        self.recurrence = recurrence
        self.travelDetails = travelDetails
        self.notificationSettings = notificationSettings
        self.holidayExtrasTripID = holidayExtrasTripID
    }

    var repeatsYearly: Bool { category == .birthday || recurrence == .yearly }

    func nextEndDate(at now: Date = .now, calendar: Calendar = .current) -> Date? {
        guard let endDate else { return nil }
        guard repeatsYearly else { return endDate }

        let nextStart = nextTargetDate(at: now, calendar: calendar)
        let originalStartYear = calendar.component(.year, from: targetDate)
        let nextStartYear = calendar.component(.year, from: nextStart)
        return calendar.date(byAdding: .year, value: nextStartYear - originalStartYear, to: endDate)
    }

    func nextTargetDate(at now: Date = .now, calendar: Calendar = .current) -> Date {
        let resolvedTarget = countdownTargetDate(calendar: calendar)
        guard repeatsYearly else { return resolvedTarget }

        let anchor = calendar.dateComponents(
            [.month, .day, .hour, .minute, .second],
            from: resolvedTarget
        )
        let currentYear = calendar.component(.year, from: now)

        for year in currentYear...(currentYear + 12) {
            var components = DateComponents()
            components.calendar = calendar
            components.timeZone = calendar.timeZone
            components.year = year
            components.month = anchor.month
            components.day = anchor.day
            components.hour = anchor.hour
            components.minute = anchor.minute
            components.second = anchor.second

            guard let candidate = calendar.date(from: components) else { continue }
            let resolved = calendar.dateComponents([.year, .month, .day], from: candidate)
            guard resolved.year == year,
                  resolved.month == anchor.month,
                  resolved.day == anchor.day,
                  candidate >= now else { continue }
            return candidate
        }

        return resolvedTarget
    }

    private func countdownTargetDate(calendar: Calendar) -> Date {
        guard !includesTime else { return targetDate }

        var components = calendar.dateComponents(
            [.calendar, .timeZone, .year, .month, .day],
            from: targetDate
        )
        components.hour = 12
        components.minute = 0
        components.second = 0
        return calendar.date(from: components) ?? targetDate
    }

    func daysRemaining(at now: Date = .now, calendar: Calendar = .current) -> Int {
        calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: now),
            to: calendar.startOfDay(for: nextTargetDate(at: now, calendar: calendar))
        ).day ?? 0
    }

    func countdown(at now: Date = .now, calendar: Calendar = .current) -> CountdownComponents {
        CountdownComponents(interval: max(0, nextTargetDate(at: now, calendar: calendar).timeIntervalSince(now)))
    }

    func isPast(at now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard !repeatsYearly else { return false }
        let target = nextTargetDate(at: now, calendar: calendar)
        return target < now && !calendar.isDate(target, inSameDayAs: now)
    }

    func statusText(at now: Date = .now, calendar: Calendar = .current) -> String {
        let days = daysRemaining(at: now, calendar: calendar)
        if days < 0 { return "Event passed" }
        if days == 0 { return "Today" }
        if days == 1 { return "Tomorrow" }
        return "\(days) days to go"
    }

    var deepLink: URL {
        URL(string: "holidaycountdown://event/\(id.uuidString)")!
    }
}

struct CountdownComponents: Equatable, Sendable {
    let days: Int
    let hours: Int
    let minutes: Int
    let seconds: Int

    init(interval: TimeInterval) {
        let total = max(0, Int(interval))
        days = total / 86_400
        hours = (total % 86_400) / 3_600
        minutes = (total % 3_600) / 60
        seconds = total % 60
    }
}

enum EventCategory: String, Codable, CaseIterable, Hashable, Sendable {
    case holiday
    case birthday
    case wedding
    case festival
    case milestone
    case other

    var title: String {
        switch self {
        case .holiday: "Holiday"
        case .birthday: "Birthday"
        case .wedding: "Wedding"
        case .festival: "Festival"
        case .milestone: "Milestone"
        case .other: "Something else"
        }
    }

    var systemImage: String {
        switch self {
        case .holiday: "airplane.departure"
        case .birthday: "birthday.cake.fill"
        case .wedding: "heart.fill"
        case .festival: "music.note"
        case .milestone: "flag.checkered"
        case .other: "sparkles"
        }
    }
}

enum EventTheme: String, Codable, CaseIterable, Hashable, Sendable {
    case ocean
    case sunset
    case lagoon
    case violet
    case forest
    case celebration

    var title: String { rawValue.capitalized }
}

enum EventRecurrence: String, Codable, Hashable, Sendable {
    case yearly

    var title: String {
        switch self {
        case .yearly: "Every year"
        }
    }
}

struct TravelDetails: Codable, Hashable, Sendable {
    var departureAirport: String
    var arrivalAirport: String
    var airline: String
    var flightNumber: String
    var finalDestination: String?
    var flightReference: String?
    var returnAirline: String?
    var returnFlightNumber: String?
    var inboundFlightReference: String?

    init(
        departureAirport: String,
        arrivalAirport: String,
        airline: String,
        flightNumber: String,
        finalDestination: String?,
        flightReference: String? = nil,
        returnAirline: String? = nil,
        returnFlightNumber: String? = nil,
        inboundFlightReference: String? = nil
    ) {
        self.departureAirport = departureAirport
        self.arrivalAirport = arrivalAirport
        self.airline = airline
        self.flightNumber = flightNumber
        self.finalDestination = finalDestination
        self.flightReference = flightReference
        self.returnAirline = returnAirline
        self.returnFlightNumber = returnFlightNumber
        self.inboundFlightReference = inboundFlightReference
    }

    var routeText: String? {
        let departure = departureAirport.trimmingCharacters(in: .whitespacesAndNewlines)
        let arrival = arrivalAirport.trimmingCharacters(in: .whitespacesAndNewlines)
        if !departure.isEmpty, !arrival.isEmpty { return "\(departure) → \(arrival)" }
        if !departure.isEmpty { return "From \(departure)" }
        if !arrival.isEmpty { return "To \(arrival)" }
        return nil
    }

    var flightText: String? {
        let value = [airline, flightNumber]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return value.isEmpty ? nil : value
    }

    var returnFlightText: String? {
        let value = [returnAirline, returnFlightNumber]
            .compactMap { $0 }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return value.isEmpty ? nil : value
    }

    var destinationText: String? {
        guard let finalDestination else { return nil }
        let value = finalDestination.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

struct EventNotificationSettings: Codable, Hashable, Sendable {
    var cadence: NotificationCadence
    var hour: Int
    var minute: Int
    var customIntervalDays: Int

    static let off = EventNotificationSettings(
        cadence: .off,
        hour: 9,
        minute: 0,
        customIntervalDays: 3
    )

    var isEnabled: Bool { cadence != .off }
}

enum NotificationCadence: String, Codable, CaseIterable, Hashable, Sendable {
    case off
    case milestones
    case weekly
    case daily
    case custom

    var title: String {
        switch self {
        case .off: "Off"
        case .milestones: "Milestones"
        case .weekly: "Weekly"
        case .daily: "Daily"
        case .custom: "Custom"
        }
    }

    var detail: String {
        switch self {
        case .off: "No reminders"
        case .milestones: "30, 14, 7, 3, and 1 day to go"
        case .weekly: "Once a week"
        case .daily: "Every day as the event gets close"
        case .custom: "Choose an interval"
        }
    }
}
