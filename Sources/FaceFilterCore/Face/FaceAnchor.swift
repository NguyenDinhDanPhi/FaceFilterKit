//
//  FaceAnchor.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation
import simd

/// Điểm gắn filter.
///
/// Anchor có tên dùng được trong config JSON (`Codable` ở tầng `StickerPlacement`),
/// còn `custom` chỉ dùng trong code vì chứa closure.
///
/// Anchor có tên đều có **điểm 3D trên khối đầu**: khi mặt có `head`, điểm
/// anchor là điểm 3D đó chiếu xuống ảnh (đúng cả khi quay đầu); không có
/// `head` thì tính từ landmark 2D như trước.
public struct FaceAnchor: Sendable {

    public let id: String

    private let resolver: @Sendable (FaceObservation) -> CGPoint?
    private let headResolver: (@Sendable (HeadModel) -> SIMD3<Float>)?

    public init(id: String, resolve: @escaping @Sendable (FaceObservation) -> CGPoint?) {
        self.id = id
        self.resolver = resolve
        self.headResolver = nil
    }

    /// Anchor có điểm 3D trên khối đầu (`local`, đơn vị IPD) và cách tính 2D
    /// khi không có khối đầu.
    public init(id: String,
                head local: @escaping @Sendable (HeadModel) -> SIMD3<Float>,
                resolve: @escaping @Sendable (FaceObservation) -> CGPoint?) {
        self.id = id
        self.resolver = resolve
        self.headResolver = local
    }

    /// Điểm của anchor trên khuôn mặt, trong frame pixel space.
    public func point(on face: FaceObservation) -> CGPoint? {
        if let head = face.head, let headResolver {
            return head.project(headResolver(head.model))
        }
        return resolver(face)
    }

    /// Điểm 3D của anchor trên khối đầu (IPD). `nil` với anchor chỉ có 2D.
    public func local(in model: HeadModel) -> SIMD3<Float>? {
        headResolver?(model)
    }

    // MARK: - Anchor chuẩn

    public static let eyesCenter = FaceAnchor(id: "eyesCenter",
                                              head: { _ in .zero },
                                              resolve: { FaceAnchor.eyesCenterPoint($0) })
    public static let noseTip = FaceAnchor(id: "noseTip",
                                           head: { $0.position(.noseTip) },
                                           resolve: { FaceAnchor.noseTipPoint($0) })
    /// Giữa đáy mũi và mép môi trên (như bản Streaming).
    public static let upperLip = FaceAnchor(id: "upperLip",
                                            head: { 0.25 * $0.position(.noseTip) + 0.75 * $0.position(.upperLip) },
                                            resolve: { FaceAnchor.upperLipPoint($0) })
    public static let mouthCenter = FaceAnchor(id: "mouthCenter",
                                               head: { ($0.position(.upperLip) + $0.position(.lowerLip)) / 2 },
                                               resolve: { FaceAnchor.mouthCenterPoint($0) })
    public static let chin = FaceAnchor(id: "chin",
                                        head: { $0.position(.chin) },
                                        resolve: { FaceAnchor.chinPoint($0) })
    /// Giữa trán, trên lông mày.
    public static let forehead = FaceAnchor(id: "forehead",
                                            head: { $0.position(.forehead) },
                                            resolve: { FaceAnchor.foreheadPoint($0) })
    /// Đỉnh đầu (lùi về sau trán), cho mũ, tai thỏ, vương miện.
    public static let headTop = FaceAnchor.head(id: "headTop") { $0.position(.headTop) }
    /// Tâm khối đầu.
    public static let headCenter = FaceAnchor.head(id: "headCenter") { $0.position(.headCenter) }
    /// Tai bên trái ảnh.
    public static let leftEar = FaceAnchor.head(id: "leftEar") { $0.position(.leftEar) }
    /// Tai bên phải ảnh.
    public static let rightEar = FaceAnchor.head(id: "rightEar") { $0.position(.rightEar) }

    /// Anchor là một điểm 3D cố định trên khối đầu (IPD, gốc giữa hai con
    /// ngươi, x phải ảnh, y lên, z hướng về camera).
    public static func head(id: String, _ local: SIMD3<Float>) -> FaceAnchor {
        FaceAnchor.head(id: id) { _ in local }
    }

    /// Anchor 3D trên khối đầu, tính từ khối đầu đã hiệu chỉnh theo người.
    /// Không có khối đầu thì ước lượng từ tâm hai mắt theo x, y.
    public static func head(id: String,
                            _ local: @escaping @Sendable (HeadModel) -> SIMD3<Float>) -> FaceAnchor {
        FaceAnchor(id: id, head: local) { face in
            guard face.boundingBox != .zero || !face.landmarks.isEmpty else { return nil }
            let point = local(.standard)
            return FaceGeometry.point(from: face.eyeMidpoint,
                                      dx: CGFloat(point.x),
                                      dy: CGFloat(point.y),
                                      roll: face.pose.roll,
                                      eyeDistance: face.faceScale)
        }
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
        let eyeDistance = face.faceScale
        let roll = face.pose.roll

        if let left = face.landmarks[.leftEyebrow], let right = face.landmarks[.rightEyebrow] {
            let brows = FaceGeometry.midpoint(left, right)
            return FaceGeometry.point(from: brows, dx: 0, dy: 0.3, roll: roll, eyeDistance: eyeDistance)
        }
        guard let eyes = eyesCenterPoint(face) else { return nil }
        return FaceGeometry.point(from: eyes, dx: 0, dy: 0.95, roll: roll, eyeDistance: eyeDistance)
    }
}
