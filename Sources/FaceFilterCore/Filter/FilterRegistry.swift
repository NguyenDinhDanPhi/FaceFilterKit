//
//  FilterRegistry.swift
//  FaceFilterCore
//

import Foundation

/// Một thay đổi của registry, phát qua `FilterRegistry.changes`.
public struct FilterRegistryChange: Sendable, Equatable {

    public struct Kind: Hashable, Sendable, RawRepresentable {

        public let rawValue: String

        public init(rawValue: String) {
            self.rawValue = rawValue
        }

        public static let registered = Kind(rawValue: "registered")
        public static let unregistered = Kind(rawValue: "unregistered")
        public static let activated = Kind(rawValue: "activated")
        public static let deactivated = Kind(rawValue: "deactivated")
        public static let reordered = Kind(rawValue: "reordered")
    }

    public let kind: Kind
    /// Filter liên quan; `nil` với `.reordered`.
    public let filterID: FaceFilterID?
    /// Danh sách filter đang bật sau thay đổi.
    public let activeFilterIDs: [FaceFilterID]

    public init(kind: Kind, filterID: FaceFilterID?, activeFilterIDs: [FaceFilterID]) {
        self.kind = kind
        self.filterID = filterID
        self.activeFilterIDs = activeFilterIDs
    }
}

/// Snapshot bất biến của các filter đang bật, theo thứ tự vẽ.
public struct FilterRegistrySnapshot: Sendable {

    public let filters: [any FaceFilter]
    public let activeFilterIDs: [FaceFilterID]

    public var isEmpty: Bool { filters.isEmpty }

    public init(filters: [any FaceFilter], activeFilterIDs: [FaceFilterID]) {
        self.filters = filters
        self.activeFilterIDs = activeFilterIDs
    }
}

/// Danh sách filter đã đăng ký và filter đang bật.
///
/// **Không phải singleton**: session tạo một instance, hoặc caller truyền vào để
/// dùng chung. Thread-safe; pipeline đọc một snapshot bất biến mỗi frame và
/// không giữ lock trong lúc render.
public final class FilterRegistry: @unchecked Sendable {

    private struct State {
        var filters: [FaceFilterID: any FaceFilter] = [:]
        var order: [FaceFilterID] = []
        var active: [FaceFilterID] = []
        var continuations: [UUID: AsyncStream<FilterRegistryChange>.Continuation] = [:]
    }

    private let state = LockedState(State())

    public init() {}

    // MARK: - Đăng ký

    /// Đăng ký filter. Ném `.duplicateFilterID` nếu id đã tồn tại.
    public func register(_ filter: any FaceFilter) throws {
        let change: FilterRegistryChange = try state.withLock { state in
            guard state.filters[filter.id] == nil else {
                throw FaceFilterError(.duplicateFilterID,
                                      "Filter '\(filter.id.rawValue)' đã được đăng ký")
            }
            state.filters[filter.id] = filter
            state.order.append(filter.id)
            return FilterRegistryChange(kind: .registered,
                                        filterID: filter.id,
                                        activeFilterIDs: state.active)
        }
        publish(change)
    }

    /// Bỏ filter khỏi registry và khỏi danh sách đang bật.
    public func unregister(_ id: FaceFilterID) {
        let change: FilterRegistryChange? = state.withLock { state in
            guard state.filters.removeValue(forKey: id) != nil else { return nil }
            state.order.removeAll { $0 == id }
            state.active.removeAll { $0 == id }
            return FilterRegistryChange(kind: .unregistered,
                                        filterID: id,
                                        activeFilterIDs: state.active)
        }
        if let change { publish(change) }
    }

    public func filter(for id: FaceFilterID) -> (any FaceFilter)? {
        state.withLock { $0.filters[id] }
    }

    /// Theo thứ tự đăng ký.
    public var registeredFilters: [any FaceFilter] {
        state.withLock { state in
            state.order.compactMap { state.filters[$0] }
        }
    }

    public func contains(_ id: FaceFilterID) -> Bool {
        state.withLock { $0.filters[id] != nil }
    }

    // MARK: - Bật / tắt

    /// Thứ tự trong mảng = thứ tự vẽ (sau cùng nằm trên cùng).
    public var activeFilterIDs: [FaceFilterID] {
        state.withLock { $0.active }
    }

    public func isActive(_ id: FaceFilterID) -> Bool {
        state.withLock { $0.active.contains(id) }
    }

    public func activate(_ id: FaceFilterID) {
        let change: FilterRegistryChange? = state.withLock { state in
            guard state.filters[id] != nil, !state.active.contains(id) else { return nil }
            state.active.append(id)
            return FilterRegistryChange(kind: .activated,
                                        filterID: id,
                                        activeFilterIDs: state.active)
        }
        if let change { publish(change) }
    }

    public func deactivate(_ id: FaceFilterID) {
        let change: FilterRegistryChange? = state.withLock { state in
            guard state.active.contains(id) else { return nil }
            state.active.removeAll { $0 == id }
            return FilterRegistryChange(kind: .deactivated,
                                        filterID: id,
                                        activeFilterIDs: state.active)
        }
        if let change { publish(change) }
    }

    public func toggle(_ id: FaceFilterID) {
        if isActive(id) {
            deactivate(id)
        } else {
            activate(id)
        }
    }

    /// Đặt danh sách đang bật. ID chưa đăng ký bị bỏ; thứ tự được giữ nguyên.
    public func setActive(_ ids: [FaceFilterID]) {
        let change: FilterRegistryChange? = state.withLock { state in
            var newActive: [FaceFilterID] = []
            for id in ids where state.filters[id] != nil && !newActive.contains(id) {
                newActive.append(id)
            }
            guard newActive != state.active else { return nil }
            state.active = newActive
            return FilterRegistryChange(kind: .reordered,
                                        filterID: nil,
                                        activeFilterIDs: state.active)
        }
        if let change { publish(change) }
    }

    // MARK: - Pipeline

    /// Ảnh chụp các filter đang bật (đúng thứ tự vẽ). Pipeline gọi một lần mỗi frame.
    public func snapshot() -> FilterRegistrySnapshot {
        state.withLock { state in
            let filters = state.active.compactMap { state.filters[$0] }
            return FilterRegistrySnapshot(filters: filters, activeFilterIDs: state.active)
        }
    }

    // MARK: - Thay đổi cho UI

    /// Stream thay đổi. Mỗi subscriber nhận thay đổi từ lúc đăng ký; bộ đệm giữ
    /// 16 thay đổi mới nhất.
    public var changes: AsyncStream<FilterRegistryChange> {
        let id = UUID()
        var continuation: AsyncStream<FilterRegistryChange>.Continuation!
        let stream = AsyncStream<FilterRegistryChange>(bufferingPolicy: .bufferingNewest(16)) {
            continuation = $0
        }
        state.withLock { $0.continuations[id] = continuation }
        continuation.onTermination = { [weak self] _ in
            self?.removeContinuation(id)
        }
        return stream
    }

    private func removeContinuation(_ id: UUID) {
        state.withLock { $0.continuations.removeValue(forKey: id) }
    }

    private func publish(_ change: FilterRegistryChange) {
        let continuations = state.withLock { Array($0.continuations.values) }
        for continuation in continuations {
            continuation.yield(change)
        }
    }
}
