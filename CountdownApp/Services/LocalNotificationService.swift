import Foundation
import UserNotifications

actor LocalNotificationService {
    static let shared = LocalNotificationService()

    private let center = UNUserNotificationCenter.current()
    private let identifierPrefix = "countdown.event."
    private let maximumScheduledNotifications = 60

    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .badge, .sound])
        } catch {
            return false
        }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

#if DEBUG
    func scheduleDeliveryProbe(for event: CountdownEvent, after delay: TimeInterval = 12) async throws {
        let identifier = "\(identifierPrefix)delivery-probe"
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])

        let content = UNMutableNotificationContent()
        content.title = event.title
        content.body = "On-device reminder delivery test"
        content.sound = .default
        content.userInfo = ["eventID": event.id.uuidString]

        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        )
        try await center.add(request)
    }
#endif

    func synchronize(events: [CountdownEvent], now: Date = .now) async {
        let status = await authorizationStatus()
        guard status == .authorized || status == .provisional else { return }

        let pending = await center.pendingNotificationRequests()
        let existingIdentifiers = pending
            .map(\.identifier)
            .filter { $0.hasPrefix(identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: existingIdentifiers)

        let calendar = Calendar.current
        let enabledEvents = events.filter { event in
            let targetDate = event.nextTargetDate(at: now, calendar: calendar)
            return (event.notificationSettings ?? .off).isEnabled && targetDate > now
        }
        guard !enabledEvents.isEmpty else { return }

        var candidates: [NotificationCandidate] = []
        let dateGroups = enabledEvents.map { event in
            notificationDates(
                for: event,
                settings: event.notificationSettings ?? .off,
                now: now
            )
        }
        let selectedDateGroups = fairlyBudgetedDates(
            dateGroups,
            limit: maximumScheduledNotifications
        )

        for (event, selectedDates) in zip(enabledEvents, selectedDateGroups) {
            candidates.append(contentsOf: selectedDates.map {
                NotificationCandidate(event: event, date: $0)
            })
        }

        for candidate in candidates.sorted(by: { $0.date < $1.date }) {
            let content = UNMutableNotificationContent()
            content.title = candidate.event.title
            content.body = candidate.event.statusText(at: candidate.date)
            content.sound = .default
            content.userInfo = ["eventID": candidate.event.id.uuidString]

            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute],
                from: candidate.date
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let timestamp = Int(candidate.date.timeIntervalSince1970)
            let request = UNNotificationRequest(
                identifier: "\(identifierPrefix)\(candidate.event.id.uuidString).\(timestamp)",
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    func notificationDates(
        for event: CountdownEvent,
        settings: EventNotificationSettings,
        now: Date
    ) -> [Date] {
        let calendar = Calendar.current
        let targetDate = event.nextTargetDate(at: now, calendar: calendar)
        let eventDay = calendar.startOfDay(for: targetDate)
        let cutoff = targetDate

        func reminderDate(daysBefore: Int) -> Date? {
            guard let day = calendar.date(byAdding: .day, value: -daysBefore, to: eventDay),
                  let date = calendar.date(
                    bySettingHour: settings.hour,
                    minute: settings.minute,
                    second: 0,
                    of: day
                  ),
                  date > now,
                  date <= cutoff else { return nil }
            return date
        }

        let offsets: [Int]
        switch settings.cadence {
        case .off:
            offsets = []
        case .milestones:
            offsets = [100, 50, 30, 14, 7, 3, 1, 0]
        case .weekly:
            offsets = stride(from: max(0, event.daysRemaining(at: now)), through: 0, by: -7).map { $0 } + [0]
        case .custom:
            let interval = max(1, settings.customIntervalDays)
            offsets = stride(from: max(0, event.daysRemaining(at: now)), through: 0, by: -interval).map { $0 } + [0]
        case .daily:
            let days = max(0, event.daysRemaining(at: now))
            let dailyStart = min(days, 50)
            let daily = Array(stride(from: dailyStart, through: 0, by: -1))
            let earlierMonthly = days > 50
                ? Array(stride(from: days, through: 51, by: -30))
                : []
            offsets = earlierMonthly + daily
        }

        return Array(Set(offsets.compactMap(reminderDate(daysBefore:)))).sorted()
    }

    func budgetedDates(_ dates: [Date], limit: Int) -> [Date] {
        guard limit > 0 else { return [] }
        guard dates.count > limit, let finalDate = dates.last else { return dates }
        let upcoming = Array(dates.prefix(max(0, limit - 1)))
        return upcoming.contains(finalDate) ? upcoming : upcoming + [finalDate]
    }

    func fairlyBudgetedDates(
        _ dateGroups: [[Date]],
        limit: Int
    ) -> [[Date]] {
        guard limit > 0 else { return dateGroups.map { _ in [] } }

        let orderedIndices = dateGroups.indices.sorted { lhs, rhs in
            guard let leftDate = dateGroups[lhs].first else { return false }
            guard let rightDate = dateGroups[rhs].first else { return true }
            return leftDate < rightDate
        }
        var counts = Array(repeating: 0, count: dateGroups.count)
        var remaining = limit

        while remaining > 0 {
            var allocatedInRound = false
            for index in orderedIndices where remaining > 0 {
                guard counts[index] < dateGroups[index].count else { continue }
                counts[index] += 1
                remaining -= 1
                allocatedInRound = true
            }
            guard allocatedInRound else { break }
        }

        return zip(dateGroups, counts).map { dates, count in
            budgetedDates(dates, limit: count)
        }
    }
}

private struct NotificationCandidate: Sendable {
    let event: CountdownEvent
    let date: Date
}
