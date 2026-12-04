//
//  FaceID.swift
//  FaceFilterCore
//

import Foundation

/// ID ổn định của một khuôn mặt qua nhiều frame (do `FaceTrackMatcher` gán).
public struct FaceID: Hashable, Sendable, Codable, RawRepresentable, CustomStringConvertible {

    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    /// Cách viết ngắn: `FaceID(1)`.
    public init(_ rawValue: Int) {
        self.init(rawValue: rawValue)
    }

    public var description: String { "face#\(rawValue)" }

    public init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(Int.self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
