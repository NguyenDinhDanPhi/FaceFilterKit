//
//  FaceFilterRenderer.swift
//  FaceFilterCore
//

import Foundation

/// Vẽ layer lên frame. Mặc định: `CoreImageFilterRenderer` (2D).
///
/// Renderer chỉ vẽ các loại trong `supportedLayerKinds`. Pipeline thay layer
/// `.model` bằng `fallback` (nếu có) trước khi gọi render; layer không vẽ được
/// thì bị bỏ qua và log cảnh báo một lần.
public protocol FaceFilterRenderer: AnyObject, Sendable {

    var supportedLayerKinds: Set<FilterLayer.Kind> { get }

    /// Nạp asset trước (giải mã ảnh, nạp model). Gọi khi filter được bật.
    func preload(_ assets: [FilterAsset]) async throws

    /// Gọi trên queue pipeline. Trả frame mới (buffer từ pool), không sửa frame
    /// vào. Không được chặn lâu.
    func render(_ layers: [FilterLayer], onto frame: VideoFrame) throws -> VideoFrame
}
