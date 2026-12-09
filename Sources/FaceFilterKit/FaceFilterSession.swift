//
//  FaceFilterSession.swift
//  FaceFilterKit
//

#if os(iOS)
import AVFoundation
import Combine
import CoreGraphics
import Foundation
@preconcurrency import UIKit
import FaceFilterCore
import FaceFilterCamera
import FaceFilterRendering
import FaceFilterBuiltIns
import FaceFilterUI

/// Facade cho đa số caller: camera + Vision + Core Image + preview + chụp/quay.
@MainActor
public final class FaceFilterSession: ObservableObject {

    public typealias InterruptionReason = CaptureInterruptionReason

    public enum State: Equatable {
        case idle
        case starting
        case running
        case interrupted(InterruptionReason)
        case failed(FaceFilterError)
    }

    // MARK: - Published

    @Published public private(set) var state: State = .idle
    @Published public private(set) var cameraPosition: CameraPosition
    @Published public private(set) var isRecording = false
    @Published public private(set) var faceCount = 0
    @Published public private(set) var maximumFaces = 1

    // MARK: - Public dependencies

    public let configuration: Configuration
    public let registry: FilterRegistry

    /// Metrics của pipeline (fps/ms do caller tự tính từ frame nếu cần).
    public var pipelineMetrics: PipelineMetrics {
        runtime.metrics
    }

    public func latestFaces() -> [FaceObservation] {
        runtime.latestFaces
    }

    /// Stream sự kiện recording kết thúc ngoài `stopRecording` (vào nền, gián đoạn).
    public var recordingEvents: AsyncStream<RecordingEvent> {
        recordingStream
    }

    // MARK: - Private

    private let frameSource: any VideoFrameSource
    private let trackingProvider: any FaceTrackingProvider
    private let runtime: FaceFilterSessionRuntime
    private let usesPackageCamera: Bool
    private let pipelineQueue = DispatchQueue(label: "com.facefilterkit.pipeline", qos: .userInitiated)
    private var previewView: FaceFilterPreviewView?

    private let recordingStream: AsyncStream<RecordingEvent>
    private let recordingContinuation: AsyncStream<RecordingEvent>.Continuation
    private var backgroundObserver: NSObjectProtocol?

    // MARK: - Init

