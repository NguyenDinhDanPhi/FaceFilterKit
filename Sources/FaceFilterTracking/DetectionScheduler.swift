//
//  DetectionScheduler.swift
//  FaceFilterTracking
//

import Foundation
import FaceFilterCore

/// Quyết định frame nào cần chạy Vision.
///
/// - Chỉ detect 1/N frame.
/// - Khi Vision còn đang chạy thì bỏ frame (`.busy`), không xếp hàng.
/// - `reset()` tăng `generation`; kết quả của lần detect cũ bị bỏ.
final class DetectionScheduler: @unchecked Sendable {

    struct Configuration: Sendable, Equatable {

        /// Detect mỗi N frame. 1 = mọi frame.
        var framesPerDetection: Int

        init(framesPerDetection: Int = 2) {
            self.framesPerDetection = max(framesPerDetection, 1)
        }
    }

    enum Action: Equatable {
        case detect(generation: UInt64)
        case skip
        case busy
    }

    private struct State {
        var frameIndex = 0
        var isDetecting = false
        var generation: UInt64 = 0
        var framesPerDetection: Int
    }

    let configuration: Configuration
    private let state: LockedState<State>

    init(configuration: Configuration = .init()) {
        self.configuration = configuration
        self.state = LockedState(State(framesPerDetection: configuration.framesPerDetection))
    }

    /// N hiện tại (có thể đã được adaptive thay đổi).
    var currentFramesPerDetection: Int {
        state.withLock { $0.framesPerDetection }
    }

    /// Đổi N ngay từ lần gọi `nextAction()` tiếp theo.
    func setFramesPerDetection(_ value: Int) {
        state.withLock { $0.framesPerDetection = max(value, 1) }
    }

    /// Gọi một lần cho mỗi frame được submit.
    func nextAction() -> Action {
        state.withLock { state in
            guard !state.isDetecting else { return .busy }

            let shouldDetect = state.frameIndex % state.framesPerDetection == 0
            state.frameIndex += 1

            if shouldDetect {
                state.isDetecting = true
                return .detect(generation: state.generation)
            }
            return .skip
        }
    }

    /// Gọi khi Vision xong. Trả `false` nếu generation đã cũ (bị `reset`).
    @discardableResult
    func finish(generation: UInt64) -> Bool {
        state.withLock { state in
            guard state.generation == generation else { return false }
            state.isDetecting = false
            return true
        }
    }

    /// Bỏ mọi kết quả đang chạy và bắt đầu lại bộ đếm.
    func reset() {
        state.withLock { state in
            state.generation &+= 1
            state.isDetecting = false
            state.frameIndex = 0
        }
    }

    var generation: UInt64 {
        state.withLock { $0.generation }
    }

    var isDetecting: Bool {
        state.withLock { $0.isDetecting }
    }
}
