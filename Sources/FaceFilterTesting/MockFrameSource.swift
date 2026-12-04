//
//  MockFrameSource.swift
//  FaceFilterTesting
//

import Foundation
import FaceFilterCore

/// Nguồn frame giả: caller tự gọi `emit(_:)`.
public final class MockFrameSource: VideoFrameSource, @unchecked Sendable {

    private struct State {
        var handler: (@Sendable (VideoFrame) -> Void)?
        var queue: DispatchQueue?
        var startCount = 0
        var stopCount = 0
    }

    private let state = LockedState(State())

    public init() {}

    public func setFrameHandler(_ handler: (@Sendable (VideoFrame) -> Void)?, queue: DispatchQueue) {
        state.withLock {
            $0.handler = handler
            $0.queue = queue
        }
    }

    public func start() async throws {
        state.withLock { $0.startCount += 1 }
    }

    public func stop() async {
        state.withLock { $0.stopCount += 1 }
    }

    /// Phát một frame qua handler (nếu có) trên queue đã đăng ký.
    public func emit(_ frame: VideoFrame) {
        let snapshot = state.withLock { ($0.handler, $0.queue) }
        if let queue = snapshot.1 {
            queue.async { snapshot.0?(frame) }
        } else {
            snapshot.0?(frame)
        }
    }

    public var startCount: Int {
        state.withLock { $0.startCount }
    }

    public var stopCount: Int {
        state.withLock { $0.stopCount }
    }
}
