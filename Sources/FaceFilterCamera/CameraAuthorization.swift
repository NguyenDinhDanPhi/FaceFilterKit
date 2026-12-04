//
//  CameraAuthorization.swift
//  FaceFilterCamera
//

#if os(iOS)
import AVFoundation
import Foundation

/// Kiểm tra và xin quyền camera/micro. Package không tự hiện alert.
public enum CameraAuthorization {

    public enum Status: String, Sendable, Equatable {
        case authorized
        case denied
        case restricted
        case notDetermined
    }

    public static var cameraStatus: Status {
        map(AVCaptureDevice.authorizationStatus(for: .video))
    }

    public static var microphoneStatus: Status {
        map(AVCaptureDevice.authorizationStatus(for: .audio))
    }

    /// Xin quyền camera. Trả `true` nếu được cấp.
    public static func requestCamera() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .video)
    }

    /// Xin quyền micro. Trả `true` nếu được cấp.
    public static func requestMicrophone() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    /// Alias ngắn cho camera.
    public static func request() async -> Bool {
        await requestCamera()
    }

    private static func map(_ status: AVAuthorizationStatus) -> Status {
        switch status {
        case .authorized: return .authorized
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .denied
        }
    }
}
#endif
