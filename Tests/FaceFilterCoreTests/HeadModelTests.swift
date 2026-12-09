//
//  HeadModelTests.swift
//  FaceFilterCoreTests
//

import CoreGraphics
import simd
import XCTest
@testable import FaceFilterCore

/// Sinh khuôn mặt giả từ một head pose đã biết, để kiểm bộ khớp.
enum SyntheticHead {

    static let frameSize = CGSize(width: 720, height: 1280)

    struct Noise {
        var state: UInt64 = 0x9E3779B97F4A7C15
        mutating func next() -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            let unit = Double(state >> 11) / Double(1 << 53)
            return CGFloat(unit * 2 - 1)
        }
    }

    static func pose(yaw: Double, pitch: Double = 0, roll: Double = 0,
                     depth: Float = 0.5,
                     center: CGPoint = CGPoint(x: 360, y: 600),
                     model: HeadModel = .standard) -> HeadPose {
        let camera = FaceCamera(frameSize: frameSize)
        let rotation = HeadPose.rotation(from: FacePose(roll: roll, yaw: yaw, pitch: pitch))
        return HeadPose(rotation: rotation,
                        translation: camera.unproject(center, depth: depth),
                        camera: camera,
                        model: model)
    }

    /// Landmark giống bố cục Vision: điểm có tên + vùng contour.
    static func face(from pose: HeadPose,
                     noise pixels: CGFloat = 0,
                     farNoise: CGFloat = 0,
                     mirrored: Bool = false,
                     id: FaceID = FaceID(rawValue: 1)) -> FaceObservation {
        var rng = Noise()
        let model = pose.model
        func p(_ local: SIMD3<Float>) -> CGPoint {
            var point = pose.project(local)
            let visible = HeadPoseSolver.visibility(rotation: pose.rotation,
                                                    translation: pose.translation,
                                                    local: local,
                                                    normal: simd_normalize(local - SIMD3<Float>(0, 10, -80) / 63))
            let amount = visible > 0.5 ? pixels : farNoise
            point.x += rng.next() * amount
            point.y += rng.next() * amount
            if mirrored { point.x = frameSize.width - point.x }
            return point
        }
        func m(_ point: HeadModel.Point) -> SIMD3<Float> { model.position(point) }
        func eye(_ outer: HeadModel.Point, _ inner: HeadModel.Point) -> [CGPoint] {
            let a = m(outer), b = m(inner)
            let mid = (a + b) / 2
            return [p(a), p(mid + SIMD3<Float>(0, 0.06, 0.04)), p(b), p(mid + SIMD3<Float>(0, -0.06, 0.04))]
        }
        func brow(_ outer: HeadModel.Point, _ mid: HeadModel.Point) -> [CGPoint] {
            [p(m(outer)), p(m(mid)), p(2 * m(mid) - m(outer))]
        }

        var points: [FaceLandmark: CGPoint] = [:]
        points[.leftPupil] = p(m(.leftPupil))
        points[.rightPupil] = p(m(.rightPupil))
        points[.leftEye] = points[.leftPupil]
        points[.rightEye] = points[.rightPupil]
        points[.leftEyebrow] = p(m(.leftBrow))
        points[.rightEyebrow] = p(m(.rightBrow))
        points[.noseTip] = p(m(.noseTip))
        points[.upperLip] = p(m(.upperLip))
        points[.lowerLip] = p(m(.lowerLip))
        points[.mouthCenter] = p((m(.upperLip) + m(.lowerLip)) / 2)
        points[.mouthLeft] = p(m(.mouthLeft))
        points[.mouthRight] = p(m(.mouthRight))
        points[.chin] = p(m(.chin))

        var regions: [FaceLandmark: [CGPoint]] = [:]
        regions[.leftEyeContour] = eye(.leftEyeOuter, .leftEyeInner)
        regions[.rightEyeContour] = eye(.rightEyeOuter, .rightEyeInner)
        regions[.leftEyebrowContour] = brow(.leftBrowOuter, .leftBrow)
        regions[.rightEyebrowContour] = brow(.rightBrowOuter, .rightBrow)
        regions[.noseCrest] = [p(m(.noseBridge)), p((m(.noseBridge) + m(.noseTip)) / 2)]
        regions[.noseContour] = [p(m(.leftAlar)), p(SIMD3<Float>(0, -46, 15) / 63), p(m(.rightAlar))]
        regions[.outerLips] = [p(m(.mouthLeft)), p(m(.upperLip)), p(m(.mouthRight)), p(m(.lowerLip))]

        let all = Array(points.values)
        let xs = all.map(\.x), ys = all.map(\.y)
        let box = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
        var angles = pose.eulerAngles
        if mirrored {
            angles.yaw = -angles.yaw
            angles.roll = -angles.roll
        }
        return FaceObservation(id: id,
                               boundingBox: box,
                               landmarks: FaceLandmarks(points: points, regions: regions),
                               pose: angles)
    }
}

