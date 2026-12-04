//
//  MockFaceTrackingProvider.swift
//  FaceFilterTesting
//

import CoreGraphics
import CoreMedia
import Foundation
import FaceFilterCore

/// Provider giả để test pipeline và filter mà không cần Vision/camera.
public final class MockFaceTrackingProvider: FaceTrackingProvider, @unchecked Sendable {

    private struct State {
        var result: FaceTrackingResult?
        var submitCount = 0
        var resetCount = 0
        var submittedTimestamps: [CMTime] = []
        var detectHandler: (@Sendable (CGImage) async throws -> [FaceObservation])?
    }

    public let capabilities: FaceTrackingCapabilities
    private let state = LockedState(State())

    public init(result: FaceTrackingResult? = nil,
                capabilities: FaceTrackingCapabilities = .init(),
                detectHandler: (@Sendable (CGImage) async throws -> [FaceObservation])? = nil) {
        self.capabilities = capabilities
        state.withLock {
            $0.result = result
            $0.detectHandler = detectHandler
        }
    }

    // MARK: - FaceTrackingProvider

    public func submit(_ frame: VideoFrame) {
        state.withLock { state in
            state.submitCount += 1
            state.submittedTimestamps.append(frame.timestamp)
            if state.submittedTimestamps.count > 120 {
                state.submittedTimestamps.removeFirst(state.submittedTimestamps.count - 120)
            }
        }
    }

    public func latestResult() -> FaceTrackingResult? {
        state.withLock { $0.result }
    }

    public func reset() {
        state.withLock { state in
            state.resetCount += 1
            state.result = nil
            state.submittedTimestamps.removeAll()
        }
    }

    public func detect(in image: CGImage) async throws -> [FaceObservation] {
        let handler = state.withLock { $0.detectHandler }
        guard let handler else {
            throw FaceFilterError(.unsupported, "MockFaceTrackingProvider chưa đặt detectHandler")
        }
        return try await handler(image)
    }

    // MARK: - Test helpers

    /// Kết quả mới mà `latestResult()` trả về.
    public func setResult(_ result: FaceTrackingResult?) {
        state.withLock { $0.result = result }
    }

    /// Kết quả từ danh sách mặt, với frame size/timestamp cho trước.
    public func setFaces(_ faces: [FaceObservation],
                         frameSize: CGSize,
                         timestamp: CMTime = .zero) {
        setResult(FaceTrackingResult(timestamp: timestamp, frameSize: frameSize, faces: faces))
    }

    public var submitCount: Int {
        state.withLock { $0.submitCount }
    }

    public var resetCount: Int {
        state.withLock { $0.resetCount }
    }

    public var submittedTimestamps: [CMTime] {
        state.withLock { $0.submittedTimestamps }
    }
}
