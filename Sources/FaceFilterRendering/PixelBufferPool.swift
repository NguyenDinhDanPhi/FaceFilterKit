//
//  PixelBufferPool.swift
//  FaceFilterRendering
//

import CoreVideo
import Foundation
import FaceFilterCore

/// Pool pixel buffer có giới hạn cho output của renderer.
///
/// Hết buffer (do frame trước còn được giữ) thì trả `nil` để pipeline bỏ frame,
/// không cấp phát thêm. Buffer dùng IOSurface và tương thích Metal/Core Image.
package final class PixelBufferPool: @unchecked Sendable {

    private struct State {
        var pool: CVPixelBufferPool?
        var width = 0
        var height = 0
    }

    private let state = LockedState(State())
    private let maximumBufferCount: Int
    private let minimumBufferCount: Int

    package init(maximumBufferCount: Int = 4, minimumBufferCount: Int = 2) {
        let maximum = max(maximumBufferCount, 1)
        self.maximumBufferCount = maximum
        self.minimumBufferCount = min(max(minimumBufferCount, 1), maximum)
    }

    /// Lấy một buffer mới. Trả `nil` nếu pool đã chạm ngưỡng.
    package func makeBuffer(width: Int, height: Int) -> CVPixelBuffer? {
        guard width > 0, height > 0 else { return nil }

        return state.withLock { state in
            if state.pool == nil || state.width != width || state.height != height {
                var pool: CVPixelBufferPool?
                let status = CVPixelBufferPoolCreate(
                    kCFAllocatorDefault,
                    Self.poolAttributes(minimum: minimumBufferCount,
                                        maximum: maximumBufferCount),
                    Self.bufferAttributes(width: width, height: height),
                    &pool
                )
                guard status == kCVReturnSuccess, let createdPool = pool else {
                    state.pool = nil
                    return nil
                }
                state.pool = createdPool
                state.width = width
                state.height = height
            }

            guard let pool = state.pool else { return nil }
            var buffer: CVPixelBuffer?
            let auxAttributes: [CFString: Any] = [
                kCVPixelBufferPoolAllocationThresholdKey: maximumBufferCount,
            ]
            let status = CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(
                kCFAllocatorDefault,
                pool,
                auxAttributes as CFDictionary,
                &buffer
            )
            guard status == kCVReturnSuccess else { return nil }
            return buffer
        }
    }

    package func flush() {
        state.withLock { state in
            state.pool = nil
            state.width = 0
            state.height = 0
        }
    }

    private static func poolAttributes(minimum: Int, maximum: Int) -> CFDictionary {
        [
            kCVPixelBufferPoolMinimumBufferCountKey: minimum,
            kCVPixelBufferPoolAllocationThresholdKey: maximum,
        ] as CFDictionary
    }

    private static func bufferAttributes(width: Int, height: Int) -> CFDictionary {
        [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey: width,
            kCVPixelBufferHeightKey: height,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
            kCVPixelBufferMetalCompatibilityKey: true,
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
        ] as CFDictionary
    }
}
