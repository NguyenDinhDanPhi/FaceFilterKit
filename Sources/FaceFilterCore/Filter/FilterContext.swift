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
                          yawPerspective: Bool = false,
                          pivot: UnitPoint2D = .center) -> FilterTransform? {
        FilterPlacement.transform(on: face,
                                  anchor: anchor,
                                  width: width,
                                  aspectRatio: aspectRatio,
                                  offset: offset,
                                  rotation: rotation,
                                  yawPerspective: yawPerspective,
                                  pivot: pivot)
    }

    /// Transform 3D cho model gắn vào anchor (dùng với `.model`).
    ///
    /// Mặt có khối đầu (`face.head`) và anchor có điểm 3D: model gắn cứng vào
    /// khối đầu (vị trí, độ sâu, hướng đều từ khối đầu đã khớp), nên không co
    /// hay trôi khi quay đầu. Không có khối đầu: độ sâu ước lượng từ khoảng
    /// cách hai mắt và giả định góc nhìn ngang 60°.
    ///
    /// - scale: đơn vị = khoảng cách hai mắt (model chuẩn hoá: hai mắt cách nhau
    ///   1 đơn vị).
    /// - offset: x/y theo đơn vị khoảng cách hai mắt, z theo mét (dương = lùi
    ///   vào trong đầu, ra xa camera).
    public func placement3D(at anchor: FaceAnchor,
                            on face: FaceObservation,
                            scale: CGFloat = 1,
                            offset: SIMD3<Float> = .zero) -> FilterTransform3D? {
        if let head = face.head, let local = anchor.local(in: head.model) {
            let point = local + SIMD3<Float>(offset.x, offset.y, 0)
            let world = head.world(point) + head.rotation.act(SIMD3<Float>(0, 0, -offset.z))
            return FilterTransform3D(anchorPoint: head.camera.project(world),
                                     depth: -world.z,
                                     orientation: head.rotation,
                                     scale: HeadModel.metersPerUnit * Float(scale),
                                     head: head)
        }
        guard let anchorPoint = anchor.point(on: face) else { return nil }

        // Khoảng cách hai con ngươi trung bình của người lớn (mét).
        let interpupillaryDistance: Float = 0.063
        let horizontalFOV = 60.0 * Double.pi / 180.0
        let focalLength = frameSize.width / CGFloat(2 * tan(horizontalFOV / 2))
        let eyeDistance = max(face.faceScale, 1)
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
