//
//  FilterContext.swift
//  FaceFilterCore
//

import CoreGraphics
import CoreMedia
import Foundation
import simd

/// Thông tin của frame hiện tại, kèm helper đặt filter theo anchor.
public struct FilterContext: Sendable {

    public let frameSize: CGSize
    public let timestamp: CMTime
    public let deltaTime: TimeInterval
    public let cameraPosition: CameraPosition?

    /// Mọi khuôn mặt đang hiển thị trong frame (đã làm mượt, đã có presence).
    public let faces: [FaceObservation]

    public init(frameSize: CGSize,
                timestamp: CMTime = .zero,
                deltaTime: TimeInterval = 0,
                cameraPosition: CameraPosition? = nil,
                faces: [FaceObservation] = []) {
        self.frameSize = frameSize
        self.timestamp = timestamp
        self.deltaTime = deltaTime
        self.cameraPosition = cameraPosition
        self.faces = faces
    }

    /// Tính transform cho một asset gắn vào anchor.
    ///
    /// - offset: đơn vị = khoảng cách hai mắt, theo trục của mặt (đã xoay theo
    ///   roll). **dx dương = sang phải ảnh, dy dương = lên trên đầu**. Package
    ///   tự đổi sang frame pixel space.
    public func placement(at anchor: FaceAnchor,
                          on face: FaceObservation,
                          width: FilterSize,
                          aspectRatio: CGFloat,
                          offset: CGVector = .zero,
                          rotation: FilterRotation = .followRoll,
                          yawPerspective: Bool = false) -> FilterTransform? {
        FilterPlacement.transform(on: face,
                                  anchor: anchor,
                                  width: width,
                                  aspectRatio: aspectRatio,
                                  offset: offset,
                                  rotation: rotation,
                                  yawPerspective: yawPerspective)
    }

    /// Transform 3D cho model gắn vào anchor (dùng với `.model`).
    ///
    /// Với Vision (không có độ sâu thật): độ sâu ước lượng từ khoảng cách hai mắt
    /// và giả định góc nhìn ngang 60°. Với ARKit, provider có thể tự tính chính
    /// xác hơn.
    ///
    /// - scale: đơn vị = khoảng cách hai mắt (model chuẩn hoá: hai mắt cách nhau
    ///   1 đơn vị).
    /// - offset: x/y theo đơn vị khoảng cách hai mắt, z theo mét.
    public func placement3D(at anchor: FaceAnchor,
                            on face: FaceObservation,
                            scale: CGFloat = 1,
                            offset: SIMD3<Float> = .zero) -> FilterTransform3D? {
        guard let anchorPoint = anchor.point(on: face) else { return nil }

        // Khoảng cách hai con ngươi trung bình của người lớn (mét).
        let interpupillaryDistance: Float = 0.063
        let horizontalFOV = 60.0 * Double.pi / 180.0
        let focalLength = frameSize.width / CGFloat(2 * tan(horizontalFOV / 2))
        let eyeDistance = max(face.eyeDistance, 1)
        let depth = focalLength * CGFloat(interpupillaryDistance) / eyeDistance

        let offsetVector = FaceGeometry.faceOffset(dx: CGFloat(offset.x),
                                                   dy: CGFloat(offset.y),
                                                   roll: face.pose.roll,
                                                   eyeDistance: eyeDistance)
        let point = CGPoint(x: anchorPoint.x + offsetVector.dx,
                            y: anchorPoint.y + offsetVector.dy)

        // Quy ước trục: x phải, y lên, z hướng về phía người xem.
        // roll dương (kim đồng hồ trên ảnh) = xoay quanh z theo chiều âm.
        let qRoll = simd_quatf(angle: Float(-face.pose.roll), axis: SIMD3<Float>(0, 0, 1))
        let qYaw = simd_quatf(angle: Float(face.pose.yaw), axis: SIMD3<Float>(0, 1, 0))
        let qPitch = simd_quatf(angle: Float(-face.pose.pitch), axis: SIMD3<Float>(1, 0, 0))

        return FilterTransform3D(anchorPoint: point,
                                 depth: Float(depth) + offset.z,
                                 orientation: qRoll * qYaw * qPitch,
                                 scale: interpupillaryDistance * Float(scale))
    }
}
