//
//  FilterTransform.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation
import simd

/// Cách tính kích thước layer từ khuôn mặt.
public struct FilterSize: Sendable, Equatable, Codable {

    public enum Basis: String, Sendable, Hashable, Codable {
        /// Nhân với khoảng cách hai mắt.
        case eyeDistance
        /// Nhân với chiều rộng hộp bao khuôn mặt.
        case faceWidth
        /// Số pixel cố định.
        case points
    }

    public let basis: Basis
    public let value: CGFloat

    public init(basis: Basis, value: CGFloat) {
        self.basis = basis
        self.value = max(value, 0)
    }

    public static func eyeDistance(_ multiplier: CGFloat) -> FilterSize {
        FilterSize(basis: .eyeDistance, value: multiplier)
    }

    public static func faceWidth(_ multiplier: CGFloat) -> FilterSize {
        FilterSize(basis: .faceWidth, value: multiplier)
    }

    public static func points(_ value: CGFloat) -> FilterSize {
        FilterSize(basis: .points, value: value)
    }

    /// Kích thước (pixel) cho một khuôn mặt cụ thể. Luôn > 0.
    ///
    /// `.eyeDistance` dùng `faceScale`: có khối đầu thì không co khi quay đầu.
    public func resolved(for face: FaceObservation) -> CGFloat {
        resolved(for: face, unit: face.faceScale)
    }

    /// Như trên nhưng đơn vị (pixel cho 1 IPD) do caller đưa vào, ví dụ tính
    /// tại độ sâu của anchor trên khối đầu.
    public func resolved(for face: FaceObservation, unit: CGFloat) -> CGFloat {
        let raw: CGFloat
        switch basis {
        case .eyeDistance:
            raw = unit * value
        case .faceWidth:
            raw = face.faceSize.width * value
        case .points:
            raw = value
        }
        return max(raw, 0.5)
    }

    // MARK: - Codable

