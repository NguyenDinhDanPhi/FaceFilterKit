//
//  BuiltIn3DAssets.swift
//  FaceFilterRealityKit
//

import Foundation
import FaceFilterCore

enum BuiltIn3DAssets {
    static let glasses = FilterAsset.model(named: "builtin.glasses3d")
    static let mustache = FilterAsset.model(named: "builtin.mustache3d")
}

public extension FaceFilterID {
    static let glasses3D = FaceFilterID("builtin.glasses3d")
    static let mustache3D = FaceFilterID("builtin.mustache3d")
}
