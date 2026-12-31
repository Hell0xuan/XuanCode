# XuanCode — 你的车，你做主

面向 **2024 G28 LCI 330Li（B48）** 的原生 iOS SwiftUI 旗舰级车辆诊断、编码工作室与驾驶舱工程。

> **合规声明**：本工程不使用任何第三方商业编码工具或主机厂的名称、Logo、素材与专有编码数据库。演示数据在界面必要位置显式标注 **DEMO**，严禁冒充真实车辆 CAFD 字节映射。
>
> **安全边界（零回归）**：真车模式在代码层硬性禁用写入与 ECU 复位——`allowsWriteOperations = false`、拦截 UDS `0x2E` / `0x11`、强制写前 SHA-256 备份与导出、Dry-Run 状态机仅对内置演示车开放；完整保留连接/断开与失败重试流程。

---

## 核心定位与启动链路

```text
品牌开机动画（X 光线扫过 G28 轮廓，0s 起可跳过）
        ↓
全屏连接页（演示车 / ENET 只读 / BLE 预留 · 三阶段光扫进度 · G 系安全引导）
        ↓
连接成功光扫扫描动画（VIN / I-Level / ECU / 安全护盾逐项点亮）
        ↓
全屏 3D 车辆首页 + 底部四大模块导航（Studio 编码 / Health 健康 / Drive 驾驶舱 / Lab 实验室）
```

---

## 四大旗舰模块

### 1. Studio 编码（全屏 3D 车辆首页 + 编码工作室）
- **全屏 3D 影棚舞台**：移除大白椭圆地台，改用无缝哑光影棚地面 + 动态生成的车底柔和接触阴影（`CoreGraphics` 径向渐变贴图）；保留 `App/XuanCodeApp/Resources/Models/sedan.usdz` 路径与 CI 构建下载逻辑不变。
- **7 大车身热点（不挡拖动旋转）**：大灯 / 尾灯 / 后视镜 / 中控 / 仪表 / 座椅 / 空调。视觉浮层设置 `allowsHitTesting(false)`，通过非阻断 `UITapGestureRecognizer` 识别点击，从热点正上方起手拖动依然丝滑旋转车辆；点击后平滑聚焦视角并弹出对应编码分类抽屉。
- **车漆 5 色实时预览（仅改演示外观）**：默认碳黑（416），另提供矿石白（A96）/ 布鲁克林灰（C4P）/ 墨尔本红（A75）/ 波尔蒂芒蓝（C31），基于清漆 PBR 材质实时切换，不影响轮毂、玻璃与内饰贴图。
- **灯光与后视镜互动**：支持前大灯点亮（地面冷白光锥）、刹车灯/尾灯点亮（尾部红光投影）与后视镜折叠演示（低多边形降级模型真实铰链旋转 `±65°`；`sedan.usdz` 因镜壳与车门网格合体，采用转向灯条点亮 + 动态折叠标注光效模拟）。
- **Studio 工作室抽屉**：
  - **一句话编码搜索**：自然语言关键词/意图匹配（如“锁车自动折耳”“迎宾灯久一点”“运动仪表”“空调记住上次”）并支持演示暂存与跳转 ECU；
  - **风格预设包**：舒适 Comfort / 运动 Sport / 展示 Showcar，一键套用套装参数并联动 3D 外观；
  - **编码时间线与回滚演示**：记录每次预设/Dry-Run/回滚校验快照，支持一键演示回滚；
  - **工程直达**：保留控制单元列表（`ECUListView`）、基础/专家字节位检查器（`ECUDetailView` / `ExpertByteInspectorView`）、Dry-Run 状态机弹窗（`WriteDryRunSheet`）、JSON/YAML 数据库与 SHA-256 备份管理（`DatabaseAndBackupView`）及原始报文日志（`PacketLogView`）。

### 2. Health 健康
- **健康评分大数字 Hero 卡**：精度圆环进度 + 滚动计数大数字 + 动力/车身/电压/底盘四维摘要 + 一键体检光效扫描。
- **故障码大白话解读卡片**：通俗解读故障含义、常见原因、行车影响与演示维修费用预估区间，支持展开与标记已阅（实时联动健康评分）。
- **CBS 保养提醒**：机油机滤、制动液、空调微尘滤芯、前刹车片、火花塞剩余里程与天数进度条。
- **车辆健康报告页**：汇总车型、打码 VIN、在线 ECU 矩阵、故障建议与保养计划，支持 `ShareLink` 导出文本报告。

### 3. Drive 驾驶舱
- **CarPlay 风格六大实时表盘**：转速（RPM）/ 涡轮增压（bar）/ 水温（°C）/ 油温（°C）/ 电瓶电压（V）/ 进气温度（°C），20Hz 物理平滑模拟驱动，`Canvas` 精度刻度 + 弹簧物理摆动指针 + 滚动读数。
- **三种布局自由切换**：三联经典 / 六宫全览 / 极简数显（带实时迷你波形图）。
- **横屏深度适配**：横屏自动切换 CarPlay 宽屏双栏布局，底部导航同步收敛为极简胶囊，把视野完整留给仪表盘。
- **交互与日志**：支持怠速 / 巡航 / 运动模式与「模拟加速脉冲」互动；内置演示行车日志列表（可展开查看单次行程遥测摘要）。

### 4. Lab 实验室
- **隐藏功能图鉴（卡片墙）**：按全部 / 灯光 / 座舱 / 驾驶 / 便捷分类筛选，2 列 stagger 卡片墙；点击展开详情抽屉，可一键「前往 Studio 搜索演示」打通闭环。
- **改装规划**：针对 5AU 自动驾驶辅助、电尾门+一脚踢、舒适进入+数字钥匙、哈曼卡顿音响、原厂 HUD、前排座椅通风 6 个目标，展示「基线已有条件」与「缺少硬件与软件清单」（含可勾选备料进度条、参考价格区间与编码/FSC 需求提示）。

