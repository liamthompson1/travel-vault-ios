import AppIntents
import SwiftUI
import WidgetKit

struct CountdownWidgetEntry: TimelineEntry {
    let date: Date
    let event: CountdownEvent?
}

struct CountdownEventEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Countdown"
    static let defaultQuery = CountdownEventQuery()

    let id: UUID
    let title: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)")
    }
}

struct CountdownEventQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [CountdownEventEntity] {
        SharedEventStorage.shared.loadEvents()
            .filter { identifiers.contains($0.id) }
            .map { CountdownEventEntity(id: $0.id, title: $0.title) }
    }

    func suggestedEntities() async throws -> [CountdownEventEntity] {
        SharedEventStorage.shared.loadEvents()
            .sorted { $0.nextTargetDate() < $1.nextTargetDate() }
            .map { CountdownEventEntity(id: $0.id, title: $0.title) }
    }

    func defaultResult() async -> CountdownEventEntity? {
        let events = SharedEventStorage.shared.loadEvents()
        let event = events.first(where: \.isFeatured)
            ?? events.filter { !$0.isPast() }.min(by: {
                $0.nextTargetDate() < $1.nextTargetDate()
            })
            ?? events.first
        return event.map { CountdownEventEntity(id: $0.id, title: $0.title) }
    }
}

struct CountdownSelectionIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose Countdown"
    static let description = IntentDescription("Choose which event this widget counts down to.")

    @Parameter(title: "Countdown")
    var event: CountdownEventEntity?
}

struct CountdownTimelineProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> CountdownWidgetEntry {
        CountdownWidgetEntry(
            date: .now,
            event: CountdownEvent(
                title: "Summer holiday",
                targetDate: Calendar.current.date(byAdding: .day, value: 42, to: .now) ?? .now,
                category: .holiday,
                theme: .ocean
            )
        )
    }

    func snapshot(for configuration: CountdownSelectionIntent, in context: Context) async -> CountdownWidgetEntry {
        CountdownWidgetEntry(date: .now, event: resolve(configuration))
    }

    func timeline(for configuration: CountdownSelectionIntent, in context: Context) async -> Timeline<CountdownWidgetEntry> {
        let event = resolve(configuration)
        let now = Date.now
        guard let event else {
            return Timeline(
                entries: [CountdownWidgetEntry(date: now, event: nil)],
                policy: .after(now.addingTimeInterval(3_600))
            )
        }

        let target = event.nextTargetDate(at: now)
        guard target > now else {
            return Timeline(
                entries: [CountdownWidgetEntry(date: now, event: event)],
                policy: .after(now.addingTimeInterval(3_600))
            )
        }

        let dayHorizon = now.addingTimeInterval(24 * 3_600)
        let end = min(dayHorizon, target)
        let fiveMinuteHorizon = min(now.addingTimeInterval(3_600), end)
        var dates = [now]
        var cursor = now.addingTimeInterval(5 * 60)

        while cursor < fiveMinuteHorizon {
            dates.append(cursor)
            cursor = cursor.addingTimeInterval(5 * 60)
        }

        cursor = max(cursor, fiveMinuteHorizon)
        while cursor < end {
            dates.append(cursor)
            cursor = cursor.addingTimeInterval(30 * 60)
        }

        if end > now, dates.last != end {
            dates.append(end)
        }

        let entries = dates.map { CountdownWidgetEntry(date: $0, event: event) }
        let reloadDate = end == target
            ? target.addingTimeInterval(60)
            : dayHorizon
        return Timeline(entries: entries, policy: .after(reloadDate))
    }

    private func resolve(_ configuration: CountdownSelectionIntent) -> CountdownEvent? {
        let events = SharedEventStorage.shared.loadEvents()
        if let selectedID = configuration.event?.id,
           let selected = events.first(where: { $0.id == selectedID }) {
            return selected
        }
        return events.first(where: \.isFeatured)
            ?? events.filter { !$0.isPast() }.min(by: {
                $0.nextTargetDate() < $1.nextTargetDate()
            })
            ?? events.first
    }
}

struct CountdownWidget: Widget {
    let kind = "CountdownWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: CountdownSelectionIntent.self,
            provider: CountdownTimelineProvider()
        ) { entry in
            CountdownWidgetView(entry: entry)
                .widgetURL(entry.event?.deepLink)
                .containerBackground(for: .widget) {
                    WidgetBackdrop(event: entry.event)
                }
        }
        .configurationDisplayName("Countdown")
        .description("Keep a holiday or special event in sight.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
        .contentMarginsDisabled()
    }
}
