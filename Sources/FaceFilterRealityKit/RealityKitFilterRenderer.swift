//
//  RealityKitFilterRenderer.swift
//  FaceFilterRealityKit
//

#if os(iOS)
import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import Metal
import RealityKit
import FaceFilterCore
import FaceFilterRendering

/// Renderer 3D dùng `RealityRenderer` (iOS 18+).
///
/// Vẽ các layer `.model3D` vào một texture trong suốt, ghép lên frame, rồi ghép
/// tiếp các layer 2D bằng `SpriteCompositor`. Không sửa buffer vào.
@available(iOS 18, *)
public final class RealityKitFilterRenderer: FaceFilterRenderer, @unchecked Sendable {

    public enum Lighting: Sendable, Equatable {
        /// Không đèn, không IBL. Vật liệu PBR sẽ tối; chỉ hợp với `UnlitMaterial`.
        case none
        /// IBL studio sinh bằng code + một đèn key từ trên-trái-trước.
        case imageBasedDefault
    }

    public struct Configuration: Sendable, Equatable {
        public var lighting: Lighting
        public var antialiasing: Bool

        public init(lighting: Lighting = .imageBasedDefault, antialiasing: Bool = true) {
            self.lighting = lighting
            self.antialiasing = antialiasing
        }
    }

    public let configuration: Configuration
    public let supportedLayerKinds: Set<FilterLayer.Kind> = [.model3D, .sprite, .custom]

    private let device: MTLDevice
    private let realityRenderer: RealityRenderer
    private let sceneRoot = Entity()
    private let modelRoot = Entity()
    private let cameraEntity: PerspectiveCamera
    private let camera = FaceSpaceCamera()
    private let modelCache = ModelCache()
    private let imageCache: AssetImageCache
    private let ciContext: CIContext
    private let pool: PixelBufferPool

    private var overlayTexture: MTLTexture?
    private var overlayWidth = 0
    private var overlayHeight = 0

