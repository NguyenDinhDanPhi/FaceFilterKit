//
//  BuiltInFiltersTests.swift
//  FaceFilterBuiltInsTests
//

import CoreGraphics
import XCTest
import FaceFilterCore
import FaceFilterTesting
@testable import FaceFilterBuiltIns
@testable import FaceFilterRendering

final class BuiltInFiltersTests: XCTestCase {

    private let face = FaceObservation.fixture()
    private var context: FilterContext { FilterContext.fixture(faces: [face]) }

    func testIDsAndNames() {
        XCTAssertEqual(FaceFilterID.glasses.rawValue, "builtin.glasses")
        XCTAssertEqual(FaceFilterID.mustache.rawValue, "builtin.mustache")
        XCTAssertEqual(GlassesFilter().id, .glasses)
        XCTAssertEqual(GlassesFilter().displayName, "Kính")
        XCTAssertEqual(MustacheFilter().id, .mustache)
        XCTAssertEqual(MustacheFilter().displayName, "Râu")
    }

    func testGlassesLayerPlacement() throws {
        let filter = GlassesFilter()
        let layers = filter.layers(for: face, in: context)

        XCTAssertEqual(layers.count, 1)
        let layer = try XCTUnwrap(layers.first)
        XCTAssertEqual(layer.kind, .sprite)
        XCTAssertEqual(layer.asset?.id, "image:builtin.glasses.image")

        let transform = try XCTUnwrap(layer.transform)
        XCTAssertEqual(transform.center.x, 360, accuracy: 0.001)
        XCTAssertEqual(transform.center.y, 500, accuracy: 0.001)
        XCTAssertEqual(transform.size.width, 2.2 * 120, accuracy: 0.001)
        XCTAssertEqual(transform.size.height, transform.size.width / 2.5, accuracy: 0.001)
        XCTAssertEqual(layer.opacity, 1, accuracy: 1e-6)
    }

    func testMustacheLayerPlacement() throws {
        let filter = MustacheFilter()
        let layers = filter.layers(for: face, in: context)

        XCTAssertEqual(layers.count, 1)
        let layer = try XCTUnwrap(layers.first)
        XCTAssertEqual(layer.asset?.id, "image:builtin.mustache.image")

        let transform = try XCTUnwrap(layer.transform)
        XCTAssertEqual(transform.center.x, 360, accuracy: 0.001)
        XCTAssertEqual(transform.center.y, 641, accuracy: 0.001)
        XCTAssertEqual(transform.size.width, 1.4 * 120, accuracy: 0.001)
        XCTAssertEqual(transform.size.height, transform.size.width / (1400.0 / 522.0), accuracy: 0.001)
    }

    func testAssetsAreInBundleAndDecode() throws {
        let cache = AssetImageCache()

        let glasses = try cache.image(for: GlassesFilter().assets[0])
        XCTAssertEqual(glasses.extent.width, 600, accuracy: 0.001)
        XCTAssertEqual(glasses.extent.height, 240, accuracy: 0.001)

        let mustache = try cache.image(for: MustacheFilter().assets[0])
        XCTAssertEqual(mustache.extent.width, 1400, accuracy: 0.001)
        XCTAssertEqual(mustache.extent.height, 522, accuracy: 0.001)
    }

    func testRegisterBuiltInsIsIdempotent() throws {
        let registry = FilterRegistry()
        try registry.registerBuiltIns()

        XCTAssertEqual(registry.registeredFilters.map(\.id), [.glasses, .mustache])
        XCTAssertTrue(registry.activeFilterIDs.isEmpty)

        try registry.registerBuiltIns()
        XCTAssertEqual(registry.registeredFilters.count, 2)
    }

    func testRegisterDoesNotOverrideExistingFilters() throws {
        let registry = FilterRegistry()
        try registry.register(GlassesFilter())
        try registry.registerBuiltIns()

        XCTAssertEqual(registry.registeredFilters.count, 2)
        XCTAssertTrue(registry.registeredFilters.contains { $0.id == .glasses })
    }
}
