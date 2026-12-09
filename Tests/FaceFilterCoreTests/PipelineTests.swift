//
//  PipelineTests.swift
//  FaceFilterCoreTests
//

import CoreGraphics
import CoreMedia
import XCTest
import FaceFilterTesting
@testable import FaceFilterCore

private struct LayerFilter: FaceFilter {
    let id: FaceFilterID
    let zIndex: Int
    let assetName: String

    init(id: FaceFilterID, zIndex: Int = 0, assetName: String = "sprite") {
        self.id = id
        self.zIndex = zIndex
        self.assetName = assetName
    }

    var assets: [FilterAsset] { [FilterAsset.image(named: assetName)] }

    func layers(for face: FaceObservation, in context: FilterContext) -> [FilterLayer] {
        let transform = FilterTransform(center: CGPoint(x: 10, y: 10),
                                        size: CGSize(width: 5, height: 5))
        return [.sprite(FilterAsset.image(named: assetName),
                        transform: transform,
                        opacity: face.presence,
                        zIndex: zIndex)]
    }
}

private struct ModelWithFallbackFilter: FaceFilter {
    let id: FaceFilterID = "model.withFallback"
    private let asset = FilterAsset.image(named: "model")

    func layers(for face: FaceObservation, in context: FilterContext) -> [FilterLayer] {
        let transform3D = FilterTransform3D(anchorPoint: CGPoint(x: 100, y: 100), depth: 0.5)
        let fallback = FilterLayer.sprite(asset,
                                          transform: FilterTransform(center: .zero,
                                                                     size: CGSize(width: 10, height: 10)))
        return [.model(asset, transform: transform3D, fallback: fallback, opacity: 0.5, zIndex: 7)]
    }
}

private struct CustomLayerFilter: FaceFilter {
    private struct Content: FilterLayerContent {}

    let id: FaceFilterID = "custom.only"

    func layers(for face: FaceObservation, in context: FilterContext) -> [FilterLayer] {
        [.custom(Content())]
    }
}

private struct ContextAwareFilter: FaceFilter {
    let id: FaceFilterID = "context.aware"

    func layers(for face: FaceObservation, in context: FilterContext) -> [FilterLayer] {
        let transform = FilterTransform(center: .zero, size: CGSize(width: 1, height: 1))
        return (0..<context.faces.count).map { index in
            .sprite(FilterAsset.image(named: "ctx"), transform: transform, zIndex: index)
        }
    }
}

final class FaceFilterPipelineTests: XCTestCase {

    private func makePipeline(registry: FilterRegistry,
                              provider: MockFaceTrackingProvider,
                              renderer: RecordingRenderer,
                              smoothing: SmoothingConfiguration = .none) -> FaceFilterPipeline {
        FaceFilterPipeline(registry: registry,
                           trackingProvider: provider,
                           renderer: renderer,
                           smoothing: smoothing)
    }

    private func frame(timestamp: CMTime = .zero,
                       size: CGSize = CGSize(width: 720, height: 1280)) -> VideoFrame {
        VideoFrame.fixture(width: Int(size.width), height: Int(size.height), timestamp: timestamp)
    }

    func testNoActiveFiltersSkipsTrackingAndRendering() throws {
        let registry = FilterRegistry()
        try registry.register(LayerFilter(id: "registered.only"))

        let provider = MockFaceTrackingProvider(result: .fixture())
        let renderer = RecordingRenderer()
        let pipeline = makePipeline(registry: registry, provider: provider, renderer: renderer)

        let input = frame()
        let output = pipeline.process(input)

        XCTAssertTrue(output.pixelBuffer === input.pixelBuffer)
        XCTAssertEqual(provider.submitCount, 0)
        XCTAssertEqual(renderer.renderCallCount, 0)
        XCTAssertEqual(pipeline.metrics.processedFrames, 1)
        XCTAssertEqual(pipeline.metrics.skippedNoFilterFrames, 1)
        XCTAssertEqual(pipeline.metrics.renderedFrames, 0)
    }

