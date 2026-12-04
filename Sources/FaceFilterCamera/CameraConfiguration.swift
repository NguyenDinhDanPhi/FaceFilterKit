//
//  CameraConfiguration.swift
//  FaceFilterCamera
//

#if os(iOS)
import AVFoundation
import CoreGraphics
import Foundation
import FaceFilterCore

/// Độ phân giải output của camera (pixel).
public struct CameraResolution: Sendable, Equatable {

    public let width: Int
    public let height: Int

    public init(width: Int, height: Int) {
        self.width = max(width, 1)
        self.height = max(height, 1)
    }

    public var size: CGSize {
        CGSize(width: width, height: height)
    }

    public static let hd1280x720 = CameraResolution(width: 1280, height: 720)
    public static let hd1920x1080 = CameraResolution(width: 1920, height: 1080)
    public static let vga640x480 = CameraResolution(width: 640, height: 480)
}

/// Hướng output của frame (đã xoay tại connection).
public enum CaptureOutputOrientation: String, Sendable, Equatable {
    case portrait
    case portraitUpsideDown
    case landscapeLeft
    case landscapeRight
}

/// Ảnh/video lưu ra có mirror hay không (preview của camera trước luôn mirror).
public enum OutputMirroring: String, Sendable, Equatable, Codable {
    case unmirrored
    case mirrored
}

/// Cấu hình cho `CameraFrameSource`.
public struct CameraConfiguration: Sendable, Equatable {

    public var position: CameraPosition
    public var frameRate: Int
    public var resolution: CameraResolution
    public var outputOrientation: CaptureOutputOrientation
    public var recordsAudio: Bool

    public init(position: CameraPosition = .front,
                frameRate: Int = 30,
                resolution: CameraResolution = .hd1280x720,
                outputOrientation: CaptureOutputOrientation = .portrait,
                recordsAudio: Bool = false) {
        self.position = position
        self.frameRate = min(max(frameRate, 1), 60)
        self.resolution = resolution
        self.outputOrientation = outputOrientation
        self.recordsAudio = recordsAudio
    }
}
#endif
