//
//  FacePoseEstimator3D.swift
//  FaceFilterRealityKit
//

import CoreGraphics
import Foundation
import simd
import FaceFilterCore

/// Ước lượng vị trí 3D của filter từ landmark.
///
/// Giữ lại cho tương thích: dùng thẳng `FilterContext.placement3D`, nơi đã có
/// khối đầu 3D (`FaceObservation.head`) cho kích thước và hướng đúng khi quay
/// đầu. Không có khối đầu thì độ sâu suy từ khoảng cách hai mắt (63 mm).
public struct FacePoseEstimator3D: Sendable {

    public var camera: FaceSpaceCamera

    public init(camera: FaceSpaceCamera = .init()) {
        self.camera = camera
    }

    /// Độ sâu (mét) của mặt: từ khối đầu nếu có, không thì từ khoảng cách hai mắt.
    public func depth(for face: FaceObservation, frameSize: CGSize) -> Float {
        if let head = face.head {
            return head.depth(at: .zero)
        }
        guard frameSize.width > 0 else { return 0 }
        let focalLength = Float(frameSize.width) / (2 * tan(camera.horizontalFieldOfView * .pi / 360))
        return focalLength * HeadModel.metersPerUnit / Float(max(face.faceScale, 1))
    }

    /// Transform 3D cho model gắn vào anchor (đơn vị model = khoảng cách hai mắt).
    public func transform3D(for face: FaceObservation,
                            anchor: FaceAnchor,
                            context: FilterContext,
                            scale: CGFloat = 1,
                            offset: SIMD3<Float> = .zero) -> FilterTransform3D? {
        context.placement3D(at: anchor, on: face, scale: scale, offset: offset)
    }
}
