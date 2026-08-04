import Observation
import SwiftUI
import UIKit

@MainActor
@Observable
final class CountdownCelebrationController {
    struct Presentation: Identifiable {
        let id = UUID()
        let colors: [Color]
    }

    var presentation: Presentation?

    @ObservationIgnored
    private var dismissalTask: Task<Void, Never>?

    func play(colors: [Color]) {
        dismissalTask?.cancel()

        let nextPresentation = Presentation(colors: colors)
        withAnimation(.easeOut(duration: 0.12)) {
            presentation = nextPresentation
        }
        CountdownCelebrationHaptics.play()

        dismissalTask = Task { @MainActor [weak self] in
            let dismissalDelay: Duration
#if DEBUG
            if ProcessInfo.processInfo.environment[
                "COUNTDOWN_CELEBRATION_PREVIEW_FRAME"
            ] != nil {
                dismissalDelay = .seconds(60)
            } else {
                dismissalDelay = .seconds(4.6)
            }
#else
            dismissalDelay = .seconds(4.6)
#endif
            try? await Task.sleep(for: dismissalDelay)
            guard !Task.isCancelled,
                  self?.presentation?.id == nextPresentation.id else { return }
            withAnimation(.easeIn(duration: 0.35)) {
                self?.presentation = nil
            }
        }
    }
}

struct CountdownCelebrationOverlay: View {
    enum Origin {
        case bottomCorners
        case normalized(CGPoint)
    }

    let colors: [Color]
    var origin: Origin = .bottomCorners

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt = Date.now

    var body: some View {
        GeometryReader { geometry in
            if let previewElapsed {
                Canvas { context, size in
                    drawConfetti(
                        in: &context,
                        size: size,
                        elapsed: previewElapsed,
                        isStatic: true
                    )
                }
            } else if reduceMotion {
                Canvas { context, size in
                    drawConfetti(
                        in: &context,
                        size: size,
                        elapsed: 1.05,
                        isStatic: true
                    )
                }
            } else {
                TimelineView(.animation(minimumInterval: 1 / 60)) { timeline in
                    Canvas { context, size in
                        drawConfetti(
                            in: &context,
                            size: size,
                            elapsed: timeline.date.timeIntervalSince(startedAt)
                        )
                    }
                }
            }
        }
        .ignoresSafeArea()
        .overlay {
            Text("Countdown celebration")
                .font(.caption2)
                .foregroundStyle(.clear)
                .frame(width: 1, height: 1)
                .accessibilityIdentifier("countdown-celebration")
        }
        .allowsHitTesting(false)
    }

    private var previewElapsed: TimeInterval? {
#if DEBUG
        ProcessInfo.processInfo.environment[
            "COUNTDOWN_CELEBRATION_PREVIEW_FRAME"
        ].flatMap(TimeInterval.init)
#else
        nil
#endif
    }

    private func drawConfetti(
        in context: inout GraphicsContext,
        size: CGSize,
        elapsed: TimeInterval,
        isStatic: Bool = false
    ) {
        let palette = colors.isEmpty
            ? Self.celebrationPalette
            : colors + Self.celebrationPalette

        for particle in CelebrationParticle.all {
            let localTime = elapsed - particle.delay
            guard localTime >= 0 else { continue }

            let progress = localTime / particle.duration
            guard progress <= 1 else { continue }

            let direction = particle.side == .left ? 1.0 : -1.0
            let originX: CGFloat
            let originY: CGFloat
            let velocityX: CGFloat
            let velocityY: CGFloat
            let gravity: CGFloat
            let airResistance: CGFloat

            switch origin {
            case .bottomCorners:
                originX = particle.side == .left ? -18.0 : size.width + 18
                originY = size.height + 24
                velocityX = direction
                    * size.width
                    * (0.34 + particle.horizontalVelocity * 0.72)
                velocityY = -size.height
                    * (0.88 + particle.verticalVelocity * 0.58)
                gravity = size.height * 0.76
                airResistance = direction
                    * size.width
                    * 0.035
                    * localTime
                    * localTime

            case .normalized(let point):
                originX = size.width * min(max(point.x, 0), 1)
                originY = size.height * min(max(point.y, 0), 1)

                let burstSpeed = min(size.width, size.height)
                    * (0.62 + particle.horizontalVelocity * 0.58)
                velocityX = cos(particle.burstAngle) * burstSpeed
                velocityY = sin(particle.burstAngle) * burstSpeed
                    - size.height
                    * (0.15 + particle.verticalVelocity * 0.09)
                gravity = size.height * 0.42
                airResistance = velocityX
                    * 0.11
                    * localTime
                    * localTime
            }
            let flutter = sin(
                localTime * particle.flutterSpeed + particle.phase
            ) * particle.flutterDistance

            let x = originX
                + velocityX * localTime
                - airResistance
                + flutter
            let y = originY
                + velocityY * localTime
                + 0.5 * gravity * localTime * localTime

            guard x > -80,
                  x < size.width + 80,
                  y > -100,
                  y < size.height + 80 else { continue }

            let fadeIn = min(1, localTime * 12)
            let fadeOut = min(1, (1 - progress) * 4)
            let opacity = isStatic ? 0.96 : fadeIn * fadeOut
            let rotation = particle.initialRotation
                + localTime * particle.rotationSpeed * direction
            let face = cos(
                localTime * particle.tumbleSpeed + particle.phase
            )
            let faceScale = max(0.12, abs(face))
            let color = palette[particle.colorIndex % palette.count]

            var layer = context
            layer.opacity = opacity
            layer.translateBy(x: x, y: y)
            layer.rotate(by: .radians(rotation))
            layer.scaleBy(x: faceScale, y: 1)
            layer.addFilter(.shadow(
                color: .black.opacity(0.24),
                radius: 1.1,
                x: 0,
                y: 1
            ))

            switch particle.kind {
            case .paper:
                drawPaper(
                    particle,
                    color: color,
                    face: face,
                    in: &layer
                )
            case .ribbon:
                drawRibbon(
                    particle,
                    color: color,
                    localTime: localTime,
                    in: &layer
                )
            case .foil:
                drawFoil(
                    particle,
                    color: color,
                    face: face,
                    in: &layer
                )
            }
        }
    }

