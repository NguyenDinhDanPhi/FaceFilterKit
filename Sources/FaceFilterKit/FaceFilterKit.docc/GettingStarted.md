# Bắt đầu

## Cài đặt

Package hỗ trợ iOS 15+, Swift 5.9+.

```swift
dependencies: [
    .package(url: "https://github.com/danphi/FaceFilterKit.git", branch: "main")
]
```

## Session mặc định

`FaceFilterSession` ghép camera, Vision, Core Image và preview:

```swift
import FaceFilterKit

let session = try FaceFilterSession(
    configuration: .init(cameraPosition: .front,
                         maximumFaces: 1,
                         outputMirroring: .unmirrored)
)
let previewView = session.makePreviewView()
session.registry.setActive([.glasses, .mustache])
await session.start()
```

Preview trên SwiftUI dùng `FaceFilterCameraView(session:)`; trên UIKit gắn
`session.makePreviewView()` vào view hierarchy.

## Pipeline không cần camera

Caller có frame riêng (camera của app, file, RTMP) dùng `FaceFilterPipeline`:

```swift
let registry = FilterRegistry()
try registry.registerBuiltIns()
registry.activate(.glasses)

let pipeline = FaceFilterPipeline(registry: registry,
                                  trackingProvider: VisionFaceTrackingProvider(),
                                  renderer: CoreImageFilterRenderer())
let output = pipeline.process(frame)
```

## Chụp và quay

```swift
let photo = try await session.capturePhoto()

let url = FileManager.default.temporaryDirectory.appendingPathComponent("clip.mp4")
try await session.startRecording(to: url)
let finishedURL = try await session.stopRecording()
```

`recordingEvents` phát sự kiện khi recording kết thúc ngoài lệnh dừng, ví dụ vào
nền hoặc camera bị gián đoạn.
