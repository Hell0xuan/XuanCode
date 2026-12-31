# XuanCode（第一期）

面向 **2024 G28 LCI 330Li（B48）** 的原生 iOS SwiftUI 车辆诊断与编码工具工程。

> **合规声明**：本工程不使用任何第三方商业编码工具或主机厂的名称、Logo、素材与专有编码数据库。内置演示数据均在代码与界面中显式标注为 **演示占位数据（DEMO PLACEHOLDER）**，严禁冒充真实车辆 CAFD 字节映射。
>
> **安全声明**：第一期在代码层硬性禁用真车写入与 ECU 复位（仅允许只读采集与内置演示车 Dry-Run 流程）。

---

## 工程结构与方案说明

本项目采用 **XcodeGen（`project.yml`）+ 独立 Swift Package（`XuanCodeCore`）** 的结构：

- 相比手写 `.xcodeproj/project.pbxproj` 的大量易冲突 UUID，`project.yml` 可读、可审阅且在 macOS CI 中可 100% 确定性生成 Xcode 工程。
- 核心模型、协议（HSFZ / DoIP / UDS）、位掩码引擎、YAML/JSON 导入器、备份仓库、安全门禁、Dry-Run 写入状态机与传输层全部封装在 `Packages/XuanCodeCore` 中，零外部依赖，可在 macOS 下直接执行 `swift test`。

```text
xuancode/
├── project.yml                         # XcodeGen 工程描述（生成 XuanCode.xcodeproj，打包 Models/）
├── LICENSES.md                         # 第三方素材与许可证声明（G20 LCI 碳黑 USDZ）
├── .github/workflows/build-ipa.yml     # GitHub Actions：单元测试 + 未签名 IPA 构建上传
├── Packages/
│   └── XuanCodeCore/
│       ├── Package.swift               # 独立 Swift Package (iOS 17+ / macOS 14+)
│       ├── Sources/XuanCodeCore/
│       │   ├── Models/                 # 车辆/ECU/数据库/备份/状态机模型
│       │   ├── Protocols/              # HSFZ、DoIP 帧编解码与流重组、UDS 编解码
│       │   ├── Coding/                 # BitMaskEngine、纯 Swift YAML 解析器、Importer、SafetyGuard、WriteStateMachine
│       │   ├── Demo/                   # 显式标注的 G28 LCI 演示车与演示编码库
│       │   └── Transport/              # DiagnosticTransport 抽象、Demo、ENET（双探测/只读）、BLE 预留
│       └── Tests/XuanCodeCoreTests/    # XCTest 单元测试套件
└── App/XuanCodeApp/
    ├── XuanCodeApp.swift
    ├── Theme/DesignSystem.swift        # 冷灰白+单一蓝 / 深色纯黑白、<=300ms 可中断弹簧
    ├── State/AppState.swift            # 连接阶段状态机、ECU/备份/日志状态
    ├── Views/
    │   ├── AppRootView.swift           # 根路由（全屏连接页 ↔ 3D 车辆页弹簧过渡）
    │   ├── Connection/                 # 全屏连接页（通道选择/三阶段进度/失败重试）、G 系安全引导页
    │   ├── Vehicle/                    # 3D 车辆页、RealityKit 展示、轨道相机、程序化降级轿车、VIN 打码
    │   ├── ECU/                        # 控制单元列表/网格、基础/专家字节位查看器、Dry-Run 状态机弹窗
    │   ├── Data/                       # JSON/YAML 数据库导入与备份管理/SHA-256 校验/导出/恢复
    │   └── Logs/                       # HSFZ/DoIP/UDS 原始报文日志筛选与导出
    └── Resources/
        ├── Info.plist
        ├── Assets.xcassets/            # AccentColor + 几何 AppIcon (1024x1024)
        ├── Models/sedan.usdz           # G20 LCI 碳黑 USDZ 模型（CI 下载放入，约 2.05×1.30×4.71m）
        └── SampleDatabases/            # 演示占位 JSON/YAML 导入样例
```

---

## 构建与测试方式

### 1. GitHub Actions 自动构建未签名 IPA（推荐）

仓库已包含 `.github/workflows/build-ipa.yml`（`macos-15` runner）：

1. 运行 `Packages/XuanCodeCore` 单元测试（`swift test`）；
2. 安装并运行 `xcodegen generate` 生成 `XuanCode.xcodeproj`；
3. 使用 `CODE_SIGNING_ALLOWED=NO`、`CODE_SIGNING_REQUIRED=NO`、`CODE_SIGN_IDENTITY=""` 构建 `Release-iphoneos`；
4. 打包为 `XuanCode-unsigned.ipa` 并通过 artifact 上传。

### 2. 本地 macOS 构建与测试

