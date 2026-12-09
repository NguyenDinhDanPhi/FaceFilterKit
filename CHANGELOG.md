# Changelog

Mọi thay đổi đáng chú ý của FaceFilterKit được ghi ở đây. Định dạng theo
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Package dùng SemVer
bắt đầu từ `1.0.0`.

## [Unreleased]

### Added

- Khối đầu 3D (`FaceFilterCore/Head`):
  - Kiểu mới: `FaceCamera`, `HeadModel`, `HeadPose`, `HeadModelFitter`,
    `HeadModelConfiguration`.
  - Mỗi frame khớp PnP (Levenberg–Marquardt, Huber, trọng số theo độ nhìn
    thấy), hiệu chỉnh hình dạng nhẹ theo người, làm mượt head pose bằng One Euro.
  - `FaceObservation.head` và `faceScale`; anchor 3D (`.headTop`,
    `.headCenter`, `.leftEar`, `.rightEar`, `FaceAnchor.head(id:_:)`).
  - Sticker có perspective thật (`FilterTransform.corners`, vẽ bằng
    `CIPerspectiveTransform`).
  - `placement3D` và head occluder gắn vào khối đầu; `FilterTransform3D.head`.
  - `FaceFilterSessionConfiguration.headModel` để tắt.
  - `DebugOverlayView.showsHead`.
  - Test `HeadFitReplayTests` chạy lại video thật.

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
- Phase 7:
  - `FaceFilterRealityKit`: `RealityKitFilterRenderer` (iOS 18+) vẽ model vào
    texture trong suốt rồi ghép frame, sprite 2D bằng `SpriteCompositor`.
  - `FaceSpaceCamera`/`FacePoseEstimator3D` khớp perspective với `placement3D`.
  - `ModelCache`, `HeadOccluder`, `Glasses3DFilter`, `Mustache3DFilter`, fallback 2D.
  - `FaceFilterRenderers.preferred3D()` tự chọn RealityKit/Core Image.
  - `FilterAsset.model(named:in:)`, `FaceFilterPipeline.setRenderer`, reset không
    chặn main actor.
  - Demo 3D trên iPhone 11/iOS 26.6.2: 30–32 fps, render 6,0–14,1 ms (warmup);
    kính 3D hiển thị đúng vùng mắt.
- Kính/râu 3D dùng `PhysicallyBasedMaterial` thay `UnlitMaterial` (gọng nhựa
  bóng có clearcoat, tròng trong, phụ kiện kim loại, râu nhám).
  `Lighting.imageBasedDefault` giờ có IBL thật (`StudioEnvironment`, ảnh
  equirectangular sinh bằng code, +1.5 stop) và đèn key 10 000 lux từ
  trên-trái. `applyOpacity` hỗ trợ vật liệu PBR (cả model USDZ). Chưa đo lại
  thời gian render trên máy thật.
- `FilterAsset.curvedCard(imageNamed:in:arcDegrees:)`: ảnh PNG dán lên tấm cong
  (mesh sinh bằng code, PBR, alpha từ ảnh) để renderer 3D vẽ như model. Demo có
  `BeardFilter`/`Beard3DFilter` (nút "Ria", thay nút "Râu"; cùng vị trí và
  kích thước với `MustacheFilter`).
- `HeadOccluder` xoay theo đầu thay vì luôn nằm sau anchor theo hướng camera:
  khi quay đầu, nửa xa của model không còn bị cắt thẳng. Khối che vẫn lấy kích
  thước theo scale model, chưa che hết càng kính phía xa.
- Bỏ target `FaceFilterARKit` (khung rỗng) và hỗ trợ ARKit: package chỉ lo
  filter trên frame của caller; ARKit tự giữ camera nên không dùng được với
  camera/livestream của caller.

### Changed

- `FilterSize.eyeDistance` và offset dùng `faceScale` (từ khối đầu, không co
  khi quay đầu) thay cho khoảng cách hai mắt đo trên ảnh.
- `StickerPlacement.aboveHead` neo vào `.headTop` với offset 0, thay cho
  `.forehead` cộng `dy: 1.0`. **Offset cũ phải chỉnh lại**: đỉnh đầu chưa tính tóc,
  nên thường cần `dy` khoảng 0.6–0.8 (demo: mũ 0.8, tai thỏ 0.6).
- Các preset `.eyes`, `.upperLip`, `.nose`, `.cheeks`, `.chin` bật
  `yawPerspective`.
- `FacePoseEstimator3D` chỉ gọi lại `FilterContext.placement3D`.
- `FaceSpaceCamera` dùng toán của `FaceCamera`.
- `FilterContext.placement` có thêm tham số `pivot`.

### Tests

- 167 test chạy bằng `swift test` trên macOS: Core, Vision, Rendering, BuiltIns
  và toán 3D (`FaceSpaceCamera`, `FacePoseEstimator3D`).
- 22 test iOS-only chạy trên simulator: Camera/Session mock và RealityKit
  renderer 3D (transparent overlay, model, fallback, preferred3D).
- Độ phủ `FaceFilterCore`: 93.8% dòng, 88.8% vùng.
- Fixture ảnh mặt public domain trong `Tests/FaceFilterTrackingTests/Fixtures/`,
  có README ghi nguồn và giấy phép.
- Build iOS Simulator (deployment target 15.0) pass. Vision face landmarks không
  chạy trên simulator (giới hạn của Apple); test Vision chạy trên macOS.

[Unreleased]: https://github.com/danphi/FaceFilterKit/commits/main
