import Foundation
import RealityKit
import UIKit
import simd

/// 程序化低多边形轿车与展台构建器（USDZ 加载失败时的降级方案）。
/// 仅使用 iOS 17 安全 API：`MeshResource.generateBox` 与 `MeshDescriptor`。
enum ProceduralSedanBuilder {
    static func buildSedan() -> Entity {
        let root = Entity()
        root.name = "ProceduralSedanFallback"

        let bodyMaterial = SimpleMaterial(
            color: UIColor(red: 0.10, green: 0.12, blue: 0.15, alpha: 1.0),
            roughness: .float(0.28),
            isMetallic: true
        )
        let trimMaterial = SimpleMaterial(
            color: UIColor(red: 0.20, green: 0.22, blue: 0.26, alpha: 1.0),
            roughness: .float(0.35),
            isMetallic: true
        )
        let glassMaterial = SimpleMaterial(
            color: UIColor(red: 0.08, green: 0.12, blue: 0.18, alpha: 0.92),
            roughness: .float(0.08),
            isMetallic: true
        )
        let tireMaterial = SimpleMaterial(
            color: UIColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 1.0),
            roughness: .float(0.82),
            isMetallic: false
        )
        let rimMaterial = SimpleMaterial(
            color: UIColor(red: 0.72, green: 0.75, blue: 0.80, alpha: 1.0),
            roughness: .float(0.24),
            isMetallic: true
        )
        let headlightMaterial = UnlitMaterial(
            color: UIColor(red: 0.88, green: 0.95, blue: 1.0, alpha: 1.0)
        )
        let taillightMaterial = UnlitMaterial(
            color: UIColor(red: 0.92, green: 0.12, blue: 0.14, alpha: 1.0)
        )
        let grilleMaterial = SimpleMaterial(
            color: UIColor(red: 0.04, green: 0.05, blue: 0.06, alpha: 1.0),
            roughness: .float(0.55),
            isMetallic: true
        )

        // 车身主下体（长约 2.2m 沿 Z，宽约 0.94m 沿 X，轮胎底部贴合 y = 0）
        let wheelRadius: Float = 0.155
        let wheelWidth: Float = 0.11
        let lowerBody = makeBox(
            size: SIMD3<Float>(0.90, 0.25, 2.16),
            cornerRadius: 0.05,
            material: bodyMaterial,
            position: SIMD3<Float>(0, 0.265, 0)
        )
        root.addChild(lowerBody)

        // 前引擎盖略倾
        let hood = makeBox(
            size: SIMD3<Float>(0.86, 0.09, 0.68),
            cornerRadius: 0.03,
            material: bodyMaterial,
            position: SIMD3<Float>(0, 0.37, 0.68)
        )
        hood.orientation = simd_quatf(angle: 0.07, axis: SIMD3<Float>(1, 0, 0))
        root.addChild(hood)

        // 车尾箱
        let trunk = makeBox(
            size: SIMD3<Float>(0.86, 0.10, 0.44),
            cornerRadius: 0.03,
            material: bodyMaterial,
            position: SIMD3<Float>(0, 0.38, -0.80)
        )
        trunk.orientation = simd_quatf(angle: -0.05, axis: SIMD3<Float>(1, 0, 0))
        root.addChild(trunk)

        // 乘员舱顶体
        let cabin = makeBox(
            size: SIMD3<Float>(0.76, 0.26, 1.04),
            cornerRadius: 0.06,
            material: bodyMaterial,
            position: SIMD3<Float>(0, 0.525, -0.08)
        )
        root.addChild(cabin)

        // 深色低粗糙度车窗玻璃层
        let greenhouse = makeBox(
            size: SIMD3<Float>(0.775, 0.165, 0.90),
            cornerRadius: 0.035,
            material: glassMaterial,
            position: SIMD3<Float>(0, 0.52, -0.08)
        )
        root.addChild(greenhouse)

        // 前挡风玻璃
        let windshield = makeBox(
            size: SIMD3<Float>(0.72, 0.035, 0.34),
            cornerRadius: 0.01,
            material: glassMaterial,
            position: SIMD3<Float>(0, 0.50, 0.44)
        )
        windshield.orientation = simd_quatf(angle: 0.62, axis: SIMD3<Float>(1, 0, 0))
        root.addChild(windshield)

