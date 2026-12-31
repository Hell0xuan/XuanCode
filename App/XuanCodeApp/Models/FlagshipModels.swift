import Foundation
import SwiftUI
import XuanCodeCore
import simd

// MARK: - 底部四大模块导航

enum MainTab: String, CaseIterable, Identifiable {
    case studio
    case health
    case drive
    case lab

    var id: String { rawValue }

    var title: String {
        switch self {
        case .studio: return "编码"
        case .health: return "健康"
        case .drive: return "驾驶舱"
        case .lab: return "实验室"
        }
    }

    var englishTitle: String {
        switch self {
        case .studio: return "Studio"
        case .health: return "Health"
        case .drive: return "Drive"
        case .lab: return "Lab"
        }
    }

    var iconName: String {
        switch self {
        case .studio: return "slider.horizontal.3"
        case .health: return "heart.text.square"
        case .drive: return "gauge.with.needle"
        case .lab: return "flask"
        }
    }
}

// MARK: - 3D 外观演示（车漆 / 灯光 / 后视镜）

enum VehiclePaintOption: String, CaseIterable, Identifiable, Equatable {
    case carbonBlack
    case mineralWhite
    case brooklynGrey
    case melbourneRed
    case portimaoBlue

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .carbonBlack: return "碳黑"
        case .mineralWhite: return "矿石白"
        case .brooklynGrey: return "布鲁克林灰"
        case .melbourneRed: return "墨尔本红"
        case .portimaoBlue: return "波尔蒂芒蓝"
        }
    }

    var codeLabel: String {
        switch self {
        case .carbonBlack: return "416"
        case .mineralWhite: return "A96"
        case .brooklynGrey: return "C4P"
        case .melbourneRed: return "A75"
        case .portimaoBlue: return "C31"
        }
    }

    var rgb: (r: Double, g: Double, b: Double) {
        switch self {
        case .carbonBlack: return (0.035, 0.042, 0.062)
        case .mineralWhite: return (0.92, 0.93, 0.95)
        case .brooklynGrey: return (0.54, 0.57, 0.61)
        case .melbourneRed: return (0.60, 0.04, 0.06)
        case .portimaoBlue: return (0.04, 0.20, 0.58)
        }
    }

    var metallic: Float {
        switch self {
        case .carbonBlack: return 0.88
        case .mineralWhite: return 0.35
        case .brooklynGrey: return 0.42
        case .melbourneRed: return 0.78
        case .portimaoBlue: return 0.82
        }
    }

    var roughness: Float {
        switch self {
        case .carbonBlack: return 0.24
        case .mineralWhite: return 0.22
        case .brooklynGrey: return 0.26
        case .melbourneRed: return 0.22
        case .portimaoBlue: return 0.22
        }
    }

    var swatchColor: Color {
        let c = rgb
        return Color(red: c.r, green: c.g, blue: c.b)
    }

    var isLightColor: Bool {
        self == .mineralWhite || self == .brooklynGrey
    }
}

struct VehicleHardwareDemoState: Equatable {
    var paint: VehiclePaintOption = .carbonBlack
    var headlightsOn: Bool = false
    var brakeLightsOn: Bool = false
    var mirrorsFolded: Bool = false
}

// MARK: - 3D 车身热点（7 大编码分类）

enum VehicleHotspotKind: String, CaseIterable, Identifiable {
    case headlights
    case taillights
    case mirrors
    case infotainment
    case cluster
    case seats
    case climate

    var id: String { rawValue }

    var title: String {
        switch self {
        case .headlights: return "大灯"
        case .taillights: return "尾灯"
        case .mirrors: return "后视镜"
        case .infotainment: return "中控"
        case .cluster: return "仪表"
        case .seats: return "座椅"
        case .climate: return "空调"
        }
    }

    var iconName: String {
        switch self {
        case .headlights: return "headlight.high.beam"
        case .taillights: return "car.rear.waves.up"
        case .mirrors: return "mirror.side.right"
        case .infotainment: return "display"
        case .cluster: return "gauge.with.dots.needle.33percent"
        case .seats: return "carseat.left"
        case .climate: return "wind"
        }
    }

    var ecuShortName: String {
        switch self {
        case .headlights, .taillights, .mirrors, .seats: return "BDC_BODY3"
        case .infotainment: return "HU_MGU"
        case .cluster: return "KOMBI"
        case .climate: return "IHKA4"
        }
    }

    var summary: String {
        switch self {
        case .headlights: return "迎宾光毯、日行灯亮度与自动远光逻辑"
        case .taillights: return "尾灯常亮、刹车闪烁警示与回家照明"
        case .mirrors: return "锁车自动折耳、倒车右镜下翻与延迟设置"
        case .infotainment: return "开机欢迎界面、提示音风格与 CarPlay 显示"
        case .cluster: return "仪表主题布局、数字车速与换挡提示"
        case .seats: return "上车迎宾退让、加热档位与腰托记忆"
        case .climate: return "熄火空调状态记忆、循环风门与除雾联动"
        }
    }

    /// 归一化车身局部锚点（车长约 2.35m，前向 +Z，左驾 +X，地面 y=0；错开排布保证初始 45° 视角不重叠）
    var localAnchor: SIMD3<Float> {
        switch self {
        case .headlights:   return SIMD3<Float>(0.34, 0.27, 1.02)
        case .climate:      return SIMD3<Float>(-0.26, 0.34, 0.42)
        case .infotainment: return SIMD3<Float>(-0.18, 0.57, 0.12)
        case .cluster:      return SIMD3<Float>(0.22, 0.57, 0.34)
        case .mirrors:      return SIMD3<Float>(0.52, 0.39, 0.26)
        case .seats:        return SIMD3<Float>(0.28, 0.46, -0.36)
        case .taillights:   return SIMD3<Float>(0.34, 0.35, -0.98)
        }
    }

