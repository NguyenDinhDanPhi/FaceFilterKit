//
//  ModelTests.swift
//  FaceFilterCoreTests
//

import CoreGraphics
import CoreMedia
import XCTest
import FaceFilterTesting
@testable import FaceFilterCore

final class ModelTests: XCTestCase {

    func testVideoFrameMetadata() {
        let frame = VideoFrame.fixture(width: 640, height: 480,
                                       timestamp: CMTime(value: 1, timescale: 30),
                                       cameraPosition: .front)

        XCTAssertEqual(frame.size, CGSize(width: 640, height: 480))
        XCTAssertEqual(frame.width, 640)
        XCTAssertEqual(frame.height, 480)
        XCTAssertEqual(frame.aspectRatio, 640.0 / 480.0, accuracy: 0.0001)
        XCTAssertEqual(frame.orientation, .up)
        XCTAssertTrue(frame.isUpright)
        XCTAssertEqual(frame.cameraPosition, .front)

        let copy = frame.with(timestamp: CMTime(value: 2, timescale: 30))
        XCTAssertTrue(copy.pixelBuffer === frame.pixelBuffer)
        XCTAssertEqual(CMTimeGetSeconds(copy.timestamp), 2.0 / 30.0, accuracy: 0.0001)
        XCTAssertEqual(copy.cameraPosition, .front)
    }

    func testCameraPositionCodable() throws {
        let data = try JSONEncoder().encode(CameraPosition.back)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "\"back\"")
        XCTAssertEqual(try JSONDecoder().decode(CameraPosition.self, from: data), .back)

