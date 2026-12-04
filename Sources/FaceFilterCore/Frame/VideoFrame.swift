//
//  VideoFrame.swift
//  FaceFilterCore
//

import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation
import ImageIO

/// Vị trí camera của frame.
///
/// Dùng struct + static member thay vì enum để thêm giá trị mới (ví dụ camera
/// ngoài, camera ảo) không làm vỡ `switch` của caller.
public struct CameraPosition: Hashable, Sendable, RawRepresentable, Codable, CustomStringConvertible {

    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let front = CameraPosition(rawValue: "front")
    public static let back = CameraPosition(rawValue: "back")

    public var description: String { rawValue }

    public init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Một frame video.
///
/// Quy ước của pipeline: `pixelBuffer` **đã xoay thẳng** (`orientation == .up`)
/// và **không mirror**. Mirror chỉ áp dụng khi hiển thị.
///
/// `CVPixelBuffer` không phải `Sendable`; `@unchecked Sendable` hợp lệ vì pipeline
/// chỉ đọc buffer và mỗi buffer được ghi bởi đúng một nơi (camera/recorder/pool).
public struct VideoFrame: @unchecked Sendable {

    public let pixelBuffer: CVPixelBuffer
    public let timestamp: CMTime
    public let orientation: CGImagePropertyOrientation
    public let cameraPosition: CameraPosition?

    public init(pixelBuffer: CVPixelBuffer,
                timestamp: CMTime,
                orientation: CGImagePropertyOrientation = .up,
                cameraPosition: CameraPosition? = nil) {
        self.pixelBuffer = pixelBuffer
        self.timestamp = timestamp
        self.orientation = orientation
        self.cameraPosition = cameraPosition
    }

    /// Kích thước buffer theo pixel.
    public var size: CGSize {
        CGSize(width: CVPixelBufferGetWidth(pixelBuffer),
               height: CVPixelBufferGetHeight(pixelBuffer))
    }

    public var width: Int { CVPixelBufferGetWidth(pixelBuffer) }
    public var height: Int { CVPixelBufferGetHeight(pixelBuffer) }

    public var aspectRatio: CGFloat {
        guard height > 0 else { return 1 }
        return CGFloat(width) / CGFloat(height)
    }

    /// Frame đã xoay thẳng (theo quy ước pipeline).
    public var isUpright: Bool { orientation == .up }

    /// Bản sao với timestamp/metadata mới nhưng giữ nguyên buffer.
    public func with(timestamp: CMTime? = nil,
                     orientation: CGImagePropertyOrientation? = nil,
                     cameraPosition: CameraPosition? = nil) -> VideoFrame {
        VideoFrame(pixelBuffer: pixelBuffer,
                   timestamp: timestamp ?? self.timestamp,
                   orientation: orientation ?? self.orientation,
                   cameraPosition: cameraPosition ?? self.cameraPosition)
    }
}