    /// 点击热点后可选的平滑聚焦角度
    var focusView: (yaw: Float, pitch: Float) {
        switch self {
        case .headlights:   return (0.48, 0.20)
        case .taillights:   return (2.68, 0.22)
        case .mirrors:      return (1.28, 0.24)
        case .infotainment: return (0.72, 0.44)
        case .cluster:      return (0.62, 0.46)
        case .seats:        return (1.52, 0.38)
        case .climate:      return (-0.72, 0.44)
        }
    }

    /// 与 DemoCodingDatabase 关联的参数 ID
    var relatedParameterIDs: [String] {
        switch self {
        case .headlights:   return ["demo-bdc-welcome-dur"]
        case .taillights:   return ["demo-bdc-welcome-dur"]
        case .mirrors:      return ["demo-bdc-mirror-fold"]
        case .infotainment: return ["demo-mgu-startup-notice", "demo-mgu-chime-style"]
        case .cluster:      return ["demo-kombi-theme"]
        case .seats:        return ["demo-bdc-ambient-mem"]
        case .climate:      return ["demo-ihka-ac-mem"]
        }
    }

    /// 该部位额外的演示概念项（仅用于分类抽屉灵感展示，不写入真车）
    var showcaseItems: [String] {
        switch self {
        case .headlights:
            return ["迎宾灯延长至 60 秒", "日间行车灯菜单独立开关", "转向灯轻拨闪 5 次"]
        case .taillights:
            return ["日行灯同步点亮尾灯", "紧急制动高亮频闪", "锁车双闪确认次数"]
        case .mirrors:
            return ["锁车 0.5 秒自动折叠", "倒车右外后视镜下翻角度", "展开车速阈值微调"]
        case .infotainment:
            return ["开机启动提示简化", "系统提示音风格切换", "倒车影像辅助线配色"]
        case .cluster:
            return ["运动主题数字车速", "瞬时油耗条响应平滑", "开机欢迎动画"]
        case .seats:
            return ["氛围灯与座椅记忆联动", "主驾熄火迎宾退让", "座椅加热默认档位记忆"]
        case .climate:
            return ["空调开关状态记忆", "内循环自动切换灵敏度", "启动后风量柔启曲线"]
        }
    }
}

// MARK: - Studio 风格预设包

struct StylePresetParameterTarget: Identifiable, Equatable {
    let ecuShortName: String
    let parameterID: String
    let value: UInt8
    let summary: String

    var id: String { "\(ecuShortName):\(parameterID)" }
}

struct StylePresetPack: Identifiable, Equatable {
    let id: String
    let name: String
    let englishName: String
    let tagline: String
    let iconName: String
    let targets: [StylePresetParameterTarget]
    let previewHardware: VehicleHardwareDemoState

    static let allPresets: [StylePresetPack] = [
        StylePresetPack(
            id: "preset-comfort",
            name: "舒适",
            englishName: "Comfort",
            tagline: "柔和座舱提示 · 空调与氛围灯记忆 · 锁车 0.5 秒折耳",
            iconName: "leaf",
            targets: [
                StylePresetParameterTarget(ecuShortName: "BDC_BODY3", parameterID: "demo-bdc-ambient-mem", value: 0x01, summary: "氛围灯场景记忆：开启"),
                StylePresetParameterTarget(ecuShortName: "BDC_BODY3", parameterID: "demo-bdc-welcome-dur", value: 0x01, summary: "迎宾灯时长：中 (20s)"),
                StylePresetParameterTarget(ecuShortName: "BDC_BODY3", parameterID: "demo-bdc-mirror-fold", value: 0x01, summary: "锁车折叠延迟：0.5 秒"),
                StylePresetParameterTarget(ecuShortName: "HU_MGU", parameterID: "demo-mgu-chime-style", value: 0x01, summary: "提示音风格：柔和"),
                StylePresetParameterTarget(ecuShortName: "KOMBI", parameterID: "demo-kombi-theme", value: 0x00, summary: "仪表主题：经典"),
                StylePresetParameterTarget(ecuShortName: "IHKA4", parameterID: "demo-ihka-ac-mem", value: 0x01, summary: "空调状态记忆：开启")
            ],
            previewHardware: VehicleHardwareDemoState(
                paint: .mineralWhite,
                headlightsOn: true,
                brakeLightsOn: false,
                mirrorsFolded: false
            )
        ),
        StylePresetPack(
            id: "preset-sport",
            name: "运动",
            englishName: "Sport",
            tagline: "运动仪表主题 · 清脆提示音 · 简化开机弹窗 · 即刻响应",
            iconName: "flame",
            targets: [
                StylePresetParameterTarget(ecuShortName: "BDC_BODY3", parameterID: "demo-bdc-ambient-mem", value: 0x01, summary: "氛围灯场景记忆：开启"),
                StylePresetParameterTarget(ecuShortName: "BDC_BODY3", parameterID: "demo-bdc-welcome-dur", value: 0x00, summary: "迎宾灯时长：短 (10s)"),
                StylePresetParameterTarget(ecuShortName: "BDC_BODY3", parameterID: "demo-bdc-mirror-fold", value: 0x00, summary: "锁车折叠延迟：立即"),
                StylePresetParameterTarget(ecuShortName: "HU_MGU", parameterID: "demo-mgu-startup-notice", value: 0x00, summary: "启动提示弹窗：简化"),
                StylePresetParameterTarget(ecuShortName: "HU_MGU", parameterID: "demo-mgu-chime-style", value: 0x02, summary: "提示音风格：清脆"),
                StylePresetParameterTarget(ecuShortName: "KOMBI", parameterID: "demo-kombi-theme", value: 0x01, summary: "仪表主题：运动")
            ],
            previewHardware: VehicleHardwareDemoState(
                paint: .portimaoBlue,
                headlightsOn: true,
                brakeLightsOn: true,
                mirrorsFolded: false
            )
        ),
        StylePresetPack(
            id: "preset-showcar",
            name: "展示",
            englishName: "Showcar",
            tagline: "碳黑展厅姿态 · 迎宾光毯最长 60s · 灯光全开 · 折叠演示",
            iconName: "sparkles",
            targets: [
                StylePresetParameterTarget(ecuShortName: "BDC_BODY3", parameterID: "demo-bdc-ambient-mem", value: 0x01, summary: "氛围灯场景记忆：开启"),
                StylePresetParameterTarget(ecuShortName: "BDC_BODY3", parameterID: "demo-bdc-welcome-dur", value: 0x03, summary: "迎宾灯时长：延长 (60s)"),
                StylePresetParameterTarget(ecuShortName: "BDC_BODY3", parameterID: "demo-bdc-mirror-fold", value: 0x02, summary: "锁车折叠延迟：1.0 秒"),
                StylePresetParameterTarget(ecuShortName: "HU_MGU", parameterID: "demo-mgu-startup-notice", value: 0x00, summary: "启动提示弹窗：简化"),
                StylePresetParameterTarget(ecuShortName: "KOMBI", parameterID: "demo-kombi-theme", value: 0x02, summary: "仪表主题：极简")
            ],
            previewHardware: VehicleHardwareDemoState(
                paint: .carbonBlack,
                headlightsOn: true,
                brakeLightsOn: true,
                mirrorsFolded: true
            )
        )
    ]
}

