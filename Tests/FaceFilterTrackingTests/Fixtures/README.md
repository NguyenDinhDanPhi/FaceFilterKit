# Fixtures

Ảnh dùng cho test Vision. Tất cả đều là public domain và đã được thu nhỏ để giữ
repo nhẹ; không dùng ảnh chưa rõ nguồn.

| File | Nội dung | Nguồn / giấy phép |
|---|---|---|
| `face_frontal.jpg` | Chân dung nam giới nhìn thẳng, 720×900 | Official White House portrait of Barack Obama, photo by Pete Souza. Public domain (U.S. Government work). [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:President_Barack_Obama.jpg) |
| `face_turned_left.jpg` | Mặt quay sang trái ảnh (3/4), 760×900 | *Girl with a Pearl Earring*, Johannes Vermeer, 1665. Public domain; faithful reproduction of a 2D public-domain artwork. [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:1665_Girl_with_a_Pearl_Earring.jpg) |
| `face_rolled.jpg` | `face_frontal.jpg` xoay 20° theo chiều kim đồng hồ để test roll, 984×1092 | Derivative of `face_frontal.jpg` (cùng giấy phép). |

Ghi chú:
- `face_frontal.jpg` dùng cho test roll ≈ 0 và yaw ≈ 0.
- `face_turned_left.jpg` dùng cho test dấu yaw (Vision trả yaw âm cho mặt quay
  sang trái ảnh).
- `face_rolled.jpg` dùng cho test roll tính từ đường nối hai mắt.
- Ảnh không có mặt được tạo bằng Core Graphics trong test, không cần fixture.
