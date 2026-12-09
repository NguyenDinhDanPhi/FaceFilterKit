//
//  HeadPose.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation
import simd

/// Vị trí và hướng 3D của khối đầu trong camera space, sau khi khớp với
/// landmark (`HeadModelFitter`).
///
/// Gốc khối đầu là giữa hai con ngươi. Mọi filter (2D và 3D) gắn vào khối đầu
/// này, nên khi quay đầu kích thước, offset và hướng đều nhất quán.
public struct HeadPose: Sendable, Equatable {

    /// Hướng: model space (IPD, +z hướng về camera khi nhìn thẳng) → camera space.
    public var rotation: simd_quatf
    /// Vị trí gốc khối đầu trong camera space (mét, z âm ở trước camera).
    public var translation: SIMD3<Float>
    public var camera: FaceCamera
    /// Khối đầu đã hiệu chỉnh theo người.
    public var model: HeadModel
    /// Sai số chiếu lại trung bình (đơn vị IPD) của các điểm nhìn thấy.
    public var fitError: Float

    public init(rotation: simd_quatf,
                translation: SIMD3<Float>,
                camera: FaceCamera,
                model: HeadModel = .standard,
                fitError: Float = 0) {
        self.rotation = simd_normalize(rotation)
        self.translation = translation
        self.camera = camera
        self.model = model
        self.fitError = fitError
    }

    /// Điểm model space (IPD) → camera space (mét).
    public func world(_ local: SIMD3<Float>) -> SIMD3<Float> {
        translation + rotation.act(local * HeadModel.metersPerUnit)
    }

    /// Điểm model space (IPD) → frame pixel.
    public func project(_ local: SIMD3<Float>) -> CGPoint {
        camera.project(world(local))
    }

    public func project(_ point: HeadModel.Point) -> CGPoint {
        project(model.position(point))
    }

    /// Độ sâu (mét, dương) của một điểm model space.
    public func depth(at local: SIMD3<Float>) -> Float {
        -world(local).z
    }

    /// Số pixel cho 1 IPD tại độ sâu của `local` (không co theo yaw).
    public func pixelsPerUnit(at local: SIMD3<Float> = .zero) -> CGFloat {
        camera.pixels(forMeters: HeadModel.metersPerUnit, atDepth: depth(at: local))
    }

    /// Góc roll/yaw/pitch theo quy ước của `FacePose`.
    public var eulerAngles: FacePose {
        HeadPose.angles(of: rotation)
    }

    /// Quaternion từ góc theo quy ước `FacePose`: Rz(-roll)·Ry(yaw)·Rx(-pitch).
    public static func rotation(from pose: FacePose) -> simd_quatf {
        let qRoll = simd_quatf(angle: Float(-pose.roll), axis: SIMD3<Float>(0, 0, 1))
        let qYaw = simd_quatf(angle: Float(pose.yaw), axis: SIMD3<Float>(0, 1, 0))
        let qPitch = simd_quatf(angle: Float(-pose.pitch), axis: SIMD3<Float>(1, 0, 0))
        return simd_normalize(qRoll * qYaw * qPitch)
    }

    /// Ngược của `rotation(from:)`.
    public static func angles(of rotation: simd_quatf) -> FacePose {
        let m = simd_float3x3(simd_normalize(rotation))
        // R = Rz(γ)·Ry(β)·Rx(α); m.columns.j[i] = R(i, j).
        let r20 = m.columns.0.z
        let r21 = m.columns.1.z
        let r22 = m.columns.2.z
        let r10 = m.columns.0.y
        let r00 = m.columns.0.x
        let beta = asin(min(max(-r20, -1), 1))
        let alpha = atan2(r21, r22)
        let gamma = atan2(r10, r00)
        return FacePose(roll: Double(-gamma), yaw: Double(beta), pitch: Double(-alpha))
    }
}