    public init(configuration: Configuration = .init(),
                registry: FilterRegistry = FilterRegistry(),
                frameSource: (any VideoFrameSource)? = nil,
                trackingProvider: (any FaceTrackingProvider)? = nil,
                renderer: (any FaceFilterRenderer)? = nil) throws {
        self.configuration = configuration
        self.registry = registry

        if configuration.registersBuiltInFilters {
            try registry.registerBuiltIns()
        }

        let provider = trackingProvider ?? VisionFaceTrackingProvider(
            configuration: .init(maximumFaces: configuration.maximumFaces,
                                 targetFrameRate: configuration.frameRate)
        )
        let rendererInstance = renderer ?? CoreImageFilterRenderer()
        let source: any VideoFrameSource = frameSource ?? CameraFrameSource(
            configuration: CameraConfiguration(
                position: configuration.cameraPosition,
                frameRate: configuration.frameRate,
                resolution: configuration.resolution,
                outputOrientation: .portrait,
                recordsAudio: configuration.recordsAudio
            )
        )

        if let required = provider.capabilities.requiredFrameSource,
           ObjectIdentifier(type(of: source)) != required {
            throw FaceFilterError(.incompatibleComponents,
                                  "Tracking provider yêu cầu một frame source khác")
        }

        var continuation: AsyncStream<RecordingEvent>.Continuation!
        let stream = AsyncStream<RecordingEvent>(bufferingPolicy: .bufferingNewest(16)) {
            continuation = $0
        }

        self.frameSource = source
        self.trackingProvider = provider
        self.usesPackageCamera = frameSource == nil
        self.cameraPosition = configuration.cameraPosition
        self.runtime = FaceFilterSessionRuntime(
            pipeline: FaceFilterPipeline(registry: registry,
                                         trackingProvider: provider,
                                         renderer: rendererInstance,
                                         smoothing: configuration.smoothing,
                                         headModel: configuration.headModel)
        )
        self.recordingStream = stream
        self.recordingContinuation = continuation
        self.maximumFaces = configuration.maximumFaces

        let runtime = self.runtime
        runtime.onFaceCount = { [weak self] count in
            Task { @MainActor [weak self] in
                self?.faceCount = count
            }
        }
        runtime.setFrameHandler(on: source, queue: pipelineQueue)

        if let camera = source as? CameraFrameSource {
            camera.setAudioSampleHandler { [weak runtime] sampleBuffer in
                runtime?.appendAudio(sampleBuffer)
            }
            camera.eventHandler = { [weak self] event in
                Task { @MainActor [weak self] in
                    self?.handle(cameraEvent: event)
                }
            }
        }

        backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.handleBackground()
            }
        }
    }

    /// Đổi số mặt tối đa (1 = một mặt, > 1 = nhiều mặt) khi đang chạy.
    /// Chỉ có tác dụng với `VisionFaceTrackingProvider`; provider khác bỏ qua.
    /// Đổi renderer khi đang chạy (2D ↔ 3D). Layer `.model` tự rơi về fallback
    /// nếu renderer mới không hỗ trợ.
    public func setRenderer(_ renderer: any FaceFilterRenderer) {
        runtime.pipeline.setRenderer(renderer)
    }

    public func setMaximumFaces(_ value: Int) {
        let clamped = min(max(value, 1), 10)
        maximumFaces = clamped
        if let vision = trackingProvider as? VisionFaceTrackingProvider {
            vision.setMaximumFaces(clamped)
        }
        runtime.reset()
        faceCount = 0
    }

    // MARK: - Lifecycle

    public func start() async {
        switch state {
        case .running, .starting:
            return
        default:
            break
        }

        state = .starting

        if usesPackageCamera {
            var cameraAuthorized = CameraAuthorization.cameraStatus == .authorized
            if !cameraAuthorized,
               CameraAuthorization.cameraStatus == .notDetermined,
               configuration.requestsPermissionOnStart {
                cameraAuthorized = await CameraAuthorization.requestCamera()
            }
            guard cameraAuthorized else {
                state = .failed(FaceFilterError(.cameraPermissionDenied,
                                                "Chưa được cấp quyền camera"))
                return
            }

            if configuration.recordsAudio {
                var microphoneAuthorized = CameraAuthorization.microphoneStatus == .authorized
                if !microphoneAuthorized,
                   CameraAuthorization.microphoneStatus == .notDetermined,
                   configuration.requestsPermissionOnStart {
                    microphoneAuthorized = await CameraAuthorization.requestMicrophone()
                }
                guard microphoneAuthorized else {
                    state = .failed(FaceFilterError(.microphonePermissionDenied,
                                                    "Chưa được cấp quyền micro"))
                    return
                }
            }
        }

        do {
            try await frameSource.start()
            previewView?.isMirrored = cameraPosition == .front
            state = .running
        } catch {
            let faceFilterError = error as? FaceFilterError
                ?? FaceFilterError(.cameraUnavailable, error.localizedDescription)
            state = .failed(faceFilterError)
        }
    }

    public func stop() async {
        if isRecording {
            await finishRecording(reason: .stopped)
        }
        await frameSource.stop()
        runtime.reset()
        previewView?.flush()
        faceCount = 0
        state = .idle
    }

    public func switchCamera() async throws {
        guard let camera = frameSource as? CameraFrameSource else {
            throw FaceFilterError(.unsupported, "Frame source hiện tại không phải camera của package")
        }
        guard state == .running else {
            throw FaceFilterError(.unsupported, "Camera chưa chạy")
        }

        do {
            let newPosition = try await camera.switchCamera()
            cameraPosition = newPosition
            runtime.reset()
            previewView?.isMirrored = newPosition == .front
        } catch {
            let faceFilterError = error as? FaceFilterError
                ?? FaceFilterError(.cameraUnavailable, error.localizedDescription)
            state = .failed(faceFilterError)
            throw faceFilterError
        }
    }

    // MARK: - Photo

    public func capturePhoto() async throws -> CGImage {
        guard let frame = runtime.latestFrame() else {
            throw FaceFilterError(.photoCaptureFailed, "Chưa có frame để chụp")
        }
        return try PhotoCapturer.capture(from: frame,
                                         mirroring: configuration.outputMirroring)
    }

    // MARK: - Recording

    public func startRecording(to url: URL) async throws {
        guard state == .running else {
            throw FaceFilterError(.recordingFailed, "Camera chưa chạy")
        }
        guard !isRecording else {
            throw FaceFilterError(.recordingFailed, "Đang quay rồi")
        }

        if configuration.recordsAudio {
            guard usesPackageCamera else {
                throw FaceFilterError(.unsupported, "Frame source ngoài không cung cấp audio")
            }
            if CameraAuthorization.microphoneStatus != .authorized {
                let granted = configuration.requestsPermissionOnStart
                    ? await CameraAuthorization.requestMicrophone()
                    : false
                guard granted else {
                    throw FaceFilterError(.microphonePermissionDenied,
                                          "Chưa được cấp quyền micro")
                }
            }
        }

        let frameSize = runtime.latestFrame()?.size ?? configuration.outputFrameSize
        let recorder = try MovieRecorder(
            url: url,
            frameSize: frameSize,
            configuration: .init(recordsAudio: configuration.recordsAudio,
                                 outputMirroring: configuration.outputMirroring)
        )
        runtime.setRecorder(recorder)
        isRecording = true
    }

    public func stopRecording() async throws -> URL {
        guard isRecording, let recorder = runtime.takeRecorder() else {
            throw FaceFilterError(.recordingFailed, "Không có recording đang chạy")
        }
        isRecording = false

        do {
            let url = try await recorder.finish()
            recordingContinuation.yield(.finished(url, .stopped))
            return url
        } catch {
            let faceFilterError = error as? FaceFilterError
                ?? FaceFilterError(.recordingFailed, error.localizedDescription)
            recordingContinuation.yield(.failed(faceFilterError))
            throw faceFilterError
        }
    }

    // MARK: - Sinks / preview

    public func addSink(_ sink: any VideoFrameSink) {
        runtime.addSink(sink)
    }

    public func removeSink(_ sink: any VideoFrameSink) {
        runtime.removeSink(sink)
    }

    public func makePreviewView() -> FaceFilterPreviewView {
        if let previewView {
            return previewView
        }
        let view = FaceFilterPreviewView()
        view.isMirrored = cameraPosition == .front
        previewView = view
        runtime.addSink(view.sink)
        return view
    }

    // MARK: - Private

    private func handle(cameraEvent: CameraEvent) {
        switch cameraEvent {
        case let .interrupted(reason):
            if case .running = state {
                state = .interrupted(reason)
            }
            if isRecording {
                Task { @MainActor [weak self] in
                    await self?.finishRecording(reason: .interrupted)
                }
            }

        case .resumed:
            if case .interrupted = state {
                state = .running
            }

        case let .failed(error):
            state = .failed(error)
            if isRecording {
                Task { @MainActor [weak self] in
                    await self?.finishRecording(reason: .error)
                }
            }
        }
    }

    private func handleBackground() async {
        guard isRecording else { return }
        await finishRecording(reason: .background)
    }

    private func finishRecording(reason: RecordingEndReason) async {
        guard isRecording, let recorder = runtime.takeRecorder() else { return }
        isRecording = false

        do {
            let url = try await recorder.finish()
            recordingContinuation.yield(.finished(url, reason))
        } catch {
            let faceFilterError = error as? FaceFilterError
                ?? FaceFilterError(.recordingFailed, error.localizedDescription)
            recordingContinuation.yield(.failed(faceFilterError))
        }
    }
}
#endif
