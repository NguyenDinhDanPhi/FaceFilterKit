//
//  RecordingEvent.swift
//  FaceFilterCamera
//

#if os(iOS)
import Foundation
import FaceFilterCore

/// Lý do kết thúc recording.
public enum RecordingEndReason: String, Sendable, Equatable {
    case stopped
    case background
    case interrupted
    case error
}

/// Sự kiện recording kết thúc ngoài lệnh `stopRecording` của caller.
public enum RecordingEvent: Sendable, Equatable {
    case finished(URL, RecordingEndReason)
    case failed(FaceFilterError)
}
#endif
