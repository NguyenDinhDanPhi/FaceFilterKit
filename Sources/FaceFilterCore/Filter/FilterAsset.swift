//
//  FilterAsset.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation

/// Asset của filter: ảnh trong bundle, ảnh đã giải mã, hoặc file (png/usdz/scn).
///
/// Renderer nạp và cache theo `id`. Hai asset cùng `id` được coi là một.
public struct FilterAsset: Hashable, @unchecked Sendable {

    public enum Source {
        /// Tên file (không cần extension) trong bundle. `nil` bundleIdentifier = main bundle.
        case imageName(String, bundleIdentifier: String?)
        case image(CGImage)
        /// Model 3D trong bundle (usdz/reality), dùng bởi renderer 3D.
        case model(String, bundleIdentifier: String?)
        case file(URL)
    }

    /// ID dùng để cache. Phải ổn định qua các lần gọi.
    public let id: String
    public let source: Source

    public init(id: String, source: Source) {
        self.id = id
        self.source = source
    }

    public static func image(named name: String, in bundle: Bundle = .main) -> FilterAsset {
        let bundleIdentifier = (bundle === Bundle.main) ? nil : bundle.bundleIdentifier
        let suffix = bundleIdentifier ?? "main"
        return FilterAsset(id: "image:\(suffix):\(name)",
                           source: .imageName(name, bundleIdentifier: bundleIdentifier))
    }

    public static func image(_ image: CGImage, id: String) -> FilterAsset {
        FilterAsset(id: "image:\(id)", source: .image(image))
    }

    /// Model 3D trong bundle. Renderer 2D bỏ qua và dùng layer fallback.
    public static func model(named name: String, in bundle: Bundle = .main) -> FilterAsset {
        let bundleIdentifier = (bundle === Bundle.main) ? nil : bundle.bundleIdentifier
        let suffix = bundleIdentifier ?? "main"
        return FilterAsset(id: "model:\(suffix):\(name)",
                           source: .model(name, bundleIdentifier: bundleIdentifier))
    }

    public static func file(_ url: URL) -> FilterAsset {
        FilterAsset(id: "file:\(url.path)", source: .file(url))
    }

    public static func == (lhs: FilterAsset, rhs: FilterAsset) -> Bool {
        lhs.id == rhs.id
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
