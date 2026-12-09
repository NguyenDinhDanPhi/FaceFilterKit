//
//  HeadFitReplayTests.swift
//  FaceFilterReplayTests
//
//  Chạy lại một video thật: Vision → (khối đầu) → làm mượt → vẽ kính, ria, mũ.
//  Xuất ảnh ghép trước/sau và CSV để so. Chỉ chạy khi có biến môi trường:
//
//    FFK_REPLAY_VIDEO=/đường/dẫn/video.mov
//    FFK_REPLAY_OUTPUT=/thư/mục/xuất        (mặc định: .artifacts/headfit)
//    FFK_REPLAY_FPS=10
//

import AVFoundation
import CoreImage
import CoreMedia
import ImageIO
import UniformTypeIdentifiers
import Vision
import XCTest
import FaceFilterCore
import FaceFilterTracking
import FaceFilterRendering
import FaceFilterBuiltIns

final class HeadFitReplayTests: XCTestCase {

    private struct Hat: FaceFilter {
        let id: FaceFilterID = "replay.hat"
        let asset: FilterAsset
        let placement: StickerPlacement
        var displayName: String { "Mũ" }
        var assets: [FilterAsset] { [asset] }
        func layers(for face: FaceFilterCore.FaceObservation, in context: FilterContext) -> [FilterLayer] {
            StickerFilter.layers(for: face, in: context, asset: asset,
                                 placement: placement, aspectRatio: 400.0 / 300.0)
        }
    }

    func testReplayVideo() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let videoPath = environment["FFK_REPLAY_VIDEO"] else {
            throw XCTSkip("Đặt FFK_REPLAY_VIDEO để chạy lại video")
        }
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let output = URL(fileURLWithPath: environment["FFK_REPLAY_OUTPUT"]
            ?? packageRoot.deletingLastPathComponent().appendingPathComponent(".artifacts/headfit").path)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let fps = Double(environment["FFK_REPLAY_FPS"] ?? "10") ?? 10

        let hatURL = packageRoot.deletingLastPathComponent()
            .appendingPathComponent("FaceFilterDemo/FaceFilterKitDemo/FaceFilterKitDemo/Filters/hat.png")
        let hatImage = try XCTUnwrap(Self.loadImage(hatURL), "Không đọc được hat.png")
        let hatOffset = CGFloat(Double(environment["FFK_HAT_DY"] ?? "0.8") ?? 0.8)
        let filters: [any FaceFilter] = [
            Hat(asset: .image(hatImage, id: "replay.hat"),
                placement: StickerPlacement.aboveHead.width(3.0).offset(dy: hatOffset)),
            GlassesFilter(),
            MustacheFilter(),
        ]

        let asset = AVURLAsset(url: URL(fileURLWithPath: videoPath))
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let duration = CMTimeGetSeconds(asset.duration)

        let fitter = HeadModelFitter()
        let smootherBefore = LandmarkSmoother()
        let smootherAfter = LandmarkSmoother()
        let renderer = CoreImageFilterRenderer()

        var tiles: [CGImage] = []
        var csv = "time,visionYaw,yaw,pitch,roll,depth,eyeDistance,faceScale,fitError,hasHead\n"
        var scales: [Double] = []
        var errors: [Double] = []

        var time = 0.0
        while time < duration {
            defer { time += 1 / fps }
            let cmTime = CMTime(seconds: time, preferredTimescale: 600)
            guard let image = try? generator.copyCGImage(at: cmTime, actualTime: nil) else { continue }
            let frameSize = CGSize(width: image.width, height: image.height)

            let request = VNDetectFaceLandmarksRequest()
            try VNImageRequestHandler(cgImage: image, orientation: .up).perform([request])
            let results = (request.results ?? []).sorted {
                $0.boundingBox.width * $0.boundingBox.height > $1.boundingBox.width * $1.boundingBox.height
            }
            let raw = VisionLandmarkMapper.observations(from: Array(results.prefix(1)), frameSize: frameSize)

            let before = smootherBefore.smooth(raw, at: time)
            let after = smootherAfter.smooth(fitter.fit(raw, frameSize: frameSize, at: time), at: time)

            let frame = try Self.frame(from: image, time: cmTime)
            let left = try render(filters, faces: before, frame: frame, renderer: renderer)
            let right = try render(filters, faces: after, frame: frame, renderer: renderer)
            if let tile = Self.sideBySide(left, right, label: String(format: "%.1fs", time)) {
                tiles.append(tile)
            }

            if let face = after.first {
                let head = face.head
                let line = [
                    String(format: "%.2f", time),
                    String(format: "%.1f", (raw.first?.pose.yaw ?? 0) * 180 / .pi),
                    String(format: "%.1f", face.pose.yaw * 180 / .pi),
                    String(format: "%.1f", face.pose.pitch * 180 / .pi),
                    String(format: "%.1f", face.pose.roll * 180 / .pi),
                    String(format: "%.3f", head.map { Double($0.depth(at: .zero)) } ?? 0),
                    String(format: "%.1f", Double(face.eyeDistance)),
                    String(format: "%.1f", Double(face.faceScale)),
                    String(format: "%.3f", Double(head?.fitError ?? 0)),
                    head == nil ? "0" : "1",
                ].joined(separator: ",")
                csv += line + "\n"
                if head != nil {
                    scales.append(Double(face.faceScale))
                    errors.append(Double(head!.fitError))
                }
            }
        }

