//
//  MatcherTests.swift
//  FaceFilterCoreTests
//

import CoreGraphics
import XCTest
import FaceFilterTesting
@testable import FaceFilterCore

final class FaceTrackMatcherTests: XCTestCase {

    private func face(_ box: CGRect) -> FaceObservation {
        FaceObservation(id: FaceID(0), boundingBox: box)
    }

    func testIntersectionOverUnion() {
        let a = CGRect(x: 0, y: 0, width: 100, height: 100)
        XCTAssertEqual(FaceTrackMatcher.intersectionOverUnion(a, a), 1, accuracy: 1e-9)
        XCTAssertEqual(FaceTrackMatcher.intersectionOverUnion(a, CGRect(x: 500, y: 500, width: 100, height: 100)),
                       0,
                       accuracy: 1e-9)
        XCTAssertEqual(FaceTrackMatcher.intersectionOverUnion(a, CGRect(x: 50, y: 0, width: 100, height: 100)),
                       1.0 / 3.0,
                       accuracy: 1e-9)
        XCTAssertEqual(FaceTrackMatcher.intersectionOverUnion(.zero, a), 0, accuracy: 1e-9)
    }

    func testSameFaceKeepsID() {
        let matcher = FaceTrackMatcher()
        let box = CGRect(x: 100, y: 100, width: 100, height: 100)

        let first = matcher.assignIDs(to: [face(box)], at: 0)
        XCTAssertEqual(first.first?.id, FaceID(1))
        XCTAssertEqual(first.first?.trackedDuration, 0)

        let second = matcher.assignIDs(to: [face(box)], at: 1.5)
        XCTAssertEqual(second.first?.id, FaceID(1))
        XCTAssertEqual(second.first?.trackedDuration ?? 0, 1.5, accuracy: 1e-9)
    }

    func testMovedFaceGetsNewID() {
        let matcher = FaceTrackMatcher()
        _ = matcher.assignIDs(to: [face(CGRect(x: 0, y: 0, width: 100, height: 100))], at: 0)
        let moved = matcher.assignIDs(to: [face(CGRect(x: 500, y: 500, width: 100, height: 100))], at: 1)
        XCTAssertEqual(moved.first?.id, FaceID(2))
    }

    func testIDsFollowFacesWhenOrderChanges() {
        let matcher = FaceTrackMatcher()
        let a = CGRect(x: 0, y: 0, width: 100, height: 100)
        let b = CGRect(x: 300, y: 0, width: 100, height: 100)

        let first = matcher.assignIDs(to: [face(a), face(b)], at: 0)
        XCTAssertEqual(first.map(\.id), [FaceID(1), FaceID(2)])

        let second = matcher.assignIDs(to: [face(b), face(a)], at: 1)
        XCTAssertEqual(second.map(\.id), [FaceID(2), FaceID(1)])
    }

    func testLostTrackKeepsIDWithinThreshold() {
        let matcher = FaceTrackMatcher()
        let box = CGRect(x: 0, y: 0, width: 100, height: 100)
        _ = matcher.assignIDs(to: [face(box)], at: 0)
        for step in 1...3 {
            _ = matcher.assignIDs(to: [], at: Double(step))
        }
        let returned = matcher.assignIDs(to: [face(box)], at: 4)
        XCTAssertEqual(returned.first?.id, FaceID(1))
    }

    func testLostTrackIsDroppedAfterThreshold() {
        let matcher = FaceTrackMatcher(configuration: .init(minimumIoU: 0.3, maximumMissedFrames: 1))
        let box = CGRect(x: 0, y: 0, width: 100, height: 100)
        _ = matcher.assignIDs(to: [face(box)], at: 0)
        _ = matcher.assignIDs(to: [], at: 1)
        XCTAssertEqual(matcher.trackedFaceCount, 1)
        _ = matcher.assignIDs(to: [], at: 2)
        XCTAssertEqual(matcher.trackedFaceCount, 0)

        let returned = matcher.assignIDs(to: [face(box)], at: 3)
        XCTAssertEqual(returned.first?.id, FaceID(2))
    }

    func testResetRestartsIDs() {
        let matcher = FaceTrackMatcher()
        _ = matcher.assignIDs(to: [face(CGRect(x: 0, y: 0, width: 100, height: 100))], at: 0)
        matcher.reset()
        XCTAssertEqual(matcher.trackedFaceCount, 0)
        let after = matcher.assignIDs(to: [face(CGRect(x: 300, y: 300, width: 100, height: 100))], at: 1)
        XCTAssertEqual(after.first?.id, FaceID(1))
    }
}
