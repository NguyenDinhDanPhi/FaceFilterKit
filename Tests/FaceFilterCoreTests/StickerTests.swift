//
//  StickerTests.swift
//  FaceFilterCoreTests
//

import CoreGraphics
import XCTest
import FaceFilterTesting
@testable import FaceFilterCore

final class StickerPlacementTests: XCTestCase {

    func testPresetsMatchSpecification() {
        XCTAssertEqual(StickerPlacement.aboveHead.anchor, .forehead)
        XCTAssertEqual(StickerPlacement.aboveHead.width, .eyeDistance(3.0))
        XCTAssertEqual(StickerPlacement.aboveHead.offset, CGVector(dx: 0, dy: 1.0))
        XCTAssertEqual(StickerPlacement.aboveHead.pivot, .bottom)

        XCTAssertEqual(StickerPlacement.eyes.anchor, .eyesCenter)
        XCTAssertEqual(StickerPlacement.eyes.width, .eyeDistance(2.2))
        XCTAssertEqual(StickerPlacement.eyes.pivot, .center)

        XCTAssertEqual(StickerPlacement.upperLip.anchor, .upperLip)
        XCTAssertEqual(StickerPlacement.upperLip.width, .eyeDistance(1.4))
        XCTAssertEqual(StickerPlacement.upperLip.pivot, .top)

        XCTAssertEqual(StickerPlacement.nose.width, .eyeDistance(0.6))
        XCTAssertEqual(StickerPlacement.cheeks.anchor, .cheeks)
        XCTAssertEqual(StickerPlacement.cheeks.width, .eyeDistance(0.8))
        XCTAssertTrue(StickerPlacement.cheeks.mirrorsSecond)
        XCTAssertEqual(StickerPlacement.chin.pivot, .top)
    }

    func testModifiersKeepOtherFields() {
        let adjusted = StickerPlacement.aboveHead.width(3.5).offset(dy: 1.3)
        XCTAssertEqual(adjusted.width, .eyeDistance(3.5))
        XCTAssertEqual(adjusted.offset, CGVector(dx: 0, dy: 1.3))
        XCTAssertEqual(adjusted.pivot, .bottom)
        XCTAssertEqual(adjusted.anchor, .forehead)

        let pivoted = adjusted.pivot(.center).rotation(.none).yawPerspective(true).mirrorsSecond(false)
        XCTAssertEqual(pivoted.pivot, .center)
        XCTAssertEqual(pivoted.rotation, .none)
        XCTAssertTrue(pivoted.yawPerspective)
        XCTAssertFalse(pivoted.mirrorsSecond)
        XCTAssertEqual(pivoted.width, .eyeDistance(3.5))
    }

    func testDecodePresetString() throws {
        let placement = try JSONDecoder().decode(StickerPlacement.self, from: Data("\"aboveHead\"".utf8))
        XCTAssertEqual(placement, .aboveHead)

        XCTAssertThrowsError(try JSONDecoder().decode(StickerPlacement.self, from: Data("\"unknown\"".utf8)))
    }

    func testDecodePresetWithOverrides() throws {
        let json = """
        { "preset": "aboveHead", "width": 3.5, "offset": { "dy": 1.3 } }
        """
        let placement = try JSONDecoder().decode(StickerPlacement.self, from: Data(json.utf8))
        XCTAssertEqual(placement.anchor, .forehead)
        XCTAssertEqual(placement.width, .eyeDistance(3.5))
        XCTAssertEqual(placement.offset, CGVector(dx: 0, dy: 1.3))
        XCTAssertEqual(placement.pivot, .bottom)
    }

    func testDecodeCustom() throws {
        let json = """
        { "anchor": { "landmark": "leftEyebrow" }, "width": 0.5,
          "offset": { "dy": 0.3 }, "pivot": "bottom" }
        """
        let placement = try JSONDecoder().decode(StickerPlacement.self, from: Data(json.utf8))
        XCTAssertEqual(placement.anchor.id, "landmark.leftEyebrow")
        XCTAssertEqual(placement.width, .eyeDistance(0.5))
        XCTAssertEqual(placement.offset, CGVector(dx: 0, dy: 0.3))
        XCTAssertEqual(placement.pivot, .bottom)
    }

    func testEncodePresetAsString() throws {
        let data = try JSONEncoder().encode(StickerPlacement.eyes)
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "\"eyes\"")
    }

    func testEncodeCustomRoundTrip() throws {
        let placement = StickerPlacement.eyes.width(3.5).offset(dx: 0.1, dy: 1.3).pivot(.bottom)
        let data = try JSONEncoder().encode(placement)
        XCTAssertEqual(try JSONDecoder().decode(StickerPlacement.self, from: data), placement)
    }

    func testCheekAnchorsAreSymmetric() {
        let face = FaceObservation.fixture()
        let points = StickerAnchor.cheeks.points(on: face)
        XCTAssertEqual(points.count, 2)
        XCTAssertEqual(points[0].x + points[1].x, 720, accuracy: 0.001)
        XCTAssertEqual(points[0].y, points[1].y, accuracy: 0.001)
        XCTAssertEqual(StickerAnchor.leftCheek.points(on: face).count, 1)
        XCTAssertEqual(StickerAnchor.rightCheek.points(on: face).count, 1)
    }
}

