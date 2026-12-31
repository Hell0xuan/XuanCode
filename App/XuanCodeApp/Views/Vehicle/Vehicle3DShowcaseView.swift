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

/// 兼容 iOS 17 的 RealityKit 3D 轿车展示容器。
struct Vehicle3DRealityRepresentable: UIViewRepresentable {
    let isDarkMode: Bool
    let resetToken: Int
    var forceProceduralFallback: Bool = false
    @Binding var loadState: VehicleModelLoadState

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
        if context.coordinator.lastResetToken != resetToken {
            context.coordinator.lastResetToken = resetToken
            context.coordinator.requestResetCamera()
        }
    }

    static func dismantleUIView(_ uiView: InteractiveVehicleARView, coordinator: Coordinator) {
        coordinator.cleanup()
        uiView.onTouchChanged = nil
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: Vehicle3DRealityRepresentable
        var lastResetToken: Int

        private let cameraController = OrbitCameraController()
        private let lookTarget = SIMD3<Float>(0, 0.32, 0)

        private let worldAnchor = AnchorEntity(world: .zero)
        private let cameraEntity = PerspectiveCamera()
        private let modelContainer = Entity()
        private var pedestalEntity: Entity?
        private var keyLight: DirectionalLight?
        private var fillLight: DirectionalLight?
        private var rimLight: DirectionalLight?
        private var topPointLight: PointLight?

        private var lastIsDarkMode: Bool?
        private var updateSubscription: Cancellable?
        private var loadCancellable: AnyCancellable?
        private weak var hostedView: InteractiveVehicleARView?

        init(parent: Vehicle3DRealityRepresentable) {
            self.parent = parent
            self.lastResetToken = parent.resetToken
        }

        func setupScene(in arView: InteractiveVehicleARView, isDarkMode: Bool) {
            hostedView = arView
            arView.scene.addAnchor(worldAnchor)

            // 相机配置
            cameraEntity.camera.fieldOfViewInDegrees = 38
            worldAnchor.addChild(cameraEntity)
            updateCameraTransform()

            // 四点影棚照明（含强轮廓背光，确保黑色车漆在深色模式下层次清晰）
            let key = DirectionalLight()
            key.light.color = UIColor(red: 1.0, green: 0.985, blue: 0.96, alpha: 1.0)
            key.shadow = DirectionalLightComponent.Shadow(maximumDistance: 8.0, depthBias: 1.5)
            key.look(at: .zero, from: SIMD3<Float>(3.2, 4.4, 3.8), relativeTo: nil)
            worldAnchor.addChild(key)
            keyLight = key

            let fill = DirectionalLight()
            fill.light.color = UIColor(red: 0.84, green: 0.91, blue: 1.0, alpha: 1.0)
            fill.look(at: .zero, from: SIMD3<Float>(-3.6, 2.2, 2.4), relativeTo: nil)
            worldAnchor.addChild(fill)
            fillLight = fill

            let rim = DirectionalLight()
            rim.light.color = UIColor(red: 0.80, green: 0.89, blue: 1.0, alpha: 1.0)
            rim.look(at: .zero, from: SIMD3<Float>(-2.0, 2.6, -4.2), relativeTo: nil)
            worldAnchor.addChild(rim)
            rimLight = rim

            let top = PointLight()
            top.light.color = UIColor.white
            top.light.attenuationRadius = 10.0
            top.position = SIMD3<Float>(0, 2.6, 0.2)
            worldAnchor.addChild(top)
            topPointLight = top

            // 模型挂载容器
            worldAnchor.addChild(modelContainer)

            // 初始深浅色外观与展台
            updateAppearance(in: arView, isDarkMode: isDarkMode)
        }

        func updateAppearance(in arView: InteractiveVehicleARView, isDarkMode: Bool) {
            guard lastIsDarkMode != isDarkMode else { return }
            lastIsDarkMode = isDarkMode

            let bgColor = isDarkMode
                ? UIColor(red: 0.07, green: 0.075, blue: 0.09, alpha: 1.0)
                : UIColor(red: 0.915, green: 0.930, blue: 0.952, alpha: 1.0)
            arView.environment.background = .color(bgColor)

            keyLight?.light.intensity = isDarkMode ? 2400 : 2800
            fillLight?.light.intensity = isDarkMode ? 1200 : 1400
            rimLight?.light.intensity = isDarkMode ? 2600 : 1800
            topPointLight?.light.intensity = isDarkMode ? 1600 : 1100

            pedestalEntity?.removeFromParent()
            let newPedestal = ProceduralSedanBuilder.buildStudioPedestal(isDarkMode: isDarkMode)
            worldAnchor.addChild(newPedestal)
            pedestalEntity = newPedestal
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
        }

        func startRenderLoop(in arView: InteractiveVehicleARView) {
            updateSubscription?.cancel()
            updateSubscription = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] event in
                guard let self else { return }
                self.cameraController.update(deltaTime: event.deltaTime, now: CACurrentMediaTime())
                self.updateCameraTransform()
            }
        }

        func loadVehicleModel(forceFallback: Bool) {
            loadCancellable?.cancel()

            if forceFallback {
                installProceduralFallback(reason: "已启用低多边形降级预览")
                return
            }

            guard let url = resolveSedanUSDZURL() else {
                installProceduralFallback(reason: "未在 App Bundle 中找到 sedan.usdz")
                return
            }

            setLoadState(.loading)

            // 兼容 iOS 17：使用 Combine 版 Entity.loadAsync(contentsOf:)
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

        func cleanup() {
            loadCancellable?.cancel()
            loadCancellable = nil
            updateSubscription?.cancel()
            updateSubscription = nil
        }

        // MARK: - 模型挂载与归一化

        private func resolveSedanUSDZURL() -> URL? {
            if let url = Bundle.main.url(forResource: "sedan", withExtension: "usdz", subdirectory: "Models") {
                return url
            }
            return Bundle.main.url(forResource: "sedan", withExtension: "usdz")
        }

        private func installUSDZEntity(_ entity: Entity) {
            modelContainer.children.forEach { $0.removeFromParent() }

            let bounds = entity.visualBounds(relativeTo: nil)
            let extents = bounds.extents
            let maxDimension = max(extents.x, max(extents.y, extents.z))
            guard maxDimension.isFinite && maxDimension > 0.001 else {
                installProceduralFallback(reason: "USDZ 模型包围盒异常")
                return
            }

            let targetLength: Float = 2.2
            let scale = targetLength / maxDimension
            let wrapper = Entity()
            wrapper.addChild(entity)

            entity.scale = SIMD3<Float>(repeating: scale)
            let scaledBounds = entity.visualBounds(relativeTo: wrapper)
            let center = scaledBounds.center
            entity.position = SIMD3<Float>(
                -center.x,
                -scaledBounds.min.y,
                -center.z
            )

            modelContainer.addChild(wrapper)
            setLoadState(.loadedUSDZ)
        }

        private func installProceduralFallback(reason: String) {
            modelContainer.children.forEach { $0.removeFromParent() }
            let fallback = ProceduralSedanBuilder.buildSedan()
            modelContainer.addChild(fallback)
            setLoadState(.fallbackProcedural(reason))
        }

        private func setLoadState(_ state: VehicleModelLoadState) {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                withAnimation(XCTheme.springQuick) {
                    self.parent.loadState = state
                }
            }
        }

        // MARK: - 手势处理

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

