//
//  DetectionSchedulerTests.swift
//  FaceFilterTrackingTests
//

import XCTest
@testable import FaceFilterTracking

final class DetectionSchedulerTests: XCTestCase {

    func testDetectsEveryNthFrame() {
        let scheduler = DetectionScheduler(configuration: .init(framesPerDetection: 2))

        XCTAssertEqual(scheduler.nextAction(), .detect(generation: 0))
        XCTAssertEqual(scheduler.nextAction(), .busy)

        XCTAssertTrue(scheduler.finish(generation: 0))
        XCTAssertEqual(scheduler.nextAction(), .skip)
        XCTAssertEqual(scheduler.nextAction(), .detect(generation: 0))
    }

    func testBusyUntilFinished() {
        let scheduler = DetectionScheduler(configuration: .init(framesPerDetection: 1))

        XCTAssertEqual(scheduler.nextAction(), .detect(generation: 0))
        XCTAssertTrue(scheduler.isDetecting)
        XCTAssertEqual(scheduler.nextAction(), .busy)
        XCTAssertEqual(scheduler.nextAction(), .busy)

        XCTAssertTrue(scheduler.finish(generation: 0))
        XCTAssertFalse(scheduler.isDetecting)
        XCTAssertEqual(scheduler.nextAction(), .detect(generation: 0))
    }

    func testResetInvalidatesInFlightGeneration() {
        let scheduler = DetectionScheduler(configuration: .init(framesPerDetection: 1))

        XCTAssertEqual(scheduler.nextAction(), .detect(generation: 0))
        scheduler.reset()

        XCTAssertEqual(scheduler.generation, 1)
        XCTAssertFalse(scheduler.isDetecting)
        XCTAssertFalse(scheduler.finish(generation: 0))

        // Kết quả cũ không được coi là đang chạy; frame tiếp theo bắt đầu generation mới.
        XCTAssertEqual(scheduler.nextAction(), .detect(generation: 1))
        XCTAssertTrue(scheduler.finish(generation: 1))
    }

    func testResetRestartsFrameCounter() {
        let scheduler = DetectionScheduler(configuration: .init(framesPerDetection: 3))

        XCTAssertEqual(scheduler.nextAction(), .detect(generation: 0))
        scheduler.finish(generation: 0)
        XCTAssertEqual(scheduler.nextAction(), .skip)
        XCTAssertEqual(scheduler.nextAction(), .skip)

        scheduler.reset()
        XCTAssertEqual(scheduler.nextAction(), .detect(generation: 1))
    }

    func testFramesPerDetectionIsClamped() {
        let scheduler = DetectionScheduler(configuration: .init(framesPerDetection: 0))
        XCTAssertEqual(scheduler.configuration.framesPerDetection, 1)
        XCTAssertEqual(scheduler.nextAction(), .detect(generation: 0))
    }
}

final class AdaptiveDetectionTests: XCTestCase {

    func testFramesPerDetectionCanBeChanged() {
        let scheduler = DetectionScheduler(configuration: .init(framesPerDetection: 1))
        XCTAssertEqual(scheduler.currentFramesPerDetection, 1)
        XCTAssertEqual(scheduler.nextAction(), .detect(generation: 0))
        XCTAssertTrue(scheduler.finish(generation: 0))

        scheduler.setFramesPerDetection(3)
        XCTAssertEqual(scheduler.currentFramesPerDetection, 3)
        XCTAssertEqual(scheduler.nextAction(), .skip)
        XCTAssertEqual(scheduler.nextAction(), .skip)
        XCTAssertEqual(scheduler.nextAction(), .detect(generation: 0))
        XCTAssertTrue(scheduler.finish(generation: 0))
    }

    func testSlowDetectionIncreasesN() {
        let next = VisionFaceTrackingProvider.adaptiveFramesPerDetection(
            current: 1,
            detectionDuration: 0.05,
            thermalState: .nominal,
            frameRate: 30,
            minimum: 1,
            maximum: 4
        )
        XCTAssertEqual(next, 2)
    }

    func testFastDetectionDecreasesN() {
        let next = VisionFaceTrackingProvider.adaptiveFramesPerDetection(
            current: 3,
            detectionDuration: 0.001,
            thermalState: .nominal,
            frameRate: 30,
            minimum: 1,
            maximum: 4
        )
        XCTAssertEqual(next, 2)
    }

    func testThermalStateRaisesN() {
        let serious = VisionFaceTrackingProvider.adaptiveFramesPerDetection(
            current: 1,
            detectionDuration: 0.001,
            thermalState: .serious,
            frameRate: 30,
            minimum: 1,
            maximum: 4
        )
        XCTAssertGreaterThanOrEqual(serious, 2)

        let critical = VisionFaceTrackingProvider.adaptiveFramesPerDetection(
            current: 1,
            detectionDuration: 0.001,
            thermalState: .critical,
            frameRate: 30,
            minimum: 1,
            maximum: 4
        )
        XCTAssertEqual(critical, 4)
    }

    func testAdaptiveClampsToRange() {
        let next = VisionFaceTrackingProvider.adaptiveFramesPerDetection(
            current: 10,
            detectionDuration: 0.05,
            thermalState: .nominal,
            frameRate: 30,
            minimum: 2,
            maximum: 4
        )
        XCTAssertEqual(next, 4)
    }
}
