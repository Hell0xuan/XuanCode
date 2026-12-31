import Foundation

/// 内置 2024 G28 LCI 330Li (B48) 演示车辆数据。
/// 注意：所有 CAFD ID、版本、字节偏移与初始值均为合成演示占位数据，
/// 严禁当作真实车辆编码映射使用；真车连接后以实车扫描结果为准。
public enum DemoVehicleFixture {
    public static let disclaimer =
        "仅用于演示与流程验证，非真实车辆 CAFD 字节映射；连接真车后以实车扫描结果与用户导入数据库为准。"

    public static let demoIdentity = VehicleIdentity(
        vin: "DEMO0G28LCI330LI0",
        chassisCode: "G28 LCI (DEMO)",
        modelDescription: "2024 330Li · B48（演示车辆）",
        engineCode: "B48B20 (DEMO)",
        iLevel: ILevel(
            shipment: "S18A-24-03-520 (DEMO)",
            current: "S18A-24-07-530 (DEMO)",
            isDemoData: true
        ),
        activeProtocol: .demo,
        gatewayAddress: "demo://virtual-gateway",
        isDemoData: true
    )

    public static func makeDemoECUs() -> [ECUDescriptor] {
        [
            ECUDescriptor(
                id: "demo-bdc-body3",
                shortName: "BDC_BODY3",
                displayName: "车身域控制器（演示）",
                logicalAddress: 0x40,
                cafd: CAFDSignature(id: "CAFD_DEMO_BDC3_01", version: "001.004.002"),
                safetyClass: .standard,
                isSignedOrLocked: false,
                lockReason: nil,
                dataGroups: [
                    DataGroupSnapshot(
                        id: 0x3000,
                        name: "DEMO_DG_BODY_A",
                        bytes: [0x01, 0x04, 0x10, 0x22, 0x00, 0x80, 0x05, 0x0A, 0x12, 0x00, 0x00, 0x00, 0xFF, 0x01, 0x00, 0x00],
                        isDemoPlaceholder: true
                    ),
                    DataGroupSnapshot(
                        id: 0x3010,
                        name: "DEMO_DG_LIGHT_B",
                        bytes: [0x00, 0x08, 0x03, 0x14, 0x02, 0x00, 0x01, 0x00, 0x20, 0x00, 0x00, 0x00],
                        isDemoPlaceholder: true
                    )
                ],
                isDemoData: true
            ),
            ECUDescriptor(
                id: "demo-hu-mgu",
                shortName: "HU_MGU",
                displayName: "媒体信息娱乐主机（演示）",
                logicalAddress: 0x63,
                cafd: CAFDSignature(id: "CAFD_DEMO_MGU_01", version: "002.001.000"),
                safetyClass: .comfort,
                isSignedOrLocked: false,
                lockReason: nil,
                dataGroups: [
                    DataGroupSnapshot(
                        id: 0x3001,
                        name: "DEMO_DG_HMI_A",
                        bytes: [0x02, 0x01, 0x04, 0x00, 0x08, 0x11, 0x00, 0x00, 0x03, 0x01, 0x00, 0x00],
                        isDemoPlaceholder: true
                    )
                ],
                isDemoData: true
            ),
            ECUDescriptor(
                id: "demo-kombi",
                shortName: "KOMBI",
                displayName: "全液晶仪表组合（演示）",
                logicalAddress: 0x60,
                cafd: CAFDSignature(id: "CAFD_DEMO_KMB_01", version: "001.002.005"),
                safetyClass: .standard,
                isSignedOrLocked: false,
                lockReason: nil,
                dataGroups: [
                    DataGroupSnapshot(
                        id: 0x3002,
                        name: "DEMO_DG_CLUSTER_A",
                        bytes: [0x10, 0x00, 0x21, 0x00, 0x05, 0x00, 0x00, 0x00],
                        isDemoPlaceholder: true
                    )
                ],
                isDemoData: true
            ),
            ECUDescriptor(
                id: "demo-ihka4",
                shortName: "IHKA4",
                displayName: "自动空调控制（演示）",
                logicalAddress: 0x78,
                cafd: CAFDSignature(id: "CAFD_DEMO_IHKA_01", version: "001.000.001"),
                safetyClass: .comfort,
                isSignedOrLocked: false,
                lockReason: nil,
                dataGroups: [
                    DataGroupSnapshot(
                        id: 0x3003,
                        name: "DEMO_DG_CLIMATE_A",
                        bytes: [0x00, 0x01, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00],
                        isDemoPlaceholder: true
                    )
                ],
                isDemoData: true
            ),
            ECUDescriptor(
                id: "demo-dme-b48",
                shortName: "DME_B48",
                displayName: "发动机控制单元（演示·已锁定）",
                logicalAddress: 0x12,
                cafd: CAFDSignature(id: "CAFD_DEMO_DME_01", version: "003.000.001"),
                safetyClass: .drivetrain,
                isSignedOrLocked: true,
                lockReason: "演示：签名/安全编码锁定（模拟 NCD 2.0），禁止写入",
                dataGroups: [
                    DataGroupSnapshot(
                        id: 0x3100,
                        name: "DEMO_DG_DME_RO",
                        bytes: [0xA5, 0x5A, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06],
                        isDemoPlaceholder: true
                    )
                ],
                isDemoData: true
            ),
            ECUDescriptor(
                id: "demo-acsm5",
                shortName: "ACSM5",
                displayName: "乘员安全约束模块（演示·禁写）",
                logicalAddress: 0x01,
                cafd: CAFDSignature(id: "CAFD_DEMO_ACSM_01", version: "001.000.000"),
                safetyClass: .safetyCritical,
                isSignedOrLocked: false,
                lockReason: nil,
                dataGroups: [
                    DataGroupSnapshot(
                        id: 0x3200,
                        name: "DEMO_DG_SAFETY_RO",
                        bytes: [0xFF, 0x00, 0x55, 0xAA, 0x01, 0x00, 0x00, 0x00],
                        isDemoPlaceholder: true
                    )
                ],
                isDemoData: true
            )
        ]
    }
}