final class HeadModelTests: XCTestCase {

    private func degrees(_ radians: Double) -> Double { radians * 180 / .pi }

    func testEulerRoundTrip() {
        for roll in [-0.4, 0, 0.3] {
            for yaw in [-1.1, -0.3, 0, 0.5, 1.2] {
                for pitch in [-0.5, 0, 0.4] {
                    let pose = FacePose(roll: roll, yaw: yaw, pitch: pitch)
                    let back = HeadPose.angles(of: HeadPose.rotation(from: pose))
                    XCTAssertEqual(back.roll, roll, accuracy: 1e-4)
                    XCTAssertEqual(back.yaw, yaw, accuracy: 1e-4)
                    XCTAssertEqual(back.pitch, pitch, accuracy: 1e-4)
                }
            }
        }
    }

    func testYawPositiveMovesNoseToImageRight() {
        let pose = SyntheticHead.pose(yaw: 0.5)
        let nose = pose.project(.noseTip)
        let eyes = pose.project(.zero)
        XCTAssertGreaterThan(nose.x, eyes.x)
    }

    func testCameraMatchesUnproject() {
        let camera = FaceCamera(frameSize: SyntheticHead.frameSize)
        let point = CGPoint(x: 123, y: 987)
        let back = camera.project(camera.unproject(point, depth: 0.7))
        XCTAssertEqual(back.x, point.x, accuracy: 1e-3)
        XCTAssertEqual(back.y, point.y, accuracy: 1e-3)
    }

    func testFitRecoversPoseAcrossYaw() {
        for yawDegrees in stride(from: -70.0, through: 70.0, by: 10) {
            for pitchDegrees in [-20.0, 0, 20] {
                let truth = SyntheticHead.pose(yaw: yawDegrees * .pi / 180,
                                               pitch: pitchDegrees * .pi / 180,
                                               roll: 0.15)
                let face = SyntheticHead.face(from: truth, noise: 1.5, farNoise: 6)
                let fitted = HeadModelFitter.fitOnce([face], frameSize: SyntheticHead.frameSize)[0]
                guard let head = fitted.head else {
                    XCTFail("Không khớp được yaw \(yawDegrees) pitch \(pitchDegrees)")
                    continue
                }
                // Tới 60° phải chính xác; 70° là giới hạn của landmark phía xa.
                let tolerance = abs(yawDegrees) <= 60 ? 3.0 : 10.0
                let topTolerance: CGFloat = abs(yawDegrees) <= 60 ? 0.08 : 0.15
                let angles = head.eulerAngles
                XCTAssertEqual(degrees(angles.yaw), yawDegrees, accuracy: tolerance,
                               "yaw \(yawDegrees) pitch \(pitchDegrees)")
                XCTAssertEqual(degrees(angles.pitch), pitchDegrees, accuracy: tolerance,
                               "yaw \(yawDegrees) pitch \(pitchDegrees)")
                let depthTruth = -truth.translation.z
                XCTAssertEqual(-head.translation.z, depthTruth, accuracy: depthTruth * 0.05,
                               "yaw \(yawDegrees) pitch \(pitchDegrees)")

                let scale = truth.pixelsPerUnit()
                let top = head.project(.headTop)
                let topTruth = truth.project(.headTop)
                XCTAssertLessThan(FaceGeometry.distance(top, topTruth), scale * topTolerance,
                                  "headTop yaw \(yawDegrees) pitch \(pitchDegrees)")
            }
        }
    }

    func testFaceScaleStableWhileEyeDistanceShrinks() {
        var scales: [CGFloat] = []
        var eyeDistances: [CGFloat] = []
        for yawDegrees in stride(from: -60.0, through: 60.0, by: 15) {
            let truth = SyntheticHead.pose(yaw: yawDegrees * .pi / 180)
            let face = SyntheticHead.face(from: truth, noise: 1, farNoise: 4)
            let fitted = HeadModelFitter.fitOnce([face], frameSize: SyntheticHead.frameSize)[0]
            XCTAssertNotNil(fitted.head)
            scales.append(fitted.faceScale)
            eyeDistances.append(face.eyeDistance)
        }
        let spread = (scales.max()! - scales.min()!) / scales.max()!
        let eyeSpread = (eyeDistances.max()! - eyeDistances.min()!) / eyeDistances.max()!
        XCTAssertLessThan(spread, 0.05)
        XCTAssertGreaterThan(eyeSpread, 0.4)
    }

