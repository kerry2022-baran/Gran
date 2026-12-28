import UIKit
import CoreGraphics
import CoreFoundation
import SceneKit

enum Kind { case low, high, block, gem, shield, magnet }

/// Small deterministic tiled maps keep the scene detailed without shipping large textures.
private enum SurfaceMaps {
    static let asphalt = make(seed: 17, contrast: 0.12)
    static let architecture = make(seed: 41, contrast: 0.09)
    static let concrete = make(seed: 59, contrast: 0.17)
    static let sphere = make(seed: 73, contrast: 0.11)
    static let facade = makeFacade()
    static let normal = makeNormal()

    private static func hash(_ x: Int, _ y: Int, _ seed: Int) -> CGFloat {
        var value = UInt32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ seed &* 1442695041)
        value = (value ^ (value >> 13)) &* 1274126177
        value ^= value >> 16
        return CGFloat(value & 255) / 255
    }

    private static func noise(_ x: Int, _ y: Int, _ seed: Int, cell: Int = 1) -> CGFloat {
        // Periodic value noise makes the 128-pixel map wrap without a hard edge.
        let px = (x % 128 + 128) % 128
        let py = (y % 128 + 128) % 128
        let count = 128 / cell
        let gx = px / cell, gy = py / cell
        let fx = CGFloat(px % cell) / CGFloat(cell)
        let fy = CGFloat(py % cell) / CGFloat(cell)
        let sx = fx * fx * (3 - 2 * fx)
        let sy = fy * fy * (3 - 2 * fy)
        let top = hash(gx, gy, seed) * (1 - sx) + hash((gx + 1) % count, gy, seed) * sx
        let bottom = hash(gx, (gy + 1) % count, seed) * (1 - sx) + hash((gx + 1) % count, (gy + 1) % count, seed) * sx
        return top * (1 - sy) + bottom * sy
    }

    private static func make(seed: Int, contrast: CGFloat) -> UIImage {
        let size = 128
        var pixels = [UInt8](repeating: 255, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let broad = noise(x, y, seed, cell: 16)
                let grain = noise(x, y, seed + 29)
                let value = max(0, min(255, Int((0.79 + (broad - 0.5) * contrast + (grain - 0.5) * contrast * 0.42) * 255)))
                let offset = (y * size + x) * 4
                pixels[offset] = UInt8(value)
                pixels[offset + 1] = UInt8(value)
                pixels[offset + 2] = UInt8(value)
                pixels[offset + 3] = 255
            }
        }
        let data = Data(pixels) as CFData
        guard let provider = CGDataProvider(data: data),
              let image = CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: size * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true,
                                  intent: .defaultIntent) else { fatalError("could not create surface texture") }
        return UIImage(cgImage: image)
    }

    private static func makeFacade() -> UIImage {
        let size = 128
        var pixels = [UInt8](repeating: 255, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let column = x % 16, row = y % 16
                let pane = column >= 4 && column <= 11 && row >= 3 && row <= 12
                let cell = hash(x / 16, y / 16, 211)
                let glow: CGFloat = cell > 0.79 ? 0.16 : (cell > 0.46 ? 0.095 : 0.04)
                let grain = noise(x, y, 223) * 0.018
                let tone = pane ? glow + grain : 0.50 + grain
                let value = UInt8(max(0, min(255, Int(tone * 255))))
                let offset = (y * size + x) * 4
                pixels[offset] = value
                pixels[offset + 1] = value
                pixels[offset + 2] = value
                pixels[offset + 3] = 255
            }
        }
        let data = Data(pixels) as CFData
        guard let provider = CGDataProvider(data: data),
              let image = CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: size * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true,
                                  intent: .defaultIntent) else { fatalError("could not create facade texture") }
        return UIImage(cgImage: image)
    }

    private static func makeNormal() -> UIImage {
        let size = 128
        var pixels = [UInt8](repeating: 255, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let dx = noise(x + 1, y, 101, cell: 4) - noise(x - 1, y, 101, cell: 4)
                let dy = noise(x, y + 1, 101, cell: 4) - noise(x, y - 1, 101, cell: 4)
                let nx = max(0, min(255, Int((0.5 - dx * 0.55) * 255)))
                let ny = max(0, min(255, Int((0.5 - dy * 0.55) * 255)))
                let offset = (y * size + x) * 4
                pixels[offset] = UInt8(nx)
                pixels[offset + 1] = UInt8(ny)
                pixels[offset + 2] = 255
                pixels[offset + 3] = 255
            }
        }
        let data = Data(pixels) as CFData
        guard let provider = CGDataProvider(data: data),
              let image = CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: size * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true,
                                  intent: .defaultIntent) else { fatalError("could not create normal map") }
        return UIImage(cgImage: image)
    }
}

