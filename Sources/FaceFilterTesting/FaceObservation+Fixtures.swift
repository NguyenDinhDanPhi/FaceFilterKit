//
//  FaceObservation+Fixtures.swift
//  FaceFilterTesting
//

import CoreGraphics
import CoreMedia
import Foundation
import FaceFilterCore

public extension FaceObservation {

    /// Khuôn mặt giả đối xứng quanh hai con ngươi.
    ///
    /// Các landmark khác được đặt theo đơn vị khoảng cách hai mắt, xoay theo
    /// `roll` quanh trung điểm hai mắt. Dùng cho unit test placement/sticker.
    static func fixture(id: FaceID = FaceID(1),
                        leftPupil: CGPoint = CGPoint(x: 300, y: 500),
                        rightPupil: CGPoint = CGPoint(x: 420, y: 500),
                        roll: Double = 0,
                        yaw: Double = 0,
                        pitch: Double = 0,
                        confidence: Float = 1,
                        presence: Float = 1,
                        trackedDuration: TimeInterval = 0) -> FaceObservation {
        let eyeMid = FaceGeometry.midpoint(leftPupil, rightPupil)
        let eyeDistance = max(FaceGeometry.distance(leftPupil, rightPupil), 1)

        func point(_ dx: CGFloat, _ dy: CGFloat) -> CGPoint {
            FaceGeometry.point(from: eyeMid,
                               dx: dx,
                               dy: dy,
                               roll: roll,
                               eyeDistance: eyeDistance)
        }

        var landmarks = FaceLandmarks(points: [
            .leftPupil: leftPupil,
            .rightPupil: rightPupil,
            .leftEye: point(-0.5, 0),
            .rightEye: point(0.5, 0),
            .noseTip: point(0, -0.85),
            .noseBase: point(0, -1.0),
            .upperLip: point(0, -1.35),
            .lowerLip: point(0, -1.6),
            .mouthCenter: point(0, -1.5),
            .mouthLeft: point(-0.55, -1.5),
            .mouthRight: point(0.55, -1.5),
            .chin: point(0, -2.1),
            .leftEyebrow: point(-0.5, 0.45),
            .rightEyebrow: point(0.5, 0.45),
        ])
        landmarks.setRegion([point(-0.2, -1.45),
                             point(0, -1.5),
                             point(0.2, -1.45)],
                            for: FaceLandmark("outerLips"))

        let box = CGRect(x: eyeMid.x - eyeDistance * 1.4,
                         y: eyeMid.y - eyeDistance * 0.9,
                         width: eyeDistance * 2.8,
                         height: eyeDistance * 3.4)

        return FaceObservation(id: id,
                               boundingBox: box,
                               landmarks: landmarks,
                               pose: FacePose(roll: roll, yaw: yaw, pitch: pitch),
                               confidence: confidence,
                               presence: presence,
                               trackedDuration: trackedDuration)
    }
}

public extension FaceTrackingResult {

    static func fixture(faces: [FaceObservation] = [.fixture()],
                        frameSize: CGSize = CGSize(width: 720, height: 1280),
                        timestamp: CMTime = .zero) -> FaceTrackingResult {
        FaceTrackingResult(timestamp: timestamp, frameSize: frameSize, faces: faces)
    }
}

public extension FilterContext {

    static func fixture(frameSize: CGSize = CGSize(width: 720, height: 1280),
                        faces: [FaceObservation] = [.fixture()],
                        timestamp: CMTime = .zero,
                        deltaTime: TimeInterval = 1.0 / 30.0,
                        cameraPosition: CameraPosition? = .front) -> FilterContext {
        FilterContext(frameSize: frameSize,
                      timestamp: timestamp,
                      deltaTime: deltaTime,
                      cameraPosition: cameraPosition,
                      faces: faces)
    }
}
