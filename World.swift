import UIKit
import CoreGraphics
import CoreFoundation
import SceneKit

enum Kind { case low, high, block, gem, shield, magnet }

/// Small deterministic tiled maps keep the scene detailed without shipping large textures.
private enum SurfaceMaps {
    static let asphalt = make(seed: 17, contrast: 0.12)
    static let architecture = make(seed: 41, contrast: 0.09)
    static let sphere = make(seed: 73, contrast: 0.045)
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

private func material(_ color: UIColor, glow: Bool = false, texture: UIImage? = nil,
                      roughness: CGFloat = 0.55, metalness: CGFloat = 0.08) -> SCNMaterial {
    let m = SCNMaterial()
    m.diffuse.contents = texture ?? color
    m.lightingModel = glow ? .constant : .physicallyBased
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
        Biome(name: "закат", sky: [rgb(0x2B1055), rgb(0xD6507A), rgb(0xFFB56B)], ground: rgb(0x2A1240), tower: rgb(0x6B2D8F), neon: rgb(0xFFC371), danger: rgb(0xFF3F6C)),
        Biome(name: "лагуна", sky: [rgb(0x031B4E), rgb(0x0E7C9B), rgb(0x8EF6D2)], ground: rgb(0x052A3F), tower: rgb(0x0F6E8C), neon: rgb(0x6BFFE0), danger: rgb(0xFF7A59)),
        Biome(name: "сияние", sky: [rgb(0x050522), rgb(0x3B2A8F), rgb(0x35E0A1)], ground: rgb(0x0B0B2E), tower: rgb(0x34288A), neon: rgb(0x52FFB0), danger: rgb(0xD94BFF)),
        Biome(name: "сакура", sky: [rgb(0x4A2A6A), rgb(0xF08BB4), rgb(0xFFE1C9)], ground: rgb(0x4B2348), tower: rgb(0xB55A8C), neon: rgb(0xFFF0F6), danger: rgb(0xE8285A))
    ]

    let scene = SCNScene()
    let camera = SCNNode()
    private let ball = SCNNode()
    private let core = material(.red, texture: SurfaceMaps.sphere, roughness: 0.2, metalness: 0.38)
    private let ground = material(.black, texture: SurfaceMaps.asphalt, roughness: 0.92, metalness: 0.02)
    private let tower = material(.purple, texture: SurfaceMaps.architecture, roughness: 0.42, metalness: 0.16)
    private let neon = material(.white, glow: true), danger = material(.red, glow: true)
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
                           side * Float.random(in: 3.4...5.5), h / 2 - 1, Float(-(i / 2)) * 6)
            let cap = SCNNode(geometry: SCNBox(width: 1.45, height: 0.1, length: 1.45, chamferRadius: 0.05))
            cap.geometry?.materials = [neon]
            cap.position = SCNVector3(0, h / 2 - 0.3, 0)
            node.addChildNode(cap)
            decor.append(node)
        }

        ball.geometry = SCNSphere(radius: 0.4)
        ball.geometry?.materials = [core]
        let halo = SCNNode(geometry: SCNTorus(ringRadius: 0.55, pipeRadius: 0.025))
        halo.geometry?.materials = [neon]
        halo.eulerAngles.x = 0.5
        halo.runAction(.repeatForever(.rotateBy(x: 0, y: 6, z: 3, duration: 1.6)))
        ball.addChildNode(halo)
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
        neon.diffuse.contents = b.neon
        danger.diffuse.contents = b.danger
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
        case .shield: node = add(SCNTorus(ringRadius: 0.3, pipeRadius: 0.09), material(rgb(0x4DFF88), glow: true), x, 0.6, z)
        case .magnet: node = add(SCNTorus(ringRadius: 0.3, pipeRadius: 0.09), material(rgb(0x4DA6FF), glow: true), x, 0.6, z)
        }
        if kind == .shield || kind == .magnet { node.eulerAngles.x = .pi / 2 }
        if kind == .gem || kind == .shield || kind == .magnet {
            node.runAction(.repeatForever(.rotateBy(x: 0, y: 4, z: 0, duration: 1)))
        }
        items.append((node, kind))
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
        dust.birthRate = count * 20
        dust.emissionDuration = 0.05
        dust.loops = false
        dust.particleLifeSpan = 0.5
        dust.particleSize = 0.07
        dust.particleColor = color
        dust.particleVelocity = 4
        dust.spreadingAngle = 180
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
