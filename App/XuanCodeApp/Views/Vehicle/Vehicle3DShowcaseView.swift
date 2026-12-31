import Combine
import QuartzCore
import RealityKit
import SwiftUI
import UIKit
import simd

/// 3D 车辆模型加载状态。
enum VehicleModelLoadState: Equatable {
    case loading
    case loadedUSDZ
    case fallbackProcedural(String)

    var isFallback: Bool {
        if case .fallbackProcedural = self { return true }
        return false
    }
}

/// 相机聚焦请求。
struct CameraFocusRequest: Equatable {
    let id: Int
    let yaw: Float
    let pitch: Float
    let distance: Float?
}

/// 投影后的 2D 热点与后视镜锚点存储（SwiftUI 视觉层不接收点击，绝对不挡拖动旋转）。
@MainActor
final class HotspotProjectionStore: ObservableObject {
    struct ProjectedHotspot: Equatable {
        let kind: VehicleHotspotKind
        let point: CGPoint
        let isFrontFacing: Bool
        let distanceToCamera: Float
        let showLabel: Bool
        let labelAbove: Bool
    }

    @Published var points: [VehicleHotspotKind: ProjectedHotspot] = [:]
    @Published var isInteracting: Bool = false
    @Published var mirrorLeftPoint: CGPoint?
    @Published var mirrorRightPoint: CGPoint?

    func updateHotspots(
        _ newPoints: [VehicleHotspotKind: ProjectedHotspot],
        interacting: Bool,
        mirrorLeft: CGPoint?,
        mirrorRight: CGPoint?
    ) {
        if interacting != isInteracting {
            isInteracting = interacting
        }
        if mirrorLeft != mirrorLeftPoint {
            mirrorLeftPoint = mirrorLeft
        }
        if mirrorRight != mirrorRightPoint {
            mirrorRightPoint = mirrorRight
        }
        // 避免无意义的高频 SwiftUI 刷新
        var changed = newPoints.count != points.count
        if !changed {
            for (kind, value) in newPoints {
                guard let old = points[kind] else {
                    changed = true
                    break
                }
                if abs(old.point.x - value.point.x) > 0.75 ||
                    abs(old.point.y - value.point.y) > 0.75 ||
                    old.isFrontFacing != value.isFrontFacing ||
                    old.showLabel != value.showLabel ||
                    old.labelAbove != value.labelAbove {
                    changed = true
                    break
                }
            }
        }
        if changed {
            points = newPoints
        }
    }
}

