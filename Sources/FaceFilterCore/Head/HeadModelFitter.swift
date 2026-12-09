//
//  HeadModelFitter.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation
import simd

/// Cấu hình khớp khối đầu.
public struct HeadModelConfiguration: Sendable, Equatable {

    /// Tắt thì pipeline giữ hành vi 2D cũ (không có `FaceObservation.head`).
    public var isEnabled: Bool
    /// Góc nhìn ngang giả định của camera (độ). Vision không cho thông số camera.
    public var horizontalFieldOfView: Float
    /// Hiệu chỉnh khối đầu theo từng người khi mặt nhìn thẳng.
    public var calibratesShape: Bool
    /// Khớp thất bại thì giữ pose cũ tối đa bấy nhiêu giây.
    public var holdDuration: TimeInterval

    public init(isEnabled: Bool = true,
                horizontalFieldOfView: Float = 60,
                calibratesShape: Bool = true,
                holdDuration: TimeInterval = 0.3) {
        self.isEnabled = isEnabled
        self.horizontalFieldOfView = horizontalFieldOfView
        self.calibratesShape = calibratesShape
        self.holdDuration = max(holdDuration, 0)
    }

    public static let `default` = HeadModelConfiguration()
    public static let disabled = HeadModelConfiguration(isEnabled: false)
}

/// Khớp khối đầu 3D (`HeadModel`) vào landmark 2D của từng khuôn mặt (PnP).
///
/// Mỗi frame giải vị trí + hướng của khối đầu cứng sao cho các điểm chuẩn chiếu
/// xuống ảnh khớp landmark nhất (Levenberg–Marquardt, sai số có trọng số,
/// Huber). Điểm phía xa khi quay đầu (Vision chỉ đoán) tự giảm trọng số.
/// State (pose trước, hiệu chỉnh khối đầu) tách theo `FaceID`.
public final class HeadModelFitter: @unchecked Sendable {

    private struct FaceState {
        var pose: HeadPose?
        var poseTime: TimeInterval
        var offsets: [SIMD2<Float>]
        var lastSeen: TimeInterval
    }

    private struct State {
        var faces: [FaceID: FaceState] = [:]
    }

    public let configuration: HeadModelConfiguration
    private let state = LockedState(State())
    private let staleTimeout: TimeInterval = 2

    /// Ngưỡng sai số (IPD) để chấp nhận kết quả.
    static let maximumFitError: Float = 0.12

    public init(configuration: HeadModelConfiguration = .default) {
        self.configuration = configuration
    }

    /// Khớp tất cả khuôn mặt, trả về cùng thứ tự với `head` và `pose` mới.
    /// Mặt khớp thất bại giữ nguyên (head = nil) để filter dùng đường 2D.
    public func fit(_ faces: [FaceObservation],
                    frameSize: CGSize,
                    at time: TimeInterval) -> [FaceObservation] {
        guard configuration.isEnabled, frameSize.width > 0, frameSize.height > 0 else { return faces }
        let camera = FaceCamera(frameSize: frameSize,
                                horizontalFieldOfView: configuration.horizontalFieldOfView)
        return state.withLock { storage in
            let ids = Set(faces.map(\.id))
            storage.faces = storage.faces.filter { id, face in
                ids.contains(id) || time - face.lastSeen <= staleTimeout
            }
            return faces.map { face in
                var faceState = storage.faces[face.id]
                    ?? FaceState(pose: nil,
                                 poseTime: -.infinity,
                                 offsets: Array(repeating: .zero, count: HeadModel.Point.allCases.count),
                                 lastSeen: time)
                let result = fitOne(face, camera: camera, time: time, state: &faceState)
                faceState.lastSeen = time
                storage.faces[face.id] = faceState
                return result
            }
        }
    }

    public func reset() {
        state.withLock { $0.faces.removeAll() }
    }

    /// Khớp một lần, không giữ state (ảnh tĩnh).
    public static func fitOnce(_ faces: [FaceObservation],
                               frameSize: CGSize,
                               configuration: HeadModelConfiguration = .default) -> [FaceObservation] {
        var config = configuration
        config.calibratesShape = false
        return HeadModelFitter(configuration: config).fit(faces, frameSize: frameSize, at: 0)
    }

    // MARK: - Private

