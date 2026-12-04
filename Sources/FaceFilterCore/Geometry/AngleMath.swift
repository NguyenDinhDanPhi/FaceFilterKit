//
//  AngleMath.swift
//  FaceFilterCore
//

import Foundation

/// Toán góc (radian) dùng cho làm mượt và đặt filter.
public enum AngleMath {

    public static let twoPi = 2 * Double.pi

    /// Chuẩn hoá góc về khoảng `[-π, π)`.
    public static func normalize(_ angle: Double) -> Double {
        guard angle.isFinite else { return 0 }
        var value = angle.truncatingRemainder(dividingBy: twoPi)
        if value >= .pi { value -= twoPi }
        if value < -.pi { value += twoPi }
        return value
    }

    /// Hiệu ngắn nhất từ `from` tới `to`, trong `[-π, π)`.
    public static func shortestDelta(from: Double, to: Double) -> Double {
        normalize(to - from)
    }

    /// Dịch `angle` một bội số của 2π để gần `reference` nhất.
    ///
    /// Dùng để làm mượt góc qua mốc ±π mà không bị nhảy.
    public static func unwrap(_ angle: Double, near reference: Double) -> Double {
        guard angle.isFinite, reference.isFinite else { return angle }
        return angle + twoPi * ((reference - angle) / twoPi).rounded()
    }

    /// Roll của mặt đo từ đường nối hai mắt (trái → phải) trong frame pixel space.
    ///
    /// Kết quả dương = đường nối mắt xoay theo chiều kim đồng hồ trên ảnh.
    public static func roll(from leftEye: CGPoint, to rightEye: CGPoint) -> Double {
        Double(atan2(rightEye.y - leftEye.y, rightEye.x - leftEye.x))
    }

    /// Kẹp góc về khoảng cho trước.
    public static func clamp(_ angle: Double, to range: ClosedRange<Double>) -> Double {
        min(max(angle, range.lowerBound), range.upperBound)
    }
}
