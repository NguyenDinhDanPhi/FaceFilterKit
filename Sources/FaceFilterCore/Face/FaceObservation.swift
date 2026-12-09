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

    /// Khối đầu 3D đã khớp (`HeadModelFitter`). `nil` khi thiếu landmark, khớp
    /// thất bại hoặc tắt head model; filter khi đó dùng đường 2D.
    public let head: HeadPose?

    public init(id: FaceID,
                boundingBox: CGRect,
                landmarks: FaceLandmarks = .empty,
                pose: FacePose = .zero,
                confidence: Float = 1,
                presence: Float = 1,
                trackedDuration: TimeInterval = 0,
                head: HeadPose? = nil) {
        self.id = id
        self.boundingBox = boundingBox
        self.landmarks = landmarks
        self.pose = pose
        self.confidence = confidence
        self.presence = presence
        self.trackedDuration = trackedDuration
        self.head = head
    }

    /// Khoảng cách hai con ngươi **đo trên ảnh** (pixel). Co lại khi quay đầu;
    /// dùng `faceScale` làm đơn vị kích thước.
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

    /// Đơn vị kích thước của filter (pixel cho 1 khoảng cách hai mắt).
    ///
    /// Có `head`: tính theo độ sâu thật của khối đầu nên **không co** khi quay
    /// đầu. Không có: bằng `eyeDistance`.
    public var faceScale: CGFloat {
        if let head {
            return max(head.pixelsPerUnit(), 1)
        }
        return eyeDistance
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
                        trackedDuration: trackedDuration ?? self.trackedDuration,
                        head: head)
    }

    /// Bản sao với pose và khối đầu mới.
    public func with(pose: FacePose, head: HeadPose?) -> FaceObservation {
        FaceObservation(id: id,
                        boundingBox: boundingBox,
                        landmarks: landmarks,
                        pose: pose,
                        confidence: confidence,
                        presence: presence,
                        trackedDuration: trackedDuration,
                        head: head)
    }
}
