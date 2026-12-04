//
//  SmoothingTests.swift
//  FaceFilterCoreTests
//

import XCTest
import FaceFilterTesting
@testable import FaceFilterCore

final class OneEuroFilterTests: XCTestCase {

    func testFirstValuePassesThrough() {
        var filter = OneEuroFilter(minCutoff: 1, beta: 0, derivativeCutoff: 1)
        XCTAssertEqual(filter.filter(5, at: 0), 5, accuracy: 1e-9)
        XCTAssertEqual(filter.value, 5)
    }

    func testStepResponseConverges() {
        var filter = OneEuroFilter(minCutoff: 1, beta: 0, derivativeCutoff: 1)
        _ = filter.filter(0, at: 0)
        for step in 1...120 {
            _ = filter.filter(10, at: Double(step) / 30)
        }
        XCTAssertEqual(filter.value ?? 0, 10, accuracy: 0.5)
    }

    func testJitterIsReduced() {
        var filter = OneEuroFilter(minCutoff: 0.5, beta: 0, derivativeCutoff: 1)
        var outputs: [Double] = []
        for step in 0..<120 {
            let value: Double = step.isMultiple(of: 2) ? 0 : 10
            outputs.append(filter.filter(value, at: Double(step) / 30))
        }
        let tail = outputs.suffix(20)
        let range = (tail.max() ?? 0) - (tail.min() ?? 0)
        XCTAssertLessThan(range, 5)
    }

    func testDuplicateTimestampKeepsValue() {
        var filter = OneEuroFilter()
        _ = filter.filter(0, at: 1)
        let second = filter.filter(100, at: 1)
        XCTAssertEqual(second, 0, accuracy: 1e-9)
    }

    func testNonFiniteValueIgnored() {
        var filter = OneEuroFilter()
        _ = filter.filter(3, at: 0)
        XCTAssertEqual(filter.filter(.nan, at: 1.0 / 30), 3, accuracy: 1e-9)
    }

    func testReset() {
        var filter = OneEuroFilter()
        _ = filter.filter(100, at: 0)
        filter.reset()
        XCTAssertNil(filter.value)
        XCTAssertEqual(filter.filter(1, at: 1), 1, accuracy: 1e-9)
    }

    func testAlphaEdges() {
        XCTAssertEqual(OneEuroFilter.alpha(cutoff: 0, dt: 0.1), 1, accuracy: 1e-12)
        XCTAssertEqual(OneEuroFilter.alpha(cutoff: 1, dt: 0), 1, accuracy: 1e-12)
        XCTAssertEqual(OneEuroFilter.alpha(cutoff: 1, dt: 1.0 / 30),
                       1 / (1 + (1 / (2 * Double.pi)) / (1.0 / 30)),
                       accuracy: 1e-12)
    }
}

final class LandmarkSmootherTests: XCTestCase {

    func testNoneModePassesThrough() {
        let smoother = LandmarkSmoother(configuration: .none)
        let face = FaceObservation.fixture(presence: 0.5)
        XCTAssertEqual(smoother.smooth(face, at: 0), face)
    }

    func testPointsAndRegionsArePreserved() {
        let smoother = LandmarkSmoother()
        let face = FaceObservation.fixture()
        var smoothed: FaceObservation?
        for step in 0...10 {
            smoothed = smoother.smooth(face, at: Double(step) / 30)
        }
        XCTAssertNotNil(smoothed)
        XCTAssertEqual(smoothed!.landmarks.points.count, face.landmarks.points.count)
        XCTAssertEqual(smoothed!.landmarks.region(FaceLandmark("outerLips")).count, 3)
        XCTAssertEqual(smoothed!.landmarks[.noseTip]!.x, face.landmarks[.noseTip]!.x, accuracy: 0.5)
        XCTAssertEqual(smoothed!.presence, face.presence)
        XCTAssertEqual(smoothed!.confidence, face.confidence)
    }

    func testAngleUnwrapAcrossPi() {
        let smoother = LandmarkSmoother()
        let first = FaceObservation.fixture(roll: 3.0)
        _ = smoother.smooth(first, at: 0)

        // Raw roll nhảy từ 3.0 sang -3.0 (tương đương 3.28 rad) → không được
        // kéo về -3.0.
        let second = FaceObservation.fixture(roll: -3.0)
        let smoothed = smoother.smooth(second, at: 1.0 / 30)
        XCTAssertGreaterThan(smoothed.pose.roll, 3.0)
        XCTAssertLessThan(smoothed.pose.roll, Double.pi)
    }