    func testMirroredFrameFitsMirroredYaw() {
        let truth = SyntheticHead.pose(yaw: 0.6, pitch: 0.1)
        let face = SyntheticHead.face(from: truth, noise: 1, mirrored: true)
        let head = HeadModelFitter.fitOnce([face], frameSize: SyntheticHead.frameSize)[0].head
        XCTAssertNotNil(head)
        XCTAssertEqual(head?.eulerAngles.yaw ?? 0, -0.6, accuracy: 0.06)
        XCTAssertEqual(-(head?.translation.z ?? 0), 0.5, accuracy: 0.025)
    }

    func testTooFewLandmarksKeepsFaceWithoutHead() {
        let face = FaceObservation(id: FaceID(rawValue: 1),
                                   boundingBox: CGRect(x: 0, y: 0, width: 100, height: 100),
                                   landmarks: FaceLandmarks(points: [.leftPupil: CGPoint(x: 30, y: 40),
                                                                     .rightPupil: CGPoint(x: 70, y: 40)]))
        let fitted = HeadModelFitter.fitOnce([face], frameSize: SyntheticHead.frameSize)[0]
        XCTAssertNil(fitted.head)
        XCTAssertEqual(fitted, face)
        XCTAssertEqual(fitted.faceScale, face.eyeDistance)
    }

    func testDisabledConfigurationReturnsInput() {
        let face = SyntheticHead.face(from: SyntheticHead.pose(yaw: 0.2))
        let fitter = HeadModelFitter(configuration: .disabled)
        XCTAssertEqual(fitter.fit([face], frameSize: SyntheticHead.frameSize, at: 0), [face])
    }

    func testHoldsPreviousPoseBriefly() {
        let fitter = HeadModelFitter()
        let good = SyntheticHead.face(from: SyntheticHead.pose(yaw: 0.2))
        XCTAssertNotNil(fitter.fit([good], frameSize: SyntheticHead.frameSize, at: 0)[0].head)

        let bare = FaceObservation(id: good.id, boundingBox: good.boundingBox)
        XCTAssertNotNil(fitter.fit([bare], frameSize: SyntheticHead.frameSize, at: 0.1)[0].head)
        XCTAssertNil(fitter.fit([bare], frameSize: SyntheticHead.frameSize, at: 0.6)[0].head)
    }

    func testCalibrationMovesTowardPersonAndClamps() {
        // Người có miệng thấp hơn mẫu 6 mm, cằm thấp hơn 16 mm (vượt giới hạn 12,6 mm).
        var offsets = [SIMD2<Float>](repeating: .zero, count: HeadModel.Point.allCases.count)
        for point in [HeadModel.Point.mouthLeft, .mouthRight, .upperLip, .lowerLip] {
            offsets[point.rawValue] = SIMD2<Float>(0, -6 / 63)
        }
        offsets[HeadModel.Point.chin.rawValue] = SIMD2<Float>(0, -16 / 63)
        let person = HeadModel.standard.applying(offsets: offsets)

        let fitter = HeadModelFitter()
        var last: HeadPose?
        for frame in 0..<80 {
            let truth = SyntheticHead.pose(yaw: 0.05, model: person)
            let face = SyntheticHead.face(from: truth, noise: 0.5)
            last = fitter.fit([face], frameSize: SyntheticHead.frameSize,
                              at: Double(frame) / 30)[0].head
        }
        guard let model = last?.model else { return XCTFail("Không khớp được") }
        let standardMouth = HeadModel.standard.position(.mouthLeft).y
        let personMouth = person.position(.mouthLeft).y
        let fittedMouth = model.position(.mouthLeft).y
        XCTAssertLessThan(abs(fittedMouth - personMouth), abs(standardMouth - personMouth) * 0.5)
        let chinShift = HeadModel.standard.position(.chin).y - model.position(.chin).y
        XCTAssertLessThanOrEqual(chinShift, 0.2 + 1e-4)
        // Hiệu chỉnh không được làm lệch pose thật.
        XCTAssertEqual(last!.eulerAngles.pitch, 0, accuracy: 0.035)
        XCTAssertEqual(-last!.translation.z, 0.5, accuracy: 0.015)
    }

    func testTwoFacesKeepSeparateState() {
        let fitter = HeadModelFitter()
        let a = SyntheticHead.face(from: SyntheticHead.pose(yaw: 0.3, center: CGPoint(x: 200, y: 500)),
                                   id: FaceID(rawValue: 1))
        let b = SyntheticHead.face(from: SyntheticHead.pose(yaw: -0.4, depth: 0.8, center: CGPoint(x: 520, y: 700)),
                                   id: FaceID(rawValue: 2))
        let fitted = fitter.fit([a, b], frameSize: SyntheticHead.frameSize, at: 0)
        XCTAssertEqual(fitted[0].head?.eulerAngles.yaw ?? 0, 0.3, accuracy: 0.05)
        XCTAssertEqual(fitted[1].head?.eulerAngles.yaw ?? 0, -0.4, accuracy: 0.05)
        XCTAssertEqual(-(fitted[1].head?.translation.z ?? 0), 0.8, accuracy: 0.04)
    }
}