// MARK: - Studio 编码时间线与回滚演示

struct CodingTimelineEvent: Identifiable, Equatable {
    let id: UUID
    let timestamp: Date
    let title: String
    let subtitle: String
    let diffSummary: String
    let checksumShort: String
    let isRollback: Bool
    let snapshotHardware: VehicleHardwareDemoState
    let snapshotPresetID: String?

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        title: String,
        subtitle: String,
        diffSummary: String,
        checksumShort: String,
        isRollback: Bool = false,
        snapshotHardware: VehicleHardwareDemoState = VehicleHardwareDemoState(),
        snapshotPresetID: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.title = title
        self.subtitle = subtitle
        self.diffSummary = diffSummary
        self.checksumShort = checksumShort
        self.isRollback = isRollback
        self.snapshotHardware = snapshotHardware
        self.snapshotPresetID = snapshotPresetID
    }

    static func makeInitialDemoEvents() -> [CodingTimelineEvent] {
        let now = Date()
        return [
            CodingTimelineEvent(
                timestamp: now.addingTimeInterval(-3600 * 2.4),
                title: "应用「舒适 Comfort」预设包",
                subtitle: "BDC_BODY3 · HU_MGU · IHKA4（DEMO 演示）",
                diffSummary: "暂存 6 项参数，迎宾灯 20s / 折耳 0.5s",
                checksumShort: "9A4F2C18",
                snapshotHardware: VehicleHardwareDemoState(paint: .carbonBlack, headlightsOn: false, brakeLightsOn: false, mirrorsFolded: false),
                snapshotPresetID: "preset-comfort"
            ),
            CodingTimelineEvent(
                timestamp: now.addingTimeInterval(-3600 * 26),
                title: "KOMBI 仪表主题 Dry-Run 演练",
                subtitle: "CAFD_DEMO_KMB_01 · v001.002.005",
                diffSummary: "DG 0x3002 [Byte 0]: 0x00 → 0x10",
                checksumShort: "71E0B4A2",
                snapshotHardware: VehicleHardwareDemoState(paint: .carbonBlack, headlightsOn: false, brakeLightsOn: false, mirrorsFolded: false),
                snapshotPresetID: nil
            ),
            CodingTimelineEvent(
                timestamp: now.addingTimeInterval(-3600 * 72),
                title: "出厂基线只读快照",
                subtitle: "全车 6 个演示 ECU SHA-256 备份完成",
                diffSummary: "基准状态，0 处变更",
                checksumShort: "3C8D11E9",
                snapshotHardware: VehicleHardwareDemoState(paint: .carbonBlack, headlightsOn: false, brakeLightsOn: false, mirrorsFolded: false),
                snapshotPresetID: nil
            )
        ]
    }
}

// MARK: - Studio 一句话自然语言编码搜索

struct NaturalLanguageCodingResult: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let ecuShortName: String
    let hotspot: VehicleHotspotKind
    let parameterID: String?
    let badgeText: String
    let riskLevel: RiskLevel
    let addressSummary: String
    let recommendedValue: UInt8?
    let recommendedLabel: String?
}

enum NaturalLanguageCodingMatcher {
    static let suggestedQueries: [String] = [
        "锁车自动折耳",
        "迎宾灯久一点",
        "运动仪表",
        "空调记住上次",
        "开机弹窗简化",
        "氛围灯记忆"
    ]

    private static let keywordAliases: [String: [String]] = [
        "demo-bdc-mirror-fold": ["折耳", "折叠", "后视镜", "锁车", "耳朵", "mirror"],
        "demo-bdc-welcome-dur": ["迎宾", "大灯", "尾灯", "伴我回家", "灯光", "久一点", "时间", "light"],
        "demo-bdc-ambient-mem": ["氛围灯", "座椅", "场景", "记忆", "灯带", "ambient"],
        "demo-mgu-startup-notice": ["弹窗", "开机", "启动", "警告", "中控", "免责", "简化"],
        "demo-mgu-chime-style": ["提示音", "声音", "音响", "清脆", "柔和", "chime", "中控"],
        "demo-kombi-theme": ["仪表", "运动", "主题", "极简", "经典", "表盘", "kombi"],
        "demo-ihka-ac-mem": ["空调", "冷气", "记住", "记忆", "温度", "ac", "ihka"]
    ]

