import CoreGraphics
import Foundation
import RealityKit
import UIKit
import simd

/// 程序化低多边形轿车、无缝影棚地面与车底柔和阴影构建器（iOS 17 安全 API）。
enum ProceduralSedanBuilder {
    private static var contactShadowTextureCache: [Bool: TextureResource] = [:]
    private static var radialFloorGlowTextureCache: [Bool: TextureResource] = [:]

    static func buildSedan() -> Entity {
        let root = Entity()
        root.name = "ProceduralSedanFallback"

        let bodyMaterial = SimpleMaterial(
            color: UIColor(red: 0.035, green: 0.042, blue: 0.062, alpha: 1.0),
            roughness: .float(0.24),
            isMetallic: true
        )
        let trimMaterial = SimpleMaterial(
            color: UIColor(red: 0.16, green: 0.18, blue: 0.22, alpha: 1.0),
            roughness: .float(0.32),
            isMetallic: true
        )
        let glassMaterial = SimpleMaterial(
            color: UIColor(red: 0.06, green: 0.10, blue: 0.15, alpha: 0.92),
            roughness: .float(0.06),
            isMetallic: true
        )
        let tireMaterial = SimpleMaterial(
            color: UIColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1.0),
            roughness: .float(0.84),
            isMetallic: false
        )
        let rimMaterial = SimpleMaterial(
            color: UIColor(red: 0.74, green: 0.77, blue: 0.82, alpha: 1.0),
            roughness: .float(0.22),
            isMetallic: true
        )
        let headlightMaterial = SimpleMaterial(
            color: UIColor(red: 0.82, green: 0.90, blue: 0.98, alpha: 1.0),
            roughness: .float(0.18),
            isMetallic: false
        )
        let taillightMaterial = SimpleMaterial(
            color: UIColor(red: 0.58, green: 0.06, blue: 0.08, alpha: 1.0),
            roughness: .float(0.20),
            isMetallic: false
        )
        let grilleMaterial = SimpleMaterial(
            color: UIColor(red: 0.04, green: 0.04, blue: 0.05, alpha: 1.0),
            roughness: .float(0.45),
            isMetallic: true
        )

        let wheelRadius: Float = 0.155
        let wheelWidth: Float = 0.11

        let lowerBody = makeBox(
            name: "BodyPaint_Lower",
            size: SIMD3<Float>(0.90, 0.25, 2.16),
            cornerRadius: 0.05,
            material: bodyMaterial,
            position: SIMD3<Float>(0, 0.265, 0)
        )
        root.addChild(lowerBody)

        let hood = makeBox(
            name: "BodyPaint_Hood",
            size: SIMD3<Float>(0.86, 0.09, 0.68),
            cornerRadius: 0.03,
            material: bodyMaterial,
            position: SIMD3<Float>(0, 0.37, 0.68)
        )
        hood.orientation = simd_quatf(angle: 0.07, axis: SIMD3<Float>(1, 0, 0))
        root.addChild(hood)

        let trunk = makeBox(
            name: "BodyPaint_Trunk",
            size: SIMD3<Float>(0.86, 0.10, 0.44),
            cornerRadius: 0.03,
            material: bodyMaterial,
            position: SIMD3<Float>(0, 0.38, -0.80)
        )
        trunk.orientation = simd_quatf(angle: -0.05, axis: SIMD3<Float>(1, 0, 0))
        root.addChild(trunk)

        let cabin = makeBox(
            name: "BodyPaint_Cabin",
            size: SIMD3<Float>(0.76, 0.26, 1.04),
            cornerRadius: 0.06,
            material: bodyMaterial,
            position: SIMD3<Float>(0, 0.525, -0.08)
        )
        root.addChild(cabin)

        let greenhouse = makeBox(
            name: "Glass_Greenhouse",
            size: SIMD3<Float>(0.775, 0.165, 0.90),
            cornerRadius: 0.035,
            material: glassMaterial,
            position: SIMD3<Float>(0, 0.52, -0.08)
        )
        root.addChild(greenhouse)

        let windshield = makeBox(
            name: "Glass_Windshield",
            size: SIMD3<Float>(0.72, 0.035, 0.34),
            cornerRadius: 0.01,
            material: glassMaterial,
            position: SIMD3<Float>(0, 0.50, 0.44)
        )
        windshield.orientation = simd_quatf(angle: 0.62, axis: SIMD3<Float>(1, 0, 0))
        root.addChild(windshield)

        let rearGlass = makeBox(
            name: "Glass_Rear",
            size: SIMD3<Float>(0.72, 0.035, 0.32),
            cornerRadius: 0.01,
            material: glassMaterial,
            position: SIMD3<Float>(0, 0.50, -0.60)
        )
        rearGlass.orientation = simd_quatf(angle: -0.58, axis: SIMD3<Float>(1, 0, 0))
        root.addChild(rearGlass)

