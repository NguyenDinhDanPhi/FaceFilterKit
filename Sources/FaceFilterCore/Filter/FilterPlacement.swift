//
//  FilterPlacement.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation
import simd

/// Toán đặt một layer 2D lên khuôn mặt.
///
/// Offset tính theo **face coordinates** (x dương = phải, y dương = lên), đơn vị
/// khoảng cách hai mắt. Chỉ chỗ này đổi dấu `dy`; caller luôn nghĩ "dy dương = lên".
///
/// Mặt có khối đầu (`FaceObservation.head`) và anchor có điểm 3D: offset cộng
/// trên mặt phẳng của khối đầu rồi chiếu xuống ảnh, kích thước theo độ sâu của
/// anchor, hướng "lên" theo trục đầu. Nhờ vậy filter không co, không trôi khi
/// quay đầu. Không có khối đầu thì dùng toán 2D (xoay theo roll).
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
        if let head = face.head, let local = anchor.local(in: head.model) {
            return transform(on: face,
                             head: head,
                             local: local,
                             width: width,
                             aspectRatio: aspectRatio,
                             offset: offset,
                             rotation: rotation,
                             yawPerspective: yawPerspective,
                             pivot: pivot)
        }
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

        let rotationAngle: Double
        if rotation.followsRoll {
            rotationAngle = face.head.map { headRoll($0, at: .zero, fallback: face.pose.roll) } ?? face.pose.roll
        } else {
            rotationAngle = 0
        }
        let horizontalScale: CGFloat
        if yawPerspective {
            horizontalScale = min(1, max(0.25, CGFloat(cos(face.pose.yaw))))
        } else {
            horizontalScale = 1
        }

        let offsetVector = FaceGeometry.faceOffset(dx: offset.dx,
                                                   dy: offset.dy,
                                                   roll: rotationAngle,
                                                   eyeDistance: face.faceScale)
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

    /// Đặt layer trên khối đầu: anchor là điểm 3D `local` (IPD).
    ///
    /// - Không `yawPerspective`: ảnh luôn quay về camera (billboard) tại điểm
    ///   anchor đã chiếu, kích thước theo độ sâu của anchor.
    /// - Có `yawPerspective`: ảnh nằm trên mặt phẳng của đầu tại anchor, chiếu
    ///   4 góc ra `corners` (perspective thật theo yaw và pitch).
    public static func transform(on face: FaceObservation,
                                 head: HeadPose,
                                 local: SIMD3<Float>,
                                 width: FilterSize,
                                 aspectRatio: CGFloat,
                                 offset: CGVector = .zero,
                                 rotation: FilterRotation = .followRoll,
                                 yawPerspective: Bool = false,
                                 pivot: UnitPoint2D = .center,
                                 mirrored: Bool = false) -> FilterTransform {
        let anchor = local + SIMD3<Float>(Float(offset.dx), Float(offset.dy), 0)
        let target = head.project(anchor)
        let unit = max(head.pixelsPerUnit(at: anchor), 0.5)
        let resolvedWidth = max(width.resolved(for: face, unit: unit), 0.5)
        let ratio = (aspectRatio.isFinite && aspectRatio > 0) ? aspectRatio : 1
        let height = resolvedWidth / ratio
        let rotationAngle = rotation.followsRoll ? headRoll(head, at: anchor, fallback: face.pose.roll) : 0
        let pivotX = mirrored ? (1 - pivot.x) : pivot.x

        guard yawPerspective else {
            let localPivot = CGVector(dx: (pivotX - 0.5) * resolvedWidth,
                                      dy: (pivot.y - 0.5) * height)
            let rotatedPivot = FaceGeometry.rotate(localPivot, by: rotationAngle)
            return FilterTransform(center: CGPoint(x: target.x - rotatedPivot.dx,
                                                   y: target.y - rotatedPivot.dy),
                                   size: CGSize(width: resolvedWidth, height: height),
                                   rotation: rotationAngle,
                                   horizontalScale: 1,
                                   mirrored: mirrored)
        }

        // Ảnh nằm trên mặt phẳng x–y của đầu tại anchor.
        let widthUnits = Float(resolvedWidth / unit)
        let heightUnits = Float(height / unit)
        func plane(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
            let px = mirrored ? 1 - u : u
            let x = Float(px - pivotX) * widthUnits
            let y = -Float(v - pivot.y) * heightUnits
            return head.project(anchor + SIMD3<Float>(x, y, 0))
        }
        let corners = [plane(0, 0), plane(1, 0), plane(1, 1), plane(0, 1)]
        let center = CGPoint(x: corners.map(\.x).reduce(0, +) / 4,
                             y: corners.map(\.y).reduce(0, +) / 4)
        let across = head.project(anchor + SIMD3<Float>(0.25, 0, 0))
        let horizontalScale = min(max(FaceGeometry.distance(across, target) / (unit * 0.25), 0), 1)
        return FilterTransform(center: center,
                               size: CGSize(width: resolvedWidth, height: height),
                               rotation: rotationAngle,
                               horizontalScale: horizontalScale,
                               mirrored: mirrored,
                               corners: corners)
    }

    /// Góc nghiêng trên ảnh của trục "lên" của đầu tại `local` (radian, dương
    /// = chiều kim đồng hồ). Đúng cả khi quay ngang, khác roll tính từ hai mắt.
    static func headRoll(_ head: HeadPose, at local: SIMD3<Float>, fallback: Double) -> Double {
        let base = head.project(local)
        let up = head.project(local + SIMD3<Float>(0, 0.5, 0))
        let dx = Double(up.x - base.x)
        let dy = Double(up.y - base.y)
        guard dx * dx + dy * dy > 1e-6 else { return fallback }
        return atan2(dx, -dy)
    }
}