    static func search(query: String, database: CodingDatabase?) -> [NaturalLanguageCodingResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var results: [NaturalLanguageCodingResult] = []

        if let database {
            for set in database.ecuRuleSets {
                for param in set.parameters {
                    let aliases = keywordAliases[param.id] ?? []
                    let haystack = ([param.name, param.description, set.ecu] + aliases).joined(separator: " ").lowercased()
                    let matched = trimmed.isEmpty || matchesQuery(trimmed, in: haystack, aliases: aliases)
                    if matched {
                        let hotspot = hotspotFor(ecu: set.ecu, paramID: param.id)
                        let recommended = param.options.last
                        results.append(
                            NaturalLanguageCodingResult(
                                id: "\(set.ecu)-\(param.id)",
                                title: param.name.replacingOccurrences(of: "示例：", with: ""),
                                subtitle: param.description.replacingOccurrences(of: "【演示占位】", with: ""),
                                ecuShortName: set.ecu,
                                hotspot: hotspot,
                                parameterID: param.id,
                                badgeText: param.isDemoPlaceholder ? "DEMO" : "已导入",
                                riskLevel: param.riskLevel,
                                addressSummary: "\(set.ecu) · \(param.hexDataGroup)[\(param.byteOffset)] &\(param.hexMask)",
                                recommendedValue: recommended?.value,
                                recommendedLabel: recommended?.label
                            )
                        )
                    }
                }
            }
        }

        // 若自然语言涉及灯光/刹车灯等直观演示项，补充快速互动指引
        if !trimmed.isEmpty {
            if ["刹车", "尾灯", "频闪", "制动"].contains(where: { trimmed.contains($0) }) {
                results.insert(
                    NaturalLanguageCodingResult(
                        id: "concept-brake-light",
                        title: "刹车灯 / 尾灯点亮预览",
                        subtitle: "在 3D 影棚直接点亮尾部刹车灯并投影红光，关联 BDC_BODY3。",
                        ecuShortName: "BDC_BODY3",
                        hotspot: .taillights,
                        parameterID: "demo-bdc-welcome-dur",
                        badgeText: "3D 互动",
                        riskLevel: .low,
                        addressSummary: "BDC_BODY3 · 尾部光效演示",
                        recommendedValue: 0x03,
                        recommendedLabel: "延长 (60s)"
                    ),
                    at: 0
                )
            }
            if ["大灯", "远光", "车灯", "激光"].contains(where: { trimmed.contains($0) }) && results.isEmpty {
                results.append(
                    NaturalLanguageCodingResult(
                        id: "concept-headlight",
                        title: "前大灯照明与迎宾演示",
                        subtitle: "在 3D 影棚开启前大灯并在地面投射光锥效果，关联 BDC_BODY3。",
                        ecuShortName: "BDC_BODY3",
                        hotspot: .headlights,
                        parameterID: "demo-bdc-welcome-dur",
                        badgeText: "3D 互动",
                        riskLevel: .low,
                        addressSummary: "BDC_BODY3 · 前部光效演示",
                        recommendedValue: 0x02,
                        recommendedLabel: "长 (40s)"
                    )
                )
            }
        }

        return results
    }

    private static func matchesQuery(_ query: String, in haystack: String, aliases: [String]) -> Bool {
        if haystack.contains(query) { return true }
        let tokens = query.split(whereSeparator: { $0.isWhitespace || $0 == "，" || $0 == "、" }).map(String.init)
        if tokens.count > 1 && tokens.allSatisfy({ haystack.contains($0) }) { return true }
        for alias in aliases where query.contains(alias.lowercased()) || alias.lowercased().contains(query) {
            return true
        }
        // 汉字 2-gram 模糊命中
        if query.count >= 2 {
            let chars = Array(query)
            for i in 0..<(chars.count - 1) {
                let bigram = String(chars[i...i+1])
                if haystack.contains(bigram) { return true }
            }
        }
        return false
    }

    private static func hotspotFor(ecu: String, paramID: String) -> VehicleHotspotKind {
        if paramID.contains("mirror") { return .mirrors }
        if paramID.contains("welcome") { return .headlights }
        if paramID.contains("ambient") { return .seats }
        switch ecu {
        case "HU_MGU": return .infotainment
        case "KOMBI": return .cluster
        case "IHKA4": return .climate
        default: return .headlights
        }
    }
}

// MARK: - Health 健康模块模型

enum DTCSeverity: String, Equatable {
    case info
    case minor
    case moderate
    case critical

    var label: String {
        switch self {
        case .info: return "提示"
        case .minor: return "轻微"
        case .moderate: return "建议检修"
        case .critical: return "紧急"
        }
    }

    var penaltyScore: Int {
        switch self {
        case .info: return 1
        case .minor: return 3
        case .moderate: return 6
        case .critical: return 14
        }
    }

    var tone: XCBadge.Tone {
        switch self {
        case .info: return .accent
        case .minor: return .neutral
        case .moderate: return .caution
        case .critical: return .danger
        }
    }
}

struct DemoDTCRecord: Identifiable, Equatable {
    let id: String
    let code: String
    let ecuShortName: String
    let severity: DTCSeverity
    let title: String
    let plainExplanation: String
    let possibleCauses: [String]
    let drivingImpact: String
    let estimatedCostRange: String
    let recommendedTiming: String
    var isAcknowledged: Bool = false