/// 支持原始触摸回调与布局尺寸变更回调的 RealityKit 视图。
final class InteractiveVehicleARView: ARView {
    var onTouchChanged: ((Bool) -> Void)?
    var onLayoutBoundsChanged: ((CGSize) -> Void)?
    private var lastReportedSize: CGSize = .zero

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = bounds.size
        guard size.width > 10, size.height > 10 else { return }
        if abs(size.width - lastReportedSize.width) > 1.0 || abs(size.height - lastReportedSize.height) > 1.0 {
            lastReportedSize = size
            onLayoutBoundsChanged?(size)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        onTouchChanged?(true)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        if activeTouchCount(in: event) == 0 {
            onTouchChanged?(false)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        if activeTouchCount(in: event) == 0 {
            onTouchChanged?(false)
        }
    }

    private func activeTouchCount(in event: UIEvent?) -> Int {
        guard let allTouches = event?.allTouches else { return 0 }
        return allTouches.filter { $0.phase != .ended && $0.phase != .cancelled }.count
    }
}

/// 兼容 iOS 17 的 RealityKit 全屏影棚 3D 轿车展示容器。
struct Vehicle3DRealityRepresentable: UIViewRepresentable {
    let isDarkMode: Bool
    let resetToken: Int
    let hardwareState: VehicleHardwareDemoState
    let isActive: Bool
    let focusRequest: CameraFocusRequest?
    let focusedHotspot: VehicleHotspotKind?
    var forceProceduralFallback: Bool = false
    @ObservedObject var hotspotStore: HotspotProjectionStore
    @Binding var loadState: VehicleModelLoadState
    var onHotspotTapped: (VehicleHotspotKind) -> Void
    var onClearFocusedHotspot: (() -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> InteractiveVehicleARView {
        let arView = InteractiveVehicleARView(
            frame: .zero,
            cameraMode: .nonAR,
            automaticallyConfigureSession: false
        )
        arView.isMultipleTouchEnabled = true
        arView.renderOptions.insert(.disableMotionBlur)
        arView.renderOptions.insert(.disableDepthOfField)

        context.coordinator.setupScene(in: arView, isDarkMode: isDarkMode)
        context.coordinator.attachGestures(to: arView)
        context.coordinator.startRenderLoop(in: arView)
        context.coordinator.loadVehicleModel(forceFallback: forceProceduralFallback)
        return arView
    }

    func updateUIView(_ uiView: InteractiveVehicleARView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.updateAppearance(in: uiView, isDarkMode: isDarkMode)
        context.coordinator.applyHardwareState(hardwareState)
        context.coordinator.setActive(isActive, in: uiView)

        if context.coordinator.lastResetToken != resetToken {
            context.coordinator.lastResetToken = resetToken
            context.coordinator.requestResetCamera()
        }
        if context.coordinator.lastFocusRequestID != focusRequest?.id, let req = focusRequest {
            context.coordinator.lastFocusRequestID = req.id
            context.coordinator.focusCamera(req)
        }
        if context.coordinator.lastForceFallback != forceProceduralFallback {
            context.coordinator.lastForceFallback = forceProceduralFallback
            context.coordinator.loadVehicleModel(forceFallback: forceProceduralFallback)
        }
        if context.coordinator.lastFocusedHotspot != focusedHotspot {
            context.coordinator.lastFocusedHotspot = focusedHotspot
            context.coordinator.refreshHotspotProjection(in: uiView)
        }
    }

    static func dismantleUIView(_ uiView: InteractiveVehicleARView, coordinator: Coordinator) {
        coordinator.cleanup()
        uiView.onTouchChanged = nil
        uiView.onLayoutBoundsChanged = nil
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: Vehicle3DRealityRepresentable
        var lastResetToken: Int
        var lastFocusRequestID: Int?
        var lastForceFallback: Bool
        var lastFocusedHotspot: VehicleHotspotKind?

        private let cameraController = OrbitCameraController()
        private var lookTarget = SIMD3<Float>(0, 0.30, 0)
        private var currentExtents = SIMD3<Float>(1.02, 0.65, 2.35)

        private let worldAnchor = AnchorEntity(world: .zero)
        private let cameraEntity = PerspectiveCamera()
        private let modelContainer = Entity()
        private var floorEntity: Entity?
        private var shadowEntity: Entity?
        private var keyLight: DirectionalLight?
        private var fillLight: DirectionalLight?
        private var primaryRimLight: DirectionalLight?
        private var secondaryRimLight: DirectionalLight?
        private var frontOverheadSoftbox: PointLight?
        private var rearOverheadSoftbox: PointLight?
        private var frontAccentLight: PointLight?
        private var headlightBeamLeft: PointLight?
        private var headlightBeamRight: PointLight?
        private var brakeLightGlowLeft: PointLight?
        private var brakeLightGlowRight: PointLight?

        // 可动态调节材质/姿态的实体缓存
        private var paintEntities: [ModelEntity] = []
        private var headlightEntities: [(entity: ModelEntity, original: [any RealityKit.Material])] = []
        private var taillightEntities: [(entity: ModelEntity, original: [any RealityKit.Material])] = []
        private var mirrorLightEntities: [(entity: ModelEntity, original: [any RealityKit.Material])] = []
        private var mirrorPivotLeft: Entity?
        private var mirrorPivotRight: Entity?
        private var currentMirrorFoldAmount: Float = 0.0
        private var targetMirrorFoldAmount: Float = 0.0
        private var lastAppliedHardware: VehicleHardwareDemoState?
        private var isUSDZLoaded = false

        private var lastIsDarkMode: Bool?
        private var isSceneActive = true
        private var hasInstalledModel = false
        private var updateSubscription: Cancellable?
        private var cacheSubscription: AnyCancellable?
        private weak var hostedView: InteractiveVehicleARView?
        private var latestProjectedPoints: [VehicleHotspotKind: HotspotProjectionStore.ProjectedHotspot] = [:]

        // 来自 model-src/scene.gltf 节点分析的精确材质分类集合
        private static let paintNodeNames: Set<String> = [
            "Object_167", "Object_190", "Object_208", "Object_217",
            "Object_224", "Object_239", "Object_255", "Object_270",
            "Object_287", "Object_296", "Object_298", "Object_303"
        ]
        private static let headlightNodeNames: Set<String> = [
            "Object_394", "Object_395", "Object_397", "Object_399"
        ]
        private static let taillightNodeNames: Set<String> = [
            "Object_186", "Object_215", "Object_368", "Object_371",
            "Object_374", "Object_375", "Object_379", "Object_380",
            "Object_384", "Object_385", "Object_389", "Object_390",
            "Object_401", "Object_402", "Object_405", "Object_406",
            "Object_409"
        ]
        private static let mirrorTurnSignalNodeNames: Set<String> = [
            "Object_251", "Object_252", "Object_283", "Object_284"
        ]

        init(parent: Vehicle3DRealityRepresentable) {
            self.parent = parent
            self.lastResetToken = parent.resetToken
            self.lastFocusRequestID = parent.focusRequest?.id
            self.lastForceFallback = parent.forceProceduralFallback
            self.lastFocusedHotspot = parent.focusedHotspot
            self.isSceneActive = parent.isActive
        }

        func setupScene(in arView: InteractiveVehicleARView, isDarkMode: Bool) {
            hostedView = arView
            arView.onLayoutBoundsChanged = { [weak self] _ in
                guard let self else { return }
                if self.hasInstalledModel {
                    self.fitCamera(for: self.currentExtents)
                }
            }
            arView.scene.addAnchor(worldAnchor)

            cameraEntity.camera.fieldOfViewInDegrees = 36
            worldAnchor.addChild(cameraEntity)
            updateCameraTransform()

            // 七灯影棚布光（主光/补光/双轮廓背光/顶部柔光/前脸点光）
            let key = DirectionalLight()
            key.light.color = UIColor(red: 1.0, green: 0.99, blue: 0.97, alpha: 1.0)
            key.shadow = DirectionalLightComponent.Shadow(maximumDistance: 9.0, depthBias: 1.5)
            key.look(at: .zero, from: SIMD3<Float>(2.9, 4.8, 3.6), relativeTo: nil)
            worldAnchor.addChild(key)
            keyLight = key

            let fill = DirectionalLight()
            fill.light.color = UIColor(red: 0.86, green: 0.92, blue: 1.0, alpha: 1.0)
            fill.look(at: .zero, from: SIMD3<Float>(-3.9, 2.5, 2.8), relativeTo: nil)
            worldAnchor.addChild(fill)
            fillLight = fill

            let primaryRim = DirectionalLight()
            primaryRim.light.color = UIColor(red: 0.78, green: 0.88, blue: 1.0, alpha: 1.0)
            primaryRim.look(at: .zero, from: SIMD3<Float>(3.0, 2.8, -4.2), relativeTo: nil)
            worldAnchor.addChild(primaryRim)
            primaryRimLight = primaryRim

            let secondaryRim = DirectionalLight()
            secondaryRim.light.color = UIColor(red: 0.86, green: 0.93, blue: 1.0, alpha: 1.0)
            secondaryRim.look(at: .zero, from: SIMD3<Float>(-3.2, 2.3, -3.6), relativeTo: nil)
            worldAnchor.addChild(secondaryRim)
            secondaryRimLight = secondaryRim

            let frontSoftbox = PointLight()
            frontSoftbox.light.color = UIColor(red: 0.97, green: 0.985, blue: 1.0, alpha: 1.0)
            frontSoftbox.light.attenuationRadius = 8.5
            frontSoftbox.position = SIMD3<Float>(0.15, 2.35, 0.90)
            worldAnchor.addChild(frontSoftbox)
            frontOverheadSoftbox = frontSoftbox

            let rearSoftbox = PointLight()
            rearSoftbox.light.color = UIColor(red: 0.94, green: 0.97, blue: 1.0, alpha: 1.0)
            rearSoftbox.light.attenuationRadius = 8.5
            rearSoftbox.position = SIMD3<Float>(-0.15, 2.35, -0.80)
            worldAnchor.addChild(rearSoftbox)
            rearOverheadSoftbox = rearSoftbox

            let frontAccent = PointLight()
            frontAccent.light.color = UIColor(red: 0.92, green: 0.96, blue: 1.0, alpha: 1.0)
            frontAccent.light.attenuationRadius = 5.5
            frontAccent.position = SIMD3<Float>(1.15, 0.65, 2.35)
            worldAnchor.addChild(frontAccent)
            frontAccentLight = frontAccent

            // 互动大灯地面光锥模拟点光
            let hlLeft = PointLight()
            hlLeft.light.color = UIColor(red: 0.88, green: 0.95, blue: 1.0, alpha: 1.0)
            hlLeft.light.intensity = 0
            hlLeft.light.attenuationRadius = 4.2
            hlLeft.position = SIMD3<Float>(0.36, 0.36, 1.48)
            worldAnchor.addChild(hlLeft)
            headlightBeamLeft = hlLeft

            let hlRight = PointLight()
            hlRight.light.color = UIColor(red: 0.88, green: 0.95, blue: 1.0, alpha: 1.0)
            hlRight.light.intensity = 0
            hlRight.light.attenuationRadius = 4.2
            hlRight.position = SIMD3<Float>(-0.36, 0.36, 1.48)
            worldAnchor.addChild(hlRight)
            headlightBeamRight = hlRight

            // 互动刹车灯尾部红光投影点光
            let brLeft = PointLight()
            brLeft.light.color = UIColor(red: 1.0, green: 0.12, blue: 0.14, alpha: 1.0)
            brLeft.light.intensity = 0
            brLeft.light.attenuationRadius = 3.2
            brLeft.position = SIMD3<Float>(0.36, 0.36, -1.45)
            worldAnchor.addChild(brLeft)
            brakeLightGlowLeft = brLeft

            let brRight = PointLight()
            brRight.light.color = UIColor(red: 1.0, green: 0.12, blue: 0.14, alpha: 1.0)
            brRight.light.intensity = 0
            brRight.light.attenuationRadius = 3.2
            brRight.position = SIMD3<Float>(-0.36, 0.36, -1.45)
            worldAnchor.addChild(brRight)
            brakeLightGlowRight = brRight

            worldAnchor.addChild(modelContainer)
            updateAppearance(in: arView, isDarkMode: isDarkMode)
        }

        func updateAppearance(in arView: InteractiveVehicleARView, isDarkMode: Bool) {
            guard lastIsDarkMode != isDarkMode else { return }
            lastIsDarkMode = isDarkMode

            let bgColor = isDarkMode ? XCTheme.studioBackdropDark : XCTheme.studioBackdropLight
            arView.environment.background = .color(bgColor)
            arView.environment.lighting.intensityExponent = isDarkMode ? 0.92 : 0.48

            keyLight?.light.intensity = isDarkMode ? 3400 : 3800
            fillLight?.light.intensity = isDarkMode ? 1900 : 2100
            primaryRimLight?.light.intensity = isDarkMode ? 4600 : 2800
            secondaryRimLight?.light.intensity = isDarkMode ? 3500 : 2200
            frontOverheadSoftbox?.light.intensity = isDarkMode ? 46_000 : 29_000
            rearOverheadSoftbox?.light.intensity = isDarkMode ? 46_000 : 29_000
            frontAccentLight?.light.intensity = isDarkMode ? 16_000 : 10_000

            rebuildStudioFloorAndShadow(isDarkMode: isDarkMode)
        }

        private func rebuildStudioFloorAndShadow(isDarkMode: Bool) {
            floorEntity?.removeFromParent()
            let newFloor = ProceduralSedanBuilder.buildStudioFloor(isDarkMode: isDarkMode)
            worldAnchor.addChild(newFloor)
            floorEntity = newFloor

            shadowEntity?.removeFromParent()
            let newShadow = ProceduralSedanBuilder.buildUnderbodyShadow(extents: currentExtents, isDarkMode: isDarkMode)
            worldAnchor.addChild(newShadow)
            shadowEntity = newShadow
        }

        func setActive(_ active: Bool, in arView: InteractiveVehicleARView) {
            guard isSceneActive != active else { return }
            isSceneActive = active
            if active {
                startRenderLoop(in: arView)
            } else {
                updateSubscription?.cancel()
                updateSubscription = nil
            }
        }

        func attachGestures(to arView: InteractiveVehicleARView) {
            arView.onTouchChanged = { [weak self] isTouching in
                guard let self else { return }
                if isTouching {
                    self.cameraController.beginTouch()
                } else {
                    self.cameraController.endTouch(now: CACurrentMediaTime())
                }
            }

            let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            pan.minimumNumberOfTouches = 1
            pan.maximumNumberOfTouches = 2
            pan.delegate = self
            arView.addGestureRecognizer(pan)

            let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
            pinch.delegate = self
            arView.addGestureRecognizer(pinch)

            // 热点点击通过非阻断 Tap 识别：手指拖动旋转从热点上方起手依然丝滑生效
            let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
            tap.delegate = self
            arView.addGestureRecognizer(tap)
        }

        func startRenderLoop(in arView: InteractiveVehicleARView) {
            updateSubscription?.cancel()
            updateSubscription = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] event in
                guard let self, self.isSceneActive else { return }
                let dt = Float(min(max(event.deltaTime, 0), 0.05))
                self.cameraController.update(deltaTime: event.deltaTime, now: CACurrentMediaTime())
                self.updateCameraTransform()
                self.updateMirrorAnimation(dt: dt)
                self.projectHotspots(in: arView)
            }
        }

