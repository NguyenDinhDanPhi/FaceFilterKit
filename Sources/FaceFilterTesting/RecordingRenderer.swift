//
//  RecordingRenderer.swift
//  FaceFilterTesting
//

import Foundation
import FaceFilterCore

/// Renderer giả: ghi lại layer/frame và trả frame gốc (hoặc frame tự tạo).
public final class RecordingRenderer: FaceFilterRenderer, @unchecked Sendable {

    public struct RenderCall: Sendable {
        public let layers: [FilterLayer]
        public let frame: VideoFrame

        public init(layers: [FilterLayer], frame: VideoFrame) {
            self.layers = layers
            self.frame = frame
        }
    }

    private struct State {
        var calls: [RenderCall] = []
        var preloadedAssets: [FilterAsset] = []
        var preloadCallCount = 0
    }

    public let supportedLayerKinds: Set<FilterLayer.Kind>
    public let errorToThrow: FaceFilterError?
    public let preloadError: FaceFilterError?
    private let output: (@Sendable (VideoFrame) -> VideoFrame)?
    private let state = LockedState(State())

    public init(supportedLayerKinds: Set<FilterLayer.Kind> = [.sprite, .custom],
                errorToThrow: FaceFilterError? = nil,
                preloadError: FaceFilterError? = nil,
                output: (@Sendable (VideoFrame) -> VideoFrame)? = nil) {
        self.supportedLayerKinds = supportedLayerKinds
        self.errorToThrow = errorToThrow
        self.preloadError = preloadError
        self.output = output
    }

    public func preload(_ assets: [FilterAsset]) async throws {
        state.withLock { state in
            state.preloadCallCount += 1
            state.preloadedAssets.append(contentsOf: assets)
        }
        if let preloadError {
            throw preloadError
        }
    }

    public func render(_ layers: [FilterLayer], onto frame: VideoFrame) throws -> VideoFrame {
        state.withLock { $0.calls.append(RenderCall(layers: layers, frame: frame)) }
        if let errorToThrow {
            throw errorToThrow
        }
        return output?(frame) ?? frame
    }

    // MARK: - Test helpers

    public var renderCalls: [RenderCall] {
        state.withLock { $0.calls }
    }

    public var renderCallCount: Int {
        state.withLock { $0.calls.count }
    }

    public var lastLayers: [FilterLayer]? {
        state.withLock { $0.calls.last?.layers }
    }

    public var lastFrame: VideoFrame? {
        state.withLock { $0.calls.last?.frame }
    }

    public var preloadedAssets: [FilterAsset] {
        state.withLock { $0.preloadedAssets }
    }

    public var preloadCallCount: Int {
        state.withLock { $0.preloadCallCount }
    }
}
