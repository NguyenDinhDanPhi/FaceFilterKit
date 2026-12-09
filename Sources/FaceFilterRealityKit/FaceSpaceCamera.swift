//
//  FaceSpaceCamera.swift
//  FaceFilterRealityKit
//

import CoreGraphics
import Foundation
import simd

/// Chuyển frame pixel space sang không gian camera 3D.
///
/// Camera đặt tại gốc, nhìn theo trục -Z, FOV ngang mặc định 60° (khớp
/// `FilterContext.placement3D`). Một điểm ở độ sâu `depth` mét được chiếu từ
/// toạ độ pixel của frame.
public struct FaceSpaceCamera: Sendable, Equatable {

    public var horizontalFieldOfView: Float

    public init(horizontalFieldOfView: Float = 60) {
        self.horizontalFieldOfView = min(max(horizontalFieldOfView, 10), 170)
    }

    public func verticalFieldOfView(frameSize: CGSize) -> Float {
        guard frameSize.width > 0 else { return horizontalFieldOfView }
        let aspect = Float(frameSize.height / frameSize.width)
        let halfHorizontal = horizontalFieldOfView * .pi / 360
        return 2 * atan(tan(halfHorizontal) * aspect)
    }

    /// Toạ độ thế giới của một anchor trong frame (gốc trên-trái, y xuống).
    public func worldPoint(anchorPoint: CGPoint,
                           depth: Float,
                           frameSize: CGSize) -> SIMD3<Float> {
        guard frameSize.width > 0, frameSize.height > 0, depth.isFinite else {
            return SIMD3<Float>(0, 0, -max(depth, 0.01))
        }
        let clampedDepth = max(depth, 0.01)
        let normalizedX = Float(anchorPoint.x / frameSize.width) * 2 - 1
        let normalizedY = 1 - Float(anchorPoint.y / frameSize.height) * 2

        let tanHalfHorizontal = tan(horizontalFieldOfView * .pi / 360)
        let tanHalfVertical = tanHalfHorizontal * Float(frameSize.height / frameSize.width)
        return SIMD3<Float>(normalizedX * clampedDepth * tanHalfHorizontal,
                            normalizedY * clampedDepth * tanHalfVertical,
                            -clampedDepth)
    }

    /// Ma trận model: xoay → scale → dời tới anchor 3D.
    public func transform(anchorPoint: CGPoint,
                          depth: Float,
                          orientation: simd_quatf,
                          scale: Float,
                          frameSize: CGSize) -> simd_float4x4 {
        let translation = worldPoint(anchorPoint: anchorPoint,
                                     depth: depth,
                                     frameSize: frameSize)
        let rotation = simd_float3x3(orientation)
        let uniform = max(scale, 0.0001)
        let c0 = SIMD4<Float>(rotation.columns.0 * uniform, 0)
        let c1 = SIMD4<Float>(rotation.columns.1 * uniform, 0)
        let c2 = SIMD4<Float>(rotation.columns.2 * uniform, 0)
        let c3 = SIMD4<Float>(translation, 1)
        return simd_float4x4(columns: (c0, c1, c2, c3))
    }
}
