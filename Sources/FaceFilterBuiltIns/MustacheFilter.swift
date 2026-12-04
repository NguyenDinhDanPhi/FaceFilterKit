//
//  MustacheFilter.swift
//  FaceFilterBuiltIns
//

import Foundation
import FaceFilterCore

/// Râu 2D gắn trên môi.
public struct MustacheFilter: FaceFilter {

    public init() {}

    public var id: FaceFilterID { .mustache }

    public var displayName: String { "Râu" }

    public var assets: [FilterAsset] { [BuiltInAssets.mustache] }

    public func layers(for face: FaceObservation, in context: FilterContext) -> [FilterLayer] {
        StickerFilter.layers(for: face,
                             in: context,
                             asset: BuiltInAssets.mustache,
                             placement: .upperLip.pivot(.center),
                             aspectRatio: BuiltInAssets.mustacheAspectRatio)
    }
}
