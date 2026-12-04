//
//  PipelineMetrics.swift
//  FaceFilterCore
//

import Foundation

/// Thống kê của pipeline. Bản sao bất biến đọc từ `FaceFilterPipeline.metrics`.
public struct PipelineMetrics: Sendable, Equatable {

    /// Số frame đã gọi `process`.
    public var processedFrames: Int = 0

    /// Bỏ qua vì không có filter nào bật (không gọi tracker, không render).
    public var skippedNoFilterFrames: Int = 0

    /// Bỏ qua vì chưa có kết quả tracking khớp frame hiện tại.
    public var skippedNoTrackingFrames: Int = 0

    /// Số frame đã vẽ filter thành công.
    public var renderedFrames: Int = 0

    /// Số frame renderer ném lỗi (pipeline trả frame gốc).
    public var failedRenderFrames: Int = 0

    /// Số frame filter bật nhưng không sinh layer nào (ví dụ chưa thấy mặt).
    public var emptyLayerFrames: Int = 0

    // Thời gian các bước của frame gần nhất (giây).
    public var lastTrackingTime: TimeInterval = 0
    public var lastSmoothingTime: TimeInterval = 0
    public var lastFilterTime: TimeInterval = 0
    public var lastRenderTime: TimeInterval = 0
    public var lastFrameTime: TimeInterval = 0

    public var lastFaceCount: Int = 0
    public var lastLayerCount: Int = 0

    /// Tỉ lệ frame được render / frame xử lý.
    public var renderRatio: Double {
        guard processedFrames > 0 else { return 0 }
        return Double(renderedFrames) / Double(processedFrames)
    }

    public init() {}
}
