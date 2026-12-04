//
//  FaceFilterKitTests.swift
//  FaceFilterKitTests
//

import XCTest
import FaceFilterKit
import FaceFilterTesting

final class FaceFilterKitSmokeTests: XCTestCase {
    func testUmbrellaExportsCore() {
        // `@_exported import FaceFilterCore` trong target umbrella.
        let id: FaceFilterID = "com.example.smoke"
        XCTAssertEqual(id.rawValue, "com.example.smoke")

        let registry = FilterRegistry()
        XCTAssertTrue(registry.activeFilterIDs.isEmpty)
    }

    func testTestingFixturesAreAvailable() {
        let face = FaceObservation.fixture()
        XCTAssertEqual(face.eyeDistance, 120, accuracy: 0.001)
        XCTAssertEqual(FaceTrackingResult.fixture(faces: [face]).faces.count, 1)
    }
}
