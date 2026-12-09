//
//  FaceFilterRenderingTests.swift
//  FaceFilterRenderingTests
//
//  Golden image test cho CoreImageFilterRenderer.
//

import CoreImage
import XCTest
import FaceFilterCore
@testable import FaceFilterRendering
@testable import FaceFilterTesting

final class FaceFilterRenderingSmokeTests: XCTestCase {}

final class SpriteCompositorPerspectiveTests: XCTestCase {

    func testCornersMapImageOntoQuad() {
        let image = CIImage(color: CIColor(red: 1, green: 0, blue: 0))
            .cropped(to: CGRect(x: 0, y: 0, width: 200, height: 100))
        let corners = [CGPoint(x: 100, y: 50), CGPoint(x: 260, y: 70),
                       CGPoint(x: 250, y: 150), CGPoint(x: 110, y: 160)]
        let transform = FilterTransform(center: CGPoint(x: 180, y: 105),
                                        size: CGSize(width: 160, height: 100),
                                        corners: corners)
        let placed = SpriteCompositor.place(image, transform: transform, canvasHeight: 400)
        // Core Image y lên: frame y xuống → 400 - y.
        XCTAssertEqual(placed.extent.minX, 100, accuracy: 1.5)
        XCTAssertEqual(placed.extent.maxX, 260, accuracy: 1.5)
        XCTAssertEqual(placed.extent.minY, 400 - 160, accuracy: 1.5)
        XCTAssertEqual(placed.extent.maxY, 400 - 50, accuracy: 1.5)
    }
}
