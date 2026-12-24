import RealityKit
import UIKit
import simd

enum AlpinePlant {
    case spruce1, spruce2, spruce3, larch, spruce4, snag, bough1, bough2, larchBough, rose, grass, meadow, fern, mugo

    private var area: (Float, Float, Float, Float) {
        switch self {
        case .spruce1: return (0, 0, 384, 1_024)
        case .spruce2: return (384, 0, 320, 1_024)
        case .spruce3: return (704, 0, 448, 1_024)
        case .larch: return (1_152, 0, 416, 1_024)
        case .spruce4: return (1_568, 0, 272, 1_024)
        case .snag: return (1_840, 0, 208, 1_024)
        case .bough1: return (0, 1_024, 512, 512)
        case .bough2: return (512, 1_024, 512, 512)
        case .larchBough: return (1_024, 1_024, 512, 512)
        case .rose: return (1_536, 1_024, 512, 512)
        case .grass: return (0, 1_536, 512, 512)
        case .meadow: return (512, 1_536, 512, 512)
        case .fern: return (1_024, 1_536, 512, 512)
        case .mugo: return (1_536, 1_536, 512, 512)
        }
    }

    var tile: RaceTile {
        let (x, y, w, h) = area
        return RaceTile(low: [(x + 2) / 2_048, 1 - (y + h - 2) / 2_048], high: [(x + w - 2) / 2_048, 1 - (y + 2) / 2_048])
    }

    var wide: Float { area.2 / area.3 }
}

extension RaceStage {
    private func alpineLeafMaterial(_ graph: String = "Leaf", tint: SIMD3<Float>, through: SIMD3<Float>, cut: Float, sway: Float, grow: Float = 0.006) -> any RealityKit.Material {
        let atlas = RaceTextures.load("alpine_plants.heic")
        if var material = Self.alpineGraph(graph) as? ShaderGraphMaterial, let atlas {
            RaceSurfaces.set(&material, ["Atlas": .textureResource(atlas), "Tint": RaceSurfaces.color(tint), "Through": RaceSurfaces.color(through),
                                         "Beam": RaceSurfaces.color([2.95, 2.26, 1.50]), "Above": RaceSurfaces.color([0.42, 0.56, 0.86]), "Below": RaceSurfaces.color([0.20, 0.20, 0.17]),
                                         "Sun": .simd3Float(simd_normalize(atmosphere.sunDirection)), "Cut": .float(cut), "Sway": .float(sway), "Grow": .float(grow)])
            if graph == "Tree", let shape = RaceTextures.load("alpine_plants_shape.jpg", raw: true) { RaceSurfaces.set(&material, ["Shape": .textureResource(shape)]) }
            material.faceCulling = .back
            return material
        }
        return RaceSurfaces.cards(atlas, tint: tint, through: through, sun: atmosphere.sunDirection, cut: cut, sway: sway)
    }

    func alpineCrown() -> RaceFinish {
        finish("alpine.crown", cards: true) { alpineLeafMaterial("Tree", tint: [2.9, 2.75, 2.2], through: [0.34, 0.34, 0.10], cut: 0.40, sway: 0.05) }
    }

    func alpineLeaf() -> RaceFinish {
        finish("alpine.leaf", cards: true) { alpineLeafMaterial(tint: [1.95, 1.98, 1.60], through: [0.34, 0.36, 0.10], cut: 0.40, sway: 0.05) }
    }

    func alpineGrass() -> RaceFinish {
        finish("alpine.grass", cards: true) { alpineLeafMaterial(tint: [1.45, 1.50, 1.10], through: [0.46, 0.44, 0.14], cut: 0.34, sway: 0.06, grow: 0.0015) }
    }

