//
//  FacePresence.swift
//  FaceFilterCore
//

import Foundation

/// Tính `presence` (fade-in / giữ khi mất mặt / fade-out) cho từng `FaceID`.
///
/// - Mặt mới: presence tăng 0 → 1 trong `fadeDuration`.
/// - Mặt mất: giữ nguyên observation thêm `lostFaceGracePeriod`, rồi giảm dần
///   về 0 và bị bỏ khỏi kết quả.
public final class FacePresence: @unchecked Sendable {

    private struct Entry {
        var firstSeen: TimeInterval
        var lastSeen: TimeInterval
        var lastUpdate: TimeInterval
        var presence: Float
        var lastObservation: FaceObservation
    }

    private struct State {
        var entries: [FaceID: Entry] = [:]
    }

    private let configuration: SmoothingConfiguration
    private let state = LockedState(State())

    public init(configuration: SmoothingConfiguration = .default) {
        self.configuration = configuration
    }

    /// Cập nhật presence và trả về các mặt còn hiển thị (kể cả mặt đang fade-out).
    public func update(faces: [FaceObservation], at time: TimeInterval) -> [FaceObservation] {
        let fade = configuration.fadeDuration
        let grace = configuration.lostFaceGracePeriod
        let seenIDs = Set(faces.map(\.id))

        return state.withLock { state in
            var result: [FaceObservation] = []
            result.reserveCapacity(faces.count)

            for face in faces {
                if var entry = state.entries[face.id] {
                    let dt = max(0, time - entry.lastUpdate)
                    if fade > 0 {
                        entry.presence = min(1, entry.presence + Float(dt / fade))
                    } else {
                        entry.presence = 1
                    }
                    entry.lastSeen = time
                    entry.lastUpdate = time
                    entry.lastObservation = face
                    state.entries[face.id] = entry
                    result.append(face.with(presence: entry.presence,
                                            trackedDuration: time - entry.firstSeen))
                } else {
                    let presence: Float = fade > 0 ? 0 : 1
                    let entry = Entry(firstSeen: time,
                                      lastSeen: time,
                                      lastUpdate: time,
                                      presence: presence,
                                      lastObservation: face)
                    state.entries[face.id] = entry
                    result.append(face.with(presence: presence, trackedDuration: 0))
                }
            }

            var removed: [FaceID] = []
            let missingIDs = state.entries.keys.filter { !seenIDs.contains($0) }
            for id in missingIDs {
                guard let original = state.entries[id] else { continue }
                var entry = original
                let missing = time - entry.lastSeen

                if missing <= grace {
                    // Giữ mặt, không đổi presence.
                    entry.lastUpdate = time
                    state.entries[id] = entry
                    result.append(entry.lastObservation.with(presence: entry.presence,
                                                             trackedDuration: time - entry.firstSeen))
                } else if fade > 0 {
                    let faded = 1 - Float((missing - grace) / fade)
                    if faded > 0 {
                        entry.presence = faded
                        entry.lastUpdate = time
                        state.entries[id] = entry
                        result.append(entry.lastObservation.with(presence: faded,
                                                                 trackedDuration: time - entry.firstSeen))
                    } else {
                        removed.append(id)
                    }
                } else {
                    removed.append(id)
                }
            }
            for id in removed {
                state.entries.removeValue(forKey: id)
            }
            return result
        }
    }

    public func reset() {
        state.withLock { $0.entries.removeAll() }
    }
}