    private func drawPaper(
        _ particle: CelebrationParticle,
        color: Color,
        face: Double,
        in context: inout GraphicsContext
    ) {
        let rect = CGRect(
            x: -particle.width / 2,
            y: -particle.length / 2,
            width: particle.width,
            height: particle.length
        )
        let paper = Path(
            roundedRect: rect,
            cornerRadius: min(2.2, particle.width * 0.2)
        )
        context.fill(
            paper,
            with: .color(color.opacity(face < 0 ? 0.72 : 1))
        )

        let highlight = CGRect(
            x: rect.minX + 1,
            y: rect.minY + 1,
            width: max(1, rect.width * 0.18),
            height: max(1, rect.height - 2)
        )
        context.fill(
            Path(roundedRect: highlight, cornerRadius: 1),
            with: .color(.white.opacity(face < 0 ? 0.08 : 0.32))
        )
    }

    private func drawRibbon(
        _ particle: CelebrationParticle,
        color: Color,
        localTime: TimeInterval,
        in context: inout GraphicsContext
    ) {
        let bend = sin(localTime * particle.flutterSpeed + particle.phase)
            * particle.width
        var ribbon = Path()
        ribbon.move(to: CGPoint(x: 0, y: -particle.length / 2))
        ribbon.addCurve(
            to: CGPoint(x: 0, y: particle.length / 2),
            control1: CGPoint(
                x: bend,
                y: -particle.length * 0.18
            ),
            control2: CGPoint(
                x: -bend,
                y: particle.length * 0.18
            )
        )
        context.stroke(
            ribbon,
            with: .color(color),
            style: StrokeStyle(
                lineWidth: max(2.5, particle.width * 0.45),
                lineCap: .round
            )
        )
        context.stroke(
            ribbon,
            with: .color(.white.opacity(0.28)),
            style: StrokeStyle(
                lineWidth: max(0.7, particle.width * 0.1),
                lineCap: .round
            )
        )
    }

    private func drawFoil(
        _ particle: CelebrationParticle,
        color: Color,
        face: Double,
        in context: inout GraphicsContext
    ) {
        var diamond = Path()
        diamond.move(to: CGPoint(x: 0, y: -particle.length / 2))
        diamond.addLine(to: CGPoint(x: particle.width / 2, y: 0))
        diamond.addLine(to: CGPoint(x: 0, y: particle.length / 2))
        diamond.addLine(to: CGPoint(x: -particle.width / 2, y: 0))
        diamond.closeSubpath()
        context.fill(
            diamond,
            with: .color(color.opacity(face < 0 ? 0.7 : 1))
        )

        var shine = Path()
        shine.move(to: CGPoint(x: 0, y: -particle.length / 2 + 1))
        shine.addLine(to: CGPoint(x: particle.width * 0.18, y: 0))
        shine.addLine(to: CGPoint(x: 0, y: particle.length / 2 - 1))
        context.stroke(
            shine,
            with: .color(.white.opacity(face < 0 ? 0.12 : 0.48)),
            lineWidth: 1
        )
    }

    private static let celebrationPalette: [Color] = [
        Color(red: 0.96, green: 0.18, blue: 0.28),
        Color(red: 1, green: 0.67, blue: 0.05),
        Color(red: 0.18, green: 0.78, blue: 0.45),
        Color(red: 0.08, green: 0.62, blue: 0.98),
        Color(red: 0.72, green: 0.27, blue: 0.96),
        Color(red: 1, green: 0.31, blue: 0.67),
        .white,
    ]
}

private struct CelebrationParticle: Sendable {
    enum Side: Sendable {
        case left
        case right
    }

    enum Kind: Sendable {
        case paper
        case ribbon
        case foil
    }

