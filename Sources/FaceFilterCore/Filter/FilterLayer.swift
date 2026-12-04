//
//  FilterLayer.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation

/// Marker protocol cho nội dung riêng của một renderer (escape hatch `.custom`).
/// Mỗi renderer định nghĩa protocol con, ví dụ `CoreImageLayerContent`.
public protocol FilterLayerContent: Sendable {}

/// Mô tả một thứ cần vẽ. Filter không tự vẽ; renderer vẽ những loại nó hỗ trợ.
///
/// Struct + static factory để thêm loại mới không làm vỡ API caller.
public struct FilterLayer: Sendable {

    /// Loại layer.
    public struct Kind: Hashable, Sendable, RawRepresentable, CustomStringConvertible {

        public let rawValue: String

        public init(rawValue: String) {
            self.rawValue = rawValue
        }

        public static let sprite = Kind(rawValue: "sprite")
        public static let model3D = Kind(rawValue: "model3D")
        public static let custom = Kind(rawValue: "custom")

        public var description: String { rawValue }
    }

    public let kind: Kind

    /// Layer có zIndex lớn hơn được vẽ sau (nằm trên). Cùng zIndex thì giữ thứ tự
    /// filter đăng ký.
    public var zIndex: Int

    /// 0...1. Filter tự nhân với `FaceObservation.presence`.
    public var opacity: Float

    /// Transform 2D của layer `.sprite`; `nil` với loại khác.
    public var transform: FilterTransform?

    /// Asset cần vẽ (`.sprite`, `.model`).
    public var asset: FilterAsset?

    /// Transform 3D của layer `.model`.
    public var transform3D: FilterTransform3D?

    /// Che phần model nằm sau đầu (gọng kính phía sau tai).
    public var occludesWithHead: Bool

    /// Nội dung riêng của renderer (`.custom`).
    public var content: (any FilterLayerContent)?

    /// Layer thay thế khi renderer không vẽ được `.model` (ví dụ renderer 2D).
    public var fallback: FilterLayer? { fallbackBox?.layer }

    private let fallbackBox: FallbackBox?

    private final class FallbackBox: @unchecked Sendable {
        let layer: FilterLayer

        init(_ layer: FilterLayer) {
            self.layer = layer
        }
    }

    private init(kind: Kind,
                 zIndex: Int,
                 opacity: Float,
                 transform: FilterTransform?,
                 asset: FilterAsset?,
                 transform3D: FilterTransform3D?,
                 occludesWithHead: Bool,
                 content: (any FilterLayerContent)?,
                 fallback: FilterLayer?) {
        self.kind = kind
        self.zIndex = zIndex
        self.opacity = min(max(opacity, 0), 1)
        self.transform = transform
        self.asset = asset
        self.transform3D = transform3D
        self.occludesWithHead = occludesWithHead
        self.content = content
        self.fallbackBox = fallback.map(FallbackBox.init)
    }

    /// Sprite 2D (PNG có alpha) gắn vào mặt.
    public static func sprite(_ asset: FilterAsset,
                              transform: FilterTransform,
                              opacity: Float = 1,
                              zIndex: Int = 0) -> FilterLayer {
        FilterLayer(kind: .sprite,
                    zIndex: zIndex,
                    opacity: opacity,
                    transform: transform,
                    asset: asset,
                    transform3D: nil,
                    occludesWithHead: false,
                    content: nil,
                    fallback: nil)
    }

    /// Model 3D (usdz hoặc mesh sinh bằng code). Chỉ renderer 3D vẽ được.
    ///
    /// Renderer 2D (hoặc máy dưới iOS 18) vẽ `fallback` thay thế; không có
    /// fallback thì bỏ qua và log cảnh báo một lần.
    public static func model(_ asset: FilterAsset,
                             transform: FilterTransform3D,
                             occludesWithHead: Bool = false,
                             fallback: FilterLayer? = nil,
                             opacity: Float = 1,
                             zIndex: Int = 0) -> FilterLayer {
        FilterLayer(kind: .model3D,
                    zIndex: zIndex,
                    opacity: opacity,
                    transform: nil,
                    asset: asset,
                    transform3D: transform,
                    occludesWithHead: occludesWithHead,
                    content: nil,
                    fallback: fallback)
    }

    /// Escape hatch: nội dung riêng cho một renderer cụ thể.
    public static func custom(_ content: any FilterLayerContent,
                              zIndex: Int = 0,
                              opacity: Float = 1) -> FilterLayer {
        FilterLayer(kind: .custom,
                    zIndex: zIndex,
                    opacity: min(max(opacity, 0), 1),
                    transform: nil,
                    asset: nil,
                    transform3D: nil,
                    occludesWithHead: false,
                    content: content,
                    fallback: nil)
    }

    /// Layer này có được renderer hỗ trợ trực tiếp không.
    public func isSupported(by kinds: Set<Kind>) -> Bool {
        kinds.contains(kind)
    }
}
