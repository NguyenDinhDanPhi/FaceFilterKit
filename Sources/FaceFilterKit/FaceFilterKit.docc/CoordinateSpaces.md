# Không gian tọa độ

## Frame pixel space

Toàn bộ landmark, anchor và `FilterLayer` dùng **pixel của frame**, gốc trên-trái,
`y` hướng xuống. Đây là không gian duy nhất filter cần biết.

## Offset của placement

`FilterContext.placement(offset:)` nhận offset theo **trục của mặt**:

- `dx > 0`: sang phải ảnh.
- `dy > 0`: lên trên đầu.

Khi mặt có khối đầu (`face.head`), offset được cộng trên mặt phẳng của đầu (đơn
vị IPD) rồi chiếu xuống ảnh, nên tự co theo yaw và xoay theo đầu. Xem
<doc:HeadModel>. Khi không có khối đầu, package đổi sang pixel và xoay theo roll:

```text
p = anchor + R(roll) × (dx, -dy) × faceScale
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
frame pixel space và tính roll từ đường nối hai mắt. Sau đó `HeadModelFitter`
ghi đè roll/yaw/pitch bằng góc của khối đầu đã khớp.

## Không gian đầu

`HeadModel` dùng đơn vị IPD (63 mm), gốc ở giữa hai con ngươi, `x` sang phải
ảnh, `y` lên, `z` hướng về camera. `FaceCamera` là camera pinhole có FOV ngang
60°, nhìn theo -Z; renderer 3D dùng chung camera này.
