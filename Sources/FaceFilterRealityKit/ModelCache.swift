//
//  ModelCache.swift
//  FaceFilterRealityKit
//

#if os(iOS)
import Foundation
import RealityKit
import FaceFilterCore

/// Nạp và cache model 3D theo `FilterAsset.id`. Trả bản clone cho mỗi layer.
@available(iOS 18, *)
@MainActor
final class ModelCache {

    private var templates: [String: Entity] = [:]

    func preload(_ assets: [FilterAsset]) throws {
        for asset in assets where Self.isModel(asset) {
            _ = try template(for: asset)
        }
    }

    func instance(for asset: FilterAsset) throws -> Entity {
        try template(for: asset).clone(recursive: true)
    }

    nonisolated static func isModel(_ asset: FilterAsset) -> Bool {
        switch asset.source {
        case .model:
            return true
        case let .file(url):
            return ["usdz", "reality", "usda", "usdc"].contains(url.pathExtension.lowercased())
        case .image, .imageName:
            return false
        }
    }

    private func template(for asset: FilterAsset) throws -> Entity {
        if let cached = templates[asset.id] {
            return cached
        }

        let entity: Entity
        switch asset.source {
        case let .model(name, bundleIdentifier):
            let bundle = bundleIdentifier.flatMap(Bundle.init(identifier:)) ?? .main
            if name.hasPrefix("builtin.") {
                entity = try BuiltIn3DModels.make(named: name)
            } else if let card = CurvedCardSpec(modelName: name) {
                entity = try CurvedCardModel.make(card, bundle: bundle)
            } else {
                entity = try Entity.load(named: name, in: bundle)
            }

        case let .file(url):
            guard ["usdz", "reality", "usda", "usdc"].contains(url.pathExtension.lowercased()) else {
                throw FaceFilterError(.assetNotFound,
                                      "Asset 3D không hỗ trợ: \(url.lastPathComponent)")
            }
            entity = try Entity.load(contentsOf: url)

        case .image, .imageName:
            throw FaceFilterError(.assetNotFound, "Layer .model cần asset model, không phải ảnh")
        }

        templates[asset.id] = entity
        return entity
    }
}
#endif
