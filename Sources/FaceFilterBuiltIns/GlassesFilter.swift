//
//  GlassesFilter.swift
//  FaceFilterBuiltIns
//

import Foundation
import FaceFilterCore

/// Kính 2D gắn quanh hai mắt.
public struct GlassesFilter: FaceFilter {

    public init() {}

    public var id: FaceFilterID { .glasses }

    public var displayName: String { "Kính" }

    public var assets: [FilterAsset] { [BuiltInAssets.glasses] }

    public func layers(for face: FaceObservation, in context: FilterContext) -> [FilterLayer] {
        StickerFilter.layers(for: face,
                             in: context,
                             asset: BuiltInAssets.glasses,
                             placement: .eyes,
                             aspectRatio: BuiltInAssets.glassesAspectRatio)
    }
}
