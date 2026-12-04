# Changelog

Mọi thay đổi đáng chú ý của FaceFilterKit được ghi ở đây. Định dạng theo
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Package dùng SemVer
bắt đầu từ `1.0.0`.

## [Unreleased]

### Added

- Khung package `swift-tools-version: 5.9` với 10 target, bật kiểm tra
  StrictConcurrency; CI GitHub Actions chạy `swift test` và build iOS Simulator.
- `LICENSE` (MIT) và `.gitignore` cho Xcode/SwiftPM.
- `FaceFilterCore`:
  - Model frame và khuôn mặt: `VideoFrame`, `CameraPosition`, `FaceID`,
    `FaceLandmark`, `FaceLandmarks`, `FacePose`, `FaceObservation`, `FaceAnchor`.
  - Toán tọa độ: `ViewMapping` (aspectFill/aspectFit/mirror), `AngleMath`,
    `FilterPlacement`.
  - Làm mượt: `OneEuroFilter`, `LandmarkSmoother`, `FacePresence`,
    `SmoothingConfiguration`.
  - Tracking port: `FaceTrackingProvider`, `FaceTrackingCapabilities`,
    `FaceTrackingResult`, `FaceTrackMatcher` (FaceID ổn định bằng IoU).
  - Filter API: `FaceFilter`, `FilterContext`, `FilterLayer`, `FilterTransform`,
    `FilterTransform3D`, `FilterAsset`, `StickerPlacement`, `StickerAnchor`,
    `StickerFilter`, `FilterRegistry` (thread-safe, không singleton).
  - Renderer port và pipeline: `FaceFilterRenderer`, `FaceFilterPipeline`,
    `PipelineMetrics`.
  - `FaceFilterTesting`: mock provider/frame source/renderer và fixture.
- `FaceFilterTracking`:
  - `VisionLandmarkMapper`: Vision → `FaceObservation`, lật trục y, pupil fallback
    về eye, roll từ đường nối hai mắt, map landmark region.
  - `DetectionScheduler`: detect 1/N frame, bỏ frame khi bận, generation token
    cho `reset()`.
  - `VisionFaceTrackingProvider`: `submit`/`latestResult`, luôn detect lại vị trí
    mặt mỗi lần (không dùng bounding box cũ), `detect(in:)`, giới hạn số mặt và
    đổi `maximumFaces` khi đang chạy.
  - Umbrella `FaceFilterKit` export `FaceFilterTracking`.
- `FaceFilterRendering`:
  - `CoreImageFilterRenderer` ghép sprite/`CoreImageLayerContent` lên frame.
  - `SpriteCompositor` đặt ảnh theo `FilterTransform` (scale, rotate, mirror,
    opacity, z-order) trong hệ toạ độ Core Image.
  - `PixelBufferPool` giới hạn buffer output; `AssetImageCache` giải mã/cache asset.
- `FaceFilterBuiltIns`: `GlassesFilter`, `MustacheFilter`, `registerBuiltIns()`,
  ảnh PNG có alpha cho kính/râu.
- `FaceFilterCamera`:
  - `CameraAuthorization`, `CameraConfiguration`, xoay frame tại connection
    (`videoRotationAngle`/`videoOrientation`).
  - `CameraFrameSource`: 420f, frame rate, đổi camera, gián đoạn, phục hồi sau
    `mediaServicesWereReset`, audio tuỳ chọn.
  - `PhotoCapturer` chụp từ frame đã vẽ; `MovieRecorder` (`AVAssetWriter`, video
    H.264, audio AAC tuỳ chọn, mirror output, writer queue).
- `FaceFilterUI`: `FaceFilterPreviewView` + `PreviewFrameSink`
  (`AVSampleBufferDisplayLayer`), wrapper SwiftUI, `DebugOverlayView`.
- `FaceFilterKit`: `FaceFilterSession`, `FaceFilterCameraView`, `Exports`; export
  thêm Camera/UI. Session xử lý quyền, gián đoạn, vào nền, chụp/quay và
  `recordingEvents`.
- Umbrella `FaceFilterKit` export toàn bộ module iOS.
- Phase 6:
  - `maximumFaces` nhiều mặt, mỗi mặt một `FaceID`/smoother/presence; đổi runtime
    bằng `FaceFilterSession.setMaximumFaces(_:)`.
  - Decode JSON cho `StickerFilter`: `Configuration.decode/load`, validate asset,
    opacity, aspectRatio; lỗi kèm coding path.
  - Detection cadence tự chỉnh theo thời gian Vision và `thermalState`, có
    `minimumFramesPerDetection`/`maximumFramesPerDetection`.
  - `os_signpost` cho pipeline (tracking/smoothing/filter/render) và Vision detect.
  - DocC: Getting Started, Coordinate Spaces, Custom Filters, Sticker Placement,
    Permissions, Performance.
- Demo đo trên iPhone 11 (iOS 26.6.2, Debug, 720p@30): 30–33 fps với 1 mặt,
  30–32 fps với 2 mặt; render 4.1–10.2 ms. Chưa đo 60 fps.
- Các module còn lại (`FaceFilterARKit`, `FaceFilterRealityKit`) hiện là khung.

### Tests

- 162 test chạy bằng `swift test` trên macOS: Core, Vision, Rendering và
  BuiltIns (pipeline, tracking, adaptive cadence, sprite transform/opacity,
  buffer pool, asset cache, kính/râu, JSON lỗi/thành công).
- 14 test iOS-only chạy trên simulator: Camera (config, orientation, interruption,
  photo, movie recorder) và Session với frame source/provider/renderer giả
  (start/stop, capture photo, record video, maximumFaces).
- Độ phủ `FaceFilterCore`: 93.8% dòng, 88.8% vùng.
- Fixture ảnh mặt public domain trong `Tests/FaceFilterTrackingTests/Fixtures/`,
  có README ghi nguồn và giấy phép.
- Build iOS Simulator (deployment target 15.0) pass. Vision face landmarks không
  chạy trên simulator (giới hạn của Apple); test Vision chạy trên macOS.

[Unreleased]: https://github.com/danphi/FaceFilterKit/commits/main
