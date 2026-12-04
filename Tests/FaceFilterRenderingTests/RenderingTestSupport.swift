//
//  RenderingTestSupport.swift
//  FaceFilterRenderingTests
//

import CoreGraphics
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import ImageIO
import FaceFilterCore
import FaceFilterTesting
@testable import FaceFilterRendering

enum RenderingTestSupport {

    static let softwareContext = CIContext(options: [.useSoftwareRenderer: true])

    static func makeFrame(width: Int = 100,
                          height: Int = 100,
                          color: CIColor = CIColor(red: 0, green: 0, blue: 0, alpha: 1)) -> VideoFrame {
        let buffer = VideoFrame.makePixelBuffer(width: width, height: height)
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        softwareContext.render(CIImage(color: color).cropped(to: rect),
                               to: buffer,
                               bounds: rect,
                               colorSpace: CGColorSpaceCreateDeviceRGB())
        return VideoFrame(pixelBuffer: buffer,
                          timestamp: CMTime(value: 1, timescale: 30),
                          cameraPosition: .front)
    }

    static func makeAsset(id: String,
                          width: Int,
                          height: Int,
                          draw: (CGContext, CGSize) -> Void) -> FilterAsset {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(data: nil,
                                width: width,
                                height: height,
                                bitsPerComponent: 8,
                                bytesPerRow: width * 4,
                                space: colorSpace,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setShouldAntialias(false)
        draw(context, CGSize(width: width, height: height))
        return .image(context.makeImage()!, id: id)
    }

    static func solidAsset(id: String,
                           color: CGColor,
                           width: Int = 10,
                           height: Int = 10) -> FilterAsset {
        makeAsset(id: id, width: width, height: height) { context, size in
            context.setFillColor(color)
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    static func halfAsset(id: String,
                          left: CGColor,
                          right: CGColor,
                          width: Int = 20,
                          height: Int = 10) -> FilterAsset {
        makeAsset(id: id, width: width, height: height) { context, size in
            context.setFillColor(left)
            context.fill(CGRect(x: 0, y: 0, width: size.width / 2, height: size.height))
            context.setFillColor(right)
            context.fill(CGRect(x: size.width / 2, y: 0,
                                width: size.width / 2, height: size.height))
        }
    }

    struct Pixel {
        var red: Int
        var green: Int
        var blue: Int
        var alpha: Int
    }

    static func pixel(_ x: Int, _ y: Int, in buffer: CVPixelBuffer) -> Pixel {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }

        let base = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        let offset = y * bytesPerRow + x * 4
        return Pixel(red: Int(base[offset + 2]),
                     green: Int(base[offset + 1]),
                     blue: Int(base[offset + 0]),
                     alpha: Int(base[offset + 3]))
    }

    static func isRed(_ pixel: Pixel) -> Bool {
        pixel.red > 170 && pixel.green < 90 && pixel.blue < 90
    }

    static func isGreen(_ pixel: Pixel) -> Bool {
        pixel.green > 150 && pixel.red < 110 && pixel.blue < 110
    }

    static func isBlue(_ pixel: Pixel) -> Bool {
        pixel.blue > 150 && pixel.red < 110 && pixel.green < 150
    }

    static func isBlack(_ pixel: Pixel) -> Bool {
        pixel.red < 50 && pixel.green < 50 && pixel.blue < 50
    }

    /// Ghi PNG tạm để test asset `.file`.
    static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL,
                                                                "public.png" as CFString,
                                                                1,
                                                                nil) else {
            throw FaceFilterError(.assetNotFound, "Không tạo được đích PNG")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw FaceFilterError(.assetNotFound, "Không ghi được PNG")
        }
    }
}
