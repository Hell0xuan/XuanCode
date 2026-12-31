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
                    old.isFrontFacing != value.isFrontFacing {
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

/// 支持原始触摸回调的 RealityKit 视图，确保手指按下瞬间立即暂停自动旋转。
final class InteractiveVehicleARView: ARView {
    var onTouchChanged: ((Bool) -> Void)?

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
    var forceProceduralFallback: Bool = false
    @ObservedObject var hotspotStore: HotspotProjectionStore
    @Binding var loadState: VehicleModelLoadState
    var onHotspotTapped: (VehicleHotspotKind) -> Void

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
    }

    static func dismantleUIView(_ uiView: InteractiveVehicleARView, coordinator: Coordinator) {
        coordinator.cleanup()
        uiView.onTouchChanged = nil
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: Vehicle3DRealityRepresentable
        var lastResetToken: Int
        var lastFocusRequestID: Int?
        var lastForceFallback: Bool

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
        private var updateSubscription: Cancellable?
        private var loadCancellable: AnyCancellable?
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
            self.isSceneActive = parent.isActive
        }

        func setupScene(in arView: InteractiveVehicleARView, isDarkMode: Bool) {
            hostedView = arView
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

        func loadVehicleModel(forceFallback: Bool) {
            loadCancellable?.cancel()

            if forceFallback {
                installProceduralFallback(reason: "已切换至低多边形降级预览")
                return
            }

            guard let url = resolveSedanUSDZURL() else {
                installProceduralFallback(reason: "未在 App Bundle 中找到 sedan.usdz")
                return
            }

            setLoadState(.loading)

            // iOS 17 安全 API：Combine 版 Entity.loadAsync(contentsOf:)
            loadCancellable = Entity.loadAsync(contentsOf: url)
                .receive(on: DispatchQueue.main)
                .sink(
                    receiveCompletion: { [weak self] completion in
                        if case .failure(let error) = completion {
                            self?.installProceduralFallback(reason: error.localizedDescription)
                        }
                    },
                    receiveValue: { [weak self] entity in
                        self?.installUSDZEntity(entity)
                    }
                )
        }

        func requestResetCamera() {
            cameraController.requestReset()
        }

        func focusCamera(_ request: CameraFocusRequest) {
            cameraController.focus(yaw: request.yaw, pitch: request.pitch, distance: request.distance)
        }

        func cleanup() {
            loadCancellable?.cancel()
            loadCancellable = nil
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

        private func resolveSedanUSDZURL() -> URL? {
            if let url = Bundle.main.url(forResource: "sedan", withExtension: "usdz", subdirectory: "Models") {
                return url
            }
            return Bundle.main.url(forResource: "sedan", withExtension: "usdz")
        }

        private func resetEntityCaches() {
            paintEntities.removeAll()
            headlightEntities.removeAll()
            taillightEntities.removeAll()
            mirrorLightEntities.removeAll()
            mirrorPivotLeft = nil
            mirrorPivotRight = nil
            currentMirrorFoldAmount = 0
        }

        private func installUSDZEntity(_ entity: Entity) {
            modelContainer.children.forEach { $0.removeFromParent() }
            resetEntityCaches()

            // 保留 USDZ 自带根节点变换，通过外层容器归一化、居中、落地
            let rawContainer = Entity()
            rawContainer.addChild(entity)

            let rawBounds = rawContainer.visualBounds(relativeTo: rawContainer)
            let extents = rawBounds.extents
            let maxDimension = max(extents.x, max(extents.y, extents.z))
            guard maxDimension.isFinite && maxDimension > 0.001 else {
                installProceduralFallback(reason: "USDZ 模型包围盒异常")
                return
            }

            let targetLength: Float = 2.35
            let scale = targetLength / maxDimension
            let wrapper = Entity()
            wrapper.addChild(rawContainer)

            rawContainer.scale = SIMD3<Float>(repeating: scale)
            let scaledBounds = rawContainer.visualBounds(relativeTo: wrapper)
            let center = scaledBounds.center
            rawContainer.position = SIMD3<Float>(
                -center.x,
                -scaledBounds.min.y,
                -center.z
            )

            modelContainer.addChild(wrapper)
            currentExtents = scaledBounds.extents
            isUSDZLoaded = true
            indexInteractiveEntities(in: wrapper)
            rebuildStudioFloorAndShadow(isDarkMode: lastIsDarkMode ?? false)
            fitCamera(for: scaledBounds.extents)
            forceApplyHardware(parent.hardwareState)
            lastAppliedHardware = parent.hardwareState
            setLoadState(.loadedUSDZ)
        }

        private func installProceduralFallback(reason: String) {
            modelContainer.children.forEach { $0.removeFromParent() }
            resetEntityCaches()

            let fallback = ProceduralSedanBuilder.buildSedan()
            modelContainer.addChild(fallback)
            let bounds = fallback.visualBounds(relativeTo: modelContainer)
            currentExtents = bounds.extents
            isUSDZLoaded = false
            indexInteractiveEntities(in: fallback)
            rebuildStudioFloorAndShadow(isDarkMode: lastIsDarkMode ?? false)
            fitCamera(for: bounds.extents)
            forceApplyHardware(parent.hardwareState)
            lastAppliedHardware = parent.hardwareState
            setLoadState(.fallbackProcedural(reason))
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
            let camPos = cameraController.cameraPosition(target: lookTarget)
            var result: [VehicleHotspotKind: HotspotProjectionStore.ProjectedHotspot] = [:]

            for kind in VehicleHotspotKind.allCases {
                let anchor = kind.localAnchor
                guard let screenPt = arView.project(anchor),
                      screenPt.x >= -20, screenPt.x <= arView.bounds.width + 20,
                      screenPt.y >= -20, screenPt.y <= arView.bounds.height + 20 else {
                    continue
                }
                // 简易正背面判定：锚点向量与相机观察向量点积
                let outward = simd_normalize(anchor - SIMD3<Float>(0, 0.30, 0))
                let toCam = simd_normalize(camPos - anchor)
                let frontFacing = simd_dot(outward, toCam) > -0.18 || kind == .infotainment || kind == .cluster || kind == .climate
                result[kind] = HotspotProjectionStore.ProjectedHotspot(
                    kind: kind,
                    point: screenPt,
                    isFrontFacing: frontFacing
                )
            }

            let mirrorL = arView.project(SIMD3<Float>(0.50, 0.44, 0.22))
            let mirrorR = arView.project(SIMD3<Float>(-0.50, 0.44, 0.22))

            latestProjectedPoints = result
            let interacting = cameraController.isUserInteracting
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

            var bestKind: VehicleHotspotKind?
            var bestDist: CGFloat = 34.0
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

/// 全屏 3D 车辆影棚舞台（含 7 个不挡拖动的热点叠加层、后视镜模拟光效标注、品牌化加载与降级角标）。
struct Vehicle3DStageView: View {
    let hardwareState: VehicleHardwareDemoState
    let isActive: Bool
    let resetToken: Int
    let focusRequest: CameraFocusRequest?
    var forceProceduralFallback: Bool = false
    @Binding var loadState: VehicleModelLoadState
    let onHotspotTapped: (VehicleHotspotKind) -> Void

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
                forceProceduralFallback: forceProceduralFallback,
                hotspotStore: hotspotStore,
                loadState: $loadState,
                onHotspotTapped: onHotspotTapped
            )
            .ignoresSafeArea()

            // 热点视觉浮层（严格 allowsHitTesting(false)，从热点上方拖动一样流畅旋转！）
            hotspotOverlayLayer
                .ignoresSafeArea()
                .allowsHitTesting(false)

            // USDZ 后视镜折叠模拟光效标注（当后视镜网格与车门合体无法独立旋转时）
            if hardwareState.mirrorsFolded && !loadState.isFallback && !hotspotStore.isInteracting {
                mirrorSimulatedFoldOverlay
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            // 品牌化加载指示（不挡点击、不白屏）
            if case .loading = loadState {
                HStack(spacing: 10) {
                    ProgressView()
                        .scaleEffect(0.8)
                        .tint(XCTheme.accent)
                    Text("正在呈现影棚车辆模型…")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(XCTheme.primaryText)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(.ultraThinMaterial)
                .overlay(Capsule().strokeBorder(XCTheme.border, lineWidth: 0.7))
                .clipShape(Capsule())
                .allowsHitTesting(false)
            }
        }
    }

    private var hotspotOverlayLayer: some View {
        ZStack {
            ForEach(VehicleHotspotKind.allCases) { kind in
                if let projected = hotspotStore.points[kind] {
                    HotspotDotView(
                        title: kind.title,
                        isEmphasized: (kind == .headlights && hardwareState.headlightsOn) ||
                                      (kind == .taillights && hardwareState.brakeLightsOn) ||
                                      (kind == .mirrors && hardwareState.mirrorsFolded),
                        isFrontFacing: projected.isFrontFacing
                    )
                    .position(projected.point)
                    .opacity(hotspotStore.isInteracting ? 0.14 : (projected.isFrontFacing ? 1.0 : 0.42))
                    .animation(XCTheme.springQuick, value: hotspotStore.isInteracting)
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

private struct HotspotDotView: View {
    let title: String
    let isEmphasized: Bool
    let isFrontFacing: Bool

    @State private var ripple = false

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                Circle()
                    .strokeBorder((isEmphasized ? XCTheme.accent : Color.white).opacity(0.55), lineWidth: 1.0)
                    .frame(width: 24, height: 24)
                    .scaleEffect(ripple ? 1.25 : 0.85)
                    .opacity(ripple ? 0.0 : 0.8)

                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 18, height: 18)
                    .overlay(
                        Circle()
                            .strokeBorder(isEmphasized ? XCTheme.accent : Color.white.opacity(0.85), lineWidth: 1.4)
                    )

                Circle()
                    .fill(isEmphasized ? XCTheme.accent : Color.white)
                    .frame(width: 6, height: 6)
            }

            if isFrontFacing {
                Text(title)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(XCTheme.primaryText)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.ultraThinMaterial)
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5))
                    .clipShape(Capsule())
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
                ripple = true
            }
        }
    }
}