    let side: Side
    let kind: Kind
    let delay: TimeInterval
    let duration: TimeInterval
    let horizontalVelocity: Double
    let verticalVelocity: Double
    let flutterDistance: Double
    let flutterSpeed: Double
    let phase: Double
    let initialRotation: Double
    let rotationSpeed: Double
    let tumbleSpeed: Double
    let width: Double
    let length: Double
    let colorIndex: Int
    let burstAngle: Double

    static let all: [CelebrationParticle] = (0..<176).map { index in
        let burstIndex = index / 88
        let localIndex = index % 88
        let kind: Kind = if localIndex.isMultiple(of: 9) {
            .ribbon
        } else if localIndex.isMultiple(of: 5) {
            .foil
        } else {
            .paper
        }

        return CelebrationParticle(
            side: index.isMultiple(of: 2) ? .left : .right,
            kind: kind,
            delay: Double(burstIndex) * 0.22
                + Double((localIndex * 37) % 29) / 100,
            duration: 3.35 + Double((index * 17) % 90) / 100,
            horizontalVelocity: Double((localIndex * 31) % 100) / 100,
            verticalVelocity: Double((localIndex * 43) % 100) / 100,
            flutterDistance: 7 + Double((index * 19) % 34),
            flutterSpeed: 5.5 + Double((index * 13) % 54) / 10,
            phase: Double((index * 47) % 628) / 100,
            initialRotation: Double((index * 71) % 628) / 100,
            rotationSpeed: 3.2 + Double((index * 23) % 76) / 10,
            tumbleSpeed: 6.4 + Double((index * 29) % 82) / 10,
            width: 6 + Double((index * 11) % 8),
            length: kind == .ribbon
                ? 24 + Double((index * 7) % 18)
                : 11 + Double((index * 17) % 11),
            colorIndex: index,
            burstAngle: Double(
                (localIndex * 53 + burstIndex * 19) % 360
            ) * .pi / 180
        )
    }
}

@MainActor
enum CountdownCelebrationHaptics {
    static func play() {
        let success = UINotificationFeedbackGenerator()
        success.prepare()
        success.notificationOccurred(.success)

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(170))
            let impact = UIImpactFeedbackGenerator(style: .rigid)
            impact.prepare()
            impact.impactOccurred(intensity: 0.9)

            try? await Task.sleep(for: .milliseconds(180))
            let finish = UIImpactFeedbackGenerator(style: .soft)
            finish.prepare()
            finish.impactOccurred(intensity: 0.75)
        }
    }
}

struct BirthdayPinyataSmashView: View {
    let event: CountdownEvent
    let imageData: Data?
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hitCount = 0
    @State private var reactionAngle = 0.0
    @State private var reactionScaleX: CGFloat = 1
    @State private var reactionScaleY: CGFloat = 1
    @State private var reactionTiltX = 0.0
    @State private var reactionTiltY = 0.0
    @State private var reactionOffset = CGSize.zero
    @State private var pinyataOpacity = 1.0
    @State private var burstProgress: CGFloat = 0
    @State private var burstGlowOpacity: CGFloat = 0
    @State private var isRevealed = false
    @State private var isBursting = false

    private let requiredHits = 4

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                revealBackdrop(in: geometry)

                if isRevealed {
                    birthdayReveal(in: geometry)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        .zIndex(2)
                } else {
                    smashPrompt(in: geometry)
                        .zIndex(3)
                }

                if burstGlowOpacity > 0 {
                    RadialGradient(
                        colors: [
                            .white.opacity(0.92),
                            .yellow.opacity(0.42),
                            .clear
                        ],
                        center: .center,
                        startRadius: 8,
                        endRadius: geometry.size.width * 0.66
                    )
                    .scaleEffect(0.66 + burstGlowOpacity * 0.8)
                    .opacity(burstGlowOpacity)
                    .blendMode(.screen)
                    .allowsHitTesting(false)
                    .zIndex(2.5)
                }

                BirthdayPinyataBurstPieces(progress: burstProgress)
                    .allowsHitTesting(false)
                    .zIndex(4)

                if isBursting {
                    CountdownCelebrationOverlay(
                        colors: event.theme.colors,
                        origin: .normalized(CGPoint(x: 0.5, y: 0.49))
                    )
                    .transition(.opacity)
                    .zIndex(5)

                    BirthdayPinyataSweetBurstOverlay(
                        origin: CGPoint(x: 0.5, y: 0.49)
                    )
                    .transition(.opacity)
                    .zIndex(5.1)
                }

                closeButton
                    .zIndex(6)

