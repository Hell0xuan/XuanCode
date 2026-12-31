import Combine
import Foundation
import RealityKit
import simd

/// 全局 3D 车辆模型后台预加载与内存缓存中心（iOS 17 安全 API）。
/// - 在开机动画 / 连接页阶段即启动后台异步加载 `sedan.usdz`
/// - 一次性完成归一化（按最长维度缩放到 targetLength = 2.35，X/Z 居中，min.y = 0 落地）
/// - 重复进出车辆页时直接克隆已归一化实体（共享底层 GPU Mesh/Texture，原始材质不受污染）
@MainActor
final class VehicleModelCache: ObservableObject {
    static let shared = VehicleModelCache()

    enum PreloadState: Equatable {
        case idle
        case loading(progress: Double, stageText: String)
        case ready
        case failed(String)
    }

    struct PreparedAsset {
        let normalizedEntity: Entity
        let extents: SIMD3<Float>
    }

    @Published private(set) var state: PreloadState = .idle

    private var cachedAsset: PreparedAsset?
    private var loadCancellable: AnyCancellable?
    private var progressTask: Task<Void, Never>?

    private init() {}

    var isReady: Bool {
        if case .ready = state, cachedAsset != nil {
            return true
        }
        return false
    }

    var progressValue: Double {
        switch state {
        case .idle:
            return 0.08
        case .loading(let progress, _):
            return progress
        case .ready:
            return 1.0
        case .failed:
            return 0.0
        }
    }

    var stageText: String {
        switch state {
        case .idle:
            return "正在准备 3D 影棚引擎…"
        case .loading(_, let text):
            return text
        case .ready:
            return "车辆模型已就绪"
        case .failed(let reason):
            return reason
        }
    }

    /// 幂等启动后台预加载；若已就绪或正在加载则直接跳过。
    func preloadIfNeeded() {
        switch state {
        case .ready:
            if cachedAsset != nil { return }
        case .loading:
            return
        case .idle, .failed:
            break
        }

        guard let url = resolveSedanUSDZURL() else {
            state = .failed("未在 App Bundle 中找到 sedan.usdz")
            return
        }

        state = .loading(progress: 0.12, stageText: "读取高精度 3D 车身资产…")
        startProgressSimulation()

        loadCancellable?.cancel()
        loadCancellable = Entity.loadAsync(contentsOf: url)
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { [weak self] completion in
                    guard let self else { return }
                    if case .failure(let error) = completion {
                        self.stopProgressSimulation()
                        self.state = .failed(error.localizedDescription)
                    }
                },
                receiveValue: { [weak self] rawEntity in
                    guard let self else { return }
                    self.finishLoading(rawEntity: rawEntity)
                }
            )
    }

    /// 从内存缓存借出一份独立的克隆实体（保留缓存模板干净，不污染车漆/灯光原始材质）。
    func checkoutPreparedEntity() -> (entity: Entity, extents: SIMD3<Float>)? {
        guard let asset = cachedAsset else { return nil }
        let cloned = asset.normalizedEntity.clone(recursive: true)
        return (cloned, asset.extents)
    }

    // MARK: - 内部逻辑

    private func resolveSedanUSDZURL() -> URL? {
        if let url = Bundle.main.url(forResource: "sedan", withExtension: "usdz", subdirectory: "Models") {
            return url
        }
        return Bundle.main.url(forResource: "sedan", withExtension: "usdz")
    }

    private func finishLoading(rawEntity: Entity) {
        stopProgressSimulation()
        state = .loading(progress: 0.96, stageText: "校准影棚光影与底盘落地…")

        let rawContainer = Entity()
        rawContainer.addChild(rawEntity)

        let rawBounds = rawContainer.visualBounds(relativeTo: rawContainer)
        let extents = rawBounds.extents
        let maxDimension = max(extents.x, max(extents.y, extents.z))
        guard maxDimension.isFinite && maxDimension > 0.001 else {
            state = .failed("USDZ 模型包围盒异常")
            return
        }

        let targetLength: Float = 2.35
        let scale = targetLength / maxDimension
        let wrapper = Entity()
        wrapper.name = "NormalizedSedanWrapper"
        wrapper.addChild(rawContainer)

        rawContainer.scale = SIMD3<Float>(repeating: scale)
        let scaledBounds = rawContainer.visualBounds(relativeTo: wrapper)
        let center = scaledBounds.center
        rawContainer.position = SIMD3<Float>(
            -center.x,
            -scaledBounds.min.y,
            -center.z
        )

        cachedAsset = PreparedAsset(
            normalizedEntity: wrapper,
            extents: scaledBounds.extents
        )
        loadCancellable = nil
        state = .ready
    }

    private func startProgressSimulation() {
        stopProgressSimulation()
        progressTask = Task { @MainActor [weak self] in
            var progress: Double = 0.14
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 120_000_000)
                guard !Task.isCancelled, let self else { break }
                guard case .loading = self.state else { break }

                let remaining = max(0.0, 0.94 - progress)
                progress = min(0.94, progress + max(0.012, remaining * 0.16))

                let text: String
                if progress < 0.42 {
                    text = "读取高精度 3D 车身资产…"
                } else if progress < 0.76 {
                    text = "解码车漆与纹理贴图…"
                } else {
                    text = "校准影棚光影与底盘落地…"
                }
                self.state = .loading(progress: progress, stageText: text)
            }
        }
    }

    private func stopProgressSimulation() {
        progressTask?.cancel()
        progressTask = nil
    }
}
