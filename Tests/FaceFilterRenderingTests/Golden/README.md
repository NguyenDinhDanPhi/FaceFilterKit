# Golden tests

Renderer test trong target này dùng **pixel assertion** trên buffer output thay
cho ảnh golden nhị phân:

- sprite đặt đúng tâm/scale,
- xoay đúng chiều (roll dương = kim đồng hồ),
- mirror, opacity, z-order,
- `.model` dùng fallback 2D,
- custom layer Core Image,
- pool hết buffer thì trả `nil`.

Cách này tránh lệch màu/bit-depth giữa máy dev và CI. Khi thêm asset có chi tiết
cao hơn, có thể bổ sung ảnh golden PNG với ngưỡng sai số ghi trong test.
