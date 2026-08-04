import SwiftUI
import UIKit

extension Color {
    static let pinyataPurple = Color(
        red: 84.0 / 255.0,
        green: 46.0 / 255.0,
        blue: 145.0 / 255.0
    )
}

@MainActor
enum CountdownTypography {
    static func configureUIKit() {
        let navigationBar = UINavigationBar.appearance()
        let largeTitleAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.roundedSystemFont(ofSize: 34, weight: .bold)
        ]
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.roundedSystemFont(ofSize: 17, weight: .semibold)
        ]

        // SwiftUI's NavigationStack can create its own UINavigationBarAppearance,
        // so setting only the proxy text attributes is not enough on newer iOS
        // releases. Configure every navigation-bar state explicitly.
        navigationBar.largeTitleTextAttributes = largeTitleAttributes
        navigationBar.titleTextAttributes = titleAttributes

        let standardAppearance = UINavigationBarAppearance()
        standardAppearance.configureWithDefaultBackground()
        standardAppearance.largeTitleTextAttributes = largeTitleAttributes
        standardAppearance.titleTextAttributes = titleAttributes

        let scrollEdgeAppearance = UINavigationBarAppearance()
        scrollEdgeAppearance.configureWithTransparentBackground()
        scrollEdgeAppearance.largeTitleTextAttributes = largeTitleAttributes
        scrollEdgeAppearance.titleTextAttributes = titleAttributes

        navigationBar.standardAppearance = standardAppearance
        navigationBar.compactAppearance = standardAppearance
        navigationBar.scrollEdgeAppearance = scrollEdgeAppearance

        let barButton = UIBarButtonItem.appearance()
        barButton.setTitleTextAttributes(
            [.font: UIFont.roundedSystemFont(ofSize: 17, weight: .regular)],
            for: .normal
        )
        barButton.setTitleTextAttributes(
            [.font: UIFont.roundedSystemFont(ofSize: 17, weight: .semibold)],
            for: .highlighted
        )

        let segmentedControl = UISegmentedControl.appearance()
        segmentedControl.setTitleTextAttributes(
            [.font: UIFont.roundedSystemFont(ofSize: 13, weight: .medium)],
            for: .normal
        )
        segmentedControl.setTitleTextAttributes(
            [.font: UIFont.roundedSystemFont(ofSize: 13, weight: .semibold)],
            for: .selected
        )

        let tabBarItem = UITabBarItem.appearance()
        tabBarItem.setTitleTextAttributes(
            [.font: UIFont.roundedSystemFont(ofSize: 10, weight: .semibold)],
            for: .normal
        )
        tabBarItem.setTitleTextAttributes(
            [.font: UIFont.roundedSystemFont(ofSize: 10, weight: .semibold)],
            for: .selected
        )

        UISearchTextField.appearance().font = UIFont.roundedSystemFont(
            ofSize: 17,
            weight: .regular
        )
    }
}

private extension UIFont {
    static func roundedSystemFont(ofSize size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let font = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = font.fontDescriptor.withDesign(.rounded) else { return font }
        return UIFont(descriptor: descriptor, size: size)
    }
}

struct PinyataToolbarLogo: View {
    private var logoHeight: CGFloat {
        if #available(iOS 26, *) { return 92 }
        return 40
    }

    var body: some View {
        Image("logo-pinata")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: logoHeight)
            .accessibilityLabel("Holiday Extras")
            .accessibilityIdentifier("pinyata-toolbar-logo")
    }
}

extension EventTheme {
    var colors: [Color] {
        switch self {
        case .ocean: [.indigo, .blue, .cyan]
        case .sunset: [.purple, .pink, .orange]
        case .lagoon: [.teal, .cyan, .blue]
        case .violet: [.indigo, .purple, .pink]
        case .forest: [.green, .teal, .blue]
        case .celebration: [.pink, .orange, .yellow]
        }
    }

    var primaryColor: Color { colors[1] }
}

struct EventBackdrop: View {
    let event: CountdownEvent
    let imageData: Data?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let imageData, let image = UIImage(data: imageData) {
                    CroppedEventImage(
                        image: image,
                        crop: event.countdownImageCrop ?? .centered
                    )
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                } else {
                    LinearGradient(
                        colors: event.theme.colors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    Circle()
                        .fill(event.theme.colors.last?.opacity(0.75) ?? .clear)
                        .frame(width: 420, height: 420)
                        .blur(radius: 70)
                        .offset(x: 170, y: -250)

                    Circle()
                        .fill(event.theme.colors.first?.opacity(0.65) ?? .clear)
                        .frame(width: 360, height: 360)
                        .blur(radius: 60)
                        .offset(x: -180, y: 300)
                }

                LinearGradient(
                    colors: [.black.opacity(0.12), .black.opacity(0.2), .black.opacity(0.58)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
    }
}

extension Font {
    static func countdown(_ style: TextStyle, weight: Weight = .regular) -> Font {
        .system(style, design: .rounded, weight: weight)
    }

    static func countdown(size: CGFloat, weight: Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

enum CountdownActionButtonMetrics {
    static let height: CGFloat = 40
    static let spacing: CGFloat = 10
    static let labelFont = Font.countdown(size: 17, weight: .bold)

    private static let glassVisualOutset: CGFloat = 14
    private static let contentGap: CGFloat = 12

    static func contentClearance(buttonCount: Int) -> CGFloat {
        let count = max(buttonCount, 0)
        let spacingTotal = CGFloat(max(count - 1, 0)) * spacing
        return CGFloat(count) * (height + glassVisualOutset)
            + spacingTotal
            + contentGap
    }
}

extension View {
    func fullWidthTapTarget(
        minHeight: CGFloat = 52,
        alignment: Alignment = .center
    ) -> some View {
        frame(maxWidth: .infinity, minHeight: minHeight, alignment: alignment)
            .contentShape(Rectangle())
    }
}

struct CountdownDetailRow: View {
    let label: String
    let value: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(label)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Text(value)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: true, vertical: false)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(label.uppercased())
                    .font(.countdown(.caption, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                Text(value)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
