//
//  StickerFilter.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation

/// Filter chỉ là ảnh 2D gắn vào mặt, khai báo bằng config (Codable). Không cần
/// viết code render.
///
/// Kính và râu built-in cũng được viết bằng `StickerFilter` (preset `.eyes`,
/// `.upperLip`).
public struct StickerFilter: FaceFilter {

    /// Tham chiếu asset trong config JSON: ảnh trong bundle hoặc file.
    public struct AssetReference: Sendable, Codable, Equatable {

        public var name: String?
        public var bundle: String?
        public var url: URL?

        public init(name: String? = nil, bundle: String? = nil, url: URL? = nil) {
            self.name = name
            self.bundle = bundle
            self.url = url
        }

        public static func image(named name: String, in bundle: Bundle = .main) -> AssetReference {
            AssetReference(name: name, bundle: bundle === Bundle.main ? nil : bundle.bundleIdentifier)
        }

        public static func file(_ url: URL) -> AssetReference {
            AssetReference(url: url)
        }

        /// Đổi sang `FilterAsset` mà renderer hiểu.
        public var filterAsset: FilterAsset {
            if let url {
                return .file(url)
            }
            let bundleName = bundle ?? "main"
            let resolvedBundle: Bundle
            if bundleName == "main" {
                resolvedBundle = .main
            } else {
                resolvedBundle = Bundle(identifier: bundleName) ?? .main
            }
            return .image(named: name ?? "", in: resolvedBundle)
        }
    }

    /// Config đầy đủ, decode được từ JSON.
    public struct Configuration: Sendable, Codable, Equatable {

        public var id: FaceFilterID
        public var displayName: String?
        public var asset: AssetReference
        public var placement: StickerPlacement
        public var opacity: Float
        /// `nil` → theo thứ tự đăng ký filter.
        public var zIndex: Int?
        /// Tỉ lệ rộng/cao của ảnh. `nil` → 1 (ảnh vuông).
        /// Nên đặt giá trị thật để ảnh không bị méo.
        public var aspectRatio: CGFloat?

        public init(id: FaceFilterID,
                    displayName: String? = nil,
                    asset: AssetReference,
                    placement: StickerPlacement,
                    opacity: Float = 1,
                    zIndex: Int? = nil,
                    aspectRatio: CGFloat? = nil) {
            self.id = id
            self.displayName = displayName
            self.asset = asset
            self.placement = placement
            self.opacity = opacity
            self.zIndex = zIndex
            self.aspectRatio = aspectRatio
        }

        private enum CodingKeys: String, CodingKey {
            case id, displayName, asset, placement, opacity, zIndex, aspectRatio
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.init(id: try container.decode(FaceFilterID.self, forKey: .id),
                      displayName: try container.decodeIfPresent(String.self, forKey: .displayName),
                      asset: try container.decode(AssetReference.self, forKey: .asset),
                      placement: try container.decode(StickerPlacement.self, forKey: .placement),
                      opacity: try container.decodeIfPresent(Float.self, forKey: .opacity) ?? 1,
                      zIndex: try container.decodeIfPresent(Int.self, forKey: .zIndex),
                      aspectRatio: try container.decodeIfPresent(CGFloat.self, forKey: .aspectRatio))
        }
    }

    public let configuration: Configuration

    /// Asset đã resolve, dùng cho `assets` và mỗi frame.
    public let asset: FilterAsset

    public init(configuration: Configuration) {
        self.configuration = configuration
        self.asset = configuration.asset.filterAsset
    }

    /// Cách ngắn: tỉ lệ ảnh lấy từ file (hoặc `aspectRatio`), các giá trị khác
    /// theo placement.
    public init(id: FaceFilterID,
                image name: String,
                in bundle: Bundle = .main,
                placement: StickerPlacement,
                aspectRatio: CGFloat? = nil) {
        self.init(configuration: Configuration(id: id,
                                               asset: .image(named: name, in: bundle),
                                               placement: placement,
                                               aspectRatio: aspectRatio))
    }

    // MARK: - FaceFilter

    public var id: FaceFilterID { configuration.id }

    public var displayName: String { configuration.displayName ?? configuration.id.rawValue }

    public var assets: [FilterAsset] { [asset] }

    public func layers(for face: FaceObservation, in context: FilterContext) -> [FilterLayer] {
        StickerFilter.layers(for: face,
                             in: context,
                             asset: asset,
                             placement: configuration.placement,
                             aspectRatio: configuration.aspectRatio,
                             opacity: configuration.opacity,
                             zIndex: configuration.zIndex)
    }

    /// Đặt sticker với asset và placement cho trước. Dùng cho filter built-in hoặc
    /// filter tự có asset riêng mà vẫn muốn toán đặt của `StickerFilter`.
    public static func layers(for face: FaceObservation,
                              in context: FilterContext,
                              asset: FilterAsset,
                              placement: StickerPlacement,
                              aspectRatio: CGFloat? = nil,
                              opacity: Float = 1,
                              zIndex: Int? = nil) -> [FilterLayer] {
        let points = placement.anchor.points(on: face)
        guard !points.isEmpty else { return [] }

        let finalOpacity = min(max(opacity, 0), 1) * min(max(face.presence, 0), 1)
        guard finalOpacity > 0 else { return [] }

        var layers: [FilterLayer] = []
        layers.reserveCapacity(points.count)

        for (index, anchorPoint) in points.enumerated() {
            let isSecond = index > 0
            let isMirrored = isSecond && placement.mirrorsSecond
            let offset = placement.offset
            let effectiveOffset = isMirrored ? CGVector(dx: -offset.dx, dy: offset.dy) : offset

            let transform = FilterPlacement.transform(
                on: face,
                anchorPoint: anchorPoint,
                width: placement.width,
                aspectRatio: aspectRatio ?? 1,
                offset: effectiveOffset,
                rotation: placement.rotation,
                yawPerspective: placement.yawPerspective,
                pivot: placement.pivot,
                mirrored: isMirrored
            )

            layers.append(.sprite(asset,
                                  transform: transform,
                                  opacity: finalOpacity,
                                  zIndex: zIndex ?? 0))
        }
        return layers
    }
}