    public init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(),
           let number = try? single.decode(CGFloat.self) {
            self.init(basis: .eyeDistance, value: number)
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let number = try container.decodeIfPresent(CGFloat.self, forKey: .eyeDistance) {
            self.init(basis: .eyeDistance, value: number)
        } else if let number = try container.decodeIfPresent(CGFloat.self, forKey: .faceWidth) {
            self.init(basis: .faceWidth, value: number)
        } else if let number = try container.decodeIfPresent(CGFloat.self, forKey: .points) {
            self.init(basis: .points, value: number)
        } else {
            throw DecodingError.dataCorruptedError(
                forKey: .eyeDistance,
                in: container,
                debugDescription: "FilterSize cần number hoặc {eyeDistance|faceWidth|points: number}"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        switch basis {
        case .eyeDistance:
            var single = encoder.singleValueContainer()
            try single.encode(value)
        case .faceWidth:
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(value, forKey: .faceWidth)
        case .points:
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(value, forKey: .points)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case eyeDistance, faceWidth, points
    }
}

/// Layer có xoay theo roll của mặt hay không.
public struct FilterRotation: Sendable, Equatable, Codable, RawRepresentable,
                              ExpressibleByStringLiteral {

    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.init(rawValue: value)
    }

    public static let followRoll = FilterRotation(rawValue: "followRoll")
    public static let none = FilterRotation(rawValue: "none")

    public var followsRoll: Bool { self == .followRoll }

    public init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Điểm neo trên ảnh của layer (0...1, gốc trên-trái).
public struct UnitPoint2D: Sendable, Hashable, Codable {

    public var x: CGFloat
    public var y: CGFloat

    public init(x: CGFloat, y: CGFloat) {
        self.x = x
        self.y = y
    }

    public static let center = UnitPoint2D(x: 0.5, y: 0.5)
    public static let top = UnitPoint2D(x: 0.5, y: 0)
    public static let bottom = UnitPoint2D(x: 0.5, y: 1)
    public static let leading = UnitPoint2D(x: 0, y: 0.5)
    public static let trailing = UnitPoint2D(x: 1, y: 0.5)
    public static let topLeading = UnitPoint2D(x: 0, y: 0)
    public static let topTrailing = UnitPoint2D(x: 1, y: 0)
    public static let bottomLeading = UnitPoint2D(x: 0, y: 1)
    public static let bottomTrailing = UnitPoint2D(x: 1, y: 1)

    /// Các tên dùng được trong JSON, ví dụ `"pivot": "bottom"`.
    static let namedPoints: [(String, UnitPoint2D)] = [
        ("center", .center),
        ("top", .top),
        ("bottom", .bottom),
        ("leading", .leading),
        ("trailing", .trailing),
        ("topLeading", .topLeading),
        ("topTrailing", .topTrailing),
        ("bottomLeading", .bottomLeading),
        ("bottomTrailing", .bottomTrailing),
    ]

    public init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(),
           let name = try? single.decode(String.self) {
            guard let match = UnitPoint2D.namedPoints.first(where: { $0.0 == name }) else {
                throw DecodingError.dataCorruptedError(
                    in: single,
                    debugDescription: "UnitPoint2D không biết tên '\(name)'"
                )
            }
            self = match.1
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(x: try container.decode(CGFloat.self, forKey: .x),
                  y: try container.decode(CGFloat.self, forKey: .y))
    }

    public func encode(to encoder: Encoder) throws {
        if let match = UnitPoint2D.namedPoints.first(where: { $0.1 == self }) {
            var single = encoder.singleValueContainer()
            try single.encode(match.0)
        } else {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(x, forKey: .x)
            try container.encode(y, forKey: .y)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case x, y
    }
}

/// Vị trí của một layer 2D trong frame pixel space.
public struct FilterTransform: Sendable, Equatable {

    public var center: CGPoint
    public var size: CGSize
    /// Radian, dương = xoay theo chiều kim đồng hồ trên ảnh.
    public var rotation: Double
    /// < 1 khi bật yaw perspective (co ngang theo yaw).
    public var horizontalScale: CGFloat
    /// Lật ngang ảnh quanh tâm (dùng cho sticker đối xứng như má hồng).
    public var mirrored: Bool
    /// Perspective: vị trí 4 góc ảnh (trên-trái, trên-phải, dưới-phải,
    /// dưới-trái của ảnh gốc) trong frame pixel space. Có giá trị thì renderer
    /// dùng 4 góc này thay cho center/size/rotation (đã tính sẵn mirror).
    public var corners: [CGPoint]?

    public init(center: CGPoint,
                size: CGSize,
                rotation: Double = 0,
                horizontalScale: CGFloat = 1,
                mirrored: Bool = false,
                corners: [CGPoint]? = nil) {
        self.center = center
        self.size = size
        self.rotation = rotation
        self.horizontalScale = horizontalScale
        self.mirrored = mirrored
        self.corners = corners?.count == 4 ? corners : nil
    }

    /// Hộp bao trục song song của layer (dùng cho debug overlay và test).
    public var boundingBox: CGRect {
        if let corners {
            let xs = corners.map(\.x), ys = corners.map(\.y)
            let minX = xs.min() ?? center.x, maxX = xs.max() ?? center.x
            let minY = ys.min() ?? center.y, maxY = ys.max() ?? center.y
            return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        }
        let halfWidth: CGFloat = size.width * horizontalScale / 2
        let halfHeight: CGFloat = size.height / 2
        let c: CGFloat = CGFloat(cos(rotation))
        let s: CGFloat = CGFloat(sin(rotation))
        let corners: [CGPoint] = [
            CGPoint(x: -halfWidth, y: -halfHeight),
            CGPoint(x: halfWidth, y: -halfHeight),
            CGPoint(x: halfWidth, y: halfHeight),
            CGPoint(x: -halfWidth, y: halfHeight),
        ]

        var minX = center.x
        var maxX = center.x
        var minY = center.y
        var maxY = center.y
        for corner in corners {
            let x = center.x + corner.x * c - corner.y * s
            let y = center.y + corner.x * s + corner.y * c
            minX = min(minX, x)
            maxX = max(maxX, x)
            minY = min(minY, y)
            maxY = max(maxY, y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

/// Vị trí 3D của model.
///
/// Gốc là điểm anchor chiếu trong frame pixel space; renderer 3D dựng camera
/// perspective khớp frame để model nằm đúng chỗ.
public struct FilterTransform3D: Sendable, Equatable {

    public var anchorPoint: CGPoint
    /// Độ sâu (mét): từ khối đầu đã khớp, hoặc ước lượng từ khoảng cách hai mắt.
    public var depth: Float
    /// Roll · yaw · pitch.
    public var orientation: simd_quatf
    /// Tỉ lệ model (model chuẩn hoá: hai mắt cách nhau 1 đơn vị).
    public var scale: Float
    /// Khối đầu đã khớp (cho head occluder đúng kích thước đầu thật).
    public var head: HeadPose?

    public init(anchorPoint: CGPoint,
                depth: Float,
                orientation: simd_quatf = simd_quatf(angle: 0, axis: [0, 0, 1]),
                scale: Float = 1,
                head: HeadPose? = nil) {
        self.anchorPoint = anchorPoint
        self.depth = depth
        self.orientation = orientation
        self.scale = scale
        self.head = head
    }
}