---

## 统一设计系统与动效规格

- **色彩**：浅色冷灰白（`#F4F6F9`）+ 单一强调蓝（`#0066FF`）；深色纯黑（`#000000`）+ 高对比黑白层次（强调蓝 `#2E80FF`）。
- **间距 / 圆角 / 字阶**：统一定义 `XCSpacing`、`XCRadius`、`XCType`、`XCGlassCardModifier`、`XCCardModifier`，深浅色同骨架。
- **动效**：全量可中断弹簧（`springTap 0.20s` / `springQuick 0.22s` / `springStandard 0.27s` / `springDrawer 0.28s` / `springGauge 0.26s`，单次全部 `< 300ms`，开机动画除外）；列表 stagger 入场、卡片按压微缩回弹、数字 `.numericText()` 滚动计数、触觉反馈 `XCHaptics` 与动效同步。
- **状态品牌化**：统一 `XCBrandedStateView` 与 `XCScanProgressBar`，空 / 加载 / 失败状态全部品牌化文案与视觉。

---

## 工程结构

```text
xuancode/
├── project.yml                         # XcodeGen 描述（保持 sedan.usdz 路径不变）
├── .github/workflows/build-ipa.yml     # CI：swift test + 下载 sedan.usdz + 未签名 IPA
├── Packages/XuanCodeCore/              # 未做任何改动：协议/位掩码/安全门禁/Dry-Run/备份/传输层
└── App/XuanCodeApp/
    ├── Theme/DesignSystem.swift        # 间距/圆角/字阶/材质/弹簧/XCHaptics/品牌化状态组件
    ├── Models/FlagshipModels.swift     # 四大模块数据模型、热点坐标、预设、自然语言匹配器
    ├── State/AppState.swift            # 连接状态机 + 旗舰状态与动作
    └── Views/
        ├── AppRootView.swift           # 开机动画 ↔ 连接页 ↔ 主壳 + 光扫叠加路由
        ├── MainTabShellView.swift      # 浮空毛玻璃四模块底部导航（横屏自动收敛）
        ├── Splash/BrandSplashView.swift
        ├── Connection/                 # 全屏连接页（光扫进度/失败重试）与 G 系安全引导
        ├── Vehicle/                    # 全屏 3D 首页、光扫叠加、影棚舞台、轨道相机、降级轿车+阴影
        ├── Studio/                     # 热点编码分类抽屉、Studio 工作室（搜索/预设/时间线）
        ├── Health/                     # 健康评分/大白话故障码/保养提醒、健康体检报告
        ├── Drive/                      # 20Hz 模拟引擎、Canvas 表盘、CarPlay 驾驶舱与行车日志
        ├── Lab/                        # 隐藏功能图鉴卡片墙、改装规划清单
        ├── ECU/                        # 既有 ECU 列表/详情/专家字节位/Dry-Run 状态机弹窗
        ├── Data/                       # 既有 JSON/YAML 数据库导入与 SHA-256 备份恢复
        └── Logs/                       # 既有 HSFZ/DoIP/UDS 原始报文日志筛选与导出
```

---

## 构建与测试

```bash
# 核心层单元测试（macOS）
cd Packages/XuanCodeCore && swift test && cd ../..

# 生成工程并构建未签名 IPA（macOS + Xcode 16 + XcodeGen）
xcodegen generate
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
```

也可直接推送至 GitHub 触发 `.github/workflows/build-ipa.yml`（`macos-15`）执行单元测试并上传 `XuanCode-unsigned.ipa`。

---

## 未核实项（需 macOS 编译与真车/真机验证）

1. **编译与 CI**：当前开发环境为 Linux 且无 `swift` / `xcodebuild` 工具链，需在 macOS / Xcode 16 或 GitHub Actions 上验证 `swift test` 与 Release IPA 编译通过。
2. **真机 3D 渲染与热点投影**：
   - `sedan.usdz` 节点材质在 RealityKit 真机上的实际视觉效果：5 种车漆清漆反光、前大灯/尾灯点亮发光强度与地面光锥范围、无缝影棚地面与车底柔和接触阴影自然度；
   - 7 个车身热点投影锚点（`VehicleHotspotKind.localAnchor`）在真实翻正 `sedan.usdz` 上的精确落点与拖动旋转流畅度；
   - 后视镜折叠模拟标注在左右视角及正背面的位置精度（`sedan.usdz` 镜壳与车门网格合体，未做独立旋转拆分）。
3. **横屏与 Dynamic Type 排版**：Drive 驾驶舱横屏双栏模式、浮空导航栏在刘海屏/灵动岛及 iPad 上的安全区与字号缩放表现。
4. **触觉与动画手感**：实机 `UIImpactFeedbackGenerator` 反馈强度、开机动画 X 光线扫过节奏与连接成功光扫叠加流畅度。
5. **真车实测项（未接真车）**：
   - ENET 有线/Wi-Fi 实际网关 IP、HSFZ(6801)/DoIP(13400) 探测优先级与逻辑地址兼容性；
   - 实车 DID `0xF190`/`0xF101`/`0xF18C` 响应格式、SVT/CAFD 真实拓扑与 NCD 2.0 签名锁定策略；
   - 实车蓄电池电压自动读取与 BLE OBD 适配器通信（当前仅预留接口）；
   - Health 故障码费用预估、CBS 保养周期、Drive 遥测数据、Lab 隐藏功能参数与改装硬件清单均为 DEMO 演示内容，实车操作前须核对目标车真实配置与 CAFD。
