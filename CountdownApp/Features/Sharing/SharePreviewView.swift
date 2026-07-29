import SwiftUI
import UIKit

struct SharePreviewView: View {
    let event: CountdownEvent
    let imageData: Data?

    @Environment(\.dismiss) private var dismiss
    @State private var format = ShareFormat.story
    @State private var payload: SharePayload?
    @State private var previewImage: UIImage?

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Picker("Format", selection: $format) {
                    ForEach(ShareFormat.allCases) { format in
                        Text(format.title).tag(format)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .accessibilityIdentifier("share-format-picker")

                GeometryReader { _ in
                    Group {
                        if let previewImage {
                            Image(uiImage: previewImage)
                                .resizable()
                                .scaledToFit()
                                .id(previewSelectionID)
                                .transition(
                                    .opacity.combined(
                                        with: .scale(scale: 0.985)
                                    )
                                )
                        } else {
                            ProgressView()
                                .controlSize(.large)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                    .accessibilityElement()
                    .accessibilityLabel(
                        "Standard, \(format.title) share preview"
                    )
                    .accessibilityIdentifier("share-card-\(format.rawValue)")
                }
                .task(id: previewSelectionID) {
                    let rendered = ShareImageRenderer.render(
                        event: event,
                        imageData: imageData,
                        format: format,
                        template: .classic
                    )
                    withAnimation(.easeInOut(duration: 0.2)) {
                        previewImage = rendered
                    }
                }
            }
            .padding(.vertical, 12)
            .navigationTitle("Share countdown")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        CountdownAnalytics.trackClick(
                            "share_preview_dismissed",
                            value: format.rawValue
                        )
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Share", systemImage: "square.and.arrow.up") {
                        renderAndShare()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .trackCountdownRageTaps()
        .sheet(item: $payload) { payload in
            ActivityView(items: [payload.image, shareMessage]) {
                activityType,
                completed in
                if completed {
                    CountdownAnalytics.trackAutomatic(
                        "share_completed",
                        value: activityType ?? "unknown"
                    )
                } else {
                    CountdownAnalytics.trackClick(
                        "share_cancelled",
                        value: activityType ?? "none"
                    )
                }
            }
                .presentationDetents([.medium, .large])
        }
        .onAppear {
            CountdownAnalytics.trackPage(.share)
            CountdownAnalytics.trackAutomatic(
                "share_format_shown",
                value: format.rawValue
            )
        }
        .onChange(of: format) { _, format in
            CountdownAnalytics.trackCapture(
                "share_format_selected",
                value: format.rawValue
            )
        }
    }

    @MainActor
    private func renderAndShare() {
        CountdownAnalytics.trackClick(
            "share_sheet_opened",
            value: format.rawValue
        )
        if let image = ShareImageRenderer.render(
            event: event,
            imageData: imageData,
            format: format,
            template: .classic
        ) {
            payload = SharePayload(image: image)
        }
    }

    private var previewSelectionID: String {
        format.rawValue
    }

    private var shareMessage: String {
        let copy = ShareCopy(event: event)
        return "\(copy.caption) ✨ \(event.deepLink.absoluteString)"
    }
}

struct ShareCard: View {
    let event: CountdownEvent
    let imageData: Data?
    let format: ShareFormat
    let template: ShareTemplate
    let now: Date

    init(
        event: CountdownEvent,
        imageData: Data?,
        format: ShareFormat,
        template: ShareTemplate = .classic,
        now: Date = .now
    ) {
        self.event = event
        self.imageData = imageData
        self.format = format
        self.template = template
        self.now = now
    }

    var body: some View {
        ZStack {
            switch template {
            case .classic:
                ShareCardBackdrop(
                    event: event,
                    imageData: imageData,
                    size: format.size
                )
                .frame(width: format.size.width, height: format.size.height)

                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.48), location: 0),
                        .init(color: .black.opacity(0.05), location: 0.38),
                        .init(color: .black.opacity(0.78), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                classicTemplate

            case .postcard:
                postcardTemplate

            case .bigDays:
                posterTemplate
            }
        }
        .frame(width: format.size.width, height: format.size.height)
        .clipped()
    }

    private var copy: ShareCopy {
        ShareCopy(event: event, now: now)
    }

    private var countdown: CountdownComponents {
        event.countdown(at: now)
    }

    private var classicTemplate: some View {
        VStack(spacing: 0) {
            ShareCardHeader(event: event, format: format)

            Spacer(minLength: format.minimumOuterSpacing)

            VStack(alignment: .leading, spacing: format.heroSpacing) {
                Text(copy.kicker.uppercased())
                    .font(.countdown(size: format.kickerSize, weight: .bold))
                    .tracking(format.kickerTracking)
                    .foregroundStyle(.white.opacity(0.82))

                ShareEventTitle(
                    event: event,
                    format: format,
                    alignment: .leading
                )

                ShareCountdownStrip(
                    countdown: countdown,
                    format: format,
                    includesDays: true
                )
            }

            Spacer(minLength: format.minimumOuterSpacing)
        }
        .padding(format.outerPadding)
        .frame(
            width: format.size.width,
            height: format.size.height,
            alignment: .top
        )
    }

    private var postcardTemplate: some View {
        ZStack {
            Color(red: 0.965, green: 0.94, blue: 0.87)

            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    ShareCardBackdrop(
                        event: event,
                        imageData: imageData,
                        size: CGSize(
                            width: format.size.width
                                - (format.postcardPhotoInset * 2),
                            height: format.postcardPhotoHeight
                        )
                    )
                    .frame(
                        width: format.size.width
                            - (format.postcardPhotoInset * 2),
                        height: format.postcardPhotoHeight
                    )
                    .clipShape(
                        .rect(cornerRadius: format.postcardPhotoCornerRadius)
                    )

                    LinearGradient(
                        colors: [.black.opacity(0.38), .clear],
                        startPoint: .top,
                        endPoint: .center
                    )
                    .clipShape(
                        .rect(cornerRadius: format.postcardPhotoCornerRadius)
                    )

                    HStack {
                        Text("PINYATA POST")
                            .font(
                                .countdown(
                                    size: format.postcardMastheadSize,
                                    weight: .bold
                                )
                            )
                            .tracking(format.kickerTracking)
                            .foregroundStyle(.white)

                        Spacer()

                        Image("logo-pinata")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(height: format.logoHeight)
                    }
                    .padding(format.postcardPhotoContentPadding)
                }
                .frame(height: format.postcardPhotoHeight)
                .padding(.horizontal, format.postcardPhotoInset)
                .padding(.top, format.postcardPhotoInset)

                VStack(alignment: .leading, spacing: format.postcardPaperSpacing) {
                    HStack(alignment: .top, spacing: format.postcardPaperSpacing) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(copy.kicker.uppercased())
                                .font(
                                    .countdown(
                                        size: format.postcardKickerSize,
                                        weight: .bold
                                    )
                                )
                                .tracking(format.kickerTracking)
                                .foregroundStyle(
                                    Color(red: 0.34, green: 0.2, blue: 0.48)
                                )

                            Text(event.title)
                                .font(
                                    .countdown(
                                        size: format.postcardTitleSize,
                                        weight: .bold
                                    )
                                )
                                .foregroundStyle(
                                    Color(red: 0.12, green: 0.1, blue: 0.14)
                                )
                                .lineLimit(3)
                                .minimumScaleFactor(0.52)
                                .allowsTightening(true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        SharePostcardStamp(
                            event: event,
                            format: format
                        )
                    }

                    Spacer(minLength: 0)

                    Rectangle()
                        .fill(Color.black.opacity(0.18))
                        .frame(height: 2)

                    HStack(alignment: .center, spacing: 20) {
                        if let destination = copy.destination {
                            Text(destination.uppercased())
                                .font(
                                    .countdown(
                                        size: format.postcardDestinationSize,
                                        weight: .bold
                                    )
                                )
                                .tracking(format.destinationTracking)
                                .foregroundStyle(
                                    Color(red: 0.34, green: 0.2, blue: 0.48)
                                )
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        } else {
                            Label(
                                event.category.title.uppercased(),
                                systemImage: event.category.systemImage
                            )
                            .font(
                                .countdown(
                                    size: format.postcardDestinationSize,
                                    weight: .bold
                                )
                            )
                            .foregroundStyle(
                                Color(red: 0.34, green: 0.2, blue: 0.48)
                            )
                        }

                        Spacer()

                        Text(
                            event.nextTargetDate(at: now).formatted(
                                .dateTime
                                    .day()
                                    .month(.abbreviated)
                                    .year()
                            )
                            .uppercased()
                        )
                        .font(
                            .countdown(
                                size: format.postcardDestinationSize,
                                weight: .bold
                            )
                        )
                        .foregroundStyle(.black.opacity(0.55))
                    }

                    SharePostcardCountdownRow(
                        countdown: countdown,
                        format: format
                    )
                }
                .padding(format.postcardPaperPadding)
            }
        }
        .frame(
            width: format.size.width,
            height: format.size.height
        )
    }

    private var posterTemplate: some View {
        ZStack {
            Color(red: 0.965, green: 0.94, blue: 0.87)

            VStack(spacing: 0) {
                ZStack {
                    ShareCardBackdrop(
                        event: event,
                        imageData: imageData,
                        size: CGSize(
                            width: format.size.width,
                            height: format.posterPhotoHeight
                        )
                    )
                    .frame(
                        width: format.size.width,
                        height: format.posterPhotoHeight
                    )
                    .clipped()

                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0.5), location: 0),
                            .init(color: .clear, location: 0.35),
                            .init(color: .clear, location: 0.55),
                            .init(color: .black.opacity(0.76), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top) {
                            Label(
                                event.category.title.uppercased(),
                                systemImage: event.category.systemImage
                            )
                            .font(
                                .countdown(
                                    size: format.posterCategorySize,
                                    weight: .bold
                                )
                            )
                            .tracking(format.categoryTracking)
                            .foregroundStyle(.white)

                            Spacer()

                            Image("logo-pinata")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(height: format.logoHeight)
                                .accessibilityLabel("Holiday Extras")
                        }

                        Spacer(minLength: format.posterMinimumSpacing)

                        VStack(
                            alignment: .leading,
                            spacing: format.posterTitleSpacing
                        ) {
                            Text(copy.kicker.uppercased())
                                .font(
                                    .countdown(
                                        size: format.posterKickerSize,
                                        weight: .bold
                                    )
                                )
                                .tracking(format.kickerTracking)
                                .foregroundStyle(.white.opacity(0.82))

                            Text(event.title)
                                .font(
                                    .countdown(
                                        size: format.posterTitleSize,
                                        weight: .bold
                                    )
                                )
                                .foregroundStyle(.white)
                                .lineLimit(3)
                                .minimumScaleFactor(0.5)
                                .allowsTightening(true)
                                .shadow(
                                    color: .black.opacity(0.3),
                                    radius: 12,
                                    y: 6
                                )
                        }
                    }
                    .padding(format.posterContentPadding)
                }
                .frame(height: format.posterPhotoHeight)

                Rectangle()
                    .fill(.yellow)
                    .frame(height: format.posterRuleHeight)

                VStack(
                    alignment: .leading,
                    spacing: format.posterContentSpacing
                ) {
                    HStack(
                        alignment: .center,
                        spacing: format.posterHeroSpacing
                    ) {
                        SharePosterDaysBadge(
                            countdown: countdown,
                            label: posterDaysLabel,
                            format: format
                        )

                        Rectangle()
                            .fill(Color.black.opacity(0.16))
                            .frame(
                                width: format.posterDividerWidth,
                                height: format.posterCountdownDividerHeight
                            )

                        SharePosterTimeRow(
                            countdown: countdown,
                            format: format
                        )
                    }

                    Rectangle()
                        .fill(Color.black.opacity(0.16))
                        .frame(height: format.posterDividerWidth)

                    HStack(spacing: format.posterTitleSpacing) {
                        Label(
                            posterDestination,
                            systemImage: "location.fill"
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)

                        Spacer(minLength: format.posterTitleSpacing)

                        Text(
                            event.nextTargetDate(at: now).formatted(
                                .dateTime
                                    .day()
                                    .month(.abbreviated)
                                    .year()
                            )
                            .uppercased()
                        )
                        .lineLimit(1)
                    }
                    .font(
                        .countdown(
                            size: format.posterDestinationSize,
                            weight: .bold
                        )
                    )
                    .tracking(format.destinationTracking)
                    .foregroundStyle(
                        Color(red: 0.24, green: 0.12, blue: 0.33)
                    )
                }
                .padding(format.posterContentPadding)
                .frame(
                    height: format.size.height
                        - format.posterPhotoHeight
                        - format.posterRuleHeight,
                    alignment: .center
                )
            }
        }
        .frame(
            width: format.size.width,
            height: format.size.height
        )
    }

    private var posterDestination: String {
        copy.destination?.replacingOccurrences(
            of: "Next stop · ",
            with: "",
            options: [.caseInsensitive, .anchored]
        )
            ?? event.category.title
    }

    private var posterDaysLabel: String {
        switch event.lifecycleState(at: now) {
        case .onHoliday:
            "ON HOLIDAY"
        case .welcomeHome:
            "WELCOME HOME"
        case .happening:
            "TODAY"
        case .completed:
            "COMPLETE"
        case .upcoming:
            countdown.days == 1 ? "DAY TO GO" : "DAYS TO GO"
        }
    }
}