        @MainActor
        func loadVehicleModel(forceFallback: Bool) {
            cacheSubscription?.cancel()
            cacheSubscription = nil

            if forceFallback {
                installProceduralFallback(reason: "已切换至低多边形降级预览")
                return
            }

            // 优先从后台预加载内存缓存同步借出（零等待直出，重复进出不重复读盘）
            if let prepared = VehicleModelCache.shared.checkoutPreparedEntity() {
                installPreparedUSDZEntity(prepared.entity, extents: prepared.extents)
                return
            }

            setLoadState(.loading)
            VehicleModelCache.shared.preloadIfNeeded()

            // 若后台仍在加载，则订阅就绪事件立即挂载
            cacheSubscription = VehicleModelCache.shared.$state
                .receive(on: DispatchQueue.main)
                .sink { [weak self] state in
                    guard let self else { return }
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        switch state {
                        case .ready:
                            if let prepared = VehicleModelCache.shared.checkoutPreparedEntity() {
                                self.cacheSubscription?.cancel()
                                self.cacheSubscription = nil
                                self.installPreparedUSDZEntity(prepared.entity, extents: prepared.extents)
                            }
                        case .failed(let reason):
                            self.cacheSubscription?.cancel()
                            self.cacheSubscription = nil
                            self.installProceduralFallback(reason: reason)
                        case .idle, .loading:
                            break
                        }
                    }
                }
        }

