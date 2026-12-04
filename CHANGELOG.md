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
- Các module ngoài Core (`FaceFilterTracking`, `FaceFilterCamera`,
  `FaceFilterRendering`, `FaceFilterBuiltIns`, `FaceFilterUI`, `FaceFilterARKit`,
  `FaceFilterRealityKit`) hiện là khung chờ triển khai.

### Tests

- 111 unit test cho `FaceFilterCore` chạy bằng `swift test` trên macOS: model,
  tọa độ, One Euro, unwrap góc, presence, track matcher, preset/custom sticker,
  decode JSON, registry, pipeline (z-order, nhiều mặt, fallback 2D, lỗi renderer).
- Độ phủ `FaceFilterCore`: 93.5% dòng, 88.5% vùng.
- Build iOS Simulator (deployment target 15.0) pass.

[Unreleased]: https://github.com/danphi/FaceFilterKit/commits/main
