//
//  VideoFrameSource.swift
//  FaceFilterCore
//

import Foundation

/// Nguồn frame: camera (AVFoundation), ARKit, file video, hoặc pipeline có sẵn
/// của caller.
public protocol VideoFrameSource: AnyObject, Sendable {

    /// `handler` được gọi trên `queue`. Source không được giữ frame lâu hơn lần
    /// gọi đó và phải gọi tuần tự trên `queue`.
    func setFrameHandler(_ handler: (@Sendable (VideoFrame) -> Void)?, queue: DispatchQueue)

    func start() async throws
    func stop() async
}
