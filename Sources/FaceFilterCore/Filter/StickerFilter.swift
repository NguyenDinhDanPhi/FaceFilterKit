//
//  StickerFilter.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation
import simd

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
            let configuration = Configuration(
                id: try container.decode(FaceFilterID.self, forKey: .id),
                displayName: try container.decodeIfPresent(String.self, forKey: .displayName),
                asset: try container.decode(AssetReference.self, forKey: .asset),
                placement: try container.decode(StickerPlacement.self, forKey: .placement),
                opacity: try container.decodeIfPresent(Float.self, forKey: .opacity) ?? 1,
                zIndex: try container.decodeIfPresent(Int.self, forKey: .zIndex),
                aspectRatio: try container.decodeIfPresent(CGFloat.self, forKey: .aspectRatio)
            )
            try configuration.validate()
            self = configuration
        }

        /// Decode JSON kèm thông báo lỗi có đường dẫn key.
        public static func decode(from data: Data) throws -> Configuration {
            do {
                let configuration = try JSONDecoder().decode(Configuration.self, from: data)
                try configuration.validate()
                return configuration
            } catch let error as FaceFilterError {
                throw error
            } catch {
                throw FaceFilterError(.configurationFailed,
                                      "StickerFilter JSON: \(Self.message(for: error))")
            }
        }

        /// Đọc và decode JSON từ file.
        public static func load(from url: URL) throws -> Configuration {
            let data: Data
            do {
                data = try Data(contentsOf: url)
            } catch {
                throw FaceFilterError(.configurationFailed,
                                      "Không đọc được \(url.lastPathComponent): \(error.localizedDescription)")
            }
            return try decode(from: data)
        }

        /// Kiểm tra các trường bắt buộc sau khi decode.
        public func validate() throws {
            guard asset.url != nil || !(asset.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw FaceFilterError(.configurationFailed,
                                      "StickerFilter JSON: asset cần 'name' hoặc 'url'")
            }
            if let aspectRatio {
                guard aspectRatio.isFinite, aspectRatio > 0 else {
                    throw FaceFilterError(.configurationFailed,
                                          "StickerFilter JSON: aspectRatio phải > 0")
                }
            }
            guard opacity.isFinite, opacity >= 0, opacity <= 1 else {
                throw FaceFilterError(.configurationFailed,
                                      "StickerFilter JSON: opacity phải trong 0...1")
            }
        }

        private static func message(for error: Error) -> String {
            guard let decodingError = error as? DecodingError else {
                return error.localizedDescription
            }
            switch decodingError {
            case let .keyNotFound(key, context):
                return "thiếu key '\(key.stringValue)' tại \(path(context.codingPath))"
            case let .typeMismatch(type, context):
                return "sai kiểu tại \(path(context.codingPath)), mong đợi \(type)"
            case let .valueNotFound(type, context):
                return "thiếu giá trị \(type) tại \(path(context.codingPath))"
            case let .dataCorrupted(context):
                return "dữ liệu không hợp lệ tại \(path(context.codingPath)): \(context.debugDescription)"
            @unknown default:
                return decodingError.localizedDescription
            }
        }

        private static func path(_ codingPath: [CodingKey]) -> String {
            guard !codingPath.isEmpty else { return "<root>" }
            return codingPath.map { key in
                if let index = key.intValue { return "[\(index)]" }
                return key.stringValue
            }.joined(separator: ".")
        }
    }

    public let configuration: Configuration

    /// Asset đã resolve, dùng cho `assets` và mỗi frame.
    public let asset: FilterAsset

    public init(configuration: Configuration) {
        self.configuration = configuration
        self.asset = configuration.asset.filterAsset
    }

    /// Tạo filter từ JSON, lỗi decode có thông báo key rõ ràng.
    public init(json data: Data) throws {
        self.init(configuration: try Configuration.decode(from: data))
    }

    /// Tạo filter từ file JSON.
    public init(jsonAt url: URL) throws {
        self.init(configuration: try Configuration.load(from: url))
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
        let headLocals: [SIMD3<Float>]? = face.head.flatMap { head in
            placement.anchor.locals(in: head.model).flatMap { $0.isEmpty ? nil : $0 }
        }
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

            if let head = face.head, let locals = headLocals, index < locals.count {
                let transform = FilterPlacement.transform(on: face,
                                                          head: head,
                                                          local: locals[index],
                                                          width: placement.width,
                                                          aspectRatio: aspectRatio ?? 1,
                                                          offset: effectiveOffset,
                                                          rotation: placement.rotation,
                                                          yawPerspective: placement.yawPerspective,
                                                          pivot: placement.pivot,
                                                          mirrored: isMirrored)
                layers.append(.sprite(asset,
                                      transform: transform,
                                      opacity: finalOpacity,
                                      zIndex: zIndex ?? 0))
                continue
            }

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
