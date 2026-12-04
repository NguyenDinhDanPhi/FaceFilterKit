//
//  FaceFilter.swift
//  FaceFilterCore
//

import Foundation

/// Filter gắn lên mặt. Caller conform protocol này để tạo filter mới.
///
/// Filter **không tự vẽ**: chỉ mô tả cần vẽ gì (`FilterLayer`), renderer vẽ.
/// Nhờ vậy cùng một filter chạy được với renderer 2D và 3D.
///
/// Quy tắc tiến hoá API: chỉ thêm requirement mới **kèm implementation mặc định**
/// trong extension, để không làm vỡ filter của caller.
public protocol FaceFilter: Sendable {

    var id: FaceFilterID { get }

    /// Tên hiển thị. Mặc định = `id.rawValue`.
    var displayName: String { get }

    /// Các asset cần nạp trước để frame đầu không bị giật. Mặc định rỗng.
    var assets: [FilterAsset] { get }

    /// Gọi mỗi frame, cho mỗi khuôn mặt, trên queue pipeline. Phải nhanh và không
    /// chặn. Filter tự nhân `face.presence` vào opacity của layer.
    func layers(for face: FaceObservation, in context: FilterContext) -> [FilterLayer]
}

extension FaceFilter {

    public var displayName: String { id.rawValue }

    public var assets: [FilterAsset] { [] }
}
