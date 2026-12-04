//
//  FaceGeometry.swift
//  FaceFilterCore
//
//  Toán dùng chung cho anchor, placement và fixture.
//  Quy ước: frame pixel space, gốc trên-trái, y xuống. "Face coordinates" có
//  x dương = phải ảnh, y dương = lên trên đầu, xoay theo roll của mặt.
//

import CoreGraphics
import Foundation

package enum FaceGeometry {

    /// Xoay một vector trong frame pixel space. `roll` dương = chiều kim đồng hồ
    /// trên ảnh (vì y hướng xuống).
    package static func rotate(_ vector: CGVector, by roll: Double) -> CGVector {
        let c = CGFloat(cos(roll))
        let s = CGFloat(sin(roll))
        return CGVector(dx: vector.dx * c - vector.dy * s,
                        dy: vector.dx * s + vector.dy * c)
    }

    /// Offset trong face coordinates (dx dương = phải, dy dương = lên) đổi sang
    /// vector trong frame pixel space, nhân với `eyeDistance`.
    package static func faceOffset(dx: CGFloat, dy: CGFloat, roll: Double, eyeDistance: CGFloat) -> CGVector {
        rotate(CGVector(dx: dx * eyeDistance, dy: -dy * eyeDistance), by: roll)
    }

    /// Điểm cách `origin` một offset trong face coordinates.
    package static func point(from origin: CGPoint,
                      dx: CGFloat,
                      dy: CGFloat,
                      roll: Double,
                      eyeDistance: CGFloat) -> CGPoint {
        let offset = faceOffset(dx: dx, dy: dy, roll: roll, eyeDistance: eyeDistance)
        return CGPoint(x: origin.x + offset.dx, y: origin.y + offset.dy)
    }

    /// Trục "lên" của mặt trong frame pixel space.
    package static func up(roll: Double) -> CGVector {
        rotate(CGVector(dx: 0, dy: -1), by: roll)
    }

    /// Trục "phải" của mặt (theo hướng của mặt, trước khi mirror).
    package static func right(roll: Double) -> CGVector {
        rotate(CGVector(dx: 1, dy: 0), by: roll)
    }

    /// Lấy đối xứng qua trục dọc của mặt (đường đi qua `center` theo trục "lên").
    package static func mirrored(_ point: CGPoint, acrossFaceAxisAt center: CGPoint, roll: Double) -> CGPoint {
        let relative = CGVector(dx: point.x - center.x, dy: point.y - center.y)
        let axis = right(roll: roll)
        // Phân rã theo trục phải/lên của mặt, đảo dấu thành phần "phải".
        let rightComponent = relative.dx * axis.dx + relative.dy * axis.dy
        let upAxis = up(roll: roll)
        let upComponent = relative.dx * upAxis.dx + relative.dy * upAxis.dy
        return CGPoint(x: center.x + axis.dx * -rightComponent + upAxis.dx * upComponent,
                       y: center.y + axis.dy * -rightComponent + upAxis.dy * upComponent)
    }

    package static func midpoint(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
        CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }

    package static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(b.x - a.x, b.y - a.y)
    }
}
