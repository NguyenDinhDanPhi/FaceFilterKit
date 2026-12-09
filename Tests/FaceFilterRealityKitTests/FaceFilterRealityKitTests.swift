//
//  FaceFilterRealityKitTests.swift
//  FaceFilterRealityKitTests
//

import CoreGraphics
import simd
import XCTest
import FaceFilterCore
@testable import FaceFilterRealityKit
@testable import FaceFilterTesting

final class FaceSpaceCameraTests: XCTestCase {

    private let frameSize = CGSize(width: 720, height: 1280)

    func testCenterAnchorMapsToCameraCenter() {
        let camera = FaceSpaceCamera(horizontalFieldOfView: 60)
        let point = camera.worldPoint(anchorPoint: CGPoint(x: 360, y: 640),
                                      depth: 1,
                                      frameSize: frameSize)
        XCTAssertEqual(point.x, 0, accuracy: 1e-6)
        XCTAssertEqual(point.y, 0, accuracy: 1e-6)
        XCTAssertEqual(point.z, -1, accuracy: 1e-6)
    }

    func testTopLeftAnchorMapsToNegativeXPositiveY() {
        let camera = FaceSpaceCamera(horizontalFieldOfView: 60)
        let point = camera.worldPoint(anchorPoint: .zero, depth: 1, frameSize: frameSize)
        XCTAssertLessThan(point.x, 0)
        XCTAssertGreaterThan(point.y, 0)
        XCTAssertEqual(point.z, -1, accuracy: 1e-6)
    }

    func testTransformUsesScaleAndDepth() {
        let camera = FaceSpaceCamera(horizontalFieldOfView: 60)
        let matrix = camera.transform(anchorPoint: CGPoint(x: 360, y: 640),
                                      depth: 2,
                                      orientation: simd_quatf(angle: 0, axis: [0, 0, 1]),
                                      scale: 0.5,
                                      frameSize: frameSize)
        XCTAssertEqual(matrix.columns.3.x, 0, accuracy: 1e-6)
        XCTAssertEqual(matrix.columns.3.y, 0, accuracy: 1e-6)
        XCTAssertEqual(matrix.columns.3.z, -2, accuracy: 1e-6)
        XCTAssertEqual(simd_length(matrix.columns.0), 0.5, accuracy: 1e-6)
    }

    func testPoseEstimatorMatchesPlacement3D() {
        let face = FaceObservation.fixture()
        let context = FilterContext.fixture(faces: [face])
        let expected = context.placement3D(at: .eyesCenter, on: face)!
        let estimator = FacePoseEstimator3D()
        let estimated = estimator.transform3D(for: face,
                                              anchor: .eyesCenter,
                                              context: context)!
        XCTAssertEqual(estimated.anchorPoint.x, expected.anchorPoint.x, accuracy: 1e-6)
        XCTAssertEqual(estimated.anchorPoint.y, expected.anchorPoint.y, accuracy: 1e-6)
        XCTAssertEqual(estimated.depth, expected.depth, accuracy: 1e-5)
        XCTAssertEqual(estimated.scale, expected.scale, accuracy: 1e-6)
    }

    func testVerticalFOVUsesFrameAspect() {
        let camera = FaceSpaceCamera(horizontalFieldOfView: 60)
        let vertical = camera.verticalFieldOfView(frameSize: frameSize)
        XCTAssertEqual(vertical * 180 / .pi, 91.5, accuracy: 0.5)
    }
}

#if os(iOS)
import UIKit

@available(iOS 18.0, *)
final class RealityKitFilterRendererTests: XCTestCase {

    private func fill(_ buffer: CVPixelBuffer, b: UInt8, g: UInt8, r: UInt8) {
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        let width = CVPixelBufferGetWidth(buffer)
        for y in 0..<height {
            for x in 0..<width {
                let offset = y * rowBytes + x * 4
                base[offset] = b
                base[offset + 1] = g
                base[offset + 2] = r
                base[offset + 3] = 255
            }
        }
    }

    private func readPixels(_ buffer: CVPixelBuffer) -> (Int, Int) -> (r: UInt8, g: UInt8, b: UInt8) {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        return { x, y in
            let offset = y * rowBytes + x * 4
            return (base[offset + 2], base[offset + 1], base[offset])
        }
    }

    @MainActor
    func testPreferred3DSelectsRealityKitOnIOS18() {
        let renderer = FaceFilterRenderers.preferred3D()
        XCTAssertTrue(renderer is RealityKitFilterRenderer)
    }

    func testBuiltIn3DProvides2DFallback() {
        let face = FaceObservation.fixture()
        let context = FilterContext.fixture(faces: [face])
        let layers = Glasses3DFilter().layers(for: face, in: context)
        XCTAssertEqual(layers.count, 1)
        XCTAssertEqual(layers[0].kind, .model3D)
        XCTAssertEqual(layers[0].fallback?.kind, .sprite)
        XCTAssertTrue(layers[0].occludesWithHead)
    }

