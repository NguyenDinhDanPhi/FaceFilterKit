# Custom filter

Conform `FaceFilter` và trả về layer. Filter không tự vẽ.

```swift
struct HatFilter: FaceFilter {
    let id: FaceFilterID = "com.example.hat"
    private let hat = FilterAsset.image(named: "hat", in: .main)

    var assets: [FilterAsset] { [hat] }

    func layers(for face: FaceObservation, in context: FilterContext) -> [FilterLayer] {
        guard let transform = context.placement(
            at: .forehead,
            on: face,
            width: .eyeDistance(2.8),
            aspectRatio: 1.2,
            offset: CGVector(dx: 0, dy: 0.9)
        ) else { return [] }

        return [.sprite(hat, transform: transform, opacity: face.presence)]
    }
}
```

## Quy tắc

- `layers(for:in:)` được gọi mỗi mặt, mỗi frame, trên queue pipeline. Không chặn.
- Dùng `face.presence` cho fade-in/out.
- Layer có `zIndex` lớn hơn nằm trên; cùng `zIndex` giữ thứ tự filter.
- `assets` chỉ là gợi ý preload; renderer vẫn cache theo `FilterAsset.id`.
- Escape hatch: `FilterLayer.custom(CoreImageLayerContent(...))` cho hiệu ứng
  Core Image riêng.