private struct ShareCardBackdrop: View {
    let event: CountdownEvent
    let imageData: Data?
    let size: CGSize

    var body: some View {
        ZStack {
            if let imageData, let image = UIImage(data: imageData) {
                CroppedEventImage(
                    image: image,
                    crop: event.countdownImageCrop ?? .centered
                )
                    .frame(width: size.width, height: size.height)
                    .clipped()
            } else {
                EventBackdrop(event: event, imageData: nil)
                    .frame(width: size.width, height: size.height)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }
}

private struct ShareCardHeader: View {
    let event: CountdownEvent
    let format: ShareFormat
    var reversesContent = false

    var body: some View {
        HStack {
            if reversesContent {
                logo
                Spacer()
                category
            } else {
                category
                Spacer()
                logo
            }
        }
    }

    private var category: some View {
        Label(
            event.category.title.uppercased(),
            systemImage: event.category.systemImage
        )
        .font(.countdown(size: format.categorySize, weight: .bold))
        .tracking(format.categoryTracking)
        .foregroundStyle(.white)
        .padding(.horizontal, format.categoryHorizontalPadding)
        .padding(.vertical, format.categoryVerticalPadding)
        .background(.white.opacity(0.14), in: .capsule)
        .overlay {
            Capsule()
                .stroke(.white.opacity(0.34), lineWidth: 2)
        }
    }

    private var logo: some View {
        Image("logo-pinata")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: format.logoHeight)
            .accessibilityLabel("Holiday Extras")
    }
}

private struct ShareEventTitle: View {
    let event: CountdownEvent
    let format: ShareFormat
    var alignment = TextAlignment.center
    var size: CGFloat?