                ShakeDetectorView {
                    registerHit()
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .background(Color.black)
        }
        .ignoresSafeArea()
        .fontDesign(.rounded)
        .interactiveDismissDisabled()
        .overlay {
            Text("Birthday Pinyata")
                .foregroundStyle(.clear)
                .frame(width: 1, height: 1)
                .accessibilityIdentifier("birthday-pinata-smash")
        }
    }

    @ViewBuilder
    private func revealBackdrop(in geometry: GeometryProxy) -> some View {
        Group {
            if isRevealed,
               let imageData,
               let image = UIImage(data: imageData) {
                CroppedEventImage(
                    image: image,
                    crop: event.countdownImageCrop ?? .centered
                )
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
                .overlay {
                    LinearGradient(
                        colors: [
                            .black.opacity(0.28),
                            .clear,
                            .black.opacity(0.72)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.22, green: 0.06, blue: 0.48),
                        Color(red: 0.55, green: 0.10, blue: 0.53),
                        Color(red: 0.98, green: 0.38, blue: 0.24)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .animation(.easeOut(duration: 0.45), value: isRevealed)
    }

    private func smashPrompt(in geometry: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: max(geometry.safeAreaInsets.top + 54, 72))

            Text("SMASH THE PINYATA")
                .font(.countdown(size: 17, weight: .bold))
                .tracking(1.8)
                .foregroundStyle(.white.opacity(0.82))

            Text("It’s time.")
                .font(.countdown(size: 38, weight: .bold))
                .foregroundStyle(.white)
                .padding(.top, 8)

            Button(action: registerHit) {
                ZStack {
                    ForEach(BirthdayPinyataVisualStage.allCases, id: \.self) { stage in
                        Image(stage.assetName)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .opacity(pinyataVisualStage == stage ? 1 : 0)
                    }

                }
                .frame(
                    width: min(geometry.size.width * 0.94, 500),
                    height: min(geometry.size.height * 0.62, 560)
                )
                    .scaleEffect(1.43)
                    .scaleEffect(x: reactionScaleX, y: reactionScaleY)
                    .rotationEffect(.degrees(reactionAngle), anchor: .top)
                    .rotation3DEffect(
                        .degrees(reactionTiltX),
                        axis: (x: 1, y: 0, z: 0),
                        perspective: 0.58
                    )
                    .rotation3DEffect(
                        .degrees(reactionTiltY),
                        axis: (x: 0, y: 1, z: 0),
                        perspective: 0.58
                    )
                    .offset(reactionOffset)
                    .opacity(pinyataOpacity)
                    .shadow(
                        color: .black.opacity(0.3),
                        radius: 18,
                        x: 0,
                        y: 18
                    )
                    .contentShape(Rectangle())
                    .animation(
                        .linear(duration: 0.06),
                        value: pinyataVisualStage
                    )
            }
            .buttonStyle(.plain)
            .disabled(isBursting)
            .accessibilityLabel("Smash the Pinyata")
            .accessibilityHint("Tap or shake your phone")
            .accessibilityValue("\(hitsRemaining) hits remaining")
            .accessibilityIdentifier("birthday-pinata-button")

            Spacer(minLength: 6)

            VStack(spacing: 9) {
                Text(isBursting
                     ? "It’s open!"
                     : hitCount == 0
                        ? "Tap or shake your phone"
                        : hitMessage)
                    .font(.countdown(size: 18, weight: .semibold))
                    .foregroundStyle(.white)

                Text("\(hitsRemaining) \(hitsRemaining == 1 ? "HIT" : "HITS") TO GO")
                    .font(.countdown(size: 13, weight: .bold))
                    .tracking(1.5)
                    .foregroundStyle(.white.opacity(0.72))
                    .contentTransition(.numericText())
                    .opacity(isBursting ? 0 : 1)
            }
            .accessibilityHidden(true)

            Spacer(minLength: max(geometry.safeAreaInsets.bottom + 20, 36))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
    }

    private func birthdayReveal(in geometry: GeometryProxy) -> some View {
        VStack(spacing: 16) {
            Spacer()

            Text("HAPPY BIRTHDAY")
                .font(.countdown(size: 18, weight: .bold))
                .tracking(2.2)
                .foregroundStyle(.white.opacity(0.84))

            Text(event.title)
                .font(.countdown(
                    size: geometry.size.height < 700 ? 46 : 58,
                    weight: .bold
                ))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.64)
                .shadow(color: .black.opacity(0.32), radius: 12, y: 5)
                .accessibilityIdentifier("birthday-pinata-reveal-title")

            Text("Make a wish ✨")
                .font(.countdown(size: 22, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))

            Spacer()

            Button("Let’s celebrate") {
                CountdownAnalytics.trackClick("pinyata_reveal_completed")
                onDismiss()
            }
            .font(.countdown(size: 19, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 58)
            .contentShape(Rectangle())
            .buttonStyle(.glassProminent)
            .tint(.pinyataPurple)
            .accessibilityIdentifier("birthday-pinata-continue")
        }
        .frame(maxWidth: 440, maxHeight: .infinity)
        .padding(.horizontal, 32)
        .padding(.top, max(geometry.safeAreaInsets.top + 48, 68))
        .padding(.bottom, max(geometry.safeAreaInsets.bottom + 26, 42))
    }

    private var closeButton: some View {
        VStack {
            HStack {
                Spacer()
                Button {
                    CountdownAnalytics.trackClick(
                        "pinyata_dismissed",
                        value: isRevealed ? "revealed" : "before-burst"
                    )
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.countdown(size: 17, weight: .bold))
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.glass)
                .accessibilityLabel("Close birthday celebration")
                .accessibilityIdentifier("birthday-pinata-close")
            }
            Spacer()
        }
        .padding(.top, topSafeAreaInset + 18)
        .padding(.trailing, 18)
    }

    private var topSafeAreaInset: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .safeAreaInsets.top ?? 47
    }

    private var hitsRemaining: Int {
        max(requiredHits - hitCount, 0)
    }

    private var pinyataVisualStage: BirthdayPinyataVisualStage {
        if isBursting {
            return .burst
        }
        return hitCount >= requiredHits - 1 ? .cracked : .intact
    }

    private var hitMessage: String {
        switch hitsRemaining {
        case 3: "Again!"
        case 2: "Keep going!"
        case 1: "One more!"
        default: "It’s bursting!"
        }
    }

    private func registerHit() {
        guard !isRevealed, !isBursting else { return }

        let nextHit = min(hitCount + 1, requiredHits)
        hitCount = nextHit
        CountdownAnalytics.trackClick(
            "pinyata_hit",
            value: String(nextHit)
        )
        BirthdayPinyataHaptics.hit(number: nextHit)

        let direction = nextHit.isMultiple(of: 2) ? -1.0 : 1.0
        if !reduceMotion {
            withAnimation(.easeOut(duration: 0.09)) {
                reactionAngle = direction * (5 + Double(nextHit) * 2.2)
                reactionScaleX = 1.04 + CGFloat(nextHit) * 0.012
                reactionScaleY = 0.91 - CGFloat(nextHit) * 0.012
                reactionTiltX = -4 - Double(nextHit) * 1.5
                reactionTiltY = direction * (5 + Double(nextHit) * 1.8)
                reactionOffset = CGSize(
                    width: direction * CGFloat(3 + nextHit * 2),
                    height: CGFloat(3 + nextHit)
                )
            }
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(115))
            guard !Task.isCancelled else { return }

            if nextHit == requiredHits {
                burst()
            } else if !reduceMotion {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.48)) {
                    reactionAngle = 0
                    reactionScaleX = 1
                    reactionScaleY = 1
                    reactionTiltX = 0
                    reactionTiltY = 0
                    reactionOffset = .zero
                }
            }
        }
    }

    private func burst() {
        guard !isBursting else { return }
        isBursting = true
        CountdownAnalytics.trackAutomatic("pinyata_burst")

        if reduceMotion {
            burstProgress = 1
            reactionAngle = 0
            reactionScaleX = 1
            reactionScaleY = 1
            reactionTiltX = 0
            reactionTiltY = 0
            reactionOffset = .zero
        } else {
            withAnimation(.easeOut(duration: 0.18)) {
                burstGlowOpacity = 1
                burstProgress = 0.28
                reactionAngle = 0
                reactionScaleX = 1.14
                reactionScaleY = 1.08
                reactionTiltX = 5
                reactionTiltY = 0
                reactionOffset = CGSize(width: 0, height: -8)
            }
            withAnimation(.easeOut(duration: 0.88)) {
                burstProgress = 1
            }
        }

        CountdownCelebrationHaptics.play()

        Task { @MainActor in
            if !reduceMotion {
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) {
                    reactionScaleX = 1
                    reactionScaleY = 1
                    reactionTiltX = 0
                    reactionOffset = .zero
                }
                withAnimation(.easeOut(duration: 0.5)) {
                    burstGlowOpacity = 0
                }
            }

            try? await Task.sleep(
                for: .milliseconds(reduceMotion ? 420 : 690)
            )
            guard !Task.isCancelled else { return }

            withAnimation(.easeIn(duration: reduceMotion ? 0.12 : 0.22)) {
                pinyataOpacity = 0
            }

            try? await Task.sleep(
                for: .milliseconds(reduceMotion ? 90 : 170)
            )
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: reduceMotion ? 0.18 : 0.42)) {
                isRevealed = true
            }
        }
    }
}