    func alpineTree(at spot: SIMD2<Double>, height: Float, kind: AlpinePlant, seed: Int, near: Bool, casts: Bool = true) {
        var dice = RaceDice(seed &* 31 &+ 7)
        let wide = height * kind.wide * dice.float(0.94, 1.14), rim = Double(wide) * 0.32
        let foot = [SIMD2(rim, 0), SIMD2(-rim, 0), SIMD2(0, rim), SIMD2(0, -rim)].map { ground.height(at: spot + $0) }.min() ?? 0
        let base = flat(spot, height: min(Float(foot) + 0.25, Float(ground.height(at: spot)) - 0.15)), crown = alpineCrown()
        let turn = dice.float(0, 3), flip = dice.roll() < 0.5, tone = dice.float(-0.5, 0.5)
        let tilt = SIMD3<Float>(dice.float(-1, 1), 0, dice.float(-1, 1)) * height * (dice.roll() < 0.12 ? 0.07 : 0.015)
        func sheets(_ count: Int, _ mesh: inout RaceKitMesh, from: Float = 0, scale: Float = 1, tall reach: Float = 1, light: Float = 1) {
            for index in 0..<count {
                let angle = turn + from + Float(index) / Float(count) * .pi, mirrored = (index % 2 == 0) != flip
                let level = SIMD3<Float>(cos(angle), 0, sin(angle)), tile = mirrored ? kind.tile.mirrored : kind.tile
                let mark = simd_normalize(level * (mirrored ? -1 : 1) + [0, tone, 0])
                let first = UInt32(mesh.positions.count)
                for (side, tall, depth) in [(Float(-1), Float(0), Float(0.40)), (1, 0, 0.40), (1, 0.4, 0.90), (-1, 0.4, 0.90), (1, 1, 1), (-1, 1, 1)] {
                    mesh.vertex(base + level * side * wide * scale / 2 + [0, tall * height * reach, 0] + tilt * tall * tall, mark,
                                [side < 0 ? tile.low.x : tile.high.x, tile.low.y + (tile.high.y - tile.low.y) * tall], [tall * tall, depth * light])
                }
                for (a, b, c) in [(0, 1, 2), (0, 2, 3), (3, 2, 4), (3, 4, 5)] as [(UInt32, UInt32, UInt32)] { mesh.triangle(first + a, first + b, first + c) }
            }
        }
        if near, kind != .snag {
            let touch = RaceReach(near: 0, far: 95)
            alpinePaint(.bark, at: spot, reach: touch) { $0.tube(base, base + [0, height * 0.34, 0] + tilt * 0.1, radius: height * 0.0095, tip: height * 0.004, sides: 6) }
            draw(crown, at: spot, reach: touch) { sheets(2, &$0, from: 0.7, scale: 0.66, tall: 0.93, light: 0.5) }
            draw(alpineLeaf(), at: spot, reach: touch) { alpineBoughs(&$0, base, height, kind, tilt, &dice) }
        }
        alpineMass(crown, at: spot) { sheets(near ? 3 : 2, &$0) }
        if casts {
            shade.cast(kind == .snag ? .post : .conifer, at: spot, width: Double(wide) * (kind == .snag ? 0.12 : 1.1), height: Double(height), strength: 0.86)
            shade.contact(spot, radius: Double(wide) * 0.72, strength: kind == .snag ? 0.3 : 0.66)
        } else {
            shade.contact(spot + SIMD2(Double(shade.away.x), Double(shade.away.y)) * Double(height) * 0.45, radius: Double(height) * 0.62, strength: 0.5)
            shade.contact(spot, radius: Double(wide) * 0.6, strength: 0.5)
        }
        featureCount += 1
    }

