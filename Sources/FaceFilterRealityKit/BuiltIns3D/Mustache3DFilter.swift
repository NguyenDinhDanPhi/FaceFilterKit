//
//  Mustache3DFilter.swift
//  FaceFilterRealityKit
//

#if os(iOS)
import CoreGraphics
import Foundation
import FaceFilterBuiltIns
import FaceFilterCore

/// Râu 3D, có fallback râu 2D.
@available(iOS 18, *)
public struct Mustache3DFilter: FaceFilter {

    public init() {}

    public var id: FaceFilterID { .mustache3D }

    public var displayName: String { "Râu 3D" }

    public var assets: [FilterAsset] { [BuiltIn3DAssets.mustache] }

    public func layers(for face: FaceObservation, in context: FilterContext) -> [FilterLayer] {
        guard let transform = context.placement3D(at: .upperLip,
                                                  on: face,
                                                  scale: 0.9,
                                                  offset: [0, 0, 0]) else {
            return []
        }
        var fallback = MustacheFilter().layers(for: face, in: context).first
        fallback?.opacity = 1

        return [.model(BuiltIn3DAssets.mustache,
                       transform: transform,
                       occludesWithHead: false,
                       fallback: fallback,
                       opacity: face.presence)]
    }
}
#endif