/// 车辆页 3D 轿车展示外壳（含状态角标、手势提示与视角复位按钮）。
struct Vehicle3DShowcaseView: View {
    let isDemo: Bool
    var forceProceduralFallback: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @State private var loadState: VehicleModelLoadState = .loading
    @State private var resetToken = 0

    var body: some View {
        ZStack {
            Vehicle3DRealityRepresentable(
                isDarkMode: colorScheme == .dark,
                resetToken: resetToken,
                forceProceduralFallback: forceProceduralFallback,
                loadState: $loadState
            )

            // 加载中轻量提示（不遮挡或白屏）
            if case .loading = loadState {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.85)
                    Text("正在加载 3D 车辆模型…")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(XCTheme.primaryText)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
            }

            VStack {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        overlayBadge(
                            text: isDemo ? "演示车辆 · DEMO" : "实车只读",
                            tint: isDemo ? XCTheme.accent : .green
                        )
                        if loadState.isFallback {
                            overlayBadge(text: "低多边形降级模型", tint: .orange)
                        }
                    }
                    Spacer()
                }

                Spacer()

                HStack(alignment: .bottom) {
                    HStack(spacing: 5) {
                        Image(systemName: "hand.draw")
                            .font(.caption2)
                        Text("拖动旋转 · 双指缩放")
                            .font(.caption2.weight(.medium))
                    }
                    .foregroundStyle(XCTheme.secondaryText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())

                    Spacer()

                    Button {
                        withAnimation(XCTheme.springQuick) {
                            resetToken += 1
                        }
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(XCTheme.primaryText)
                            .frame(width: 32, height: 32)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("重置 3D 视角")
                }
            }
            .padding(12)
        }
        .background(
            colorScheme == .dark
                ? Color(red: 0.07, green: 0.075, blue: 0.09)
                : Color(red: 0.915, green: 0.930, blue: 0.952)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(XCTheme.border, lineWidth: 1)
        )
    }

    private func overlayBadge(text: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(XCTheme.primaryText)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
    }
}
