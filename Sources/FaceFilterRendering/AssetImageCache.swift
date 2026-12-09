//
//  AssetImageCache.swift
//  FaceFilterRendering
//

import CoreGraphics
import CoreImage
import Foundation
import FaceFilterCore

#if os(iOS)
import UIKit
#endif

/// Giải mã và cache `CIImage` theo `FilterAsset.id`.
///
/// Asset ảnh được giải mã một lần; `NSCache` tự xoá khi bộ nhớ thấp. Trên iOS
/// cache cũng xoá khi có memory warning.
package final class AssetImageCache: @unchecked Sendable {

    private let cache = NSCache<NSString, CIImage>()

    #if os(iOS)
    private var memoryWarningObserver: NSObjectProtocol?
    #endif

    package init(countLimit: Int = 32) {
        cache.countLimit = max(countLimit, 1)

        #if os(iOS)
        memoryWarningObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.removeAll()
        }
        #endif
    }

    deinit {
        #if os(iOS)
        if let memoryWarningObserver {
            NotificationCenter.default.removeObserver(memoryWarningObserver)
        }
        #endif
    }

    package func preload(_ assets: [FilterAsset]) throws {
        for asset in assets {
            _ = try image(for: asset)
        }
    }

    /// Ảnh đã giải mã cho asset. Ném `.assetNotFound` nếu không đọc được.
    package func image(for asset: FilterAsset) throws -> CIImage {
        let key = asset.id as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }

        let image = try decode(asset)
        cache.setObject(image, forKey: key, cost: Self.cost(of: image))
        return image
    }

    package func removeAll() {
        cache.removeAllObjects()
    }

    // MARK: - Private

    private func decode(_ asset: FilterAsset) throws -> CIImage {
        switch asset.source {
        case let .image(cgImage):
            return CIImage(cgImage: cgImage)

        case let .file(url):
            guard let image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else {
                throw FaceFilterError(.assetNotFound, "Không đọc được asset tại \(url.path)")
            }
            return image

        case .model:
            throw FaceFilterError(.assetNotFound, "Asset 3D không phải ảnh")

        case let .imageName(name, bundleIdentifier):
            guard let url = Self.url(forImageNamed: name, bundleIdentifier: bundleIdentifier),
                  let image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else {
                throw FaceFilterError(.assetNotFound, "Không tìm thấy ảnh '\(name)'")
            }
            return image
        }
    }

    private static func url(forImageNamed name: String, bundleIdentifier: String?) -> URL? {
        let bundle: Bundle
        if let bundleIdentifier, let identified = Bundle(identifier: bundleIdentifier) {
            bundle = identified
        } else {
            bundle = .main
        }

        if let direct = bundle.url(forResource: name, withExtension: nil) {
            return direct
        }

        let nsName = name as NSString
        let pathExtension = nsName.pathExtension
        if !pathExtension.isEmpty,
           let url = bundle.url(forResource: nsName.deletingPathExtension, withExtension: pathExtension) {
            return url
        }

        for pathExtension in ["png", "jpg", "jpeg", "heic", "heif"] {
            if let url = bundle.url(forResource: name, withExtension: pathExtension) {
                return url
            }
        }
        return nil
    }

    private static func cost(of image: CIImage) -> Int {
        let width = max(image.extent.width, 0)
        let height = max(image.extent.height, 0)
        guard width.isFinite, height.isFinite else { return 0 }
        let pixels = width * height
        guard pixels.isFinite, pixels < CGFloat(Int.max / 4) else { return 0 }
        return Int(pixels) * 4
    }
}