```bash
# 运行核心层单元测试
cd Packages/XuanCodeCore && swift test && cd ../..

# 生成 Xcode 工程（需先安装 xcodegen：brew install xcodegen）
xcodegen generate

# 构建未签名 IPA
xcodebuild -project XuanCode.xcodeproj \
  -scheme XuanCode \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  build

mkdir -p build/Payload
cp -R build/Build/Products/Release-iphoneos/XuanCode.app build/Payload/
(cd build && zip -r -y XuanCode-unsigned.ipa Payload)
```

> 说明：当前开发环境为 Linux 且无 `swift` / `xcodebuild` 工具链，编译、测试与 IPA 打包需在 macOS 或上述 GitHub Actions 上执行。

---

## 第一期已实现清单

- [x] 原生 SwiftUI 界面（iOS 17+）：浅色冷灰白 + 单一蓝 `#0066FF`，深色纯黑白高对比层次；有序列表/2 列网格切换；全量动效采用可中断弹簧（response `0.22–0.28s`，<= 300ms）。
- [x] 内置 **G28 LCI 演示车**（`BDC_BODY3`、`HU_MGU`、`KOMBI`、`IHKA4`、`DME_B48` 已锁定、`ACSM5` 安全关键），完整走通：基础模式开关、专家模式字节/8-bit 比特检查器、强制备份、逐字节/逐位 Diff 预览、Dry-Run 写入、回读校验、模拟 ECU 软复位、失败自动回滚与恢复。
- [x] 全部演示数据在代码模型（`isDemoData` / `DataOrigin.demoPlaceholder`）与 UI 横幅/角标中显式标注为演示占位数据。
- [x] 传输层抽象：`DemoTransport`、`ENETTransport`（基于 `Network.framework`，实现 HSFZ TCP 6801 与 DoIP TCP 13400 双探测）、`BLEOBDTransportPlaceholder`（第二期接口预留）。
- [x] **三层硬性禁写保护**（第一期真车只读）：
  1. `ENETTransport` 与 `BLEOBDTransportPlaceholder` 的 `allowsWriteOperations` 硬编码为 `false`，所有写/复位方法直接抛出 `TransportError.liveWriteDisabledInPhase1`，`sendReadOnlyUDS` 白名单拦截 `0x2E`/`0x11`；
  2. `WriteSafetyGuard` 无条件拒绝非演示通道；
  3. `WriteStateMachine` 执行前再次校验 `mode == .dryRunDemo && transport.isDemoTransport`。
- [x] 连接前安全引导页：G 系诊断模式（不踩刹车连按启动键三次）、电量/电压检查（≥ 12.4V / 建议稳压 ≥ 13.0V）、断开第三方 CAN/OBD 设备、发动机熄火与 ENET 网络说明；引导项与安全门禁实时联动。
- [x] 编码数据库 JSON/YAML 导入器：含零依赖纯 Swift YAML 子集解析器，支持 ECU、CAFD ID/版本、datagroup、byte、mask、候选值、前置条件与风险等级，并在导入时校验掩码容量；内置演示样例文件。
- [x] 备份仓库 `FileBackupStore`：JSON 持久化、SHA-256 完整性校验、导出（`ShareLink`）与演示车恢复。
- [x] 原始报文日志：记录 HSFZ/DoIP/UDS TX/RX/SYSTEM 十六进制载荷与解码摘要，支持方向筛选与导出。
- [x] 单元测试套件（`XuanCodeCoreTests`）：HSFZ 分帧/流重组、DoIP 分帧/版本校验/流重组、UDS 编解码与 NRC、mask 修改与 Diff、备份校验与恢复、JSON/YAML 导入校验、CAFD 版本不匹配/锁定/安全关键 ECU 拒绝、真车禁写拦截、Dry-Run 状态机正常与回滚路径。

---

## 入口流程与 3D 车辆页已实现清单

