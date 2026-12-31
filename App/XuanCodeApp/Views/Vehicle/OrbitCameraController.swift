import CoreGraphics
import Foundation
import simd

/// 车辆 3D 展示轨道相机控制器：
/// - 拖动角度与手指位移成比例，松手带帧率无关惯性衰减；
/// - 俯仰角限幅防止穿地或翻车；
/// - 双指捏合缩放；
/// - 触摸瞬间立即接管并暂停自动旋转，松手闲置数秒后平滑恢复。
final class OrbitCameraController {
    // 默认展示视角（左前 45° 展厅视角；模型前向 +Z、左侧 +X、地面 y=0）
    let defaultYaw: Float = Float.pi / 4
    let defaultPitch: Float = 0.23
    private(set) var defaultDistance: Float = 3.40

    // 俯仰与缩放限幅
    let minPitch: Float = 0.06
    let maxPitch: Float = 1.05
    private(set) var minDistance: Float = 2.05
    private(set) var maxDistance: Float = 5.95

    // 惯性与自动旋转参数
    private let maxAngularVelocity: Float = 7.5
    private let inertiaDecayRate: Float = 6.5
    private let velocityEpsilon: Float = 0.015
    private let autoRotateDelay: TimeInterval = 3.0
    private let autoRotateSpeed: Float = 0.22
    private let autoRotateRampDuration: Float = 0.8

    private(set) var yaw: Float
    private(set) var pitch: Float
    private(set) var distance: Float

    private var yawVelocity: Float = 0
    private var pitchVelocity: Float = 0

    private var isTouching = false
    private var isPanning = false
    private var isPinching = false
    private var pinchBaseDistance: Float

    private var isResetting = false
    private var targetYaw: Float = Float.pi / 4
    private var targetPitch: Float = 0.23
    private var targetDistance: Float = 3.40
    private var hasUserInteracted = false
    private var autoRotateBlend: Float = 0
    private var lastInteractionTime: TimeInterval?

    var isUserInteracting: Bool {
        isTouching || isPanning || isPinching
    }

    /// 当用户双指拉近镜头观察细节时返回 true（用于自动显示不重叠的热点标签）。
    var isZoomedClose: Bool {
        let span = max(defaultDistance - minDistance, 0.01)
        return distance <= minDistance + span * 0.42
    }

    init() {
        self.yaw = defaultYaw
        self.pitch = defaultPitch
        self.distance = defaultDistance
        self.targetYaw = defaultYaw
        self.targetPitch = defaultPitch
        self.targetDistance = defaultDistance
        self.pinchBaseDistance = defaultDistance
    }

    /// 根据已加载模型的包围盒动态配置默认视距与缩放范围。
    func configureFraming(
        defaultDistance: Float,
        minDistance: Float,
        maxDistance: Float,
        snapIfUntouched: Bool
    ) {
        self.defaultDistance = defaultDistance
        self.minDistance = minDistance
        self.maxDistance = maxDistance
        self.distance = Self.clamp(self.distance, min: minDistance, max: maxDistance)
        if snapIfUntouched && !hasUserInteracted {
            self.distance = defaultDistance
            self.pinchBaseDistance = defaultDistance
        }
    }

    // MARK: - 触摸与手势交互

    func beginTouch() {
        hasUserInteracted = true
        isTouching = true
        isResetting = false
        yawVelocity = 0
        pitchVelocity = 0
        autoRotateBlend = 0
    }

    func endTouch(now: TimeInterval) {
        isTouching = false
        lastInteractionTime = now
    }

    func beginDrag() {
        hasUserInteracted = true
        isPanning = true
        isResetting = false
        yawVelocity = 0
        pitchVelocity = 0
        autoRotateBlend = 0
    }

    func applyDrag(deltaX: CGFloat, deltaY: CGFloat, viewportWidth: CGFloat) {
        let radiansPerPoint = Float.pi * 1.4 / max(Float(viewportWidth), 240.0)
        yaw -= Float(deltaX) * radiansPerPoint
        pitch = Self.clamp(pitch + Float(deltaY) * radiansPerPoint * 0.85, min: minPitch, max: maxPitch)
    }

    func endDrag(velocityX: CGFloat, velocityY: CGFloat, viewportWidth: CGFloat, now: TimeInterval) {
        isPanning = false
        lastInteractionTime = now

        let radiansPerPoint = Float.pi * 1.4 / max(Float(viewportWidth), 240.0)
        yawVelocity = Self.clamp(-Float(velocityX) * radiansPerPoint, min: -maxAngularVelocity, max: maxAngularVelocity)
        pitchVelocity = Self.clamp(Float(velocityY) * radiansPerPoint * 0.85, min: -maxAngularVelocity, max: maxAngularVelocity)

        if (pitch <= minPitch && pitchVelocity < 0) || (pitch >= maxPitch && pitchVelocity > 0) {
            pitchVelocity = 0
        }
    }

