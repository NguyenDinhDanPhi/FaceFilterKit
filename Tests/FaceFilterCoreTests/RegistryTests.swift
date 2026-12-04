//
//  RegistryTests.swift
//  FaceFilterCoreTests
//

import CoreGraphics
import XCTest
import FaceFilterTesting
@testable import FaceFilterCore

private struct TestFilter: FaceFilter {
    let id: FaceFilterID
    var asset: FilterAsset?

    var displayName: String { "Test \(id.rawValue)" }
    var assets: [FilterAsset] { asset.map { [$0] } ?? [] }

    func layers(for face: FaceObservation, in context: FilterContext) -> [FilterLayer] {
        []
    }
}

final class FilterRegistryTests: XCTestCase {

    func testRegisterAndDuplicate() throws {
        let registry = FilterRegistry()
        let asset = FilterAsset.image(named: "a")
        try registry.register(TestFilter(id: "a", asset: asset))

        XCTAssertTrue(registry.contains("a"))
        XCTAssertEqual(registry.registeredFilters.map(\.id), ["a"])
        XCTAssertEqual(registry.registeredFilters.first?.displayName, "Test a")
        XCTAssertEqual(registry.registeredFilters.first?.assets, [asset])

        XCTAssertThrowsError(try registry.register(TestFilter(id: "a"))) { error in
            XCTAssertEqual((error as? FaceFilterError)?.code, .duplicateFilterID)
        }
    }

    func testActivationOrderAndToggle() throws {
        let registry = FilterRegistry()
        for id in ["a", "b", "c"] {
            try registry.register(TestFilter(id: FaceFilterID(id)))
        }

        XCTAssertTrue(registry.activeFilterIDs.isEmpty)
        registry.activate("b")
        registry.activate("a")
        registry.activate("b") // trùng → không đổi
        XCTAssertEqual(registry.activeFilterIDs, ["b", "a"])
        XCTAssertTrue(registry.isActive("a"))
        XCTAssertFalse(registry.isActive("c"))

        registry.toggle("b")
        XCTAssertEqual(registry.activeFilterIDs, ["a"])
        registry.toggle("b")
        XCTAssertEqual(registry.activeFilterIDs, ["a", "b"])

        registry.activate("unknown")
        XCTAssertEqual(registry.activeFilterIDs, ["a", "b"])

        registry.deactivate("unknown")
        XCTAssertEqual(registry.activeFilterIDs, ["a", "b"])

        registry.deactivate("a")
        XCTAssertEqual(registry.activeFilterIDs, ["b"])
    }

    func testSetActiveFiltersUnknownAndDuplicates() throws {
        let registry = FilterRegistry()
        for id in ["a", "b", "c"] {
            try registry.register(TestFilter(id: FaceFilterID(id)))
        }

        registry.setActive(["c", "a", "c", "unknown"])
        XCTAssertEqual(registry.activeFilterIDs, ["c", "a"])

        registry.setActive(["a", "c", "b"])
        XCTAssertEqual(registry.activeFilterIDs, ["a", "c", "b"])
    }

    func testSnapshotUsesActiveOrder() throws {
        let registry = FilterRegistry()
        for id in ["a", "b", "c"] {
            try registry.register(TestFilter(id: FaceFilterID(id)))
        }
        XCTAssertTrue(registry.snapshot().isEmpty)

        registry.setActive(["c", "a"])
        let snapshot = registry.snapshot()
        XCTAssertEqual(snapshot.filters.map(\.id), ["c", "a"])
        XCTAssertEqual(snapshot.activeFilterIDs, ["c", "a"])
        XCTAssertFalse(snapshot.isEmpty)
    }

    func testUnregisterRemovesFromEverything() throws {
        let registry = FilterRegistry()
        try registry.register(TestFilter(id: "a"))
        registry.activate("a")

        registry.unregister("a")
        XCTAssertFalse(registry.contains("a"))
        XCTAssertTrue(registry.activeFilterIDs.isEmpty)
        XCTAssertTrue(registry.registeredFilters.isEmpty)
        XCTAssertNil(registry.filter(for: "a"))
        XCTAssertTrue(registry.snapshot().isEmpty)
    }

