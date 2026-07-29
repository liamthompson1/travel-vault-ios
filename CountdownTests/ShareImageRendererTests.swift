import UIKit
import XCTest
@testable import Countdown

final class ShareImageRendererTests: XCTestCase {
    @MainActor
    func testEveryShareTemplateAndFormatExportsExactCanvasWithSharpPhotoFill() throws {
        let target = Calendar.current.date(byAdding: .day, value: 6, to: .now) ?? .now
        let end = Calendar.current.date(byAdding: .day, value: 14, to: target) ?? target
        let event = CountdownEvent(
            title: "Our wonderfully long Mallorca family summer escape",
            targetDate: target,
            endDate: end,
            includesTime: true,
            category: .holiday,
            theme: .ocean,
            travelDetails: TravelDetails(
                departureAirport: "LHR",
                arrivalAirport: "PMI",
                airline: "British Airways",
                flightNumber: "BA1234",
                finalDestination: "Palma"
            )
        )
        let sourceSize = CGSize(width: 1_600, height: 900)
        let photoData = try XCTUnwrap(edgeMarkedLandscapePhoto().pngData())

        for template in ShareTemplate.allCases {
            for format in ShareFormat.allCases {
                let image = try XCTUnwrap(
                    ShareImageRenderer.render(
                        event: event,
                        imageData: photoData,
                        format: format,
                        template: template
                    )
                )
                XCTAssertEqual(image.cgImage?.width, Int(format.size.width))
                XCTAssertEqual(image.cgImage?.height, Int(format.size.height))
                assertPhotoFillsFixedSpace(
                    in: image,
                    canvasSize: format.size,
                    sourceSize: sourceSize,
                    format: format,
                    template: template
                )

                let attachment = XCTAttachment(image: image)
                attachment.name = "\(template.title) · \(format.title)"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
    }

    func testShareCopyChangesWithCountdownAndIncludesDestination() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/London"))
        let now = try XCTUnwrap(
            calendar.date(
                from: DateComponents(
                    year: 2026,
                    month: 7,
                    day: 27,
                    hour: 12
                )
            )
        )
        let target = try XCTUnwrap(
            calendar.date(byAdding: .day, value: 1, to: now)
        )
        let event = CountdownEvent(
            title: "Palma holiday",
            targetDate: target,
            includesTime: true,
            category: .holiday,
            travelDetails: TravelDetails(
                departureAirport: "LGW",
                arrivalAirport: "PMI",
                airline: "",
                flightNumber: "",
                finalDestination: "Palma"
            )
        )

        let copy = ShareCopy(event: event, now: now, calendar: calendar)
        XCTAssertEqual(copy.kicker, "One more sleep")
        XCTAssertEqual(copy.destination, "Next stop · Palma")
        XCTAssertEqual(copy.caption, "Tomorrow until Palma holiday")
    }

    func testOnHolidayShareCopyUsesHolidayMode() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/London"))
        let now = try XCTUnwrap(
            calendar.date(
                from: DateComponents(
                    year: 2026,
                    month: 7,
                    day: 28,
                    hour: 12
                )
            )
        )
        let target = try XCTUnwrap(
            calendar.date(byAdding: .day, value: -1, to: now)
        )
        let end = try XCTUnwrap(
            calendar.date(byAdding: .day, value: 3, to: now)
        )
        let event = CountdownEvent(
            title: "Palma holiday",
            targetDate: target,
            endDate: end,
            includesTime: true,
            category: .holiday
        )

        let copy = ShareCopy(event: event, now: now, calendar: calendar)
        XCTAssertEqual(copy.kicker, "Holiday mode")
        XCTAssertFalse(copy.kicker.localizedCaseInsensitiveContains("out of office"))
    }

