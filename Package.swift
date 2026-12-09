// swift-tools-version: 5.9
// FaceFilterKit — face-tracking AR filter pipeline for iOS.
// See docs/FaceFilterKit_Plan_2026-12-04.md for the architecture.

import PackageDescription

/// Swift 5.9 chưa có Swift 6 language mode → bật kiểm tra concurrency đầy đủ bằng flag.
let strictConcurrency: [SwiftSetting] = [
    .enableExperimentalFeature("StrictConcurrency")
]

let package = Package(
    name: "FaceFilterKit",
    defaultLocalization: "en",
    // macOS chỉ để `swift test` chạy Core/Tracking/Rendering nhanh trên máy dev và CI.
    // Các file dùng UIKit/AVCapture/ARKit được bọc trong `#if os(iOS)`.
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [
        .library(name: "FaceFilterKit", targets: ["FaceFilterKit"]),
        .library(name: "FaceFilterCore", targets: ["FaceFilterCore"]),
        .library(name: "FaceFilterTracking", targets: ["FaceFilterTracking"]),
        .library(name: "FaceFilterCamera", targets: ["FaceFilterCamera"]),
        .library(name: "FaceFilterRendering", targets: ["FaceFilterRendering"]),
        .library(name: "FaceFilterBuiltIns", targets: ["FaceFilterBuiltIns"]),
        .library(name: "FaceFilterUI", targets: ["FaceFilterUI"]),
        .library(name: "FaceFilterARKit", targets: ["FaceFilterARKit"]),
        .library(name: "FaceFilterRealityKit", targets: ["FaceFilterRealityKit"]),
        .library(name: "FaceFilterTesting", targets: ["FaceFilterTesting"]),
    ],
    targets: [
        .target(name: "FaceFilterCore", swiftSettings: strictConcurrency),
        .target(name: "FaceFilterTracking", dependencies: ["FaceFilterCore"], swiftSettings: strictConcurrency),
        .target(name: "FaceFilterCamera", dependencies: ["FaceFilterCore"], swiftSettings: strictConcurrency),
        .target(name: "FaceFilterRendering", dependencies: ["FaceFilterCore"], swiftSettings: strictConcurrency),
        .target(name: "FaceFilterBuiltIns", dependencies: ["FaceFilterCore"],
                resources: [.process("Resources")], swiftSettings: strictConcurrency),
        .target(name: "FaceFilterUI", dependencies: ["FaceFilterCore"], swiftSettings: strictConcurrency),
        .target(name: "FaceFilterKit",
                dependencies: ["FaceFilterCore", "FaceFilterTracking", "FaceFilterCamera",
                               "FaceFilterRendering", "FaceFilterBuiltIns", "FaceFilterUI",
                               "FaceFilterRealityKit"],
                swiftSettings: strictConcurrency),
        .target(name: "FaceFilterARKit", dependencies: ["FaceFilterCore"], swiftSettings: strictConcurrency),
        // Target vẫn theo platform iOS 15 của package; API bên trong gắn @available(iOS 18, *).
        .target(name: "FaceFilterRealityKit", dependencies: ["FaceFilterCore", "FaceFilterRendering", "FaceFilterBuiltIns"],
                resources: [.process("BuiltIns3D/Resources")], swiftSettings: strictConcurrency),
        .target(name: "FaceFilterTesting", dependencies: ["FaceFilterCore"], swiftSettings: strictConcurrency),

        .testTarget(name: "FaceFilterCoreTests", dependencies: ["FaceFilterCore", "FaceFilterTesting"]),
        .testTarget(name: "FaceFilterTrackingTests", dependencies: ["FaceFilterTracking", "FaceFilterTesting"],
                    resources: [.copy("Fixtures")]),
        .testTarget(name: "FaceFilterRenderingTests", dependencies: ["FaceFilterRendering", "FaceFilterTesting"],
                    resources: [.copy("Golden")]),
        .testTarget(name: "FaceFilterBuiltInsTests", dependencies: ["FaceFilterBuiltIns", "FaceFilterRendering", "FaceFilterTesting"]),
        .testTarget(name: "FaceFilterCameraTests", dependencies: ["FaceFilterCamera", "FaceFilterTesting"]),
        .testTarget(name: "FaceFilterKitTests", dependencies: ["FaceFilterKit", "FaceFilterTesting"]),
        .testTarget(name: "FaceFilterRealityKitTests", dependencies: ["FaceFilterRealityKit", "FaceFilterTesting"]),
    ]
)