- [x] **全屏连接入口（移除默认 Tab 栏）**：启动先进入全屏 `ConnectionView`，支持选择演示车 / ENET 只读 / BLE 预留通道、查看三阶段连接进度（通道探测 → 读取车辆 → 扫描 ECU）；连接失败时内联展示错误原因并提供“重试连接”及快捷“切换至演示车辆体验”按钮。
- [x] **连接成功 / 断开弹簧过渡**：`AppRootView` 在连接成功且读取到 `VehicleIdentity` 后，通过可中断弹簧动效过渡到 `VehicleHomeView`；顶部工具栏与页面底部均支持断开连接并弹簧回到全屏连接页。
- [x] **演示连接统一流程与单处显式标注**：演示车辆走同一探测/读取/扫描三阶段进度流程，车辆主页仅在顶部标题右侧保留一处“演示车辆 · DEMO”角标（不再在 3D 卡片或底部横幅重复标注）。
- [x] **RealityKit 3D 车辆展示（iOS 17 兼容）**：沿用 `App/XuanCodeApp/Resources/Models/sedan.usdz` 文件名与加载路径约定（构建时由 CI 下载放入 G20 LCI 碳黑 USDZ，米制、地面 `y=0`、长轴 Z、包围盒约 `2.05×1.30×4.71m`），已在 `LICENSES.md` 更新来源（BMW G20 330i Facelift by KOElkast1007 / Sketchfab Standard License，车漆已改碳黑）。加载后保留 USDZ 自带根节点变换，通过外层容器按包围盒自动居中、落地与缩放适配视口，初始视角调整为左前 45°；采用七灯影棚照明（主光/补光/双轮廓背光/前后顶部柔光/前脸点光）+ 深浅色自适应展台与 IBL 增强，确保碳黑车漆在深色与浅色背景下车身线条清晰。
- [x] **跟手轨道手势与自动旋转**：`OrbitCameraController` 实现与手指位移成比例的拖动旋转、帧率无关惯性衰减、俯仰角限幅（`0.06–1.05 rad`，防穿地/翻车）及双指捏合缩放；缩放范围与默认视距按包围盒动态配置；触摸瞬间立即暂停自动旋转并接管视角，松手闲置 3 秒后平滑恢复缓慢旋转，右下角支持一键复位视角。
- [x] **模型加载失败程序化降级**：`sedan.usdz` 缺失、损坏或异步加载失败（含包围盒异常）时，自动降级为 `ProceduralSedanBuilder` 构建的低多边形轿车（仅用 iOS 17 安全的 `MeshResource.generateBox` 与 `MeshDescriptor`），同步按包围盒适配镜头并显示“低多边形降级模型”角标，绝不白屏。
- [x] **车辆概览界面排版修正**：右上角仅保留纯文字“断开”按钮（移除多余图标与下划线）；车型标题与副标题单行显示（自适应缩放/尾部截断，不再折行）；VIN / I-Level / 在线 ECU / 连接方式四张卡片统一高度与基线对齐，单行展示且 `(DEMO)` 不会单独折行。
- [x] **禁写与核心层零回归**：未修改 `Packages/XuanCodeCore` 下任何代码，第一期三层硬性禁写保护与全部核心能力保持不变。

---

## 未真车验证项

以下内容尚未在真实 **2024 G28 LCI 330Li（B48）** 上完成实测：

1. 实车 ENET 有线（169.254.x.x）与具体 Wi-Fi ENET 适配器的网关 IP、端口优先级（HSFZ 6801 vs DoIP 13400）及诊断仪逻辑地址兼容性。
2. 实车 `ZGW` / `BDC_BODY3` 对 DID `0xF190`（VIN）、`0xF101`（I-Level/SVK）、`0xF18C`（序列号）的实际响应格式。
3. 实车完整 ECU 逻辑地址拓扑表、SVT/CAFD 描述符解析以及实车只读扫描耗时与超时参数。
4. 实车 NCD 2.0 / 安全签名保护（如 `DME`、`BDC_BODY3`、`HU_MGU` 等在新 I-Level 下的锁定策略）。
5. 实车蓄电池电压读取（UDS / 网关读取，当前引导页电压为人工登记滑块）。
6. 真实 BLE OBD 适配器的 Service/Characteristic UUID、MTU 协商与 CoreBluetooth 通信（第一期仅预留接口）。
7. macOS / Xcode 16 实际编译、`swift test` 通过率与未签名 IPA 安装运行验证（含 CI 替换为 G20 LCI 碳黑 `sedan.usdz` 后的打包验证）。
8. 真机 RealityKit 渲染验证：碳黑车漆 G20 LCI `sedan.usdz` 在深色与浅色模式下的七灯影棚光影、轮廓光强度、展台对比度及左前 45° 视口构图（含自动居中/落地与不同长宽比设备适配）。
9. 真机 UI 排版验证：车辆概览页不同屏幕宽度与 Dynamic Type 下标题单行缩放、右上角纯文字“断开”按钮视觉、四张信息卡片对齐以及“连接/演示/断开/降级”四种状态交互回归。

---

## 下一步接真车需要什么

1. **硬件准备**：支持 G 系以太网的 ENET 线缆 + USB-C/Lightning 转以太网适配器（或已确认协议兼容的 Wi-Fi ENET 适配器），以及稳压充电电源（13.0–13.8V）。
2. **真车只读采集**：在 G 系诊断模式下连接 `ENETTransport` 只读模式，导出完整原始报文日志（`.log`），确认实际命中的协议（HSFZ/DoIP）、VIN/I-Level 响应与在线 ECU 地址。
3. **补充 SVT / CAFD 只读解析**：基于实车报文实现 SVT 读取与各 ECU 的真实 CAFD ID/版本采集，用于与外部合法导入的编码数据库严格比对。
4. **验证安全签名状态**：逐一确认目标车各 ECU 是否启用安全编码签名保护，保持对签名锁定与安全关键控制单元的硬性禁写策略。
5. **macOS CI 验证**：推送至 GitHub 触发 `.github/workflows/build-ipa.yml`，核对 `swift test` 与 `XuanCode-unsigned.ipa` 构建产物。
