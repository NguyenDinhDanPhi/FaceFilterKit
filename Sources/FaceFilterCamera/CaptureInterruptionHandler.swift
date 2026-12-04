//
//  CaptureInterruptionHandler.swift
//  FaceFilterCamera
//

#if os(iOS)
import AVFoundation
import Foundation
import FaceFilterCore

/// Lý do camera bị gián đoạn.
public enum CaptureInterruptionReason: String, Sendable, Equatable {
    case videoDeviceInUseByAnotherClient
    case audioDeviceInUseByAnotherClient
    case videoDeviceNotAvailableWithMultipleForegroundApps
    case videoDeviceNotAvailableDueToSystemPressure
    case videoDeviceNotAvailableInBackground
    case unknown
}

/// Sự kiện camera gửi lên session.
public enum CameraEvent: Sendable, Equatable {
    case interrupted(CaptureInterruptionReason)
    case resumed
    case failed(FaceFilterError)
}

/// Lắng nghe notification gián đoạn/lỗi runtime của `AVCaptureSession`.
final class CaptureInterruptionHandler: @unchecked Sendable {

    private let session: AVCaptureSession
    private let onInterruption: @Sendable (CaptureInterruptionReason) -> Void
    private let onResume: @Sendable () -> Void
    private let onRuntimeError: @Sendable (Error) -> Void
    private var tokens: [NSObjectProtocol] = []

    init(session: AVCaptureSession,
         onInterruption: @escaping @Sendable (CaptureInterruptionReason) -> Void,
         onResume: @escaping @Sendable () -> Void,
         onRuntimeError: @escaping @Sendable (Error) -> Void) {
        self.session = session
        self.onInterruption = onInterruption
        self.onResume = onResume
        self.onRuntimeError = onRuntimeError
    }

    func start() {
        guard tokens.isEmpty else { return }
        let center = NotificationCenter.default
        tokens.append(center.addObserver(forName: AVCaptureSession.wasInterruptedNotification,
                                         object: session,
                                         queue: .main) { [weak self] notification in
            guard let self else { return }
            let reason = Self.reason(from: notification.userInfo)
            self.onInterruption(reason)
        })
        tokens.append(center.addObserver(forName: AVCaptureSession.interruptionEndedNotification,
                                         object: session,
                                         queue: .main) { [weak self] _ in
            self?.onResume()
        })
        tokens.append(center.addObserver(forName: AVCaptureSession.runtimeErrorNotification,
                                         object: session,
                                         queue: .main) { [weak self] notification in
            guard let self else { return }
            let error = notification.userInfo?[AVCaptureSessionErrorKey] as? Error
                ?? FaceFilterError(.cameraUnavailable, "AVCaptureSession runtime error")
            self.onRuntimeError(error)
        })
    }

    func stop() {
        let center = NotificationCenter.default
        for token in tokens {
            center.removeObserver(token)
        }
        tokens.removeAll()
    }

    deinit {
        stop()
    }

    static func reason(from userInfo: [AnyHashable: Any]?) -> CaptureInterruptionReason {
        guard let raw = userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int,
              let reason = AVCaptureSession.InterruptionReason(rawValue: raw) else {
            return .unknown
        }
        switch reason {
        case .videoDeviceInUseByAnotherClient:
            return .videoDeviceInUseByAnotherClient
        case .audioDeviceInUseByAnotherClient:
            return .audioDeviceInUseByAnotherClient
        case .videoDeviceNotAvailableWithMultipleForegroundApps:
            return .videoDeviceNotAvailableWithMultipleForegroundApps
        case .videoDeviceNotAvailableDueToSystemPressure:
            return .videoDeviceNotAvailableDueToSystemPressure
        case .videoDeviceNotAvailableInBackground:
            return .videoDeviceNotAvailableInBackground
        default:
            return .unknown
        }
    }
}
#endif
