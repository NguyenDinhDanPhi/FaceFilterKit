//
//  VisionFaceTrackingProvider.swift
//  FaceFilterTracking
//

import CoreGraphics
import CoreMedia
import Foundation
import Vision
import FaceFilterCore

/// Tracking khuôn mặt bằng Vision (không cần ARKit).
///
/// `submit(_:)` không chặn: Vision chạy trên queue riêng, pipeline đọc
/// `latestResult()` và chấp nhận kết quả trễ 1–2 frame. Mỗi lần chỉ giữ một
/// frame đang detect; frame tới trong lúc bận bị bỏ.
public final class VisionFaceTrackingProvider: FaceTrackingProvider, @unchecked Sendable {

    public struct Configuration: Sendable, Equatable {

        public var maximumFaces: Int
        /// Detect mỗi N frame. 1 = mọi frame.
        public var framesPerDetection: Int
        /// Dùng bounding box lần trước làm `inputFaceObservations` để Vision bám mặt tốt hơn.
        public var usesPreviousObservations: Bool
        /// Vùng quan tâm (0...1, gốc dưới-trái như Vision).
        public var regionOfInterest: CGRect?
        /// Revision của `VNDetectFaceLandmarksRequest`.
        public var revision: Int

        public init(maximumFaces: Int = 1,
                    framesPerDetection: Int = 2,
                    usesPreviousObservations: Bool = true,
                    regionOfInterest: CGRect? = nil,
                    revision: Int = VNDetectFaceLandmarksRequestRevision3) {
            self.maximumFaces = max(maximumFaces, 1)
            self.framesPerDetection = max(framesPerDetection, 1)
            self.usesPreviousObservations = usesPreviousObservations
            self.regionOfInterest = regionOfInterest
            self.revision = max(revision, 1)
        }
    }

    private struct State {
        var generation: UInt64 = 0
        var result: FaceTrackingResult?
        var previousObservations: [VNFaceObservation] = []
    }

    public let configuration: Configuration

    public var capabilities: FaceTrackingCapabilities {
        FaceTrackingCapabilities(maximumFaces: configuration.maximumFaces,
                                 supportedCameraPositions: [.front, .back],
                                 providesExpressions: false,
                                 requiredFrameSource: nil)
    }

    private let scheduler: DetectionScheduler
    private let trackingQueue = DispatchQueue(label: "com.facefilterkit.vision.tracking",
                                              qos: .userInitiated)
    private static let detectQueue = DispatchQueue(label: "com.facefilterkit.vision.detect",
                                                   qos: .userInitiated)
    private let state = LockedState(State())

    public init(configuration: Configuration = .init()) {
        self.configuration = configuration
        self.scheduler = DetectionScheduler(
            configuration: .init(framesPerDetection: configuration.framesPerDetection)
        )
    }

    // MARK: - FaceTrackingProvider

    public func submit(_ frame: VideoFrame) {
        guard case let .detect(generation) = scheduler.nextAction() else {
            return
        }
        trackingQueue.async { [weak self] in
            self?.detectLiveFrame(frame, generation: generation)
        }
    }

    public func latestResult() -> FaceTrackingResult? {
        state.withLock { $0.result }
    }

    public func reset() {
        scheduler.reset()
        state.withLock { state in
            state.generation &+= 1
            state.result = nil
            state.previousObservations.removeAll()
        }
    }

    public func detect(in image: CGImage) async throws -> [FaceFilterCore.FaceObservation] {
        try await withCheckedThrowingContinuation { continuation in
            Self.detectQueue.async {
                do {
                    let request = self.makeRequest(previous: [])
                    let handler = VNImageRequestHandler(cgImage: image,
                                                        orientation: .up,
                                                        options: [:])
                    try handler.perform([request])

                    let results = self.limitedResults(from: request)
                    let frameSize = CGSize(width: image.width, height: image.height)
                    let faces = VisionLandmarkMapper.observations(from: results,
                                                                  frameSize: frameSize)
                    continuation.resume(returning: faces)
                } catch {
                    continuation.resume(throwing: FaceFilterError(
                        .trackingFailed,
                        "Vision detect ảnh tĩnh lỗi: \(error.localizedDescription)"
                    ))
                }
            }
        }
    }

    // MARK: - Private

    private func detectLiveFrame(_ frame: VideoFrame, generation: UInt64) {
        defer { scheduler.finish(generation: generation) }

        let previous = configuration.usesPreviousObservations
            ? state.withLock { $0.previousObservations }
            : []

        do {
            let request = makeRequest(previous: previous)
            let handler = VNImageRequestHandler(cvPixelBuffer: frame.pixelBuffer,
                                                orientation: frame.orientation,
                                                options: [:])
            try handler.perform([request])

            let results = limitedResults(from: request)
            let faces = VisionLandmarkMapper.observations(from: results,
                                                          frameSize: frame.size)

            state.withLock { state in
                guard state.generation == generation else { return }
                state.result = FaceTrackingResult(timestamp: frame.timestamp,
                                                  frameSize: frame.size,
                                                  faces: faces)
                state.previousObservations = results
            }
        } catch {
            FaceFilterLog.error("Vision detect frame lỗi: \(error.localizedDescription)")
        }
    }

    private func makeRequest(previous: [VNFaceObservation]) -> VNDetectFaceLandmarksRequest {
        let request = VNDetectFaceLandmarksRequest()
        request.revision = configuration.revision

        if let region = configuration.regionOfInterest {
            let clamped = CGRect(x: min(max(region.minX, 0), 1),
                                 y: min(max(region.minY, 0), 1),
                                 width: min(max(region.width, 0), 1),
                                 height: min(max(region.height, 0), 1))
            request.regionOfInterest = clamped
        }

        if configuration.usesPreviousObservations, !previous.isEmpty {
            request.inputFaceObservations = previous
        }
        return request
    }

    private func limitedResults(from request: VNDetectFaceLandmarksRequest) -> [VNFaceObservation] {
        let sorted = (request.results ?? []).sorted {
            Self.boxArea($0.boundingBox) > Self.boxArea($1.boundingBox)
        }
        return Array(sorted.prefix(configuration.maximumFaces))
    }

    private static func boxArea(_ rect: CGRect) -> CGFloat {
        max(rect.width, 0) * max(rect.height, 0)
    }
}