    private func fitOne(_ face: FaceObservation,
                        camera: FaceCamera,
                        time: TimeInterval,
                        state: inout FaceState) -> FaceObservation {
        let correspondences = HeadLandmarkExtractor.correspondences(for: face)
        let model = HeadModel.standard.applying(offsets: state.offsets)

        var solved: HeadPoseSolver.Result?
        if correspondences.count >= HeadLandmarkExtractor.minimumCount {
            let solver = HeadPoseSolver(correspondences: correspondences,
                                        model: model,
                                        camera: camera,
                                        visionPose: face.pose,
                                        previousRotation: recentPose(state, time: time)?.rotation)
            if let previous = recentPose(state, time: time) {
                solved = solver.solve(rotation: previous.rotation,
                                      translation: previous.translation,
                                      iterations: 8)
            }
            if solved == nil || solved!.fitError > HeadModelFitter.maximumFitError * 0.6 {
                for yaw in initialYawCandidates(face.pose.yaw) {
                    let guess = initialGuess(face, yaw: yaw, camera: camera)
                    guard let candidate = solver.solve(rotation: guess.rotation,
                                                       translation: guess.translation,
                                                       iterations: 14) else { continue }
                    if solved == nil || candidate.cost < solved!.cost {
                        solved = candidate
                    }
                }
            }
        }

        if let solved, isAcceptable(solved) {
            let pose = HeadPose(rotation: solved.rotation,
                                translation: solved.translation,
                                camera: camera,
                                model: model,
                                fitError: solved.fitError)
            state.pose = pose
            state.poseTime = time
            if configuration.calibratesShape {
                calibrate(&state, pose: pose, correspondences: correspondences, solved: solved)
            }
            return face.with(pose: pose.eulerAngles, head: pose)
        }

        // Thất bại: giữ pose cũ một lúc.
        if let previous = recentPose(state, time: time, within: configuration.holdDuration) {
            var held = previous
            held.camera = camera
            return face.with(pose: held.eulerAngles, head: held)
        }
        return face
    }

    private func recentPose(_ state: FaceState,
                            time: TimeInterval,
                            within window: TimeInterval = 0.5) -> HeadPose? {
        guard let pose = state.pose, time - state.poseTime <= window else { return nil }
        return pose
    }

    private func initialYawCandidates(_ visionYaw: Double) -> [Double] {
        var candidates = [visionYaw]
        for yaw in [0.0, 0.6, -0.6] where abs(yaw - visionYaw) > 0.3 {
            candidates.append(yaw)
        }
        return candidates
    }

    private func initialGuess(_ face: FaceObservation,
                              yaw: Double,
                              camera: FaceCamera) -> (rotation: simd_quatf, translation: SIMD3<Float>) {
        let pose = FacePose(roll: face.pose.roll, yaw: yaw, pitch: face.pose.pitch)
        let rotation = HeadPose.rotation(from: pose)
        let scale = Float(face.eyeDistance) / max(Float(cos(yaw)), 0.4)
        let depth = camera.focalLength * HeadModel.metersPerUnit / max(scale, 1)
        let translation = camera.unproject(face.eyeMidpoint, depth: depth)
        return (rotation, translation)
    }

    private func isAcceptable(_ result: HeadPoseSolver.Result) -> Bool {
        let depth = -result.translation.z
        return result.fitError.isFinite
            && result.fitError <= HeadModelFitter.maximumFitError
            && depth > 0.08 && depth < 4
            && result.visibleCount >= HeadLandmarkExtractor.minimumCount
    }

