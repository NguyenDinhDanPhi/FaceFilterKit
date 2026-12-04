//
//  MovieRecorder.swift
//  FaceFilterCamera
//

#if os(iOS)
import AVFoundation
import CoreGraphics
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import FaceFilterCore

/// Ghi video từ các frame đã vẽ filter bằng `AVAssetWriter`.
///
/// Video được render sang BGRA trong một pool riêng (để mirror nếu cần) rồi mới
/// append vào writer. Ghi trên `writerQueue`; `append` không chặn frame.
public final class MovieRecorder: @unchecked Sendable {

    public struct Configuration: Sendable, Equatable {
        public var recordsAudio: Bool
        public var outputMirroring: OutputMirroring

        public init(recordsAudio: Bool = false,
                    outputMirroring: OutputMirroring = .unmirrored) {
            self.recordsAudio = recordsAudio
            self.outputMirroring = outputMirroring
        }
    }

    private struct State {
        var started = false
        var finished = false
        var failure: FaceFilterError?
    }

    public let url: URL
    public let configuration: Configuration

    private let frameSize: CGSize
    private let writer: AVAssetWriter
    private let videoInput: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let audioInput: AVAssetWriterInput?
    private let writerQueue = DispatchQueue(label: "com.facefilterkit.movie.writer", qos: .userInitiated)
    private let state = LockedState(State())
    private let ciContext = CIContext()
    private let renderPool: CVPixelBufferPool?

    public init(url: URL,
                frameSize: CGSize,
                configuration: Configuration = .init()) throws {
        guard frameSize.width > 0, frameSize.height > 0 else {
            throw FaceFilterError(.recordingFailed, "Kích thước video không hợp lệ")
        }

        self.url = url
        self.frameSize = frameSize
        self.configuration = configuration

        try? FileManager.default.removeItem(at: url)
        do {
            writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        } catch {
            throw FaceFilterError(.recordingFailed,
                                  "Không tạo được AVAssetWriter: \(error.localizedDescription)")
        }

        let width = Int(frameSize.width.rounded())
        let height = Int(frameSize.height.rounded())

        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
        ]
        videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        videoInput.expectsMediaDataInRealTime = true

        adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:] as CFDictionary,
            ]
        )

        guard writer.canAdd(videoInput) else {
            throw FaceFilterError(.recordingFailed, "Không thêm được video input")
        }
        writer.add(videoInput)

        if configuration.recordsAudio {
            let audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 64_000,
            ]
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            input.expectsMediaDataInRealTime = true
            guard writer.canAdd(input) else {
                throw FaceFilterError(.recordingFailed, "Không thêm được audio input")
            }
            writer.add(input)
            audioInput = input
        } else {
            audioInput = nil
        }

        renderPool = Self.makePool(width: width, height: height)
    }

    /// Append một frame video (không chặn).
    public func append(_ frame: VideoFrame) {
        writerQueue.async { [self] in
            appendLocked(frame)
        }
    }

    /// Append một sample buffer audio (không chặn).
    public func appendAudio(_ sampleBuffer: CMSampleBuffer) {
        guard configuration.recordsAudio else { return }
        let box = SendableSampleBuffer(value: sampleBuffer)
        writerQueue.async { [self] in
            guard state.withLock({ $0.started && !$0.finished }),
                  let audioInput,
                  audioInput.isReadyForMoreMediaData else { return }
            audioInput.append(box.value)
        }
    }

    /// Đóng file và trả URL. Gọi được khi chưa có frame (sẽ ném lỗi).
    public func finish() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            writerQueue.async { [self] in
                let snapshot = state.withLock { state -> (started: Bool, finished: Bool, failure: FaceFilterError?) in
                    let result = (state.started, state.finished, state.failure)
                    state.finished = true
                    return result
                }

                if snapshot.finished {
                    continuation.resume(throwing: FaceFilterError(.recordingFailed, "Recording đã kết thúc"))
                    return
                }
                if let failure = snapshot.failure {
                    continuation.resume(throwing: failure)
                    return
                }
                guard snapshot.started, writer.status == .writing else {
                    writer.cancelWriting()
                    continuation.resume(throwing: FaceFilterError(.recordingFailed, "Chưa có frame nào được ghi"))
                    return
                }

                videoInput.markAsFinished()
                audioInput?.markAsFinished()
                writer.finishWriting {
                    if self.writer.status == .completed {
                        continuation.resume(returning: self.url)
                    } else {
                        continuation.resume(throwing: FaceFilterError(
                            .recordingFailed,
                            self.writer.error?.localizedDescription ?? "Ghi video thất bại"
                        ))
                    }
                }
            }
        }
    }

    // MARK: - Private

    private func appendLocked(_ frame: VideoFrame) {
        let snapshot = state.withLock { ($0.finished, $0.failure) }
        guard !snapshot.0, snapshot.1 == nil else { return }

        if !state.withLock({ $0.started }) {
            guard writer.startWriting() else {
                failLocked(FaceFilterError(.recordingFailed,
                                           writer.error?.localizedDescription ?? "Không bắt đầu ghi được"))
                return
            }
            writer.startSession(atSourceTime: frame.timestamp)
            state.withLock { $0.started = true }
        }

        guard videoInput.isReadyForMoreMediaData,
              let buffer = renderedBuffer(from: frame) else { return }

        if !adaptor.append(buffer, withPresentationTime: frame.timestamp) {
            FaceFilterLog.error("Không append được frame video tại \(CMTimeGetSeconds(frame.timestamp))")
        }
    }

    private func failLocked(_ error: FaceFilterError) {
        state.withLock { $0.failure = error }
        FaceFilterLog.error(error.message)
    }

    private func renderedBuffer(from frame: VideoFrame) -> CVPixelBuffer? {
        guard frame.size == frameSize, let renderPool else { return nil }

        var output: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, renderPool, &output) == kCVReturnSuccess,
              let output else {
            return nil
        }

        var image = CIImage(cvPixelBuffer: frame.pixelBuffer)
        if configuration.outputMirroring == .mirrored {
            image = image.transformed(
                by: CGAffineTransform(translationX: frameSize.width, y: 0)
                    .scaledBy(x: -1, y: 1)
            )
        }

        ciContext.render(image,
                         to: output,
                         bounds: CGRect(origin: .zero, size: frameSize),
                         colorSpace: CGColorSpaceCreateDeviceRGB())
        return output
    }

    private struct SendableSampleBuffer: @unchecked Sendable {
        let value: CMSampleBuffer
    }

    private static func makePool(width: Int, height: Int) -> CVPixelBufferPool? {
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:] as CFDictionary,
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ]
        let poolAttributes: [String: Any] = [
            kCVPixelBufferPoolMinimumBufferCountKey as String: 3,
            kCVPixelBufferPoolAllocationThresholdKey as String: 6,
        ]
        var pool: CVPixelBufferPool?
        let status = CVPixelBufferPoolCreate(kCFAllocatorDefault,
                                             poolAttributes as CFDictionary,
                                             attributes as CFDictionary,
                                             &pool)
        return status == kCVReturnSuccess ? pool : nil
    }
}
#endif
