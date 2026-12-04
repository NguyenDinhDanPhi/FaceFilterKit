//
//  FaceFilterPipeline.swift
//  FaceFilterCore
//

import CoreMedia
import Foundation
import os

/// Nhận frame, trả frame đã vẽ filter.
///
/// Pipeline là trung tâm của Core và **không biết camera**: caller (session hoặc
/// Streaming) đưa frame vào và nhận frame ra. Gọi đồng bộ trên queue video của
/// caller (một queue tuần tự); pipeline tự bảo vệ state bằng lock để đọc
/// `metrics`/`latestFaces()` từ thread khác được.
///
/// Thứ tự mỗi frame: tracking → ghép FaceID → làm mượt → presence → filter →
/// render. Không có filter nào bật thì không gọi tracker và trả nguyên frame.
public final class FaceFilterPipeline: @unchecked Sendable {

    private struct State {
        var latestFaces: [FaceObservation] = []
        var lastTimestamp: CMTime?
        var metrics = PipelineMetrics()
        var warnedLayerKinds: Set<FilterLayer.Kind> = []
    }

    private let registry: FilterRegistry
    private let trackingProvider: any FaceTrackingProvider
    private let renderer: any FaceFilterRenderer
    private let matcher: FaceTrackMatcher
    private let smoother: LandmarkSmoother
    private let presence: FacePresence

    private let processLock = NSLock()
    private let state = LockedState(State())
    private static let signpostLog = OSLog(subsystem: FaceFilterLog.subsystem, category: "Pipeline")

    public init(registry: FilterRegistry,
                trackingProvider: any FaceTrackingProvider,
                renderer: any FaceFilterRenderer,
                smoothing: SmoothingConfiguration = .default) {
        self.registry = registry
        self.trackingProvider = trackingProvider
        self.renderer = renderer
        self.matcher = FaceTrackMatcher()
        self.smoother = LandmarkSmoother(configuration: smoothing)
        self.presence = FacePresence(configuration: smoothing)
    }

    /// Xử lý một frame. Không có filter bật → trả nguyên `frame`.
    public func process(_ frame: VideoFrame) -> VideoFrame {
        processLock.lock()
        defer { processLock.unlock() }

        let frameStart = Self.now()
        let frameTime = Self.seconds(frame.timestamp)
        let delta = updateTimestampAndDelta(frame.timestamp, frameTime: frameTime)
        let processID = OSSignpostID(log: Self.signpostLog)
        os_signpost(.begin, log: Self.signpostLog, name: "PipelineProcess", signpostID: processID)
        defer { os_signpost(.end, log: Self.signpostLog, name: "PipelineProcess", signpostID: processID) }

        let snapshot = registry.snapshot()
        guard !snapshot.isEmpty else {
            state.withLock { state in
                state.metrics.processedFrames += 1
                state.metrics.skippedNoFilterFrames += 1
                state.metrics.lastFrameTime = Self.now() - frameStart
            }
            return frame
        }

        let trackingSignpost = OSSignpostID(log: Self.signpostLog)
        os_signpost(.begin, log: Self.signpostLog, name: "Tracking", signpostID: trackingSignpost)
        let trackingStart = Self.now()
        trackingProvider.submit(frame)
        let result = trackingProvider.latestResult()
        let trackingTime = Self.now() - trackingStart
        os_signpost(.end, log: Self.signpostLog, name: "Tracking", signpostID: trackingSignpost)

        guard let result, result.frameSize == frame.size else {
            state.withLock { state in
                state.metrics.processedFrames += 1
                state.metrics.skippedNoTrackingFrames += 1
                state.metrics.lastTrackingTime = trackingTime
                state.metrics.lastFrameTime = Self.now() - frameStart
            }
            return frame
        }

        let smoothingSignpost = OSSignpostID(log: Self.signpostLog)
        os_signpost(.begin, log: Self.signpostLog, name: "Smoothing", signpostID: smoothingSignpost)
        let smoothingStart = Self.now()
        let tracked = matcher.assignIDs(to: result.faces, at: frameTime)
        let smoothed = smoother.smooth(tracked, at: frameTime)
        let visible = presence.update(faces: smoothed, at: frameTime)
        let smoothingTime = Self.now() - smoothingStart
        os_signpost(.end, log: Self.signpostLog, name: "Smoothing", signpostID: smoothingSignpost)

        let context = FilterContext(frameSize: frame.size,
                                    timestamp: frame.timestamp,
                                    deltaTime: delta,
                                    cameraPosition: frame.cameraPosition,
                                    faces: visible)

        let filterSignpost = OSSignpostID(log: Self.signpostLog)
        os_signpost(.begin, log: Self.signpostLog, name: "Filters", signpostID: filterSignpost)
        let filterStart = Self.now()
        var layers: [FilterLayer] = []
        for filter in snapshot.filters {
            for face in visible {
                layers.append(contentsOf: filter.layers(for: face, in: context))
            }
        }
        let filterTime = Self.now() - filterStart
        os_signpost(.end, log: Self.signpostLog, name: "Filters", signpostID: filterSignpost)

        // Renderer không hỗ trợ layer nào thì dùng fallback, không có thì bỏ qua.
        var unsupported: Set<FilterLayer.Kind> = []
        var drawable: [FilterLayer] = []
        drawable.reserveCapacity(layers.count)
        for layer in layers {
            if renderer.supportedLayerKinds.contains(layer.kind) {
                drawable.append(layer)
            } else if let fallback = layer.fallback,
                      renderer.supportedLayerKinds.contains(fallback.kind) {
                drawable.append(fallback)
            } else {
                unsupported.insert(layer.kind)
            }
        }

        guard !drawable.isEmpty else {
            state.withLock { state in
                state.latestFaces = visible
                state.metrics.processedFrames += 1
                state.metrics.emptyLayerFrames += 1
                state.metrics.lastFaceCount = visible.count
                state.metrics.lastLayerCount = 0
                state.metrics.lastTrackingTime = trackingTime
                state.metrics.lastSmoothingTime = smoothingTime
                state.metrics.lastFilterTime = filterTime
                state.metrics.lastFrameTime = Self.now() - frameStart
            }
            warnOnce(unsupported)
            return frame
        }

        let ordered = Self.stableSortByZIndex(drawable)

        let renderSignpost = OSSignpostID(log: Self.signpostLog)
        os_signpost(.begin, log: Self.signpostLog, name: "Render", signpostID: renderSignpost)
        let renderStart = Self.now()
        var output = frame
        var renderFailed = false
        do {
            output = try renderer.render(ordered, onto: frame)
        } catch {
            renderFailed = true
            FaceFilterLog.error("Renderer \(type(of: renderer)) lỗi khi render: \(error)")
        }
        let renderTime = Self.now() - renderStart
        os_signpost(.end, log: Self.signpostLog, name: "Render", signpostID: renderSignpost)

        state.withLock { state in
            state.latestFaces = visible
            state.metrics.processedFrames += 1
            if renderFailed {
                state.metrics.failedRenderFrames += 1
            } else {
                state.metrics.renderedFrames += 1
            }
            state.metrics.lastFaceCount = visible.count
            state.metrics.lastLayerCount = ordered.count
            state.metrics.lastTrackingTime = trackingTime
            state.metrics.lastSmoothingTime = smoothingTime
            state.metrics.lastFilterTime = filterTime
            state.metrics.lastRenderTime = renderTime
            state.metrics.lastFrameTime = Self.now() - frameStart
        }
        warnOnce(unsupported)

        return output
    }