    /// Hiệu chỉnh khối đầu theo người: chỉ khi mặt gần chính diện và khớp tốt.
    private func calibrate(_ state: inout FaceState,
                           pose: HeadPose,
                           correspondences: [HeadCorrespondence],
                           solved: HeadPoseSolver.Result) {
        let angles = pose.eulerAngles
        guard abs(angles.yaw) < 0.21, abs(angles.pitch) < 0.21,
              solved.medianError < 0.05,
              correspondences.count >= 12 else { return }

        // Thước đo là khoảng cách hai con ngươi (= 1 IPD): đặt lại độ sâu theo
        // con ngươi trước khi tính độ lệch, để hiệu chỉnh không nuốt sai số
        // độ sâu (mặt dài trông như mặt gần hơn).
        var reference = pose
        if let left = correspondences.first(where: { $0.point == .leftPupil })?.image,
           let right = correspondences.first(where: { $0.point == .rightPupil })?.image {
            let observed = Float(FaceGeometry.distance(left, right))
            let expected = Float(pose.camera.pixels(forMeters: HeadModel.metersPerUnit, atDepth: 1))
                * Float(cos(angles.yaw))
            if observed > 1 {
                let depth = expected / observed
                let origin = pose.project(SIMD3<Float>.zero)
                reference.translation = pose.camera.unproject(origin, depth: depth)
            }
        }

        let alpha: Float = 0.1
        let scale = Float(reference.pixelsPerUnit())
        let inverse = reference.rotation.inverse
        for item in correspondences where item.point != .leftPupil && item.point != .rightPupil {
            let predicted = reference.project(item.point)
            let dx = Float(item.image.x - predicted.x) / scale
            let dy = -Float(item.image.y - predicted.y) / scale
            let local = inverse.act(SIMD3<Float>(dx, dy, 0))
            state.offsets[item.point.rawValue] += alpha * SIMD2<Float>(local.x, local.y)
        }

        // Đối xứng trái/phải, đường giữa nằm trên trục.
        for (left, right) in HeadModel.symmetricPairs {
            let l = state.offsets[left.rawValue]
            let r = state.offsets[right.rawValue]
            let x = (r.x - l.x) / 2
            let y = (r.y + l.y) / 2
            state.offsets[left.rawValue] = SIMD2<Float>(-x, y)
            state.offsets[right.rawValue] = SIMD2<Float>(x, y)
        }
        for point in HeadModel.midlinePoints {
            state.offsets[point.rawValue].x = 0
        }

        // Bỏ thành phần "ngẩng/cúi": dịch y tỉ lệ với z tương đương xoay pitch,
        // để hiệu chỉnh không nuốt mất góc pitch thật.
        var numerator: Float = 0
        var denominator: Float = 0
        for point in HeadModel.fittingPoints {
            let z = HeadModel.standard.position(point).z
            numerator += state.offsets[point.rawValue].y * z
            denominator += z * z
        }
        if denominator > 0 {
            let theta = numerator / denominator
            for point in HeadModel.fittingPoints {
                state.offsets[point.rawValue].y -= HeadModel.standard.position(point).z * theta
            }
        }
        state.offsets[HeadModel.Point.leftPupil.rawValue] = .zero
        state.offsets[HeadModel.Point.rightPupil.rawValue] = .zero

        for index in state.offsets.indices {
            let length = simd_length(state.offsets[index])
            if length > 0.2 {
                state.offsets[index] *= 0.2 / length
            }
        }
    }
}

// MARK: - Solver

/// Levenberg–Marquardt trên 6 tham số (vector xoay + dịch chuyển).
struct HeadPoseSolver {

    struct Result {
        var rotation: simd_quatf
        var translation: SIMD3<Float>
        /// Sai số chiếu lại trung bình (IPD, Huber) của điểm nhìn thấy.
        var fitError: Float
        /// Trung vị sai số (IPD) của điểm nhìn thấy.
        var medianError: Float
        var cost: Double
        var visibleCount: Int
    }

    let correspondences: [HeadCorrespondence]
    let model: HeadModel
    let camera: FaceCamera
    let visionPose: FacePose?
    let previousRotation: simd_quatf?

    /// Độ nhiễu landmark (IPD).
    static let landmarkSigma: Float = 0.04
    /// Ngưỡng Huber (IPD).
    static let huberThreshold: Float = 0.06
    /// Độ tin góc Vision (rad).
    static let visionSigma: Float = 0.5
    /// Độ tin pose frame trước (rad).
    static let temporalSigma: Float = 0.6

    private var points: [SIMD3<Float>] { correspondences.map { model.position($0.point) } }

