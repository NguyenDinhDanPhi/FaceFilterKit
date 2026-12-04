//
//  FaceFilterSessionTests.swift
//  FaceFilterKitTests
//

#if os(iOS)
import CoreMedia
import XCTest
import FaceFilterCore
import FaceFilterTesting
@testable import FaceFilterKit

@MainActor
final class FaceFilterSessionTests: XCTestCase {

    private func makeSession() throws -> (FaceFilterSession, MockFrameSource, RecordingRenderer) {
        let source = MockFrameSource()
        let renderer = RecordingRenderer()
        let registry = FilterRegistry()
        let session = try FaceFilterSession(configuration: .init(smoothing: .none),
                                            registry: registry,
                                            frameSource: source,
                                            trackingProvider: MockFaceTrackingProvider(result: .fixture()),
                                            renderer: renderer)
        registry.activate(.glasses)
        return (session, source, renderer)
    }

    private func waitUntil(timeout: TimeInterval = 2,
                           _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        return condition()
    }

    func testStartProcessesFramesAndCapturesPhoto() async throws {
        let (session, source, renderer) = try makeSession()

        await session.start()
        XCTAssertEqual(session.state, .running)
        XCTAssertEqual(source.startCount, 1)

        source.emit(VideoFrame.fixture())
        let rendered = await waitUntil { renderer.renderCallCount > 0 }
        XCTAssertTrue(rendered)

        let image = try await session.capturePhoto()
        XCTAssertEqual(image.width, 720)
        XCTAssertEqual(image.height, 1280)

        await session.stop()
        XCTAssertEqual(session.state, .idle)
        XCTAssertEqual(source.stopCount, 1)
    }

    func testRecordingProducesFile() async throws {
        let (session, source, renderer) = try makeSession()
        await session.start()

        source.emit(VideoFrame.fixture(timestamp: CMTime(value: 0, timescale: 30)))
        let rendered = await waitUntil { renderer.renderCallCount > 0 }
        XCTAssertTrue(rendered)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("session-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: url) }

        try await session.startRecording(to: url)
        XCTAssertTrue(session.isRecording)

        for index in 1..<6 {
            source.emit(VideoFrame.fixture(timestamp: CMTime(value: Int64(index), timescale: 30)))
        }
        try? await Task.sleep(nanoseconds: 300_000_000)

        let outputURL = try await session.stopRecording()
        XCTAssertEqual(outputURL, url)
        XCTAssertFalse(session.isRecording)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))

        await session.stop()
    }

    func testMaximumFacesCanChange() throws {
        let (session, _, _) = try makeSession()
        XCTAssertEqual(session.maximumFaces, 1)
        session.setMaximumFaces(3)
        XCTAssertEqual(session.maximumFaces, 3)
        session.setMaximumFaces(0)
        XCTAssertEqual(session.maximumFaces, 1)
    }

    func testPhotoWithoutFrameThrows() async throws {
        let (session, _, _) = try makeSession()
        await session.start()
        do {
            _ = try await session.capturePhoto()
            XCTFail("Expected error")
        } catch {
            XCTAssertEqual((error as? FaceFilterError)?.code, .photoCaptureFailed)
        }
        await session.stop()
    }
}
#endif

#if !os(iOS)
import XCTest
import FaceFilterCore
@testable import FaceFilterKit

final class FaceFilterKitSmokeTests: XCTestCase {
    func testCoreIsExported() {
        let id: FaceFilterID = "smoke"
        XCTAssertEqual(id.rawValue, "smoke")
    }
}
#endif