final class StickerFilterTests: XCTestCase {

    private let face = FaceObservation.fixture()
    private let context = FilterContext.fixture()

    private func makeFilter(_ placement: StickerPlacement,
                            opacity: Float = 1,
                            zIndex: Int? = nil) -> StickerFilter {
        StickerFilter(configuration: .init(id: "test.sticker",
                                           asset: .image(named: "sticker"),
                                           placement: placement,
                                           opacity: opacity,
                                           zIndex: zIndex,
                                           aspectRatio: 2))
    }

    func testEyesLayerPlacement() {
        let filter = makeFilter(.eyes)
        let layers = filter.layers(for: face, in: context)
        XCTAssertEqual(layers.count, 1)

        let layer = layers[0]
        XCTAssertEqual(layer.kind, .sprite)
        XCTAssertEqual(layer.asset, filter.asset)
        XCTAssertEqual(layer.opacity, 1, accuracy: 1e-6)
        XCTAssertEqual(layer.zIndex, 0)
        XCTAssertEqual(layer.transform!.center.x, 360, accuracy: 0.001)
        XCTAssertEqual(layer.transform!.center.y, 500, accuracy: 0.001)
        XCTAssertEqual(layer.transform!.size.width, 264, accuracy: 0.001)
        XCTAssertEqual(layer.transform!.size.height, 132, accuracy: 0.001)
    }

    func testOpacityMultipliesPresence() {
        let filter = makeFilter(.eyes, opacity: 0.8)
        let half = FaceObservation.fixture(presence: 0.5)
        let layers = filter.layers(for: half, in: context)
        XCTAssertEqual(layers.first!.opacity, 0.4, accuracy: 1e-6)

        let invisible = FaceObservation.fixture(presence: 0)
        XCTAssertTrue(filter.layers(for: invisible, in: context).isEmpty)
    }

    func testCheeksProduceTwoLayersWithSecondMirrored() {
        let filter = makeFilter(.cheeks)
        let layers = filter.layers(for: face, in: context)
        XCTAssertEqual(layers.count, 2)
        XCTAssertFalse(layers[0].transform!.mirrored)
        XCTAssertTrue(layers[1].transform!.mirrored)
        XCTAssertEqual(layers[0].transform!.center.x, 297, accuracy: 0.001)
        XCTAssertEqual(layers[1].transform!.center.x, 423, accuracy: 0.001)
        XCTAssertEqual(layers[0].transform!.center.y, 590, accuracy: 0.001)
    }

    func testCheeksMirroringCanBeDisabled() {
        let filter = makeFilter(.cheeks.mirrorsSecond(false))
        let layers = filter.layers(for: face, in: context)
        XCTAssertEqual(layers.count, 2)
        XCTAssertFalse(layers[0].transform!.mirrored)
        XCTAssertFalse(layers[1].transform!.mirrored)
    }

    func testZIndexFromConfiguration() {
        let filter = makeFilter(.eyes, zIndex: 10)
        XCTAssertEqual(filter.layers(for: face, in: context).first!.zIndex, 10)
    }

    func testNoLandmarksProducesNoLayers() {
        let filter = makeFilter(.eyes)
        let empty = FaceObservation(id: FaceID(1), boundingBox: .zero)
        XCTAssertTrue(filter.layers(for: empty, in: context).isEmpty)
    }

    func testAssetsAndDisplayName() {
        let filter = makeFilter(.eyes)
        XCTAssertEqual(filter.id.rawValue, "test.sticker")
        XCTAssertEqual(filter.displayName, "test.sticker")
        XCTAssertEqual(filter.assets, [filter.asset])
        XCTAssertEqual(filter.asset.id, "image:main:sticker")
    }

    func testShortInitializer() {
        let filter = StickerFilter(id: "bunny", image: "bunny_ears", placement: .aboveHead)
        XCTAssertEqual(filter.id.rawValue, "bunny")
        XCTAssertNil(filter.configuration.aspectRatio)
        XCTAssertEqual(filter.asset.id, "image:main:bunny_ears")
    }
}

final class StickerConfigurationTests: XCTestCase {

    func testDecodePlanJSONWithPresetString() throws {
        let json = """
        { "id": "bunny-ears", "asset": { "bundle": "main", "name": "bunny_ears" },
          "placement": "aboveHead" }
        """
        let configuration = try JSONDecoder().decode(StickerFilter.Configuration.self, from: Data(json.utf8))
        XCTAssertEqual(configuration.id.rawValue, "bunny-ears")
        XCTAssertEqual(configuration.placement, .aboveHead)
        XCTAssertEqual(configuration.opacity, 1)
        XCTAssertNil(configuration.zIndex)
        XCTAssertEqual(configuration.asset.filterAsset.id, "image:main:bunny_ears")
    }

