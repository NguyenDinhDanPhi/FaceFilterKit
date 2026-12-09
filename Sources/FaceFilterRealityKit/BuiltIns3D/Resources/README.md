# 3D resources

Kính và râu built-in được **sinh bằng code** trong `BuiltIn3DModels.swift`
(`MeshResource.generateBox`/`generateSphere`), không cần file USDZ.

Caller có thể dùng model riêng qua `FilterAsset.model(named:in:)` (usdz/reality
trong bundle) hoặc `FilterAsset.file(url)`.