    /// Xoá state tracking/smoothing/presence và metrics. Gọi khi đổi camera, đổi
    /// orientation hoặc sau gián đoạn.
    public func reset() {
        processLock.lock()
        defer { processLock.unlock() }

        trackingProvider.reset()
        matcher.reset()
        smoother.reset()
        presence.reset()
        state.withLock { state in
            state.latestFaces = []
            state.lastTimestamp = nil
            state.metrics = PipelineMetrics()
            state.warnedLayerKinds = []
        }
    }

    /// Kết quả làm mượt/presence mới nhất, cho debug overlay hoặc analytics.
    public func latestFaces() -> [FaceObservation] {
        state.withLock { $0.latestFaces }
    }

    public var metrics: PipelineMetrics {
        state.withLock { $0.metrics }
    }

    // MARK: - Private

    private func updateTimestampAndDelta(_ timestamp: CMTime, frameTime: TimeInterval) -> TimeInterval {
        state.withLock { state in
            var delta: TimeInterval = 0
            if let last = state.lastTimestamp, last.isValid {
                let candidate = frameTime - CMTimeGetSeconds(last)
                if candidate.isFinite, candidate > 0 {
                    delta = min(candidate, 0.1)
                }
            }
            state.lastTimestamp = timestamp
            return delta
        }
    }

    private func warnOnce(_ kinds: Set<FilterLayer.Kind>) {
        guard !kinds.isEmpty else { return }
        let newKinds = state.withLock { state -> Set<FilterLayer.Kind> in
            let unseen = kinds.subtracting(state.warnedLayerKinds)
            state.warnedLayerKinds.formUnion(unseen)
            return unseen
        }
        for kind in newKinds {
            FaceFilterLog.warning("Renderer \(type(of: renderer)) không vẽ được layer .\(kind.rawValue); bỏ qua")
        }
    }

    private static func stableSortByZIndex(_ layers: [FilterLayer]) -> [FilterLayer] {
        layers.enumerated()
            .sorted { lhs, rhs in
                if lhs.element.zIndex != rhs.element.zIndex {
                    return lhs.element.zIndex < rhs.element.zIndex
                }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    private static func seconds(_ time: CMTime) -> TimeInterval {
        guard time.isValid else { return 0 }
        let seconds = CMTimeGetSeconds(time)
        return seconds.isFinite ? seconds : 0
    }

    private static func now() -> TimeInterval {
        Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000
    }
}
