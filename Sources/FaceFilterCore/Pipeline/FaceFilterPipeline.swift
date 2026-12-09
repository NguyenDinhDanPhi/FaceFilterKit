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
/// Thứ tự mỗi frame: tracking → ghép FaceID → khớp khối đầu → làm mượt → presence → filter →
/// render. Không có filter nào bật thì không gọi tracker và trả nguyên frame.
public final class FaceFilterPipeline: @unchecked Sendable {

    private struct State {
        var latestFaces: [FaceObservation] = []
        var lastTimestamp: CMTime?
        var metrics = PipelineMetrics()
        var warnedLayerKinds: Set<FilterLayer.Kind> = []
        var needsReset = false
    }

    private let registry: FilterRegistry
    private let trackingProvider: any FaceTrackingProvider
    private let rendererState: LockedState<any FaceFilterRenderer>
    private let matcher: FaceTrackMatcher
    private let headFitter: HeadModelFitter
    private let smoother: LandmarkSmoother
    private let presence: FacePresence

    private let processLock = NSLock()
    private let state = LockedState(State())
    private static let signpostLog = OSLog(subsystem: FaceFilterLog.subsystem, category: "Pipeline")

    /// - headModel: khớp khối đầu 3D để mọi filter giữ đúng kích thước, vị trí
    ///   và hướng khi quay đầu. `.disabled` giữ hành vi 2D cũ.
    public init(registry: FilterRegistry,
                trackingProvider: any FaceTrackingProvider,
                renderer: any FaceFilterRenderer,
                smoothing: SmoothingConfiguration = .default,
                headModel: HeadModelConfiguration = .default) {
        self.registry = registry
        self.trackingProvider = trackingProvider
        self.rendererState = LockedState(renderer)
        self.matcher = FaceTrackMatcher()
        self.headFitter = HeadModelFitter(configuration: headModel)
        self.smoother = LandmarkSmoother(configuration: smoothing)
        self.presence = FacePresence(configuration: smoothing)
    }

    /// Đổi renderer (ví dụ chuyển 2D ↔ 3D) an toàn với frame đang chạy.
    public func setRenderer(_ renderer: any FaceFilterRenderer) {
        rendererState.withLock { $0 = renderer }
        state.withLock { $0.warnedLayerKinds.removeAll() }
    }

    /// Xử lý một frame. Không có filter bật → trả nguyên `frame`.
    public func process(_ frame: VideoFrame) -> VideoFrame {
        processLock.lock()
        defer { processLock.unlock() }

        if state.withLock({ state in
            let needsReset = state.needsReset
            state.needsReset = false
            return needsReset
        }) {
            matcher.reset()
            headFitter.reset()
            smoother.reset()
            presence.reset()
        }

        let frameStart = Self.now()
        let frameTime = Self.seconds(frame.timestamp)
        let delta = updateTimestampAndDelta(frame.timestamp, frameTime: frameTime)
        let processID = OSSignpostID(log: Self.signpostLog)
        os_signpost(.begin, log: Self.signpostLog, name: "PipelineProcess", signpostID: processID)
        defer { os_signpost(.end, log: Self.signpostLog, name: "PipelineProcess", signpostID: processID) }

        let snapshot = registry.snapshot()
        let renderer = rendererState.withLock { $0 }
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
        let fitted = headFitter.fit(tracked, frameSize: result.frameSize, at: frameTime)
        let smoothed = smoother.smooth(fitted, at: frameTime)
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
            } else if var fallback = layer.fallback,
                      renderer.supportedLayerKinds.contains(fallback.kind) {
                fallback.opacity *= layer.opacity
                fallback.zIndex = layer.zIndex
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
            warnOnce(unsupported, renderer: renderer)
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
        warnOnce(unsupported, renderer: renderer)

        return output
    }

    /// Xoá state tracking/smoothing/presence và metrics. Gọi khi đổi camera, đổi
    /// orientation hoặc sau gián đoạn.
    public func reset() {
        // Reset từ main có thể chạy trong lúc pipeline đang render 3D và chờ
        // main actor. Không lấy processLock ở đây; state nặng (matcher/smoother)
        // được reset ở đầu frame kế tiếp.
        trackingProvider.reset()
        state.withLock { state in
            state.latestFaces = []
            state.lastTimestamp = nil
            state.metrics = PipelineMetrics()
            state.warnedLayerKinds = []
            state.needsReset = true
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

    private func warnOnce(_ kinds: Set<FilterLayer.Kind>,
                          renderer: any FaceFilterRenderer) {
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
