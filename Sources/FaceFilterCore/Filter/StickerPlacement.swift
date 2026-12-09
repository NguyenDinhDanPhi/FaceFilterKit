//
//  StickerPlacement.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation
import simd

/// Điểm neo của sticker. Có thể là một điểm, hoặc cặp điểm đối xứng (má).
public struct StickerAnchor: Sendable, Hashable, Codable {

    public let id: String

    private let resolver: @Sendable (FaceObservation) -> [CGPoint]
    private let headResolver: (@Sendable (HeadModel) -> [SIMD3<Float>])?

    public init(id: String, resolve: @escaping @Sendable (FaceObservation) -> [CGPoint]) {
        self.id = id
        self.resolver = resolve
        self.headResolver = nil
    }

    /// Anchor có điểm 3D trên khối đầu (IPD) và cách tính 2D khi không có
    /// khối đầu. Hai mảng phải cùng số điểm, cùng thứ tự.
    public init(id: String,
                head locals: @escaping @Sendable (HeadModel) -> [SIMD3<Float>],
                resolve: @escaping @Sendable (FaceObservation) -> [CGPoint]) {
        self.id = id
        self.resolver = resolve
        self.headResolver = locals
    }

    /// Anchor từ một `FaceAnchor` (giữ cả điểm 3D nếu có).
    public init(_ anchor: FaceAnchor) {
        self.id = anchor.id
        self.resolver = { face in [anchor.point(on: face)].compactMap { $0 } }
        if anchor.local(in: .standard) != nil {
            self.headResolver = { model in [anchor.local(in: model)].compactMap { $0 } }
        } else {
            self.headResolver = nil
        }
    }

    /// Các điểm cần vẽ (thường 1, riêng `.cheeks` là 2).
    public func points(on face: FaceObservation) -> [CGPoint] {
        if let head = face.head, let locals = headResolver?(head.model), !locals.isEmpty {
            return locals.map { head.project($0) }
        }
        return resolver(face)
    }

    /// Điểm 3D trên khối đầu (IPD). `nil` với anchor chỉ có 2D.
    public func locals(in model: HeadModel) -> [SIMD3<Float>]? {
        headResolver?(model)
    }

    /// Điểm đầu tiên (tiện cho anchor một điểm).
    public func point(on face: FaceObservation) -> CGPoint? {
        resolver(face).first
    }

    // MARK: - Anchor dựng sẵn

    public static let eyesCenter = StickerAnchor(FaceAnchor.eyesCenter)
    public static let forehead = StickerAnchor(FaceAnchor.forehead)
    public static let noseTip = StickerAnchor(FaceAnchor.noseTip)
    public static let upperLip = StickerAnchor(FaceAnchor.upperLip)
    public static let mouthCenter = StickerAnchor(FaceAnchor.mouthCenter)
    public static let chin = StickerAnchor(FaceAnchor.chin)
    /// Đỉnh đầu: mũ, tai thỏ, vương miện.
    public static let headTop = StickerAnchor(FaceAnchor.headTop)
    /// Tai bên trái ảnh.
    public static let leftEar = StickerAnchor(FaceAnchor.leftEar)
    /// Tai bên phải ảnh.
    public static let rightEar = StickerAnchor(FaceAnchor.rightEar)

    /// Một điểm: má trái (theo hướng ảnh).
    public static let leftCheek = StickerAnchor(id: "leftCheek",
                                                head: { [$0.position(.leftCheek)] },
                                                resolve: { Array(cheekPoints(on: $0).prefix(1)) })

    /// Một điểm: má phải (theo hướng ảnh).
    public static let rightCheek = StickerAnchor(id: "rightCheek",
                                                 head: { [$0.position(.rightCheek)] },
                                                 resolve: { Array(cheekPoints(on: $0).suffix(1)) })

