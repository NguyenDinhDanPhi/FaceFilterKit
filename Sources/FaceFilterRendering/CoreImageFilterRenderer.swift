//
//  CoreImageFilterRenderer.swift
//  FaceFilterRendering
//

import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import FaceFilterCore

/// Renderer 2D mặc định (Core Image).
///
/// Vẽ sprite lên frame bằng một `CIContext` dùng chung, buffer output lấy từ
/// `PixelBufferPool`. Không sửa buffer vào.
public final class CoreImageFilterRenderer: FaceFilterRenderer, @unchecked Sendable {

    public struct Configuration: Sendable, Equatable {

        /// Số buffer output tối đa giữ trong pool.
        public var maximumPoolSize: Int
        /// Số asset ảnh cache tối đa.
        public var cacheCountLimit: Int
        /// Dùng software renderer (test/CI không có Metal).
        public var usesSoftwareRenderer: Bool

        public init(maximumPoolSize: Int = 4,
                    cacheCountLimit: Int = 32,
                    usesSoftwareRenderer: Bool = false) {
            self.maximumPoolSize = max(maximumPoolSize, 1)
            self.cacheCountLimit = max(cacheCountLimit, 1)
            self.usesSoftwareRenderer = usesSoftwareRenderer
        }
    }

    public let configuration: Configuration
    public let supportedLayerKinds: Set<FilterLayer.Kind> = [.sprite, .custom]

    private let context: CIContext
    private let cache: AssetImageCache
    private let pool: PixelBufferPool

    public init(configuration: Configuration = .init(), context: CIContext? = nil) {
        self.configuration = configuration
        self.cache = AssetImageCache(countLimit: configuration.cacheCountLimit)
        self.pool = PixelBufferPool(maximumBufferCount: configuration.maximumPoolSize,
                                    minimumBufferCount: min(2, configuration.maximumPoolSize))
        self.context = context ?? CIContext(options: [
            .cacheIntermediates: false,
            .useSoftwareRenderer: configuration.usesSoftwareRenderer,
        ])
    }

    public func preload(_ assets: [FilterAsset]) async throws {
        for asset in assets {
            if case let .file(url) = asset.source, !Self.isImageFile(url) {
                continue
            }
            _ = try cache.image(for: asset)
        }
    }

    public func render(_ layers: [FilterLayer], onto frame: VideoFrame) throws -> VideoFrame {
        let width = Int(frame.size.width.rounded())
        let height = Int(frame.size.height.rounded())
        guard width > 0, height > 0 else {
            throw FaceFilterError(.renderFailed, "Frame không có kích thước hợp lệ")
        }

        let ordered = Self.stableSorted(layers)
        let items = try makeItems(from: ordered)
        guard !items.isEmpty else { return frame }

        let base = CIImage(cvPixelBuffer: frame.pixelBuffer)
        let output = SpriteCompositor.composite(base, items: items)

        guard let buffer = pool.makeBuffer(width: width, height: height) else {
            throw FaceFilterError(.renderFailed, "Pool pixel buffer đã đầy")
        }

        context.render(output,
                       to: buffer,
                       bounds: CGRect(x: 0, y: 0, width: width, height: height),
                       colorSpace: CGColorSpaceCreateDeviceRGB())

        return VideoFrame(pixelBuffer: buffer,
                          timestamp: frame.timestamp,
                          orientation: frame.orientation,
                          cameraPosition: frame.cameraPosition)
    }

    // MARK: - Private

    private func makeItems(from layers: [FilterLayer]) throws -> [SpriteCompositor.Item] {
        var items: [SpriteCompositor.Item] = []
        items.reserveCapacity(layers.count)

        for layer in layers {
            switch layer.kind {
            case .sprite:
                guard let asset = layer.asset, let transform = layer.transform else { continue }
                items.append(SpriteCompositor.Item(image: try cache.image(for: asset),
                                                   transform: transform,
                                                   opacity: layer.opacity))

            case .custom:
                guard let content = layer.content as? CoreImageLayerContent else {
                    FaceFilterLog.warning("CoreImageFilterRenderer bỏ qua custom content không phải CoreImageLayerContent")
                    continue
                }
                items.append(SpriteCompositor.Item(image: content.image,
                                                   transform: content.transform,
                                                   opacity: layer.opacity))

            case .model3D:
                guard let fallback = layer.fallback else { continue }
                if let asset = fallback.asset, let transform = fallback.transform {
                    items.append(SpriteCompositor.Item(image: try cache.image(for: asset),
                                                       transform: transform,
                                                       opacity: layer.opacity * fallback.opacity))
                } else if let content = fallback.content as? CoreImageLayerContent {
                    items.append(SpriteCompositor.Item(image: content.image,
                                                       transform: content.transform,
                                                       opacity: layer.opacity * fallback.opacity))
                }

            default:
                continue
            }
        }
        return items
    }

    private static func stableSorted(_ layers: [FilterLayer]) -> [FilterLayer] {
        layers.enumerated()
            .sorted { lhs, rhs in
                if lhs.element.zIndex != rhs.element.zIndex {
                    return lhs.element.zIndex < rhs.element.zIndex
                }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    private static func isImageFile(_ url: URL) -> Bool {
        ["png", "jpg", "jpeg", "heic", "heif", "gif", "tiff"]
            .contains(url.pathExtension.lowercased())
    }
}
