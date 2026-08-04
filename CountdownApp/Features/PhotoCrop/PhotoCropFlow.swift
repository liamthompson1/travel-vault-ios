import SwiftUI
import UIKit

struct PhotoCropRequest: Identifiable, Equatable {
    let id = UUID()
    let imageData: Data
    let title: String
    let initialCountdownCrop: EventImageCrop
    let initialWidgetCrop: EventImageCrop
    let replacesImage: Bool
}

struct PhotoCropFlow: View {
    @Environment(\.dismiss) private var dismiss

    let imageData: Data
    let title: String
    let onSave: (EventImageCrop, EventImageCrop) -> Void

    @State private var stage = PhotoCropStage.countdown
    @State private var countdownCrop: EventImageCrop
    @State private var widgetCrop: EventImageCrop

    init(
        imageData: Data,
        title: String,
        initialCountdownCrop: EventImageCrop,
        initialWidgetCrop: EventImageCrop,
        onSave: @escaping (EventImageCrop, EventImageCrop) -> Void
    ) {
        self.imageData = imageData
        self.title = title
        self.onSave = onSave
        _countdownCrop = State(initialValue: initialCountdownCrop.clamped)
        _widgetCrop = State(initialValue: initialWidgetCrop.clamped)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let image = UIImage(data: imageData) {
                    cropContent(image: image)
                } else {
                    ContentUnavailableView(
                        "Photo unavailable",
                        systemImage: "photo.badge.exclamationmark",
                        description: Text("Choose another photo and try again.")
                    )
                }
            }
            .navigationTitle("Position photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        CountdownAnalytics.trackClick(
                            "photo_crop_cancelled",
                            value: stage.analyticsValue
                        )
                        dismiss()
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Reset") {
                        CountdownAnalytics.trackClick(
                            "photo_crop_reset",
                            value: stage.analyticsValue
                        )
                        withAnimation(.snappy) {
                            activeCrop.wrappedValue = .centered
                        }
                    }
                }
            }
        }
        .trackCountdownRageTaps()
        .interactiveDismissDisabled()
        .onAppear {
            CountdownAnalytics.trackPage(.photoCrop)
            CountdownAnalytics.trackAutomatic(
                "photo_crop_stage_shown",
                value: stage.analyticsValue
            )
        }
        .onChange(of: stage) { _, stage in
            CountdownAnalytics.trackAutomatic(
                "photo_crop_stage_shown",
                value: stage.analyticsValue
            )
        }
    }

    private func cropContent(image: UIImage) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text(stage.heading)
                    .font(.countdown(.title2, weight: .bold))
                    .multilineTextAlignment(.center)

                Text(stage.guidance)
                    .font(.countdown(.subheadline))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                Text(stage.progress)
                    .font(.countdown(.caption, weight: .bold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .accessibilityIdentifier(stage.screenIdentifier)

            GeometryReader { geometry in
                let previewSize = fittedPreviewSize(
                    inside: geometry.size,
                    aspectRatio: stage.aspectRatio
                )

                PhotoCropCanvas(
                    image: image,
                    crop: activeCrop,
                    stage: stage,
                    title: displayTitle
                )
                .frame(width: previewSize.width, height: previewSize.height)
                .position(
                    x: geometry.size.width / 2,
                    y: geometry.size.height / 2
                )
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)

            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    Image(systemName: "minus.magnifyingglass")
                        .foregroundStyle(.secondary)

                    Slider(
                        value: Binding(
                            get: { activeCrop.wrappedValue.zoom },
                            set: { activeCrop.wrappedValue.zoom = $0 }
                        ),
                        in: 1...4,
                        onEditingChanged: { editing in
                            if !editing {
                                CountdownAnalytics.trackCapture(
                                    "photo_crop_zoom_changed",
                                    value: stage.analyticsValue
                                )
                            }
                        }
                    )
                    .accessibilityLabel("Photo zoom")
                    .accessibilityIdentifier("photo-crop-zoom")

                    Image(systemName: "plus.magnifyingglass")
                        .foregroundStyle(.secondary)
                }

                Button {
                    if stage == .countdown {
                        CountdownAnalytics.trackClick(
                            "photo_crop_continued",
                            value: stage.analyticsValue
                        )
                        withAnimation(.snappy) {
                            stage = .widget
                        }
                    } else {
                        CountdownAnalytics.trackClick(
                            "photo_crop_saved",
                            value: stage.analyticsValue
                        )
                        CountdownAnalytics.trackCompletion(.photoCropSaved)
                        onSave(countdownCrop.clamped, widgetCrop.clamped)
                        dismiss()
                    }
                } label: {
                    Label(stage.buttonTitle, systemImage: stage.buttonSystemImage)
                        .font(.countdown(.headline, weight: .bold))
                        .fullWidthTapTarget()
                }
                .buttonStyle(.glassProminent)
                .tint(.pinyataPurple)
                .accessibilityIdentifier(stage.buttonIdentifier)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 22)
            .background(.ultraThinMaterial)
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private var activeCrop: Binding<EventImageCrop> {
        stage == .countdown ? $countdownCrop : $widgetCrop
    }

    private var displayTitle: String {
        let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? "Your countdown" : value
    }

    private func fittedPreviewSize(inside available: CGSize, aspectRatio: CGFloat) -> CGSize {
        guard available.width > 0, available.height > 0 else { return .zero }

        let availableAspectRatio = available.width / available.height
        if availableAspectRatio > aspectRatio {
            return CGSize(width: available.height * aspectRatio, height: available.height)
        }
        return CGSize(width: available.width, height: available.width / aspectRatio)
    }
}