    func solve(rotation: simd_quatf,
               translation: SIMD3<Float>,
               iterations: Int) -> Result? {
        let locals = points
        let normals = correspondences.map { model.normal($0.point) }
        let bases = correspondences.map { HeadModel.baseWeight($0.point) }

        var r = simd_normalize(rotation)
        var t = translation
        var lambda = 1e-3

        for _ in 0..<iterations {
            guard -t.z > 0.02 else { return nil }
            let weights = self.weights(rotation: r, translation: t,
                                       locals: locals, normals: normals, bases: bases)
            let scale = Float(camera.pixels(forMeters: HeadModel.metersPerUnit, atDepth: -t.z))
            let r0 = residuals(rotation: r, translation: t, locals: locals,
                               weights: weights, scale: scale)
            let cost0 = r0.reduce(0) { $0 + $1 * $1 }

            let eps: Float = 1e-4
            var jacobian = [[Double]](repeating: [Double](repeating: 0, count: 6), count: r0.count)
            for k in 0..<6 {
                var delta = [Float](repeating: 0, count: 6)
                delta[k] = eps
                let (rk, tk) = HeadPoseSolver.apply(delta, rotation: r, translation: t)
                let res = residuals(rotation: rk, translation: tk, locals: locals,
                                    weights: weights, scale: scale)
                for i in res.indices {
                    jacobian[i][k] = (res[i] - r0[i]) / Double(eps)
                }
            }

            var a = [[Double]](repeating: [Double](repeating: 0, count: 6), count: 6)
            var g = [Double](repeating: 0, count: 6)
            for i in r0.indices {
                let row = jacobian[i]
                for p in 0..<6 {
                    g[p] += row[p] * r0[i]
                    for q in p..<6 {
                        a[p][q] += row[p] * row[q]
                    }
                }
            }
            for p in 0..<6 {
                for q in 0..<p { a[p][q] = a[q][p] }
            }

            var accepted = false
            var stepSize: Double = 0
            for _ in 0..<6 {
                var damped = a
                for p in 0..<6 {
                    damped[p][p] += lambda * max(a[p][p], 1e-6) + 1e-9
                }
                guard let step = HeadPoseSolver.solveLinear(damped, g.map { -$0 }) else {
                    lambda *= 10
                    continue
                }
                let delta = step.map { Float($0) }
                let (rn, tn) = HeadPoseSolver.apply(delta, rotation: r, translation: t)
                guard -tn.z > 0.02 else {
                    lambda *= 10
                    continue
                }
                let res = residuals(rotation: rn, translation: tn, locals: locals,
                                    weights: weights, scale: scale)
                let cost = res.reduce(0) { $0 + $1 * $1 }
                if cost < cost0 {
                    r = rn
                    t = tn
                    lambda = max(lambda / 3, 1e-7)
                    accepted = true
                    stepSize = step.reduce(0) { $0 + $1 * $1 }.squareRoot()
                    break
                }
                lambda *= 5
            }
            if !accepted || stepSize < 1e-6 { break }
        }

        guard -t.z > 0.02, r.vector.x.isFinite, t.x.isFinite else { return nil }
        let finalWeights = weights(rotation: r, translation: t,
                                   locals: locals, normals: normals, bases: bases)
        let scale = Float(camera.pixels(forMeters: HeadModel.metersPerUnit, atDepth: -t.z))
        let finalResiduals = residuals(rotation: r, translation: t, locals: locals,
                                       weights: finalWeights, scale: scale)
        let cost = finalResiduals.reduce(0) { $0 + $1 * $1 }

        // Sai số trung bình theo độ nhìn thấy, dạng Huber để một điểm lệch
        // (Vision bắt sai) không làm hỏng cả kết quả.
        var sum: Float = 0
        var total: Float = 0
        var visibleCount = 0
        var visibleErrors: [Float] = []
        let delta = HeadPoseSolver.huberThreshold
        for (index, item) in correspondences.enumerated() {
            let visibility = HeadPoseSolver.visibility(rotation: r, translation: t,
                                                       local: locals[index], normal: normals[index])
            let predicted = camera.project(t + r.act(locals[index] * HeadModel.metersPerUnit))
            let ex = Float(predicted.x - item.image.x) / scale
            let ey = Float(predicted.y - item.image.y) / scale
            let error = (ex * ex + ey * ey).squareRoot()
            let loss = error <= delta ? error * error : delta * (2 * error - delta)
            sum += visibility * loss
            total += visibility
            if visibility > 0.5 {
                visibleCount += 1
                visibleErrors.append(error)
            }
        }
        let fitError = total > 0 ? (sum / total).squareRoot() : .infinity
        let sorted = visibleErrors.sorted()
        let median = sorted.isEmpty ? .infinity : sorted[sorted.count / 2]
        return Result(rotation: r, translation: t, fitError: fitError, medianError: median,
                      cost: cost, visibleCount: visibleCount)
    }

    // MARK: - Residual