    private func alpineBoughs(_ mesh: inout RaceKitMesh, _ base: SIMD3<Float>, _ height: Float, _ kind: AlpinePlant, _ tilt: SIMD3<Float>, _ dice: inout RaceDice) {
        let larch = kind == .larch, tiers = larch ? 13 : 17
        let spread = height * kind.wide * 0.46
        var turn = dice.float(0, 6)
        for tier in 0..<tiers {
            let t = max(0, (Float(tier) + dice.float(-0.25, 0.25)) / Float(tiers - 1))
            let y = height * (0.035 + 0.83 * t), reach = spread * pow(max(0.02, 1 - t), 0.82) * min(1, 0.80 + t * 3) + height * 0.022
            let around = t < 0.55 ? 7 : 5
            for index in 0..<around {
                let angle = turn + (Float(index) + dice.float(-0.22, 0.22)) / Float(around) * 2 * .pi
                let out = reach * dice.float(0.66, 1.10), side = SIMD3<Float>(-sin(angle), 0, cos(angle)) * out * 0.44
                let radial = SIMD3<Float>(cos(angle), 0, sin(angle))
                let pitch = (larch ? -0.02 : -0.16) + 0.62 * t * t + dice.float(-0.12, 0.12), droop = (larch ? 0.05 : 0.13) * (1 - t), fold = SIMD3<Float>(0, out * (larch ? 0.10 : 0.20), 0)
                let root = base + [0, y + dice.float(-0.02, 0.02) * height, 0] + tilt * t * t
                let mid = root + radial * out * 0.52 + [0, out * (pitch * 0.52 - droop), 0], tip = root + radial * out + [0, out * (pitch - droop * 0.55), 0]
                let tile = larch ? AlpinePlant.larchBough.tile : (dice.roll() < 0.5 ? AlpinePlant.bough1.tile : AlpinePlant.bough2.tile.mirrored)
                let middle = (tile.low.y + tile.high.y) / 2, spine = (tile.low.x + tile.high.x) / 2, lift = simd_normalize(radial * 0.8 + [0, 0.75, 0]), light = (0.62 + 0.38 * t) * dice.float(0.80, 1.08)
                let across = side / simd_length(side)
                let first = UInt32(mesh.positions.count)
                for (spot, v, depth, sway) in [(root, tile.low.y, 0.30 * light, Float(0)), (mid, middle, 0.74 * light, 0.35), (tip, tile.high.y, light, 0.8)] {
                    mesh.vertex(spot - side - fold, simd_normalize(lift - across * 0.9), [tile.low.x, v], [sway, depth])
                    mesh.vertex(spot, lift, [spine, v], [sway, depth])
                    mesh.vertex(spot + side - fold, simd_normalize(lift + across * 0.9), [tile.high.x, v], [sway, depth])
                }
                for row in 0..<UInt32(2) {
                    for column in 0..<UInt32(2) {
                        let a = first + row * 3 + column
                        mesh.triangle(a, a + 1, a + 4)
                        mesh.triangle(a, a + 4, a + 3)
                    }
                }
            }
            turn += 0.55
        }
    }

    func alpineCard(_ kind: AlpinePlant, at spot: SIMD2<Double>, width: Float, height: Float? = nil, cards: Int = 2, yaw: Float, reach: RaceReach = .close, sink: Float = 0.06, contact: Bool = false) {
        let base = onGround(spot, ground, height: -sink), tall = height ?? width
        let fill: (inout RaceKitMesh) -> Void = { mesh in
            for index in 0..<cards {
                let angle = yaw + Float(index) / Float(cards) * .pi
                mesh.card(base, right: SIMD3<Float>(cos(angle), 0, sin(angle)) * width, height: tall, tile: index.isMultiple(of: 2) ? kind.tile : kind.tile.mirrored,
                          lean: [sin(angle * 3) * tall * 0.05, 0, cos(angle * 2) * tall * 0.05], depth: kind == .mugo ? 0.7 : 0.62)
            }
        }
        let skin = kind == .mugo ? alpineLeaf() : alpineGrass()
        if reach == .distant { alpineMass(skin, at: spot, fill) } else { draw(skin, at: spot, reach: reach, fill) }
        if contact { shade.contact(spot, radius: Double(width) * 0.55, strength: 0.42) }
    }
}
