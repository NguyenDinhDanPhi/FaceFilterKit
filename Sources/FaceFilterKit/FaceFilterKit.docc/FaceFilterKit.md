# ``FaceFilterKit``

Thư viện filter AR gắn lên khuôn mặt cho iOS: Vision tracking, renderer 2D
Core Image, preview camera, chụp ảnh và quay video.

## Overview

Pipeline chạy trên serial queue của caller:

```text
VideoFrame → tracking → FaceID → smoothing → presence → filters → render → sinks
```

Filter không tự vẽ. Nó trả về `FilterLayer`; renderer quyết định vẽ sprite 2D,
model 3D hoặc fallback.

## Topics

### Bắt đầu

- <doc:GettingStarted>

### Khái niệm

- <doc:CoordinateSpaces>
- <doc:HeadModel>
- <doc:CustomFilters>
- <doc:StickerPlacement>
- <doc:ThreeD>

### Vận hành

- <doc:Permissions>
- <doc:Performance>
