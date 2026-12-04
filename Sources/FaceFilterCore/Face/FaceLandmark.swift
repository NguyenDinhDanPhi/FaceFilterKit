//
//  FaceLandmark.swift
//  FaceFilterCore
//

import Foundation

/// Tên landmark.
///
/// Struct mở (không phải enum) để provider thêm điểm riêng — ví dụ MediaPipe có
/// 468 điểm — mà không làm vỡ `switch` của caller.
public struct FaceLandmark: Hashable, Sendable, Codable, RawRepresentable,
                           ExpressibleByStringLiteral, CustomStringConvertible {

    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Cách viết ngắn: `FaceLandmark("leftPupil")`.
    public init(_ rawValue: String) {
        self.init(rawValue: rawValue)
    }

    public init(stringLiteral value: String) {
        self.init(rawValue: value)
    }

    public var description: String { rawValue }

    // MARK: - Điểm chuẩn

    public static let leftEye = FaceLandmark("leftEye")
    public static let rightEye = FaceLandmark("rightEye")
    public static let leftPupil = FaceLandmark("leftPupil")
    public static let rightPupil = FaceLandmark("rightPupil")
    public static let noseTip = FaceLandmark("noseTip")
    public static let noseBase = FaceLandmark("noseBase")
    public static let upperLip = FaceLandmark("upperLip")
    public static let lowerLip = FaceLandmark("lowerLip")
    public static let mouthCenter = FaceLandmark("mouthCenter")
    public static let mouthLeft = FaceLandmark("mouthLeft")
    public static let mouthRight = FaceLandmark("mouthRight")
    public static let chin = FaceLandmark("chin")
    public static let leftEyebrow = FaceLandmark("leftEyebrow")
    public static let rightEyebrow = FaceLandmark("rightEyebrow")

    // MARK: - Vùng landmark

    public static let leftEyeContour = FaceLandmark("leftEyeContour")
    public static let rightEyeContour = FaceLandmark("rightEyeContour")
    public static let leftEyebrowContour = FaceLandmark("leftEyebrowContour")
    public static let rightEyebrowContour = FaceLandmark("rightEyebrowContour")
    public static let noseContour = FaceLandmark("noseContour")
    public static let noseCrest = FaceLandmark("noseCrest")
    public static let outerLips = FaceLandmark("outerLips")
    public static let innerLips = FaceLandmark("innerLips")
    public static let faceContour = FaceLandmark("faceContour")
    public static let medianLine = FaceLandmark("medianLine")

    public init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
