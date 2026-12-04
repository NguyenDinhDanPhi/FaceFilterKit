//
//  FaceFilterSessionRuntime.swift
//  FaceFilterKit
//

#if os(iOS)
import CoreMedia
import Foundation
import FaceFilterCamera
import FaceFilterCore

/// Phần chạy trên queue pipeline, tách khỏi `@MainActor` session.
final class FaceFilterSessionRuntime: @unchecked Sendable {

    private struct State {
        var latestFrame: VideoFrame?
        var sinks: [any VideoFrameSink] = []
        var recorder: MovieRecorder?
        var lastFaceUpdate: UInt64 = 0
    }

    let pipeline: FaceFilterPipeline
    private let state = LockedState(State())

    var onFaceCount: (@Sendable (Int) -> Void)?

    init(pipeline: FaceFilterPipeline) {
        self.pipeline = pipeline
    }

    func setFrameHandler(on source: any VideoFrameSource, queue: DispatchQueue) {
        source.setFrameHandler({ [weak self] frame in
            self?.handle(frame)
        }, queue: queue)
    }

    func handle(_ frame: VideoFrame) {
        let output = pipeline.process(frame)
        let now = DispatchTime.now().uptimeNanoseconds

        let snapshot = state.withLock { state -> (sinks: [any VideoFrameSink], recorder: MovieRecorder?, updateFaces: Bool) in
            state.latestFrame = output
            let shouldUpdate = now &- state.lastFaceUpdate >= 250_000_000
            if shouldUpdate {
                state.lastFaceUpdate = now
            }
            return (state.sinks, state.recorder, shouldUpdate)
        }

        for sink in snapshot.sinks {
            sink.consume(output)
        }
        snapshot.recorder?.append(output)

        if snapshot.updateFaces {
            onFaceCount?(pipeline.latestFaces().count)
        }
    }

    func appendAudio(_ sampleBuffer: CMSampleBuffer) {
        let recorder = state.withLock { $0.recorder }
        recorder?.appendAudio(sampleBuffer)
    }

    func setRecorder(_ recorder: MovieRecorder?) {
        state.withLock { $0.recorder = recorder }
    }

    func takeRecorder() -> MovieRecorder? {
        state.withLock { state in
            let recorder = state.recorder
            state.recorder = nil
            return recorder
        }
    }

    func addSink(_ sink: any VideoFrameSink) {
        state.withLock { state in
            guard !state.sinks.contains(where: { $0 === sink }) else { return }
            state.sinks.append(sink)
        }
    }

    func removeSink(_ sink: any VideoFrameSink) {
        state.withLock { state in
            state.sinks.removeAll { $0 === sink }
        }
    }

    func latestFrame() -> VideoFrame? {
        state.withLock { $0.latestFrame }
    }

    func reset() {
        pipeline.reset()
        state.withLock { $0.latestFrame = nil }
    }

    var metrics: PipelineMetrics {
        pipeline.metrics
    }

    var latestFaces: [FaceObservation] {
        pipeline.latestFaces()
    }
}
#endif
