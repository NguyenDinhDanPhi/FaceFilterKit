//
//  LockedState.swift
//  FaceFilterCore
//

import Foundation

/// Bọc một giá trị mutable bằng `NSLock`.
///
/// Dùng `NSLock` vì `Mutex` cần iOS 18 và `OSAllocatedUnfairLock` cần iOS 16,
/// trong khi package hỗ trợ iOS 15. `package` để các module trong package dùng
/// chung mà caller không thấy.
///
/// - Important: Không gọi lại `withLock` bên trong `body` (lock không recursive).
package final class LockedState<Value>: @unchecked Sendable {

    private let lock = NSLock()
    private var value: Value

    package init(_ value: Value) {
        self.value = value
    }

    @discardableResult
    package func withLock<R>(_ body: (inout Value) throws -> R) rethrows -> R {
        lock.lock()
        defer { lock.unlock() }
        return try body(&value)
    }

    /// Bản sao của giá trị hiện tại (snapshot).
    package var currentValue: Value {
        withLock { $0 }
    }
}
