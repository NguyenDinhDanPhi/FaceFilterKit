//
//  CoreImageFilterRendererTests.swift
//  FaceFilterRenderingTests
//

import CoreGraphics
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import XCTest
import FaceFilterCore
@testable import FaceFilterRendering

final class CoreImageFilterRendererTests: XCTestCase {

    private func makeRenderer() -> CoreImageFilterRenderer {
        CoreImageFilterRenderer(context: RenderingTestSupport.softwareContext)
    }

    private let red = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
    private let green = CGColor(red: 0, green: 1, blue: 0, alpha: 1)
    private let blue = CGColor(red: 0, green: 0, blue: 1, alpha: 1)

    func testSpriteDrawsAtCenterWithScale() throws {
        let renderer = makeRenderer()
        let frame = RenderingTestSupport.makeFrame()
        let asset = RenderingTestSupport.solidAsset(id: "test.red", color: red)
        let transform = FilterTransform(center: CGPoint(x: 50, y: 50),
                                        size: CGSize(width: 20, height: 20))
        let layer = FilterLayer.sprite(asset, transform: transform)

        let output = try renderer.render([layer], onto: frame)

        XCTAssertTrue(output.pixelBuffer !== frame.pixelBuffer)
        XCTAssertTrue(RenderingTestSupport.isRed(RenderingTestSupport.pixel(50, 50, in: output.pixelBuffer)))
        XCTAssertTrue(RenderingTestSupport.isRed(RenderingTestSupport.pixel(41, 41, in: output.pixelBuffer)))
        XCTAssertTrue(RenderingTestSupport.isBlack(RenderingTestSupport.pixel(35, 35, in: output.pixelBuffer)))
        XCTAssertTrue(RenderingTestSupport.isBlack(RenderingTestSupport.pixel(65, 65, in: output.pixelBuffer)))
        XCTAssertEqual(CMTimeGetSeconds(output.timestamp), CMTimeGetSeconds(frame.timestamp), accuracy: 1e-9)
        XCTAssertEqual(output.cameraPosition, .front)
    }

    func testSpriteRotationUsesClockwiseAngle() throws {
        let renderer = makeRenderer()
        let frame = RenderingTestSupport.makeFrame()
        let asset = RenderingTestSupport.solidAsset(id: "test.bar", color: red, width: 20, height: 4)
        let transform = FilterTransform(center: CGPoint(x: 50, y: 50),
                                        size: CGSize(width: 20, height: 4),
                                        rotation: .pi / 4)
        let layer = FilterLayer.sprite(asset, transform: transform)

        let output = try renderer.render([layer], onto: frame)

        // Roll dương = quay theo chiều kim đồng hồ trên ảnh: đầu bên phải đi xuống.
        XCTAssertTrue(RenderingTestSupport.isRed(RenderingTestSupport.pixel(56, 56, in: output.pixelBuffer)))
        XCTAssertTrue(RenderingTestSupport.isBlack(RenderingTestSupport.pixel(56, 44, in: output.pixelBuffer)))
        XCTAssertTrue(RenderingTestSupport.isBlack(RenderingTestSupport.pixel(44, 56, in: output.pixelBuffer)))
        XCTAssertTrue(RenderingTestSupport.isRed(RenderingTestSupport.pixel(50, 50, in: output.pixelBuffer)))
    }

    func testSpriteOpacity() throws {
        let renderer = makeRenderer()
        let frame = RenderingTestSupport.makeFrame()
        let asset = RenderingTestSupport.solidAsset(id: "test.opacity", color: red)
        let transform = FilterTransform(center: CGPoint(x: 50, y: 50),
                                        size: CGSize(width: 20, height: 20))
        let layer = FilterLayer.sprite(asset, transform: transform, opacity: 0.5)

        let output = try renderer.render([layer], onto: frame)
        let pixel = RenderingTestSupport.pixel(50, 50, in: output.pixelBuffer)
        XCTAssertEqual(pixel.red, 128, accuracy: 25)
        XCTAssertLessThan(pixel.green, 30)
        XCTAssertLessThan(pixel.blue, 30)
    }