        try csv.write(to: output.appendingPathComponent("replay.csv"), atomically: true, encoding: .utf8)
        try Self.writeSheets(tiles, to: output)

        XCTAssertFalse(scales.isEmpty, "Không khớp được khối đầu ở frame nào")
        if !scales.isEmpty {
            let sorted = errors.sorted()
            let median = sorted[sorted.count / 2]
            let spread = (scales.max()! - scales.min()!) / scales.max()!
            print("REPLAY frames=\(tiles.count) head=\(scales.count) medianFitError=\(median) faceScaleSpread=\(spread)")
            print("REPLAY output=\(output.path)")
        }
    }

    // MARK: - Helpers

    private func render(_ filters: [any FaceFilter],
                        faces: [FaceFilterCore.FaceObservation],
                        frame: VideoFrame,
                        renderer: CoreImageFilterRenderer) throws -> CGImage? {
        let context = FilterContext(frameSize: frame.size,
                                    timestamp: frame.timestamp,
                                    deltaTime: 0.1,
                                    cameraPosition: .front,
                                    faces: faces)
        var layers: [FilterLayer] = []
        for face in faces {
            for filter in filters {
                layers += filter.layers(for: face, in: context)
            }
        }
        let rendered = try renderer.render(layers, onto: frame)
        let image = CIImage(cvPixelBuffer: rendered.pixelBuffer)
        return CIContext().createCGImage(image, from: image.extent)
    }

    private static func loadImage(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func frame(from image: CGImage, time: CMTime) throws -> VideoFrame {
        var buffer: CVPixelBuffer?
        let attributes: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        ]
        CVPixelBufferCreate(kCFAllocatorDefault, image.width, image.height,
                            kCVPixelFormatType_32BGRA, attributes as CFDictionary, &buffer)
        let pixelBuffer = try XCTUnwrap(buffer)
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        let context = CGContext(data: CVPixelBufferGetBaseAddress(pixelBuffer),
                                width: image.width, height: image.height,
                                bitsPerComponent: 8,
                                bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                                    | CGBitmapInfo.byteOrder32Little.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        CVPixelBufferUnlockBaseAddress(pixelBuffer, [])
        return VideoFrame(pixelBuffer: pixelBuffer, timestamp: time, cameraPosition: .front)
    }

    /// Trước (trái) | sau (phải), thu nhỏ.
    private static func sideBySide(_ left: CGImage?, _ right: CGImage?, label: String) -> CGImage? {
        guard let left, let right else { return nil }
        let width = 240
        let height = Int(Double(width) * Double(left.height) / Double(left.width))
        guard let context = CGContext(data: nil, width: width * 2 + 4, height: height + 18,
                                      bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width * 2 + 4, height: height + 18))
        context.draw(left, in: CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(right, in: CGRect(x: width + 4, y: 0, width: width, height: height))
        drawText("trước " + label, in: context, at: CGPoint(x: 4, y: height + 3))
        drawText("sau", in: context, at: CGPoint(x: width + 8, y: height + 3))
        return context.makeImage()
    }

    private static func drawText(_ text: String, in context: CGContext, at point: CGPoint) {
        let attributed = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, 12, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1),
        ])
        let line = CTLineCreateWithAttributedString(attributed)
        context.textPosition = point
        CTLineDraw(line, context)
    }

    /// Ghép thành nhiều ảnh, mỗi ảnh 4 cột × 3 hàng.
    private static func writeSheets(_ tiles: [CGImage], to directory: URL) throws {
        guard let first = tiles.first else { return }
        let columns = 4, rows = 3
        let perSheet = columns * rows
        for sheetIndex in 0..<Int(ceil(Double(tiles.count) / Double(perSheet))) {
            let chunk = tiles[(sheetIndex * perSheet)..<min(tiles.count, (sheetIndex + 1) * perSheet)]
            guard let context = CGContext(data: nil,
                                          width: first.width * columns,
                                          height: first.height * rows,
                                          bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
            for (index, tile) in chunk.enumerated() {
                let column = index % columns
                let row = rows - 1 - index / columns
                context.draw(tile, in: CGRect(x: column * first.width, y: row * first.height,
                                              width: first.width, height: first.height))
            }
            guard let image = context.makeImage() else { continue }
            let url = directory.appendingPathComponent(String(format: "sheet_%02d.png", sheetIndex))
            guard let destination = CGImageDestinationCreateWithURL(url as CFURL,
                                                                    UTType.png.identifier as CFString,
                                                                    1, nil) else { continue }
            CGImageDestinationAddImage(destination, image, nil)
            CGImageDestinationFinalize(destination)
        }
    }
}
