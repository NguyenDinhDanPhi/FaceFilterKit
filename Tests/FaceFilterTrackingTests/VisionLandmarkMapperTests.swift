//
//  VisionLandmarkMapperTests.swift
//  FaceFilterTrackingTests
//

import CoreGraphics
import Vision
import XCTest
import FaceFilterCore
@testable import FaceFilterTracking

final class VisionLandmarkMapperTests: XCTestCase {

    func testBoundingBoxFlipsToTopLeftPixelSpace() {
        let observation = VNFaceObservation(
            requestRevision: 3,
            boundingBox: CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.25),
            roll: NSNumber(value: 0.3),
            yaw: NSNumber(value: 0.2),
            pitch: NSNumber(value: 0.1)
        )

        let face = VisionLandmarkMapper.observation(
            from: observation,
            id: FaceID(7),
            frameSize: CGSize(width: 400, height: 800)
        )

        XCTAssertEqual(face.id, FaceID(7))
        XCTAssertEqual(face.boundingBox.minX, 100, accuracy: 0.001)
        XCTAssertEqual(face.boundingBox.minY, (1 - 0.75) * 800, accuracy: 0.001)
        XCTAssertEqual(face.boundingBox.width, 200, accuracy: 0.001)
        XCTAssertEqual(face.boundingBox.height, 200, accuracy: 0.001)
        XCTAssertEqual(face.confidence, 1, accuracy: 0.001)
        XCTAssertEqual(face.presence, 1, accuracy: 0.001)
        XCTAssertTrue(face.landmarks.isEmpty)

        // Không có landmark mắt → fallback Vision roll, đổi sang quy ước
        // dương = chiều kim đồng hồ.
        XCTAssertEqual(face.pose.roll, -0.3, accuracy: 1e-6)
        XCTAssertEqual(face.pose.yaw, 0.2, accuracy: 1e-6)
        XCTAssertEqual(face.pose.pitch, -0.1, accuracy: 1e-6)
    }

    func testPoseSignMapping() {
        let pose = VisionLandmarkMapper.facePose(rawYaw: 0.4, rawPitch: 0.25, roll: 0.1)
        XCTAssertEqual(pose.yaw, 0.4, accuracy: 1e-6)
        XCTAssertEqual(pose.pitch, -0.25, accuracy: 1e-6)
        XCTAssertEqual(pose.roll, 0.1, accuracy: 1e-6)
    }

    func testPoseRollNormalization() {
        let pose = VisionLandmarkMapper.facePose(rawYaw: 0, rawPitch: 0, roll: 3 * Double.pi)
        XCTAssertEqual(pose.roll, -Double.pi, accuracy: 1e-6)
    }

    func testObservationsAssignSequentialIDs() {
        let first = VNFaceObservation(boundingBox: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2))
        let second = VNFaceObservation(boundingBox: CGRect(x: 0.5, y: 0.5, width: 0.2, height: 0.2))

        let faces = VisionLandmarkMapper.observations(
            from: [first, second],
            frameSize: CGSize(width: 100, height: 200)
        )

        XCTAssertEqual(faces.map(\.id), [FaceID(1), FaceID(2)])
    }
}