        // 后挡风玻璃
        let rearGlass = makeBox(
            size: SIMD3<Float>(0.72, 0.035, 0.32),
            cornerRadius: 0.01,
            material: glassMaterial,
            position: SIMD3<Float>(0, 0.50, -0.60)
        )
        rearGlass.orientation = simd_quatf(angle: -0.58, axis: SIMD3<Float>(1, 0, 0))
        root.addChild(rearGlass)

        // 左右侧裙饰条
        for side: Float in [-1, 1] {
            let skirt = makeBox(
                size: SIMD3<Float>(0.04, 0.055, 1.24),
                cornerRadius: 0.01,
                material: trimMaterial,
                position: SIMD3<Float>(side * 0.455, 0.155, 0)
            )
            root.addChild(skirt)

            // 外后视镜
            let mirror = makeBox(
                size: SIMD3<Float>(0.11, 0.055, 0.07),
                cornerRadius: 0.015,
                material: bodyMaterial,
                position: SIMD3<Float>(side * 0.47, 0.44, 0.31)
            )
            root.addChild(mirror)
        }

        // 前双格栅饰条
        for side: Float in [-1, 1] {
            let grille = makeBox(
                size: SIMD3<Float>(0.16, 0.09, 0.04),
                cornerRadius: 0.015,
                material: grilleMaterial,
                position: SIMD3<Float>(side * 0.095, 0.255, 1.075)
            )
            root.addChild(grille)
        }

        // 前 LED 大灯
        for side: Float in [-1, 1] {
            let light = makeBox(
                size: SIMD3<Float>(0.18, 0.045, 0.03),
                cornerRadius: 0.01,
                material: headlightMaterial,
                position: SIMD3<Float>(side * 0.31, 0.30, 1.078)
            )
            root.addChild(light)
        }

        // 尾灯（贯穿风格双段）
        for side: Float in [-1, 1] {
            let tail = makeBox(
                size: SIMD3<Float>(0.24, 0.042, 0.03),
                cornerRadius: 0.01,
                material: taillightMaterial,
                position: SIMD3<Float>(side * 0.28, 0.32, -1.078)
            )
            root.addChild(tail)
        }

        // 四只车轮（圆柱体沿 X 轴放置）
        let tireMesh = makeCylinderMesh(radius: wheelRadius, height: wheelWidth, segments: 24)
        let rimMesh = makeCylinderMesh(radius: wheelRadius * 0.62, height: wheelWidth + 0.012, segments: 18)
        let wheelRotate = simd_quatf(angle: .pi / 2, axis: SIMD3<Float>(0, 0, 1))
        let wheelPositions: [SIMD3<Float>] = [
            SIMD3<Float>(-0.425, wheelRadius, 0.67),
            SIMD3<Float>(0.425, wheelRadius, 0.67),
            SIMD3<Float>(-0.425, wheelRadius, -0.67),
            SIMD3<Float>(0.425, wheelRadius, -0.67)
        ]

        for pos in wheelPositions {
            let wheelGroup = Entity()
            wheelGroup.position = pos

            let tire = ModelEntity(mesh: tireMesh, materials: [tireMaterial])
            tire.orientation = wheelRotate
            wheelGroup.addChild(tire)

            let rim = ModelEntity(mesh: rimMesh, materials: [rimMaterial])
            rim.orientation = wheelRotate
            wheelGroup.addChild(rim)

            root.addChild(wheelGroup)
        }

