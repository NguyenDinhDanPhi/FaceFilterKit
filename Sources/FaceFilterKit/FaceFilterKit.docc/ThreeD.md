# Filter 3D

## Yêu cầu

Renderer 3D dùng RealityKit `RealityRenderer`, cần **iOS 18+**. Package vẫn
build và chạy 2D trên iOS 15; layer `.model3D` tự rơi về `fallback` khi renderer
2D.

```swift
import FaceFilterKit

let session = try FaceFilterSession()
if #available(iOS 18, *) {
    try session.registry.registerBuiltIns3D()
    session.setRenderer(try RealityKitFilterRenderer())
    session.registry.activate(.glasses3D)
}
await session.start()
```

`FaceFilterRenderers.preferred3D()` chọn RealityKit trên iOS 18 và Core Image
trên máy cũ.

Khi mặt có khối đầu (<doc:HeadModel>), `placement3D` lấy vị trí, độ sâu và hướng
từ khối đầu đã khớp, nên model không co hay trôi khi quay đầu. Head occluder
khi đó là ellipsoid đúng kích thước đầu thật, đặt ở tâm đầu, nên phần càng kính
phía xa bị che đúng.

## Filter tự viết

```swift
struct CrownFilter: FaceFilter {
    let id: FaceFilterID = "com.example.crown"
    let crown = FilterAsset.model(named: "crown", in: .main)
    let flat = FilterAsset.image(named: "crown_flat", in: .main)

    func layers(for face: FaceObservation, in context: FilterContext) -> [FilterLayer] {
        // headTop: đỉnh đầu trên khối đầu 3D, đúng cả khi quay nghiêng.
        guard let t3D = context.placement3D(at: .headTop, on: face, scale: 2.5),
              let t2D = context.placement(at: .headTop, on: face,
                                          width: .eyeDistance(2.5),
                                          aspectRatio: 1.4,
                                          pivot: .bottom) else {
            return []
        }
        return [.model(crown, transform: t3D, occludesWithHead: true,
                       fallback: .sprite(flat, transform: t2D))]
    }
}
```

## Không gian và camera

`FaceSpaceCamera` dựng camera perspective FOV ngang 60°, khớp
`FilterContext.placement3D`. Model được chuẩn hoá **khoảng cách hai mắt = 1
đơn vị**; `FilterTransform3D.scale` là số mét trên một đơn vị.

`HeadOccluder` dùng ellipsoid ghi depth để che temple/gọng nằm sau đầu. Đây là
ước lượng từ Vision, không phải mesh đầu thật.

## Giới hạn

- `RealityRenderer` yêu cầu main actor; renderer chuyển frame từ pipeline queue
  sang main và chờ GPU hoàn tất. Đo fps/CPU trước khi bật 3D ở app thời gian thực.
- Model sinh bằng code cho kính/râu built-in; caller có thể dùng USDZ qua
  `FilterAsset.model(named:in:)` hoặc `FilterAsset.file(url)`.
- Máy dưới iOS 18 tự dùng fallback 2D, không có lỗi.