    var body: some View {
        Text(event.title)
            .font(
                .countdown(
                    size: size ?? format.titleSize,
                    weight: .bold
                )
            )
            .foregroundStyle(.white)
            .multilineTextAlignment(alignment)
            .lineLimit(format.titleLineLimit)
            .minimumScaleFactor(0.48)
            .allowsTightening(true)
            .shadow(color: .black.opacity(0.34), radius: 12, y: 5)
            .frame(
                maxWidth: .infinity,
                alignment: alignment == .leading ? .leading : .center
            )
    }
}

private struct SharePostcardStamp: View {
    let event: CountdownEvent
    let format: ShareFormat

    var body: some View {
        VStack(spacing: 8) {
            Image("logo-pinata")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(height: format.postcardStampLogoHeight)

            Text(event.category.title.uppercased())
                .font(
                    .countdown(
                        size: format.postcardStampLabelSize,
                        weight: .bold
                    )
                )
                .tracking(1.5)
                .foregroundStyle(
                    Color(red: 0.34, green: 0.2, blue: 0.48)
                )
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(
            width: format.postcardStampSize,
            height: format.postcardStampSize
        )
        .background(.white.opacity(0.46))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(
                    Color(red: 0.34, green: 0.2, blue: 0.48)
                        .opacity(0.72),
                    style: StrokeStyle(
                        lineWidth: 3,
                        dash: [8, 6]
                    )
                )
        }
        .rotationEffect(.degrees(3))
    }
}

private struct SharePostcardCountdownRow: View {
    let countdown: CountdownComponents
    let format: ShareFormat

