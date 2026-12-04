//
//  FacePose.swift
//  FaceFilterCore
//

import Foundation

/// Hướng đầu, đơn vị radian.
///
/// Quy ước (sẽ chốt bằng fixture test):
/// - `roll` dương = mặt xoay theo chiều kim đồng hồ trên ảnh.
/// - `yaw` dương = mặt quay sang phải ảnh.
/// - `pitch` dương = mặt ngẩng lên.
public struct FacePose: Sendable, Equatable, Codable {

    public var roll: Double
    public var yaw: Double
    public var pitch: Double

    public init(roll: Double = 0, yaw: Double = 0, pitch: Double = 0) {
        self.roll = roll
        self.yaw = yaw
        self.pitch = pitch
    }

    public static let zero = FacePose()
}