    static let initialDemoRecords: [DemoDTCRecord] = [
        DemoDTCRecord(
            id: "dtc-1",
            code: "8041B6",
            ecuShortName: "BDC_BODY3",
            severity: .minor,
            title: "左外后视镜照地灯偶发开路",
            plainExplanation: "大白话：解锁时左后视镜底下的迎宾小灯偶尔接触不良，不影响行车安全，只是晚上可能一侧不亮。",
            possibleCauses: [
                "门线束插头轻微氧化或受潮",
                "LED 照地灯灯珠老化",
                "洗车高压水枪直射接缝"
            ],
            drivingImpact: "无动力与安全影响，仅影响夜间迎宾照明。",
            estimatedCostRange: "¥180 – ¥420",
            recommendedTiming: "下次常规保养时顺便检查"
        ),
        DemoDTCRecord(
            id: "dtc-2",
            code: "E12C1F",
            ecuShortName: "IHKA4",
            severity: .info,
            title: "空调外循环微尘传感器信号偏高",
            plainExplanation: "大白话：检测空气质量的小传感器觉得外面灰比较大，自动切回内循环了，多半是滤芯快积灰。",
            possibleCauses: [
                "空调滤芯接近更换周期",
                "传感器表面附着油膜或浮尘"
            ],
            drivingImpact: "空调制冷制热正常，自动循环切换可能偏敏感。",
            estimatedCostRange: "¥260 – ¥520",
            recommendedTiming: "配合空调滤芯更换周期处理"
        ),
        DemoDTCRecord(
            id: "dtc-3",
            code: "801C20",
            ecuShortName: "BDC_BODY3",
            severity: .moderate,
            title: "蓄电池静态放电偏高历史记录",
            plainExplanation: "大白话：前阵子停车锁车后有个用电设备多耗了点电，常见于常开哨兵的行车记录仪，建议盯紧电压。",
            possibleCauses: [
                "OBD 或降压线取电的记录仪长时间待机",
                "短途通勤过多导致电瓶长期未满充",
                "蓄电池使用超过 4 年衰减"
            ],
            drivingImpact: "目前启动正常；若长期停放可能出现“请启动发动机充电”提示。",
            estimatedCostRange: "¥0 – ¥1,680",
            recommendedTiming: "2 周内测量静置电压（建议 ≥ 12.4V）"
        )
    ]
}

struct MaintenanceItem: Identifiable, Equatable {
    let id: String
    let title: String
    let iconName: String
    let remainingKM: Int
    let totalIntervalKM: Int
    let remainingDays: Int
    let note: String

    var remainingRatio: Double {
        guard totalIntervalKM > 0 else { return 0 }
        return max(0, min(1, Double(remainingKM) / Double(totalIntervalKM)))
    }

    var isUrgent: Bool {
        remainingKM <= 2500 || remainingDays <= 45
    }

    static let initialDemoItems: [MaintenanceItem] = [
        MaintenanceItem(
            id: "cbs-oil",
            title: "发动机机油与机滤",
            iconName: "drop",
            remainingKM: 2400,
            totalIntervalKM: 10000,
            remainingDays: 58,
            note: "建议 0W-20 LL-17 FE+ 规范全合成机油"
        ),
        MaintenanceItem(
            id: "cbs-brake-fluid",
            title: "制动液",
            iconName: "exclamationmark.brakesignal",
            remainingKM: 12800,
            totalIntervalKM: 30000,
            remainingDays: 196,
            note: "每 2 年定期更换，保障脚感与防气阻"
        ),
        MaintenanceItem(
            id: "cbs-microfilter",
            title: "空调微尘滤芯",
            iconName: "aqi.medium",
            remainingKM: 3800,
            totalIntervalKM: 20000,
            remainingDays: 84,
            note: "建议选择活性炭双效滤芯"
        ),
        MaintenanceItem(
            id: "cbs-front-pads",
            title: "前刹车片",
            iconName: "circle.dashed",
            remainingKM: 18500,
            totalIntervalKM: 40000,
            remainingDays: 340,
            note: "当前余量健康，无异常偏磨"
        ),
        MaintenanceItem(
            id: "cbs-spark",
            title: "火花塞（B48）",
            iconName: "bolt.fill",
            remainingKM: 21000,
            totalIntervalKM: 40000,
            remainingDays: 420,
            note: "高功率工况建议按期检查间隙"
        )
    ]
}

// MARK: - Drive 驾驶舱模块模型

enum DriveGaugeLayout: String, CaseIterable, Identifiable {
    case triCluster
    case sixGrid
    case telemetryStrip

    var id: String { rawValue }

    var title: String {
        switch self {
        case .triCluster: return "三联经典"
        case .sixGrid: return "六宫全览"
        case .telemetryStrip: return "极简数显"
        }
    }

    var iconName: String {
        switch self {
        case .triCluster: return "gauge.with.dots.needle.67percent"
        case .sixGrid: return "square.grid.3x2"
        case .telemetryStrip: return "list.dash.header.rectangle"
        }
    }
}

enum DriveSimulationMode: String, CaseIterable, Identifiable {
    case idle
    case cruise
    case sport

    var id: String { rawValue }

    var title: String {
        switch self {
        case .idle: return "怠速"
        case .cruise: return "巡航"
        case .sport: return "运动"
        }
    }
}

struct DrivingLogEntry: Identifiable, Equatable {
    let id: UUID
    let dateText: String
    let routeTitle: String
    let distanceKM: Double
    let durationMinutes: Int
    let avgFuelLPer100KM: Double
    let peakBoostBar: Double
    let maxOilTempC: Int
    let drivingScore: Int
    let highlightNote: String