    private var units: [ShareCountdownUnit] {
        ShareCountdownUnit.all(countdown)
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(units) { unit in
                VStack(spacing: 5) {
                    Text(unit.value)
                        .font(
                            .countdown(
                                size: format.postcardCountdownNumberSize,
                                weight: .bold
                            )
                        )
                        .monospacedDigit()
                        .foregroundStyle(
                            Color(red: 0.12, green: 0.1, blue: 0.14)
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)

                    Text(unit.label)
                        .font(
                            .countdown(
                                size: format.postcardCountdownLabelSize,
                                weight: .bold
                            )
                        )
                        .tracking(format.unitLabelTracking)
                        .foregroundStyle(
                            Color(red: 0.34, green: 0.2, blue: 0.48)
                        )
                }
                .frame(maxWidth: .infinity)
                .accessibilityLabel(
                    "\(unit.value) \(unit.label.lowercased())"
                )
                .accessibilityIdentifier(
                    "share-countdown-unit-\(unit.index)"
                )

                if unit.index != units.last?.index {
                    Rectangle()
                        .fill(Color.black.opacity(0.16))
                        .frame(width: 2, height: format.postcardCountdownDividerHeight)
                }
            }
        }
    }
}

private struct SharePosterDaysBadge: View {
    let countdown: CountdownComponents
    let label: String
    let format: ShareFormat

