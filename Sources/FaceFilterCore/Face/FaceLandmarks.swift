//
//  FaceLandmarks.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation

/// Landmark của một khuôn mặt.
///
/// Mọi tọa độ ở **frame pixel space**: gốc trên-trái, y xuống, đơn vị pixel của
/// `VideoFrame`.
public struct FaceLandmarks: Sendable, Equatable {

    /// Các điểm có tên.
    public private(set) var points: [FaceLandmark: CGPoint]

    /// Các vùng nhiều điểm (viền mắt, viền môi…), key là tên vùng.
    public private(set) var regions: [FaceLandmark: [CGPoint]]

    public init(points: [FaceLandmark: CGPoint] = [:],
                regions: [FaceLandmark: [CGPoint]] = [:]) {
        self.points = points
        self.regions = regions
    }

    public static let empty = FaceLandmarks()

    public subscript(_ landmark: FaceLandmark) -> CGPoint? {
        points[landmark]
    }

    /// Toàn bộ điểm của một vùng. Trả mảng rỗng nếu không có.
    public func region(_ landmark: FaceLandmark) -> [CGPoint] {
        regions[landmark] ?? []
    }

    public var isEmpty: Bool {
        points.isEmpty && regions.isEmpty
    }

    public mutating func setPoint(_ point: CGPoint, for landmark: FaceLandmark) {
        points[landmark] = point
    }

    public mutating func setRegion(_ region: [CGPoint], for landmark: FaceLandmark) {
        regions[landmark] = region
    }

    /// Bản sao có thêm/sửa một điểm.
    public func withPoint(_ point: CGPoint, for landmark: FaceLandmark) -> FaceLandmarks {
        var copy = self
        copy.points[landmark] = point
        return copy
    }

    /// Bản sao có thêm/sửa một vùng.
    public func withRegion(_ region: [CGPoint], for landmark: FaceLandmark) -> FaceLandmarks {
        var copy = self
        copy.regions[landmark] = region
        return copy
    }
}