    func beginPinch() {
        hasUserInteracted = true
        isPinching = true
        isResetting = false
        pinchBaseDistance = distance
        yawVelocity = 0
        pitchVelocity = 0
        autoRotateBlend = 0
    }

    func updatePinch(scale: CGFloat) {
        let safeScale = max(Float(scale), 0.1)
        distance = Self.clamp(pinchBaseDistance / safeScale, min: minDistance, max: maxDistance)
    }

    func endPinch(now: TimeInterval) {
        isPinching = false
        lastInteractionTime = now
    }

    func requestReset() {
        targetYaw = defaultYaw
        targetPitch = defaultPitch
        targetDistance = defaultDistance
        isResetting = true
        yawVelocity = 0
        pitchVelocity = 0
        autoRotateBlend = 0
    }

    func focus(yaw newYaw: Float, pitch newPitch: Float, distance newDistance: Float? = nil) {
        targetYaw = newYaw
        targetPitch = Self.clamp(newPitch, min: minPitch, max: maxPitch)
        if let newDistance {
            targetDistance = Self.clamp(newDistance, min: minDistance, max: maxDistance)
        } else {
            targetDistance = distance
        }
        isResetting = true
        yawVelocity = 0
        pitchVelocity = 0
        autoRotateBlend = 0
    }

    // MARK: - 帧更新

    func update(deltaTime rawDT: TimeInterval, now: TimeInterval) {
        let dt = Float(min(max(rawDT, 0.0), 0.05))
        if lastInteractionTime == nil {
            lastInteractionTime = now
        }

        if isResetting {
            let lerpFactor = 1.0 - exp(-10.0 * dt)
            let yawDiff = Self.shortestAngleDelta(from: yaw, to: targetYaw)
            yaw += yawDiff * lerpFactor
            pitch += (targetPitch - pitch) * lerpFactor
            distance += (targetDistance - distance) * lerpFactor

            if abs(yawDiff) < 0.004 && abs(targetPitch - pitch) < 0.004 && abs(targetDistance - distance) < 0.01 {
                yaw = targetYaw
                pitch = targetPitch
                distance = targetDistance
                isResetting = false
                lastInteractionTime = now
            }
            return
        }

        if isTouching || isPanning || isPinching {
            autoRotateBlend = 0
            return
        }

        // 惯性衰减
        let hasInertia = abs(yawVelocity) > velocityEpsilon || abs(pitchVelocity) > velocityEpsilon
        if hasInertia {
            yaw += yawVelocity * dt
            let nextPitch = pitch + pitchVelocity * dt
            if nextPitch <= minPitch {
                pitch = minPitch
                pitchVelocity = 0
            } else if nextPitch >= maxPitch {
                pitch = maxPitch
                pitchVelocity = 0
            } else {
                pitch = nextPitch
            }

            let decay = exp(-inertiaDecayRate * dt)
            yawVelocity *= decay
            pitchVelocity *= decay

            if abs(yawVelocity) <= velocityEpsilon { yawVelocity = 0 }
            if abs(pitchVelocity) <= velocityEpsilon { pitchVelocity = 0 }

            lastInteractionTime = now
            autoRotateBlend = 0
            return
        }

        // 闲置超过延迟后平滑恢复缓慢自动旋转
        let idleTime = now - (lastInteractionTime ?? now)
        if idleTime >= autoRotateDelay {
            autoRotateBlend = min(1.0, autoRotateBlend + dt / autoRotateRampDuration)
            yaw += autoRotateSpeed * autoRotateBlend * dt
        } else {
            autoRotateBlend = 0
        }
    }

    func cameraPosition(target: SIMD3<Float>) -> SIMD3<Float> {
        let cosPitch = cos(pitch)
        let x = distance * cosPitch * sin(yaw)
        let y = distance * sin(pitch)
        let z = distance * cosPitch * cos(yaw)
        return target + SIMD3<Float>(x, y, z)
    }

    // MARK: - 数学辅助

    private static func clamp(_ value: Float, min minValue: Float, max maxValue: Float) -> Float {
        Swift.min(Swift.max(value, minValue), maxValue)
    }

    private static func shortestAngleDelta(from current: Float, to target: Float) -> Float {
        var delta = (target - current).truncatingRemainder(dividingBy: 2.0 * Float.pi)
        if delta > Float.pi {
            delta -= 2.0 * Float.pi
        } else if delta < -Float.pi {
            delta += 2.0 * Float.pi
        }
        return delta
    }
}