    func testTwoFacesKeepSeparateState() {
        let smoother = LandmarkSmoother()
        let a = FaceObservation.fixture(id: FaceID(1), leftPupil: CGPoint(x: 100, y: 100),
                                        rightPupil: CGPoint(x: 200, y: 100))
        let b = FaceObservation.fixture(id: FaceID(2), leftPupil: CGPoint(x: 400, y: 600),
                                        rightPupil: CGPoint(x: 500, y: 600))
        _ = smoother.smooth([a, b], at: 0)
        let both = smoother.smooth([a, b], at: 1.0 / 30)
        XCTAssertEqual(both.count, 2)
        XCTAssertEqual(both[0].id, FaceID(1))
        XCTAssertEqual(both[1].id, FaceID(2))
        XCTAssertLessThan(both[0].landmarks[.leftPupil]!.x, 200)
        XCTAssertGreaterThan(both[1].landmarks[.leftPupil]!.x, 399)
    }

    func testResetDropsState() {
        let smoother = LandmarkSmoother()
        let face = FaceObservation.fixture()
        _ = smoother.smooth(face, at: 0)
        smoother.reset()
        let after = smoother.smooth(face, at: 5)
        XCTAssertEqual(after.landmarks[.leftPupil]!.x, face.landmarks[.leftPupil]!.x, accuracy: 1e-9)
    }
}

final class FacePresenceTests: XCTestCase {

    private func configuration() -> SmoothingConfiguration {
        SmoothingConfiguration(mode: .none, lostFaceGracePeriod: 0.3, fadeDuration: 0.2)
    }

    func testFadeIn() {
        let presence = FacePresence(configuration: configuration())
        let face = FaceObservation.fixture(presence: 1)

        XCTAssertEqual(presence.update(faces: [face], at: 0).first!.presence, 0, accuracy: 1e-6)
        XCTAssertEqual(presence.update(faces: [face], at: 0.1).first!.presence, 0.5, accuracy: 1e-6)
        XCTAssertEqual(presence.update(faces: [face], at: 0.2).first!.presence, 1.0, accuracy: 1e-6)
        XCTAssertEqual(presence.update(faces: [face], at: 0.3).first!.presence, 1.0, accuracy: 1e-6)
    }

    func testTrackedDuration() {
        let presence = FacePresence(configuration: configuration())
        let face = FaceObservation.fixture()
        _ = presence.update(faces: [face], at: 10)
        let result = presence.update(faces: [face], at: 12)
        XCTAssertEqual(result.first!.trackedDuration, 2, accuracy: 1e-6)
    }

    func testGraceHoldThenFadeOut() {
        let presence = FacePresence(configuration: configuration())
        let face = FaceObservation.fixture()
        _ = presence.update(faces: [face], at: 0)   // lastSeen = 0
        _ = presence.update(faces: [face], at: 0.2) // presence = 1

        // Trong grace (0.3s): vẫn giữ presence 1.
        let held = presence.update(faces: [], at: 0.4)
        XCTAssertEqual(held.count, 1)
        XCTAssertEqual(held.first!.presence, 1, accuracy: 1e-6)

        // Sau grace 0.1s trong fade 0.2s → presence 0.5.
        let fading = presence.update(faces: [], at: 0.6)
        XCTAssertEqual(fading.count, 1)
        XCTAssertEqual(fading.first!.presence, 0.5, accuracy: 1e-6)

        // Hết fade → bỏ mặt.
        let gone = presence.update(faces: [], at: 0.8)
        XCTAssertTrue(gone.isEmpty)
    }

    func testReappearDuringFadeRecovers() {
        let presence = FacePresence(configuration: configuration())
        let face = FaceObservation.fixture()
        _ = presence.update(faces: [face], at: 0)
        _ = presence.update(faces: [face], at: 0.2)
        _ = presence.update(faces: [], at: 0.6) // đang fade, presence 0.5
        let recovered = presence.update(faces: [face], at: 0.7)
        XCTAssertEqual(recovered.first!.presence, 1.0, accuracy: 1e-6)
    }

    func testNoneConfigurationIsImmediate() {
        let presence = FacePresence(configuration: .none)
        let face = FaceObservation.fixture()
        XCTAssertEqual(presence.update(faces: [face], at: 0).first!.presence, 1, accuracy: 1e-6)
        XCTAssertTrue(presence.update(faces: [], at: 0.01).isEmpty)
    }
}