    static let initialDemoLogs: [DrivingLogEntry] = [
        DrivingLogEntry(
            id: UUID(),
            dateText: "今天 08:25",
            routeTitle: "张江高科 → 陆家嘴环路",
            distanceKM: 16.4,
            durationMinutes: 32,
            avgFuelLPer100KM: 8.6,
            peakBoostBar: 0.72,
            maxOilTempC: 101,
            drivingScore: 91,
            highlightNote: "早高峰平顺巡航，水温与油温升温曲线标准"
        ),
        DrivingLogEntry(
            id: UUID(),
            dateText: "昨天 21:40",
            routeTitle: "中环外圈 → 虹桥枢纽",
            distanceKM: 28.7,
            durationMinutes: 27,
            avgFuelLPer100KM: 7.4,
            peakBoostBar: 1.18,
            maxOilTempC: 106,
            drivingScore: 88,
            highlightNote: "高速段短暂 Sport 加速，增压泄压响应干脆"
        ),
        DrivingLogEntry(
            id: UUID(),
            dateText: "周六 14:10",
            routeTitle: "淀山湖环湖公路",
            distanceKM: 54.2,
            durationMinutes: 64,
            avgFuelLPer100KM: 7.9,
            peakBoostBar: 1.24,
            maxOilTempC: 109,
            drivingScore: 94,
            highlightNote: "连续弯道节奏流畅，进气温度控制在 34°C 内"
        ),
        DrivingLogEntry(
            id: UUID(),
            dateText: "上周四 19:05",
            routeTitle: "静安寺 → 滨江大道",
            distanceKM: 11.8,
            durationMinutes: 29,
            avgFuelLPer100KM: 9.8,
            peakBoostBar: 0.58,
            maxOilTempC: 99,
            drivingScore: 85,
            highlightNote: "拥堵路段启停频繁，电瓶电压全程维持 ≥ 14.0V"
        ),
        DrivingLogEntry(
            id: UUID(),
            dateText: "上周日 07:30",
            routeTitle: "浦东机场高速往返",
            distanceKM: 68.5,
            durationMinutes: 58,
            avgFuelLPer100KM: 6.9,
            peakBoostBar: 0.96,
            maxOilTempC: 104,
            drivingScore: 96,
            highlightNote: "巡航经济性最佳行程，水温稳态 94°C"
        )
    ]
}

// MARK: - Lab 实验室模块模型

enum HiddenFeatureCategory: String, CaseIterable, Identifiable {
    case all
    case lighting
    case cockpit
    case driving
    case convenience

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .lighting: return "灯光"
        case .cockpit: return "座舱"
        case .driving: return "驾驶"
        case .convenience: return "便捷"
        }
    }
}

struct HiddenFeatureItem: Identifiable, Equatable {
    let id: String
    let title: String
    let category: HiddenFeatureCategory
    let ecuShortName: String
    let iconName: String
    let summary: String
    let detailEffect: String
    let precondition: String
    let riskLevel: RiskLevel
    let studioSearchKeyword: String

    static let allItems: [HiddenFeatureItem] = [
        HiddenFeatureItem(
            id: "hf-mirror-fold",
            title: "锁车自动折耳",
            category: .convenience,
            ecuShortName: "BDC_BODY3",
            iconName: "mirror.side.right",
            summary: "轻按锁车立即或 0.5 秒折叠外后视镜",
            detailEffect: "缩短原厂长按锁车折叠延迟，避免狭窄车位剐蹭，同时可直观确认车辆已上锁。",
            precondition: "需配备电动折叠后视镜硬件",
            riskLevel: .low,
            studioSearchKeyword: "锁车自动折耳"
        ),
        HiddenFeatureItem(
            id: "hf-welcome-60",
            title: "迎宾光毯延长",
            category: .lighting,
            ecuShortName: "BDC_BODY3",
            iconName: "headlight.high.beam",
            summary: "解锁迎宾灯与光毯持续最长 60 秒",
            detailEffect: "夜间地库寻车时延长天使眼与车侧迎宾灯点亮时长，离车回家同样受用。",
            precondition: "BDC_BODY3 灯光通道正常",
            riskLevel: .low,
            studioSearchKeyword: "迎宾灯久一点"
        ),
        HiddenFeatureItem(
            id: "hf-drl-tail",
            title: "日行灯同步尾灯",
            category: .lighting,
            ecuShortName: "BDC_BODY3",
            iconName: "car.rear.waves.up",
            summary: "白天开启日行灯时后尾灯一并点亮",
            detailEffect: "在阴雨、地库出口与隧道场景下显著提升后方辨识度，视觉姿态也更完整。",
            precondition: "无额外硬件要求",
            riskLevel: .low,
            studioSearchKeyword: "尾灯"
        ),
        HiddenFeatureItem(
            id: "hf-sport-cluster",
            title: "运动主题仪表",
            category: .cockpit,
            ecuShortName: "KOMBI",
            iconName: "gauge.with.needle",
            summary: "解锁更激进的刻度视觉与中心读数",
            detailEffect: "将仪表主题切换为更紧凑的运动/极简风格，强化转速与车速读取效率。",
            precondition: "全液晶仪表 KOMBI",
            riskLevel: .medium,
            studioSearchKeyword: "运动仪表"
        ),
        HiddenFeatureItem(
            id: "hf-ac-mem",
            title: "空调状态记忆",
            category: .convenience,
            ecuShortName: "IHKA4",
            iconName: "wind",
            summary: "熄火后保持上次空调开关与风量逻辑",
            detailEffect: "告别每次着车自动弹开空调压缩机，冬夏用车更加随心。",
            precondition: "自动空调 IHKA4",
            riskLevel: .low,
            studioSearchKeyword: "空调记住上次"
        ),
        HiddenFeatureItem(
            id: "hf-ambient-mem",
            title: "氛围灯场景记忆",
            category: .cockpit,
            ecuShortName: "BDC_BODY3",
            iconName: "sparkles",
            summary: "保留个性化多色氛围灯方案与亮度",
            detailEffect: "与驾驶模式解耦，即使切换 Comfort/Sport 依然维持你喜欢的座舱光线氛围。",
            precondition: "原厂氛围灯组件",
            riskLevel: .low,
            studioSearchKeyword: "氛围灯记忆"
        ),
        HiddenFeatureItem(
            id: "hf-startup-clean",
            title: "开机提示简化",
            category: .cockpit,
            ecuShortName: "HU_MGU",
            iconName: "display",
            summary: "减少启动时中控安全免责声明停留",
            detailEffect: "上电更快直达主屏或 CarPlay 界面，提升每日通勤第一眼的清爽感。",
            precondition: "HU_MGU 主机",
            riskLevel: .low,
            studioSearchKeyword: "开机弹窗简化"
        ),
        HiddenFeatureItem(
            id: "hf-chime",
            title: "提示音风格定制",
            category: .cockpit,
            ecuShortName: "HU_MGU",
            iconName: "waveform",
            summary: "切换标准 / 柔和 / 清脆系统提示音",
            detailEffect: "调整安全带、车门未关、倒车雷达等提示音色，减少刺耳感。",
            precondition: "原厂功放或主机直推",
            riskLevel: .medium,
            studioSearchKeyword: "提示音"
        ),
        HiddenFeatureItem(
            id: "hf-blink5",
            title: "轻拨转向闪 5 次",
            category: .driving,
            ecuShortName: "BDC_BODY3",
            iconName: "arrow.left.arrow.right",
            summary: "高速变道轻拨拨杆从 3 次扩展为 5 次",
            detailEffect: "更符合高速多车道变道节奏，减少持续压住拨杆的操作负担。",
            precondition: "无额外硬件要求（部分 I-Level 限 3 次）",
            riskLevel: .medium,
            studioSearchKeyword: "迎宾灯"
        ),
        HiddenFeatureItem(
            id: "hf-comfort-seat",
            title: "座椅迎宾退让",
            category: .convenience,
            ecuShortName: "SM2 / BDC",
            iconName: "carseat.left",
            summary: "开门熄火时主驾座椅自动后退方便上下车",
            detailEffect: "提升进出主驾空间仪式感，点火后平滑归位至记忆位置。",
            precondition: "需配备带记忆功能电动座椅模块",
            riskLevel: .medium,
            studioSearchKeyword: "氛围灯记忆"
        )
    ]
}

