//
//  SmoothingConfiguration.swift
//  FaceFilterCore
//

import Foundation

/// Cấu hình làm mượt và cách xử lý khi mất mặt.
public struct SmoothingConfiguration: Sendable, Equatable {

    public enum Mode: Sendable, Equatable {
        case oneEuro(minCutoff: Double, beta: Double, derivativeCutoff: Double)
        case none
    }

    public var mode: Mode

    /// Giữ mặt thêm bao lâu khi tracker mất mặt, trước khi fade-out (giây).
    /// Streaming dùng 0.3s.
    public var lostFaceGracePeriod: TimeInterval

    /// Thời gian fade-in/fade-out (giây). 0 = hiện/biến mất ngay.
    public var fadeDuration: TimeInterval

    public init(mode: Mode,
                lostFaceGracePeriod: TimeInterval = 0.3,
                fadeDuration: TimeInterval = 0.15) {
        self.mode = mode
        self.lostFaceGracePeriod = max(lostFaceGracePeriod, 0)
        self.fadeDuration = max(fadeDuration, 0)
    }

    /// Giá trị khởi đầu; sẽ chỉnh trong Example app.
    public static let `default` = SmoothingConfiguration(
        mode: .oneEuro(minCutoff: 1.0, beta: 0.02, derivativeCutoff: 1.0)
    )

    public static func oneEuro(minCutoff: Double,
                               beta: Double,
                               derivativeCutoff: Double) -> SmoothingConfiguration {
        SmoothingConfiguration(mode: .oneEuro(minCutoff: minCutoff,
                                              beta: beta,
                                              derivativeCutoff: derivativeCutoff))
    }

    /// Không làm mượt, không giữ mặt khi mất.
    public static let none = SmoothingConfiguration(mode: .none,
                                                    lostFaceGracePeriod: 0,
                                                    fadeDuration: 0)

    /// Tạo `OneEuroFilter` theo mode hiện tại.
    func makeFilter() -> OneEuroFilter? {
        switch mode {
        case let .oneEuro(minCutoff, beta, derivativeCutoff):
            return OneEuroFilter(minCutoff: minCutoff, beta: beta, derivativeCutoff: derivativeCutoff)
        case .none:
            return nil
        }
    }
}