    @MainActor
    func testRendererSupportsModelLayersAndRendersSomething() throws {
        let renderer = try RealityKitFilterRenderer()
        XCTAssertTrue(renderer.supportedLayerKinds.contains(.model3D))
        XCTAssertTrue(renderer.supportedLayerKinds.contains(.sprite))

        let face = FaceObservation.fixture()
        let context = FilterContext.fixture(faces: [face])
        let transform = context.placement3D(at: .eyesCenter, on: face)!
        let frame = VideoFrame.fixture(width: 720, height: 1280)
        fill(frame.pixelBuffer, b: 0, g: 0, r: 255)
        let layer = FilterLayer.model(BuiltIn3DAssets.glasses,
                                      transform: transform,
                                      occludesWithHead: true,
                                      fallback: nil)
        let rendered = try renderer.render([layer], onto: frame)
        XCTAssertEqual(rendered.size, frame.size)

        let samples = readPixels(rendered.pixelBuffer)
        let top = samples(20, 20)
        XCTAssertGreaterThan(top.r, 200)
        XCTAssertLessThan(top.g, 10)
        XCTAssertLessThan(top.b, 10)

        var modelPixels = 0
        for y in stride(from: 460, to: 540, by: 2) {
            for x in stride(from: 240, to: 480, by: 2) {
                let p = samples(x, y)
                if p.r < 200 || p.g > 20 || p.b > 20 {
                    modelPixels += 1
                }
            }
        }
        XCTAssertGreaterThan(modelPixels, 0)
    }
}
#endif

final class CurvedCardTests: XCTestCase {

    func testSpecRoundTripsThroughModelName() {
        let spec = CurvedCardSpec(imageName: "ria:v2", arcDegrees: 90)
        XCTAssertEqual(CurvedCardSpec(modelName: spec.modelName), spec)
        XCTAssertNil(CurvedCardSpec(modelName: "builtin.glasses3d"))
        XCTAssertNil(CurvedCardSpec(modelName: "card:abc:beard"))
        XCTAssertNil(CurvedCardSpec(modelName: "card:90:"))
    }

    func testAssetIsModelAndClampsArc() {
        let asset = FilterAsset.curvedCard(imageNamed: "beard", arcDegrees: 400)
        guard case let .model(name, _) = asset.source else {
            return XCTFail("curvedCard phải là .model")
        }
        XCTAssertEqual(CurvedCardSpec(modelName: name)?.arcDegrees, 270)
    }

    func testFlatCardSpansUnitWidthAndImageAspect() {
        let geometry = CurvedCardGeometry(aspectRatio: 2, arcDegrees: 0, columns: 4)
        XCTAssertEqual(geometry.positions.count, 10)
        XCTAssertEqual(geometry.indices.count, 24)
        let xs = geometry.positions.map(\.x)
        let ys = geometry.positions.map(\.y)
        XCTAssertEqual(xs.min()!, -0.5, accuracy: 1e-6)
        XCTAssertEqual(xs.max()!, 0.5, accuracy: 1e-6)
        XCTAssertEqual(ys.max()! - ys.min()!, 0.5, accuracy: 1e-6)
        XCTAssertTrue(geometry.positions.allSatisfy { $0.z == 0 })
    }

    func testCurvedCardBendsEdgesBackAndKeepsArcLength() {
        let geometry = CurvedCardGeometry(aspectRatio: 2, arcDegrees: 90, columns: 32)
        let bottom = stride(from: 0, to: geometry.positions.count, by: 2).map { geometry.positions[$0] }
        // Tâm ở gốc, hai mép lùi về sau (z âm) và đối xứng.
        XCTAssertEqual(bottom[16].z, 0, accuracy: 1e-6)
        XCTAssertLessThan(bottom[0].z, -0.05)
        XCTAssertEqual(bottom[0].z, bottom[32].z, accuracy: 1e-6)
        XCTAssertEqual(bottom[0].x, -bottom[32].x, accuracy: 1e-6)
        var length: Float = 0
        for index in 1..<bottom.count { length += simd_distance(bottom[index - 1], bottom[index]) }
        XCTAssertEqual(length, 1, accuracy: 0.002)
        // Normal ở mép hướng ra ngoài, cùng phía với x.
        XCTAssertLessThan(geometry.normals[0].x, 0)
        // Tam giác đầu tiên ngược chiều kim đồng hồ khi nhìn từ +Z.
        let a = geometry.positions[Int(geometry.indices[0])]
        let b = geometry.positions[Int(geometry.indices[1])]
        let c = geometry.positions[Int(geometry.indices[2])]
        XCTAssertGreaterThan(simd_cross(b - a, c - a).z, 0)
    }
}