        func requestResetCamera() {
            cameraController.requestReset()
        }

        func focusCamera(_ request: CameraFocusRequest) {
            cameraController.focus(yaw: request.yaw, pitch: request.pitch, distance: request.distance)
        }

        func refreshHotspotProjection(in arView: InteractiveVehicleARView) {
            projectHotspots(in: arView)
        }

        func cleanup() {
            cacheSubscription?.cancel()
            cacheSubscription = nil
            updateSubscription?.cancel()
            updateSubscription = nil
        }

        // MARK: - 车漆 / 灯光 / 后视镜互动

        func applyHardwareState(_ state: VehicleHardwareDemoState) {
            guard lastAppliedHardware != state else { return }
            lastAppliedHardware = state
            forceApplyHardware(state)
        }

        private func forceApplyHardware(_ state: VehicleHardwareDemoState) {
            // 1. 车漆切换（仅修改演示外观材质）
            let c = state.paint.rgb
            let paintColor = UIColor(red: c.r, green: c.g, blue: c.b, alpha: 1.0)
            var pbr = PhysicallyBasedMaterial()
            pbr.baseColor = .init(tint: paintColor)
            pbr.metallic = .init(floatLiteral: state.paint.metallic)
            pbr.roughness = .init(floatLiteral: state.paint.roughness)
            pbr.clearcoat = .init(floatLiteral: 1.0)
            pbr.clearcoatRoughness = .init(floatLiteral: 0.06)

            for model in paintEntities {
                model.model?.materials = [pbr]
            }

            // 2. 前大灯点亮与地面光锥
            let headlightOnMat = UnlitMaterial(color: UIColor(red: 0.94, green: 0.97, blue: 1.0, alpha: 1.0))
            for item in headlightEntities {
                item.entity.model?.materials = state.headlightsOn ? [headlightOnMat] : item.original
            }
            let hlIntensity: Float = state.headlightsOn ? 58_000 : 0
            headlightBeamLeft?.light.intensity = hlIntensity
            headlightBeamRight?.light.intensity = hlIntensity

            // 3. 刹车灯/尾灯点亮与尾部红光
            let brakeOnMat = UnlitMaterial(color: UIColor(red: 1.0, green: 0.09, blue: 0.11, alpha: 1.0))
            for item in taillightEntities {
                item.entity.model?.materials = state.brakeLightsOn ? [brakeOnMat] : item.original
            }
            let brIntensity: Float = state.brakeLightsOn ? 32_000 : 0
            brakeLightGlowLeft?.light.intensity = brIntensity
            brakeLightGlowRight?.light.intensity = brIntensity

            // 4. 后视镜折叠（降级模型真实铰链旋转；USDZ 同步点亮转向灯条模拟提示）
            targetMirrorFoldAmount = state.mirrorsFolded ? 1.0 : 0.0
            let mirrorSignalMat = UnlitMaterial(color: UIColor(red: 1.0, green: 0.62, blue: 0.08, alpha: 1.0))
            for item in mirrorLightEntities {
                item.entity.model?.materials = state.mirrorsFolded ? [mirrorSignalMat] : item.original
            }
        }

        private func updateMirrorAnimation(dt: Float) {
            guard mirrorPivotLeft != nil || mirrorPivotRight != nil else { return }
            let diff = targetMirrorFoldAmount - currentMirrorFoldAmount
            guard abs(diff) > 0.002 else { return }
            currentMirrorFoldAmount += diff * min(1.0, dt * 11.0)
            let foldAngle = currentMirrorFoldAmount * (65.0 * .pi / 180.0)
            mirrorPivotLeft?.orientation = simd_quatf(angle: foldAngle, axis: SIMD3<Float>(0, 1, 0))
            mirrorPivotRight?.orientation = simd_quatf(angle: -foldAngle, axis: SIMD3<Float>(0, 1, 0))
        }

