//
//  BuiltIn3DModels.swift
//  FaceFilterRealityKit
//

#if os(iOS)
import Foundation
import RealityKit
import UIKit
import FaceFilterCore

/// Mesh 3D sinh bằng code, đơn vị = khoảng cách hai mắt (1 đơn vị).
@available(iOS 18, *)
@MainActor
enum BuiltIn3DModels {

    static func make(named name: String) throws -> Entity {
        switch name {
        case "builtin.glasses3d":
            return glasses()
        case "builtin.mustache3d":
            return mustache()
        default:
            throw FaceFilterError(.assetNotFound, "Không có model 3D '\(name)'")
        }
    }

    // MARK: - Glasses

    private static func glasses() -> Entity {
        let root = Entity()
        root.name = "glasses3d"

        // Nhựa đen bóng có lớp phủ, tròng kính màu khói, phụ kiện kim loại.
        let frameMaterial = pbr(red: 0.02, green: 0.02, blue: 0.025,
                                metallic: 0, roughness: 0.3, clearcoat: 1)
        let lensMaterial = pbr(red: 0.10, green: 0.16, blue: 0.28,
                               metallic: 0, roughness: 0.05, opacity: 0.85, clearcoat: 1)
        let metalMaterial = pbr(red: 0.80, green: 0.80, blue: 0.82,
                                metallic: 1, roughness: 0.25)

        for side: Float in [-1, 1] {
            let centerX = side * 0.55
            let lensWidth: Float = 0.90
            let lensHeight: Float = 0.58

            // Tròng kính.
            let lens = ModelEntity(
                mesh: .generateBox(size: SIMD3<Float>(lensWidth, lensHeight, 0.025), cornerRadius: 0.12),
                materials: [lensMaterial]
            )
            lens.position = SIMD3<Float>(centerX, 0, 0.015)
            root.addChild(lens)

            // Bốn thanh gọng bao quanh tròng.
            for (size, position) in [
                (SIMD3<Float>(1.0, 0.075, 0.07), SIMD3<Float>(centerX, lensHeight / 2, 0)),
                (SIMD3<Float>(1.0, 0.075, 0.07), SIMD3<Float>(centerX, -lensHeight / 2, 0)),
                (SIMD3<Float>(0.075, lensHeight, 0.07), SIMD3<Float>(centerX - lensWidth / 2, 0, 0)),
                (SIMD3<Float>(0.075, lensHeight, 0.07), SIMD3<Float>(centerX + lensWidth / 2, 0, 0)),
            ] {
                let bar = ModelEntity(
                    mesh: .generateBox(size: size, cornerRadius: 0.03),
                    materials: [frameMaterial]
                )
                bar.position = position
                root.addChild(bar)
            }

            // Gọng temple chạy về phía sau đầu.
            let temple = ModelEntity(
                mesh: .generateBox(size: SIMD3<Float>(0.055, 0.055, 0.9), cornerRadius: 0.02),
                materials: [metalMaterial]
            )
            temple.position = SIMD3<Float>(side * 1.02, 0.08, -0.46)
            root.addChild(temple)

            let hinge = ModelEntity(
                mesh: .generateBox(size: SIMD3<Float>(0.08, 0.08, 0.08), cornerRadius: 0.02),
                materials: [frameMaterial]
            )
            hinge.position = SIMD3<Float>(side * 1.02, 0.08, -0.01)
            root.addChild(hinge)
        }

        let bridge = ModelEntity(
            mesh: .generateBox(size: SIMD3<Float>(0.30, 0.075, 0.05), cornerRadius: 0.025),
            materials: [frameMaterial]
        )
        bridge.position = SIMD3<Float>(0, 0.08, 0)
        root.addChild(bridge)

        for side: Float in [-1, 1] {
            let pad = ModelEntity(
                mesh: .generateSphere(radius: 0.055),
                materials: [metalMaterial]
            )
            pad.position = SIMD3<Float>(side * 0.24, -0.13, 0.02)
            root.addChild(pad)
        }
        return root
    }

    // MARK: - Mustache

    private static func mustache() -> Entity {
        let root = Entity()
        root.name = "mustache3d"
        // Lông: không kim loại, nhám. Sáng hơn bản unlit cũ vì giờ có shading.
        let material = pbr(red: 0.32, green: 0.19, blue: 0.11,
                           metallic: 0, roughness: 0.85)

        for side: Float in [-1, 1] {
            let half = ModelEntity(
                mesh: .generateBox(size: SIMD3<Float>(0.68, 0.15, 0.11), cornerRadius: 0.07),
                materials: [material]
            )
            half.position = SIMD3<Float>(side * 0.34, side * 0.025, 0)
            half.orientation = simd_quatf(angle: side * 0.20, axis: SIMD3<Float>(0, 0, 1))
            root.addChild(half)

            let tip = ModelEntity(
                mesh: .generateSphere(radius: 0.09),
                materials: [material]
            )
            tip.scale = SIMD3<Float>(1.0, 0.65, 0.7)
            tip.position = SIMD3<Float>(side * 0.69, side * 0.09, 0)
            root.addChild(tip)
        }

        let center = ModelEntity(
            mesh: .generateBox(size: SIMD3<Float>(0.26, 0.13, 0.12), cornerRadius: 0.06),
            materials: [material]
        )
        center.position = SIMD3<Float>(0, -0.01, 0.02)
        root.addChild(center)
        return root
    }

    /// Vật liệu PBR: chịu ánh sáng và phản chiếu môi trường của renderer.
    static func pbr(red: CGFloat,
                    green: CGFloat,
                    blue: CGFloat,
                    metallic: Float,
                    roughness: Float,
                    opacity: Float = 1,
                    clearcoat: Float = 0) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: UIColor(red: red, green: green, blue: blue, alpha: 1))
        material.metallic = .init(floatLiteral: metallic)
        material.roughness = .init(floatLiteral: roughness)
        if clearcoat > 0 {
            material.clearcoat = .init(floatLiteral: clearcoat)
            material.clearcoatRoughness = .init(floatLiteral: 0.05)
        }
        if opacity < 0.999 {
            material.blending = .transparent(opacity: .init(floatLiteral: opacity))
        }
        return material
    }
}
#endif