private func material(_ color: UIColor, texture: UIImage? = nil,
                      roughness: CGFloat = 0.55, metalness: CGFloat = 0.08) -> SCNMaterial {
    let m = SCNMaterial()
    m.diffuse.contents = texture ?? color
    m.lightingModel = .physicallyBased
    m.roughness.contents = roughness
    m.metalness.contents = metalness
    if texture != nil {
        m.multiply.contents = color
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.normal.contents = SurfaceMaps.normal
        m.normal.wrapS = .repeat
        m.normal.wrapT = .repeat
    }
    return m
}

final class World {
    struct Biome { let name: String; let sky: [UIColor]; let ground: UIColor; let tower: UIColor; let neon: UIColor; let danger: UIColor }
    static let biomes = [
        Biome(name: "камень", sky: [rgb(0x202426), rgb(0x5E6260), rgb(0xB4AA9B)], ground: rgb(0x292A29), tower: rgb(0x79746B), neon: rgb(0xD1C9BA), danger: rgb(0x79564E)),
        Biome(name: "туман", sky: [rgb(0x252A2C), rgb(0x727A77), rgb(0xC5C6BD)], ground: rgb(0x343737), tower: rgb(0x838984), neon: rgb(0xD8D7CE), danger: rgb(0x715D54)),
        Biome(name: "ночь", sky: [rgb(0x17191B), rgb(0x484B4A), rgb(0x929087)], ground: rgb(0x222424), tower: rgb(0x5D605E), neon: rgb(0xB8B8AF), danger: rgb(0x76504A)),
        Biome(name: "утро", sky: [rgb(0x424443), rgb(0x8F918B), rgb(0xD0C4B1)], ground: rgb(0x41413E), tower: rgb(0x91877A), neon: rgb(0xE1D9CA), danger: rgb(0x89584E))
    ]

    let scene = SCNScene()
    let camera = SCNNode()
    private let ball = SCNNode()
    private let sphereMesh = SCNNode()
    private let core = material(.red, texture: SurfaceMaps.sphere, roughness: 0.2, metalness: 0.38)
    private let ground = material(.black, texture: SurfaceMaps.asphalt, roughness: 0.92, metalness: 0.02)
    private let tower = material(.purple, texture: SurfaceMaps.facade, roughness: 0.68, metalness: 0.04)
    private let roof = material(rgb(0x77766F), texture: SurfaceMaps.architecture, roughness: 0.8, metalness: 0.03)
    private let neon = material(.white, texture: SurfaceMaps.sphere, roughness: 0.28, metalness: 0.45)
    private let danger = material(.white, texture: SurfaceMaps.concrete, roughness: 0.86, metalness: 0.03)
    private let pickupMetal = material(rgb(0xA9A89F), texture: SurfaceMaps.architecture, roughness: 0.31, metalness: 0.68)
    private let shieldMaterial = material(rgb(0xC4C1B5), texture: SurfaceMaps.sphere, roughness: 0.24, metalness: 0.58)
    private var items: [(node: SCNNode, kind: Kind)] = []
    private var decor: [SCNNode] = []

    private(set) var distance: Float = 0
    private(set) var gems = 0
    private(set) var biome = 0
    private(set) var shield = false
    private(set) var magnetTime: Float = 0
    var running = false
    var onCrash: () -> Void = {}

    private var lane = 0
    private var height: Float = 0
    private var rise: Float = 0
    private var slide: Float = 0
    private var safe: Float = 0
    private var nextRow: Float = 20
    private var speed: Float { return min(24, 10 + distance / 90) }