        // MARK: - 模型挂载与节点分类

        private func resetEntityCaches() {
            paintEntities.removeAll()
            headlightEntities.removeAll()
            taillightEntities.removeAll()
            mirrorLightEntities.removeAll()
            mirrorPivotLeft = nil
            mirrorPivotRight = nil
            currentMirrorFoldAmount = 0
        }

        private func installPreparedUSDZEntity(_ wrapper: Entity, extents: SIMD3<Float>) {
            modelContainer.children.forEach { $0.removeFromParent() }
            resetEntityCaches()

            modelContainer.addChild(wrapper)
            currentExtents = extents
            isUSDZLoaded = true
            hasInstalledModel = true
            indexInteractiveEntities(in: wrapper)
            rebuildStudioFloorAndShadow(isDarkMode: lastIsDarkMode ?? false)
            fitCamera(for: extents)
            forceApplyHardware(parent.hardwareState)
            lastAppliedHardware = parent.hardwareState
            setLoadState(.loadedUSDZ)
            if let arView = hostedView {
                projectHotspots(in: arView)
            }
        }

        private func installProceduralFallback(reason: String) {
            modelContainer.children.forEach { $0.removeFromParent() }
            resetEntityCaches()

            let fallback = ProceduralSedanBuilder.buildSedan()
            modelContainer.addChild(fallback)
            let bounds = fallback.visualBounds(relativeTo: modelContainer)
            currentExtents = bounds.extents
            isUSDZLoaded = false
            hasInstalledModel = true
            indexInteractiveEntities(in: fallback)
            rebuildStudioFloorAndShadow(isDarkMode: lastIsDarkMode ?? false)
            fitCamera(for: bounds.extents)
            forceApplyHardware(parent.hardwareState)
            lastAppliedHardware = parent.hardwareState
            setLoadState(.fallbackProcedural(reason))
            if let arView = hostedView {
                projectHotspots(in: arView)
            }
        }

        private func indexInteractiveEntities(in root: Entity) {
            var stack: [Entity] = [root]
            while let node = stack.popLast() {
                if node.name == "MirrorPivot_L" {
                    mirrorPivotLeft = node
                } else if node.name == "MirrorPivot_R" {
                    mirrorPivotRight = node
                }

                if let model = node as? ModelEntity {
                    let parentName = node.parent?.name ?? ""
                    let ownName = node.name
                    if Self.paintNodeNames.contains(parentName) || ownName.hasPrefix("BodyPaint_") {
                        paintEntities.append(model)
                    } else if Self.headlightNodeNames.contains(parentName) || ownName.hasPrefix("Headlight_") {
                        let mats = model.model?.materials ?? []
                        headlightEntities.append((model, mats))
                    } else if Self.taillightNodeNames.contains(parentName) || ownName.hasPrefix("Taillight_") {
                        let mats = model.model?.materials ?? []
                        taillightEntities.append((model, mats))
                    } else if Self.mirrorTurnSignalNodeNames.contains(parentName) {
                        let mats = model.model?.materials ?? []
                        mirrorLightEntities.append((model, mats))
                    }
                }

                for child in node.children {
                    stack.append(child)
                }
            }
        }

        private func fitCamera(for extents: SIMD3<Float>) {
            guard extents.x.isFinite && extents.y.isFinite && extents.z.isFinite else { return }

            let aspect: Float
            if let bounds = hostedView?.bounds, bounds.width > 10, bounds.height > 10 {
                aspect = Float(bounds.width / bounds.height)
            } else {
                aspect = 0.56
            }

            let fovYRad = Float(36.0 * .pi / 180.0)
            let tanHalfV = tan(fovYRad * 0.5)
            let tanHalfH = tanHalfV * aspect

            // 全屏占满视觉比例（车辆横向占屏约 82%-88%）
            let cos45: Float = cos(.pi / 4)
            let halfWidth45 = 0.5 * (extents.x * cos45 + extents.z * cos45)
            let halfWidthSide = 0.5 * max(extents.x, extents.z)
            let fitHalfW = max(halfWidth45, halfWidthSide * 0.92)
            let distH = (fitHalfW / 0.84) / max(tanHalfH, 0.1)

            let pitch = cameraController.defaultPitch
            let fitHalfV = 0.5 * (extents.y * cos(pitch) + max(extents.x, extents.z) * sin(pitch))
            let distV = (fitHalfV / 0.42) / max(tanHalfV, 0.1)

            let defaultDist = min(max(max(distH, distV), 2.85), 5.20)
            let boundingRadius = 0.5 * simd_length(extents)
            let minDist = max(boundingRadius * 1.48, 1.95)
            let maxDist = max(boundingRadius * 4.8, 6.2)

            lookTarget = SIMD3<Float>(0, max(extents.y * 0.36, 0.24), 0)
            cameraController.configureFraming(
                defaultDistance: defaultDist,
                minDistance: minDist,
                maxDistance: maxDist,
                snapIfUntouched: true
            )
            updateCameraTransform()
        }