        // 侧裙与带真实铰链的后视镜（支持 ±65° 折叠动画）
        for side: Float in [-1, 1] {
            let sideTag = side > 0 ? "L" : "R"
            let skirt = makeBox(
                name: "Trim_Skirt_\(sideTag)",
                size: SIMD3<Float>(0.04, 0.055, 1.24),
                cornerRadius: 0.01,
                material: trimMaterial,
                position: SIMD3<Float>(side * 0.455, 0.155, 0)
            )
            root.addChild(skirt)

            let mirrorPivot = Entity()
            mirrorPivot.name = "MirrorPivot_\(sideTag)"
            mirrorPivot.position = SIMD3<Float>(side * 0.425, 0.44, 0.31)
            let mirrorCap = makeBox(
                name: "BodyPaint_Mirror_\(sideTag)",
                size: SIMD3<Float>(0.11, 0.052, 0.068),
                cornerRadius: 0.014,
                material: bodyMaterial,
                position: SIMD3<Float>(side * 0.05, 0, 0)
            )
            mirrorPivot.addChild(mirrorCap)
            root.addChild(mirrorPivot)
        }

        // 前双格栅
        for side: Float in [-1, 1] {
            let grille = makeBox(
                name: "Trim_Grille",
                size: SIMD3<Float>(0.16, 0.09, 0.04),
                cornerRadius: 0.015,
                material: grilleMaterial,
                position: SIMD3<Float>(side * 0.095, 0.255, 1.075)
            )
            root.addChild(grille)
        }

        // 前大灯（可互动点亮）
        for side: Float in [-1, 1] {
            let sideTag = side > 0 ? "L" : "R"
            let light = makeBox(
                name: "Headlight_\(sideTag)",
                size: SIMD3<Float>(0.18, 0.045, 0.03),
                cornerRadius: 0.01,
                material: headlightMaterial,
                position: SIMD3<Float>(side * 0.31, 0.30, 1.078)
            )
            root.addChild(light)
        }

        // 尾灯（可互动点亮刹车灯）
        for side: Float in [-1, 1] {
            let sideTag = side > 0 ? "L" : "R"
            let tail = makeBox(
                name: "Taillight_\(sideTag)",
                size: SIMD3<Float>(0.24, 0.042, 0.03),
                cornerRadius: 0.01,
                material: taillightMaterial,
                position: SIMD3<Float>(side * 0.28, 0.32, -1.078)
            )
            root.addChild(tail)
        }

        // 四只车轮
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

    /// 无缝哑光影棚地面（替代大白椭圆地台，自然融入深浅色背景）
    static func buildStudioFloor(isDarkMode: Bool) -> Entity {
        let floorRoot = Entity()
        floorRoot.name = "StudioFloor"

        let floorColor = isDarkMode
            ? UIColor(red: 0.039, green: 0.043, blue: 0.055, alpha: 1.0)
            : UIColor(red: 0.905, green: 0.922, blue: 0.945, alpha: 1.0)

        let planeMesh = MeshResource.generatePlane(width: 18.0, depth: 18.0)
        var floorMaterial = PhysicallyBasedMaterial()
        floorMaterial.baseColor = .init(tint: floorColor)
        floorMaterial.roughness = .init(floatLiteral: isDarkMode ? 0.68 : 0.88)
        floorMaterial.metallic = .init(floatLiteral: isDarkMode ? 0.14 : 0.02)

        let floorEntity = ModelEntity(mesh: planeMesh, materials: [floorMaterial])
        floorEntity.position = SIMD3<Float>(0, -0.002, 0)
        floorRoot.addChild(floorEntity)

        // 极细影棚地平线微环（克制空间参考，非白地台）
        if let gridTex = makeRadialFloorGlowTexture(isDarkMode: isDarkMode) {
            var glowMat = UnlitMaterial()
            glowMat.color = .init(tint: .white, texture: .init(gridTex))
            glowMat.blending = .transparent(opacity: .init(floatLiteral: isDarkMode ? 0.42 : 0.25))
            let glowPlane = ModelEntity(
                mesh: MeshResource.generatePlane(width: 5.8, depth: 5.8),
                materials: [glowMat]
            )
            glowPlane.position = SIMD3<Float>(0, 0.0005, 0)
            floorRoot.addChild(glowPlane)
        }

        return floorRoot
    }

