# Quyền

Package không tự hiện alert nếu caller không yêu cầu. App cần khai báo:

- `NSCameraUsageDescription` cho camera.
- `NSMicrophoneUsageDescription` khi `recordsAudio = true`.
- `NSPhotoLibraryAddUsageDescription` nếu app tự lưu ảnh/video.

## Session

Mặc định `start()` **không** xin quyền; caller xin trước:

```swift
if await CameraAuthorization.requestCamera() {
    await session.start()
}
```

Hoặc đặt `Configuration.requestsPermissionOnStart = true` để session tự xin.

## Trạng thái

`CameraAuthorization.cameraStatus` và `.microphoneStatus` trả
`authorized/denied/restricted/notDetermined`. Nếu bị từ chối, session chuyển
`.failed(FaceFilterError(.cameraPermissionDenied))`.

Simulator không có camera; camera preview sẽ fail với `.cameraUnavailable`.