private enum BirthdayPinyataVisualStage: CaseIterable, Hashable {
    case intact
    case cracked
    case burst

    var assetName: String {
        switch self {
        case .intact: "logo-pinata-3d"
        case .cracked: "logo-pinata-3d-cracked"
        case .burst: "logo-pinata-3d-empty"
        }
    }
}

private struct BirthdayPinyataBurstPieces: View {
    let progress: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let travel = max(geometry.size.width, geometry.size.height) * 0.58

            ForEach(Self.pieces) { piece in
                BirthdayPinyataPaperFragmentShape()
                    .fill(
                        LinearGradient(
                            colors: [
                                piece.color,
                                piece.color.opacity(0.58)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: piece.width, height: piece.length)
                    .rotationEffect(.degrees(piece.rotation + 280 * Double(progress)))
                    .position(
                        x: geometry.size.width / 2
                            + CGFloat(cos(piece.angle)) * travel * progress,
                        y: geometry.size.height * 0.48
                            + CGFloat(sin(piece.angle)) * travel * progress
                    )
                    .opacity(progress == 0 ? 0 : 1 - progress)
                    .scaleEffect(1 - progress * 0.34)
                    .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
            }
        }
    }

    private static let pieces: [BirthdayPinyataBurstPiece] = (0..<26).map { index in
        let colors: [Color] = [
            .yellow,
            .pink,
            .cyan,
            .orange,
            .purple,
            .white
        ]
        return BirthdayPinyataBurstPiece(
            id: index,
            color: colors[index % colors.count],
            angle: Double(index) / 26 * .pi * 2,
            rotation: Double((index * 47) % 180),
            width: CGFloat(7 + (index * 5) % 7),
            length: CGFloat(22 + (index * 11) % 28)
        )
    }
}

private struct BirthdayPinyataPaperFragmentShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.18))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.76, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.76))
        path.addLine(to: CGPoint(
            x: rect.minX + rect.width * 0.2,
            y: rect.maxY
        ))
        path.closeSubpath()
        return path
    }
}

private struct BirthdayPinyataBurstPiece: Identifiable {
    let id: Int
    let color: Color
    let angle: Double
    let rotation: Double
    let width: CGFloat
    let length: CGFloat
}

private struct BirthdayPinyataSweetBurstOverlay: View {
    let origin: CGPoint

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt = Date.now

    var body: some View {
        GeometryReader { geometry in
            if reduceMotion {
                Canvas { context, size in
                    drawSweets(
                        in: &context,
                        size: size,
                        elapsed: 0.72,
                        isStatic: true
                    )
                }
            } else {
                TimelineView(.animation(minimumInterval: 1 / 60)) { timeline in
                    Canvas { context, size in
                        drawSweets(
                            in: &context,
                            size: size,
                            elapsed: timeline.date.timeIntervalSince(startedAt)
                        )
                    }
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func drawSweets(
        in context: inout GraphicsContext,
        size: CGSize,
        elapsed: TimeInterval,
        isStatic: Bool = false
    ) {
        let originX = size.width * min(max(origin.x, 0), 1)
        let originY = size.height * min(max(origin.y, 0), 1)

        for sweet in BirthdaySweetParticle.all {
            let localTime = elapsed - sweet.delay
            guard localTime >= 0 else { continue }

            let progress = localTime / sweet.duration
            guard progress <= 1 else { continue }

            let velocityX = size.width * sweet.horizontalVelocity
            let velocityY = -size.height * sweet.verticalVelocity
            let gravity = size.height * sweet.gravity
            let drift = sin(localTime * sweet.driftSpeed + sweet.phase)
                * sweet.driftDistance
            let x = originX + velocityX * localTime + drift
            let y = originY
                + velocityY * localTime
                + 0.5 * gravity * localTime * localTime

            guard x > -70,
                  x < size.width + 70,
                  y > -80,
                  y < size.height + 100 else { continue }

            let fadeIn = min(1, localTime * 15)
            let fadeOut = min(1, (1 - progress) * 5)
            let opacity = isStatic ? 0.98 : fadeIn * fadeOut
            let rotation = sweet.initialRotation
                + localTime * sweet.rotationSpeed
            let tumble = cos(localTime * sweet.tumbleSpeed + sweet.phase)
            let faceScale = 0.58 + abs(tumble) * 0.42

            var layer = context
            layer.opacity = opacity
            layer.translateBy(x: x, y: y)
            layer.rotate(by: .radians(rotation))
            layer.scaleBy(x: 1, y: faceScale)
            layer.addFilter(.shadow(
                color: .black.opacity(0.34),
                radius: 2.4,
                x: 0,
                y: 2.2
            ))

            let primary = Self.palette[
                sweet.colorIndex % Self.palette.count
            ]
            let accent = Self.accentPalette[
                sweet.colorIndex % Self.accentPalette.count
            ]

            switch sweet.kind {
            case .wrapped:
                drawWrappedSweet(
                    sweet,
                    primary: primary,
                    accent: accent,
                    in: &layer
                )
            case .lollipop:
                drawLollipop(
                    sweet,
                    primary: primary,
                    accent: accent,
                    in: &layer
                )
            case .chew:
                drawChew(
                    sweet,
                    primary: primary,
                    accent: accent,
                    in: &layer
                )
            }
        }
    }

    private func drawWrappedSweet(
        _ sweet: BirthdaySweetParticle,
        primary: Color,
        accent: Color,
        in context: inout GraphicsContext
    ) {
        let width = sweet.width
        let height = sweet.height

        var leftWrapper = Path()
        leftWrapper.move(to: CGPoint(x: -width * 0.31, y: -height * 0.3))
        leftWrapper.addLine(to: CGPoint(x: -width * 0.52, y: -height * 0.48))
        leftWrapper.addLine(to: CGPoint(x: -width * 0.47, y: height * 0.48))
        leftWrapper.addLine(to: CGPoint(x: -width * 0.31, y: height * 0.3))
        leftWrapper.closeSubpath()

        var rightWrapper = Path()
        rightWrapper.move(to: CGPoint(x: width * 0.31, y: -height * 0.3))
        rightWrapper.addLine(to: CGPoint(x: width * 0.52, y: -height * 0.48))
        rightWrapper.addLine(to: CGPoint(x: width * 0.47, y: height * 0.48))
        rightWrapper.addLine(to: CGPoint(x: width * 0.31, y: height * 0.3))
        rightWrapper.closeSubpath()

        context.fill(
            leftWrapper,
            with: .linearGradient(
                Gradient(colors: [
                    accent.opacity(0.7),
                    primary,
                    accent.opacity(0.82)
                ]),
                startPoint: CGPoint(x: -width / 2, y: -height / 2),
                endPoint: CGPoint(x: -width * 0.28, y: height / 2)
            )
        )
        context.fill(
            rightWrapper,
            with: .linearGradient(
                Gradient(colors: [
                    accent.opacity(0.82),
                    primary,
                    accent.opacity(0.68)
                ]),
                startPoint: CGPoint(x: width * 0.28, y: -height / 2),
                endPoint: CGPoint(x: width / 2, y: height / 2)
            )
        )

        let bodyRect = CGRect(
            x: -width * 0.33,
            y: -height * 0.48,
            width: width * 0.66,
            height: height * 0.96
        )
        let body = Path(
            roundedRect: bodyRect,
            cornerRadius: height * 0.34
        )
        context.fill(
            body,
            with: .linearGradient(
                Gradient(colors: [
                    .white.opacity(0.68),
                    primary,
                    accent.opacity(0.9),
                    primary.opacity(0.82)
                ]),
                startPoint: CGPoint(x: bodyRect.minX, y: bodyRect.minY),
                endPoint: CGPoint(x: bodyRect.maxX, y: bodyRect.maxY)
            )
        )
        context.stroke(
            body,
            with: .color(.white.opacity(0.42)),
            lineWidth: 0.8
        )

        let shine = Path(
            roundedRect: CGRect(
                x: bodyRect.minX + 3,
                y: bodyRect.minY + 2,
                width: bodyRect.width * 0.46,
                height: max(1.5, bodyRect.height * 0.16)
            ),
            cornerRadius: 2
        )
        context.fill(shine, with: .color(.white.opacity(0.72)))
    }

    private func drawLollipop(
        _ sweet: BirthdaySweetParticle,
        primary: Color,
        accent: Color,
        in context: inout GraphicsContext
    ) {
        let width = sweet.width
        let height = sweet.height
        let headSize = min(width, height * 0.62)

        let stick = Path(
            roundedRect: CGRect(
                x: -1.2,
                y: 0,
                width: 2.4,
                height: height * 0.54
            ),
            cornerRadius: 1.2
        )
        context.fill(
            stick,
            with: .linearGradient(
                Gradient(colors: [.white, .white.opacity(0.48)]),
                startPoint: .zero,
                endPoint: CGPoint(x: 2, y: height * 0.54)
            )
        )

        let headRect = CGRect(
            x: -headSize / 2,
            y: -height * 0.46,
            width: headSize,
            height: headSize
        )
        let head = Path(ellipseIn: headRect)
        context.fill(
            head,
            with: .radialGradient(
                Gradient(colors: [
                    .white.opacity(0.8),
                    primary,
                    accent.opacity(0.92)
                ]),
                center: CGPoint(
                    x: headRect.minX + headRect.width * 0.32,
                    y: headRect.minY + headRect.height * 0.26
                ),
                startRadius: 0,
                endRadius: headSize * 0.68
            )
        )
        context.stroke(
            head,
            with: .color(.white.opacity(0.5)),
            lineWidth: 0.9
        )

        var swirl = Path()
        swirl.move(to: CGPoint(x: -headSize * 0.25, y: -height * 0.2))
        swirl.addCurve(
            to: CGPoint(x: headSize * 0.27, y: -height * 0.18),
            control1: CGPoint(x: -headSize * 0.08, y: -height * 0.38),
            control2: CGPoint(x: headSize * 0.28, y: -height * 0.35)
        )
        context.stroke(
            swirl,
            with: .color(.white.opacity(0.7)),
            style: StrokeStyle(lineWidth: 1.4, lineCap: .round)
        )
    }

    private func drawChew(
        _ sweet: BirthdaySweetParticle,
        primary: Color,
        accent: Color,
        in context: inout GraphicsContext
    ) {
        let rect = CGRect(
            x: -sweet.width / 2,
            y: -sweet.height / 2,
            width: sweet.width,
            height: sweet.height
        )
        let chew = Path(
            roundedRect: rect,
            cornerRadius: sweet.height * 0.34
        )
        context.fill(
            chew,
            with: .linearGradient(
                Gradient(colors: [
                    .white.opacity(0.62),
                    primary,
                    accent
                ]),
                startPoint: CGPoint(x: rect.minX, y: rect.minY),
                endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
            )
        )
        context.stroke(
            chew,
            with: .color(.white.opacity(0.44)),
            lineWidth: 0.8
        )

        for stripe in -1...1 {
            var line = Path()
            let x = CGFloat(stripe) * sweet.width * 0.22
            line.move(to: CGPoint(x: x - 3, y: rect.minY + 2))
            line.addLine(to: CGPoint(x: x + 3, y: rect.maxY - 2))
            context.stroke(
                line,
                with: .color(.white.opacity(0.52)),
                style: StrokeStyle(lineWidth: 1.2, lineCap: .round)
            )
        }
    }

    private static let palette: [Color] = [
        Color(red: 0.98, green: 0.16, blue: 0.31),
        Color(red: 1, green: 0.61, blue: 0.03),
        Color(red: 0.12, green: 0.75, blue: 0.93),
        Color(red: 0.72, green: 0.25, blue: 0.95),
        Color(red: 1, green: 0.25, blue: 0.65),
        Color(red: 0.16, green: 0.76, blue: 0.42),
        Color(red: 0.12, green: 0.42, blue: 0.98)
    ]

    private static let accentPalette: [Color] = [
        Color(red: 0.68, green: 0.03, blue: 0.16),
        Color(red: 1, green: 0.82, blue: 0.08),
        Color(red: 0.03, green: 0.39, blue: 0.84),
        Color(red: 0.38, green: 0.08, blue: 0.66),
        Color(red: 0.76, green: 0.05, blue: 0.34),
        Color(red: 0.02, green: 0.48, blue: 0.24),
        Color(red: 0.04, green: 0.20, blue: 0.72)
    ]
}

private struct BirthdaySweetParticle: Sendable {
    enum Kind: Sendable {
        case wrapped
        case lollipop
        case chew
    }

    let kind: Kind
    let delay: TimeInterval
    let duration: TimeInterval
    let horizontalVelocity: Double
    let verticalVelocity: Double
    let gravity: Double
    let driftDistance: Double
    let driftSpeed: Double
    let phase: Double
    let initialRotation: Double
    let rotationSpeed: Double
    let tumbleSpeed: Double
    let width: Double
    let height: Double
    let colorIndex: Int

    static let all: [BirthdaySweetParticle] = (0..<18).map { index in
        let kind: Kind = if index.isMultiple(of: 6) {
            .lollipop
        } else if index.isMultiple(of: 4) {
            .chew
        } else {
            .wrapped
        }
        let horizontalSeed = Double((index * 37) % 101) / 100

        return BirthdaySweetParticle(
            kind: kind,
            delay: Double((index * 23) % 30) / 100,
            duration: 2.5 + Double((index * 17) % 85) / 100,
            horizontalVelocity: (horizontalSeed - 0.5) * 0.46,
            verticalVelocity: 0.12 + Double((index * 31) % 11) / 100,
            gravity: 0.52 + Double((index * 19) % 10) / 100,
            driftDistance: 3 + Double((index * 13) % 9),
            driftSpeed: 3.4 + Double((index * 29) % 34) / 10,
            phase: Double((index * 47) % 628) / 100,
            initialRotation: Double((index * 73) % 628) / 100,
            rotationSpeed: (index.isMultiple(of: 2) ? 1 : -1)
                * (2.6 + Double((index * 11) % 34) / 10),
            tumbleSpeed: 4.8 + Double((index * 17) % 42) / 10,
            width: kind == .lollipop
                ? Double(18 + (index * 5) % 7)
                : Double(24 + (index * 7) % 13),
            height: kind == .lollipop
                ? Double(30 + (index * 3) % 10)
                : Double(13 + (index * 5) % 6),
            colorIndex: index
        )
    }
}

@MainActor
private enum BirthdayPinyataHaptics {
    static func hit(number: Int) {
        let style: UIImpactFeedbackGenerator.FeedbackStyle = switch number {
        case 1: .light
        case 2: .medium
        case 3: .heavy
        default: .rigid
        }
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred(intensity: min(0.48 + CGFloat(number) * 0.13, 1))
    }
}

private struct ShakeDetectorView: UIViewControllerRepresentable {
    let onShake: @MainActor () -> Void

    func makeUIViewController(context: Context) -> ShakeDetectorViewController {
        ShakeDetectorViewController(onShake: onShake)
    }

    func updateUIViewController(
        _ viewController: ShakeDetectorViewController,
        context: Context
    ) {
        viewController.onShake = onShake
    }

    static func dismantleUIViewController(
        _ viewController: ShakeDetectorViewController,
        coordinator: Void
    ) {
        viewController.resignFirstResponder()
    }
}

@MainActor
private final class ShakeDetectorViewController: UIViewController {
    var onShake: @MainActor () -> Void

    init(onShake: @escaping @MainActor () -> Void) {
        self.onShake = onShake
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var canBecomeFirstResponder: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        becomeFirstResponder()
    }

    override func motionEnded(
        _ motion: UIEvent.EventSubtype,
        with event: UIEvent?
    ) {
        super.motionEnded(motion, with: event)
        guard motion == .motionShake else { return }
        onShake()
    }
}
