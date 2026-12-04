//
//  PlacementTests.swift
//  FaceFilterCoreTests
//

import CoreGraphics
import CoreMedia
import XCTest
import simd
import FaceFilterTesting
@testable import FaceFilterCore

final class PlacementTests: XCTestCase {

    private let face = FaceObservation.fixture()

    func testFilterSizeResolution() {
        XCTAssertEqual(FilterSize.eyeDistance(2).resolved(for: face), 240, accuracy: 0.001)
        XCTAssertEqual(FilterSize.faceWidth(0.5).resolved(for: face), face.faceSize.width * 0.5, accuracy: 0.001)
        XCTAssertEqual(FilterSize.points(42).resolved(for: face), 42, accuracy: 0.001)
        XCTAssertEqual(FilterSize.points(0).resolved(for: face), 0.5, accuracy: 0.001)
    }

    func testFilterSizeCodable() throws {
        let eyeDistance = try JSONDecoder().decode(FilterSize.self, from: Data("2.5".utf8))
        XCTAssertEqual(eyeDistance, .eyeDistance(2.5))

        let faceWidth = try JSONDecoder().decode(FilterSize.self, from: Data("{\"faceWidth\":0.5}".utf8))
        XCTAssertEqual(faceWidth, .faceWidth(0.5))

        let points = try JSONDecoder().decode(FilterSize.self, from: Data("{\"points\":30}".utf8))
        XCTAssertEqual(points, .points(30))

        for size in [FilterSize.eyeDistance(2), .faceWidth(0.4), .points(12)] {
            let data = try JSONEncoder().encode(size)
            XCTAssertEqual(try JSONDecoder().decode(FilterSize.self, from: data), size)
        }
    }

