//
//  GeometryTests.swift
//  FaceFilterCoreTests
//

import CoreGraphics
import XCTest
@testable import FaceFilterCore

final class GeometryTests: XCTestCase {

    func testAngleNormalize() {
        XCTAssertEqual(AngleMath.normalize(0), 0, accuracy: 1e-12)
        XCTAssertEqual(AngleMath.normalize(3 * Double.pi / 2), -Double.pi / 2, accuracy: 1e-12)
        XCTAssertEqual(AngleMath.normalize(-3 * Double.pi / 2), Double.pi / 2, accuracy: 1e-12)
        XCTAssertEqual(AngleMath.normalize(5 * Double.pi), -Double.pi, accuracy: 1e-12)
        XCTAssertEqual(AngleMath.normalize(.nan), 0)
    }

    func testShortestDelta() {
        XCTAssertEqual(AngleMath.shortestDelta(from: 3.0, to: -3.0),
                       2 * Double.pi - 6.0,
                       accuracy: 1e-9)
        XCTAssertEqual(AngleMath.shortestDelta(from: 0.2, to: 0.5), 0.3, accuracy: 1e-12)
        XCTAssertEqual(AngleMath.shortestDelta(from: 0.5, to: 0.2), -0.3, accuracy: 1e-12)
    }

    func testAngleUnwrap() {
        let unwrapped = AngleMath.unwrap(-3.0, near: 3.0)
        XCTAssertEqual(unwrapped, -3.0 + 2 * Double.pi, accuracy: 1e-12)
        XCTAssertEqual(AngleMath.unwrap(0.5, near: 0), 0.5, accuracy: 1e-12)
        XCTAssertEqual(AngleMath.unwrap(100, near: 0), 100 - 32 * Double.pi, accuracy: 1e-9)
    }

    func testRollFromEyes() {
        XCTAssertEqual(AngleMath.roll(from: .zero, to: CGPoint(x: 1, y: 1)),
                       Double.pi / 4,
                       accuracy: 1e-12)
        XCTAssertEqual(AngleMath.roll(from: CGPoint(x: 0, y: 10), to: CGPoint(x: 10, y: 10)),
                       0,
                       accuracy: 1e-12)
    }

    func testViewMappingAspectFill() {
        let mapping = ViewMapping(frameSize: CGSize(width: 720, height: 1280),
                                  viewSize: CGSize(width: 390, height: 844),
                                  mode: .fill)
        let scale = 844.0 / 1280.0
        XCTAssertEqual(mapping.scale, scale, accuracy: 1e-9)
        XCTAssertEqual(mapping.offset.x, (390 - 720 * scale) / 2, accuracy: 1e-9)
        XCTAssertEqual(mapping.offset.y, 0, accuracy: 1e-9)

        // Tâm frame → tâm view.
        let center = mapping.point(CGPoint(x: 360, y: 640))
        XCTAssertEqual(center.x, 195, accuracy: 1e-9)
        XCTAssertEqual(center.y, 422, accuracy: 1e-9)
    }

    func testViewMappingAspectFit() {
        let mapping = ViewMapping(frameSize: CGSize(width: 720, height: 1280),
                                  viewSize: CGSize(width: 390, height: 844),
                                  mode: .fit)
        let scale = 390.0 / 720.0
        XCTAssertEqual(mapping.scale, scale, accuracy: 1e-9)
        XCTAssertEqual(mapping.offset.x, 0, accuracy: 1e-9)
        XCTAssertEqual(mapping.offset.y, (844 - 1280 * scale) / 2, accuracy: 1e-9)
    }

    func testViewMappingMirrorAndInverse() {
        let mapping = ViewMapping(frameSize: CGSize(width: 720, height: 1280),
                                  viewSize: CGSize(width: 390, height: 844),
                                  mode: .fill,
                                  mirrored: true)
        let framePoint = CGPoint(x: 100, y: 200)
        let plain = ViewMapping(frameSize: mapping.frameSize,
                                viewSize: mapping.viewSize,
                                mode: .fill)
        let viewPoint = mapping.point(framePoint)
        let plainPoint = plain.point(framePoint)
        XCTAssertEqual(viewPoint.x, 390 - plainPoint.x, accuracy: 1e-9)
        XCTAssertEqual(viewPoint.y, plainPoint.y, accuracy: 1e-9)

        let roundTrip = mapping.framePoint(viewPoint)
        XCTAssertEqual(roundTrip.x, framePoint.x, accuracy: 1e-6)
        XCTAssertEqual(roundTrip.y, framePoint.y, accuracy: 1e-6)
    }

    func testViewMappingRectAndSize() {
        let mapping = ViewMapping(frameSize: CGSize(width: 100, height: 200),
                                  viewSize: CGSize(width: 200, height: 200),
                                  mode: .fit)
        XCTAssertEqual(mapping.size(CGSize(width: 10, height: 20)),
                       CGSize(width: 10, height: 20))

        let rect = mapping.rect(CGRect(x: 10, y: 20, width: 30, height: 40))
        XCTAssertEqual(rect.width, 30, accuracy: 1e-9)
        XCTAssertEqual(rect.height, 40, accuracy: 1e-9)
    }

    func testViewMappingZeroFrame() {
        let mapping = ViewMapping(frameSize: .zero, viewSize: CGSize(width: 100, height: 100))
        XCTAssertEqual(mapping.scale, 1)
        XCTAssertEqual(mapping.offset, .zero)
    }

    func testFaceOffsetDirection() {
        let right = FaceGeometry.faceOffset(dx: 1, dy: 0, roll: 0, eyeDistance: 100)
        XCTAssertEqual(right.dx, 100, accuracy: 1e-9)
        XCTAssertEqual(right.dy, 0, accuracy: 1e-9)

        // dy dương = lên → y giảm trong frame pixel space.
        let up = FaceGeometry.faceOffset(dx: 0, dy: 1, roll: 0, eyeDistance: 100)
        XCTAssertEqual(up.dx, 0, accuracy: 1e-9)
        XCTAssertEqual(up.dy, -100, accuracy: 1e-9)

        // Roll 90°: "lên" của mặt quay sang phải ảnh.
        let rolled = FaceGeometry.faceOffset(dx: 0, dy: 1, roll: .pi / 2, eyeDistance: 100)
        XCTAssertEqual(rolled.dx, 100, accuracy: 1e-9)
        XCTAssertEqual(rolled.dy, 0, accuracy: 1e-9)
    }

    func testMirrorAcrossFaceAxis() {
        let center = CGPoint(x: 100, y: 100)
        let mirrored = FaceGeometry.mirrored(CGPoint(x: 80, y: 110), acrossFaceAxisAt: center, roll: 0)
        XCTAssertEqual(mirrored.x, 120, accuracy: 1e-9)
        XCTAssertEqual(mirrored.y, 110, accuracy: 1e-9)

        // Mặt xoay 90°: trục dọc của mặt nằm ngang trên ảnh.
        let onAxis = FaceGeometry.mirrored(CGPoint(x: 70, y: 100), acrossFaceAxisAt: center, roll: .pi / 2)
        XCTAssertEqual(onAxis.x, 70, accuracy: 1e-9)
        XCTAssertEqual(onAxis.y, 100, accuracy: 1e-9)

        let rotated = FaceGeometry.mirrored(CGPoint(x: 100, y: 70), acrossFaceAxisAt: center, roll: .pi / 2)
        XCTAssertEqual(rotated.x, 100, accuracy: 1e-9)
        XCTAssertEqual(rotated.y, 130, accuracy: 1e-9)
    }
}