    func testChangesStreamEmits() async throws {
        let registry = FilterRegistry()
        let stream = registry.changes
        let received = expectation(description: "registered change")

        let task = Task {
            for await change in stream {
                XCTAssertEqual(change.kind, .registered)
                XCTAssertEqual(change.filterID, "a")
                XCTAssertEqual(change.activeFilterIDs, [])
                received.fulfill()
                break
            }
        }

        try registry.register(TestFilter(id: "a"))
        await fulfillment(of: [received], timeout: 2)
        task.cancel()
    }

    func testChangesStreamEmitsActivation() async throws {
        let registry = FilterRegistry()
        try registry.register(TestFilter(id: "a"))
        let stream = registry.changes
        let received = expectation(description: "activated change")

        let task = Task {
            for await change in stream {
                XCTAssertEqual(change.kind, .activated)
                XCTAssertEqual(change.activeFilterIDs, ["a"])
                received.fulfill()
                break
            }
        }

        registry.activate("a")
        await fulfillment(of: [received], timeout: 2)
        task.cancel()
    }
}

final class FilterLayerTests: XCTestCase {

    private let asset = FilterAsset.image(named: "sprite")
    private let transform = FilterTransform(center: CGPoint(x: 10, y: 20),
                                            size: CGSize(width: 30, height: 40))

    func testSpriteLayer() {
        let layer = FilterLayer.sprite(asset, transform: transform, opacity: 2, zIndex: 3)
        XCTAssertEqual(layer.kind, .sprite)
        XCTAssertEqual(layer.zIndex, 3)
        XCTAssertEqual(layer.opacity, 1, accuracy: 1e-6)
        XCTAssertEqual(layer.transform, transform)
        XCTAssertEqual(layer.asset, asset)
        XCTAssertFalse(layer.occludesWithHead)
        XCTAssertNil(layer.fallback)
        XCTAssertNil(layer.transform3D)
        XCTAssertTrue(layer.isSupported(by: [.sprite]))
        XCTAssertFalse(layer.isSupported(by: [.model3D]))
    }

    func testModelLayerWithFallback() {
        let fallback = FilterLayer.sprite(asset, transform: transform)
        let transform3D = FilterTransform3D(anchorPoint: CGPoint(x: 1, y: 2), depth: 0.5)
        let layer = FilterLayer.model(asset,
                                      transform: transform3D,
                                      occludesWithHead: true,
                                      fallback: fallback)
        XCTAssertEqual(layer.kind, .model3D)
        XCTAssertTrue(layer.occludesWithHead)
        XCTAssertEqual(layer.transform3D, transform3D)
        XCTAssertNil(layer.transform)
        XCTAssertEqual(layer.fallback?.kind, .sprite)
        XCTAssertEqual(layer.fallback?.transform, transform)
    }

    private struct TestContent: FilterLayerContent {}

    func testCustomLayer() {
        let content = TestContent()
        let layer = FilterLayer.custom(content, zIndex: 5, opacity: 0.5)
        XCTAssertEqual(layer.kind, .custom)
        XCTAssertEqual(layer.zIndex, 5)
        XCTAssertEqual(layer.opacity, 0.5, accuracy: 1e-6)
        XCTAssertTrue(layer.content is TestContent)
        XCTAssertNil(layer.asset)
    }

    func testFilterAssetIdentity() {
        let a = FilterAsset.image(named: "hat")
        let b = FilterAsset.image(named: "hat")
        let c = FilterAsset(id: "image:other:hat",
                            source: .imageName("hat", bundleIdentifier: "other"))
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.hashValue, b.hashValue)
        XCTAssertNotEqual(a, c)
        XCTAssertEqual(FilterAsset.file(URL(fileURLWithPath: "/tmp/hat.usdz")).id,
                       "file:/tmp/hat.usdz")
    }
}
