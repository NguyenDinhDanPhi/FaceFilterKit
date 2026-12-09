//
//  FacePoseEstimator3D.swift
//  FaceFilterRealityKit
//

import CoreGraphics
import Foundation
import simd
import FaceFilterCore

/// Ước lượng vị trí 3D của filter từ landmark Vision.
///
/// Vision chỉ cho landmark 2D và roll/yaw/pitch; độ sâu suy từ khoảng cách hai
/// mắt, giả định khoảng cách đồng tử trung bình 63 mm. Với ARKit, caller có thể
/// dùng transform 6DoF thật thay cho estimator này.
public struct FacePoseEstimator3D: Sendable {

    public var camera: FaceSpaceCamera

    public init(camera: FaceSpaceCamera = .init()) {
        self.camera = camera
    }

    /// Độ sâu ước lượng (mét) từ eye distance (pixel) và chiều rộng frame.
    public func depth(for face: FaceObservation, frameSize: CGSize) -> Float {
        guard frameSize.width > 0 else { return 0 }
        let focalLength = Float(frameSize.width) / (2 * tan(camera.horizontalFieldOfView * .pi / 360))
        return focalLength * 0.063 / Float(max(face.eyeDistance, 1))
    }

    /// Transform 3D cho model gắn vào anchor (đơn vị model = eye distance).
    public func transform3D(for face: FaceObservation,
                            anchor: FaceAnchor,
                            context: FilterContext,
                            scale: CGFloat = 1,
                            offset: SIMD3<Float> = .zero) -> FilterTransform3D? {
        guard let anchorPoint = anchor.point(on: face) else { return nil }
        let estimatedDepth = depth(for: face, frameSize: context.frameSize) + offset.z
        let offsetVector = FaceGeometry.faceOffset(dx: CGFloat(offset.x),
                                                   dy: CGFloat(offset.y),
                                                   roll: face.pose.roll,
                                                   eyeDistance: max(face.eyeDistance, 1))
        let point = CGPoint(x: anchorPoint.x + offsetVector.dx,
                            y: anchorPoint.y + offsetVector.dy)

        let qRoll = simd_quatf(angle: Float(-face.pose.roll), axis: SIMD3<Float>(0, 0, 1))
        let qYaw = simd_quatf(angle: Float(face.pose.yaw), axis: SIMD3<Float>(0, 1, 0))
        let qPitch = simd_quatf(angle: Float(-face.pose.pitch), axis: SIMD3<Float>(1, 0, 0))
        return FilterTransform3D(anchorPoint: point,
                                 depth: estimatedDepth,
                                 orientation: qRoll * qYaw * qPitch,
                                 scale: 0.063 * Float(scale))
    }
}
