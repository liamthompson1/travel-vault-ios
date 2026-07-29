import ImageIO
import SwiftUI
import UIKit
import WidgetKit

struct CountdownWidgetView: View {
    let entry: CountdownWidgetEntry
    var familyOverride: WidgetFamily?
    @Environment(\.widgetFamily) private var family

    init(entry: CountdownWidgetEntry, familyOverride: WidgetFamily? = nil) {
        self.entry = entry
        self.familyOverride = familyOverride
    }

    var body: some View {
        Group {
            switch familyOverride ?? family {
            case .accessoryCircular:
                AccessoryCircularCountdown(event: entry.event, now: entry.date)
            case .accessoryRectangular:
                AccessoryRectangularCountdown(event: entry.event, now: entry.date)
            case .accessoryInline:
                AccessoryInlineCountdown(event: entry.event, now: entry.date)
            case .systemMedium:
                MediumCountdown(event: entry.event, now: entry.date)
            case .systemLarge:
                LargeCountdown(event: entry.event, now: entry.date)
            default:
                SmallCountdown(event: entry.event, now: entry.date)
            }
        }
        .fontDesign(.rounded)
    }
}

struct WidgetBackdrop: View {
    let event: CountdownEvent?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let image = WidgetImageLoader.image(named: event?.imageFilename) {
                    CroppedEventImage(
                        image: image,
                        crop: event?.widgetImageCrop ?? .centered
                    )
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                } else {
                    LinearGradient(
                        colors: widgetColors(for: event?.theme ?? .ocean),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }

                LinearGradient(
                    colors: [.black.opacity(0.06), .black.opacity(0.62)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .clipped()
    }
}

private enum WidgetImageLoader {
    private static let maximumPixelSize = 900

    static func image(named filename: String?) -> UIImage? {
        guard let url = SharedEventStorage.shared.imageURL(named: filename),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: image)
    }
}

private struct SmallCountdown: View {
    let event: CountdownEvent?
    let now: Date

    var body: some View {
        Group {
            if let event {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: event.category.systemImage)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white.opacity(0.78))
                        Text(event.title)
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.78)
                    }
                    .padding(.trailing, 62)

                    Spacer(minLength: 0)

                    ThreeUnitCountdownDisplay(
                        snapshot: .init(event: event, now: now),
                        scale: .small
                    )
                }
                .overlay(alignment: .topTrailing) {
                    WidgetPinyataLogo(height: 60)
                }
            } else {
                EmptyWidgetContent(compact: true)
            }
        }
        .foregroundStyle(.white)
        .padding(12)
    }
}

private struct MediumCountdown: View {
    let event: CountdownEvent?
    let now: Date

    var body: some View {
        Group {
            if let event {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 7) {
                        Image(systemName: event.category.systemImage)
                        Text(event.category.title.uppercased())
                    }
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .tracking(1)
                    .foregroundStyle(.white.opacity(0.72))
                    .padding(.trailing, 72)

                    Text(event.title)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .padding(.trailing, 72)

                    Spacer(minLength: 0)

                    ThreeUnitCountdownDisplay(
                        snapshot: .init(event: event, now: now),
                        scale: .medium
                    )
                }
                .overlay(alignment: .topTrailing) {
                    WidgetPinyataLogo(height: 68)
                }
            } else {
                EmptyWidgetContent(compact: false)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
    }
}

private struct LargeCountdown: View {
    let event: CountdownEvent?
    let now: Date

    var body: some View {
        Group {
            if let event {
                VStack(alignment: .leading, spacing: 10) {
                    Label(
                        event.category.title.uppercased(),
                        systemImage: event.category.systemImage
                    )
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.72))
                    .padding(.trailing, 100)

                    Spacer(minLength: 0)

                    Text(event.title)
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.68)

                    ThreeUnitCountdownDisplay(
                        snapshot: .init(event: event, now: now),
                        scale: .large
                    )

                    Text(event.nextTargetDate(at: now).formatted(
                        date: .long,
                        time: event.includesTime ? .shortened : .omitted
                    ))
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
                }
                .overlay(alignment: .topTrailing) {
                    WidgetPinyataLogo(height: 92)
                }
            } else {
                EmptyWidgetContent(compact: false)
            }
        }
        .foregroundStyle(.white)
        .padding(22)
    }
}

