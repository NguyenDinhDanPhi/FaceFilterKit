//
//  CoordinateSpace.swift
//  FaceFilterCore
//

import CoreGraphics
import Foundation

/// Cách ánh xạ frame vào vùng hiển thị.
public enum AspectMode: String, Sendable, Equatable, CaseIterable, Codable {
    case fill
    case fit
}

/// Ánh xạ một chiều từ **frame pixel space** sang **view space** (và ngược lại).
///
/// Công thức:
/// - aspectFill: `s = max(Vw/W, Vh/H)`, offset căn giữa.
/// - aspectFit: `s = min(Vw/W, Vh/H)`.
/// - mirror (chỉ khi hiển thị camera trước): `x' = Vw - x'`.
///
/// Chỉ lớp hiển thị dùng type này; pipeline luôn làm việc trong frame pixel space.
public struct ViewMapping: Sendable, Equatable {

    public let frameSize: CGSize
    public let viewSize: CGSize
    public let mode: AspectMode
    public let mirrored: Bool

    /// Tỉ lệ pixel → point.
    public let scale: CGFloat

    /// Dịch chuyển sau khi scale.
    public let offset: CGPoint

    public init(frameSize: CGSize,
                viewSize: CGSize,
                mode: AspectMode = .fill,
                mirrored: Bool = false) {
        self.frameSize = frameSize
        self.viewSize = viewSize
        self.mode = mode
        self.mirrored = mirrored

        guard frameSize.width > 0, frameSize.height > 0 else {
            self.scale = 1
            self.offset = .zero
            return
        }
        let widthScale = viewSize.width / frameSize.width
        let heightScale = viewSize.height / frameSize.height
        let scale = (mode == .fill) ? max(widthScale, heightScale) : min(widthScale, heightScale)
        self.scale = scale
        self.offset = CGPoint(x: (viewSize.width - frameSize.width * scale) / 2,
                              y: (viewSize.height - frameSize.height * scale) / 2)
    }

    /// Frame pixel → view point.
    public func point(_ framePoint: CGPoint) -> CGPoint {
        var x = framePoint.x * scale + offset.x
        let y = framePoint.y * scale + offset.y
        if mirrored {
            x = viewSize.width - x
        }
        return CGPoint(x: x, y: y)
    }

    /// View point → frame pixel.
    public func framePoint(_ viewPoint: CGPoint) -> CGPoint {
        var x = viewPoint.x
        if mirrored {
            x = viewSize.width - x
        }
        x = (x - offset.x) / scale
        let y = (viewPoint.y - offset.y) / scale
        return CGPoint(x: x, y: y)
    }

    /// Kích thước frame → view.
    public func size(_ frameSize: CGSize) -> CGSize {
        CGSize(width: frameSize.width * scale, height: frameSize.height * scale)
    }

    /// Hình chữ nhật frame → view (giữ đúng hướng sau mirror).
    public func rect(_ frameRect: CGRect) -> CGRect {
        let a = point(CGPoint(x: frameRect.minX, y: frameRect.minY))
        let b = point(CGPoint(x: frameRect.maxX, y: frameRect.maxY))
        return CGRect(x: min(a.x, b.x),
                      y: min(a.y, b.y),
                      width: abs(b.x - a.x),
                      height: abs(b.y - a.y))
    }
}