    func testZOrderAndStableOrder() throws {
        let renderer = makeRenderer()
        let frame = RenderingTestSupport.makeFrame()
        let redAsset = RenderingTestSupport.solidAsset(id: "test.red.z", color: red)
        let greenAsset = RenderingTestSupport.solidAsset(id: "test.green.z", color: green)
        let transform = FilterTransform(center: CGPoint(x: 50, y: 50),
                                        size: CGSize(width: 20, height: 20))

        let layers = [
            FilterLayer.sprite(greenAsset, transform: transform, zIndex: 1),
            FilterLayer.sprite(redAsset, transform: transform, zIndex: 0),
        ]
        let output = try renderer.render(layers, onto: frame)
        XCTAssertTrue(RenderingTestSupport.isGreen(RenderingTestSupport.pixel(50, 50, in: output.pixelBuffer)))

        let sameZ = [
            FilterLayer.sprite(redAsset, transform: transform, zIndex: 0),
            FilterLayer.sprite(greenAsset, transform: transform, zIndex: 0),
        ]
        let stableOutput = try renderer.render(sameZ, onto: frame)
        XCTAssertTrue(RenderingTestSupport.isGreen(RenderingTestSupport.pixel(50, 50, in: stableOutput.pixelBuffer)))
    }

    func testMirroredSpriteFlipsHorizontally() throws {
        let renderer = makeRenderer()
        let frame = RenderingTestSupport.makeFrame()
        let asset = RenderingTestSupport.halfAsset(id: "test.half", left: blue, right: red)
        let base = FilterTransform(center: CGPoint(x: 50, y: 50),
                                   size: CGSize(width: 20, height: 10))

        let normal = try renderer.render([.sprite(asset, transform: base)], onto: frame)
        XCTAssertTrue(RenderingTestSupport.isBlue(RenderingTestSupport.pixel(45, 50, in: normal.pixelBuffer)))
        XCTAssertTrue(RenderingTestSupport.isRed(RenderingTestSupport.pixel(55, 50, in: normal.pixelBuffer)))

        let mirrored = try renderer.render([.sprite(asset, transform: FilterTransform(center: base.center,
                                                                                     size: base.size,
                                                                                     mirrored: true))],
                                           onto: frame)
        XCTAssertTrue(RenderingTestSupport.isRed(RenderingTestSupport.pixel(45, 50, in: mirrored.pixelBuffer)))
        XCTAssertTrue(RenderingTestSupport.isBlue(RenderingTestSupport.pixel(55, 50, in: mirrored.pixelBuffer)))
    }

    func testModelLayerUsesFallback() throws {
        let renderer = makeRenderer()
        let frame = RenderingTestSupport.makeFrame()
        let asset = RenderingTestSupport.solidAsset(id: "test.model", color: red)
        let transform = FilterTransform(center: CGPoint(x: 50, y: 50),
                                        size: CGSize(width: 20, height: 20))
        let fallback = FilterLayer.sprite(asset, transform: transform)
        let model = FilterLayer.model(asset,
                                      transform: FilterTransform3D(anchorPoint: CGPoint(x: 50, y: 50),
                                                                   depth: 0.5),
                                      fallback: fallback)

        let output = try renderer.render([model], onto: frame)
        XCTAssertTrue(RenderingTestSupport.isRed(RenderingTestSupport.pixel(50, 50, in: output.pixelBuffer)))
    }