final class HeadPlacementTests: XCTestCase {

    private func fitted(yaw: Double, pitch: Double = 0) -> FaceObservation {
        let face = SyntheticHead.face(from: SyntheticHead.pose(yaw: yaw, pitch: pitch), noise: 0.5)
        return HeadModelFitter.fitOnce([face], frameSize: SyntheticHead.frameSize)[0]
    }

    private func context(_ face: FaceObservation) -> FilterContext {
        FilterContext(frameSize: SyntheticHead.frameSize,
                      timestamp: .zero,
                      deltaTime: 1.0 / 30,
                      cameraPosition: .front,
                      faces: [face])
    }

    func testStickerSizeStableAcrossYaw() {
        var widths: [CGFloat] = []
        for yaw in stride(from: -1.0, through: 1.0, by: 0.25) {
            let face = fitted(yaw: yaw)
            XCTAssertNotNil(face.head)
            let transform = context(face).placement(at: .eyesCenter, on: face,
                                                    width: .eyeDistance(2), aspectRatio: 2)
            widths.append(transform!.size.width)
        }
        let spread = (widths.max()! - widths.min()!) / widths.max()!
        XCTAssertLessThan(spread, 0.06)
    }

    func testHeadTopSitsBehindForeheadWhenTurning() {
        let face = fitted(yaw: 0.9)
        let eyes = FaceAnchor.eyesCenter.point(on: face)!
        let nose = FaceAnchor.noseTip.point(on: face)!
        let top = FaceAnchor.headTop.point(on: face)!
        // Quay sang phải ảnh: mũi lệch phải, đỉnh đầu lùi về bên trái (phía sau).
        XCTAssertGreaterThan(nose.x, eyes.x)
        XCTAssertLessThan(top.x, eyes.x)
        XCTAssertLessThan(top.y, eyes.y)
    }

    func testAboveHeadStickerUprightWhenTurning() {
        let face = fitted(yaw: 0.9)
        let layers = StickerFilter.layers(for: face, in: context(face),
                                          asset: .image(named: "hat", in: .main),
                                          placement: .aboveHead, aspectRatio: 1)
        guard let transform = layers.first?.transform else {
            return XCTFail("Không có sprite")
        }
        // Đầu không nghiêng: mũ thẳng đứng dù quay ngang (roll từ hai mắt thì lệch).
        XCTAssertEqual(transform.rotation, 0, accuracy: 0.05)
        XCTAssertEqual(transform.size.width, face.faceScale * 3, accuracy: face.faceScale * 0.4)
    }

    func testPerspectiveCornersFollowYaw() {
        let frontal = fitted(yaw: 0)
        let turned = fitted(yaw: 0.9)
        func cornerWidth(_ face: FaceObservation) -> CGFloat {
            let placement = StickerPlacement.eyes.yawPerspective(true)
            let layers = StickerFilter.layers(for: face, in: context(face),
                                              asset: .image(named: "glasses", in: .main),
                                              placement: placement, aspectRatio: 2)
            guard let corners = layers.first?.transform?.corners else { return 0 }
            return FaceGeometry.distance(corners[0], corners[1])
        }
        let ratio = cornerWidth(turned) / cornerWidth(frontal)
        XCTAssertEqual(ratio, cos(0.9), accuracy: 0.1)
    }

    func testPlacement3DAttachesToHead() {
        let face = fitted(yaw: 0.6)
        let head = face.head!
        let transform = context(face).placement3D(at: .upperLip, on: face, scale: 1.4)!
        let local = FaceAnchor.upperLip.local(in: head.model)!
        let world = head.world(local)
        XCTAssertEqual(transform.depth, -world.z, accuracy: 1e-4)
        XCTAssertEqual(transform.anchorPoint.x, head.camera.project(world).x, accuracy: 1e-3)
        XCTAssertEqual(transform.scale, 0.063 * 1.4, accuracy: 1e-5)
        XCTAssertEqual(transform.head, head)
        XCTAssertEqual(abs(simd_dot(transform.orientation.vector, head.rotation.vector)), 1, accuracy: 1e-5)
    }

    func testAnchorsWithoutHeadUseLandmarks() {
        let face = SyntheticHead.face(from: SyntheticHead.pose(yaw: 0))
        XCTAssertNil(face.head)
        XCTAssertEqual(FaceAnchor.eyesCenter.point(on: face),
                       FaceGeometry.midpoint(face.landmarks[.leftPupil]!, face.landmarks[.rightPupil]!))
        XCTAssertNotNil(FaceAnchor.headTop.point(on: face))
    }
}
