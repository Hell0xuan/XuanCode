import Foundation

/// 内置演示编码数据库（严格标注为演示占位数据，非真实车辆 CAFD 字节映射）。
public enum DemoCodingDatabase {
    public static func makeDefault() -> CodingDatabase {
        let diagPre = CodingPrecondition(
            id: "pre-diag-mode",
            kind: .diagnosticMode,
            description: "需进入 G 系诊断模式（不踩刹车连按启动键三次）"
        )
        let voltPre = CodingPrecondition(
            id: "pre-voltage",
            kind: .minVoltage,
            description: "蓄电池电压需不低于 12.4V（建议稳压电源 ≥ 13.0V）",
            thresholdValue: 12.4
        )
        let canPre = CodingPrecondition(
            id: "pre-can",
            kind: .disconnectThirdPartyCAN,
            description: "需断开第三方 CAN / OBD 设备"
        )

        return CodingDatabase(
            id: "demo-g28-lci-placeholder-v1",
            name: "G28 LCI 演示编码库（非真车映射）",
            schemaVersion: "1.0",
            targetVehicleNote: "2024 G28 LCI 330Li (B48) — 演示占位",
            origin: .demoPlaceholder,
            disclaimer: DemoVehicleFixture.disclaimer,
            ecuRuleSets: [
                ECUCodingRuleSet(
                    id: "demo-rule-bdc3",
                    ecu: "BDC_BODY3",
                    cafdId: "CAFD_DEMO_BDC3_01",
                    cafdVersion: "001.004.002",
                    parameters: [
                        CodingParameter(
                            id: "demo-bdc-ambient-mem",
                            name: "示例：氛围灯场景记忆",
                            description: "【演示占位】演示单比特 mask=0x01 的开关切换流程，非真实车辆字节。",
                            datagroup: 0x3000,
                            byteOffset: 0,
                            mask: 0x01,
                            options: [
                                CodingOption(id: "off", label: "关闭", value: 0x00),
                                CodingOption(id: "on", label: "开启", value: 0x01)
                            ],
                            preconditions: [diagPre, voltPre, canPre],
                            riskLevel: .low,
                            isBasicModeExposed: true,
                            isDemoPlaceholder: true
                        ),
                        CodingParameter(
                            id: "demo-bdc-welcome-dur",
                            name: "示例：迎宾灯时长档位",
                            description: "【演示占位】演示多比特连续掩码 mask=0x0C（bit2-3）读写且不破坏邻近位。",
                            datagroup: 0x3000,
                            byteOffset: 1,
                            mask: 0x0C,
                            options: [
                                CodingOption(id: "short", label: "短 (10s)", value: 0x00),
                                CodingOption(id: "medium", label: "中 (20s)", value: 0x01),
                                CodingOption(id: "long", label: "长 (40s)", value: 0x02),
                                CodingOption(id: "ext", label: "延长 (60s)", value: 0x03)
                            ],
                            preconditions: [diagPre, voltPre],
                            riskLevel: .medium,
                            isBasicModeExposed: true,
                            isDemoPlaceholder: true
                        ),
                        CodingParameter(
                            id: "demo-bdc-mirror-fold",
                            name: "示例：锁车折叠延迟",
                            description: "【演示占位】演示专家/基础联动字节修改（datagroup 0x3010 byte 0 mask 0x03）。",
                            datagroup: 0x3010,
                            byteOffset: 0,
                            mask: 0x03,
                            options: [
                                CodingOption(id: "instant", label: "立即", value: 0x00),
                                CodingOption(id: "half", label: "0.5 秒", value: 0x01),
                                CodingOption(id: "one", label: "1.0 秒", value: 0x02)
                            ],
                            preconditions: [diagPre, voltPre, canPre],
                            riskLevel: .high,
                            isBasicModeExposed: true,
                            isDemoPlaceholder: true
                        )
                    ]
                ),
                ECUCodingRuleSet(
                    id: "demo-rule-mgu",
                    ecu: "HU_MGU",
                    cafdId: "CAFD_DEMO_MGU_01",
                    cafdVersion: "002.001.000",
                    parameters: [
                        CodingParameter(
                            id: "demo-mgu-startup-notice",
                            name: "示例：启动提示弹窗",
                            description: "【演示占位】演示单比特切换，非真实主机映射。",
                            datagroup: 0x3001,
                            byteOffset: 1,
                            mask: 0x01,
                            options: [
                                CodingOption(id: "show", label: "显示", value: 0x01),
                                CodingOption(id: "hide", label: "简化", value: 0x00)
                            ],
                            preconditions: [diagPre, voltPre],
                            riskLevel: .low,
                            isBasicModeExposed: true,
                            isDemoPlaceholder: true
                        ),
                        CodingParameter(
                            id: "demo-mgu-chime-style",
                            name: "示例：提示音风格",
                            description: "【演示占位】演示掩码 mask=0x06（bit1-2）候选值选择。",
                            datagroup: 0x3001,
                            byteOffset: 2,
                            mask: 0x06,
                            options: [
                                CodingOption(id: "std", label: "标准", value: 0x00),
                                CodingOption(id: "soft", label: "柔和", value: 0x01),
                                CodingOption(id: "crisp", label: "清脆", value: 0x02)
                            ],
                            preconditions: [diagPre],
                            riskLevel: .medium,
                            isBasicModeExposed: true,
                            isDemoPlaceholder: true
                        )
                    ]
                ),
                ECUCodingRuleSet(
                    id: "demo-rule-kombi",
                    ecu: "KOMBI",
                    cafdId: "CAFD_DEMO_KMB_01",
                    cafdVersion: "001.002.005",
                    parameters: [
                        CodingParameter(
                            id: "demo-kombi-theme",
                            name: "示例：仪表主题布局",
                            description: "【演示占位】演示掩码 mask=0x30（bit4-5）候选值切换。",
                            datagroup: 0x3002,
                            byteOffset: 0,
                            mask: 0x30,
                            options: [
                                CodingOption(id: "classic", label: "经典", value: 0x00),
                                CodingOption(id: "sport", label: "运动", value: 0x01),
                                CodingOption(id: "minimal", label: "极简", value: 0x02)
                            ],
                            preconditions: [diagPre, voltPre],
                            riskLevel: .medium,
                            isBasicModeExposed: true,
                            isDemoPlaceholder: true
                        )
                    ]
                ),
                ECUCodingRuleSet(
                    id: "demo-rule-ihka",
                    ecu: "IHKA4",
                    cafdId: "CAFD_DEMO_IHKA_01",
                    cafdVersion: "001.000.001",
                    parameters: [
                        CodingParameter(
                            id: "demo-ihka-ac-mem",
                            name: "示例：空调状态记忆",
                            description: "【演示占位】演示空调 ECU 开关参数。",
                            datagroup: 0x3003,
                            byteOffset: 0,
                            mask: 0x01,
                            options: [
                                CodingOption(id: "off", label: "每次复位", value: 0x00),
                                CodingOption(id: "on", label: "记忆上次状态", value: 0x01)
                            ],
                            preconditions: [diagPre],
                            riskLevel: .low,
                            isBasicModeExposed: true,
                            isDemoPlaceholder: true
                        )
                    ]
                ),
                ECUCodingRuleSet(
                    id: "demo-rule-dme-locked",
                    ecu: "DME_B48",
                    cafdId: "CAFD_DEMO_DME_01",
                    cafdVersion: "003.000.001",
                    parameters: [
                        CodingParameter(
                            id: "demo-dme-sample",
                            name: "示例：受保护参数（预期被拒绝）",
                            description: "【演示占位】用于验证签名/锁定 ECU 的安全拒绝拦截。",
                            datagroup: 0x3100,
                            byteOffset: 0,
                            mask: 0x01,
                            options: [
                                CodingOption(id: "default", label: "默认", value: 0x01),
                                CodingOption(id: "alt", label: "变更", value: 0x00)
                            ],
                            preconditions: [diagPre, voltPre, canPre],
                            riskLevel: .critical,
                            isBasicModeExposed: true,
                            isDemoPlaceholder: true
                        )
                    ]
                ),
                ECUCodingRuleSet(
                    id: "demo-rule-acsm-safety",
                    ecu: "ACSM5",
                    cafdId: "CAFD_DEMO_ACSM_01",
                    cafdVersion: "001.000.000",
                    parameters: [
                        CodingParameter(
                            id: "demo-acsm-sample",
                            name: "示例：安全关键参数（预期被拒绝）",
                            description: "【演示占位】用于验证安全关键 ECU 禁止写入逻辑。",
                            datagroup: 0x3200,
                            byteOffset: 1,
                            mask: 0x01,
                            options: [
                                CodingOption(id: "default", label: "默认", value: 0x00),
                                CodingOption(id: "alt", label: "变更", value: 0x01)
                            ],
                            preconditions: [diagPre, voltPre, canPre],
                            riskLevel: .critical,
                            isBasicModeExposed: true,
                            isDemoPlaceholder: true
                        )
                    ]
                )
            ]
        )
    }