    func testActiveFilterRendersLayer() throws {
        let registry = FilterRegistry()
        try registry.register(LayerFilter(id: "sprite"))
        registry.activate("sprite")

        let provider = MockFaceTrackingProvider(result: .fixture())
        let renderer = RecordingRenderer()
        let pipeline = makePipeline(registry: registry, provider: provider, renderer: renderer)

        let input = frame()
        let output = pipeline.process(input)

        XCTAssertEqual(provider.submitCount, 1)
        XCTAssertEqual(renderer.renderCallCount, 1)
        XCTAssertEqual(renderer.lastLayers?.count, 1)
        XCTAssertEqual(renderer.lastLayers?.first?.kind, .sprite)
        XCTAssertEqual(renderer.lastLayers?.first?.opacity ?? -1, 1, accuracy: 1e-6)
        XCTAssertEqual(pipeline.metrics.renderedFrames, 1)
        XCTAssertEqual(pipeline.metrics.lastFaceCount, 1)
        XCTAssertEqual(pipeline.metrics.lastLayerCount, 1)
        XCTAssertGreaterThanOrEqual(pipeline.metrics.lastFrameTime, 0)
        // RecordingRenderer trả nguyên frame vào.
        XCTAssertTrue(output.pixelBuffer === input.pixelBuffer)
    }

    func testNoTrackingResultSkipsRendering() throws {
        let registry = FilterRegistry()
        try registry.register(LayerFilter(id: "sprite"))
        registry.activate("sprite")

        let provider = MockFaceTrackingProvider()
        let renderer = RecordingRenderer()
        let pipeline = makePipeline(registry: registry, provider: provider, renderer: renderer)

        let input = frame()
        let output = pipeline.process(input)

        XCTAssertEqual(provider.submitCount, 1)
        XCTAssertEqual(renderer.renderCallCount, 0)
        XCTAssertTrue(output.pixelBuffer === input.pixelBuffer)
        XCTAssertEqual(pipeline.metrics.skippedNoTrackingFrames, 1)
    }

    func testFrameSizeMismatchSkipsRendering() throws {
        let registry = FilterRegistry()
        try registry.register(LayerFilter(id: "sprite"))
        registry.activate("sprite")

        let provider = MockFaceTrackingProvider(
            result: .fixture(frameSize: CGSize(width: 640, height: 480))
        )
        let renderer = RecordingRenderer()
        let pipeline = makePipeline(registry: registry, provider: provider, renderer: renderer)

        _ = pipeline.process(frame())
        XCTAssertEqual(renderer.renderCallCount, 0)
        XCTAssertEqual(pipeline.metrics.skippedNoTrackingFrames, 1)
    }

    func testLayersAreSortedByZIndex() throws {
        let registry = FilterRegistry()
        try registry.register(LayerFilter(id: "top", zIndex: 10, assetName: "top"))
        try registry.register(LayerFilter(id: "bottom", zIndex: 1, assetName: "bottom"))
        registry.setActive(["top", "bottom"])

        let provider = MockFaceTrackingProvider(result: .fixture())
        let renderer = RecordingRenderer()
        let pipeline = makePipeline(registry: registry, provider: provider, renderer: renderer)

        _ = pipeline.process(frame())
        XCTAssertEqual(renderer.lastLayers?.map(\.zIndex), [1, 10])
    }

