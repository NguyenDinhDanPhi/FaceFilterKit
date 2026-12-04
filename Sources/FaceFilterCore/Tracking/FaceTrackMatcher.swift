//
//  FaceTrackMatcher.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation

/// Gán `FaceID` ổn định cho khuôn mặt giữa các frame bằng IoU của hộp bao.
///
/// - Track còn được giữ sau khi mất mặt tối đa `maximumMissedFrames` frame, nên
///   mặt quay lại sớm vẫn giữ ID.
/// - Không bao giờ tái sử dụng ID cũ.
/// - Thread-safe.
public final class FaceTrackMatcher: @unchecked Sendable {

    public struct Configuration: Sendable, Equatable {

        /// IoU tối thiểu để coi là cùng một mặt.
        public var minimumIoU: CGFloat
        /// Số frame được phép mất trước khi xoá track.
        public var maximumMissedFrames: Int

        public init(minimumIoU: CGFloat = 0.3, maximumMissedFrames: Int = 15) {
            self.minimumIoU = min(max(minimumIoU, 0), 1)
            self.maximumMissedFrames = max(maximumMissedFrames, 0)
        }
    }

    private struct Track {
        var id: FaceID
        var box: CGRect
        var firstSeen: TimeInterval
        var lastSeen: TimeInterval
        var missedFrames: Int
    }

    private struct State {
        var tracks: [FaceID: Track] = [:]
        var nextID: Int = 1
    }

    private let configuration: Configuration
    private let state = LockedState(State())

    public init(configuration: Configuration = .init()) {
        self.configuration = configuration
    }

    /// Gán ID cho các mặt của frame hiện tại. Trả về cùng thứ tự đầu vào.
    public func assignIDs(to faces: [FaceObservation], at time: TimeInterval) -> [FaceObservation] {
        state.withLock { state in
            // 1. Tính IoU với các track cũ, sắp giảm dần để ghép tham lam.
            var candidates: [(faceIndex: Int, trackID: FaceID, iou: CGFloat)] = []
            for (faceIndex, face) in faces.enumerated() {
                for (trackID, track) in state.tracks {
                    let iou = FaceTrackMatcher.intersectionOverUnion(face.boundingBox, track.box)
                    if iou >= configuration.minimumIoU {
                        candidates.append((faceIndex, trackID, iou))
                    }
                }
            }
            candidates.sort {
                if $0.iou != $1.iou { return $0.iou > $1.iou }
                if $0.faceIndex != $1.faceIndex { return $0.faceIndex < $1.faceIndex }
                return $0.trackID.rawValue < $1.trackID.rawValue
            }

            var matchedFaces: [Int: FaceID] = [:]
            var matchedTracks: Set<FaceID> = []
            var liveTracks: Set<FaceID> = []
            for candidate in candidates {
                guard matchedFaces[candidate.faceIndex] == nil,
                      !matchedTracks.contains(candidate.trackID) else { continue }
                matchedFaces[candidate.faceIndex] = candidate.trackID
                matchedTracks.insert(candidate.trackID)
            }

            var result: [FaceObservation] = []
            result.reserveCapacity(faces.count)

            for (index, face) in faces.enumerated() {
                let id: FaceID
                let firstSeen: TimeInterval
                if let matched = matchedFaces[index], var track = state.tracks[matched] {
                    id = matched
                    firstSeen = track.firstSeen
                    track.box = face.boundingBox
                    track.lastSeen = time
                    track.missedFrames = 0
                    state.tracks[matched] = track
                } else {
                    id = FaceID(rawValue: state.nextID)
                    state.nextID += 1
                    firstSeen = time
                    state.tracks[id] = Track(id: id,
                                             box: face.boundingBox,
                                             firstSeen: time,
                                             lastSeen: time,
                                             missedFrames: 0)
                    liveTracks.insert(id)
                }
                result.append(face.with(id: id,
                                        trackedDuration: max(0, time - firstSeen)))
            }

            // 2. Track không được ghép: tăng missed, xoá khi quá ngưỡng.
            liveTracks.formUnion(matchedTracks)
            var toRemove: [FaceID] = []
            for (trackID, track) in Array(state.tracks) where !liveTracks.contains(trackID) {
                var updated = track
                updated.missedFrames += 1
                if updated.missedFrames > configuration.maximumMissedFrames {
                    toRemove.append(trackID)
                } else {
                    state.tracks[trackID] = updated
                }
            }
            for trackID in toRemove {
                state.tracks.removeValue(forKey: trackID)
            }

            return result
        }
    }

    /// Xoá toàn bộ track và đánh số lại từ 1.
    public func reset() {
        state.withLock {
            $0.tracks.removeAll()
            $0.nextID = 1
        }
    }

    /// Số track đang giữ (kể cả track đang chờ mặt quay lại).
    public var trackedFaceCount: Int {
        state.withLock { $0.tracks.count }
    }

    /// IoU của hai hình chữ nhật. Trả 0 nếu không giao nhau hoặc hộp rỗng.
    public static func intersectionOverUnion(_ a: CGRect, _ b: CGRect) -> CGFloat {
        guard a.width > 0, a.height > 0, b.width > 0, b.height > 0 else { return 0 }
        let intersection = a.intersection(b)
        guard !intersection.isNull, intersection.width > 0, intersection.height > 0 else { return 0 }
        let intersectionArea = intersection.width * intersection.height
        let unionArea = a.width * a.height + b.width * b.height - intersectionArea
        guard unionArea > 0 else { return 0 }
        return intersectionArea / unionArea
    }
}
