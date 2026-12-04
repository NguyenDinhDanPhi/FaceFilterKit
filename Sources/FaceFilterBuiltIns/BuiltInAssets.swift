//
//  BuiltInAssets.swift
//  FaceFilterBuiltIns
//

import CoreGraphics
import Foundation
import ImageIO
import FaceFilterCore

/// Nạp ảnh built-in từ `Bundle.module` một lần.
enum BuiltInAssets {

    static let glasses = load("glasses", id: "builtin.glasses.image")
    static let mustache = load("mustache", id: "builtin.mustache.image")

    static var glassesAspectRatio: CGFloat { aspectRatio(of: glasses) }
    static var mustacheAspectRatio: CGFloat { aspectRatio(of: mustache) }

    // MARK: - Private

    private static func load(_ name: String, id: String) -> FilterAsset {
        guard let url = Bundle.module.url(forResource: name, withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            FaceFilterLog.error("Không nạp được ảnh built-in '\(name).png'")
            return .image(Self.placeholder(), id: id)
        }
        return .image(image, id: id)
    }

    private static func aspectRatio(of asset: FilterAsset) -> CGFloat {
        if case let .image(image) = asset.source, image.height > 0 {
            return CGFloat(image.width) / CGFloat(image.height)
        }
        return 1
    }

    private static func placeholder() -> CGImage {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(data: nil,
                                width: 1,
                                height: 1,
                                bitsPerComponent: 8,
                                bytesPerRow: 4,
                                space: colorSpace,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return context.makeImage()!
    }
}
