# Không gian tọa độ

## Frame pixel space

Toàn bộ landmark, anchor và `FilterLayer` dùng **pixel của frame**, gốc trên-trái,
`y` hướng xuống. Đây là không gian duy nhất filter cần biết.

## Offset của placement

`FilterContext.placement(offset:)` nhận offset theo **trục của mặt**:

- `dx > 0`: sang phải ảnh.
- `dy > 0`: lên trên đầu.

Package tự đổi sang pixel và xoay theo roll:

```text
p = anchor + R(roll) × (dx, -dy) × eyeDistance
```

## View space

`ViewMapping` đổi frame → view với `.fill`/`.fit` và mirror khi preview camera
trước:

```swift
let mapping = ViewMapping(frameSize: frameSize,
                          viewSize: view.bounds.size,
                          mode: .fill,
                          mirrored: true)
let pointInView = mapping.point(landmark)
```

## Core Image

`FilterTransform.center` vẫn ở frame pixel space. `SpriteCompositor` đổi sang
Core Image (gốc dưới-trái) và đảo dấu rotation để roll dương vẫn là chiều kim
đồng hồ trên ảnh.

## Vision

Vision trả tọa độ chuẩn hoá gốc dưới-trái. `VisionLandmarkMapper` lật `y` sang
frame pixel space và tính roll từ đường nối hai mắt.
