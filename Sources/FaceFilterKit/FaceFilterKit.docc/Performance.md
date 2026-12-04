# Hiệu năng

## Signposts

Pipeline phát `os_signpost` với các interval:

- `PipelineProcess`
- `Tracking`
- `Smoothing`
- `Filters`
- `Render`
- `VisionDetect` / `VisionDetectImage`

Dùng Instruments (Points of Interest) để xem từng bước.

## Metrics

`FaceFilterPipeline.metrics` có thời gian từng bước của frame gần nhất và
`processedFrames`/`renderedFrames`. Session expose `pipelineMetrics` cho HUD.

## Detection cadence

Vision detect 1/N frame. `VisionFaceTrackingProvider` tự chỉnh N:

- Detect chậm hơn ~60% ngân sách frame → tăng N.
- Detect nhanh → giảm N.
- `thermalState` serious → tối thiểu 2; critical → tối đa.
- Giới hạn bằng `minimumFramesPerDetection`/`maximumFramesPerDetection`.

`framesPerDetection` ban đầu là 2; đặt 1 nếu cần bám nhanh hơn và CPU cho phép.

## Nhiều mặt

`maximumFaces > 1` cho Vision detect nhiều mặt; matcher/smoother/presence tách
state theo `FaceID`. Đổi runtime bằng `FaceFilterSession.setMaximumFaces(_:)`.
