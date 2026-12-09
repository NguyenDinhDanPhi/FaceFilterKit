//
//  StudioEnvironment.swift
//  FaceFilterRealityKit
//

#if os(iOS)
import CoreGraphics
import Foundation
import RealityKit
import FaceFilterCore

/// Ảnh môi trường (IBL) kiểu phòng studio, sinh bằng code.
///
/// Trần sáng, sàn tối, vài softbox tròn quanh phía trên để kim loại và bề mặt
/// bóng có vệt sáng. Không khớp ánh sáng phòng thật: muốn khớp cần light
/// estimation của ARKit.
@available(iOS 18, *)
@MainActor
enum StudioEnvironment {

    private static var cached: EnvironmentResource?

    static func resource() throws -> EnvironmentResource {
        if let cached { return cached }
        guard let image = makeEquirectangular(width: 512, height: 256) else {
            throw FaceFilterError(.renderFailed, "Không tạo được ảnh môi trường")
        }
        let resource = try EnvironmentResource(equirectangular: image, withName: "ffk-studio")
        cached = resource
        return resource
    }

    /// Ảnh equirectangular: hàng trên cùng là đỉnh đầu, hàng dưới cùng là sàn.
    nonisolated static func makeEquirectangular(width: Int, height: Int) -> CGImage? {
        guard let context = CGContext(data: nil,
                                      width: width,
                                      height: height,
                                      bitsPerComponent: 8,
                                      bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return nil
        }
        let space = CGColorSpaceCreateDeviceRGB()
        let w = CGFloat(width)
        let h = CGFloat(height)

        // CGContext gốc dưới-trái: y = h là đỉnh đầu, y = 0 là sàn.
        let sky: [CGFloat] = [0.92, 0.93, 0.95, 1]
        let horizon: [CGFloat] = [0.50, 0.50, 0.50, 1]
        let floor: [CGFloat] = [0.12, 0.11, 0.10, 1]
        if let gradient = CGGradient(colorSpace: space,
                                     colorComponents: floor + horizon + sky,
                                     locations: [0, 0.5, 1],
                                     count: 3) {
            context.drawLinearGradient(gradient,
                                       start: CGPoint(x: 0, y: 0),
                                       end: CGPoint(x: 0, y: h),
                                       options: [])
        }

        // Softbox: đều quanh 360° để không phụ thuộc hướng quy ước của ảnh.
        let white: [CGFloat] = [1, 1, 1, 1, 1, 1, 1, 0]
        if let glow = CGGradient(colorSpace: space,
                                 colorComponents: white,
                                 locations: [0.35, 1],
                                 count: 2) {
            for index in 0..<4 {
                let center = CGPoint(x: w * (CGFloat(index) + 0.5) / 4, y: h * 0.78)
                context.drawRadialGradient(glow,
                                           startCenter: center, startRadius: 0,
                                           endCenter: center, endRadius: h * 0.12,
                                           options: [])
            }
        }
        return context.makeImage()
    }
}
#endif