private enum PhotoCropStage {
    case countdown
    case widget

    var heading: String {
        switch self {
        case .countdown: "Frame your countdown"
        case .widget: "Now frame the widget"
        }
    }

    var guidance: String {
        switch self {
        case .countdown: "Drag to position. Pinch or use the slider to zoom."
        case .widget: "Set the wider crop separately so the widget always looks right."
        }
    }

    var progress: String {
        switch self {
        case .countdown: "1 OF 2 · COUNTDOWN"
        case .widget: "2 OF 2 · WIDGET"
        }
    }

    var aspectRatio: CGFloat {
        switch self {
        case .countdown: 9 / 19.5
        case .widget: 2.12
        }
    }

    var buttonTitle: String {
        switch self {
        case .countdown: "Next: widget"
        case .widget: "Use photo"
        }
    }

    var buttonSystemImage: String {
        switch self {
        case .countdown: "arrow.right"
        case .widget: "checkmark"
        }
    }

    var screenIdentifier: String {
        switch self {
        case .countdown: "photo-crop-countdown-screen"
        case .widget: "photo-crop-widget-screen"
        }
    }

    var buttonIdentifier: String {
        switch self {
        case .countdown: "photo-crop-continue"
        case .widget: "photo-crop-save"
        }
    }

    var analyticsValue: String {
        switch self {
        case .countdown: "countdown"
        case .widget: "widget"
        }
    }
}

private struct PhotoCropCanvas: View {
    let image: UIImage
    @Binding var crop: EventImageCrop
    let stage: PhotoCropStage
    let title: String

    @State private var dragStartCrop: EventImageCrop?
    @State private var magnificationStartZoom: Double?