private struct AccessoryCircularCountdown: View {
    let event: CountdownEvent?
    let now: Date

    var body: some View {
        if let event {
            let snapshot = CountdownSnapshot(event: event, now: now)
            Group {
                if let message = snapshot.message {
                    Image(systemName: message.systemImage)
                        .font(.system(size: 18, weight: .bold))
                        .accessibilityLabel(message.title)
                } else {
                    HStack(spacing: 2) {
                        accessoryUnit(snapshot.components.days, label: "D")
                        accessoryUnit(snapshot.components.hours, label: "H")
                        accessoryUnit(snapshot.components.minutes, label: "M")
                    }
                    .minimumScaleFactor(0.65)
                }
            }
            .accessibilityLabel(snapshot.accessibilityLabel)
        } else {
            Image(systemName: "hourglass")
        }
    }

    private func accessoryUnit(_ value: Int, label: String) -> some View {
        HStack(spacing: 1) {
            Text("\(value)")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .monospacedDigit()
            Text(label)
                .font(.system(size: 6, weight: .bold, design: .rounded))
                .opacity(0.72)
        }
    }
}

private struct AccessoryRectangularCountdown: View {
    let event: CountdownEvent?
    let now: Date

    var body: some View {
        if let event {
            let snapshot = CountdownSnapshot(event: event, now: now)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.title)
                    .font(.system(.headline, design: .rounded, weight: .semibold))
                    .lineLimit(1)

                if let message = snapshot.message {
                    Label(message.title, systemImage: message.systemImage)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                } else {
                    HStack(spacing: 8) {
                        accessoryValue(snapshot.components.days, label: "DAYS")
                        accessoryValue(snapshot.components.hours, label: "HRS")
                        accessoryValue(snapshot.components.minutes, label: "MINS")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(snapshot.accessibilityLabel)
        } else {
            Label("Add a countdown", systemImage: "hourglass")
        }
    }

    private func accessoryValue(_ value: Int, label: String) -> some View {
        VStack(alignment: .leading, spacing: -1) {
            Text("\(value)")
                .font(.system(.caption, design: .rounded, weight: .bold))
                .monospacedDigit()
            Text(label)
                .font(.system(size: 6, weight: .bold, design: .rounded))
                .opacity(0.7)
        }
    }
}

private struct AccessoryInlineCountdown: View {
    let event: CountdownEvent?
    let now: Date

    var body: some View {
        if let event {
            let snapshot = CountdownSnapshot(event: event, now: now)
            if let message = snapshot.message {
                Label(
                    "\(event.title) · \(message.title)",
                    systemImage: message.systemImage
                )
            } else {
                Label(
                    "\(event.title) · \(snapshot.components.days)d \(snapshot.components.hours)h \(snapshot.components.minutes)m",
                    systemImage: event.category.systemImage
                )
            }
        } else {
            Label("Add a countdown", systemImage: "hourglass")
        }
    }
}

private struct ThreeUnitCountdownDisplay: View {
    let snapshot: CountdownSnapshot
    let scale: CountdownTileScale

