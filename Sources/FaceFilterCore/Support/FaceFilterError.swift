//
//  FaceFilterError.swift
//  FaceFilterCore
//

import Foundation

/// Lỗi có mã ổn định để caller so sánh và hiển thị.
///
/// Dùng struct thay vì enum để thêm mã mới không làm vỡ `switch` của caller.
public struct FaceFilterError: Error, Sendable, Equatable, LocalizedError, CustomStringConvertible {

    /// Mã lỗi. Chỉ thêm mã mới, không đổi `rawValue` của mã đã có.
    public struct Code: Hashable, Sendable, RawRepresentable, Codable {

        public let rawValue: String

        public init(rawValue: String) {
            self.rawValue = rawValue
        }

        // Quyền
        public static let cameraPermissionDenied = Code(rawValue: "cameraPermissionDenied")
        public static let microphonePermissionDenied = Code(rawValue: "microphonePermissionDenied")

        // Cấu hình / component
        public static let cameraUnavailable = Code(rawValue: "cameraUnavailable")
        public static let configurationFailed = Code(rawValue: "configurationFailed")
        public static let incompatibleComponents = Code(rawValue: "incompatibleComponents")
        public static let unsupported = Code(rawValue: "unsupported")

        // Filter / asset
        public static let duplicateFilterID = Code(rawValue: "duplicateFilterID")
        public static let assetNotFound = Code(rawValue: "assetNotFound")

        // Tracking
        public static let trackingFailed = Code(rawValue: "trackingFailed")

        // Render / ghi ảnh / video
        public static let renderFailed = Code(rawValue: "renderFailed")
        public static let recordingFailed = Code(rawValue: "recordingFailed")
        public static let photoCaptureFailed = Code(rawValue: "photoCaptureFailed")
    }

    public let code: Code
    public let message: String

    public init(code: Code, message: String = "") {
        self.code = code
        self.message = message
    }

    /// Cách viết ngắn: `FaceFilterError(.duplicateFilterID, "…")`.
    public init(_ code: Code, _ message: String = "") {
        self.init(code: code, message: message)
    }

    public var errorDescription: String? {
        message.isEmpty ? code.rawValue : message
    }

    public var description: String {
        "FaceFilterError(\(code.rawValue)): \(message)"
    }
}
