//
//  HeadOccluder.swift
//  FaceFilterRealityKit
//

#if os(iOS)
import Foundation
import RealityKit
import FaceFilterCore

/// Che phần model 3D nằm sau đầu bằng một ellipsoid ghi depth, không ghi màu.
///
/// Có khối đầu (`transform.head`): ellipsoid đúng kích thước đầu người lớn,
/// đặt ở tâm khối đầu và xoay theo đầu, thu nhỏ một chút để càng kính phía gần
/// (nằm sát thái dương) không bị che. Không có: ước lượng theo scale model.
@available(iOS 18, *)
@MainActor
enum HeadOccluder {

    /// Tỉ lệ thu nhỏ so với đầu thật.
    static let shrink: Float = 0.92

    static func make(for transform: FilterTransform3D,
                     frameSize: CGSize,
                     camera: FaceSpaceCamera) -> Entity {
        if let head = transform.head {
            let entity = ModelEntity(mesh: .generateSphere(radius: 1),
                                     materials: [OcclusionMaterial()])
            entity.name = "head-occluder"
            entity.scale = HeadModel.headSize * HeadModel.metersPerUnit * 0.5 * shrink
            entity.position = head.world(head.model.position(.headCenter))
            entity.orientation = head.rotation
            return entity
        }

        let radius = max(transform.scale * 0.56, 0.075)
        let entity = ModelEntity(mesh: .generateSphere(radius: 1),
                                 materials: [OcclusionMaterial()])
        entity.name = "head-occluder"
        entity.scale = SIMD3<Float>(radius, radius * 1.25, radius)

        // Đẩy ra sau anchor theo hướng "ra sau đầu" (xoay theo đầu, không theo
        // camera), để không che chính model mà vẫn che phần chạy về sau gáy.
        let anchor = camera.worldPoint(anchorPoint: transform.anchorPoint,
                                       depth: transform.depth,
                                       frameSize: frameSize)
        let backward = transform.orientation.act(SIMD3<Float>(0, 0, -(radius + 0.02)))
        entity.position = anchor + backward
        entity.orientation = transform.orientation
        return entity
    }
}
#endif
