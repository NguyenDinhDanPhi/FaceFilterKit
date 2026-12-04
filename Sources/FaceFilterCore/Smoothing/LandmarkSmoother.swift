//
//  LandmarkSmoother.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation

/// Làm mượt landmark và góc của từng khuôn mặt bằng One Euro.
///
/// Góc được "unwrap" qua mốc ±π trước khi lọc để không bị nhảy.
/// State tách theo `FaceID`, nên nhiều mặt không ảnh hưởng nhau.
public final class LandmarkSmoother: @unchecked Sendable {

    private struct PointFilter {
        var x: OneEuroFilter
        var y: OneEuroFilter

        init(_ template: OneEuroFilter) {
            self.x = template
            self.y = template
        }

        mutating func apply(_ point: CGPoint, at time: TimeInterval) -> CGPoint {
            CGPoint(x: x.filter(Double(point.x), at: time),
                    y: y.filter(Double(point.y), at: time))
        }
    }

    private struct RegionFilter {
        var xs: [OneEuroFilter]
        var ys: [OneEuroFilter]

        init(template: OneEuroFilter, count: Int) {
            self.xs = Array(repeating: template, count: count)
            self.ys = Array(repeating: template, count: count)
        }
    }

    private struct FaceState {
        var points: [FaceLandmark: PointFilter] = [:]
        var regions: [FaceLandmark: RegionFilter] = [:]
        var roll: OneEuroFilter
        var yaw: OneEuroFilter
        var pitch: OneEuroFilter
        var lastRoll: Double
        var lastYaw: Double
        var lastPitch: Double
        var lastSeen: TimeInterval

        init(template: OneEuroFilter, pose: FacePose, time: TimeInterval) {
            self.roll = template
            self.yaw = template
            self.pitch = template
            self.lastRoll = pose.roll
            self.lastYaw = pose.yaw
            self.lastPitch = pose.pitch
            self.lastSeen = time
        }
    }

    private struct State {
        var faces: [FaceID: FaceState] = [:]
    }

    /// Xoá state của mặt không còn xuất hiện sau khoảng thời gian này.
    private let staleTimeout: TimeInterval = 2.0

    private let configuration: SmoothingConfiguration
    private let state = LockedState(State())

    public init(configuration: SmoothingConfiguration = .default) {
        self.configuration = configuration
    }

    /// Làm mượt tất cả khuôn mặt trong frame. Trả về cùng thứ tự.
    public func smooth(_ faces: [FaceObservation], at time: TimeInterval) -> [FaceObservation] {
        guard let template = configuration.makeFilter() else { return faces }

        return state.withLock { storage in
            let currentIDs = Set(faces.map(\.id))
            storage.faces = storage.faces.filter { id, faceState in
                currentIDs.contains(id) || (time - faceState.lastSeen) <= staleTimeout
            }

            var result: [FaceObservation] = []
            result.reserveCapacity(faces.count)
            for face in faces {
                result.append(smoothed(face, at: time, template: template, state: &storage))
            }
            return result
        }
    }

    /// Convenience cho một mặt. Vẫn giữ state của các mặt khác.
    public func smooth(_ face: FaceObservation, at time: TimeInterval) -> FaceObservation {
        guard let template = configuration.makeFilter() else { return face }
        return state.withLock { state in
            smoothed(face, at: time, template: template, state: &state)
        }
    }

    public func reset() {
        state.withLock { $0.faces.removeAll() }
    }

    // MARK: - Private

    private func smoothed(_ face: FaceObservation,
                          at time: TimeInterval,
                          template: OneEuroFilter,
                          state: inout State) -> FaceObservation {
        var faceState = state.faces[face.id] ?? FaceState(template: template,
                                                         pose: face.pose,
                                                         time: time)

        var points: [FaceLandmark: CGPoint] = [:]
        points.reserveCapacity(face.landmarks.points.count)
        for (landmark, point) in face.landmarks.points {
            var filter = faceState.points[landmark] ?? PointFilter(template)
            points[landmark] = filter.apply(point, at: time)
            faceState.points[landmark] = filter
        }

        var regions: [FaceLandmark: [CGPoint]] = [:]
        regions.reserveCapacity(face.landmarks.regions.count)
        for (name, regionPoints) in face.landmarks.regions {
            var filter: RegionFilter
            if let existing = faceState.regions[name], existing.xs.count == regionPoints.count {
                filter = existing
            } else {
                filter = RegionFilter(template: template, count: regionPoints.count)
            }
            var smoothedPoints: [CGPoint] = []
            smoothedPoints.reserveCapacity(regionPoints.count)
            for (index, point) in regionPoints.enumerated() {
                smoothedPoints.append(CGPoint(x: filter.xs[index].filter(Double(point.x), at: time),
                                              y: filter.ys[index].filter(Double(point.y), at: time)))
            }
            faceState.regions[name] = filter
            regions[name] = smoothedPoints
        }

        let unwrappedRoll = AngleMath.unwrap(face.pose.roll, near: faceState.lastRoll)
        let unwrappedYaw = AngleMath.unwrap(face.pose.yaw, near: faceState.lastYaw)
        let unwrappedPitch = AngleMath.unwrap(face.pose.pitch, near: faceState.lastPitch)

        let filteredRoll = faceState.roll.filter(unwrappedRoll, at: time)
        let filteredYaw = faceState.yaw.filter(unwrappedYaw, at: time)
        let filteredPitch = faceState.pitch.filter(unwrappedPitch, at: time)

        faceState.lastRoll = unwrappedRoll
        faceState.lastYaw = unwrappedYaw
        faceState.lastPitch = unwrappedPitch
        faceState.lastSeen = time
        state.faces[face.id] = faceState

        let pose = FacePose(roll: AngleMath.normalize(filteredRoll),
                            yaw: AngleMath.normalize(filteredYaw),
                            pitch: AngleMath.normalize(filteredPitch))

        return FaceObservation(id: face.id,
                               boundingBox: face.boundingBox,
                               landmarks: FaceLandmarks(points: points, regions: regions),
                               pose: pose,
                               confidence: face.confidence,
                               presence: face.presence,
                               trackedDuration: face.trackedDuration)
    }
}
