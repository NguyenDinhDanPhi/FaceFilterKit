//
//  Glasses3DFilter.swift
//  FaceFilterRealityKit
//

#if os(iOS)
import CoreGraphics
import Foundation
import FaceFilterBuiltIns
import FaceFilterCore

/// Kính 3D, có fallback kính 2D khi renderer không hỗ trợ model.
@available(iOS 18, *)
public struct Glasses3DFilter: FaceFilter {

    public init() {}

    public var id: FaceFilterID { .glasses3D }

    public var displayName: String { "Kính 3D" }

    public var assets: [FilterAsset] { [BuiltIn3DAssets.glasses] }

    public func layers(for face: FaceObservation, in context: FilterContext) -> [FilterLayer] {
        guard let transform = context.placement3D(at: .eyesCenter,
                                                  on: face,
                                                  scale: 1,
                                                  offset: [0, 0, 0]) else {
            return []
        }
        var fallback = GlassesFilter().layers(for: face, in: context).first
        fallback?.opacity = 1

        return [.model(BuiltIn3DAssets.glasses,
                       transform: transform,
                       occludesWithHead: true,
                       fallback: fallback,
                       opacity: face.presence)]
    }
}
#endif
