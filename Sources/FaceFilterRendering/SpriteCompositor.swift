//
//  SpriteCompositor.swift
//  FaceFilterRendering
//

import CoreGraphics
import CoreImage
import Foundation
import FaceFilterCore

/// Ghép các layer 2D lên ảnh nền trong hệ toạ độ Core Image.
///
/// Dùng chung cho renderer Core Image; `FaceFilterRealityKit` sẽ dùng lại để ghép
/// sprite 2D lên kết quả 3D.
package enum SpriteCompositor {

    /// Một ảnh cần ghép. `transform == nil` = giữ nguyên toạ độ Core Image.
    package struct Item {
        package let image: CIImage
        package let transform: FilterTransform?
        package let opacity: Float

        package init(image: CIImage, transform: FilterTransform?, opacity: Float) {
            self.image = image
            self.transform = transform
            self.opacity = opacity
        }
    }

    /// Ghép `items` theo đúng thứ tự (sau nằm trên) lên `base`.
    package static func composite(_ base: CIImage, items: [Item]) -> CIImage {
        var result = base
        for item in items {
            guard item.opacity > 0.001 else { continue }

            var image = item.image
            if let transform = item.transform {
                image = place(image, transform: transform, canvasHeight: base.extent.height)
            }
            image = applyingOpacity(image, opacity: item.opacity)
            result = image.composited(over: result)
        }
        return result.cropped(to: base.extent)
    }

    /// Đặt ảnh theo transform trong frame pixel space (gốc trên-trái, y xuống).
    package static func place(_ image: CIImage,
                              transform: FilterTransform,
                              canvasHeight: CGFloat) -> CIImage {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0,
              extent.width.isFinite, extent.height.isFinite,
              canvasHeight > 0 else {
            return image
        }

        let normalized = image.transformed(
            by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY)
        )

        // Perspective: 4 góc ảnh đã chiếu sẵn trong frame pixel space.
        if let corners = transform.corners, corners.count == 4,
           corners.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) {
            func flipped(_ point: CGPoint) -> CIVector {
                CIVector(x: point.x, y: canvasHeight - point.y)
            }
            return normalized.applyingFilter("CIPerspectiveTransform", parameters: [
                "inputTopLeft": flipped(corners[0]),
                "inputTopRight": flipped(corners[1]),
                "inputBottomRight": flipped(corners[2]),
                "inputBottomLeft": flipped(corners[3]),
            ])
        }

        let width = extent.width
        let height = extent.height
        let targetWidth = max(transform.size.width * max(transform.horizontalScale, 0.001), 0.001)
        let targetHeight = max(transform.size.height, 0.001)
        let scaleX = targetWidth / width * (transform.mirrored ? -1 : 1)
        let scaleY = targetHeight / height

        // Frame pixel space (y xuống) → Core Image (y lên), rồi xoay ngược dấu
        // để roll dương vẫn là chiều kim đồng hồ trên ảnh.
        let center = CGPoint(x: transform.center.x, y: canvasHeight - transform.center.y)

        let affine = CGAffineTransform(translationX: -width / 2, y: -height / 2)
            .concatenating(CGAffineTransform(scaleX: scaleX, y: scaleY))
            .concatenating(CGAffineTransform(rotationAngle: -transform.rotation))
            .concatenating(CGAffineTransform(translationX: center.x, y: center.y))

        return normalized.transformed(by: affine)
    }

    package static func applyingOpacity(_ image: CIImage, opacity: Float) -> CIImage {
        let value = CGFloat(min(max(opacity, 0), 1))
        guard value < 0.999 else { return image }

        return image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: value, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: value, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: value, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: value),
        ])
    }
}
