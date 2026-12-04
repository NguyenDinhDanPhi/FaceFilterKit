//
//  VideoFrameSink.swift
//  FaceFilterCore
//

import Foundation

/// Nơi nhận frame đã vẽ filter: preview, recorder, RTMP, analytics…
public protocol VideoFrameSink: AnyObject, Sendable {

    /// Gọi trên queue của pipeline. Phải trả về nhanh; việc nặng tự đẩy sang
    /// queue riêng. Không được giữ frame lâu hơn lần gọi này nếu sink không
    /// tự giữ bản sao buffer.
    func consume(_ frame: VideoFrame)
}
