//
//  CurvedCardModel.swift
//  FaceFilterRealityKit
//

import Foundation
import FaceFilterCore

public extension FilterAsset {

    /// Ảnh PNG dán lên một tấm cong theo cung tròn, để renderer 3D vẽ như model.
    ///
    /// Tấm rộng 1 đơn vị (= khoảng cách hai mắt khi `scale` của transform là 1),
    /// cao theo tỉ lệ ảnh, tâm ở gốc, mặt hướng +Z, hai mép cong về phía sau.
    /// Hợp cho râu, ria, hình xăm má: khi quay đầu nửa gần to ra, nửa xa thu
    /// lại và bị head occluder che. Renderer 2D bỏ qua và dùng layer fallback.
    ///
    /// - Parameters:
    ///   - name: tên ảnh trong bundle (không cần extension).
    ///   - arcDegrees: góc cung của tấm, 0 = phẳng. Mặt người quanh miệng
    ///     khoảng 80–110°.
    static func curvedCard(imageNamed name: String,
                           in bundle: Bundle = .main,
                           arcDegrees: Float = 90) -> FilterAsset {
        let arc = min(max(arcDegrees, 0), 270)
        let bundleIdentifier = (bundle === Bundle.main) ? nil : bundle.bundleIdentifier
        let suffix = bundleIdentifier ?? "main"
        let spec = CurvedCardSpec(imageName: name, arcDegrees: arc).modelName
        return FilterAsset(id: "model:\(suffix):\(spec)",
                           source: .model(spec, bundleIdentifier: bundleIdentifier))
    }
}

/// Mô tả tấm cong, mã hoá trong tên model của `FilterAsset.Source.model`.
struct CurvedCardSpec: Equatable {
    static let prefix = "card:"

    var imageName: String
    var arcDegrees: Float

    var modelName: String {
        "\(Self.prefix)\(arcDegrees):\(imageName)"
    }

    init(imageName: String, arcDegrees: Float) {
        self.imageName = imageName
        self.arcDegrees = arcDegrees
    }

    /// `card:<arc>:<tên ảnh>`; tên ảnh được phép chứa dấu `:`.
    init?(modelName: String) {
        guard modelName.hasPrefix(Self.prefix) else { return nil }
        let body = modelName.dropFirst(Self.prefix.count)
        guard let separator = body.firstIndex(of: ":"),
              let arc = Float(body[..<separator]) else { return nil }
        let name = String(body[body.index(after: separator)...])
        guard !name.isEmpty else { return nil }
        self.init(imageName: name, arcDegrees: arc)
    }
}

/// Lưới tấm cong, tách riêng để test không cần RealityKit.
struct CurvedCardGeometry: Equatable {
    var positions: [SIMD3<Float>] = []
    var normals: [SIMD3<Float>] = []
    var uvs: [SIMD2<Float>] = []
    var indices: [UInt32] = []

    /// - Parameters:
    ///   - aspectRatio: rộng / cao của ảnh.
    ///   - columns: số đoạn theo chiều ngang (tối thiểu 1).
    init(aspectRatio: Float, arcDegrees: Float, columns: Int = 32) {
        let columns = max(columns, 1)
        let width: Float = 1
        let height = width / max(aspectRatio, 0.01)
        let theta = arcDegrees * .pi / 180

        for column in 0...columns {
            let u = Float(column) / Float(columns)
            let position: SIMD3<Float>
            let normal: SIMD3<Float>
            if theta < 1e-4 {
                position = SIMD3<Float>(u - 0.5, 0, 0)
                normal = SIMD3<Float>(0, 0, 1)
            } else {
                // Chiều dài cung = width, nên ảnh không bị kéo giãn.
                let radius = width / theta
                let angle = (u - 0.5) * theta
                position = SIMD3<Float>(radius * sin(angle), 0, radius * (cos(angle) - 1))
                normal = SIMD3<Float>(sin(angle), 0, cos(angle))
            }
            for row in 0...1 {
                let v = Float(row)
                positions.append(position + SIMD3<Float>(0, (v - 0.5) * height, 0))
                normals.append(normal)
                // UV gốc dưới-trái: v = 1 là mép trên của ảnh.
                uvs.append(SIMD2<Float>(u, v))
            }
        }

        for column in 0..<columns {
            let bottomLeft = UInt32(column * 2)
            let topLeft = bottomLeft + 1
            let bottomRight = bottomLeft + 2
            let topRight = bottomLeft + 3
            // Ngược chiều kim đồng hồ khi nhìn từ +Z (phía camera).
            indices += [bottomLeft, bottomRight, topRight, bottomLeft, topRight, topLeft]
        }
    }
}

#if os(iOS)
import CoreGraphics
import RealityKit
import UIKit

@available(iOS 18, *)
@MainActor
enum CurvedCardModel {

    static func make(_ spec: CurvedCardSpec, bundle: Bundle) throws -> Entity {
        guard let image = UIImage(named: spec.imageName, in: bundle, with: nil)?.cgImage else {
            throw FaceFilterError(.assetNotFound, "Không có ảnh '\(spec.imageName)' cho tấm cong")
        }
        let aspect = Float(image.width) / Float(max(image.height, 1))
        let geometry = CurvedCardGeometry(aspectRatio: aspect, arcDegrees: spec.arcDegrees)

        var descriptor = MeshDescriptor(name: "curved-card")
        descriptor.positions = MeshBuffer(geometry.positions)
        descriptor.normals = MeshBuffer(geometry.normals)
        descriptor.textureCoordinates = MeshBuffer(geometry.uvs)
        descriptor.primitives = .triangles(geometry.indices)
        let mesh = try MeshResource.generate(from: [descriptor])

        let color = try TextureResource(image: image, options: .init(semantic: .color))
        var material = PhysicallyBasedMaterial()
        // Ảnh chụp đã có sẵn sáng tối; giảm tint để đèn 3D không đẩy quá sáng.
        material.baseColor = .init(tint: UIColor(white: 0.7, alpha: 1), texture: .init(color))
        material.metallic = 0.0
        material.roughness = 0.9
        material.specular = 0.2
        material.faceCulling = .none
        if let alpha = alphaMask(of: image) {
            let opacity = try TextureResource(image: alpha, options: .init(semantic: .raw))
            material.blending = .transparent(opacity: .init(scale: 1, texture: .init(opacity)))
        }

        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.name = spec.modelName
        return entity
    }

    /// Kênh alpha của ảnh thành ảnh xám, dùng làm opacity texture.
    nonisolated static func alphaMask(of image: CGImage) -> CGImage? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0,
              let context = CGContext(data: nil,
                                      width: width,
                                      height: height,
                                      bitsPerComponent: 8,
                                      bytesPerRow: width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else {
            return nil
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let rgba = data.assumingMemoryBound(to: UInt8.self)
        var alpha = [UInt8](repeating: 0, count: width * height)
        for index in 0..<(width * height) {
            alpha[index] = rgba[index * 4 + 3]
        }
        let bytes = Data(alpha)
        guard let provider = CGDataProvider(data: bytes as CFData) else { return nil }
        return CGImage(width: width,
                       height: height,
                       bitsPerComponent: 8,
                       bitsPerPixel: 8,
                       bytesPerRow: width,
                       space: CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                       provider: provider,
                       decode: nil,
                       shouldInterpolate: true,
                       intent: .defaultIntent)
    }
}
#endif