    var body: some View {
        VStack(spacing: format.posterBadgeSpacing) {
            Text("\(countdown.days)")
                .font(
                    .countdown(
                        size: format.posterDayNumberSize,
                        weight: .bold
                    )
                )
                .monospacedDigit()
                .foregroundStyle(
                    Color(red: 0.24, green: 0.12, blue: 0.33)
                )
                .lineLimit(1)
                .minimumScaleFactor(0.5)

            Text(label)
                .font(
                    .countdown(
                        size: format.posterDayLabelSize,
                        weight: .bold
                    )
                )
                .tracking(format.destinationTracking)
                .foregroundStyle(
                    Color(red: 0.34, green: 0.2, blue: 0.48)
                )
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(
            width: format.posterDayColumnWidth,
            alignment: .leading
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(countdown.days) \(label.lowercased())")
        .accessibilityIdentifier("share-countdown-unit-0")
    }
}

private struct SharePosterTimeRow: View {
    let countdown: CountdownComponents
    let format: ShareFormat

    private var units: [ShareCountdownUnit] {
        Array(ShareCountdownUnit.all(countdown).dropFirst())
    }

    var body: some View {
        VStack(spacing: format.posterTimeSpacing) {
            Text("COUNTING DOWN")
                .font(
                    .countdown(
                        size: format.posterTimeHeadingSize,
                        weight: .bold
                    )
                )
                .tracking(format.kickerTracking)
                .foregroundStyle(
                    Color(red: 0.34, green: 0.2, blue: 0.48)
                )
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 0) {
                ForEach(units) { unit in
                    VStack(spacing: format.posterTimeUnitSpacing) {
                        Text(unit.value)
                            .font(
                                .countdown(
                                    size: format.posterTimeNumberSize,
                                    weight: .bold
                                )
                            )
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)

                        Text(unit.label)
                            .font(
                                .countdown(
                                    size: format.posterTimeUnitSize,
                                    weight: .bold
                                )
                            )
                            .tracking(format.unitLabelTracking)
                            .foregroundStyle(
                                Color(red: 0.34, green: 0.2, blue: 0.48)
                            )
                    }
                    .foregroundStyle(
                        Color(red: 0.24, green: 0.12, blue: 0.33)
                    )
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(
                        "\(unit.value) \(unit.label.lowercased())"
                    )
                    .accessibilityIdentifier(
                        "share-countdown-unit-\(unit.index)"
                    )
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct ShareCountdownStrip: View {
    let countdown: CountdownComponents
    let format: ShareFormat
    let includesDays: Bool

    private var units: [ShareCountdownUnit] {
        let all = ShareCountdownUnit.all(countdown)
        return includesDays ? all : Array(all.dropFirst())
    }

    var body: some View {
        HStack(spacing: format.unitSpacing) {
            ForEach(units) { unit in
                ShareCountdownTile(unit: unit, format: format)
            }
        }
    }
}

private struct ShareCountdownTile: View {
    let unit: ShareCountdownUnit
    let format: ShareFormat

    var body: some View {
        VStack(spacing: format.unitLabelSpacing) {
            Text(unit.value)
                .font(.countdown(size: format.unitNumberSize, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)

            Text(unit.label)
                .font(.countdown(size: format.unitLabelSize, weight: .bold))
                .tracking(format.unitLabelTracking)
                .foregroundStyle(.white.opacity(0.78))
                .lineLimit(1)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, format.unitVerticalPadding)
        .background(
            .white.opacity(0.14),
            in: .rect(cornerRadius: format.unitCornerRadius)
        )
        .overlay {
            RoundedRectangle(cornerRadius: format.unitCornerRadius)
                .stroke(.white.opacity(0.34), lineWidth: 2)
        }
        .shadow(color: .black.opacity(0.22), radius: 16, y: 8)
        .accessibilityLabel("\(unit.value) \(unit.label.lowercased())")
        .accessibilityIdentifier("share-countdown-unit-\(unit.index)")
    }
}

private struct ShareCountdownUnit: Identifiable {
    let index: Int
    let value: String
    let label: String

    var id: Int { index }

    static func all(_ countdown: CountdownComponents) -> [Self] {
        [
            Self(index: 0, value: "\(countdown.days)", label: "DAYS"),
            Self(
                index: 1,
                value: String(format: "%02d", countdown.hours),
                label: "HRS"
            ),
            Self(
                index: 2,
                value: String(format: "%02d", countdown.minutes),
                label: "MINS"
            ),
            Self(
                index: 3,
                value: String(format: "%02d", countdown.seconds),
                label: "SECS"
            )
        ]
    }
}

enum ShareTemplate: String, CaseIterable, Identifiable {
    case classic
    case postcard
    case bigDays

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: "Standard"
        case .postcard: "Postcard"
        case .bigDays: "Poster"
        }
    }

    var systemImage: String {
        switch self {
        case .classic: "photo.fill"
        case .postcard: "envelope.fill"
        case .bigDays: "rectangle.portrait.fill"
        }
    }
}

enum ShareFormat: String, CaseIterable, Identifiable {
    case story
    case post
    case square

    var id: String { rawValue }

    var title: String {
        switch self {
        case .story: "Story"
        case .post: "Feed"
        case .square: "Square"
        }
    }

    var size: CGSize {
        switch self {
        case .story: CGSize(width: 1_080, height: 1_920)
        case .post: CGSize(width: 1_080, height: 1_350)
        case .square: CGSize(width: 1_080, height: 1_080)
        }
    }

    var outerPadding: CGFloat { self == .story ? 72 : (self == .post ? 60 : 52) }
    var minimumOuterSpacing: CGFloat { self == .story ? 64 : 36 }
    var heroSpacing: CGFloat { self == .story ? 54 : (self == .post ? 40 : 30) }
    var categorySize: CGFloat { self == .story ? 32 : (self == .post ? 28 : 24) }
    var categoryTracking: CGFloat { self == .story ? 4 : 3 }
    var categoryHorizontalPadding: CGFloat { self == .story ? 32 : 26 }
    var categoryVerticalPadding: CGFloat { self == .story ? 20 : 16 }
    var logoHeight: CGFloat { self == .story ? 120 : (self == .post ? 98 : 82) }
    var titleSize: CGFloat {
        switch self {
        case .story: 130
        case .post: 106
        case .square: 88
        }
    }
    var titleLineLimit: Int { 3 }
    var unitSpacing: CGFloat { self == .story ? 16 : (self == .post ? 12 : 10) }
    var unitNumberSize: CGFloat { self == .story ? 116 : (self == .post ? 98 : 82) }
    var unitLabelSize: CGFloat { self == .story ? 32 : (self == .post ? 28 : 24) }
    var unitLabelSpacing: CGFloat { self == .story ? 13 : 10 }
    var unitLabelTracking: CGFloat { self == .story ? 5 : 4 }
    var unitVerticalPadding: CGFloat { self == .story ? 38 : (self == .post ? 31 : 25) }
    var unitCornerRadius: CGFloat { self == .story ? 38 : (self == .post ? 32 : 27) }
    var kickerSize: CGFloat { self == .story ? 34 : (self == .post ? 29 : 25) }
    var kickerTracking: CGFloat { self == .story ? 5 : 4 }
    var destinationTracking: CGFloat { self == .story ? 3 : 2 }
    var postcardPhotoInset: CGFloat { self == .story ? 48 : (self == .post ? 36 : 30) }
    var postcardPhotoHeight: CGFloat {
        switch self {
        case .story: 860
        case .post: 540
        case .square: 390
        }
    }
    var postcardPhotoCornerRadius: CGFloat { self == .story ? 34 : (self == .post ? 28 : 24) }
    var postcardPhotoContentPadding: CGFloat { self == .story ? 38 : (self == .post ? 32 : 26) }
    var postcardMastheadSize: CGFloat { self == .story ? 30 : (self == .post ? 25 : 21) }
    var postcardPaperPadding: CGFloat { self == .story ? 60 : (self == .post ? 48 : 40) }
    var postcardPaperSpacing: CGFloat { self == .story ? 28 : (self == .post ? 21 : 16) }
    var postcardKickerSize: CGFloat { self == .story ? 30 : (self == .post ? 25 : 21) }
    var postcardTitleSize: CGFloat {
        switch self {
        case .story: 100
        case .post: 76
        case .square: 62
        }
    }
    var postcardDestinationSize: CGFloat { self == .story ? 26 : (self == .post ? 22 : 18) }
    var postcardStampSize: CGFloat { self == .story ? 170 : (self == .post ? 138 : 108) }
    var postcardStampLogoHeight: CGFloat { self == .story ? 92 : (self == .post ? 72 : 54) }
    var postcardStampLabelSize: CGFloat { self == .story ? 18 : (self == .post ? 15 : 12) }
    var postcardCountdownNumberSize: CGFloat { self == .story ? 86 : (self == .post ? 68 : 56) }
    var postcardCountdownLabelSize: CGFloat { self == .story ? 24 : (self == .post ? 20 : 17) }
    var postcardCountdownDividerHeight: CGFloat { self == .story ? 98 : (self == .post ? 80 : 68) }
    var posterPhotoHeight: CGFloat {
        switch self {
        case .story: 1_280
        case .post: 850
        case .square: 640
        }
    }
    var posterContentPadding: CGFloat { self == .story ? 64 : (self == .post ? 52 : 44) }
    var posterContentSpacing: CGFloat { self == .story ? 30 : (self == .post ? 24 : 18) }
    var posterHeroSpacing: CGFloat { self == .story ? 34 : (self == .post ? 28 : 22) }
    var posterTitleSpacing: CGFloat { self == .story ? 20 : (self == .post ? 16 : 12) }
    var posterCategorySize: CGFloat { self == .story ? 30 : (self == .post ? 25 : 21) }
    var posterKickerSize: CGFloat { self == .story ? 28 : (self == .post ? 23 : 19) }
    var posterTitleSize: CGFloat { self == .story ? 126 : (self == .post ? 98 : 76) }
    var posterDestinationSize: CGFloat { self == .story ? 24 : (self == .post ? 20 : 17) }
    var posterMinimumSpacing: CGFloat { self == .story ? 48 : (self == .post ? 36 : 28) }
    var posterRuleHeight: CGFloat { self == .story ? 18 : (self == .post ? 14 : 12) }
    var posterDividerWidth: CGFloat { self == .story ? 3 : 2 }
    var posterCountdownDividerHeight: CGFloat {
        self == .story ? 210 : (self == .post ? 164 : 132)
    }
    var posterDayColumnWidth: CGFloat { self == .story ? 265 : (self == .post ? 210 : 168) }
    var posterBadgeSpacing: CGFloat { self == .story ? 10 : 7 }
    var posterDayNumberSize: CGFloat {
        switch self {
        case .story: 176
        case .post: 136
        case .square: 108
        }
    }
    var posterDayLabelSize: CGFloat { self == .story ? 25 : (self == .post ? 20 : 17) }
    var posterTimeSpacing: CGFloat { self == .story ? 20 : (self == .post ? 16 : 12) }
    var posterTimeUnitSpacing: CGFloat { self == .story ? 8 : 6 }
    var posterTimeHeadingSize: CGFloat { self == .story ? 24 : (self == .post ? 20 : 17) }
    var posterTimeNumberSize: CGFloat { self == .story ? 86 : (self == .post ? 68 : 54) }
    var posterTimeUnitSize: CGFloat { self == .story ? 22 : (self == .post ? 18 : 15) }
}

struct ShareCopy: Equatable {
    let kicker: String
    let destination: String?
    let caption: String

    init(
        event: CountdownEvent,
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        let days = event.daysRemaining(at: now, calendar: calendar)
        let state = event.lifecycleState(at: now, calendar: calendar)

        switch state {
        case .onHoliday:
            kicker = "Holiday mode"
        case .welcomeHome:
            kicker = "What a trip"
        case .happening:
            kicker = Self.happeningCopy(for: event.category)
        case .completed:
            kicker = "Worth the wait"
        case .upcoming:
            kicker = Self.upcomingCopy(days: days, category: event.category)
        }

        destination = Self.destination(for: event)

        switch state {
        case .onHoliday:
            caption = "\(event.title) is happening now"
        case .welcomeHome:
            caption = "Home from \(event.title), already planning the next one"
        case .happening:
            caption = "Today’s the day for \(event.title)"
        case .completed:
            caption = "\(event.title) was worth the wait"
        case .upcoming:
            caption = "\(event.statusText(at: now, calendar: calendar)) until \(event.title)"
        }
    }

    private static func upcomingCopy(
        days: Int,
        category: EventCategory
    ) -> String {
        if days <= 0 { return "Today’s the day" }
        if days == 1 { return "One more sleep" }
        if days <= 7 { return "So close now" }
        if days <= 30 { return "Not long now" }
        if days <= 100 { return "The countdown is on" }

        return switch category {
        case .holiday: "Adventure incoming"
        case .birthday: "Make a wish"
        case .wedding: "The big day is coming"
        case .festival: "Good times loading"
        case .milestone: "Something big is coming"
        case .other: "Something to look forward to"
        }
    }

    private static func happeningCopy(for category: EventCategory) -> String {
        switch category {
        case .holiday: "Holiday mode"
        case .birthday: "Make a wish"
        case .wedding: "The big day"
        case .festival: "Turn it up"
        case .milestone: "We made it"
        case .other: "Today’s the day"
        }
    }

    private static func destination(for event: CountdownEvent) -> String? {
        guard event.category == .holiday,
              let travel = event.travelDetails else {
            return nil
        }

        if let destination = travel.destinationText {
            return "Next stop · \(destination)"
        }

        let arrival = travel.arrivalAirport
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return arrival.isEmpty ? nil : "Next stop · \(arrival.uppercased())"
    }
}

@MainActor
enum ShareImageRenderer {
    static func render(
        event: CountdownEvent,
        imageData: Data?,
        format: ShareFormat,
        template: ShareTemplate = .classic,
        now: Date = .now
    ) -> UIImage? {
        let renderer = ImageRenderer(
            content: ShareCard(
                event: event,
                imageData: imageData,
                format: format,
                template: template,
                now: now
            )
        )
        renderer.proposedSize = ProposedViewSize(
            width: format.size.width,
            height: format.size.height
        )
        renderer.scale = 1
        renderer.isOpaque = true
        guard let rendered = renderer.uiImage else { return nil }

        let pixelWidth = rendered.cgImage?.width ?? 0
        let pixelHeight = rendered.cgImage?.height ?? 0
        guard pixelWidth != Int(format.size.width)
                || pixelHeight != Int(format.size.height) else {
            return rendered
        }

        let outputFormat = UIGraphicsImageRendererFormat()
        outputFormat.scale = 1
        outputFormat.opaque = true
        return UIGraphicsImageRenderer(size: format.size, format: outputFormat).image { _ in
            rendered.draw(in: CGRect(origin: .zero, size: format.size))
        }
    }
}

private struct SharePayload: Identifiable {
    let id = UUID()
    let image: UIImage
}
