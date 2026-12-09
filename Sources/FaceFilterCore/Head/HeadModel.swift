//
//  HeadModel.swift
//  FaceFilterCore
//

import Foundation
import simd

/// Khối đầu chuẩn dùng để khớp với landmark 2D.
///
/// Đơn vị: **khoảng cách hai con ngươi (IPD) = 1** (≈ 63 mm). Gốc ở giữa hai
/// con ngươi; +x sang phải ảnh, +y lên, +z hướng về camera khi nhìn thẳng.
/// "Trái/phải" theo **hướng ảnh** (trái ảnh = x âm), không theo người trong ảnh,
/// nên frame lật gương vẫn khớp đúng.
///
/// Toạ độ lấy từ số đo nhân trắc trung bình của người lớn (mm, chia 63), rồi
/// được hiệu chỉnh theo từng người khi mặt nhìn thẳng (`HeadModelFitter`).
public struct HeadModel: Sendable, Equatable {

    /// Các điểm của khối đầu.
    public enum Point: Int, CaseIterable, Sendable {
        case leftPupil, rightPupil
        case leftEyeOuter, leftEyeInner, rightEyeInner, rightEyeOuter
        case leftBrow, rightBrow, leftBrowOuter, rightBrowOuter
        case noseBridge, noseTip, leftAlar, rightAlar
        case mouthLeft, mouthRight, upperLip, lowerLip, chin
        // Điểm suy ra (không có landmark tương ứng).
        case forehead, leftCheek, rightCheek
        case headTop, headCenter, leftEar, rightEar
    }

    /// Kích thước khối đầu (rộng, cao, sâu) theo IPD, dùng cho head occluder.
    public static let headSize = SIMD3<Float>(150, 230, 190) / 63

    /// Mét cho một đơn vị (IPD trung bình người lớn).
    public static let metersPerUnit: Float = 0.063

    private var positions: [SIMD3<Float>]

    init(positions: [SIMD3<Float>]) {
        precondition(positions.count == Point.allCases.count)
        self.positions = positions
    }

    public func position(_ point: Point) -> SIMD3<Float> {
        positions[point.rawValue]
    }

    /// Khối đầu trung bình.
    public static let standard: HeadModel = {
        var mm = [SIMD3<Float>](repeating: .zero, count: Point.allCases.count)
        func set(_ point: Point, _ x: Float, _ y: Float, _ z: Float) {
            mm[point.rawValue] = SIMD3<Float>(x, y, z)
        }
        set(.leftPupil, -31.5, 0, 0)
        set(.rightPupil, 31.5, 0, 0)
        set(.leftEyeOuter, -45, -1, -11)
        set(.leftEyeInner, -16, -1, -5)
        set(.rightEyeInner, 16, -1, -5)
        set(.rightEyeOuter, 45, -1, -11)
        set(.leftBrow, -30, 22, 1)
        set(.rightBrow, 30, 22, 1)
        set(.leftBrowOuter, -50, 17, -14)
        set(.rightBrowOuter, 50, 17, -14)
        set(.noseBridge, 0, 6, 6)
        set(.noseTip, 0, -44, 24)
        set(.leftAlar, -17, -41, 6)
        set(.rightAlar, 17, -41, 6)
        set(.mouthLeft, -25, -72, -2)
        set(.mouthRight, 25, -72, -2)
        set(.upperLip, 0, -63, 13)
        set(.lowerLip, 0, -84, 10)
        set(.chin, 0, -122, -4)
        set(.forehead, 0, 43, -3)
        set(.leftCheek, -34, -38, -6)
        set(.rightCheek, 34, -38, -6)
        set(.headTop, 0, 115, -85)
        set(.headCenter, 0, 15, -88)
        set(.leftEar, -72, -15, -88)
        set(.rightEar, 72, -15, -88)
        return HeadModel(positions: mm.map { $0 / 63 })
    }()

    // MARK: - Khớp

