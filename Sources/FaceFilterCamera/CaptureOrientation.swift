//
//  CaptureOrientation.swift
//  FaceFilterCamera
//

#if os(iOS)
import AVFoundation
import CoreGraphics

enum CaptureOrientation {

    static func apply(_ orientation: CaptureOutputOrientation, to connection: AVCaptureConnection) {
        if #available(iOS 17.0, *) {
            let angle = rotationAngle(for: orientation)
            if connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
        } else if connection.isVideoOrientationSupported {
            connection.videoOrientation = videoOrientation(for: orientation)
        }
    }

    static func rotationAngle(for orientation: CaptureOutputOrientation) -> CGFloat {
        switch orientation {
        case .landscapeRight: return 0
        case .portrait: return 90
        case .landscapeLeft: return 180
        case .portraitUpsideDown: return 270
        }
    }

    static func videoOrientation(for orientation: CaptureOutputOrientation) -> AVCaptureVideoOrientation {
        switch orientation {
        case .portrait: return .portrait
        case .portraitUpsideDown: return .portraitUpsideDown
        case .landscapeLeft: return .landscapeLeft
        case .landscapeRight: return .landscapeRight
        }
    }
}
#endif
