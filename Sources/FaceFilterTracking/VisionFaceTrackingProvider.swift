//
//  VisionFaceTrackingProvider.swift
//  FaceFilterTracking
//

import CoreGraphics
import CoreMedia
import Foundation
import os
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
        /// Tự tăng/giảm N theo thời gian detect và thermal state.
        public var adaptsDetectionRate: Bool
        public var minimumFramesPerDetection: Int
        public var maximumFramesPerDetection: Int
        /// FPS camera để tính ngân sách thời gian detect.
        public var targetFrameRate: Int
        /// Không còn tác dụng, luôn coi là `false`.
        ///
        /// Đưa bounding box cũ vào `inputFaceObservations` khiến Vision **không detect
        /// lại** vị trí mặt mà chỉ tính landmark trong hộp cũ, nên filter đứng yên khi
        /// mặt di chuyển. Provider giờ luôn detect mới ở mỗi lần chạy Vision.
        @available(*, deprecated, message: "Không còn tác dụng; Vision luôn detect lại mặt mỗi lần chạy.")
        public var usesPreviousObservations: Bool = false
        /// Vùng quan tâm (0...1, gốc dưới-trái như Vision).
        public var regionOfInterest: CGRect?
        /// Revision của `VNDetectFaceLandmarksRequest`.
        public var revision: Int

        public init(maximumFaces: Int = 1,
                    framesPerDetection: Int = 2,
                    adaptsDetectionRate: Bool = true,
                    minimumFramesPerDetection: Int = 1,
                    maximumFramesPerDetection: Int = 4,
                    targetFrameRate: Int = 30,
                    usesPreviousObservations: Bool = false,
                    regionOfInterest: CGRect? = nil,
                    revision: Int = VNDetectFaceLandmarksRequestRevision3) {
            let minimum = max(minimumFramesPerDetection, 1)
            let maximum = max(maximumFramesPerDetection, minimum)
            self.maximumFaces = max(maximumFaces, 1)
            self.framesPerDetection = min(max(framesPerDetection, minimum), maximum)
            self.adaptsDetectionRate = adaptsDetectionRate
            self.minimumFramesPerDetection = minimum
            self.maximumFramesPerDetection = maximum
            self.targetFrameRate = max(targetFrameRate, 1)
            _ = usesPreviousObservations
            self.regionOfInterest = regionOfInterest
            self.revision = max(revision, 1)
        }
    }

    private struct State {
        var generation: UInt64 = 0
        var result: FaceTrackingResult?
    }

    private struct DynamicState {
        var maximumFaces: Int
        var averageDetectionDuration: TimeInterval = 0
        var detectionsSinceAdjustment = 0
        var lastThermalState: ProcessInfo.ThermalState = .nominal
    }

    public let configuration: Configuration

    public var maximumFaces: Int {
        dynamicState.withLock { $0.maximumFaces }
    }

    public var capabilities: FaceTrackingCapabilities {
        FaceTrackingCapabilities(maximumFaces: maximumFaces,
                                 supportedCameraPositions: [.front, .back],
                                 providesExpressions: false,
                                 requiredFrameSource: nil)
    }

    /// N hiện tại sau adaptive (1 = detect mọi frame).
    public var currentFramesPerDetection: Int {
        scheduler.currentFramesPerDetection
    }

    /// Đổi số mặt tối đa ngay lập tức. Dùng cho UI "1 / nhiều mặt".
    public func setMaximumFaces(_ value: Int) {
        dynamicState.withLock { $0.maximumFaces = min(max(value, 1), 10) }
    }

    private let scheduler: DetectionScheduler
    private let dynamicState: LockedState<DynamicState>
    private static let signpostLog = OSLog(subsystem: FaceFilterLog.subsystem, category: "Tracking")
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
        self.dynamicState = LockedState(DynamicState(maximumFaces: configuration.maximumFaces))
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
        }
        dynamicState.withLock { state in
            state.averageDetectionDuration = 0
            state.detectionsSinceAdjustment = 0
        }
    }

    public func detect(in image: CGImage) async throws -> [FaceFilterCore.FaceObservation] {
        try await withCheckedThrowingContinuation { continuation in
            Self.detectQueue.async {
                let signpostID = OSSignpostID(log: Self.signpostLog)
                os_signpost(.begin, log: Self.signpostLog, name: "VisionDetectImage", signpostID: signpostID)
                defer { os_signpost(.end, log: Self.signpostLog, name: "VisionDetectImage", signpostID: signpostID) }
                do {
                    let request = self.makeRequest()
                    let handler = VNImageRequestHandler(cgImage: image,
                                                        orientation: .up,
                                                        options: [:])
                    try handler.perform([request])

                    let results = self.limitedResults(from: request)
                    let frameSize = CGSize(width: image.width, height: image.height)
                    let faces = VisionLandmarkMapper.observations(from: results,
                                                                  frameSize: frameSize)
                    // Ảnh tĩnh không qua pipeline: khớp khối đầu tại đây để
                    // filter đặt giống hệt khi chạy camera.
                    continuation.resume(returning: HeadModelFitter.fitOnce(faces, frameSize: frameSize))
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
        let start = DispatchTime.now().uptimeNanoseconds
        let signpostID = OSSignpostID(log: Self.signpostLog)
        os_signpost(.begin, log: Self.signpostLog, name: "VisionDetect", signpostID: signpostID)

        defer {
            os_signpost(.end, log: Self.signpostLog, name: "VisionDetect", signpostID: signpostID)
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000_000
            updateDetectionRate(elapsed: elapsed, generation: generation)
            scheduler.finish(generation: generation)
        }

        do {
            let request = makeRequest()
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
            }
        } catch {
            FaceFilterLog.error("Vision detect frame lỗi: \(error.localizedDescription)")
        }
    }

    private func makeRequest() -> VNDetectFaceLandmarksRequest {
        let request = VNDetectFaceLandmarksRequest()
        request.revision = configuration.revision

        if let region = configuration.regionOfInterest {
            let clamped = CGRect(x: min(max(region.minX, 0), 1),
                                 y: min(max(region.minY, 0), 1),
                                 width: min(max(region.width, 0), 1),
                                 height: min(max(region.height, 0), 1))
            request.regionOfInterest = clamped
        }

        // Không set `inputFaceObservations`: để Vision tự tìm mặt trong frame mới.
        return request
    }

    private func limitedResults(from request: VNDetectFaceLandmarksRequest) -> [VNFaceObservation] {
        let sorted = (request.results ?? []).sorted {
            Self.boxArea($0.boundingBox) > Self.boxArea($1.boundingBox)
        }
        return Array(sorted.prefix(maximumFaces))
    }

    private func updateDetectionRate(elapsed: TimeInterval, generation: UInt64) {
        guard configuration.adaptsDetectionRate else { return }
        guard state.withLock({ $0.generation == generation }) else { return }

        let thermalState = ProcessInfo.processInfo.thermalState
        let snapshot = dynamicState.withLock { state -> (average: TimeInterval, shouldAdjust: Bool) in
            state.averageDetectionDuration = state.averageDetectionDuration == 0
                ? elapsed
                : state.averageDetectionDuration * 0.8 + elapsed * 0.2
            state.detectionsSinceAdjustment += 1

            let thermalChanged = state.lastThermalState != thermalState
            let shouldAdjust = state.detectionsSinceAdjustment >= 15 || thermalChanged
            if shouldAdjust {
                state.detectionsSinceAdjustment = 0
                state.lastThermalState = thermalState
            }
            return (state.averageDetectionDuration, shouldAdjust)
        }
        guard snapshot.shouldAdjust else { return }

        let current = scheduler.currentFramesPerDetection
        let next = Self.adaptiveFramesPerDetection(
            current: current,
            detectionDuration: snapshot.average,
            thermalState: thermalState,
            frameRate: configuration.targetFrameRate,
            minimum: configuration.minimumFramesPerDetection,
            maximum: configuration.maximumFramesPerDetection
        )
        guard next != current else { return }
        scheduler.setFramesPerDetection(next)
        FaceFilterLog.info("Vision detect cadence: 1/\(next) frame (thermal \(thermalState.rawValue))")
    }

    /// Công thức thuần để test: tăng N khi detect chậm, giảm khi nhanh; thermal xấu thì tăng N.
    static func adaptiveFramesPerDetection(current: Int,
                                           detectionDuration: TimeInterval,
                                           thermalState: ProcessInfo.ThermalState,
                                           frameRate: Int,
                                           minimum: Int,
                                           maximum: Int) -> Int {
        let lower = max(minimum, 1)
        let upper = max(maximum, lower)
        var target = min(max(current, lower), upper)

        let frameBudget = 1.0 / Double(max(frameRate, 1))
        let budget = frameBudget * 0.6
        if detectionDuration > budget {
            target += 1
        } else if detectionDuration < budget * 0.5 {
            target -= 1
        }

        // Thermal là sàn, không để bước giảm theo tốc độ kéo xuống dưới mức an toàn.
        switch thermalState {
        case .serious:
            target = max(target, min(2, upper))
        case .critical:
            target = upper
        default:
            break
        }
        return min(max(target, lower), upper)
    }

    private static func boxArea(_ rect: CGRect) -> CGFloat {
        max(rect.width, 0) * max(rect.height, 0)
    }
}
