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
  - `VisionFaceTrackingProvider`: `submit`/`latestResult`, `inputFaceObservations`,
    `detect(in:)`, giới hạn số mặt.
  - Umbrella `FaceFilterKit` export `FaceFilterTracking`.
- `FaceFilterRendering`:
  - `CoreImageFilterRenderer` ghép sprite/`CoreImageLayerContent` lên frame.
  - `SpriteCompositor` đặt ảnh theo `FilterTransform` (scale, rotate, mirror,
    opacity, z-order) trong hệ toạ độ Core Image.
  - `PixelBufferPool` giới hạn buffer output; `AssetImageCache` giải mã/cache asset.
- `FaceFilterBuiltIns`: `GlassesFilter`, `MustacheFilter`, `registerBuiltIns()`,
  ảnh PNG có alpha cho kính/râu.
- Umbrella `FaceFilterKit` export thêm `FaceFilterRendering` và
  `FaceFilterBuiltIns`.
- Các module còn lại (`FaceFilterCamera`, `FaceFilterUI`, `FaceFilterARKit`,
  `FaceFilterRealityKit`) hiện là khung chờ triển khai.

### Tests

- 148 unit test chạy bằng `swift test` trên macOS: Core (model, tọa độ, One Euro,
  presence, track matcher, sticker/JSON, registry, pipeline), Vision (mapper,
  scheduler, detect ảnh thật, roll/yaw, ảnh không mặt) và Rendering/BuiltIns
  (buffer pool, asset cache, sprite scale/rotate/mirror/opacity/z-order,
  fallback 3D, kính/râu).
- Độ phủ `FaceFilterCore`: 93.9% dòng, 89.1% vùng.
- Fixture ảnh mặt public domain trong `Tests/FaceFilterTrackingTests/Fixtures/`,
  có README ghi nguồn và giấy phép.
- Build iOS Simulator (deployment target 15.0) pass. Vision face landmarks không
  chạy trên simulator (giới hạn của Apple); test Vision chạy trên macOS.

[Unreleased]: https://github.com/danphi/FaceFilterKit/commits/main