    var body: some View {
        GeometryReader { geometry in
            let metrics = EventImageCropMetrics(
                imageSize: image.size,
                containerSize: geometry.size,
                crop: crop
            )

            ZStack {
                CroppedEventImage(image: image, crop: crop)
                PhotoCropPreviewChrome(stage: stage, title: title)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(Rectangle())
            .gesture(dragGesture(metrics: metrics))
            .simultaneousGesture(magnifyGesture)
            .onTapGesture(count: 2) {
                CountdownAnalytics.trackClick(
                    "photo_crop_double_tap_reset",
                    value: stage.analyticsValue
                )
                withAnimation(.snappy) {
                    crop = .centered
                }
            }
        }
        .clipShape(.rect(cornerRadius: stage == .countdown ? 30 : 24))
        .overlay {
            RoundedRectangle(
                cornerRadius: stage == .countdown ? 30 : 24,
                style: .continuous
            )
            .strokeBorder(.white.opacity(0.3), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.16), radius: 18, y: 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(stage.heading) preview")
        .accessibilityHint("Drag to position and pinch to zoom")
        .accessibilityIdentifier("photo-crop-canvas")
    }

    private func dragGesture(metrics: EventImageCropMetrics) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if dragStartCrop == nil {
                    dragStartCrop = crop
                }
                guard let start = dragStartCrop else { return }

                var updated = start
                if metrics.maximumOffset.width > 0 {
                    updated.horizontalPosition = start.horizontalPosition
                        + Double(value.translation.width / metrics.maximumOffset.width)
                }
                if metrics.maximumOffset.height > 0 {
                    updated.verticalPosition = start.verticalPosition
                        + Double(value.translation.height / metrics.maximumOffset.height)
                }
                crop = updated.clamped
            }
            .onEnded { _ in
                CountdownAnalytics.trackCapture(
                    "photo_crop_position_changed",
                    value: stage.analyticsValue
                )
                dragStartCrop = nil
            }
    }

    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                if magnificationStartZoom == nil {
                    magnificationStartZoom = crop.zoom
                }
                guard let start = magnificationStartZoom else { return }

                var updated = crop
                updated.zoom = start * Double(value.magnification)
                crop = updated.clamped
            }
            .onEnded { _ in
                CountdownAnalytics.trackCapture(
                    "photo_crop_pinch_changed",
                    value: stage.analyticsValue
                )
                magnificationStartZoom = nil
            }
    }
}

private struct PhotoCropPreviewChrome: View {
    let stage: PhotoCropStage
    let title: String

    var body: some View {
        GeometryReader { geometry in
            switch stage {
            case .countdown:
                VStack(spacing: max(8, geometry.size.width * 0.04)) {
                    Spacer()

                    Text(title)
                        .font(.countdown(
                            size: max(16, geometry.size.width * 0.095),
                            weight: .bold
                        ))
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.65)

                    previewUnits(
                        numberSize: max(13, geometry.size.width * 0.07),
                        labelSize: max(6, geometry.size.width * 0.025),
                        cornerRadius: 11
                    )

                    Spacer()
                }
                .padding(max(14, geometry.size.width * 0.08))

            case .widget:
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top) {
                        Text(title)
                            .font(.countdown(
                                size: max(15, geometry.size.height * 0.13),
                                weight: .bold
                            ))
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)

                        Spacer(minLength: 12)

                        Image("logo-pinata")
                            .resizable()
                            .scaledToFit()
                            .frame(height: max(34, geometry.size.height * 0.28))
                    }

                    Spacer(minLength: 4)

                    previewUnits(
                        numberSize: max(13, geometry.size.height * 0.13),
                        labelSize: max(6, geometry.size.height * 0.052),
                        cornerRadius: 10
                    )
                }
                .padding(max(12, geometry.size.height * 0.1))
            }
        }
        .foregroundStyle(.white)
        .background {
            LinearGradient(
                colors: [.black.opacity(0.06), .black.opacity(0.48)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .allowsHitTesting(false)
    }

    private func previewUnits(
        numberSize: CGFloat,
        labelSize: CGFloat,
        cornerRadius: CGFloat
    ) -> some View {
        HStack(spacing: 7) {
            previewUnit("24", "DAYS", numberSize, labelSize, cornerRadius)
            previewUnit("08", "HOURS", numberSize, labelSize, cornerRadius)
            previewUnit("36", "MINS", numberSize, labelSize, cornerRadius)
        }
    }

    private func previewUnit(
        _ value: String,
        _ label: String,
        _ numberSize: CGFloat,
        _ labelSize: CGFloat,
        _ cornerRadius: CGFloat
    ) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.countdown(size: numberSize, weight: .bold))
                .monospacedDigit()
            Text(label)
                .font(.countdown(size: labelSize, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(.white.opacity(0.12), in: .rect(cornerRadius: cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius)
                .strokeBorder(.white.opacity(0.18), lineWidth: 0.75)
        }
    }
}