    var body: some View {
        Group {
            if let message = snapshot.message {
                Label(message.title, systemImage: message.systemImage)
                    .font(.system(
                        size: scale.messageSize,
                        weight: .bold,
                        design: .rounded
                    ))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: scale.minimumHeight)
                    .background(
                        .white.opacity(0.10),
                        in: .rect(cornerRadius: scale.cornerRadius)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: scale.cornerRadius)
                            .strokeBorder(.white.opacity(0.18), lineWidth: 0.75)
                    }
            } else {
                HStack(spacing: scale.spacing) {
                    ForEach(units) { unit in
                        CountdownUnitTile(unit: unit, scale: scale)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(snapshot.accessibilityLabel)
    }

    private var units: [CountdownUnit] {
        [
            CountdownUnit(
                value: snapshot.components.days,
                label: "DAYS",
                padsToTwoDigits: false
            ),
            CountdownUnit(
                value: snapshot.components.hours,
                label: "HOURS",
                padsToTwoDigits: false
            ),
            CountdownUnit(
                value: snapshot.components.minutes,
                label: "MINS",
                padsToTwoDigits: true
            )
        ]
    }
}

private struct CountdownUnitTile: View {
    let unit: CountdownUnit
    let scale: CountdownTileScale

    var body: some View {
        VStack(spacing: scale.labelSpacing) {
            Text(unit.displayValue)
                .font(.system(size: scale.numberSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.48)

            Text(unit.label)
                .font(.system(size: scale.labelSize, weight: .bold, design: .rounded))
                .tracking(scale.tracking)
                .foregroundStyle(.white.opacity(0.72))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: scale.minimumHeight)
        .padding(.horizontal, scale.horizontalPadding)
        .background(.white.opacity(0.10), in: .rect(cornerRadius: scale.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: scale.cornerRadius)
                .strokeBorder(.white.opacity(0.18), lineWidth: 0.75)
        }
    }
}

private struct WidgetPinyataLogo: View {
    let height: CGFloat

    var body: some View {
        Image(
            "logo-pinata",
            bundle: Bundle(for: WidgetAssetBundleMarker.self)
        )
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .accessibilityLabel("Holiday Extras")
    }
}

final class WidgetAssetBundleMarker {}

private struct EmptyWidgetContent: View {
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "hourglass")
                .font(.system(size: compact ? 18 : 24, weight: .semibold))
                .foregroundStyle(.white.opacity(0.78))
            Spacer(minLength: 0)
            Text("Add a countdown")
                .font(.system(
                    compact ? .headline : .title2,
                    design: .rounded,
                    weight: .bold
                ))
            if !compact {
                Text("Create one in the app, then choose it here.")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
            }
        }
    }
}

private struct CountdownSnapshot {
    let components: CountdownComponents
    let state: CountdownLifecycleState

    init(event: CountdownEvent, now: Date) {
        components = event.countdown(at: now)
        state = event.lifecycleState(at: now)
    }

    var message: (title: String, systemImage: String)? {
        switch state {
        case .upcoming:
            return nil
        case .happening:
            return ("It’s time!", "party.popper.fill")
        case .onHoliday:
            return ("On holiday now", "sun.horizon.fill")
        case .welcomeHome:
            return ("Welcome home", "house.fill")
        case .completed:
            return ("Countdown complete", "sparkles")
        }
    }

    var accessibilityLabel: String {
        if let message { return message.title }
        return "\(components.days) days, \(components.hours) hours, \(components.minutes) minutes"
    }
}

private struct CountdownUnit: Identifiable {
    let value: Int
    let label: String
    let padsToTwoDigits: Bool

    var id: String { label }
    var displayValue: String {
        padsToTwoDigits ? String(format: "%02d", value) : "\(value)"
    }
}

private enum CountdownTileScale {
    case small
    case medium
    case large

    var numberSize: CGFloat {
        switch self {
        case .small: 18
        case .medium: 27
        case .large: 42
        }
    }

    var labelSize: CGFloat {
        switch self {
        case .small: 6
        case .medium: 7
        case .large: 9
        }
    }

    var messageSize: CGFloat {
        switch self {
        case .small: 14
        case .medium: 19
        case .large: 28
        }
    }

    var minimumHeight: CGFloat {
        switch self {
        case .small: 52
        case .medium: 60
        case .large: 88
        }
    }

    var horizontalPadding: CGFloat {
        switch self {
        case .small: 3
        case .medium: 5
        case .large: 8
        }
    }

    var cornerRadius: CGFloat {
        switch self {
        case .small: 9
        case .medium: 13
        case .large: 18
        }
    }

    var spacing: CGFloat {
        switch self {
        case .small: 5
        case .medium: 7
        case .large: 10
        }
    }

    var labelSpacing: CGFloat {
        switch self {
        case .small: -1
        case .medium, .large: 1
        }
    }

    var tracking: CGFloat {
        switch self {
        case .small: 0.4
        case .medium: 0.7
        case .large: 1
        }
    }

}

private func widgetColors(for theme: EventTheme) -> [Color] {
    switch theme {
    case .ocean: [.indigo, .blue, .cyan]
    case .sunset: [.purple, .pink, .orange]
    case .lagoon: [.teal, .cyan, .blue]
    case .violet: [.indigo, .purple, .pink]
    case .forest: [.green, .teal, .blue]
    case .celebration: [.pink, .orange, .yellow]
    }
}
