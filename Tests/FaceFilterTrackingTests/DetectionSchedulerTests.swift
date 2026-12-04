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