        private func projectHotspots(in arView: InteractiveVehicleARView) {
            guard arView.bounds.width > 10, arView.bounds.height > 10 else { return }
            let width = arView.bounds.width
            let height = arView.bounds.height
            let camPos = cameraController.cameraPosition(target: lookTarget)
            let interacting = cameraController.isUserInteracting
            let zoomedClose = cameraController.isZoomedClose
            let focused = parent.focusedHotspot

            struct RawCandidate {
                let kind: VehicleHotspotKind
                let point: CGPoint
                let isFrontFacing: Bool
                let distance: Float
            }

            var candidates: [RawCandidate] = []
            for kind in VehicleHotspotKind.allCases {
                let anchor = kind.localAnchor
                guard let screenPt = arView.project(anchor),
                      screenPt.x >= -20, screenPt.x <= width + 20,
                      screenPt.y >= -20, screenPt.y <= height + 20 else {
                    continue
                }
                let outward = simd_normalize(anchor - SIMD3<Float>(0, 0.30, 0))
                let toCamVec = camPos - anchor
                let dist = simd_length(toCamVec)
                let toCam = toCamVec / max(dist, 0.001)
                let frontFacing = simd_dot(outward, toCam) > -0.18 || kind == .infotainment || kind == .cluster || kind == .climate
                candidates.append(RawCandidate(kind: kind, point: screenPt, isFrontFacing: frontFacing, distance: dist))
            }

            // 确定性 2D 防重叠标签布局：
            // - 默认视角仅显示光点，选中热点永远显标；
            // - 拉近镜头时自动为不冲突的前向热点展开标签（上方优先，冲突改下方，仍冲突仅保留光点）
            let labelSize = CGSize(width: 72, height: 24)
            let padding: CGFloat = 6
            let labelOffsetY: CGFloat = 24
            var placedRects: [CGRect] = []
            var labelPlacement: [VehicleHotspotKind: Bool] = [:] // value = labelAbove

            let safeMinX: CGFloat = 38
            let safeMaxX: CGFloat = max(safeMinX, width - 38)
            let safeMinY: CGFloat = 108
            let safeMaxY: CGFloat = max(safeMinY, height - 190)

            func makeLabelRect(center: CGPoint, above: Bool) -> CGRect {
                let cy = above ? center.y - labelOffsetY : center.y + labelOffsetY
                return CGRect(
                    x: center.x - labelSize.width * 0.5,
                    y: cy - labelSize.height * 0.5,
                    width: labelSize.width,
                    height: labelSize.height
                )
            }

            func isAvailable(_ rect: CGRect, ignoreBounds: Bool) -> Bool {
                if !ignoreBounds && (rect.minY < 76 || rect.maxY > height - 150) {
                    return false
                }
                let expanded = rect.insetBy(dx: -padding, dy: -padding)
                return !placedRects.contains(where: { $0.intersects(expanded) })
            }

            let ordered = candidates.sorted { lhs, rhs in
                if lhs.kind == focused { return true }
                if rhs.kind == focused { return false }
                return lhs.distance < rhs.distance
            }

            for item in ordered {
                let isFocused = (item.kind == focused)
                let eligibleByZoom = zoomedClose && !interacting && item.isFrontFacing &&
                    item.point.x >= safeMinX && item.point.x <= safeMaxX &&
                    item.point.y >= safeMinY && item.point.y <= safeMaxY

                guard isFocused || eligibleByZoom else { continue }

                let preferAbove = item.point.y >= 126
                let firstRect = makeLabelRect(center: item.point, above: preferAbove)
                let secondRect = makeLabelRect(center: item.point, above: !preferAbove)

                if isFocused {
                    let chosenAbove = isAvailable(firstRect, ignoreBounds: false) ? preferAbove : !preferAbove
                    let chosenRect = makeLabelRect(center: item.point, above: chosenAbove)
                    labelPlacement[item.kind] = chosenAbove
                    placedRects.append(chosenRect)
                } else if isAvailable(firstRect, ignoreBounds: false) {
                    labelPlacement[item.kind] = preferAbove
                    placedRects.append(firstRect)
                } else if isAvailable(secondRect, ignoreBounds: false) {
                    labelPlacement[item.kind] = !preferAbove
                    placedRects.append(secondRect)
                }
            }

            var result: [VehicleHotspotKind: HotspotProjectionStore.ProjectedHotspot] = [:]
            for item in candidates {
                let placement = labelPlacement[item.kind]
                result[item.kind] = HotspotProjectionStore.ProjectedHotspot(
                    kind: item.kind,
                    point: item.point,
                    isFrontFacing: item.isFrontFacing,
                    distanceToCamera: item.distance,
                    showLabel: placement != nil,
                    labelAbove: placement ?? true
                )
            }

            let mirrorL = arView.project(SIMD3<Float>(0.50, 0.44, 0.22))
            let mirrorR = arView.project(SIMD3<Float>(-0.50, 0.44, 0.22))

            latestProjectedPoints = result
            let store = parent.hotspotStore
            DispatchQueue.main.async {
                store.updateHotspots(
                    result,
                    interacting: interacting,
                    mirrorLeft: mirrorL,
                    mirrorRight: mirrorR
                )
            }
        }