        let custom = CameraPosition(rawValue: "usb")
        XCTAssertEqual(custom.rawValue, "usb")
        XCTAssertNotEqual(custom, .front)
    }

    func testFaceIDCodable() throws {
        let data = try JSONEncoder().encode(FaceID(7))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "7")
        XCTAssertEqual(try JSONDecoder().decode(FaceID.self, from: data), FaceID(7))
        XCTAssertEqual(FaceID(7).description, "face#7")
    }

    func testFaceLandmarkCodableAndLiteral() throws {
        let landmark: FaceLandmark = "leftPupil"
        XCTAssertEqual(landmark, .leftPupil)
        XCTAssertEqual(landmark.rawValue, "leftPupil")

        let data = try JSONEncoder().encode(FaceLandmark.leftEyebrow)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "\"leftEyebrow\"")
        XCTAssertEqual(try JSONDecoder().decode(FaceLandmark.self, from: data), .leftEyebrow)
    }

    func testFaceLandmarksAccess() {
        let landmarks = FaceLandmarks(points: [.noseTip: CGPoint(x: 1, y: 2)])
        XCTAssertEqual(landmarks[.noseTip], CGPoint(x: 1, y: 2))
        XCTAssertNil(landmarks[.chin])
        XCTAssertTrue(landmarks.region(.mouthCenter).isEmpty)
        XCTAssertFalse(landmarks.isEmpty)

        let withRegion = landmarks.withRegion([.zero, CGPoint(x: 1, y: 1)], for: .mouthCenter)
        XCTAssertEqual(withRegion.region(.mouthCenter).count, 2)
        XCTAssertEqual(withRegion[.noseTip], CGPoint(x: 1, y: 2))

        var mutable = landmarks
        mutable.setPoint(CGPoint(x: 5, y: 6), for: .chin)
        mutable.setRegion([.zero], for: .chin)
        XCTAssertEqual(mutable[.chin], CGPoint(x: 5, y: 6))
        XCTAssertEqual(mutable.region(.chin).count, 1)
    }

    func testFaceObservationEyeDistance() {
        let face = FaceObservation.fixture()
        XCTAssertEqual(face.eyeDistance, 120, accuracy: 0.001)
        XCTAssertEqual(face.faceSize, face.boundingBox.size)

        let pupils = FaceObservation(id: FaceID(1),
                                     boundingBox: CGRect(x: 0, y: 0, width: 400, height: 400),
                                     landmarks: FaceLandmarks(points: [.leftPupil: CGPoint(x: 100, y: 200),
                                                                       .rightPupil: CGPoint(x: 300, y: 200)]))
        XCTAssertEqual(pupils.eyeDistance, 200, accuracy: 0.001)

        let eyesOnly = FaceObservation(id: FaceID(2),
                                       boundingBox: CGRect(x: 0, y: 0, width: 400, height: 400),
                                       landmarks: FaceLandmarks(points: [.leftEye: CGPoint(x: 100, y: 200),
                                                                         .rightEye: CGPoint(x: 200, y: 200)]))
        XCTAssertEqual(eyesOnly.eyeDistance, 100, accuracy: 0.001)

        let empty = FaceObservation(id: FaceID(3),
                                    boundingBox: CGRect(x: 0, y: 0, width: 280, height: 400))
        XCTAssertEqual(empty.eyeDistance, 100, accuracy: 0.001)
    }

    func testFaceObservationCopy() {
        let face = FaceObservation.fixture(id: FaceID(3), presence: 0.25, trackedDuration: 2)
        let copy = face.with(presence: 0.75, trackedDuration: 3)
        XCTAssertEqual(copy.id, FaceID(3))
        XCTAssertEqual(copy.presence, 0.75)
        XCTAssertEqual(copy.trackedDuration, 3)
        XCTAssertEqual(copy.boundingBox, face.boundingBox)
        XCTAssertEqual(copy.landmarks, face.landmarks)
    }

    func testFaceAnchors() {
        let face = FaceObservation.fixture()

        XCTAssertEqual(FaceAnchor.eyesCenter.point(on: face)!.x, 360, accuracy: 0.001)
        XCTAssertEqual(FaceAnchor.eyesCenter.point(on: face)!.y, 500, accuracy: 0.001)

        // Giữa noseBase (y=620) và upperLip (y=662).
        XCTAssertEqual(FaceAnchor.upperLip.point(on: face)!.y, 641, accuracy: 0.001)
        XCTAssertEqual(FaceAnchor.noseTip.point(on: face)!.y, 602, accuracy: 0.001)
        XCTAssertEqual(FaceAnchor.chin.point(on: face)!.y, 752, accuracy: 0.001)
        XCTAssertEqual(FaceAnchor.mouthCenter.point(on: face)!.y, 680, accuracy: 0.001)

        // Lông mày y=446, forehead lên thêm 0.3 * 120 = 36.
        XCTAssertEqual(FaceAnchor.forehead.point(on: face)!.y, 410, accuracy: 0.001)

        let eyebrow = FaceAnchor.landmark(.leftEyebrow).point(on: face)!
        XCTAssertEqual(eyebrow.x, 300, accuracy: 0.001)
        XCTAssertEqual(eyebrow.y, 446, accuracy: 0.001)

        let custom = FaceAnchor.custom(id: "custom") { observation in
            observation.landmarks[.mouthLeft]
        }
        XCTAssertEqual(custom.point(on: face)?.x ?? -1, 294, accuracy: 0.001)
    }

    func testAnchorsFallBackAndReturnNil() {
        let onlyEyes = FaceObservation(id: FaceID(1),
                                       boundingBox: CGRect(x: 100, y: 100, width: 200, height: 300),
                                       landmarks: FaceLandmarks(points: [.leftEye: CGPoint(x: 150, y: 200),
                                                                         .rightEye: CGPoint(x: 250, y: 200)]))
        XCTAssertEqual(FaceAnchor.eyesCenter.point(on: onlyEyes)!.x, 200, accuracy: 0.001)
        // Không có lông mày → eyesCenter + 0.95 * eyeDistance lên trên.
        XCTAssertEqual(FaceAnchor.forehead.point(on: onlyEyes)!.y, 105, accuracy: 0.001)
        XCTAssertNil(FaceAnchor.upperLip.point(on: onlyEyes))
        XCTAssertNil(FaceAnchor.noseTip.point(on: onlyEyes))

        let empty = FaceObservation(id: FaceID(2), boundingBox: .zero)
        XCTAssertNil(FaceAnchor.eyesCenter.point(on: empty))
        XCTAssertNil(FaceAnchor.forehead.point(on: empty))
        XCTAssertNil(FaceAnchor.chin.point(on: empty))
    }

    func testFacePoseDefaults() {
        XCTAssertEqual(FacePose.zero, FacePose(roll: 0, yaw: 0, pitch: 0))
        XCTAssertEqual(FacePose(roll: 1).roll, 1)
        XCTAssertEqual(FacePose(roll: 1).yaw, 0)
    }

    func testFaceFilterErrorDescription() {
        let error = FaceFilterError(.duplicateFilterID, "Trùng ID")
        XCTAssertEqual(error.code, .duplicateFilterID)
        XCTAssertEqual(error.message, "Trùng ID")
        XCTAssertEqual(error.errorDescription, "Trùng ID")
        XCTAssertTrue(error.description.contains("duplicateFilterID"))

        let empty = FaceFilterError(.unsupported)
        XCTAssertEqual(empty.errorDescription, "unsupported")
    }
}
