import SwiftUI
import UIKit
import WidgetKit
import XCTest

struct CountdownWidgetEntry: TimelineEntry {
    let date: Date
    let event: CountdownEvent?
}

@MainActor
final class CountdownWidgetLayoutTests: XCTestCase {
    func testPinyataLogoIsPackagedWithTheWidget() {
        XCTAssertNotNil(UIImage(
            named: "logo-pinata",
            in: Bundle(for: WidgetAssetBundleMarker.self),
            compatibleWith: nil
        ))
    }

    func testFullCountdownFitsEveryHomeScreenWidgetFamily() throws {
        let now = Date.now
        let event = CountdownEvent(
            title: "Our wonderfully long Mallorca family summer escape",
            targetDate: now.addingTimeInterval(
                TimeInterval((6 * 86_400) + (16 * 3_600) + (43 * 60) + 55)
            ),
            includesTime: true,
            category: .holiday,
            theme: .lagoon
        )

        let layouts: [(WidgetFamily, CGSize, String)] = [
            (.systemSmall, CGSize(width: 170, height: 170), "Small full countdown widget"),
            (.systemMedium, CGSize(width: 364, height: 170), "Medium full countdown widget"),
            (.systemLarge, CGSize(width: 364, height: 382), "Large full countdown widget")
        ]

        for (family, size, name) in layouts {
            let image = try render(event: event, now: now, family: family, size: size)
            XCTAssertEqual(image.size.width, size.width, accuracy: 0.5)
            XCTAssertEqual(image.size.height, size.height, accuracy: 0.5)

            let attachment = XCTAttachment(image: image)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    func testCompletedTodayStateFits() throws {
        let now = Date.now
        let startOfToday = Calendar.current.startOfDay(for: now)
        let event = CountdownEvent(
            title: "Today’s holiday",
            targetDate: startOfToday,
            includesTime: false,
            category: .holiday,
            theme: .sunset
        )

        let image = try render(
            event: event,
            now: now,
            family: .systemMedium,
            size: CGSize(width: 364, height: 170)
        )

        let attachment = XCTAttachment(image: image)
        attachment.name = "Completed today widget"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func render(
        event: CountdownEvent,
        now: Date,
        family: WidgetFamily,
        size: CGSize
    ) throws -> UIImage {
        let content = ZStack {
            WidgetBackdrop(event: event)
            CountdownWidgetView(
                entry: CountdownWidgetEntry(date: now, event: event),
                familyOverride: family
            )
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 24))

        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        return try XCTUnwrap(renderer.uiImage)
    }
}