    public static let sampleYAMLString = """
    # XuanCode 编码数据库示例（YAML）
    # 注意：所有 CAFD / datagroup / byte / mask 均为演示占位数据，非真车映射。
    id: demo-yaml-import-v1
    name: G28 LCI YAML 演示库
    schemaVersion: "1.0"
    targetVehicleNote: "2024 G28 LCI 330Li (B48) — DEMO_PLACEHOLDER_ONLY"
    origin: demoPlaceholder
    disclaimer: "仅用于演示与导入流程验证，非真实车辆 CAFD 字节映射。"
    ecus:
      - ecu: BDC_BODY3
        cafdId: CAFD_DEMO_BDC3_01
        cafdVersion: "001.004.002"
        parameters:
          - id: yaml-bdc-ambient-mem
            name: "YAML示例：氛围灯记忆"
            description: "演示占位参数，mask=0x01"
            datagroup: 0x3000
            byte: 0
            mask: 0x01
            riskLevel: low
            isBasicModeExposed: true
            isDemoPlaceholder: true
            preconditions:
              - kind: diagnosticMode
                description: "需进入诊断模式（不踩刹车连按启动键三次）"
              - kind: minVoltage
                description: "电压需 ≥ 12.4V"
                thresholdValue: 12.4
            options:
              - label: "关闭"
                value: 0x00
              - label: "开启"
                value: 0x01
    """

    public static let sampleJSONString = """
    {
      "id": "demo-json-import-v1",
      "name": "G28 LCI JSON 演示库",
      "schemaVersion": "1.0",
      "targetVehicleNote": "2024 G28 LCI 330Li (B48) — DEMO_PLACEHOLDER_ONLY",
      "origin": "demoPlaceholder",
      "disclaimer": "仅用于演示与导入流程验证，非真实车辆 CAFD 字节映射。",
      "ecus": [
        {
          "ecu": "KOMBI",
          "cafdId": "CAFD_DEMO_KMB_01",
          "cafdVersion": "001.002.005",
          "parameters": [
            {
              "id": "json-kombi-theme",
              "name": "JSON示例：仪表主题",
              "description": "演示占位参数，mask=0x30",
              "datagroup": "0x3002",
              "byte": 0,
              "mask": "0x30",
              "riskLevel": "medium",
              "isBasicModeExposed": true,
              "isDemoPlaceholder": true,
              "options": [
                { "label": "经典", "value": "0x00" },
                { "label": "运动", "value": "0x01" },
                { "label": "极简", "value": "0x02" }
              ]
            }
          ]
        }
      ]
    }
    """
}