    /// Cặp điểm đối xứng: má trái + má phải.
    public static let cheeks = StickerAnchor(id: "cheeks",
                                             head: { [$0.position(.leftCheek), $0.position(.rightCheek)] },
                                             resolve: { cheekPoints(on: $0) })

    /// Anchor tại một landmark có tên.
    public static func landmark(_ landmark: FaceLandmark) -> StickerAnchor {
        StickerAnchor(id: "landmark.\(landmark.rawValue)") { face in
            [face.landmarks[landmark]].compactMap { $0 }
        }
    }

    /// Anchor tự định nghĩa trong code.
    public static func custom(id: String,
                              _ resolve: @escaping @Sendable (FaceObservation) -> CGPoint) -> StickerAnchor {
        StickerAnchor(id: "custom.\(id)") { face in [resolve(face)] }
    }

    // MARK: - Má

    private static func cheekPoints(on face: FaceObservation) -> [CGPoint] {
        let eyeDistance = face.faceScale
        let roll = face.pose.roll
        let center = face.eyeMidpoint

        let leftEye = face.landmarks[.leftEye]
            ?? FaceGeometry.point(from: center, dx: -0.5, dy: 0, roll: roll, eyeDistance: eyeDistance)
        let mouthLeft = face.landmarks[.mouthLeft]
            ?? FaceGeometry.point(from: center, dx: -0.55, dy: -1.5, roll: roll, eyeDistance: eyeDistance)
        let leftCheek = FaceGeometry.midpoint(leftEye, mouthLeft)
        let rightCheek = FaceGeometry.mirrored(leftCheek, acrossFaceAxisAt: center, roll: roll)
        return [leftCheek, rightCheek]
    }

    // MARK: - Codable

    public static func == (lhs: StickerAnchor, rhs: StickerAnchor) -> Bool {
        lhs.id == rhs.id
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    private enum CodingKeys: String, CodingKey {
        case landmark
        case custom
    }

    private static let namedAnchors: [(String, StickerAnchor)] = [
        ("eyesCenter", .eyesCenter),
        ("forehead", .forehead),
        ("noseTip", .noseTip),
        ("upperLip", .upperLip),
        ("mouthCenter", .mouthCenter),
        ("chin", .chin),
        ("headTop", .headTop),
        ("leftEar", .leftEar),
        ("rightEar", .rightEar),
        ("leftCheek", .leftCheek),
        ("rightCheek", .rightCheek),
        ("cheeks", .cheeks),
    ]

    public init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(),
           let name = try? single.decode(String.self) {
            guard let match = StickerAnchor.namedAnchors.first(where: { $0.0 == name }) else {
                throw DecodingError.dataCorruptedError(
                    in: single,
                    debugDescription: "StickerAnchor không biết tên '\(name)'"
                )
            }
            self = match.1
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let raw = try container.decodeIfPresent(String.self, forKey: .landmark) {
            self = .landmark(FaceLandmark(rawValue: raw))
            return
        }
        throw DecodingError.dataCorrupted(
            DecodingError.Context(codingPath: decoder.codingPath,
                                  debugDescription: "StickerAnchor cần string hoặc {\"landmark\": \"…\"}")
        )
    }

    public func encode(to encoder: Encoder) throws {
        if let match = StickerAnchor.namedAnchors.first(where: { $0.1.id == id }) {
            var single = encoder.singleValueContainer()
            try single.encode(match.0)
            return
        }
        if id.hasPrefix("landmark.") {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(String(id.dropFirst("landmark.".count)), forKey: .landmark)
            return
        }
        var single = encoder.singleValueContainer()
        try single.encode(id)
    }
}

/// Sticker đặt ở đâu trên mặt.
///
/// Caller chọn một trong 3 mức:
/// 1. Preset có sẵn: `.aboveHead`
/// 2. Preset rồi chỉnh vài thông số: `.aboveHead.width(3.5).offset(dy: 1.3)`
/// 3. Tự khai báo toàn bộ: `.custom(anchor:width:offset:…)`
public struct StickerPlacement: Sendable, Equatable, Codable {

