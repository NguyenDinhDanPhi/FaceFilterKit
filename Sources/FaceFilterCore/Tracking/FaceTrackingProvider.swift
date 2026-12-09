//
//  FaceTrackingProvider.swift
//  FaceFilterCore
//

import CoreGraphics
import CoreMedia
import Foundation

/// Khả năng của một tracking backend.
public struct FaceTrackingCapabilities: Sendable, Equatable {

    public var maximumFaces: Int
    public var supportedCameraPositions: Set<CameraPosition>
    /// Provider có cung cấp biểu cảm (blendshape) không. Vision: không.
    public var providesExpressions: Bool
    /// Provider cần một frame source cụ thể hay nhận frame từ bất kỳ source nào
    /// (Vision). `nil` = không ràng buộc.
    public var requiredFrameSource: ObjectIdentifier?

    public init(maximumFaces: Int = 1,
                supportedCameraPositions: Set<CameraPosition> = [.front, .back],
                providesExpressions: Bool = false,
                requiredFrameSource: ObjectIdentifier? = nil) {
        self.maximumFaces = maximumFaces
        self.supportedCameraPositions = supportedCameraPositions
        self.providesExpressions = providesExpressions
        self.requiredFrameSource = requiredFrameSource
    }
}

/// Kết quả detect của một frame (chưa làm mượt, chưa có `FaceID` ổn định).
public struct FaceTrackingResult: Sendable, Equatable {

    /// Thời điểm của frame đã được detect.
    public let timestamp: CMTime
    public let frameSize: CGSize
    public let faces: [FaceObservation]

    public init(timestamp: CMTime, frameSize: CGSize, faces: [FaceObservation]) {
        self.timestamp = timestamp
        self.frameSize = frameSize
        self.faces = faces
    }
}

/// Backend nhận diện mặt: Vision (mặc định), hoặc adapter của caller (MediaPipe…).
///
/// Pipeline **không chờ** provider: gửi frame rồi đọc kết quả mới nhất.
public protocol FaceTrackingProvider: AnyObject, Sendable {

    var capabilities: FaceTrackingCapabilities { get }

    /// Không chặn. Provider tự quyết detect frame này hay bỏ (đang bận, chưa tới lượt).
    func submit(_ frame: VideoFrame)

    /// Kết quả mới nhất, có thể của một frame cũ hơn frame hiện tại.
    func latestResult() -> FaceTrackingResult?

    /// Đổi camera hoặc đổi orientation → bỏ kết quả cũ.
    func reset()

    /// Detect một lần trên ảnh tĩnh. Mặc định ném `.unsupported`.
    func detect(in image: CGImage) async throws -> [FaceObservation]
}

extension FaceTrackingProvider {

    public func detect(in image: CGImage) async throws -> [FaceObservation] {
        throw FaceFilterError(.unsupported,
                              "Provider \(type(of: self)) không hỗ trợ detect trên ảnh tĩnh")
    }
}
