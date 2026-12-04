//
//  CameraFrameSource.swift
//  FaceFilterCamera
//

#if os(iOS)
import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import FaceFilterCore

/// Nguồn frame từ camera trước/sau bằng `AVCaptureSession`.
///
/// Buffer đã xoay thẳng tại `AVCaptureConnection` và **không mirror**; preview tự
/// mirror camera trước. `AVCaptureSession` chạy trên queue riêng, delegate video
/// đẩy frame sang queue của pipeline.
public final class CameraFrameSource: NSObject, VideoFrameSource, @unchecked Sendable {

    private struct State {
        var handler: (@Sendable (VideoFrame) -> Void)?
        var handlerQueue: DispatchQueue?
        var audioHandler: (@Sendable (CMSampleBuffer) -> Void)?
        var eventHandler: (@Sendable (CameraEvent) -> Void)?
        var position: CameraPosition
        var isRunning = false
    }

    public private(set) var configuration: CameraConfiguration

    public var cameraPosition: CameraPosition {
        state.withLock { $0.position }
    }

    public var eventHandler: (@Sendable (CameraEvent) -> Void)? {
        get { state.withLock { $0.eventHandler } }
        set { state.withLock { $0.eventHandler = newValue } }
    }

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.facefilterkit.camera.session", qos: .userInitiated)
    private let videoQueue = DispatchQueue(label: "com.facefilterkit.camera.video", qos: .userInitiated)
    private let audioQueue = DispatchQueue(label: "com.facefilterkit.camera.audio", qos: .userInitiated)
    private let state: LockedState<State>
    private var interruptionHandler: CaptureInterruptionHandler?

    public init(configuration: CameraConfiguration = .init()) {
        self.configuration = configuration
        self.state = LockedState(State(position: configuration.position))
        super.init()

        interruptionHandler = CaptureInterruptionHandler(
            session: session,
            onInterruption: { [weak self] reason in
                self?.eventHandler?(.interrupted(reason))
            },
            onResume: { [weak self] in
                self?.resumeAfterInterruption()
            },
            onRuntimeError: { [weak self] error in
                self?.handleRuntimeError(error)
            }
        )
    }

    deinit {
        interruptionHandler?.stop()
    }

    // MARK: - VideoFrameSource

    public func setFrameHandler(_ handler: (@Sendable (VideoFrame) -> Void)?, queue: DispatchQueue) {
        state.withLock {
            $0.handler = handler
            $0.handlerQueue = queue
        }
    }

    public func setAudioSampleHandler(_ handler: (@Sendable (CMSampleBuffer) -> Void)?) {
        state.withLock { $0.audioHandler = handler }
    }