    init() {
        let lens = SCNCamera()
        lens.fieldOfView = 62
        lens.zFar = 90
        camera.camera = lens
        scene.rootNode.addChildNode(camera)
        for (type, power) in [(SCNLight.LightType.ambient, CGFloat(330)), (.directional, 1050)] {
            let node = SCNNode()
            node.light = SCNLight()
            node.light?.type = type
            node.light?.intensity = power
            if type == .directional {
                node.light?.castsShadow = true
                node.light?.shadowMode = .forward
                node.light?.shadowMapSize = CGSize(width: 256, height: 256)
                node.light?.shadowSampleCount = 2
                node.light?.shadowRadius = 5
                node.light?.shadowColor = UIColor(white: 0.04, alpha: 0.42)
            }
            node.eulerAngles = SCNVector3(Float(-0.9), 0.5, 0)
            scene.rootNode.addChildNode(node)
        }
        scene.lightingEnvironment.intensity = 0.65
        scene.fogStartDistance = 22
        scene.fogEndDistance = 62

        // The road is long; repeat its small-scale maps every two metres instead of stretching them end to end.
        ground.diffuse.contentsTransform = SCNMatrix4MakeScale(1, 45, 1)
        ground.normal.contentsTransform = SCNMatrix4MakeScale(1, 45, 1)
        add(SCNBox(width: 4.2, height: 0.2, length: 90, chamferRadius: 0), ground, 0, -0.1, -35)
        for x in [Float(-2.1), 2.1] { add(SCNBox(width: 0.08, height: 0.06, length: 90, chamferRadius: 0), neon, x, 0.04, -35) }
        for i in 0..<24 {
            for x in [Float(-0.6), 0.6] {
                decor.append(add(SCNBox(width: 0.04, height: 0.01, length: 1.1, chamferRadius: 0), neon, x, 0.01, Float(-i) * 3))
            }
        }
        for i in 0..<24 {
            let h = Float.random(in: 1.5...8)
            let side: Float = i % 2 == 0 ? -1 : 1
            let node = add(SCNBox(width: 1.4, height: CGFloat(h), length: 1.4, chamferRadius: 0.15), tower,
                           side * Float.random(in: 3.4...5.5), h / 2, Float(-(i / 2)) * 6)
            node.geometry?.materials = [tower, tower, roof, roof, tower, tower]
            let cap = SCNNode(geometry: SCNBox(width: 1.45, height: 0.1, length: 1.45, chamferRadius: 0.05))
            cap.geometry?.materials = [neon]
            cap.position = SCNVector3(0, h / 2 - 0.08, 0)
            node.addChildNode(cap)
            decor.append(node)
        }

        sphereMesh.geometry = SCNSphere(radius: 0.4)
        (sphereMesh.geometry as? SCNSphere)?.segmentCount = 48
        sphereMesh.geometry?.materials = [core]
        sphereMesh.position.y = 0.025 // visual clearance only; ball.position remains the collision center
        ball.addChildNode(sphereMesh)
        let halo = SCNNode(geometry: SCNTorus(ringRadius: 0.40, pipeRadius: 0.009))
        halo.geometry?.materials = [neon]
        halo.eulerAngles.x = 0.5
        halo.runAction(.repeatForever(.rotateBy(x: 0, y: 2.2, z: 0.8, duration: 4.5)))
        sphereMesh.addChildNode(halo)
        let meridian = SCNNode(geometry: SCNTorus(ringRadius: 0.395, pipeRadius: 0.007))
        meridian.geometry?.materials = [pickupMetal]
        meridian.eulerAngles = SCNVector3(1.05, 0.18, 0.8)
        sphereMesh.addChildNode(meridian)
        sphereMesh.runAction(.repeatForever(.rotateBy(x: 0.12, y: 1.1, z: 0.08, duration: 8)))
        scene.rootNode.addChildNode(ball)
        reset()
    }

    @discardableResult
    private func add(_ geometry: SCNGeometry, _ m: SCNMaterial, _ x: Float, _ y: Float, _ z: Float) -> SCNNode {
        geometry.materials = [m]
        let node = SCNNode(geometry: geometry)
        node.position = SCNVector3(x, y, z)
        scene.rootNode.addChildNode(node)
        return node
    }