    func testFilterRotationCodable() throws {
        let data = try JSONEncoder().encode(FilterRotation.none)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "\"none\"")
        XCTAssertEqual(try JSONDecoder().decode(FilterRotation.self, from: data), .none)
        XCTAssertTrue(FilterRotation.followRoll.followsRoll)
        XCTAssertFalse(FilterRotation.none.followsRoll)
    }

    func testUnitPointCodable() throws {
        XCTAssertEqual(try JSONDecoder().decode(UnitPoint2D.self, from: Data("\"bottom\"".utf8)),
                       .bottom)

        let data = try JSONEncoder().encode(UnitPoint2D.bottom)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "\"bottom\"")

        let custom = UnitPoint2D(x: 0.25, y: 0.75)
        let customData = try JSONEncoder().encode(custom)
        XCTAssertEqual(try JSONDecoder().decode(UnitPoint2D.self, from: customData), custom)

        XCTAssertThrowsError(try JSONDecoder().decode(UnitPoint2D.self, from: Data("\"middle\"".utf8)))
    }

    func testPlacementAboveHeadUsesBottomPivot() {
        // forehead y = 410; offset dy 1.0 * 120 = 120 lên → target y = 290.
        // width 3 * 120 = 360, aspect 2 → height 180, pivot đáy → center y = 290 - 90.
        let transform = FilterPlacement.transform(on: face,
                                                  anchor: .forehead,
                                                  width: .eyeDistance(3),
                                                  aspectRatio: 2,
                                                  offset: CGVector(dx: 0, dy: 1),
                                                  pivot: .bottom)
        XCTAssertNotNil(transform)
        XCTAssertEqual(transform!.center.x, 360, accuracy: 0.001)
        XCTAssertEqual(transform!.center.y, 200, accuracy: 0.001)
        XCTAssertEqual(transform!.size.width, 360, accuracy: 0.001)
        XCTAssertEqual(transform!.size.height, 180, accuracy: 0.001)
        XCTAssertEqual(transform!.rotation, 0, accuracy: 1e-9)
    }

    func testPositiveDyMovesLayerUp() {
        let base = FilterPlacement.transform(on: face,
                                             anchor: .eyesCenter,
                                             width: .eyeDistance(1),
                                             aspectRatio: 1)
        let raised = FilterPlacement.transform(on: face,
                                               anchor: .eyesCenter,
                                               width: .eyeDistance(1),
                                               aspectRatio: 1,
                                               offset: CGVector(dx: 0, dy: 1))
        XCTAssertEqual(base!.center.y - raised!.center.y, 120, accuracy: 0.001)
        XCTAssertEqual(base!.center.x, raised!.center.x, accuracy: 0.001)
    }

    func testPositiveDxMovesLayerRight() {
        let base = FilterPlacement.transform(on: face,
                                             anchor: .eyesCenter,
                                             width: .eyeDistance(1),
                                             aspectRatio: 1)
        let moved = FilterPlacement.transform(on: face,
                                              anchor: .eyesCenter,
                                              width: .eyeDistance(1),
                                              aspectRatio: 1,
                                              offset: CGVector(dx: 0.5, dy: 0))
        XCTAssertEqual(moved!.center.x - base!.center.x, 60, accuracy: 0.001)
    }

    func testRotationFollowsRoll() {
        let rolledFace = FaceObservation.fixture(roll: .pi / 2)
        let transform = FilterPlacement.transform(on: rolledFace,
                                                  anchor: .eyesCenter,
                                                  width: .eyeDistance(1),
                                                  aspectRatio: 1,
                                                  offset: CGVector(dx: 0, dy: 1))!
        XCTAssertEqual(transform.rotation, .pi / 2, accuracy: 1e-9)
        XCTAssertEqual(transform.center.x, 480, accuracy: 0.001)
        XCTAssertEqual(transform.center.y, 500, accuracy: 0.001)
    }

    func testRotationNoneIgnoredRoll() {
        let rolledFace = FaceObservation.fixture(roll: .pi / 3)
        let transform = FilterPlacement.transform(on: rolledFace,
                                                  anchor: .eyesCenter,
                                                  width: .eyeDistance(1),
                                                  aspectRatio: 1,
                                                  rotation: .none)!
        XCTAssertEqual(transform.rotation, 0, accuracy: 1e-9)
    }

    func testYawPerspective() {
        let turned = FaceObservation.fixture(yaw: .pi / 3)
        let transform = FilterPlacement.transform(on: turned,
                                                  anchor: .eyesCenter,
                                                  width: .eyeDistance(1),
                                                  aspectRatio: 1,
                                                  yawPerspective: true)!
        XCTAssertEqual(transform.horizontalScale, 0.5, accuracy: 1e-9)

        let clamped = FaceObservation.fixture(yaw: .pi) // cos = -1 → kẹp 0.25
        let clampedTransform = FilterPlacement.transform(on: clamped,
                                                         anchor: .eyesCenter,
                                                         width: .eyeDistance(1),
                                                         aspectRatio: 1,
                                                         yawPerspective: true)!
        XCTAssertEqual(clampedTransform.horizontalScale, 0.25, accuracy: 1e-9)
    }

    func testPivotBottomMovesCenterUp() {
        let transform = FilterPlacement.transform(on: face,
                                                  anchorPoint: CGPoint(x: 500, y: 500),
                                                  width: .points(100),
                                                  aspectRatio: 1,
                                                  pivot: .bottom)
        XCTAssertEqual(transform.center.x, 500, accuracy: 0.001)
        XCTAssertEqual(transform.center.y, 450, accuracy: 0.001)
    }

    func testMirroredPivotFlipsHorizontally() {
        let normal = FilterPlacement.transform(on: face,
                                               anchorPoint: CGPoint(x: 500, y: 500),
                                               width: .points(100),
                                               aspectRatio: 1,
                                               pivot: .leading)
        let mirrored = FilterPlacement.transform(on: face,
                                                 anchorPoint: CGPoint(x: 500, y: 500),
                                                 width: .points(100),
                                                 aspectRatio: 1,
                                                 pivot: .leading,
                                                 mirrored: true)
        XCTAssertTrue(mirrored.mirrored)
        XCTAssertEqual(mirrored.center.x - normal.center.x, -100, accuracy: 0.001)
    }

    func testInvalidAspectRatioFallsBackToSquare() {
        let transform = FilterPlacement.transform(on: face,
                                                  anchorPoint: CGPoint(x: 100, y: 100),
                                                  width: .points(50),
                                                  aspectRatio: 0)
        XCTAssertEqual(transform.size.width, 50, accuracy: 0.001)
        XCTAssertEqual(transform.size.height, 50, accuracy: 0.001)
    }

    func testUnresolvedAnchorReturnsNil() {
        let empty = FaceObservation(id: FaceID(1), boundingBox: .zero)
        XCTAssertNil(FilterPlacement.transform(on: empty,
                                               anchor: .eyesCenter,
                                               width: .eyeDistance(1),
                                               aspectRatio: 1))
        XCTAssertNil(FilterContext.fixture(faces: [empty])
            .placement(at: .eyesCenter,
                       on: empty,
                       width: .eyeDistance(1),
                       aspectRatio: 1))
    }

    func testFilterTransformBoundingBox() {
        let transform = FilterTransform(center: CGPoint(x: 100, y: 100),
                                        size: CGSize(width: 100, height: 50),
                                        rotation: .pi / 2)
        let box = transform.boundingBox
        XCTAssertEqual(box.midX, 100, accuracy: 1e-9)
        XCTAssertEqual(box.midY, 100, accuracy: 1e-9)
        XCTAssertEqual(box.width, 50, accuracy: 1e-9)
        XCTAssertEqual(box.height, 100, accuracy: 1e-9)
    }

    func testPlacement3D() {
        let context = FilterContext.fixture(frameSize: CGSize(width: 720, height: 1280),
                                            faces: [face])
        let transform = context.placement3D(at: .eyesCenter, on: face, scale: 2)
        XCTAssertNotNil(transform)
        XCTAssertEqual(transform!.anchorPoint.x, 360, accuracy: 0.001)
        XCTAssertEqual(transform!.anchorPoint.y, 500, accuracy: 0.001)
        // focal = 720 / (2 tan 30°); depth = focal * 0.063 / 120.
        let focal = 720.0 / (2 * tan(60.0 * Double.pi / 180 / 2))
        XCTAssertEqual(Double(transform!.depth), focal * 0.063 / 120, accuracy: 0.001)
        XCTAssertEqual(transform!.scale, 0.126, accuracy: 1e-6)

        let offset = context.placement3D(at: .eyesCenter, on: face, offset: SIMD3<Float>(0, 0, 0.5))
        XCTAssertEqual(offset!.depth - transform!.depth, 0.5, accuracy: 1e-5)

        let empty = FaceObservation(id: FaceID(2), boundingBox: .zero)
        XCTAssertNil(context.placement3D(at: .eyesCenter, on: empty))
    }

    func testPlacement3DOrientationIsUnitQuaternion() {
        let rolled = FaceObservation.fixture(roll: .pi / 4, yaw: 0.3, pitch: -0.2)
        let context = FilterContext.fixture(faces: [rolled])
        let transform = context.placement3D(at: .forehead, on: rolled)!
        let length = simd_length(transform.orientation.vector)
        XCTAssertEqual(Double(length), 1, accuracy: 1e-5)
    }
}