    public var anchor: StickerAnchor

    /// Kích thước (mặc định theo khoảng cách hai mắt).
    public var width: FilterSize

    /// Đơn vị = khoảng cách hai mắt, trục xoay theo roll; dx dương = phải,
    /// **dy dương = lên**.
    public var offset: CGVector

    /// Điểm nào của ảnh đặt vào anchor (0...1, gốc trên-trái).
    public var pivot: UnitPoint2D

    public var rotation: FilterRotation

    /// Co ngang theo yaw.
    public var yawPerspective: Bool

    /// Với `.cheeks`: có lật ngang sticker thứ hai không.
    public var mirrorsSecond: Bool

    public init(anchor: StickerAnchor,
                width: FilterSize = .eyeDistance(1),
                offset: CGVector = .zero,
                pivot: UnitPoint2D = .center,
                rotation: FilterRotation = .followRoll,
                yawPerspective: Bool = false,
                mirrorsSecond: Bool = true) {
        self.anchor = anchor
        self.width = width
        self.offset = offset
        self.pivot = pivot
        self.rotation = rotation
        self.yawPerspective = yawPerspective
        self.mirrorsSecond = mirrorsSecond
    }

    // MARK: - Preset

    /// Trên đỉnh đầu: đáy ảnh đặt ở đỉnh đầu, lùi về sau trán đúng như đầu thật.
    public static let aboveHead = StickerPlacement(anchor: .headTop,
                                                   width: .eyeDistance(3.0),
                                                   pivot: .bottom)

    // Preset dán lên mặt (kính, ria, mũi, má, cằm) nằm trên mặt phẳng của đầu:
    // quay nghiêng thì co theo phối cảnh. Mũ (`aboveHead`) vẫn quay
    // thẳng về camera vì ảnh mũ vẽ từ chính diện.
    public static let eyes = StickerPlacement(anchor: .eyesCenter,
                                              width: .eyeDistance(2.2),
                                              yawPerspective: true)

    public static let upperLip = StickerPlacement(anchor: .upperLip,
                                                  width: .eyeDistance(1.4),
                                                  pivot: .top,
                                                  yawPerspective: true)

    public static let nose = StickerPlacement(anchor: .noseTip,
                                              width: .eyeDistance(0.6),
                                              yawPerspective: true)

    public static let cheeks = StickerPlacement(anchor: .cheeks,
                                                width: .eyeDistance(0.8),
                                                yawPerspective: true,
                                                mirrorsSecond: true)

    public static let chin = StickerPlacement(anchor: .chin,
                                              width: .eyeDistance(1.5),
                                              pivot: .top,
                                              yawPerspective: true)

    /// Toàn bộ preset, dùng cho decode JSON và UI.
    public static let allPresets: [StickerPlacement] = [
        .aboveHead, .eyes, .upperLip, .nose, .cheeks, .chin,
    ]

    private static let presetNames: [(String, StickerPlacement)] = [
        ("aboveHead", .aboveHead),
        ("eyes", .eyes),
        ("upperLip", .upperLip),
        ("nose", .nose),
        ("cheeks", .cheeks),
        ("chin", .chin),
    ]

    static func preset(named name: String) -> StickerPlacement? {
        presetNames.first(where: { $0.0 == name })?.1
    }

    static func name(of placement: StickerPlacement) -> String? {
        presetNames.first(where: { $0.1 == placement })?.0
    }

    // MARK: - Chỉnh từng thông số

    /// Đặt width theo bội số khoảng cách hai mắt.
    public func width(_ multiplier: CGFloat) -> StickerPlacement {
        width(.eyeDistance(multiplier))
    }

    public func width(_ size: FilterSize) -> StickerPlacement {
        var copy = self
        copy.width = size
        return copy
    }

