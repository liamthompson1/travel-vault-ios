import UIKit
import XCTest
@testable import Countdown

final class ShareImageRendererTests: XCTestCase {
    @MainActor
    func testEveryShareFormatExportsExactFixedCanvasWithPhotoFill() throws {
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

        for format in ShareFormat.allCases {
            let image = try XCTUnwrap(
                ShareImageRenderer.render(event: event, imageData: photoData, format: format)
            )
            XCTAssertEqual(image.cgImage?.width, Int(format.size.width))
            XCTAssertEqual(image.cgImage?.height, Int(format.size.height))
            assertPhotoFillsFixedCanvas(
                in: image,
                canvasSize: format.size,
                sourceSize: sourceSize,
                format: format
            )

            let attachment = XCTAttachment(image: image)
            attachment.name = "Rendered \(format.title) share with edge-marked photo"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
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

    private func assertPhotoFillsFixedCanvas(
        in image: UIImage,
        canvasSize: CGSize,
        sourceSize: CGSize,
        format: ShareFormat
    ) {
        let fillScale = max(
            canvasSize.width / sourceSize.width,
            canvasSize.height / sourceSize.height
        )
        let edgeBandHeight = 48 * fillScale
        let top = pixel(in: image, at: CGPoint(x: canvasSize.width / 2, y: 18))
        let photoBody = pixel(
            in: image,
            at: CGPoint(x: canvasSize.width / 2, y: edgeBandHeight + 24)
        )
        let bottom = pixel(
            in: image,
            at: CGPoint(x: canvasSize.width - 24, y: canvasSize.height - 18)
        )

        XCTAssertGreaterThan(top.red, top.green * 1.5, "Photo did not fill the top of \(format.title)")
        XCTAssertGreaterThan(top.blue, top.green, "Photo did not fill the top of \(format.title)")
        XCTAssertGreaterThan(photoBody.red, photoBody.green * 1.25, "Photo fill was not sharp in \(format.title)")
        XCTAssertGreaterThan(photoBody.green, photoBody.blue * 2, "Photo fill was not sharp in \(format.title)")
        XCTAssertGreaterThan(bottom.red, bottom.green * 1.5, "Photo did not fill the bottom of \(format.title)")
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
