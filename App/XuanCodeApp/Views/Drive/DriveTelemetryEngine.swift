import Combine
import Foundation
import SwiftUI

/// B48 驾驶舱实时模拟遥测引擎（20Hz 物理惯性平滑）：
/// - 驱动转速、增压压力、水温、油温、电瓶电压、进气温度与车速/档位
/// - 支持怠速 / 巡航 / 运动模式及「模拟加速」油门脉冲
@MainActor
final class DriveTelemetryEngine: ObservableObject {
    @Published var mode: DriveSimulationMode = .cruise
    @Published var isAccelerating: Bool = false

    @Published private(set) var rpm: Double = 2150
    @Published private(set) var boostBar: Double = 0.28
    @Published private(set) var coolantTempC: Double = 92.4
    @Published private(set) var oilTempC: Double = 99.6
    @Published private(set) var batteryVolts: Double = 14.1
    @Published private(set) var intakeTempC: Double = 28.5
    @Published private(set) var speedKMH: Int = 72
    @Published private(set) var gearLabel: String = "D6"

    @Published private(set) var rpmHistory: [Double] = Array(repeating: 2150, count: 30)
    @Published private(set) var boostHistory: [Double] = Array(repeating: 0.28, count: 30)
    @Published private(set) var coolantHistory: [Double] = Array(repeating: 92.4, count: 30)
    @Published private(set) var oilHistory: [Double] = Array(repeating: 99.6, count: 30)
    @Published private(set) var voltageHistory: [Double] = Array(repeating: 14.1, count: 30)
    @Published private(set) var intakeHistory: [Double] = Array(repeating: 28.5, count: 30)

    private var timerCancellable: AnyCancellable?
    private var tickTime: Double = 0
    private var sampleCounter = 0

    func start() {
        guard timerCancellable == nil else { return }
        timerCancellable = Timer.publish(every: 0.05, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.step(dt: 0.05)
            }
    }

    func stop() {
        timerCancellable?.cancel()
        timerCancellable = nil
    }

    func setMode(_ newMode: DriveSimulationMode) {
        mode = newMode
        XCHaptics.selection()
    }

    private func step(dt: Double) {
        tickTime += dt

        let targetRPM: Double
        let targetBoost: Double
        let targetCoolant: Double
        let targetOil: Double
        let targetVolts: Double
        let targetIntake: Double

        if isAccelerating {
            let wave = sin(tickTime * 4.5) * 280
            targetRPM = min(6650, max(4400, (mode == .sport ? 6250 : 5450) + wave))
            targetBoost = mode == .sport ? 1.28 + sin(tickTime * 5.0) * 0.08 : 1.05 + sin(tickTime * 4.2) * 0.07
            targetCoolant = 96.5
            targetOil = 109.5
            targetVolts = 14.4
            targetIntake = 38.2
        } else {
            switch mode {
            case .idle:
                targetRPM = 780 + sin(tickTime * 1.9) * 24 + cos(tickTime * 3.1) * 10
                targetBoost = -0.18 + sin(tickTime * 1.4) * 0.03
                targetCoolant = 90.2 + sin(tickTime * 0.25) * 0.6
                targetOil = 96.0 + sin(tickTime * 0.20) * 0.8
                targetVolts = 13.8 + sin(tickTime * 0.9) * 0.08
                targetIntake = 27.0 + sin(tickTime * 0.3) * 0.5
            case .cruise:
                targetRPM = 2150 + sin(tickTime * 0.9) * 210 + cos(tickTime * 1.8) * 65
                targetBoost = 0.26 + sin(tickTime * 0.95) * 0.16
                targetCoolant = 93.2 + sin(tickTime * 0.28) * 0.9
                targetOil = 100.8 + sin(tickTime * 0.22) * 1.1
                targetVolts = 14.1 + sin(tickTime * 0.7) * 0.08
                targetIntake = 29.8 + sin(tickTime * 0.35) * 0.8
            case .sport:
                targetRPM = 3650 + sin(tickTime * 1.7) * 780 + cos(tickTime * 2.9) * 190
                targetBoost = 0.72 + sin(tickTime * 1.65) * 0.34
                targetCoolant = 95.4 + sin(tickTime * 0.35) * 1.1
                targetOil = 106.4 + sin(tickTime * 0.25) * 1.4
                targetVolts = 14.3 + sin(tickTime * 1.1) * 0.09
                targetIntake = 34.4 + sin(tickTime * 0.4) * 1.2
            }
        }

        // 一阶指数平滑（模拟机械惯性与热容差异）
        let fastAlpha = isAccelerating ? 0.24 : 0.14
        let thermalAlpha = 0.04
        rpm += (targetRPM - rpm) * fastAlpha
        boostBar += (targetBoost - boostBar) * fastAlpha
        coolantTempC += (targetCoolant - coolantTempC) * thermalAlpha
        oilTempC += (targetOil - oilTempC) * thermalAlpha
        batteryVolts += (targetVolts - batteryVolts) * 0.08
        intakeTempC += (targetIntake - intakeTempC) * 0.05

        // 估算车速与档位
        switch mode {
        case .idle:
            speedKMH = isAccelerating ? Int(max(0, (rpm - 1200) * 0.012)) : 0
            gearLabel = isAccelerating ? "N" : "P"
        case .cruise:
            let base = isAccelerating ? 118.0 : 72.0 + sin(tickTime * 0.6) * 8.0
            speedKMH = Int(base)
            gearLabel = isAccelerating ? "D4" : "D6"
        case .sport:
            let base = isAccelerating ? 148.0 : 96.0 + sin(tickTime * 1.1) * 14.0
            speedKMH = Int(base)
            gearLabel = isAccelerating ? "S3" : "S4"
        }

        // 每 4 帧采样一次迷你曲线（保持 30 点流畅）
        sampleCounter += 1
        if sampleCounter >= 4 {
            sampleCounter = 0
            push(&rpmHistory, rpm)
            push(&boostHistory, boostBar)
            push(&coolantHistory, coolantTempC)
            push(&oilHistory, oilTempC)
            push(&voltageHistory, batteryVolts)
            push(&intakeHistory, intakeTempC)
        }
    }

    private func push(_ array: inout [Double], _ value: Double) {
        array.append(value)
        if array.count > 30 {
            array.removeFirst(array.count - 30)
        }
    }
}
