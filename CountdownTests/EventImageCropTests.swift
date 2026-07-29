import XCTest
@testable import Countdown

final class EventImageCropTests: XCTestCase {
    func testCropValuesAreClampedToSupportedGestureRange() {
        let crop = EventImageCrop(
            zoom: 8,
            horizontalPosition: -3,
            verticalPosition: 2
        ).clamped

        XCTAssertEqual(crop.zoom, 4)
        XCTAssertEqual(crop.horizontalPosition, -1)
        XCTAssertEqual(crop.verticalPosition, 1)
    }

    func testPortraitCropConvertsNormalizedPositionToRenderedOffset() {
        let metrics = EventImageCropMetrics(
            imageSize: CGSize(width: 1_200, height: 800),
            containerSize: CGSize(width: 300, height: 600),
            crop: EventImageCrop(
                zoom: 1.5,
                horizontalPosition: 0.5,
                verticalPosition: -1
            )
        )

        XCTAssertEqual(metrics.renderedSize.width, 1_350, accuracy: 0.001)
        XCTAssertEqual(metrics.renderedSize.height, 900, accuracy: 0.001)
        XCTAssertEqual(metrics.maximumOffset.width, 525, accuracy: 0.001)
        XCTAssertEqual(metrics.maximumOffset.height, 150, accuracy: 0.001)
        XCTAssertEqual(metrics.offset.width, 262.5, accuracy: 0.001)
        XCTAssertEqual(metrics.offset.height, -150, accuracy: 0.001)
    }

    func testWidgetCropUsesItsOwnWideContainerGeometry() {
        let metrics = EventImageCropMetrics(
            imageSize: CGSize(width: 1_200, height: 800),
            containerSize: CGSize(width: 600, height: 280),
            crop: EventImageCrop(
                zoom: 2,
                horizontalPosition: -0.5,
                verticalPosition: 0.25
            )
        )

        XCTAssertEqual(metrics.renderedSize.width, 1_200, accuracy: 0.001)
        XCTAssertEqual(metrics.renderedSize.height, 800, accuracy: 0.001)
        XCTAssertEqual(metrics.maximumOffset.width, 300, accuracy: 0.001)
        XCTAssertEqual(metrics.maximumOffset.height, 260, accuracy: 0.001)
        XCTAssertEqual(metrics.offset.width, -150, accuracy: 0.001)
        XCTAssertEqual(metrics.offset.height, 65, accuracy: 0.001)
    }

    func testExistingSavedEventsDecodeWithoutCropMetadata() throws {
        let original = CountdownEvent(
            title: "Existing countdown",
            targetDate: .now,
            countdownImageCrop: EventImageCrop(
                zoom: 2,
                horizontalPosition: 0.4,
                verticalPosition: -0.2
            ),
            widgetImageCrop: EventImageCrop(
                zoom: 1.4,
                horizontalPosition: -0.3,
                verticalPosition: 0.5
            )
        )
        let encoded = try JSONEncoder().encode(original)
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )
        object.removeValue(forKey: "countdownImageCrop")
        object.removeValue(forKey: "widgetImageCrop")

        let oldData = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(CountdownEvent.self, from: oldData)

        XCTAssertNil(decoded.countdownImageCrop)
        XCTAssertNil(decoded.widgetImageCrop)
        XCTAssertEqual(decoded.title, original.title)
    }
}
