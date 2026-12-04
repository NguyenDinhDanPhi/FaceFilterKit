//
//  FaceObservation.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation

/// Một khuôn mặt trong một frame, đã có `FaceID` và (sau khi làm mượt) `presence`.
public struct FaceObservation: Sendable, Identifiable, Equatable {

    public let id: FaceID

    /// Hộp bao trong frame pixel space.
    public let boundingBox: CGRect

    public let landmarks: FaceLandmarks
    public let pose: FacePose
    public let confidence: Float

    /// 0...1: mờ dần khi mặt mới xuất hiện hoặc vừa mất. Renderer nhân giá trị
    /// này với opacity của layer.
    public let presence: Float

    /// Thời gian mặt này đã được theo dõi (giây), cho filter có animation.
    public let trackedDuration: TimeInterval

    public init(id: FaceID,
                boundingBox: CGRect,
                landmarks: FaceLandmarks = .empty,
                pose: FacePose = .zero,
                confidence: Float = 1,
                presence: Float = 1,
                trackedDuration: TimeInterval = 0) {
        self.id = id
        self.boundingBox = boundingBox
        self.landmarks = landmarks
        self.pose = pose
        self.confidence = confidence
        self.presence = presence
        self.trackedDuration = trackedDuration
    }

    /// Khoảng cách hai con ngươi (pixel). Thước đo scale chính.
    ///
    /// Fallback: tâm hai mắt, rồi chiều rộng hộp bao. Luôn > 0 để phép chia an toàn.
    public var eyeDistance: CGFloat {
        if let left = landmarks[.leftPupil], let right = landmarks[.rightPupil] {
            return max(FaceGeometry.distance(left, right), 1)
        }
        if let left = landmarks[.leftEye], let right = landmarks[.rightEye] {
            return max(FaceGeometry.distance(left, right), 1)
        }
        return max(boundingBox.width / 2.8, 1)
    }

    public var faceSize: CGSize {
        boundingBox.size
    }

    /// Tâm hai mắt (hoặc tâm hộp bao nếu thiếu landmark).
    var eyeMidpoint: CGPoint {
        if let left = landmarks[.leftPupil], let right = landmarks[.rightPupil] {
            return FaceGeometry.midpoint(left, right)
        }
        if let left = landmarks[.leftEye], let right = landmarks[.rightEye] {
            return FaceGeometry.midpoint(left, right)
        }
        return CGPoint(x: boundingBox.midX, y: boundingBox.midY)
    }

    /// Bản sao với ID/presence/trackedDuration mới (các trường khác giữ nguyên).
    public func with(id: FaceID? = nil,
                     presence: Float? = nil,
                     trackedDuration: TimeInterval? = nil) -> FaceObservation {
        FaceObservation(id: id ?? self.id,
                        boundingBox: boundingBox,
                        landmarks: landmarks,
                        pose: pose,
                        confidence: confidence,
                        presence: presence ?? self.presence,
                        trackedDuration: trackedDuration ?? self.trackedDuration)
    }
}
