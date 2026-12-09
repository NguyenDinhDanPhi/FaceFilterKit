# Sticker và JSON

`StickerFilter` khai báo filter 2D bằng config. Không cần code render.

## JSON đầy đủ

```json
{
  "id": "bunny-ears",
  "displayName": "Tai thỏ",
  "asset": { "bundle": "main", "name": "bunny_ears" },
  "placement": {
    "preset": "aboveHead",
    "width": 3.0,
    "offset": { "dx": 0, "dy": 0.6 },
    "pivot": "bottom",
    "rotation": "followRoll",
    "yawPerspective": false,
    "mirrorsSecond": true
  },
  "opacity": 1,
  "zIndex": 0,
  "aspectRatio": 1.5
}
```

- `asset`: `{ "name", "bundle" }` hoặc `{ "url": "file:///..." }`.
- `placement`: tên preset (`aboveHead`, `eyes`, `upperLip`, `nose`, `cheeks`,
  `chin`) hoặc object có preset/override.
- `width`: số = bội số eye distance, hoặc `{ "faceWidth": 0.4 }`,
  `{ "points": 120 }`.
- `pivot`: `center`, `top`, `bottom`, `leading`, `trailing`.
- `aspectRatio`: tỉ lệ ảnh; nên đặt để khỏi méo.

## Preset

`.aboveHead` đặt đáy ảnh ở đỉnh đầu (`headTop`, lùi về sau trán như đầu thật).
Đỉnh đầu là đỉnh hộp sọ, chưa tính tóc, nên thường cần `dy` dương khoảng 0.6–0.8 để sticker ngồi trên tóc. `.eyes` đặt quanh hai mắt, `.upperLip`
trên môi, `.cheeks` vẽ hai bên và mirror ảnh thứ hai. Các preset dán lên mặt
bật `yawPerspective`, nên co theo phối cảnh khi quay đầu.

Anchor dùng được trong JSON: `eyesCenter`, `forehead`, `noseTip`, `upperLip`,
`mouthCenter`, `chin`, `headTop`, `leftEar`, `rightEar`, `leftCheek`,
`rightCheek`, `cheeks`.

## Decode có thông báo lỗi

```swift
do {
    let filter = try StickerFilter(jsonAt: url)
    try registry.register(filter)
} catch let error as FaceFilterError {
    print(error.message) // ví dụ: thiếu key 'asset' tại placement...
}
```

`StickerFilter.Configuration.decode(from:)` và `.load(from:)` kiểm tra asset,
opacity, aspectRatio và báo lỗi kèm coding path.
