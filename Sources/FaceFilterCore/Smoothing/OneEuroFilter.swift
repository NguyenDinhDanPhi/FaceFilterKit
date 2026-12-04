//
//  OneEuroFilter.swift
//  FaceFilterCore
//

import Foundation

/// Bộ lọc One Euro (Casiez et al. 2012) cho một tín hiệu vô hướng.
///
/// - `minCutoff` nhỏ → mượt hơn khi đứng yên.
/// - `beta` lớn → bám nhanh hơn khi chuyển động nhanh.
/// - `derivativeCutoff` lọc vận tốc.
public struct OneEuroFilter: Sendable, Equatable {

    public let minCutoff: Double
    public let beta: Double
    public let derivativeCutoff: Double

    private var lastTime: TimeInterval?
    private var lastRaw: Double?
    private var lastFiltered: Double?
    private var lastDerivative: Double = 0

    public init(minCutoff: Double = 1.0,
                beta: Double = 0.0,
                derivativeCutoff: Double = 1.0) {
        self.minCutoff = max(minCutoff, 0)
        self.beta = max(beta, 0)
        self.derivativeCutoff = max(derivativeCutoff, 0)
    }

    /// Giá trị đã lọc gần nhất.
    public var value: Double? { lastFiltered }

    /// Lọc `value` tại thời điểm `time` (giây). Giá trị không hữu hạn bị bỏ qua.
    public mutating func filter(_ value: Double, at time: TimeInterval) -> Double {
        guard value.isFinite else {
            return lastFiltered ?? 0
        }

        guard let lastTime,
              let lastRaw,
              let lastFiltered,
              time > lastTime else {
            // Frame đầu, hoặc timestamp không tăng: giữ giá trị hiện tại.
            self.lastTime = time
            self.lastRaw = value
            if lastFiltered == nil {
                self.lastFiltered = value
                self.lastDerivative = 0
                return value
            }
            return lastFiltered ?? value
        }

        let dt = time - lastTime
        let derivative = (value - lastRaw) / dt
        let derivativeAlpha = OneEuroFilter.alpha(cutoff: derivativeCutoff, dt: dt)
        let filteredDerivative = derivativeAlpha * derivative + (1 - derivativeAlpha) * lastDerivative

        let cutoff = minCutoff + beta * abs(filteredDerivative)
        let alpha = OneEuroFilter.alpha(cutoff: cutoff, dt: dt)
        let filtered = alpha * value + (1 - alpha) * lastFiltered

        self.lastTime = time
        self.lastRaw = value
        self.lastFiltered = filtered
        self.lastDerivative = filteredDerivative
        return filtered
    }

    public mutating func reset() {
        lastTime = nil
        lastRaw = nil
        lastFiltered = nil
        lastDerivative = 0
    }

    /// Hệ số làm mượt của low-pass bậc một cho cutoff (Hz) và dt (giây).
    static func alpha(cutoff: Double, dt: Double) -> Double {
        guard dt > 0, dt.isFinite else { return 1 }
        guard cutoff > 0, cutoff.isFinite else { return 1 }
        let tau = 1.0 / (2 * Double.pi * cutoff)
        return 1.0 / (1.0 + tau / dt)
    }
}
