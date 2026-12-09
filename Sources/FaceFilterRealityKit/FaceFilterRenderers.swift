//
//  FaceFilterRenderers.swift
//  FaceFilterRealityKit
//

import Foundation
import FaceFilterCore
import FaceFilterRendering

/// Chọn renderer tốt nhất cho máy hiện tại.
public enum FaceFilterRenderers {

    /// iOS 18+ có Metal → renderer RealityKit; còn lại → Core Image 2D.
    @MainActor
    public static func preferred3D() -> any FaceFilterRenderer {
        #if os(iOS)
        if #available(iOS 18, *), let renderer = try? RealityKitFilterRenderer() {
            return renderer
        }
        #endif
        return CoreImageFilterRenderer()
    }
}