struct RetrofitHardwarePart: Identifiable, Equatable {
    let id: String
    let name: String
    let partCategory: String
    let estimatedPriceRMB: ClosedRange<Int>
    let isRequired: Bool
    let note: String
}

struct RetrofitGoal: Identifiable, Equatable {
    let id: String
    let title: String
    let iconName: String
    let difficulty: String
    let totalBudgetText: String
    let requiresCoding: Bool
    let requiresFSC: Bool
    let alreadyHaveSummary: [String]
    let missingParts: [RetrofitHardwarePart]

    static let allGoals: [RetrofitGoal] = [
        RetrofitGoal(
            id: "rf-5au",
            title: "5AU 自动驾驶辅助",
            iconName: "car.front.waves.up",
            difficulty: "高难度",
            totalBudgetText: "¥14,800 – ¥22,500",
            requiresCoding: true,
            requiresFSC: true,
            alreadyHaveSummary: ["基础 KAFAS4 单目风挡支架", "高配 BDC_BODY3 网关接口"],
            missingParts: [
                RetrofitHardwarePart(id: "5au-1", name: "KAFAS4 三目摄像机 + 专用前挡风玻璃", partCategory: "感知", estimatedPriceRMB: 4500...7000, isRequired: true, note: "需重新打胶标定"),
                RetrofitHardwarePart(id: "5au-2", name: "前保险杠 77GHz 长距雷达 + 后角雷达×2", partCategory: "雷达", estimatedPriceRMB: 4800...7500, isRequired: true, note: "含固定支架与线束"),
                RetrofitHardwarePart(id: "5au-3", name: "SAS 驾辅模块 + 电容感应方向盘", partCategory: "控制", estimatedPriceRMB: 3200...4800, isRequired: true, note: "用于离手检测"),
                RetrofitHardwarePart(id: "5au-4", name: "VO 变更与 FSC 激活标定", partCategory: "软件", estimatedPriceRMB: 2300...3200, isRequired: true, note: "需专业设备标定")
            ]
        ),
        RetrofitGoal(
            id: "rf-power-tailgate",
            title: "电尾门 + 一脚踢",
            iconName: "car.rear",
            difficulty: "中难度",
            totalBudgetText: "¥3,600 – ¥5,800",
            requiresCoding: true,
            requiresFSC: false,
            alreadyHaveSummary: ["尾箱电吸锁供电预留", "原厂钥匙尾箱开启键"],
            missingParts: [
                RetrofitHardwarePart(id: "pt-1", name: "原厂电动液压撑杆（左右对装）", partCategory: "执行器", estimatedPriceRMB: 1600...2500, isRequired: true, note: "替换手动气压杆"),
                RetrofitHardwarePart(id: "pt-2", name: "HKFM 尾门控制模块 + 关门按键", partCategory: "控制", estimatedPriceRMB: 1000...1600, isRequired: true, note: "尾箱盖板开孔安装"),
                RetrofitHardwarePart(id: "pt-3", name: "后杠底部一脚踢电容感应线束", partCategory: "传感", estimatedPriceRMB: 600...1000, isRequired: false, note: "可选，需配舒适进入"),
                RetrofitHardwarePart(id: "pt-4", name: "专用电源线束与 VO 编码", partCategory: "线束", estimatedPriceRMB: 400...700, isRequired: true, note: "接后保险丝盒")
            ]
        ),
        RetrofitGoal(
            id: "rf-comfort-access",
            title: "舒适进入 + 数字钥匙",
            iconName: "key.radiowaves.forward",
            difficulty: "中难度",
            totalBudgetText: "¥4,200 – ¥6,900",
            requiresCoding: true,
            requiresFSC: true,
            alreadyHaveSummary: ["BDC_BODY3 主干总线", "手机 NFC 托盘预留位"],
            missingParts: [
                RetrofitHardwarePart(id: "ca-1", name: "带感应天线门把手 ×4（匹配车漆）", partCategory: "执行", estimatedPriceRMB: 1800...2800, isRequired: true, note: "前门为主，后门可选"),
                RetrofitHardwarePart(id: "ca-2", name: "车内/尾箱低频天线 ×3 + 线束", partCategory: "传感", estimatedPriceRMB: 900...1500, isRequired: true, note: "实现靠近解锁"),
                RetrofitHardwarePart(id: "ca-3", name: "NFC 无线充电板与门把手读取模块", partCategory: "控制", estimatedPriceRMB: 900...1600, isRequired: false, note: "支持 Apple Wallet 钥匙"),
                RetrofitHardwarePart(id: "ca-4", name: "VO 编码与密钥匹配", partCategory: "软件", estimatedPriceRMB: 600...1000, isRequired: true, note: "需备份原车数据")
            ]
        ),
        RetrofitGoal(
            id: "rf-harman",
            title: "哈曼卡顿音响系统",
            iconName: "hifispeaker.2",
            difficulty: "中难度",
            totalBudgetText: "¥7,200 – ¥10,800",
            requiresCoding: true,
            requiresFSC: false,
            alreadyHaveSummary: ["前门/座椅低音位原厂开孔", "HU_MGU 以太网音频接口"],
            missingParts: [
                RetrofitHardwarePart(id: "hk-1", name: "Harman 16 扬声器套装（含高音三角板）", partCategory: "扬声器", estimatedPriceRMB: 4200...6200, isRequired: true, note: "含座椅下低音×2"),
                RetrofitHardwarePart(id: "hk-2", name: "RAM / Booster 高功率数字功放", partCategory: "功放", estimatedPriceRMB: 2200...3400, isRequired: true, note: "后备箱左侧安装"),
                RetrofitHardwarePart(id: "hk-3", name: "无损对插光纤/以太网线束", partCategory: "线束", estimatedPriceRMB: 500...800, isRequired: true, note: "无需破原车线"),
                RetrofitHardwarePart(id: "hk-4", name: "HU_MGU Logic7 均衡器编码", partCategory: "软件", estimatedPriceRMB: 300...400, isRequired: true, note: "开启环绕声菜单")
            ]
        ),
        RetrofitGoal(
            id: "rf-hud",
            title: "原厂抬头显示（HUD）",
            iconName: "rectangle.inset.filled.and.person.filled",
            difficulty: "高难度",
            totalBudgetText: "¥9,500 – ¥14,200",
            requiresCoding: true,
            requiresFSC: false,
            alreadyHaveSummary: ["KOMBI 高配视频输出接口", "中控仪表台基础线束通道"],
            missingParts: [
                RetrofitHardwarePart(id: "hud-1", name: "HUD 专用投影光学主机 + 显示屏", partCategory: "光学", estimatedPriceRMB: 3600...5500, isRequired: true, note: "仪表台下方安装"),
                RetrofitHardwarePart(id: "hud-2", name: "HUD 专用防重影前挡风玻璃", partCategory: "玻璃", estimatedPriceRMB: 2600...4000, isRequired: true, note: "普通玻璃会产生重影"),
                RetrofitHardwarePart(id: "hud-3", name: "高配带开孔仪表台上盖总成", partCategory: "内饰", estimatedPriceRMB: 2400...3500, isRequired: true, note: "原厂平整开孔"),
                RetrofitHardwarePart(id: "hud-4", name: "APIX 视频线束与全车编码", partCategory: "软件", estimatedPriceRMB: 900...1200, isRequired: true, note: "同步导航箭头")
            ]
        ),
        RetrofitGoal(
            id: "rf-seat-vent",
            title: "前排座椅通风",
            iconName: "fan",
            difficulty: "中难度",
            totalBudgetText: "¥4,800 – ¥7,200",
            requiresCoding: true,
            requiresFSC: false,
            alreadyHaveSummary: ["前排电动座椅骨架与滑轨", "IHKA4 空调面板通信通道"],
            missingParts: [
                RetrofitHardwarePart(id: "sv-1", name: "打孔真皮/Sensatec 座垫与靠背皮套", partCategory: "内饰", estimatedPriceRMB: 2200...3400, isRequired: true, note: "透气性关键"),
                RetrofitHardwarePart(id: "sv-2", name: "静音吸风风机组件 ×4（主副驾）", partCategory: "执行器", estimatedPriceRMB: 1400...2000, isRequired: true, note: "低噪三档调速"),
                RetrofitHardwarePart(id: "sv-3", name: "座椅控制模块 + 空调面板按键更换", partCategory: "控制", estimatedPriceRMB: 800...1200, isRequired: true, note: "或纯屏菜单触发"),
                RetrofitHardwarePart(id: "sv-4", name: "座椅通风 VO 编码与功能标定", partCategory: "软件", estimatedPriceRMB: 400...600, isRequired: true, note: "含三档风量逻辑")
            ]
        )
    ]
}