        return root
    }

    static func buildStudioPedestal(isDarkMode: Bool) -> Entity {
        let pedestal = Entity()
        pedestal.name = "StudioPedestal"

        let discColor = isDarkMode
            ? UIColor(red: 0.145, green: 0.160, blue: 0.190, alpha: 1.0)
            : UIColor(red: 0.865, green: 0.888, blue: 0.922, alpha: 1.0)
        let ringColor = isDarkMode
            ? UIColor(red: 0.30, green: 0.36, blue: 0.46, alpha: 1.0)
            : UIColor(red: 0.74, green: 0.78, blue: 0.84, alpha: 1.0)

        let discMaterial = SimpleMaterial(
            color: discColor,
            roughness: .float(isDarkMode ? 0.38 : 0.58),
            isMetallic: isDarkMode
        )
        let ringMaterial = SimpleMaterial(
            color: ringColor,
            roughness: .float(isDarkMode ? 0.28 : 0.35),
            isMetallic: true
        )

        let outerMesh = makeCylinderMesh(radius: 1.56, height: 0.04, segments: 56)
        let outer = ModelEntity(mesh: outerMesh, materials: [ringMaterial])
        outer.position = SIMD3<Float>(0, -0.025, 0)
        pedestal.addChild(outer)

        let innerMesh = makeCylinderMesh(radius: 1.50, height: 0.045, segments: 56)
        let inner = ModelEntity(mesh: innerMesh, materials: [discMaterial])
        inner.position = SIMD3<Float>(0, -0.0225, 0)
        pedestal.addChild(inner)

        return pedestal
    }

    // MARK: - 几何辅助（iOS 17 安全）

    private static func makeBox(
        size: SIMD3<Float>,
        cornerRadius: Float,
        material: any Material,
        position: SIMD3<Float>
    ) -> ModelEntity {
        let mesh = MeshResource.generateBox(size: size, cornerRadius: cornerRadius)
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.position = position
        return entity
    }

    /// 使用 `MeshDescriptor` 生成沿 Y 轴的圆柱网格（兼容 iOS 17，失败时安全降级为方盒）。
    private static func makeCylinderMesh(radius: Float, height: Float, segments: Int) -> MeshResource {
        let count = max(segments, 8)
        let halfH = height * 0.5

        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []

        // 侧面顶点（每段独立上下顶点，保持平滑侧面法线）
        for i in 0..<count {
            let angle = (Float(i) / Float(count)) * 2.0 * Float.pi
            let nx = cos(angle)
            let nz = sin(angle)
            let px = nx * radius
            let pz = nz * radius

            positions.append(SIMD3<Float>(px, -halfH, pz))
            normals.append(SIMD3<Float>(nx, 0, nz))

            positions.append(SIMD3<Float>(px, halfH, pz))
            normals.append(SIMD3<Float>(nx, 0, nz))
        }

        for i in 0..<count {
            let next = (i + 1) % count
            let b0 = UInt32(i * 2)
            let t0 = UInt32(i * 2 + 1)
            let b1 = UInt32(next * 2)
            let t1 = UInt32(next * 2 + 1)

            indices.append(contentsOf: [b0, t1, b1])
            indices.append(contentsOf: [b0, t0, t1])
        }

        // 顶面中心与边缘
        let topCenterIndex = UInt32(positions.count)
        positions.append(SIMD3<Float>(0, halfH, 0))
        normals.append(SIMD3<Float>(0, 1, 0))

        let topRingStart = UInt32(positions.count)
        for i in 0..<count {
            let angle = (Float(i) / Float(count)) * 2.0 * Float.pi
            positions.append(SIMD3<Float>(cos(angle) * radius, halfH, sin(angle) * radius))
            normals.append(SIMD3<Float>(0, 1, 0))
        }
        for i in 0..<count {
            let next = (i + 1) % count
            indices.append(contentsOf: [topCenterIndex, topRingStart + UInt32(next), topRingStart + UInt32(i)])
        }

        // 底面中心与边缘
        let bottomCenterIndex = UInt32(positions.count)
        positions.append(SIMD3<Float>(0, -halfH, 0))
        normals.append(SIMD3<Float>(0, -1, 0))

        let bottomRingStart = UInt32(positions.count)
        for i in 0..<count {
            let angle = (Float(i) / Float(count)) * 2.0 * Float.pi
            positions.append(SIMD3<Float>(cos(angle) * radius, -halfH, sin(angle) * radius))
            normals.append(SIMD3<Float>(0, -1, 0))
        }
        for i in 0..<count {
            let next = (i + 1) % count
            indices.append(contentsOf: [bottomCenterIndex, bottomRingStart + UInt32(i), bottomRingStart + UInt32(next)])
        }

        var descriptor = MeshDescriptor(name: "ProceduralCylinder")
        descriptor.positions = MeshBuffer(positions)
        descriptor.normals = MeshBuffer(normals)
        descriptor.primitives = .triangles(indices)

        do {
            return try MeshResource.generate(from: [descriptor])
        } catch {
            return MeshResource.generateBox(size: SIMD3<Float>(radius * 2, height, radius * 2))
        }
    }
}
