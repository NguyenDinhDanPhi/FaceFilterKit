# Vision face tracking

Cách `FaceFilterTracking` đổi kết quả Vision sang model của FaceFilterKit.

## Không gian tọa độ

Vision trả điểm chuẩn hoá với gốc **dưới-trái**, y hướng lên. Toàn bộ pipeline
làm việc trong **frame pixel space**: gốc trên-trái, y hướng xuống, đơn vị pixel.
`VisionLandmarkMapper` thực hiện phép đổi:

```
x = x_vision * width
y = height - y_vision * height
```

Bounding box của `VNFaceObservation` cũng được lật theo cùng quy ước.

## Quy ước dấu của pose

- `roll`: tính từ đường nối hai con ngươi (trái → phải). Dương = mặt xoay theo
  chiều kim đồng hồ trên ảnh.
- `yaw`: giữ dấu của Vision. Dương = mặt quay sang phải ảnh.
- `pitch`: đảo dấu của Vision (Vision dương = cúi xuống). Dương = mặt ngẩng lên.

Khi không có landmark mắt, mapper fallback về `-roll` của Vision (Vision dương =
ngược chiều kim đồng hồ).

## Ảnh tĩnh

`VisionFaceTrackingProvider.detect(in:)` chạy Vision trên ảnh đã ở hướng `.up`
và trả `FaceObservation` với `FaceID` tạm. Không dùng state của luồng video.

## Giới hạn trên simulator

Vision face landmarks không tạo được inference context trên iOS Simulator.
Test của package chạy Vision trên macOS; app demo dùng landmark mẫu cho ảnh mẫu
trên simulator và gọi Vision thật trên thiết bị.