    /// Điểm dùng để khớp với landmark.
    static let fittingPoints: [Point] = [
        .leftPupil, .rightPupil,
        .leftEyeOuter, .leftEyeInner, .rightEyeInner, .rightEyeOuter,
        .leftBrow, .rightBrow, .leftBrowOuter, .rightBrowOuter,
        .noseBridge, .noseTip, .leftAlar, .rightAlar,
        .mouthLeft, .mouthRight, .upperLip, .lowerLip, .chin,
    ]

    /// Trọng số gốc: điểm Vision bắt ổn định thì cao.
    static func baseWeight(_ point: Point) -> Float {
        switch point {
        case .leftPupil, .rightPupil, .noseTip: return 1
        case .leftEyeOuter, .leftEyeInner, .rightEyeInner, .rightEyeOuter: return 0.9
        case .mouthLeft, .mouthRight: return 0.8
        case .leftAlar, .rightAlar: return 0.7
        case .leftBrow, .rightBrow, .upperLip, .lowerLip: return 0.6
        case .noseBridge, .chin: return 0.45
        case .leftBrowOuter, .rightBrowOuter: return 0.4
        default: return 0
        }
    }

    /// Pháp tuyến ước lượng (hướng từ tâm đầu ra điểm), để biết điểm còn
    /// nhìn thấy hay đã khuất sau đầu.
    func normal(_ point: Point) -> SIMD3<Float> {
        let center = SIMD3<Float>(0, 10, -80) / 63
        return simd_normalize(position(point) - center)
    }

    /// Cặp đối xứng (trái, phải).
    static let symmetricPairs: [(Point, Point)] = [
        (.leftPupil, .rightPupil),
        (.leftEyeOuter, .rightEyeOuter),
        (.leftEyeInner, .rightEyeInner),
        (.leftBrow, .rightBrow),
        (.leftBrowOuter, .rightBrowOuter),
        (.leftAlar, .rightAlar),
        (.mouthLeft, .mouthRight),
    ]

    static let midlinePoints: [Point] = [.noseBridge, .noseTip, .upperLip, .lowerLip, .chin]

    // MARK: - Hiệu chỉnh

    /// Khối đầu sau khi cộng độ lệch (x, y) đã hiệu chỉnh cho các điểm khớp.
    /// Điểm suy ra (trán, má, đỉnh đầu, tai) được dựng lại từ điểm đã hiệu chỉnh.
    func applying(offsets: [SIMD2<Float>]) -> HeadModel {
        guard offsets.count == Point.allCases.count else { return self }
        let base = HeadModel.standard
        var result = base.positions
        for point in HeadModel.fittingPoints {
            let offset = offsets[point.rawValue]
            result[point.rawValue].x += offset.x
            result[point.rawValue].y += offset.y
        }
        var model = HeadModel(positions: result)

        // Trán: giữ khoảng cách tới lông mày như mẫu.
        let browY = (model.position(.leftBrow).y + model.position(.rightBrow).y) / 2
        let baseBrowY = (base.position(.leftBrow).y + base.position(.rightBrow).y) / 2
        model.positions[Point.forehead.rawValue].y = base.position(.forehead).y + (browY - baseBrowY)

        // Má: giữa tâm mắt và khoé miệng, như bản 2D.
        for (cheek, mouth, pupil) in [(Point.leftCheek, Point.mouthLeft, Point.leftPupil),
                                      (Point.rightCheek, Point.mouthRight, Point.rightPupil)] {
            let mid = (model.position(mouth) + model.position(pupil)) / 2
            model.positions[cheek.rawValue].x = mid.x
            model.positions[cheek.rawValue].y = mid.y
        }

        // Phần đầu: co giãn theo chiều dài mặt (mắt → cằm), giới hạn ±10%.
        let ratio = min(max(model.position(.chin).y / base.position(.chin).y, 0.9), 1.1)
        for point in [Point.headTop, .headCenter, .leftEar, .rightEar] {
            model.positions[point.rawValue] = base.position(point) * ratio
        }
        return model
    }
}