    private func paint(_ index: Int, duration: Double) {
        biome = index
        let b = World.biomes[index]
        SCNTransaction.begin()
        SCNTransaction.animationDuration = duration
        ground.multiply.contents = b.ground
        tower.multiply.contents = b.tower
        neon.multiply.contents = b.neon
        danger.multiply.contents = b.danger
        roof.multiply.contents = b.tower.withAlphaComponent(0.82)
        scene.fogColor = b.sky[1]
        SCNTransaction.commit()
    }

    func reset() {
        items.forEach { $0.node.removeFromParentNode() }
        items = []
        distance = 0; gems = 0; lane = 0; height = 0; rise = 0; slide = 0; safe = 0
        nextRow = 20; shield = false; magnetTime = 0; running = false
        let skinIndex = max(0, min(Skin.all.count - 1, Save.int("skin")))
        core.multiply.contents = Skin.all[skinIndex].color
        core.emission.contents = Skin.all[skinIndex].color.withAlphaComponent(0.16)
        ball.isHidden = false
        ball.scale = SCNVector3(1, 1, 1)
        ball.position = SCNVector3(0, 0.4, 0)
        paint(0, duration: 0.5)
    }

    func move(_ step: Int) { lane = max(-1, min(1, lane + step)) }
    func jump() { if height == 0 { rise = 7.6; slide = 0 } }
    func duck() {
        if height > 0 { rise = -10 }
        slide = 0.65
    }

    private func spawn(_ kind: Kind, lane: Int, z: Float) {
        let x = Float(lane) * 1.2
        let node: SCNNode
        switch kind {
        case .low: node = add(SCNBox(width: 1, height: 0.55, length: 0.3, chamferRadius: 0.12), danger, x, 0.28, z)
        case .high: node = add(SCNBox(width: 1.1, height: 0.8, length: 0.3, chamferRadius: 0.12), danger, x, 1.3, z)
        case .block: node = add(SCNBox(width: 1, height: 2.4, length: 1, chamferRadius: 0.18), danger, x, 1.2, z)
        case .gem:
            node = add(SCNPyramid(width: 0.34, height: 0.26, length: 0.34), neon, x, 0.55, z)
            let under = SCNNode(geometry: node.geometry)
            under.eulerAngles.x = .pi
            node.addChildNode(under)
        case .shield: node = add(SCNTorus(ringRadius: 0.3, pipeRadius: 0.055), shieldMaterial, x, 0.6, z)
        case .magnet: node = makeMagnet(x: x, y: 0.6, z: z)
        }
        if kind == .shield { node.eulerAngles.x = .pi / 2 }
        if kind == .gem || kind == .shield || kind == .magnet {
            node.runAction(.repeatForever(.rotateBy(x: 0, y: kind == .magnet ? 0.55 : 2, z: 0.12, duration: 1.8)))
        }
        items.append((node, kind))
    }

    private func makeMagnet(x: Float, y: Float, z: Float) -> SCNNode {
        let root = SCNNode()
        root.position = SCNVector3(x, y, z)
        scene.rootNode.addChildNode(root)

        func part(_ width: CGFloat, _ height: CGFloat, _ x: Float, _ y: Float, _ surface: SCNMaterial) {
            let geometry = SCNBox(width: width, height: height, length: 0.16, chamferRadius: 0.045)
            geometry.materials = [surface]
            let node = SCNNode(geometry: geometry)
            node.position = SCNVector3(x, y, 0)
            root.addChildNode(node)
        }

        // A visible horseshoe body with contrasting pole faces reads as a magnet at a glance.
        part(0.15, 0.40, -0.18, 0.015, pickupMetal)
        part(0.15, 0.40, 0.18, 0.015, pickupMetal)
        part(0.42, 0.15, 0, -0.165, pickupMetal)
        part(0.15, 0.11, -0.18, 0.27, material(rgb(0x87584D), roughness: 0.38, metalness: 0.22))
        part(0.15, 0.11, 0.18, 0.27, material(rgb(0xDDD7C9), roughness: 0.42, metalness: 0.16))
        return root
    }

