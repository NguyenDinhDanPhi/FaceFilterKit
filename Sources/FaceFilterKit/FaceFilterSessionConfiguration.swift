//
//  FaceFilterSessionConfiguration.swift
//  FaceFilterKit
//

#if os(iOS)
import Foundation
import FaceFilterCore
import FaceFilterCamera

public extension FaceFilterSession {

    /// Cấu hình cho session mặc định (camera AVFoundation + Vision + Core Image).
    struct Configuration: Sendable {

        public var cameraPosition: CameraPosition
        public var frameRate: Int
        public var resolution: CameraResolution
        public var maximumFaces: Int
        public var smoothing: SmoothingConfiguration
        /// Ảnh/video lưu ra có mirror hay không. Preview camera trước luôn mirror.
        public var outputMirroring: OutputMirroring
        public var recordsAudio: Bool
        public var registersBuiltInFilters: Bool
        /// `false`: `start()` không tự xin quyền, caller tự xin bằng `CameraAuthorization`.
        public var requestsPermissionOnStart: Bool
        /// Khớp khối đầu 3D cho mọi filter. `.disabled` giữ hành vi 2D cũ.
        public var headModel: HeadModelConfiguration

        public init(cameraPosition: CameraPosition = .front,
                    frameRate: Int = 30,
                    resolution: CameraResolution = .hd1280x720,
                    maximumFaces: Int = 1,
                    smoothing: SmoothingConfiguration = .default,
                    outputMirroring: OutputMirroring = .unmirrored,
                    recordsAudio: Bool = false,
                    registersBuiltInFilters: Bool = true,
                    requestsPermissionOnStart: Bool = false,
                    headModel: HeadModelConfiguration = .default) {
            self.cameraPosition = cameraPosition
            self.frameRate = min(max(frameRate, 1), 60)
            self.resolution = resolution
            self.maximumFaces = max(maximumFaces, 1)
            self.smoothing = smoothing
            self.outputMirroring = outputMirroring
            self.recordsAudio = recordsAudio
            self.registersBuiltInFilters = registersBuiltInFilters
            self.requestsPermissionOnStart = requestsPermissionOnStart
            self.headModel = headModel
        }

        /// Kích thước frame sau khi xoay camera (portrait): 1280×720 → 720×1280.
        var outputFrameSize: CGSize {
            let width = min(resolution.width, resolution.height)
            let height = max(resolution.width, resolution.height)
            return CGSize(width: width, height: height)
        }
    }
}
#endif
