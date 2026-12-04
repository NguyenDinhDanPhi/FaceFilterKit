//
//  FilterPlacement.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation

/// Toán đặt một layer 2D lên khuôn mặt.
///
/// Offset tính theo **face coordinates** (x dương = phải, y dương = lên), nhân
/// với `eyeDistance`, rồi xoay theo roll. Chỉ chỗ này đổi dấu `dy`; caller luôn
/// nghĩ "dy dương = lên".
public enum FilterPlacement {

    /// Transform cho asset gắn vào `anchor` của mặt.
    public static func transform(on face: FaceObservation,
                                 anchor: FaceAnchor,
                                 width: FilterSize,
                                 aspectRatio: CGFloat,
                                 offset: CGVector = .zero,
                                 rotation: FilterRotation = .followRoll,
                                 yawPerspective: Bool = false,
                                 pivot: UnitPoint2D = .center) -> FilterTransform? {
        guard let anchorPoint = anchor.point(on: face) else { return nil }
        return transform(on: face,
                         anchorPoint: anchorPoint,
                         width: width,
                         aspectRatio: aspectRatio,
                         offset: offset,
                         rotation: rotation,
                         yawPerspective: yawPerspective,
                         pivot: pivot)
    }

    /// Như trên nhưng nhận thẳng điểm neo (dùng cho `StickerAnchor`).
    public static func transform(on face: FaceObservation,
                                 anchorPoint: CGPoint,
                                 width: FilterSize,
                                 aspectRatio: CGFloat,
                                 offset: CGVector = .zero,
                                 rotation: FilterRotation = .followRoll,
                                 yawPerspective: Bool = false,
                                 pivot: UnitPoint2D = .center,
                                 mirrored: Bool = false) -> FilterTransform {
        let resolvedWidth = max(width.resolved(for: face), 0.5)
        let ratio = (aspectRatio.isFinite && aspectRatio > 0) ? aspectRatio : 1
        let height = resolvedWidth / ratio

        let rotationAngle = rotation.followsRoll ? face.pose.roll : 0
        let horizontalScale: CGFloat
        if yawPerspective {
            horizontalScale = min(1, max(0.25, CGFloat(cos(face.pose.yaw))))
        } else {
            horizontalScale = 1
        }

        let offsetVector = FaceGeometry.faceOffset(dx: offset.dx,
                                                   dy: offset.dy,
                                                   roll: face.pose.roll,
                                                   eyeDistance: face.eyeDistance)
        let target = CGPoint(x: anchorPoint.x + offsetVector.dx,
                             y: anchorPoint.y + offsetVector.dy)

        // Pivot là điểm của ảnh đặt vào target. Ảnh mirror thì trục x của ảnh đảo.
        let pivotX = mirrored ? (1 - pivot.x) : pivot.x
        let localPivot = CGVector(dx: (pivotX - 0.5) * resolvedWidth,
                                  dy: (pivot.y - 0.5) * height)
        let rotatedPivot = FaceGeometry.rotate(localPivot, by: rotationAngle)
        let center = CGPoint(x: target.x - rotatedPivot.dx,
                             y: target.y - rotatedPivot.dy)

        return FilterTransform(center: center,
                               size: CGSize(width: resolvedWidth, height: height),
                               rotation: rotationAngle,
                               horizontalScale: horizontalScale,
                               mirrored: mirrored)
    }
}
