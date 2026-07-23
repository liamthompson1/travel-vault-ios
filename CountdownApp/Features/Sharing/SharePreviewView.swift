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
            VStack(spacing: 20) {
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
                    .accessibilityLabel("\(format.title) share preview")
                    .accessibilityIdentifier("share-card-\(format.rawValue)")
                }
                .task(id: format) {
                    previewImage = ShareImageRenderer.render(
                        event: event,
                        imageData: imageData,
                        format: format
                    )
                }
            }
            .padding(.vertical, 12)
            .navigationTitle("Share countdown")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Share", systemImage: "square.and.arrow.up") {
                        renderAndShare()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .sheet(item: $payload) { payload in
            ActivityView(items: [payload.image, shareMessage])
                .presentationDetents([.medium, .large])
        }
    }

    @MainActor
    private func renderAndShare() {
        if let image = ShareImageRenderer.render(
            event: event,
            imageData: imageData,
            format: format
        ) {
            payload = SharePayload(image: image)
        }
    }

    private var shareMessage: String {
        "\(event.statusText()) until \(event.title) ✨ \(event.deepLink.absoluteString)"
    }
}

struct ShareCard: View {
    let event: CountdownEvent
    let imageData: Data?
    let format: ShareFormat
    let now: Date

    init(
        event: CountdownEvent,
        imageData: Data?,
        format: ShareFormat,
        now: Date = .now
    ) {
        self.event = event
        self.imageData = imageData
        self.format = format
        self.now = now
    }

    var body: some View {
        ZStack {
            ShareCardBackdrop(event: event, imageData: imageData, size: format.size)
                .frame(width: format.size.width, height: format.size.height)

            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.5), location: 0),
                    .init(color: .black.opacity(0.08), location: 0.28),
                    .init(color: .black.opacity(0.12), location: 0.58),
                    .init(color: .black.opacity(0.72), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: format.size.width, height: format.size.height)

            LinearGradient(
                colors: [.black.opacity(0.16), .clear, .black.opacity(0.16)],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: format.size.width, height: format.size.height)

            VStack(spacing: 0) {
                HStack {
                    Label(event.category.title.uppercased(), systemImage: event.category.systemImage)
                        .font(.countdown(size: format.categorySize, weight: .bold))
                        .tracking(format.categoryTracking)
                        .foregroundStyle(.white)
                        .padding(.horizontal, format.categoryHorizontalPadding)
                        .padding(.vertical, format.categoryVerticalPadding)
                        .background(.black.opacity(0.25), in: .capsule)
                        .overlay {
                            Capsule()
                                .stroke(.white.opacity(0.3), lineWidth: 2)
                        }

                    Spacer()

                    Image("logo-pinata")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(height: format.logoHeight)
                        .accessibilityLabel("Holiday Extras")
                }

                Spacer(minLength: format.minimumOuterSpacing)

                VStack(spacing: format.heroSpacing) {
                    Text(event.title)
                        .font(.countdown(size: format.titleSize, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(format.titleLineLimit)
                        .minimumScaleFactor(0.5)
                        .allowsTightening(true)
                        .shadow(color: .black.opacity(0.34), radius: 12, y: 5)

                    ShareCountdownStrip(
                        countdown: event.countdown(at: now),
                        format: format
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
        .frame(width: format.size.width, height: format.size.height)
        .clipped()
    }
}

private struct ShareCardBackdrop: View {
    let event: CountdownEvent
    let imageData: Data?
    let size: CGSize

    var body: some View {
        ZStack {
            if let imageData, let image = UIImage(data: imageData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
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

private struct ShareCountdownStrip: View {
    let countdown: CountdownComponents
    let format: ShareFormat

    private var units: [(value: String, label: String)] {
        [
            ("\(countdown.days)", "DAYS"),
            (String(format: "%02d", countdown.hours), "HRS"),
            (String(format: "%02d", countdown.minutes), "MINS"),
            (String(format: "%02d", countdown.seconds), "SECS")
        ]
    }

    var body: some View {
        HStack(spacing: format.unitSpacing) {
            ForEach(Array(units.enumerated()), id: \.offset) { index, unit in
                VStack(spacing: format.unitLabelSpacing) {
                    Text(unit.value)
                        .font(.countdown(size: format.unitNumberSize, weight: .bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)

                    Text(unit.label)
                        .font(.countdown(size: format.unitLabelSize, weight: .bold))
                        .tracking(format.unitLabelTracking)
                        .foregroundStyle(.white.opacity(0.76))
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, format.unitVerticalPadding)
                .background(.black.opacity(0.25), in: .rect(cornerRadius: format.unitCornerRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: format.unitCornerRadius)
                        .stroke(.white.opacity(0.3), lineWidth: 2)
                }
                .shadow(color: .black.opacity(0.22), radius: 16, y: 8)
                .accessibilityLabel("\(unit.value) \(unit.label.lowercased())")
                .accessibilityIdentifier("share-countdown-unit-\(index)")
            }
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
        case .post: "Post"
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
}

@MainActor
enum ShareImageRenderer {
    static func render(
        event: CountdownEvent,
        imageData: Data?,
        format: ShareFormat
    ) -> UIImage? {
        let renderer = ImageRenderer(
            content: ShareCard(event: event, imageData: imageData, format: format)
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