    /// 车底柔和接触阴影（基于 CoreGraphics 径向高斯渐变贴图，iOS 17 安全）
    static func buildUnderbodyShadow(extents: SIMD3<Float>, isDarkMode: Bool) -> Entity {
        let shadowWidth = max(extents.x * 1.48, 1.38)
        let shadowDepth = max(extents.z * 1.24, 2.75)

        let mesh = MeshResource.generatePlane(width: shadowWidth, depth: shadowDepth)
        var material = UnlitMaterial()
        if let tex = makeContactShadowTexture(isDarkMode: isDarkMode) {
            material.color = .init(tint: .white, texture: .init(tex))
            material.blending = .transparent(opacity: .init(floatLiteral: isDarkMode ? 0.82 : 0.48))
        } else {
            material.color = .init(tint: UIColor.black.withAlphaComponent(isDarkMode ? 0.55 : 0.22))
            material.blending = .transparent(opacity: .init(floatLiteral: 0.5))
        }

        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.name = "UnderbodyContactShadow"
        entity.position = SIMD3<Float>(0, 0.0025, 0)
        return entity
    }

    // MARK: - 程序化贴图生成（CoreGraphics -> TextureResource）

    private static func makeContactShadowTexture(isDarkMode: Bool) -> TextureResource? {
        if let cached = contactShadowTextureCache[isDarkMode] {
            return cached
        }
        let width = 256
        let height = 512
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))

        // 椭圆柔边阴影
        ctx.saveGState()
        ctx.translateBy(x: CGFloat(width) * 0.5, y: CGFloat(height) * 0.5)
        ctx.scaleBy(x: 1.0, y: CGFloat(height) / CGFloat(width))

        let maxAlpha: CGFloat = isDarkMode ? 0.92 : 0.72
        let colors = [
            UIColor(red: 0, green: 0, blue: 0, alpha: maxAlpha).cgColor,
            UIColor(red: 0, green: 0, blue: 0, alpha: maxAlpha * 0.68).cgColor,
            UIColor(red: 0, green: 0, blue: 0, alpha: maxAlpha * 0.22).cgColor,
            UIColor(red: 0, green: 0, blue: 0, alpha: 0.0).cgColor
        ] as CFArray
        let locations: [CGFloat] = [0.0, 0.38, 0.72, 1.0]

        if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) {
            ctx.drawRadialGradient(
                gradient,
                startCenter: .zero,
                startRadius: 0,
                endCenter: .zero,
                endRadius: CGFloat(width) * 0.48,
                options: [.drawsAfterEndLocation]
            )
        }
        ctx.restoreGState()

        guard let cgImage = ctx.makeImage() else { return nil }
        let tex = try? TextureResource.generate(from: cgImage, options: .init(semantic: .color))
        if let tex {
            contactShadowTextureCache[isDarkMode] = tex
        }
        return tex
    }

    private static func makeRadialFloorGlowTexture(isDarkMode: Bool) -> TextureResource? {
        if let cached = radialFloorGlowTextureCache[isDarkMode] {
            return cached
        }
        let size = 256
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))
        let center = CGPoint(x: CGFloat(size) * 0.5, y: CGFloat(size) * 0.5)
        let centerColor = isDarkMode
            ? UIColor(red: 0.16, green: 0.22, blue: 0.34, alpha: 0.36).cgColor
            : UIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.55).cgColor
        let edgeColor = UIColor.clear.cgColor
        let colors = [centerColor, edgeColor] as CFArray
        let locations: [CGFloat] = [0.0, 1.0]

        if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) {
            ctx.drawRadialGradient(
                gradient,
                startCenter: center,
                startRadius: 0,
                endCenter: center,
                endRadius: CGFloat(size) * 0.48,
                options: []
            )
        }

        guard let cgImage = ctx.makeImage() else { return nil }
        let tex = try? TextureResource.generate(from: cgImage, options: .init(semantic: .color))
        if let tex {
            radialFloorGlowTextureCache[isDarkMode] = tex
        }
        return tex
    }

    // MARK: - 几何辅助（iOS 17 安全）

    private static func makeBox(
        name: String,
        size: SIMD3<Float>,
        cornerRadius: Float,
        material: any Material,
        position: SIMD3<Float>
    ) -> ModelEntity {
        let mesh = MeshResource.generateBox(size: size, cornerRadius: cornerRadius)
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.name = name
        entity.position = position
        return entity
    }

    private static func makeCylinderMesh(radius: Float, height: Float, segments: Int) -> MeshResource {
        let count = max(segments, 8)
        let halfH = height * 0.5

        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []

        for i in 0..<count {
            let angle = (Float(i) / Float(count)) * 2.0 * Float.pi
            let nx = cos(angle)
            let nz = sin(angle)
            positions.append(SIMD3<Float>(nx * radius, -halfH, nz * radius))
            normals.append(SIMD3<Float>(nx, 0, nz))
            positions.append(SIMD3<Float>(nx * radius, halfH, nz * radius))
            normals.append(SIMD3<Float>(nx, 0, nz))
        }

        for i in 0..<count {
            let next = (i + 1) % count
            let b0 = UInt32(i * 2)
            let t0 = UInt32(i * 2 + 1)
            let b1 = UInt32(next * 2)
            let t1 = UInt32(next * 2 + 1)
            indices.append(contentsOf: [b0, t1, b1, b0, t0, t1])
        }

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
