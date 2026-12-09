# FaceFilterKit

Swift package cho filter AR gắn lên khuôn mặt: tracking bằng Vision, filter 2D
(Core Image) và 3D (RealityKit, iOS 18+), vẽ **vào chính frame**. Package chỉ lo
filter; chụp ảnh, quay video, livestream là việc của caller: đưa frame của mình
vào `FaceFilterPipeline`, hoặc dùng `FaceFilterSession` và nhận frame đã vẽ qua
`addSink`.

- Yêu cầu: **Swift 5.9+ / Xcode 15.x+**, iOS 15+ (macOS 12+ chỉ để `swift test`
  Core/Tracking/Rendering trên máy dev/CI).
- Trạng thái: Core, Vision tracking, renderer 2D/3D, camera/preview, session
  chụp/quay, nhiều mặt, JSON/DocC và demo đã xong. Không hỗ trợ ARKit.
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
| `FaceFilterRendering` | Đã có | Core Image renderer, sprite compositor, buffer pool, asset cache |
| `FaceFilterBuiltIns` | Đã có | kính, râu 2D, `registerBuiltIns()` |
| `FaceFilterCamera` | Đã có | `AVCaptureSession`, photo, movie recorder |
| `FaceFilterUI` | Đã có | preview UIKit/SwiftUI, debug overlay |
| `FaceFilterKit` | Đã có | umbrella export toàn bộ; `FaceFilterSession`, `FaceFilterCameraView` |
| `FaceFilterRealityKit` | Đã có (iOS 18+) | renderer 3D, kính/râu 3D, fallback 2D |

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

### Renderer 2D và filter built-in

```swift
let renderer = CoreImageFilterRenderer()
let registry = FilterRegistry()
try registry.registerBuiltIns()
registry.setActive([.glasses, .mustache])

let pipeline = FaceFilterPipeline(registry: registry,
                                  trackingProvider: VisionFaceTrackingProvider(),
                                  renderer: renderer)
```

`GlassesFilter` và `MustacheFilter` là `StickerFilter` với preset `.eyes` /
`.upperLip`, ảnh nằm trong `Bundle.module`. Renderer cũng vẽ `.custom` nếu
content là `CoreImageLayerContent`.

### Camera, chụp ảnh và quay video

```swift
let session = try FaceFilterSession()
let preview = session.makePreviewView()
session.registry.setActive([.glasses, .mustache])

await session.start()                              // cần quyền camera
try await session.capturePhoto()                   // CGImage từ frame đã vẽ

let url = FileManager.default.temporaryDirectory
    .appendingPathComponent("clip.mp4")
try await session.startRecording(to: url)
// ...
let finishedURL = try await session.stopRecording()
```

`Configuration.recordsAudio = true` cần `NSMicrophoneUsageDescription` trong app
và quyền micro; mặc định package không thu âm.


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

let renderer = CoreImageFilterRenderer()
let pipeline = FaceFilterPipeline(registry: registry,
                                  trackingProvider: VisionFaceTrackingProvider(),
                                  renderer: renderer)
let filteredFrame = pipeline.process(frame)   // gọi trên queue video
```

Dùng mock để test pipeline và toán đặt filter mà không cần camera:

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
let filter = try StickerFilter(json: data)   // lỗi decode có path rõ ràng
try registry.register(filter)
registry.activate("bunny-ears")
```

### Filter 3D (iOS 18+)

```swift
let session = try FaceFilterSession()
if #available(iOS 18, *) {
    try session.registry.registerBuiltIns3D()
    session.setRenderer(try RealityKitFilterRenderer())
    session.registry.activate(.glasses3D)
} else {
    session.registry.activate(.glasses)   // fallback 2D
}
await session.start()
```

`FaceFilterRenderers.preferred3D()` tự chọn RealityKit trên iOS 18, Core Image
trên máy cũ. Layer `.model3D` có `fallback` 2D; renderer 2D vẽ fallback.

### Khối đầu 3D (bám mặt khi quay nghiêng)

Mỗi frame, pipeline khớp một khối đầu 3D vào landmark Vision (PnP). Nhờ đó mọi
filter, 2D lẫn 3D, giữ đúng kích thước, vị trí và hướng khi quay đầu tới khoảng
60–70°. Tính năng này bật sẵn và không cần sửa filter:

- `face.head` chứa pose của đầu; `face.faceScale` là số pixel cho 1 IPD, không co
  khi quay đầu.
- Anchor mới: `.headTop`, `.headCenter`, `.leftEar`, `.rightEar`, và
  `FaceAnchor.head(id:_:)` để tự đặt điểm 3D trên đầu.
- Muốn tắt: `FaceFilterSessionConfiguration(headModel: .disabled)`.

Khuôn mặt chuẩn là số đo nhân trắc trung bình, gõ tay, không lấy từ model bên
ngoài. Chi tiết xem DocC "Khối đầu 3D".

Chạy lại một video thật để so trước/sau:

```bash
FFK_REPLAY_VIDEO=/path/clip.mov swift test --filter HeadFitReplayTests
```

Kết quả gồm ảnh ghép và file CSV, nằm trong `.artifacts/headfit/`.

## Test

```bash
swift test                  # macOS, không cần simulator
swift test --enable-code-coverage
xcodebuild build -scheme FaceFilterKit -destination 'generic/platform=iOS Simulator'
```

CI GitHub Actions chạy `swift test`, build iOS Simulator và test Camera/Session
bằng mock. Hiện có **167 test macOS** và **22 test iOS-only**.

Nhiều mặt:

```swift
session.setMaximumFaces(3)   // Vision detect tối đa 3 mặt
```

Detection cadence tự giảm/tăng theo thời gian Vision và thermal state; đọc
`pipelineMetrics` hoặc dùng signpost trong Instruments. Đã đo trên iPhone 11
(iOS 26.6.2, Debug, 720p@30): 30–33 fps với 1 mặt, 30–32 fps với 2 mặt; xem bảng
chi tiết trong README của demo. Chưa có số đo 60 fps.

> Camera/Session test (`FaceFilterCameraTests`, `FaceFilterKitTests`) là iOS-only
> và dùng mock source; chạy trên simulator bằng `xcodebuild test`. Camera thật
> cần máy thật vì simulator không có camera.

> Vision face landmarks **không chạy trên iOS Simulator** (Apple không hỗ trợ
> inference trên simulator); test Vision chạy trên macOS. Trên máy thật,
> `VisionFaceTrackingProvider` chạy bình thường.

## Tài liệu

- DocC trong `Sources/FaceFilterKit/FaceFilterKit.docc/`: Getting Started,
  Coordinate Spaces, Head Model, Custom Filters, Sticker Placement, ThreeD, Permissions,
  Performance.
- Lịch sử thay đổi: [`CHANGELOG.md`](CHANGELOG.md)

## Giấy phép

MIT. Xem [`LICENSE`](LICENSE).