        private func setLoadState(_ state: VehicleModelLoadState) {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                withAnimation(XCTheme.springQuick) {
                    self.parent.loadState = state
                }
            }
        }

        // MARK: - 手势处理（拖动绝对优先于热点点击）

        @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
            let width = hostedView?.bounds.width ?? 360
            switch gesture.state {
            case .began:
                cameraController.beginDrag()
            case .changed:
                let delta = gesture.translation(in: hostedView)
                cameraController.applyDrag(deltaX: delta.x, deltaY: delta.y, viewportWidth: width)
                gesture.setTranslation(.zero, in: hostedView)
            case .ended, .cancelled, .failed:
                let velocity = gesture.velocity(in: hostedView)
                cameraController.endDrag(
                    velocityX: velocity.x,
                    velocityY: velocity.y,
                    viewportWidth: width,
                    now: CACurrentMediaTime()
                )
            default:
                break
            }
        }

        @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
            switch gesture.state {
            case .began:
                cameraController.beginPinch()
            case .changed:
                cameraController.updatePinch(scale: gesture.scale)
            case .ended, .cancelled, .failed:
                cameraController.endPinch(now: CACurrentMediaTime())
            default:
                break
            }
        }

        @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
            guard gesture.state == .ended, let view = hostedView else { return }
            let location = gesture.location(in: view)

            // 优先命中当前选中热点的展开标签胶囊，方便二次点击直接打开抽屉
            if let focused = parent.focusedHotspot, let projected = latestProjectedPoints[focused], projected.showLabel {
                let cy = projected.labelAbove ? projected.point.y - 24 : projected.point.y + 24
                let labelHitRect = CGRect(x: projected.point.x - 42, y: cy - 16, width: 84, height: 32)
                if labelHitRect.contains(location) {
                    DispatchQueue.main.async { [weak self] in
                        XCHaptics.light()
                        self?.parent.onHotspotTapped(focused)
                    }
                    return
                }
            }

            var bestKind: VehicleHotspotKind?
            var bestDist: CGFloat = 32.0
            for (kind, projected) in latestProjectedPoints {
                let dx = projected.point.x - location.x
                let dy = projected.point.y - location.y
                let dist = hypot(dx, dy)
                let penalty: CGFloat = projected.isFrontFacing ? 0 : 8
                if dist + penalty < bestDist {
                    bestDist = dist + penalty
                    bestKind = kind
                }
            }

            if let hit = bestKind {
                DispatchQueue.main.async { [weak self] in
                    XCHaptics.light()
                    self?.parent.onHotspotTapped(hit)
                }
            } else if parent.focusedHotspot != nil {
                DispatchQueue.main.async { [weak self] in
                    self?.parent.onClearFocusedHotspot?()
                }
            }
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            let isPanOrPinch = (gestureRecognizer is UIPanGestureRecognizer || gestureRecognizer is UIPinchGestureRecognizer)
            let otherIsPanOrPinch = (otherGestureRecognizer is UIPanGestureRecognizer || otherGestureRecognizer is UIPinchGestureRecognizer)
            return isPanOrPinch && otherIsPanOrPinch
        }

        private func updateCameraTransform() {
            let position = cameraController.cameraPosition(target: lookTarget)
            cameraEntity.look(at: lookTarget, from: position, relativeTo: nil)
        }
    }
}

/// 全屏 3D 车辆影棚舞台（含默认光点/选中或靠近展开的不重叠热点层、后视镜模拟光效标注、品牌化加载骨架）。
struct Vehicle3DStageView: View {
    let hardwareState: VehicleHardwareDemoState
    let isActive: Bool
    let resetToken: Int
    let focusRequest: CameraFocusRequest?
    let focusedHotspot: VehicleHotspotKind?
    var forceProceduralFallback: Bool = false
    @Binding var loadState: VehicleModelLoadState
    let onHotspotTapped: (VehicleHotspotKind) -> Void
    var onClearFocusedHotspot: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var hotspotStore = HotspotProjectionStore()

