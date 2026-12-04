//
//  BuiltInFilters.swift
//  FaceFilterBuiltIns
//

import Foundation
import FaceFilterCore

public extension FaceFilterID {
    static let glasses = FaceFilterID("builtin.glasses")
    static let mustache = FaceFilterID("builtin.mustache")
}

/// Filter 2D có sẵn: kính và râu.
public enum BuiltInFilters {

    /// Filter mới mỗi lần gọi (registry giữ instance riêng).
    public static var all: [any FaceFilter] {
        [GlassesFilter(), MustacheFilter()]
    }

    /// Đăng ký kính + râu. Gọi nhiều lần không ném lỗi trùng ID.
    public static func register(in registry: FilterRegistry) throws {
        for filter in all where !registry.contains(filter.id) {
            try registry.register(filter)
        }
    }
}

public extension FilterRegistry {
    /// Đăng ký các filter built-in nếu chưa có.
    func registerBuiltIns() throws {
        try BuiltInFilters.register(in: self)
    }
}

/// Đăng ký kính + râu vào registry. Gọi nhiều lần không ném lỗi trùng ID.
public func registerBuiltIns(in registry: FilterRegistry) throws {
    try BuiltInFilters.register(in: registry)
}