    @MainActor
    private func edgeMarkedLandscapePhoto() -> UIImage {
        let size = CGSize(width: 1_600, height: 900)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.systemOrange.setFill()
            context.fill(CGRect(origin: .zero, size: size))

            UIColor.systemPink.setFill()
            context.fill(CGRect(x: 0, y: 0, width: size.width, height: 48))
            context.fill(CGRect(x: 0, y: size.height - 48, width: size.width, height: 48))
            context.fill(CGRect(x: 0, y: 0, width: 48, height: size.height))
            context.fill(CGRect(x: size.width - 48, y: 0, width: 48, height: size.height))

            UIColor.systemYellow.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 150, height: 150))
            UIColor.systemGreen.setFill()
            context.fill(CGRect(x: size.width - 150, y: 0, width: 150, height: 150))
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: size.height - 150, width: 150, height: 150))
            UIColor.systemRed.setFill()
            context.fill(CGRect(x: size.width - 150, y: size.height - 150, width: 150, height: 150))
        }
    }

    private func assertPhotoFillsFixedSpace(
        in image: UIImage,
        canvasSize: CGSize,
        sourceSize: CGSize,
        format: ShareFormat,
        template: ShareTemplate
    ) {
        let photoFrame: CGRect
        switch template {
        case .classic:
            photoFrame = CGRect(origin: .zero, size: canvasSize)
        case .postcard:
            photoFrame = CGRect(
                x: format.postcardPhotoInset,
                y: format.postcardPhotoInset,
                width: canvasSize.width - (format.postcardPhotoInset * 2),
                height: format.postcardPhotoHeight
            )
        case .bigDays:
            photoFrame = CGRect(
                x: 0,
                y: 0,
                width: canvasSize.width,
                height: format.posterPhotoHeight
            )
        }

        let fillScale = max(
            photoFrame.width / sourceSize.width,
            photoFrame.height / sourceSize.height
        )
        let edgeBandHeight = 48 * fillScale
        let sampleX = photoFrame.midX
        let visibleEdgePoint: CGPoint
        if photoFrame.width / photoFrame.height
            > sourceSize.width / sourceSize.height {
            // Wider photo windows crop the source's top and bottom, so the
            // source's left edge remains visible.
            visibleEdgePoint = CGPoint(
                x: photoFrame.minX + 18,
                y: photoFrame.midY
            )
        } else {
            // Taller photo windows crop the source's sides, so the source's
            // top edge remains visible.
            visibleEdgePoint = CGPoint(
                x: sampleX,
                y: photoFrame.minY + 18
            )
        }
        let visibleEdge = pixel(in: image, at: visibleEdgePoint)
        let photoBody = pixel(
            in: image,
            at: CGPoint(
                x: sampleX,
                y: photoFrame.minY + edgeBandHeight + 24
            )
        )
        let bottom = pixel(
            in: image,
            at: CGPoint(
                x: sampleX,
                y: photoFrame.maxY - 18
            )
        )

        let context = "\(template.title) \(format.title)"
        XCTAssertGreaterThan(
            visibleEdge.red,
            visibleEdge.green * 1.35,
            "Photo did not fill the edge of its fixed space in \(context)"
        )
        XCTAssertGreaterThan(
            visibleEdge.blue,
            visibleEdge.green,
            "Photo did not fill the edge of its fixed space in \(context)"
        )
        XCTAssertGreaterThan(
            photoBody.red,
            photoBody.green * 1.18,
            "Photo fill was not sharp in \(context)"
        )
        XCTAssertGreaterThan(
            photoBody.green,
            photoBody.blue * 1.8,
            "Photo fill was not sharp in \(context)"
        )
        XCTAssertGreaterThan(
            bottom.red,
            bottom.green * 1.35,
            "Photo did not fill the bottom of its fixed space in \(context)"
        )
    }

    private func pixel(in image: UIImage, at point: CGPoint) -> RGBPixel {
        guard let image = image.cgImage,
              let cropped = image.cropping(to: CGRect(
                x: max(0, min(image.width - 1, Int(point.x))),
                y: max(0, min(image.height - 1, Int(point.y))),
                width: 1,
                height: 1
              )) else {
            XCTFail("Could not inspect rendered share image")
            return .zero
        }

        var bytes = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &bytes,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                | CGBitmapInfo.byteOrder32Big.rawValue
        ) else {
            XCTFail("Could not create pixel inspection context")
            return .zero
        }
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return RGBPixel(
            red: Double(bytes[0]),
            green: Double(bytes[1]),
            blue: Double(bytes[2])
        )
    }
}

private struct RGBPixel {
    let red: Double
    let green: Double
    let blue: Double

    static let zero = RGBPixel(red: 0, green: 0, blue: 0)
}