    public func start() async throws {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async { [self] in
                do {
                    if !state.withLock({ $0.isRunning }) {
                        try configureSessionIfNeeded()
                        session.startRunning()
                        state.withLock { $0.isRunning = true }
                        interruptionHandler?.start()
                    }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    public func stop() async {
        await withCheckedContinuation { continuation in
            sessionQueue.async { [self] in
                state.withLock { $0.isRunning = false }
                if session.isRunning {
                    session.stopRunning()
                }
                interruptionHandler?.stop()
                continuation.resume()
            }
        }
    }

    /// Đổi camera trước/sau. Chỉ gọi khi session đang chạy.
    @discardableResult
    public func switchCamera() async throws -> CameraPosition {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async { [self] in
                guard state.withLock({ $0.isRunning }) else {
                    continuation.resume(throwing: FaceFilterError(.unsupported, "Camera chưa chạy"))
                    return
                }

                session.stopRunning()
                state.withLock { $0.isRunning = false }

                let newPosition: CameraPosition = configuration.position == .front ? .back : .front
                configuration.position = newPosition
                resetConfiguration()

                do {
                    try configureSession()
                    session.startRunning()
                    state.withLock {
                        $0.position = newPosition
                        $0.isRunning = true
                    }
                    continuation.resume(returning: newPosition)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    // MARK: - Configuration

    private var isConfigured = false

    private func configureSessionIfNeeded() throws {
        guard !isConfigured else { return }
        try configureSession()
    }

    private func configureSession() throws {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .inputPriority

        let position: AVCaptureDevice.Position = configuration.position == .front ? .front : .back
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera,
                                                   for: .video,
                                                   position: position) else {
            throw FaceFilterError(.cameraUnavailable,
                                  "Không tìm thấy camera \(configuration.position.rawValue)")
        }

        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else {
            throw FaceFilterError(.configurationFailed, "Không thêm được camera input")
        }
        session.addInput(input)
        try configureDevice(device)

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
        ]
        output.setSampleBufferDelegate(self, queue: videoQueue)
        guard session.canAddOutput(output) else {
            throw FaceFilterError(.configurationFailed, "Không thêm được video output")
        }
        session.addOutput(output)

        if let connection = output.connection(with: .video) {
            CaptureOrientation.apply(configuration.outputOrientation, to: connection)
            if connection.isVideoMirroringSupported {
                connection.isVideoMirrored = false
            }
        }

        if configuration.recordsAudio {
            try configureAudio()
        }

        isConfigured = true
    }

    private func configureDevice(_ device: AVCaptureDevice) throws {
        guard let format = Self.bestFormat(for: device,
                                           resolution: configuration.resolution,
                                           frameRate: configuration.frameRate) else {
            throw FaceFilterError(.configurationFailed,
                                  "Không có format \(configuration.resolution.width)x\(configuration.resolution.height) @\(configuration.frameRate)fps")
        }

        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }
        device.activeFormat = format

        let frameRate = Double(configuration.frameRate)
        if format.videoSupportedFrameRateRanges.contains(where: {
            $0.minFrameRate <= frameRate && $0.maxFrameRate >= frameRate
        }) {
            let duration = CMTime(value: 1, timescale: CMTimeScale(configuration.frameRate))
            device.activeVideoMinFrameDuration = duration
            device.activeVideoMaxFrameDuration = duration
        }
    }

    private func configureAudio() throws {
        guard let device = AVCaptureDevice.default(for: .audio) else {
            throw FaceFilterError(.microphonePermissionDenied, "Không tìm thấy micro")
        }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else {
            throw FaceFilterError(.configurationFailed, "Không thêm được audio input")
        }
        session.addInput(input)

        let output = AVCaptureAudioDataOutput()
        output.setSampleBufferDelegate(self, queue: audioQueue)
        guard session.canAddOutput(output) else {
            throw FaceFilterError(.configurationFailed, "Không thêm được audio output")
        }
        session.addOutput(output)
    }

    private func resetConfiguration() {
        session.beginConfiguration()
        for input in session.inputs {
            session.removeInput(input)
        }
        for output in session.outputs {
            session.removeOutput(output)
        }
        session.commitConfiguration()
        isConfigured = false
    }

    private func resumeAfterInterruption() {
        sessionQueue.async { [self] in
            guard state.withLock({ $0.isRunning }) else { return }
            if !session.isRunning {
                session.startRunning()
            }
            eventHandler?(.resumed)
        }
    }

    private func handleRuntimeError(_ error: Error) {
        let nsError = error as NSError
        let isMediaServicesReset = nsError.domain == AVFoundationErrorDomain
            && nsError.code == AVError.mediaServicesWereReset.rawValue

        guard isMediaServicesReset else {
            eventHandler?(.failed(FaceFilterError(.cameraUnavailable, error.localizedDescription)))
            return
        }

        sessionQueue.async { [self] in
            guard state.withLock({ $0.isRunning }) else { return }
            if session.isRunning {
                session.stopRunning()
            }
            resetConfiguration()
            do {
                try configureSession()
                session.startRunning()
                eventHandler?(.resumed)
            } catch {
                eventHandler?(.failed(FaceFilterError(.cameraUnavailable,
                                                      "Không phục hồi được camera: \(error.localizedDescription)")))
            }
        }
    }

    // MARK: - Format selection

    static func bestFormat(for device: AVCaptureDevice,
                           resolution: CameraResolution,
                           frameRate: Int) -> AVCaptureDevice.Format? {
        let targetLong = max(resolution.width, resolution.height)
        let targetShort = min(resolution.width, resolution.height)
        let desiredFPS = Double(frameRate)

        let matching = device.formats.filter { format in
            let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            let long = max(Int(dimensions.width), Int(dimensions.height))
            let short = min(Int(dimensions.width), Int(dimensions.height))
            return long >= targetLong && short >= targetShort
        }

        let supportingFPS = matching.filter { format in
            format.videoSupportedFrameRateRanges.contains {
                $0.minFrameRate <= desiredFPS && $0.maxFrameRate >= desiredFPS
            }
        }
        let candidates = supportingFPS.isEmpty ? matching : supportingFPS

        return candidates.min { lhs, rhs in
            let l = CMVideoFormatDescriptionGetDimensions(lhs.formatDescription)
            let r = CMVideoFormatDescriptionGetDimensions(rhs.formatDescription)
            let lArea = Int(l.width) * Int(l.height)
            let rArea = Int(r.width) * Int(r.height)
            let lDistance = abs(max(Int(l.width), Int(l.height)) - targetLong)
                + abs(min(Int(l.width), Int(l.height)) - targetShort)
            let rDistance = abs(max(Int(r.width), Int(r.height)) - targetLong)
                + abs(min(Int(r.width), Int(r.height)) - targetShort)
            return lDistance == rDistance ? lArea < rArea : lDistance < rDistance
        }
    }
}

// MARK: - AVCaptureVideoDataOutputSampleBufferDelegate

extension CameraFrameSource: AVCaptureVideoDataOutputSampleBufferDelegate,
                             AVCaptureAudioDataOutputSampleBufferDelegate {

    public func captureOutput(_ output: AVCaptureOutput,
                              didOutput sampleBuffer: CMSampleBuffer,
                              from connection: AVCaptureConnection) {
        if output is AVCaptureVideoDataOutput {
            guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            let snapshot = state.withLock {
                ($0.handler, $0.handlerQueue, $0.position)
            }
            guard let handler = snapshot.0 else { return }

            let frame = VideoFrame(pixelBuffer: pixelBuffer,
                                   timestamp: timestamp,
                                   orientation: .up,
                                   cameraPosition: snapshot.2)
            if let queue = snapshot.1 {
                queue.async { handler(frame) }
            } else {
                handler(frame)
            }
        } else if output is AVCaptureAudioDataOutput {
            state.withLock { $0.audioHandler }?(sampleBuffer)
        }
    }
}
#endif
