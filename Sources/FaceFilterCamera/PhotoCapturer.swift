//
//  PhotoCapturer.swift
//  FaceFilterCamera
//

#if os(iOS)
import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import FaceFilterCore

/// Chụp ảnh từ frame đã vẽ filter (không dùng `AVCapturePhotoOutput`).
public enum PhotoCapturer {

    private static let context = CIContext()

    public static func capture(from frame: VideoFrame,
                               mirroring: OutputMirroring = .unmirrored) throws -> CGImage {
        var image = CIImage(cvPixelBuffer: frame.pixelBuffer)

        if mirroring == .mirrored {
            let width = image.extent.width
            image = image.transformed(
                by: CGAffineTransform(translationX: width, y: 0)
                    .scaledBy(x: -1, y: 1)
            )
        }

        guard let cgImage = context.createCGImage(image, from: image.extent) else {
            throw FaceFilterError(.photoCaptureFailed, "Không tạo được CGImage từ frame")
        }
        return cgImage
    }
}
#endif
