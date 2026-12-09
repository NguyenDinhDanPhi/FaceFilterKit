# Khối đầu 3D

Filter bám đúng kích thước và vị trí khi quay đầu nghiêng.

## Vì sao cần

Vision chỉ cho landmark 2D. Khoảng cách hai mắt trên ảnh co theo cos(yaw):
quay đầu 60° thì nó còn một nửa. Nếu kích thước và offset tính theo khoảng
cách này, filter sẽ nhỏ lại và trôi khi nghiêng. Roll tính từ hai mắt cũng
lệch, vì Vision phải đoán vị trí mắt phía xa.

## Cách làm

Mỗi frame, `HeadModelFitter` khớp một **khối đầu 3D cứng** (`HeadModel`, đơn vị
= khoảng cách hai con ngươi, 63 mm) vào landmark bằng PnP (Levenberg–Marquardt):

- Landmark phía xa, khuất sau mũi, bị giảm trọng số theo pháp tuyến.
- Hướng đầu được kéo nhẹ về góc Vision và về frame trước, nên không bị lật
  nghiệm khi nghiêng mạnh.
- Lúc nhìn thẳng, hình dạng khối đầu được hiệu chỉnh nhẹ theo từng người.

Kết quả là `FaceObservation.head` (`HeadPose`: xoay, vị trí theo mét, camera).
Pipeline làm mượt head pose bằng One Euro rồi mới đưa xuống filter.

Khuôn mặt chuẩn là số đo nhân trắc trung bình của người lớn, gõ tay; không lấy
từ model ngoài nào.

## Filter dùng như thế nào

Bạn không cần làm gì thêm:

- `face.faceScale` là số pixel cho 1 IPD, tính từ khối đầu, nên không co khi
  quay đầu. `FilterSize.eyeDistance(_:)` dùng giá trị này.
- Anchor có tên (`.eyesCenter`, `.noseTip`, `.headTop`…) là điểm 3D trên khối
  đầu, được chiếu xuống ảnh.
- Offset `dx`/`dy` được cộng trên mặt phẳng của đầu.
- `.followRoll` dùng hướng "lên" của đầu sau khi chiếu.
- `yawPerspective` chiếu 4 góc sticker theo mặt phẳng đầu (perspective thật). Các
  preset dán lên mặt đều bật sẵn; riêng `.aboveHead` thì sticker luôn quay
  thẳng về camera.
- `FilterContext.placement3D` gắn model 3D cứng vào khối đầu, và head occluder
  có đúng kích thước đầu thật.

Anchor mới: `.headTop` (đỉnh đầu, lùi về sau trán), `.headCenter`, `.leftEar`,
`.rightEar`. Muốn tự định nghĩa một điểm 3D trên đầu:

```swift
let crown = FaceAnchor.head(id: "crown", SIMD3<Float>(0, 1.9, -1.2))
```

## Khi không có khối đầu

Khi có dưới 6 landmark khớp được, khi sai số khớp lớn, hoặc khi tắt bằng
`FaceFilterSessionConfiguration(headModel: .disabled)`, `head` sẽ là `nil`.
Lúc đó mọi API quay về toán 2D (khoảng cách hai mắt, roll).

## Giới hạn

- Ổn định tới khoảng 60–70° yaw. Gần 90°, Vision mất landmark.
- Vision chạy 15–30 Hz, nên khi quay đầu rất nhanh vẫn có độ trễ nhỏ.
- Khối đầu là hình trung bình. `headTop` là đỉnh hộp sọ, chưa tính tóc: mũ cần
  `offset(dy:)` khoảng 0.6–0.8 để ngồi trên tóc.