    @MainActor
    public init(configuration: Configuration = .init()) throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw FaceFilterError(.unsupported, "Không có Metal device cho renderer 3D")
        }

        let realityRenderer: RealityRenderer
        do {
            realityRenderer = try RealityRenderer()
        } catch {
            throw FaceFilterError(.unsupported,
                                  "Không tạo được RealityRenderer: \(error.localizedDescription)")
        }

        self.device = device
        self.realityRenderer = realityRenderer
        self.configuration = configuration
        self.imageCache = AssetImageCache(countLimit: 32)
        self.ciContext = CIContext(options: [.cacheIntermediates: false])
        self.pool = PixelBufferPool(maximumBufferCount: 4, minimumBufferCount: 2)
        self.cameraEntity = PerspectiveCamera()

        cameraEntity.camera = PerspectiveCameraComponent(near: 0.01,
                                                         far: 20,
                                                         fieldOfViewInDegrees: 60,
                                                         fieldOfViewOrientation: .horizontal)
        realityRenderer.cameraSettings.isToneMappingEnabled = false
        realityRenderer.cameraSettings.colorBackground = .color(
            CGColor(red: 0, green: 0, blue: 0, alpha: 0)
        )
        realityRenderer.cameraSettings.antialiasing = configuration.antialiasing ? .multisample4X : .none
        realityRenderer.lighting.intensityExponent = 0
        if configuration.lighting == .imageBasedDefault {
            // IBL 8-bit tối hơn HDR thật; +1.5 stop để vùng tối không bị đen kịt.
            realityRenderer.lighting.intensityExponent = 1.5
            do {
                realityRenderer.lighting.resource = try StudioEnvironment.resource()
            } catch {
                // Thiếu IBL thì vẫn còn đèn key, chỉ mất phản chiếu.
                FaceFilterLog.warning("Không tạo được IBL: \(error)")
            }
            let light = DirectionalLight()
            light.light.__color = CGColor(gray: 1, alpha: 1)
            light.light.intensity = 10_000
            // Chiếu từ trên-trái, hơi về phía camera, để mặt trước và cạnh trên có khối.
            light.look(at: SIMD3<Float>(0, 0, -1),
                       from: SIMD3<Float>(-0.6, 1.0, 0.4),
                       relativeTo: nil,
                       forward: .negativeZ)
            sceneRoot.addChild(light)
        }
        sceneRoot.addChild(cameraEntity)
        sceneRoot.addChild(modelRoot)
        realityRenderer.entities.append(sceneRoot)
        realityRenderer.activeCamera = cameraEntity
    }

    public func preload(_ assets: [FilterAsset]) async throws {
        let models = assets.filter(ModelCache.isModel)
        let images = assets.filter { !ModelCache.isModel($0) }
        if !images.isEmpty {
            try imageCache.preload(images)
        }
        if !models.isEmpty {
            try await MainActor.run {
                try modelCache.preload(models)
            }
        }
    }

    public func render(_ layers: [FilterLayer], onto frame: VideoFrame) throws -> VideoFrame {
        let width = Int(frame.size.width.rounded())
        let height = Int(frame.size.height.rounded())
        guard width > 0, height > 0 else {
            throw FaceFilterError(.renderFailed, "Frame không có kích thước hợp lệ")
        }

        let ordered = Self.stableSorted(layers)
        let modelLayers = ordered.filter { $0.kind == .model3D }
        let spriteLayers = ordered.filter { $0.kind != .model3D }

        let scene = try Self.mainActorSync {
            try render3D(models: modelLayers, frameSize: frame.size)
        }

        var items = try make2DItems(from: spriteLayers)
        items.append(contentsOf: try make2DItems(from: scene.fallbacks))
        guard scene.overlay != nil || !items.isEmpty else { return frame }

        let base = CIImage(cvPixelBuffer: frame.pixelBuffer)
        var output = base
        if let overlay = scene.overlay {
            output = overlay.composited(over: output).cropped(to: base.extent)
        }
        if !items.isEmpty {
            output = SpriteCompositor.composite(output, items: items)
        }

        guard let buffer = pool.makeBuffer(width: width, height: height) else {
            throw FaceFilterError(.renderFailed, "Pool pixel buffer đã đầy")
        }
        ciContext.render(output,
                         to: buffer,
                         bounds: CGRect(x: 0, y: 0, width: width, height: height),
                         colorSpace: CGColorSpaceCreateDeviceRGB())

        return VideoFrame(pixelBuffer: buffer,
                          timestamp: frame.timestamp,
                          orientation: frame.orientation,
                          cameraPosition: frame.cameraPosition)
    }

    // MARK: - 3D

    @MainActor
    private func render3D(models: [FilterLayer],
                          frameSize: CGSize) throws -> (overlay: CIImage?, fallbacks: [FilterLayer]) {
        guard !models.isEmpty else { return (nil, []) }

        modelRoot.children.removeAll()
        var fallbacks: [FilterLayer] = []
        var addedModel = false

        for layer in models {
            guard let asset = layer.asset, let transform = layer.transform3D else {
                if let fallback = layer.fallback { fallbacks.append(fallback) }
                continue
            }

            do {
                let instance = try modelCache.instance(for: asset)
                Self.applyOpacity(layer.opacity, to: instance)
                let matrix = camera.transform(anchorPoint: transform.anchorPoint,
                                              depth: transform.depth,
                                              orientation: transform.orientation,
                                              scale: transform.scale,
                                              frameSize: frameSize)
                instance.transform = Transform(matrix: matrix)
                modelRoot.addChild(instance)
                addedModel = true

                if layer.occludesWithHead {
                    let occluder = HeadOccluder.make(for: transform,
                                                     frameSize: frameSize,
                                                     camera: camera)
                    modelRoot.addChild(occluder)
                }
            } catch {
                FaceFilterLog.error("Không nạp được model 3D '\(asset.id)': \(error)")
                if let fallback = layer.fallback { fallbacks.append(fallback) }
            }
        }

        guard addedModel else { return (nil, fallbacks) }

        let texture = ensureOverlayTexture(width: Int(frameSize.width.rounded()),
                                           height: Int(frameSize.height.rounded()))
        let output = try RealityRenderer.CameraOutput(
            .singleProjection(colorTexture: texture)
        )
        let completion = DispatchSemaphore(value: 0)
        try realityRenderer.updateAndRender(deltaTime: 1.0 / 30.0,
                                            cameraOutput: output,
                                            onComplete: { _ in completion.signal() })
        _ = completion.wait(timeout: .now() + 2)

        guard let rawImage = CIImage(mtlTexture: texture,
                                     options: [.colorSpace: CGColorSpaceCreateDeviceRGB()]) else {
            return (nil, fallbacks)
        }
        let image = rawImage.transformed(
            by: CGAffineTransform(scaleX: 1, y: -1)
                .concatenating(CGAffineTransform(translationX: 0,
                                                 y: CGFloat(overlayHeight)))
        )
        return (image, fallbacks)
    }

    @MainActor
    private func ensureOverlayTexture(width: Int, height: Int) -> MTLTexture {
        if let texture = overlayTexture, overlayWidth == width, overlayHeight == height {
            return texture
        }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        let texture = device.makeTexture(descriptor: descriptor)!
        overlayTexture = texture
        overlayWidth = width
        overlayHeight = height
        return texture
    }

    @MainActor
    private static func applyOpacity(_ opacity: Float, to entity: Entity) {
        let value = min(max(opacity, 0), 1)
        if var model = entity.components[ModelComponent.self] {
            model.materials = model.materials.map { material in
                if var unlit = material as? UnlitMaterial {
                    let color = unlit.color.__tint
                    unlit.color.__tint = color.copy(alpha: color.alpha * CGFloat(value)) ?? color
                    unlit.__usesTransparency = value < 0.999 || color.alpha < 0.999
                    return unlit
                }
                if var pbr = material as? PhysicallyBasedMaterial {
                    // Nhân opacity của layer với opacity gốc của vật liệu (tròng kính...).
                    var base = PhysicallyBasedMaterial.Opacity(scale: 1)
                    if case let .transparent(opacity) = pbr.blending {
                        base = opacity
                    }
                    let combined = base.scale * value
                    if combined < 0.999 || base.texture != nil {
                        pbr.blending = .transparent(
                            opacity: .init(scale: combined, texture: base.texture)
                        )
                    }
                    return pbr
                }
                return material
            }
            entity.components[ModelComponent.self] = model
        }
        for child in entity.children {
            applyOpacity(value, to: child)
        }
    }

    // MARK: - 2D

    private func make2DItems(from layers: [FilterLayer]) throws -> [SpriteCompositor.Item] {
        var items: [SpriteCompositor.Item] = []
        for layer in layers {
            switch layer.kind {
            case .sprite:
                guard let asset = layer.asset, let transform = layer.transform else { continue }
                items.append(SpriteCompositor.Item(image: try imageCache.image(for: asset),
                                                   transform: transform,
                                                   opacity: layer.opacity))

            case .custom:
                guard let content = layer.content as? CoreImageLayerContent else {
                    FaceFilterLog.warning("RealityKitFilterRenderer bỏ qua custom content không phải CoreImageLayerContent")
                    continue
                }
                items.append(SpriteCompositor.Item(image: content.image,
                                                   transform: content.transform,
                                                   opacity: layer.opacity))

            case .model3D:
                guard let fallback = layer.fallback else { continue }
                if let asset = fallback.asset, let transform = fallback.transform {
                    items.append(SpriteCompositor.Item(image: try imageCache.image(for: asset),
                                                       transform: transform,
                                                       opacity: layer.opacity * fallback.opacity))
                } else if let content = fallback.content as? CoreImageLayerContent {
                    items.append(SpriteCompositor.Item(image: content.image,
                                                       transform: content.transform,
                                                       opacity: layer.opacity * fallback.opacity))
                }

            default:
                continue
            }
        }
        return items
    }

    private static func stableSorted(_ layers: [FilterLayer]) -> [FilterLayer] {
        layers.enumerated()
            .sorted { lhs, rhs in
                if lhs.element.zIndex != rhs.element.zIndex {
                    return lhs.element.zIndex < rhs.element.zIndex
                }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    private static func mainActorSync<T>(_ body: @MainActor () throws -> T) rethrows -> T {
        if Thread.isMainThread {
            return try MainActor.assumeIsolated(body)
        }
        return try DispatchQueue.main.sync {
            try MainActor.assumeIsolated(body)
        }
    }
}
#endif
