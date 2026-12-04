//
//  CoreImageLayerContent.swift
//  FaceFilterRendering
//

import CoreImage
import FaceFilterCore

/// Nội dung riêng cho `CoreImageFilterRenderer` (escape hatch `.custom`).
///
/// Ảnh được đặt theo `transform` (frame pixel space) giống sprite; nếu
/// `transform == nil` thì ảnh được ghép nguyên ở hệ toạ độ Core Image (gốc
/// dưới-trái), hữu ích cho hiệu ứng phủ toàn frame.
public struct CoreImageLayerContent: FilterLayerContent, @unchecked Sendable {

    public let image: CIImage
    public let transform: FilterTransform?

    public init(image: CIImage, transform: FilterTransform? = nil) {
        self.image = image
        self.transform = transform
    }
}
