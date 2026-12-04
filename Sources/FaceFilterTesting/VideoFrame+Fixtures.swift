//
//  VideoFrame+Fixtures.swift
//  FaceFilterTesting
//

import CoreMedia
import CoreVideo
import Foundation
import FaceFilterCore

public extension VideoFrame {

    /// Buffer BGRA rỗng, tương thích Core Graphics/Core Image, dùng cho test.
    static func makePixelBuffer(width: Int = 720, height: Int = 1280) -> CVPixelBuffer {
        let attributes: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        ]
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(kCFAllocatorDefault,
                                         max(width, 1),
                                         max(height, 1),
                                         kCVPixelFormatType_32BGRA,
                                         attributes as CFDictionary,
                                         &buffer)
        precondition(status == kCVReturnSuccess, "Không tạo được CVPixelBuffer cho fixture (status \(status))")
        guard let buffer else {
            preconditionFailure("CVPixelBufferCreate trả nil")
        }
        return buffer
    }

    static func fixture(width: Int = 720,
                        height: Int = 1280,
                        timestamp: CMTime = .zero,
                        cameraPosition: CameraPosition? = .front) -> VideoFrame {
        VideoFrame(pixelBuffer: makePixelBuffer(width: width, height: height),
                   timestamp: timestamp,
                   cameraPosition: cameraPosition)
    }
}