    /// One lane in each row is always free, so every run is fair.
    private func row() {
        let free = Int.random(in: -1...1)
        let others = [-1, 0, 1].filter { $0 != free }.shuffled()
        for other in others.prefix(distance > 250 ? 2 : 1) {
            spawn([Kind.low, .high, .block].randomElement()!, lane: other, z: -55)
        }
        if Int.random(in: 0..<14) == 0 {
            spawn(Bool.random() ? .shield : .magnet, lane: free, z: -55)
        } else {
            for i in 0..<3 { spawn(.gem, lane: free, z: -55 - Float(i) * 1.4) }
        }
    }

    private func burst(_ color: UIColor, at position: SCNVector3, count: CGFloat) {
        let dust = SCNParticleSystem()
        dust.birthRate = count * 12
        dust.emissionDuration = 0.12
        dust.loops = false
        dust.particleLifeSpan = count > 20 ? 0.42 : 0.22
        dust.particleSize = count > 20 ? 0.045 : 0.025
        dust.particleColor = color
        dust.particleVelocity = count > 20 ? 2.5 : 0.9
        dust.spreadingAngle = 135
        dust.blendMode = .additive
        let node = SCNNode()
        node.position = position
        node.addParticleSystem(dust)
        scene.rootNode.addChildNode(node)
        node.runAction(.sequence([.wait(duration: 1), .removeFromParentNode()]))
    }

    func step(_ dt: Float) {
        guard running else { return }
        let travel = speed * dt
        distance += travel
        safe = max(0, safe - dt)
        slide = max(0, slide - dt)
        magnetTime = max(0, magnetTime - dt)
        rise -= 23 * dt
        height = max(0, height + rise * dt)
        if height == 0 { rise = 0 }

        let squash: Float = slide > 0 && height == 0 ? 0.45 : 1
        ball.scale = SCNVector3(1, squash, 1)
        ball.position.x += (Float(lane) * 1.2 - ball.position.x) * min(1, dt * 16)
        ball.position.y = 0.4 * squash + height
        camera.position.x += (ball.position.x * 0.5 - camera.position.x) * min(1, dt * 6)
        camera.eulerAngles.z = (camera.position.x - ball.position.x * 0.5) * 0.08

        for node in decor {
            node.position.z += travel
            if node.position.z > 6 { node.position.z -= 72 }
        }
        nextRow -= travel
        if nextRow <= 0 {
            row()
            nextRow = max(9, speed * 0.8)
        }
        let current = Int(distance / 400) % World.biomes.count
        if current != biome { paint(current, duration: 2) }

        var kept: [(node: SCNNode, kind: Kind)] = []
        var crashed = false
        for item in items {
            let node = item.node
            node.position.z += travel
            if magnetTime > 0 && item.kind == .gem && node.position.z > -9 {
                node.position.x += (ball.position.x - node.position.x) * min(1, dt * 9)
                node.position.y += (ball.position.y - node.position.y) * min(1, dt * 9)
            }
            let near = abs(node.position.z) < 0.6 && abs(node.position.x - ball.position.x) < 0.7
            var remove = node.position.z > 5
            if near && !crashed {
                switch item.kind {
                case .gem:
                    if abs(node.position.y - ball.position.y) < 0.8 {
                        gems += 1; remove = true
                        burst(World.biomes[biome].neon, at: node.position, count: 14)
                    }
                case .shield: shield = true; remove = true
                case .magnet: magnetTime = 8; remove = true
                case .low, .high, .block:
                    let cleared = (item.kind == .low && height > 0.5) || (item.kind == .high && squash < 1 && height < 0.2)
                    if !cleared && safe == 0 {
                        burst(World.biomes[biome].danger, at: ball.position, count: 60)
                        if shield { shield = false; safe = 1.2; remove = true } else { crashed = true }
                    }
                }
            }
            if remove { node.removeFromParentNode() } else { kept.append(item) }
        }
        items = kept
        if crashed {
            running = false
            ball.isHidden = true
            onCrash()
        }
    }
}
