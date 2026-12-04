# FaceFilterKit

Swift package cho filter AR gắn lên khuôn mặt: tracking (Vision/ARKit), filter 2D
(Core Image) và 3D (RealityKit, iOS 18+), vẽ **vào chính frame** để preview, ảnh
chụp và video đều có filter.

- Yêu cầu: **Swift 5.9+ / Xcode 15.x+**, iOS 15+ (macOS 12+ chỉ để `swift test`
  Core/Tracking trên máy dev/CI).
- Trạng thái: Core, Vision tracking và demo placement/still-image đã xong
  (chưa commit). Camera, renderer, UI và các module 3D/ARKit còn là khung.
- Không có dependency bên ngoài.

## Cài đặt

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/danphi/FaceFilterKit.git", branch: "main")
]
```

Trước `1.0.0` chưa có tag; Example app dùng local package
`../../FaceFilterKit`.

## Cấu trúc

| Target | Trạng thái | Nội dung |
|---|---|---|
| `FaceFilterCore` | Đã có | model, tọa độ, One Euro, registry, pipeline, protocol |
| `FaceFilterTesting` | Đã có | mock provider/frame source/renderer, fixture |
| `FaceFilterTracking` | Đã có | Vision landmark mapper, detection scheduler, provider |
| `FaceFilterRendering` | Phase 3 | renderer 2D Core Image |
| `FaceFilterBuiltIns` | Phase 3 | kính, râu 2D |
| `FaceFilterCamera` | Phase 4 | `AVCaptureSession`, quay, chụp |
| `FaceFilterUI` | Phase 4 | preview UIKit/SwiftUI |
| `FaceFilterKit` | Đang dựng | umbrella export Core + Tracking; facade `FaceFilterSession` ở phase 4 |
| `FaceFilterARKit` | Phase 8 | ARKit frame source + provider |
| `FaceFilterRealityKit` | Phase 7 | renderer 3D, iOS 18+ |

## Dùng nhanh (Core)

### Vision tracking

```swift
import FaceFilterKit

let provider = VisionFaceTrackingProvider()          // iOS/macOS
let pipeline = FaceFilterPipeline(registry: registry,
                                  trackingProvider: provider,
                                  renderer: renderer)

// Ảnh tĩnh: detect trực tiếp, không cần camera.
let faces = try await provider.detect(in: cgImage)
```


Filter chỉ **mô tả** layer, renderer vẽ. Cùng một filter chạy được với renderer
2D và 3D.

```swift
import FaceFilterCore

struct HatFilter: FaceFilter {
    let id: FaceFilterID = "com.example.hat"
    private let hat = FilterAsset.image(named: "hat", in: .main)

    var assets: [FilterAsset] { [hat] }

    func layers(for face: FaceObservation, in context: FilterContext) -> [FilterLayer] {
        guard let transform = context.placement(
            at: .forehead,
            on: face,
            width: .eyeDistance(2.8),
            aspectRatio: 1.1,
            offset: CGVector(dx: 0, dy: 0.9)   // dy dương = lên
        ) else { return [] }

        return [.sprite(hat, transform: transform, opacity: face.presence)]
    }
}

let registry = FilterRegistry()
try registry.register(HatFilter())
registry.activate("com.example.hat")

let pipeline = FaceFilterPipeline(registry: registry,
                                  trackingProvider: VisionFaceTrackingProvider(),
                                  renderer: renderer)           // Core Image renderer
let filteredFrame = pipeline.process(frame)   // gọi trên queue video
```

Khi chưa có Vision/renderer thật, dùng mock để test pipeline và toán đặt filter:

```swift
import FaceFilterCore
import FaceFilterTesting

let face = FaceObservation.fixture()
let context = FilterContext.fixture(frameSize: CGSize(width: 720, height: 1280),
                                    faces: [face])
let layers = HatFilter().layers(for: face, in: context)
```

Sticker khai báo bằng JSON, không cần viết code render:

```json
{ "id": "bunny-ears",
  "asset": { "bundle": "main", "name": "bunny_ears" },
  "placement": "aboveHead" }
```

```swift
let config = try JSONDecoder().decode(StickerFilter.Configuration.self, from: data)
try registry.register(StickerFilter(configuration: config))
registry.activate("bunny-ears")
```

## Test

```bash
swift test                  # macOS, không cần simulator
swift test --enable-code-coverage
xcodebuild build -scheme FaceFilterKit -destination 'generic/platform=iOS Simulator'
```

CI GitHub Actions chạy `swift test` và build iOS Simulator với Xcode 15.4.

> Vision face landmarks **không chạy trên iOS Simulator** (Apple không hỗ trợ
> inference trên simulator); test Vision chạy trên macOS. Trên máy thật,
> `VisionFaceTrackingProvider` chạy bình thường.

## Tài liệu

- Plan kiến trúc và các phase: [`docs/FaceFilterKit_Plan_2026-12-04.md`](docs/FaceFilterKit_Plan_2026-12-04.md)
- Lịch sử thay đổi: [`CHANGELOG.md`](CHANGELOG.md)

## Giấy phép

MIT. Xem [`LICENSE`](LICENSE).