    func testMultipleFacesProduceLayerPerFace() throws {
        let registry = FilterRegistry()
        try registry.register(LayerFilter(id: "sprite"))
        registry.activate("sprite")

        let faces = [
            FaceObservation.fixture(id: FaceID(1)),
            FaceObservation.fixture(id: FaceID(2),
                                    leftPupil: CGPoint(x: 500, y: 700),
                                    rightPupil: CGPoint(x: 620, y: 700)),
        ]
        let provider = MockFaceTrackingProvider(result: .fixture(faces: faces))
        let renderer = RecordingRenderer()
        let pipeline = makePipeline(registry: registry, provider: provider, renderer: renderer)

        _ = pipeline.process(frame())
        XCTAssertEqual(renderer.lastLayers?.count, 2)
        XCTAssertEqual(pipeline.metrics.lastFaceCount, 2)
        XCTAssertEqual(pipeline.latestFaces().count, 2)
    }

    func testContextContainsAllFaces() throws {
        let registry = FilterRegistry()
        try registry.register(ContextAwareFilter())
        registry.activate("context.aware")

        let faces = [
            FaceObservation.fixture(id: FaceID(1)),
            FaceObservation.fixture(id: FaceID(2),
                                    leftPupil: CGPoint(x: 500, y: 700),
                                    rightPupil: CGPoint(x: 620, y: 700)),
        ]
        let provider = MockFaceTrackingProvider(result: .fixture(faces: faces))
        let renderer = RecordingRenderer()
        let pipeline = makePipeline(registry: registry, provider: provider, renderer: renderer)

        _ = pipeline.process(frame())
        // 2 mặt × 2 layer mỗi lần gọi → 4 layer.
        XCTAssertEqual(renderer.lastLayers?.count, 4)
    }

    func testModelLayerUsesFallbackWhenRendererIs2D() throws {
        let registry = FilterRegistry()
        try registry.register(ModelWithFallbackFilter())
        registry.activate("model.withFallback")

        let provider = MockFaceTrackingProvider(result: .fixture())
        let renderer = RecordingRenderer(supportedLayerKinds: [.sprite])
        let pipeline = makePipeline(registry: registry, provider: provider, renderer: renderer)

        _ = pipeline.process(frame())
        XCTAssertEqual(renderer.renderCallCount, 1)
        XCTAssertEqual(renderer.lastLayers?.count, 1)
        XCTAssertEqual(renderer.lastLayers?.first?.kind, .sprite)
        XCTAssertEqual(renderer.lastLayers?.first?.opacity ?? -1, 0.5, accuracy: 1e-6)
        XCTAssertEqual(renderer.lastLayers?.first?.zIndex, 7)
        XCTAssertEqual(pipeline.metrics.renderedFrames, 1)
    }

    func testUnsupportedLayerWithoutFallbackSkipsRender() throws {
        let registry = FilterRegistry()
        try registry.register(CustomLayerFilter())
        registry.activate("custom.only")

        let provider = MockFaceTrackingProvider(result: .fixture())
        let renderer = RecordingRenderer(supportedLayerKinds: [.sprite])
        let pipeline = makePipeline(registry: registry, provider: provider, renderer: renderer)

        let input = frame()
        let output = pipeline.process(input)
        XCTAssertEqual(renderer.renderCallCount, 0)
        XCTAssertTrue(output.pixelBuffer === input.pixelBuffer)
        XCTAssertEqual(pipeline.metrics.emptyLayerFrames, 1)
    }

    func testRendererErrorFallsBackToOriginalFrame() throws {
        let registry = FilterRegistry()
        try registry.register(LayerFilter(id: "sprite"))
        registry.activate("sprite")

        let provider = MockFaceTrackingProvider(result: .fixture())
        let renderer = RecordingRenderer(
            errorToThrow: FaceFilterError(.recordingFailed, "render boom")
        )
        let pipeline = makePipeline(registry: registry, provider: provider, renderer: renderer)

        let input = frame()
        let output = pipeline.process(input)
        XCTAssertTrue(output.pixelBuffer === input.pixelBuffer)
        XCTAssertEqual(pipeline.metrics.failedRenderFrames, 1)
        XCTAssertEqual(pipeline.metrics.renderedFrames, 0)
    }

