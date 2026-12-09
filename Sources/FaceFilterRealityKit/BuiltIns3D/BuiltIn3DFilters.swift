//
//  BuiltIn3DFilters.swift
//  FaceFilterRealityKit
//

#if os(iOS)
import Foundation
import FaceFilterCore

/// Đăng ký kính/râu 3D. Chỉ dùng được trên iOS 18+.
@available(iOS 18, *)
public enum BuiltIn3DFilters {

    public static var all: [any FaceFilter] {
        [Glasses3DFilter(), Mustache3DFilter()]
    }

    public static func register(in registry: FilterRegistry) throws {
        for filter in all where !registry.contains(filter.id) {
            try registry.register(filter)
        }
    }
}

@available(iOS 18, *)
public extension FilterRegistry {
    func registerBuiltIns3D() throws {
        try BuiltIn3DFilters.register(in: self)
    }
}
#endif
