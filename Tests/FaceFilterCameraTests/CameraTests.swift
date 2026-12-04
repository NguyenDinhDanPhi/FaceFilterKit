//
//  CameraTests.swift
//  FaceFilterCameraTests
//

#if os(iOS)
import AVFoundation
import CoreGraphics
import CoreMedia
import XCTest
import FaceFilterCore
import FaceFilterTesting
@testable import FaceFilterCamera

final class CameraConfigurationTests: XCTestCase {

    func testDefaults() {
        let configuration = CameraConfiguration()
        XCTAssertEqual(configuration.position, .front)
        XCTAssertEqual(configuration.frameRate, 30)
        XCTAssertEqual(configuration.resolution, .hd1280x720)
        XCTAssertEqual(configuration.outputOrientation, .portrait)
        XCTAssertFalse(configuration.recordsAudio)
    }

    func testFrameRateIsClamped() {
        XCTAssertEqual(CameraConfiguration(frameRate: 0).frameRate, 1)
        XCTAssertEqual(CameraConfiguration(frameRate: 120).frameRate, 60)
    }

    func testResolutionSizes() {
        XCTAssertEqual(CameraResolution.hd1280x720.size, CGSize(width: 1280, height: 720))
        XCTAssertEqual(CameraResolution.vga640x480.size, CGSize(width: 640, height: 480))
    }

    func testOrientationAngles() {
        XCTAssertEqual(CaptureOrientation.rotationAngle(for: .portrait), 90)
        XCTAssertEqual(CaptureOrientation.rotationAngle(for: .portraitUpsideDown), 270)
        XCTAssertEqual(CaptureOrientation.rotationAngle(for: .landscapeLeft), 180)
        XCTAssertEqual(CaptureOrientation.rotationAngle(for: .landscapeRight), 0)
    }

    func testInterruptionReasonMapping() {
        let info: [AnyHashable: Any] = [
            AVCaptureSessionInterruptionReasonKey:
                AVCaptureSession.InterruptionReason.videoDeviceInUseByAnotherClient.rawValue,
        ]
        XCTAssertEqual(CaptureInterruptionHandler.reason(from: info), .videoDeviceInUseByAnotherClient)
        XCTAssertEqual(CaptureInterruptionHandler.reason(from: nil), .unknown)
    }

    func testOutputMirroring() {
        XCTAssertEqual(OutputMirroring.unmirrored.rawValue, "unmirrored")
        XCTAssertEqual(OutputMirroring.mirrored.rawValue, "mirrored")
    }
}

final class PhotoCapturerTests: XCTestCase {

    func testCaptureFromFrame() throws {
        let frame = VideoFrame.fixture(width: 720, height: 1280)
        let image = try PhotoCapturer.capture(from: frame)
        XCTAssertEqual(image.width, 720)
        XCTAssertEqual(image.height, 1280)
    }

    func testMirroredCaptureKeepsSize() throws {
        let frame = VideoFrame.fixture(width: 720, height: 1280)
        let image = try PhotoCapturer.capture(from: frame, mirroring: .mirrored)
        XCTAssertEqual(image.width, 720)
        XCTAssertEqual(image.height, 1280)
    }
}

final class MovieRecorderTests: XCTestCase {

    func testWritesVideoFile() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("recorder-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: url) }

        let recorder = try MovieRecorder(url: url,
                                         frameSize: CGSize(width: 720, height: 1280))
        for index in 0..<5 {
            let frame = VideoFrame.fixture(
                width: 720,
                height: 1280,
                timestamp: CMTime(value: Int64(index), timescale: 30)
            )
            recorder.append(frame)
        }

        let outputURL = try await recorder.finish()
        XCTAssertEqual(outputURL, url)

        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let size = attributes[.size] as? Int ?? 0
        XCTAssertGreaterThan(size, 0)
    }

    func testFinishWithoutFramesThrows() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("recorder-empty-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: url) }

        let recorder = try MovieRecorder(url: url,
                                         frameSize: CGSize(width: 720, height: 1280))
        do {
            _ = try await recorder.finish()
            XCTFail("Expected error")
        } catch {
            XCTAssertEqual((error as? FaceFilterError)?.code, .recordingFailed)
        }
    }
}
#endif