    var body: some View {
        ZStack {
            // 全屏无缝影棚底色
            (colorScheme == .dark ? XCTheme.studioBackdropColorDark : XCTheme.studioBackdropColorLight)
                .ignoresSafeArea()

            Vehicle3DRealityRepresentable(
                isDarkMode: colorScheme == .dark,
                resetToken: resetToken,
                hardwareState: hardwareState,
                isActive: isActive,
                focusRequest: focusRequest,
                focusedHotspot: focusedHotspot,
                forceProceduralFallback: forceProceduralFallback,
                hotspotStore: hotspotStore,
                loadState: $loadState,
                onHotspotTapped: onHotspotTapped,
                onClearFocusedHotspot: onClearFocusedHotspot
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()

            // 热点视觉浮层（严格 allowsHitTesting(false)，从热点上方拖动一样流畅旋转！）
            hotspotOverlayLayer
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            // USDZ 后视镜折叠模拟光效标注（当后视镜网格与车门合体无法独立旋转时）
            if hardwareState.mirrorsFolded && !loadState.isFallback && !hotspotStore.isInteracting {
                mirrorSimulatedFoldOverlay
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            // 品牌化加载骨架与进度条（不白屏干等，就绪即平滑淡出）
            if case .loading = loadState {
                VehicleLoadingSkeletonView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .animation(XCTheme.springStandard, value: loadState)
    }

    private var hotspotOverlayLayer: some View {
        ZStack {
            ForEach(VehicleHotspotKind.allCases) { kind in
                if let projected = hotspotStore.points[kind] {
                    let isFocused = (focusedHotspot == kind)
                    let isEmphasized = isFocused ||
                        (kind == .headlights && hardwareState.headlightsOn) ||
                        (kind == .taillights && hardwareState.brakeLightsOn) ||
                        (kind == .mirrors && hardwareState.mirrorsFolded)

                    HotspotDotView(
                        title: kind.title,
                        isFocused: isFocused,
                        isEmphasized: isEmphasized,
                        isFrontFacing: projected.isFrontFacing,
                        showLabel: projected.showLabel,
                        labelAbove: projected.labelAbove
                    )
                    .position(projected.point)
                    .opacity(hotspotStore.isInteracting ? 0.14 : (projected.isFrontFacing || isFocused ? 1.0 : 0.26))
                    .scaleEffect(isFocused ? 1.06 : (projected.isFrontFacing ? 1.0 : 0.78))
                    .animation(XCTheme.springQuick, value: hotspotStore.isInteracting)
                    .animation(XCTheme.springQuick, value: isFocused)
                    .animation(XCTheme.springQuick, value: projected.showLabel)
                }
            }
        }
    }

    private var mirrorSimulatedFoldOverlay: some View {
        ZStack {
            if let ptL = hotspotStore.mirrorLeftPoint {
                mirrorFoldPulseTag(text: "折耳 · 光效模拟")
                    .position(x: ptL.x + 14, y: ptL.y - 30)
            }
            if let ptR = hotspotStore.mirrorRightPoint {
                mirrorFoldPulseTag(text: "折耳 · 65°")
                    .position(x: ptR.x - 14, y: ptR.y - 30)
            }
        }
        .transition(.opacity.combined(with: .scale(scale: 0.92)))
    }

    private func mirrorFoldPulseTag(text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(XCTheme.caution)
            Text(text)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(XCTheme.primaryText)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(.ultraThinMaterial)
        .overlay(Capsule().strokeBorder(XCTheme.caution.opacity(0.45), lineWidth: 0.7))
        .clipShape(Capsule())
    }
}

/// 品牌化 3D 车辆加载骨架（工程网格 + G28 侧轮廓扫光 + 真实预加载阶段进度）。
private struct VehicleLoadingSkeletonView: View {
    @ObservedObject private var modelCache = VehicleModelCache.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var scanX: CGFloat = -0.25

    var body: some View {
        let backdrop = colorScheme == .dark ? XCTheme.studioBackdropColorDark : XCTheme.studioBackdropColorLight
        let lineTint = colorScheme == .dark ? Color.white : XCTheme.primaryText

        ZStack {
            backdrop.opacity(0.92)

            VStack(spacing: 22) {
                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    ZStack {
                        // 工程微网格
                        Canvas { context, size in
                            var path = Path()
                            let step: CGFloat = 24
                            var x: CGFloat = 0
                            while x <= size.width {
                                path.move(to: CGPoint(x: x, y: 0))
                                path.addLine(to: CGPoint(x: x, y: size.height))
                                x += step
                            }
                            var y: CGFloat = 0
                            while y <= size.height {
                                path.move(to: CGPoint(x: 0, y: y))
                                path.addLine(to: CGPoint(x: size.width, y: y))
                                y += step
                            }
                            context.stroke(path, with: .color(lineTint.opacity(colorScheme == .dark ? 0.05 : 0.06)), lineWidth: 0.5)
                        }

                        G28SideSilhouetteShape()
                            .stroke(
                                lineTint.opacity(colorScheme == .dark ? 0.20 : 0.16),
                                style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)
                            )
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)

                        // 循环蓝色扫光轮廓
                        G28SideSilhouetteShape()
                            .stroke(
                                LinearGradient(
                                    colors: [.clear, XCTheme.accent, .white.opacity(0.95), XCTheme.accent, .clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ),
                                style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round)
                            )
                            .shadow(color: XCTheme.accent.opacity(0.65), radius: 8)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                            .mask {
                                LinearGradient(
                                    colors: [.clear, .white, .clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                                .frame(width: max(68, w * 0.34))
                                .position(x: w * scanX, y: h * 0.5)
                            }
                    }
                }
                .frame(maxWidth: 320)
                .frame(height: 128)

                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Text(modelCache.stageText)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(XCTheme.primaryText)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        XCRollingNumberText(
                            value: "\(Int(modelCache.progressValue * 100))%",
                            font: XCType.mono,
                            color: XCTheme.accent
                        )
                    }

                    XCScanProgressBar(progress: modelCache.progressValue)
                }
                .frame(maxWidth: 260)
            }
            .padding(24)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.35).repeatForever(autoreverses: false)) {
                scanX = 1.25
            }
        }
    }
}

private struct HotspotDotView: View {
    let title: String
    let isFocused: Bool
    let isEmphasized: Bool
    let isFrontFacing: Bool
    let showLabel: Bool
    let labelAbove: Bool

    @State private var ripple = false

    var body: some View {
        ZStack {
            // 光点本体严格锚定在 ZStack 中心，与 ARView.project 坐标 1:1 重合
            Circle()
                .strokeBorder((isEmphasized ? XCTheme.accent : Color.white).opacity(isFocused ? 0.80 : 0.45), lineWidth: isFocused ? 1.3 : 0.9)
                .frame(width: isFocused ? 28 : 22, height: isFocused ? 28 : 22)
                .scaleEffect(ripple ? 1.30 : 0.85)
                .opacity(ripple ? 0.0 : (isFrontFacing || isFocused ? 0.78 : 0.35))

            Circle()
                .fill(.ultraThinMaterial)
                .frame(width: isFocused ? 20 : 16, height: isFocused ? 20 : 16)
                .overlay(
                    Circle()
                        .strokeBorder(isEmphasized ? XCTheme.accent : Color.white.opacity(0.85), lineWidth: isFocused ? 1.8 : 1.2)
                )

            Circle()
                .fill(isEmphasized ? XCTheme.accent : Color.white)
                .frame(width: isFocused ? 7 : 5.5, height: isFocused ? 7 : 5.5)

            // 仅在选中或镜头拉近且无碰撞时展开浮动胶囊标签
            if showLabel {
                HStack(spacing: 3) {
                    Text(title)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isFocused ? .white : XCTheme.primaryText)
                        .lineLimit(1)
                    if isFocused {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white.opacity(0.88))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background {
                    if isFocused {
                        Capsule().fill(XCTheme.accent)
                    } else {
                        Capsule().fill(.ultraThinMaterial)
                    }
                }
                .overlay(
                    Capsule()
                        .strokeBorder(isFocused ? Color.white.opacity(0.32) : Color.white.opacity(0.24), lineWidth: 0.6)
                )
                .shadow(color: (isFocused ? XCTheme.accent : Color.black).opacity(0.24), radius: 6, x: 0, y: 2)
                .fixedSize()
                .offset(y: labelAbove ? -24 : 24)
                .transition(.opacity.combined(with: .scale(scale: 0.88)))
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.9).repeatForever(autoreverses: false)) {
                ripple = true
            }
        }
    }
}