    func testPresenceFadeThroughPipeline() throws {
        let registry = FilterRegistry()
        try registry.register(LayerFilter(id: "sprite"))
        registry.activate("sprite")

        let config = SmoothingConfiguration(mode: .none, lostFaceGracePeriod: 0.3, fadeDuration: 0.2)
        let provider = MockFaceTrackingProvider(result: .fixture())
        let renderer = RecordingRenderer()
        let pipeline = makePipeline(registry: registry,
                                    provider: provider,
                                    renderer: renderer,
                                    smoothing: config)

        _ = pipeline.process(frame(timestamp: CMTime(value: 0, timescale: 1000)))
        XCTAssertEqual(pipeline.latestFaces().first?.presence ?? -1, 0, accuracy: 1e-6)
        XCTAssertEqual(renderer.lastLayers?.first?.opacity ?? -1, 0, accuracy: 1e-6)

        _ = pipeline.process(frame(timestamp: CMTime(value: 200, timescale: 1000)))
        XCTAssertEqual(pipeline.latestFaces().first?.presence ?? -1, 1, accuracy: 1e-6)
        XCTAssertEqual(renderer.lastLayers?.first?.opacity ?? -1, 1, accuracy: 1e-6)
    }

    func testLostFaceIsHeldThenRemoved() throws {
        let registry = FilterRegistry()
        try registry.register(LayerFilter(id: "sprite"))
        registry.activate("sprite")

        let config = SmoothingConfiguration(mode: .none, lostFaceGracePeriod: 0.1, fadeDuration: 0.1)
        let provider = MockFaceTrackingProvider(result: .fixture())
        let renderer = RecordingRenderer()
        let pipeline = makePipeline(registry: registry,
                                    provider: provider,
                                    renderer: renderer,
                                    smoothing: config)

        _ = pipeline.process(frame(timestamp: CMTime(value: 0, timescale: 1000)))
        _ = pipeline.process(frame(timestamp: CMTime(value: 100, timescale: 1000)))
        XCTAssertEqual(pipeline.latestFaces().count, 1)

        provider.setResult(.fixture(faces: []))
        _ = pipeline.process(frame(timestamp: CMTime(value: 150, timescale: 1000)))
        XCTAssertEqual(pipeline.latestFaces().count, 1) // còn trong grace

        _ = pipeline.process(frame(timestamp: CMTime(value: 300, timescale: 1000)))
        XCTAssertTrue(pipeline.latestFaces().isEmpty)
    }

    func testResetClearsStateAndProvider() throws {
        let registry = FilterRegistry()
        try registry.register(LayerFilter(id: "sprite"))
        registry.activate("sprite")

        let provider = MockFaceTrackingProvider(result: .fixture())
        let renderer = RecordingRenderer()
        let pipeline = makePipeline(registry: registry, provider: provider, renderer: renderer)

        _ = pipeline.process(frame())
        XCTAssertEqual(pipeline.latestFaces().count, 1)
        XCTAssertEqual(pipeline.metrics.processedFrames, 1)

        pipeline.reset()
        XCTAssertEqual(provider.resetCount, 1)
        XCTAssertTrue(pipeline.latestFaces().isEmpty)
        XCTAssertEqual(pipeline.metrics.processedFrames, 0)
        XCTAssertEqual(pipeline.metrics.renderedFrames, 0)
    }

    func testRenderRatio() throws {
        let registry = FilterRegistry()
        try registry.register(LayerFilter(id: "sprite"))
        registry.activate("sprite")

        let provider = MockFaceTrackingProvider(result: .fixture())
        let renderer = RecordingRenderer()
        let pipeline = makePipeline(registry: registry, provider: provider, renderer: renderer)

        XCTAssertEqual(pipeline.metrics.renderRatio, 0)
        _ = pipeline.process(frame())
        XCTAssertEqual(pipeline.metrics.renderRatio, 1, accuracy: 1e-9)
    }
}