    /// Thay offset (không cộng dồn). `dy` dương = lên.
    public func offset(dx: CGFloat = 0, dy: CGFloat = 0) -> StickerPlacement {
        var copy = self
        copy.offset = CGVector(dx: dx, dy: dy)
        return copy
    }

    public func pivot(_ point: UnitPoint2D) -> StickerPlacement {
        var copy = self
        copy.pivot = point
        return copy
    }

    public func rotation(_ rotation: FilterRotation) -> StickerPlacement {
        var copy = self
        copy.rotation = rotation
        return copy
    }

    public func yawPerspective(_ enabled: Bool) -> StickerPlacement {
        var copy = self
        copy.yawPerspective = enabled
        return copy
    }

    public func mirrorsSecond(_ enabled: Bool) -> StickerPlacement {
        var copy = self
        copy.mirrorsSecond = enabled
        return copy
    }

    // MARK: - Codable

    private struct OffsetDTO: Codable {
        var dx: CGFloat
        var dy: CGFloat

        init(dx: CGFloat, dy: CGFloat) {
            self.dx = dx
            self.dy = dy
        }

        private enum CodingKeys: String, CodingKey {
            case dx, dy
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.dx = try container.decodeIfPresent(CGFloat.self, forKey: .dx) ?? 0
            self.dy = try container.decodeIfPresent(CGFloat.self, forKey: .dy) ?? 0
        }
    }

    private enum CodingKeys: String, CodingKey {
        case preset, anchor, width, offset, pivot, rotation, yawPerspective, mirrorsSecond
    }

    public init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(),
           let name = try? single.decode(String.self) {
            guard let preset = StickerPlacement.preset(named: name) else {
                throw DecodingError.dataCorruptedError(
                    in: single,
                    debugDescription: "StickerPlacement không biết preset '\(name)'"
                )
            }
            self = preset
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        var placement: StickerPlacement
        if let presetName = try container.decodeIfPresent(String.self, forKey: .preset) {
            guard let preset = StickerPlacement.preset(named: presetName) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .preset,
                    in: container,
                    debugDescription: "StickerPlacement không biết preset '\(presetName)'"
                )
            }
            placement = preset
        } else {
            placement = StickerPlacement(anchor: .eyesCenter)
        }

        if let anchor = try container.decodeIfPresent(StickerAnchor.self, forKey: .anchor) {
            placement.anchor = anchor
        }
        if let width = try container.decodeIfPresent(FilterSize.self, forKey: .width) {
            placement.width = width
        }
        if let offset = try container.decodeIfPresent(OffsetDTO.self, forKey: .offset) {
            placement.offset = CGVector(dx: offset.dx, dy: offset.dy)
        }
        if let pivot = try container.decodeIfPresent(UnitPoint2D.self, forKey: .pivot) {
            placement.pivot = pivot
        }
        if let rotation = try container.decodeIfPresent(FilterRotation.self, forKey: .rotation) {
            placement.rotation = rotation
        }
        if let yawPerspective = try container.decodeIfPresent(Bool.self, forKey: .yawPerspective) {
            placement.yawPerspective = yawPerspective
        }
        if let mirrorsSecond = try container.decodeIfPresent(Bool.self, forKey: .mirrorsSecond) {
            placement.mirrorsSecond = mirrorsSecond
        }
        self = placement
    }

    public func encode(to encoder: Encoder) throws {
        if let name = StickerPlacement.name(of: self) {
            var single = encoder.singleValueContainer()
            try single.encode(name)
            return
        }
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(anchor, forKey: .anchor)
        try container.encode(width, forKey: .width)
        try container.encode(OffsetDTO(dx: offset.dx, dy: offset.dy), forKey: .offset)
        try container.encode(pivot, forKey: .pivot)
        try container.encode(rotation, forKey: .rotation)
        try container.encode(yawPerspective, forKey: .yawPerspective)
        try container.encode(mirrorsSecond, forKey: .mirrorsSecond)
    }
}