    private func residuals(rotation: simd_quatf,
                           translation: SIMD3<Float>,
                           locals: [SIMD3<Float>],
                           weights: [Float],
                           scale: Float) -> [Double] {
        var result: [Double] = []
        result.reserveCapacity(locals.count * 2 + 5)
        for (index, item) in correspondences.enumerated() {
            let world = translation + rotation.act(locals[index] * HeadModel.metersPerUnit)
            let predicted = camera.project(world)
            let w = weights[index].squareRoot() / HeadPoseSolver.landmarkSigma
            result.append(Double(w * Float(predicted.x - item.image.x) / scale))
            result.append(Double(w * Float(predicted.y - item.image.y) / scale))
        }

        let angles = HeadPose.angles(of: rotation)
        if let visionPose {
            let yaw = AngleMath.shortestDelta(from: visionPose.yaw, to: angles.yaw)
            let pitch = AngleMath.shortestDelta(from: visionPose.pitch, to: angles.pitch)
            result.append(yaw / Double(HeadPoseSolver.visionSigma))
            result.append(pitch / Double(HeadPoseSolver.visionSigma))
        }
        if let previousRotation {
            var difference = rotation * previousRotation.inverse
            if difference.real < 0 { difference = simd_quatf(vector: -difference.vector) }
            let angle = difference.angle
            let axis = angle > 1e-6 ? difference.axis : SIMD3<Float>(0, 0, 0)
            let v = axis * angle / HeadPoseSolver.temporalSigma
            result.append(Double(v.x))
            result.append(Double(v.y))
            result.append(Double(v.z))
        }
        return result
    }

    private func weights(rotation: simd_quatf,
                         translation: SIMD3<Float>,
                         locals: [SIMD3<Float>],
                         normals: [SIMD3<Float>],
                         bases: [Float]) -> [Float] {
        let scale = Float(camera.pixels(forMeters: HeadModel.metersPerUnit, atDepth: -translation.z))
        return correspondences.indices.map { index in
            let visibility = HeadPoseSolver.visibility(rotation: rotation, translation: translation,
                                                       local: locals[index], normal: normals[index])
            let predicted = camera.project(translation + rotation.act(locals[index] * HeadModel.metersPerUnit))
            let item = correspondences[index]
            let ex = Float(predicted.x - item.image.x) / scale
            let ey = Float(predicted.y - item.image.y) / scale
            let error = (ex * ex + ey * ey).squareRoot()
            let huber = error <= HeadPoseSolver.huberThreshold ? 1 : HeadPoseSolver.huberThreshold / error
            return bases[index] * visibility * huber
        }
    }

    /// 1 khi điểm quay về camera (≤ 60°), giảm dần khi quay ra sau.
    static func visibility(rotation: simd_quatf,
                           translation: SIMD3<Float>,
                           local: SIMD3<Float>,
                           normal: SIMD3<Float>) -> Float {
        let world = translation + rotation.act(local * HeadModel.metersPerUnit)
        let toCamera = simd_normalize(-world)
        let facing = simd_dot(rotation.act(normal), toCamera)
        return min(max((facing + 0.1) / 0.6, 0.05), 1)
    }

    // MARK: - Toán

    /// delta[0..2]: vector xoay (rad, trục camera); delta[3..5]: dịch chuyển (IPD).
    static func apply(_ delta: [Float],
                      rotation: simd_quatf,
                      translation: SIMD3<Float>) -> (simd_quatf, SIMD3<Float>) {
        let omega = SIMD3<Float>(delta[0], delta[1], delta[2])
        let angle = simd_length(omega)
        let increment = angle > 1e-9 ? simd_quatf(angle: angle, axis: omega / angle)
                                     : simd_quatf(angle: 0, axis: SIMD3<Float>(0, 0, 1))
        let move = SIMD3<Float>(delta[3], delta[4], delta[5]) * HeadModel.metersPerUnit
        return (simd_normalize(increment * rotation), translation + move)
    }

    /// Giải hệ n×n bằng khử Gauss có chọn trụ.
    static func solveLinear(_ matrix: [[Double]], _ vector: [Double]) -> [Double]? {
        let n = vector.count
        var a = matrix
        var b = vector
        for column in 0..<n {
            var pivot = column
            for row in (column + 1)..<max(n, column + 1) where abs(a[row][column]) > abs(a[pivot][column]) {
                pivot = row
            }
            guard abs(a[pivot][column]) > 1e-12 else { return nil }
            if pivot != column {
                a.swapAt(pivot, column)
                b.swapAt(pivot, column)
            }
            for row in (column + 1)..<max(n, column + 1) {
                let factor = a[row][column] / a[column][column]
                guard factor != 0 else { continue }
                for k in column..<n {
                    a[row][k] -= factor * a[column][k]
                }
                b[row] -= factor * b[column]
            }
        }
        var x = [Double](repeating: 0, count: n)
        for row in stride(from: n - 1, through: 0, by: -1) {
            var sum = b[row]
            for k in (row + 1)..<n {
                sum -= a[row][k] * x[k]
            }
            x[row] = sum / a[row][row]
        }
        return x
    }
}
