//
//  FaceAnchor.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation

/// Điểm gắn filter.
///
/// Anchor có tên dùng được trong config JSON (`Codable` ở tầng `StickerPlacement`),
/// còn `custom` chỉ dùng trong code vì chứa closure.
public struct FaceAnchor: Sendable {

    public let id: String

    private let resolver: @Sendable (FaceObservation) -> CGPoint?

    public init(id: String, resolve: @escaping @Sendable (FaceObservation) -> CGPoint?) {
        self.id = id
        self.resolver = resolve
    }

    /// Điểm của anchor trên khuôn mặt, trong frame pixel space.
    public func point(on face: FaceObservation) -> CGPoint? {
        resolver(face)
    }

    // MARK: - Anchor chuẩn

    public static let eyesCenter = FaceAnchor(id: "eyesCenter") { face in
        FaceAnchor.eyesCenterPoint(face)
    }
    public static let noseTip = FaceAnchor(id: "noseTip") { face in
        FaceAnchor.noseTipPoint(face)
    }
    /// Giữa đáy mũi và mép môi trên (như bản Streaming).
    public static let upperLip = FaceAnchor(id: "upperLip") { face in
        FaceAnchor.upperLipPoint(face)
    }
    public static let mouthCenter = FaceAnchor(id: "mouthCenter") { face in
        FaceAnchor.mouthCenterPoint(face)
    }
    public static let chin = FaceAnchor(id: "chin") { face in
        FaceAnchor.chinPoint(face)
    }
    /// Ước lượng từ lông mày + mắt.
    public static let forehead = FaceAnchor(id: "forehead") { face in
        FaceAnchor.foreheadPoint(face)
    }

    /// Anchor tự định nghĩa trong code.
    public static func custom(id: String,
                              _ resolve: @escaping @Sendable (FaceObservation) -> CGPoint?) -> FaceAnchor {
        FaceAnchor(id: id, resolve: resolve)
    }

    /// Anchor tại một landmark có tên.
    public static func landmark(_ landmark: FaceLandmark) -> FaceAnchor {
        let id = "landmark.\(landmark.rawValue)"
        return FaceAnchor(id: id) { face in face.landmarks[landmark] }
    }

    // MARK: - Resolver

    private static func eyesCenterPoint(_ face: FaceObservation) -> CGPoint? {
        if let left = face.landmarks[.leftPupil], let right = face.landmarks[.rightPupil] {
            return FaceGeometry.midpoint(left, right)
        }
        if let left = face.landmarks[.leftEye], let right = face.landmarks[.rightEye] {
            return FaceGeometry.midpoint(left, right)
        }
        if face.boundingBox != .zero {
            return CGPoint(x: face.boundingBox.midX, y: face.boundingBox.midY)
        }
        return nil
    }

    private static func noseTipPoint(_ face: FaceObservation) -> CGPoint? {
        face.landmarks[.noseTip]
    }

    private static func upperLipPoint(_ face: FaceObservation) -> CGPoint? {
        if let base = face.landmarks[.noseBase], let lip = face.landmarks[.upperLip] {
            return FaceGeometry.midpoint(base, lip)
        }
        return face.landmarks[.upperLip]
            ?? face.landmarks[.mouthCenter]
            ?? face.landmarks[.noseBase]
    }

    private static func mouthCenterPoint(_ face: FaceObservation) -> CGPoint? {
        if let center = face.landmarks[.mouthCenter] {
            return center
        }
        if let upper = face.landmarks[.upperLip], let lower = face.landmarks[.lowerLip] {
            return FaceGeometry.midpoint(upper, lower)
        }
        return face.landmarks[.upperLip]
    }

    private static func chinPoint(_ face: FaceObservation) -> CGPoint? {
        if let chin = face.landmarks[.chin] {
            return chin
        }
        guard face.boundingBox != .zero else { return nil }
        return CGPoint(x: face.boundingBox.midX, y: face.boundingBox.maxY - face.boundingBox.height * 0.05)
    }

    private static func foreheadPoint(_ face: FaceObservation) -> CGPoint? {
        let eyeDistance = face.eyeDistance
        let roll = face.pose.roll

        if let left = face.landmarks[.leftEyebrow], let right = face.landmarks[.rightEyebrow] {
            let brows = FaceGeometry.midpoint(left, right)
            return FaceGeometry.point(from: brows, dx: 0, dy: 0.3, roll: roll, eyeDistance: eyeDistance)
        }
        guard let eyes = eyesCenterPoint(face) else { return nil }
        return FaceGeometry.point(from: eyes, dx: 0, dy: 0.95, roll: roll, eyeDistance: eyeDistance)
    }
}