    func testCustomCoreImageLayer() throws {
        let renderer = makeRenderer()
        let frame = RenderingTestSupport.makeFrame()
        let cgImage = RenderingTestSupport.solidAsset(id: "test.custom",
                                                      color: green,
                                                      width: 20,
                                                      height: 20)
        guard case let .image(image) = cgImage.source else {
            return XCTFail("Expected image asset")
        }
        let content = CoreImageLayerContent(image: CIImage(cgImage: image),
                                            transform: FilterTransform(center: CGPoint(x: 40, y: 40),
                                                                       size: CGSize(width: 20, height: 20)))
        let layer = FilterLayer.custom(content)

        let output = try renderer.render([layer], onto: frame)
        XCTAssertTrue(RenderingTestSupport.isGreen(RenderingTestSupport.pixel(40, 40, in: output.pixelBuffer)))
        XCTAssertTrue(RenderingTestSupport.isBlack(RenderingTestSupport.pixel(60, 60, in: output.pixelBuffer)))
    }

    func testEmptyLayersReturnsInputFrame() throws {
        let renderer = makeRenderer()
        let frame = RenderingTestSupport.makeFrame()
        let output = try renderer.render([], onto: frame)
        XCTAssertTrue(output.pixelBuffer === frame.pixelBuffer)
    }

    func testPreloadSkipsNonImageFile() async throws {
        let renderer = makeRenderer()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("usdz")
        try Data([0, 1, 2, 3]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        try await renderer.preload([.file(url)])
    }
}

final class PixelBufferPoolTests: XCTestCase {

    func testPoolStopsAtLimitAndRecovers() {
        let pool = PixelBufferPool(maximumBufferCount: 2, minimumBufferCount: 1)
        var first: CVPixelBuffer? = pool.makeBuffer(width: 64, height: 64)
        let second = pool.makeBuffer(width: 64, height: 64)

        XCTAssertNotNil(first)
        XCTAssertNotNil(second)
        XCTAssertNil(pool.makeBuffer(width: 64, height: 64))

        first = nil
        XCTAssertNotNil(pool.makeBuffer(width: 64, height: 64))
    }

    func testPoolRecreatesForNewSize() {
        let pool = PixelBufferPool(maximumBufferCount: 2, minimumBufferCount: 1)
        XCTAssertNotNil(pool.makeBuffer(width: 64, height: 64))
        XCTAssertNotNil(pool.makeBuffer(width: 128, height: 96))
    }

    func testPoolRejectsInvalidSize() {
        let pool = PixelBufferPool()
        XCTAssertNil(pool.makeBuffer(width: 0, height: 64))
        XCTAssertNil(pool.makeBuffer(width: 64, height: 0))
    }
}

final class AssetImageCacheTests: XCTestCase {

    func testLoadsCGImageAsset() throws {
        let cache = AssetImageCache()
        let asset = RenderingTestSupport.solidAsset(id: "test.cache", color: CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        let image = try cache.image(for: asset)
        XCTAssertEqual(image.extent.width, 10, accuracy: 0.001)
        XCTAssertEqual(image.extent.height, 10, accuracy: 0.001)
        _ = try cache.image(for: asset)
        cache.removeAll()
        XCTAssertEqual(try cache.image(for: asset).extent.width, 10, accuracy: 0.001)
    }

    func testLoadsFileAsset() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let asset = RenderingTestSupport.solidAsset(id: "test.temp", color: CGColor(red: 0, green: 1, blue: 0, alpha: 1))
        guard case let .image(cgImage) = asset.source else {
            return XCTFail("Expected image asset")
        }
        let url = directory.appendingPathComponent("sprite.png")
        try RenderingTestSupport.writePNG(cgImage, to: url)

        let cache = AssetImageCache()
        let image = try cache.image(for: .file(url))
        XCTAssertEqual(image.extent.width, 10, accuracy: 0.001)
    }

    func testPreloadAndMissingAsset() throws {
        let cache = AssetImageCache()
        let asset = RenderingTestSupport.solidAsset(id: "test.preload", color: CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        try cache.preload([asset])

        let missing = FilterAsset.file(URL(fileURLWithPath: "/tmp/\(UUID().uuidString).png"))
        XCTAssertThrowsError(try cache.image(for: missing)) { error in
            XCTAssertEqual((error as? FaceFilterError)?.code, .assetNotFound)
        }
    }
}
