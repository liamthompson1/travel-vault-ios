import SwiftUI
import UIKit

struct EventImageCrop: Codable, Hashable, Sendable {
    static let centered = EventImageCrop()

    var zoom: Double
    var horizontalPosition: Double
    var verticalPosition: Double

    init(
        zoom: Double = 1,
        horizontalPosition: Double = 0,
        verticalPosition: Double = 0
    ) {
        self.zoom = zoom
        self.horizontalPosition = horizontalPosition
        self.verticalPosition = verticalPosition
    }

    var clamped: EventImageCrop {
        EventImageCrop(
            zoom: min(max(zoom, 1), 4),
            horizontalPosition: min(max(horizontalPosition, -1), 1),
            verticalPosition: min(max(verticalPosition, -1), 1)
        )
    }
}

struct EventImageCropMetrics: Equatable {
    let renderedSize: CGSize
    let maximumOffset: CGSize
    let offset: CGSize

    init(imageSize: CGSize, containerSize: CGSize, crop: EventImageCrop) {
        guard imageSize.width > 0,
              imageSize.height > 0,
              containerSize.width > 0,
              containerSize.height > 0 else {
            renderedSize = .zero
            maximumOffset = .zero
            offset = .zero
            return
        }

        let crop = crop.clamped
        let fillScale = max(
            containerSize.width / imageSize.width,
            containerSize.height / imageSize.height
        )
        let zoom = CGFloat(crop.zoom)
        let width = imageSize.width * fillScale * zoom
        let height = imageSize.height * fillScale * zoom
        let maximumX = max(0, (width - containerSize.width) / 2)
        let maximumY = max(0, (height - containerSize.height) / 2)

        renderedSize = CGSize(width: width, height: height)
        maximumOffset = CGSize(width: maximumX, height: maximumY)
        offset = CGSize(
            width: maximumX * CGFloat(crop.horizontalPosition),
            height: maximumY * CGFloat(crop.verticalPosition)
        )
    }
}

struct CroppedEventImage: View {
    let image: UIImage
    let crop: EventImageCrop

    var body: some View {
        GeometryReader { geometry in
            let metrics = EventImageCropMetrics(
                imageSize: image.size,
                containerSize: geometry.size,
                crop: crop
            )

            ZStack {
                Image(uiImage: image)
                    .resizable()
                    .frame(
                        width: metrics.renderedSize.width,
                        height: metrics.renderedSize.height
                    )
                    .offset(
                        x: metrics.offset.width,
                        y: metrics.offset.height
                    )
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
    }
}