    func testDecodePlanJSONWithOverrides() throws {
        let json = """
        { "id": "bunny-ears-tall", "asset": { "bundle": "main", "name": "bunny_ears_tall" },
          "placement": { "preset": "aboveHead", "width": 3.5, "offset": { "dy": 1.3 } } }
        """
        let configuration = try JSONDecoder().decode(StickerFilter.Configuration.self, from: Data(json.utf8))
        XCTAssertEqual(configuration.placement.width, .eyeDistance(3.5))
        XCTAssertEqual(configuration.placement.offset, CGVector(dx: 0, dy: 1.3))
        XCTAssertEqual(configuration.placement.pivot, .bottom)
    }

    func testDecodePlanJSONCustomAnchor() throws {
        let json = """
        { "id": "star-brow", "asset": { "bundle": "main", "name": "star" },
          "placement": { "anchor": { "landmark": "leftEyebrow" }, "width": 0.5,
                         "offset": { "dy": 0.3 }, "pivot": "bottom" } }
        """
        let configuration = try JSONDecoder().decode(StickerFilter.Configuration.self, from: Data(json.utf8))
        XCTAssertEqual(configuration.placement.anchor.id, "landmark.leftEyebrow")
    }

    func testDecodeFileAsset() throws {
        let json = """
        { "id": "hat", "asset": { "url": "file:///tmp/hat.png" }, "placement": "aboveHead" }
        """
        let configuration = try JSONDecoder().decode(StickerFilter.Configuration.self, from: Data(json.utf8))
        guard case let .file(url) = configuration.asset.filterAsset.source else {
            return XCTFail("Expected file asset")
        }
        XCTAssertEqual(url.lastPathComponent, "hat.png")
    }

    func testConfigurationRoundTrip() throws {
        let configuration = StickerFilter.Configuration(
            id: "custom",
            displayName: "Custom",
            asset: .image(named: "custom"),
            placement: .aboveHead.width(3.5).offset(dx: 0.1, dy: 1.3),
            opacity: 0.7,
            zIndex: 4,
            aspectRatio: 1.2
        )
        let data = try JSONEncoder().encode(configuration)
        XCTAssertEqual(try JSONDecoder().decode(StickerFilter.Configuration.self, from: data), configuration)
    }
}

final class StickerFilterJSONTests: XCTestCase {

    private func decode(_ json: String) throws -> StickerFilter.Configuration {
        try StickerFilter.Configuration.decode(from: Data(json.utf8))
    }

    func testFriendlyErrorForMissingRootKey() {
        XCTAssertThrowsError(try decode("{}")) { error in
            let faceFilterError = error as? FaceFilterError
            XCTAssertEqual(faceFilterError?.code, .configurationFailed)
            XCTAssertTrue(faceFilterError?.message.contains("id") == true)
        }
    }

    func testFriendlyErrorForUnknownPreset() {
        let json = """
        { "id": "x", "asset": { "name": "a" }, "placement": "unknownPreset" }
        """
        XCTAssertThrowsError(try decode(json)) { error in
            let faceFilterError = error as? FaceFilterError
            XCTAssertEqual(faceFilterError?.code, .configurationFailed)
            XCTAssertTrue(faceFilterError?.message.contains("placement") == true)
        }
    }

    func testFriendlyErrorForMissingAsset() {
        let json = """
        { "id": "x", "asset": {}, "placement": "aboveHead" }
        """
        XCTAssertThrowsError(try decode(json)) { error in
            let faceFilterError = error as? FaceFilterError
            XCTAssertEqual(faceFilterError?.code, .configurationFailed)
            XCTAssertTrue(faceFilterError?.message.contains("asset") == true)
        }
    }

    func testFriendlyErrorForInvalidAspectRatio() {
        let json = """
        { "id": "x", "asset": { "name": "a" }, "placement": "eyes", "aspectRatio": 0 }
        """
        XCTAssertThrowsError(try decode(json)) { error in
            XCTAssertEqual((error as? FaceFilterError)?.code, .configurationFailed)
        }
    }

    func testLoadFromFile() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let url = directory.appendingPathComponent("sticker.json")
        let json = """
        { "id": "file", "asset": { "name": "hat" }, "placement": "aboveHead" }
        """
        try Data(json.utf8).write(to: url)

        let configuration = try StickerFilter.Configuration.load(from: url)
        XCTAssertEqual(configuration.id, "file")

        let filter = try StickerFilter(jsonAt: url)
        XCTAssertEqual(filter.id, "file")
    }

    func testDecodeFromDataConvenience() throws {
        let json = """
        { "id": "data", "asset": { "name": "hat" }, "placement": "eyes" }
        """
        let filter = try StickerFilter(json: Data(json.utf8))
        XCTAssertEqual(filter.id, "data")
    }

    func testDirectJSONDecoderAlsoValidates() {
        let json = """
        { "id": "x", "asset": {}, "placement": "eyes" }
        """
        XCTAssertThrowsError(try JSONDecoder().decode(StickerFilter.Configuration.self,
                                                      from: Data(json.utf8)))
    }
}
