//
//  FaceCamera.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation
import simd

/// Camera pinhole dùng chung cho bộ khớp khối đầu và renderer 3D.
///
/// Quy ước: camera ở gốc, nhìn về **-Z**, x sang phải ảnh, y lên. Điểm 3D (mét)
/// chiếu về frame pixel space (gốc trên-trái, y xuống). Pixel vuông, tâm ảnh là
/// tâm frame. Vision không cho thông số camera nên mặc định góc nhìn ngang 60°.
public struct FaceCamera: Sendable, Equatable {

    /// Góc nhìn ngang (độ).
    public var horizontalFieldOfView: Float
    public var frameSize: CGSize

    public init(frameSize: CGSize, horizontalFieldOfView: Float = 60) {
        self.frameSize = frameSize
        self.horizontalFieldOfView = min(max(horizontalFieldOfView, 10), 170)
    }

    /// Tiêu cự (pixel).
    public var focalLength: Float {
        let width = Float(max(frameSize.width, 1))
        return width / (2 * tan(horizontalFieldOfView * .pi / 360))
    }

    /// Chiếu điểm camera space (mét, z âm ở trước camera) về frame pixel.
    public func project(_ point: SIMD3<Float>) -> CGPoint {
        let depth = max(-point.z, 0.0001)
        let f = focalLength
        return CGPoint(x: frameSize.width / 2 + CGFloat(f * point.x / depth),
                       y: frameSize.height / 2 - CGFloat(f * point.y / depth))
    }

    /// Điểm camera space nằm ở độ sâu `depth` (mét, dương) sau pixel `point`.
    public func unproject(_ point: CGPoint, depth: Float) -> SIMD3<Float> {
        let f = focalLength
        let x = Float(point.x - frameSize.width / 2) * depth / f
        let y = Float(frameSize.height / 2 - point.y) * depth / f
        return SIMD3<Float>(x, y, -depth)
    }

    /// Số pixel cho `meters` mét đặt vuông góc trục nhìn ở độ sâu `depth`.
    public func pixels(forMeters meters: Float, atDepth depth: Float) -> CGFloat {
        CGFloat(focalLength * meters / max(depth, 0.0001))
    }
}
