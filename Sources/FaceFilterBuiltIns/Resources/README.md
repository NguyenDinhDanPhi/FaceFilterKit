# Built-in assets

Ảnh PNG có alpha cho filter 2D built-in:

| File | Kích thước | Dùng cho |
|---|---|---|
| `glasses.png` | 600×240 | `GlassesFilter`, preset `.eyes` (aspect 2.5) |
| `mustache.png` | 1400×522 | `MustacheFilter`, preset `.upperLip` (aspect ≈2.68) |

Quy ước khung ảnh:
- Kính: tâm hai tròng nằm trên đường ngang giữa ảnh, hai tròng đối xứng.
- Râu: crop sát mép râu, giữ alpha; mép trên là phần tiếp giáp môi trên.

Thay asset bằng ảnh thiết kế mới miễn giữ alpha và tỉ lệ tương ứng; filter tự lấy
tỉ lệ từ kích thước ảnh.
