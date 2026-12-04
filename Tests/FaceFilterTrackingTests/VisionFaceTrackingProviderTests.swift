//
//  VisionFaceTrackingProviderTests.swift
//  FaceFilterTrackingTests
//

import CoreGraphics
import CoreImage
import CoreMedia
import CoreVideo
import ImageIO
import Vision
import XCTest
import FaceFilterCore
@testable import FaceFilterTracking

final class VisionFaceTrackingProviderTests: XCTestCase {

    // MARK: - Fixtures

    private func fixtureImage(_ name: String) throws -> CGImage {
        let url = try XCTUnwrap(
            Bundle.module.url(forResource: name, withExtension: "jpg", subdirectory: "Fixtures"),
            "Thiếu fixture \(name).jpg"
        )
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    private func blankImage(width: Int = 400, height: Int = 400) -> CGImage {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(data: nil,
                                width: width,
                                height: height,
                                bitsPerComponent: 8,
                                bytesPerRow: width * 4,
                                space: colorSpace,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 0.2, green: 0.3, blue: 0.45, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()!
    }

    private func pixelBuffer(from image: CGImage) -> CVPixelBuffer {
        let width = image.width
        let height = image.height
        var buffer: CVPixelBuffer?
        let attributes: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        ]
        let status = CVPixelBufferCreate(kCFAllocatorDefault,
                                         width,
                                         height,
                                         kCVPixelFormatType_32BGRA,
                                         attributes as CFDictionary,
                                         &buffer)
        precondition(status == kCVReturnSuccess, "Không tạo được pixel buffer")
        let ciImage = CIImage(cgImage: image)
        CIContext(options: [.useSoftwareRenderer: true])
            .render(ciImage, to: buffer!, bounds: ciImage.extent, colorSpace: CGColorSpaceCreateDeviceRGB())
        return buffer!
    }

    @discardableResult
    private func waitUntil(timeout: TimeInterval = 8, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.02)
        }
        return condition()
    }

    // MARK: - detect(in:)

    func testDetectFrontalFace() async throws {
        let provider = VisionFaceTrackingProvider()
        let image = try fixtureImage("face_frontal")
        let faces = try await provider.detect(in: image)

        XCTAssertEqual(faces.count, 1)
        let face = try XCTUnwrap(faces.first)
        XCTAssertEqual(face.pose.roll, 0, accuracy: 0.15)
        XCTAssertEqual(face.pose.yaw, 0, accuracy: 0.2)
        XCTAssertEqual(face.landmarks[.leftPupil] != nil, true)
        XCTAssertEqual(face.landmarks[.rightPupil] != nil, true)
        XCTAssertFalse(face.landmarks.region(.outerLips).isEmpty)
        XCTAssertGreaterThan(face.eyeDistance, 20)
        XCTAssertGreaterThan(face.boundingBox.width, 50)
        XCTAssertFalse(face.landmarks.isEmpty)
    }

    func testDetectTurnedFaceHasNegativeYaw() async throws {
        let provider = VisionFaceTrackingProvider()
        let image = try fixtureImage("face_turned_left")
        let faces = try await provider.detect(in: image)

        XCTAssertEqual(faces.count, 1)
        let face = try XCTUnwrap(faces.first)
        XCTAssertLessThan(face.pose.yaw, -0.3)
    }

    func testDetectRolledFaceUsesEyeLine() async throws {
        let provider = VisionFaceTrackingProvider()
        let image = try fixtureImage("face_rolled")
        let faces = try await provider.detect(in: image)

        XCTAssertEqual(faces.count, 1)
        let face = try XCTUnwrap(faces.first)
        let expected = 20.0 * Double.pi / 180.0
        XCTAssertEqual(face.pose.roll, expected, accuracy: 0.2)
    }

    func testDetectImageWithoutFaceReturnsEmpty() async throws {
        let provider = VisionFaceTrackingProvider()
        let faces = try await provider.detect(in: blankImage())
        XCTAssertTrue(faces.isEmpty)
    }

    // MARK: - Live submit

    func testSubmitPublishesResult() throws {
        let provider = VisionFaceTrackingProvider(
            configuration: .init(framesPerDetection: 1)
        )
        let image = try fixtureImage("face_frontal")
        let timestamp = CMTime(value: 1, timescale: 30)
        let frame = VideoFrame(pixelBuffer: pixelBuffer(from: image),
                               timestamp: timestamp,
                               cameraPosition: .front)

        provider.submit(frame)
        XCTAssertTrue(waitUntil { provider.latestResult() != nil })

        let result = try XCTUnwrap(provider.latestResult())
        XCTAssertEqual(result.faces.count, 1)
        XCTAssertEqual(result.frameSize.width, CGFloat(image.width), accuracy: 0.001)
        XCTAssertEqual(result.frameSize.height, CGFloat(image.height), accuracy: 0.001)
        XCTAssertEqual(CMTimeGetSeconds(result.timestamp), 1.0 / 30.0, accuracy: 1e-6)
    }

    /// Regression: trước đây bounding box cũ được đưa vào `inputFaceObservations`,
    /// Vision không detect lại nên box (và filter) đứng yên khi mặt di chuyển.
    func testBoundingBoxFollowsFaceAcrossFrames() throws {
        let provider = VisionFaceTrackingProvider(
            configuration: .init(framesPerDetection: 1)
        )
        let face = try fixtureImage("face_frontal")
        let left = canvas(placing: face, atX: 0)
        let right = canvas(placing: face, atX: face.width)

        let firstTime = CMTime(value: 1, timescale: 30)
        provider.submit(VideoFrame(pixelBuffer: pixelBuffer(from: left), timestamp: firstTime))
        XCTAssertTrue(waitUntil { provider.latestResult()?.timestamp == firstTime })
        let firstBox = try XCTUnwrap(provider.latestResult()?.faces.first?.boundingBox)

        // Scheduler bỏ frame khi Vision còn bận, nên submit lại tới khi có kết quả mới.
        let secondTime = CMTime(value: 2, timescale: 30)
        let secondFrame = VideoFrame(pixelBuffer: pixelBuffer(from: right), timestamp: secondTime)
        XCTAssertTrue(waitUntil {
            if provider.latestResult()?.timestamp == secondTime { return true }
            provider.submit(secondFrame)
            return false
        })
        let secondBox = try XCTUnwrap(provider.latestResult()?.faces.first?.boundingBox)

        XCTAssertEqual(secondBox.midX - firstBox.midX, CGFloat(face.width), accuracy: CGFloat(face.width) * 0.1)
        XCTAssertEqual(secondBox.midY, firstBox.midY, accuracy: CGFloat(face.height) * 0.1)
    }

    /// Ảnh rộng gấp đôi `image`, nền trơn, đặt `image` tại cạnh trái `x`.
    private func canvas(placing image: CGImage, atX x: Int) -> CGImage {
        let width = image.width * 2
        let height = image.height
        let context = CGContext(data: nil,
                                width: width,
                                height: height,
                                bitsPerComponent: 8,
                                bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(image, in: CGRect(x: x, y: 0, width: image.width, height: image.height))
        return context.makeImage()!
    }

    func testResetClearsResult() throws {
        let provider = VisionFaceTrackingProvider(
            configuration: .init(framesPerDetection: 1)
        )
        let image = try fixtureImage("face_frontal")
        let frame = VideoFrame(pixelBuffer: pixelBuffer(from: image), timestamp: .zero)

        provider.submit(frame)
        XCTAssertTrue(waitUntil { provider.latestResult() != nil })

        provider.reset()
        XCTAssertNil(provider.latestResult())
    }

    // MARK: - Capabilities

    func testCapabilities() {
        let provider = VisionFaceTrackingProvider(
            configuration: .init(maximumFaces: 2, framesPerDetection: 3)
        )
        XCTAssertEqual(provider.capabilities.maximumFaces, 2)
        XCTAssertTrue(provider.capabilities.supportedCameraPositions.contains(.front))
        XCTAssertTrue(provider.capabilities.supportedCameraPositions.contains(.back))
        XCTAssertFalse(provider.capabilities.providesExpressions)
        XCTAssertNil(provider.capabilities.requiredFrameSource)
    }
}

final class VisionProviderConfigurationTests: XCTestCase {

    func testMaximumFacesCanChangeAtRuntime() {
        let provider = VisionFaceTrackingProvider(configuration: .init(maximumFaces: 1))
        XCTAssertEqual(provider.capabilities.maximumFaces, 1)

        provider.setMaximumFaces(3)
        XCTAssertEqual(provider.maximumFaces, 3)
        XCTAssertEqual(provider.capabilities.maximumFaces, 3)
    }

    func testAdaptiveCadenceDefaults() {
        let provider = VisionFaceTrackingProvider()
        XCTAssertTrue(provider.configuration.adaptsDetectionRate)
        XCTAssertEqual(provider.currentFramesPerDetection, 2)
        XCTAssertEqual(provider.configuration.targetFrameRate, 30)
    }
}
