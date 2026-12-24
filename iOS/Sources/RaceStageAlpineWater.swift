import RealityKit
import UIKit
import simd

extension RaceStage {
    func alpineFlowing(_ name: String, mark: TextureResource? = RaceStage.alpineTorrent, power: Float, pace: Float, color: SIMD3<Float> = [0.86, 0.93, 1.0]) -> RaceFinish {
        finish("alpine.water.\(name)", layered: true) { () -> any RealityKit.Material in
            if var material = RaceSurfaces.graph("Flow") as? ShaderGraphMaterial, let mark {
                RaceSurfaces.set(&material, ["Mark": .textureResource(mark), "Color": RaceSurfaces.color(color), "Power": .float(power), "Pace": .float(pace)])
                material.faceCulling = .none
                material.writesDepth = false
                return material
            }
            return RaceSurfaces.decal(mark, tint: .white, opacity: 0.8)
        }
    }

    static let alpineTorrent: TextureResource? = RaceTextures.draw("alpine.torrent", width: 512, height: 512, opaque: false) { cg, _ in
        var dice = RaceDice(29)
        cg.setLineCap(.round)
        for index in 0..<760 {
            let x = dice.roll(-10, 522), y = dice.roll(0, 512), broad = index < 70, long = dice.roll(broad ? 120 : 30, broad ? 330 : 210), wide = dice.roll(0.8, broad ? 13 : 4.5), light = dice.roll(0.55, 1)
            cg.setStrokeColor(UIColor(white: light, alpha: dice.roll(0.10, broad ? 0.30 : 0.75)).cgColor)
            cg.setLineWidth(wide)
            let bend = dice.roll(-10, 10), lean = dice.roll(-8, 8)
            for shift in [-512.0, 0] {
                cg.move(to: CGPoint(x: x, y: y + shift))
                cg.addQuadCurve(to: CGPoint(x: x + lean, y: y + long + shift), control: CGPoint(x: x + bend, y: y + long / 2 + shift))
                cg.strokePath()
            }
        }
    }

    private func alpineBrook(_ name: String, rough: Float, bright: Float = 0.7) -> RaceFinish {
        finish("alpine.\(name)", layered: true) { () -> any RealityKit.Material in
            if var material = Self.alpineGraph("Lake") as? ShaderGraphMaterial, let ripple = RaceTextures.load("ground_sand_norm.jpg", raw: true), let mirror = RaceTextures.load("alpine_mirror.jpg") {
                RaceSurfaces.set(&material, ["Ripple": .textureResource(ripple), "Mirror": .textureResource(mirror), "Deep": RaceSurfaces.color([0.010, 0.060, 0.064]),
                                             "Shoal": RaceSurfaces.color([0.050, 0.170, 0.150]), "Bed": RaceSurfaces.color([0.17, 0.155, 0.125]), "Bright": .float(bright), "Rough": .float(rough)])
                return material
            }
            return RaceSurfaces.solid(UIColor(red: 0.16, green: 0.33, blue: 0.36, alpha: 1), metallic: 0, roughness: 0.10)
        }
    }

    private func alpineStrand(_ path: [SIMD3<Float>], across: SIMD3<Float>, out: SIMD3<Float>, wide: (Float, Float), layer: Int, at spot: SIMD2<Double>, light: Float = 1) {
        let names = ["back", "body", "front"], power: [Float] = [0.62, 0.86, 1.08], pace: [Float] = [0.62, 0.86, 1.10]
        alpineMass(alpineFlowing(names[layer], power: power[layer], pace: pace[layer], color: [0.98, 0.97, 0.96]), at: spot) { mesh in
            let columns = 8, rows = path.count - 1, first = UInt32(mesh.positions.count)
            var run: Float = 0
            for row in 0...rows {
                if row > 0 { run += simd_distance(path[row], path[row - 1]) }
                let t = Float(row) / Float(rows), half = wide.0 + (wide.1 - wide.0) * t * t
                for column in 0...columns {
                    let u = Float(column) / Float(columns) - 0.5, wave = Float(RaceNoise.value(Double(u) * 5 + Double(layer) * 7, Double(run) / 3.2, seed: 77))
                    let place = path[row] + across * (u * half + wave * 0.16 * half) + out * ((0.25 - u * u) * 1.1 + wave * 0.22 + Float(layer) * 0.16)
                    let fade = min(1, (0.5 - abs(u)) * 7) * min(1, t * 9 + 0.25) * min(1, (1 - t) * 8 + 0.2) * light
                    mesh.vertex(place, out, [u * half / 3.4 + Float(layer) * 0.31, -run / 8], [0, fade])
                }
            }
            for row in 0..<UInt32(rows) {
                for column in 0..<UInt32(columns) {
                    let a = first + row * UInt32(columns + 1) + column, b = a + UInt32(columns + 1)
                    mesh.triangle(a, a + 1, b + 1)
                    mesh.triangle(a, b + 1, b)
                }
            }
        }
    }

    func alpineWaterfall(_ edge: SIMD2<Double>, _ side: SIMD2<Double>) {
        let out = flat(side), across = SIMD3<Float>(out.z, 0, -out.x)
        let high = Float(ground.height(at: edge - side * 4)), low = Float(ground.height(at: edge + side * 11.5)) + 1.35, tall = high - low, ledge = low + tall * 0.44
        func spot(_ along: Float, _ away: Float, _ level: Float) -> SIMD3<Float> {
            var place = flat(edge) + out * away + across * along
            place.y = level
            return place
        }
        let wet = alpineFlowing("wet", mark: Self.alpineGlow, power: 1, pace: 0, color: [0.030, 0.034, 0.036])
        alpineMass(wet, at: edge) { mesh in
            for (along, wide, from, to) in [(Float(-0.6), Float(5.6), low - 1.5, high + 0.6), (3.4, 3.4, low, high)] {
                for bay in 0..<4 {
                    let t = Float(bay) / 4, s = Float(bay + 1) / 4, first = UInt32(mesh.positions.count)
                    for (u, q) in [(Float(0), t), (1, t), (1, s), (0, s)] { mesh.vertex(spot(along + (u - 0.5) * 2 * wide, 4.75 - q * 2.8, from + (to - from) * q), out, [u, q], [0, 0.88]) }
                    mesh.triangle(first, first + 1, first + 2)
                    mesh.triangle(first, first + 2, first + 3)
                }
            }
        }
        func drop(_ along: Float, _ from: (Float, Float), _ to: (Float, Float)) -> [SIMD3<Float>] {
            (0...9).map { step in
                let t = Float(step) / 9
                return spot(along, from.0 + (to.0 - from.0) * (1 - (1 - t) * (1 - t)), from.1 + (to.1 - from.1) * (t * 0.3 + t * t * 0.7))
            }
        }
        for layer in 0..<3 {
            alpineStrand(drop(-1.1, (2.1, high + 0.30), (4.4, ledge)), across: across, out: out, wide: (2.2, 3.4), layer: layer, at: edge)
            alpineStrand(drop(-1.9, (4.9, ledge + 0.25), (7.0, low - 0.05)), across: across, out: out, wide: (3.0, 4.4), layer: layer, at: edge)
        }
        for layer in [0, 2] {
            alpineStrand(drop(2.2, (2.0, high - 0.4), (4.6, ledge - 1.2)), across: across, out: out, wide: (0.8, 1.5), layer: layer, at: edge, light: 0.9)
            alpineStrand(drop(1.7, (5.0, ledge + 0.1), (6.6, low)), across: across, out: out, wide: (1.6, 2.2), layer: layer, at: edge, light: 0.9)
            alpineStrand(drop(-5.2, (2.6, high - 2.2), (5.0, low + 0.4)), across: across, out: out, wide: (0.4, 0.9), layer: layer, at: edge, light: 0.7)
        }
        var dice = RaceDice(71)
        for (along, away, level, size) in [(Float(-3.7), Float(4.6), ledge, Float(2.2)), (0.7, 4.7, ledge - 0.3, 2.0), (3.2, 4.8, ledge - 0.9, 1.9), (-1.6, 4.2, ledge - 0.5, 2.6)] {
            let place = spot(along, away, 0)
            alpineBoulder(at: SIMD2(Double(place.x), Double(place.z)), size: [size, size * 0.8, size], seed: Int(level * 9) + Int(along * 3) + 40, sink: 0.5, base: level - 0.5)
        }
        let centre = edge + side * 11.5, level = low - 0.55
        alpineMass(alpineBrook("pool", rough: 0.55), at: edge) { mesh in
            let middle = mesh.vertex(flat(centre, height: level), [0, 1, 0], .zero, [0.1, 1]), rim = 26
            for (ring, shore) in [(Float(0.62), Float(0.35)), (1.12, 1)] {
                for step in 0...rim {
                    let angle = Float(step) / Float(rim) * 2 * .pi, wave = 1 + 0.13 * Float(RaceNoise.value(Double(cos(angle)) * 2, Double(sin(angle)) * 2, seed: 5))
                    mesh.vertex(flat(centre, height: level) + across * cos(angle) * 9.4 * ring * wave + out * sin(angle) * 6.6 * ring * wave, [0, 1, 0], .zero, [shore, 1])
                }
            }
            for step in 0..<UInt32(rim) {
                let a = middle + 1 + step, b = a + UInt32(rim) + 1
                for (p, q, s) in [(middle, a, a + 1), (a, b, b + 1), (a, b + 1, a + 1)] {
                    let n = simd_cross(mesh.positions[Int(q)] - mesh.positions[Int(p)], mesh.positions[Int(s)] - mesh.positions[Int(p)])
                    if n.y > 0 { mesh.triangle(p, q, s) } else { mesh.triangle(p, s, q) }
                }
            }
        }
        for step in 0..<34 {
            let angle = Double(step) / 34 * 2 * .pi + dice.roll(-0.08, 0.08), reach = dice.roll(0.94, 1.20)
            let place = centre + SIMD2(Double(across.x), Double(across.z)) * cos(angle) * 9.4 * reach + side * sin(angle) * 6.6 * reach, size = dice.float(0.5, sin(angle) < -0.2 ? 2.4 : 1.5)
            guard abs(cos(angle)) > 0.34 || sin(angle) < 0, lane.locate(place).distance > 11.5 else { continue }
            alpineBoulder(at: place, size: [size * dice.float(0.9, 1.5), size * dice.float(0.6, 0.9), size], seed: 700 + step, sink: 0.35, base: max(level - 0.1, Float(ground.height(at: place))))
            shade.soil(place, radius: 2.4, strength: 1, verge: true)
        }
        let foam = alpineFlowing("foam", mark: Self.alpineGlow, power: 0.92, pace: 0, color: [0.96, 0.98, 1.0])
        alpineMass(foam, at: edge) { mesh in
            for _ in 0..<16 {
                let size = dice.float(1.3, 3.2), place = spot(dice.float(-5, 3.2), 7.2 + dice.float(-0.8, 1.7), level + 0.05)
                mesh.quad(place - across * size / 2 - out * size * 0.35, place - across * size / 2 + out * size * 0.35, place + across * size / 2 + out * size * 0.35, place + across * size / 2 - out * size * 0.35, normal: [0, 1, 0])
            }
        }
        let spray = alpineFlowing("mist", mark: Self.alpineGlow, power: 0.95, pace: 0, color: [0.92, 0.93, 0.96])
        alpineMass(spray, at: edge) { mesh in
            for index in 0..<13 {
                let lifted = index % 4 == 3, size = dice.float(3.2, 7.0), place = spot(dice.float(-5.5, 3.5), lifted ? 6.4 : dice.float(7.6, 10.5), lifted ? ledge + 0.4 : low + dice.float(0.1, 2.4))
                let turn: Float = index.isMultiple(of: 2) ? 0.35 : -0.35, right = (across * cos(turn) + out * sin(turn)) * size, up = SIMD3<Float>(0, size * 0.36, 0), first = UInt32(mesh.positions.count)
                for (corner, uv) in [(place - right / 2 - up, SIMD2<Float>(0, 0)), (place + right / 2 - up, [1, 0]), (place + right / 2 + up, [1, 1]), (place - right / 2 + up, [0, 1])] { mesh.vertex(corner, [0, 1, 0], uv, [0, 0.34]) }
                mesh.triangle(first, first + 1, first + 2)
                mesh.triangle(first, first + 2, first + 3)
            }
        }
        alpineStream((0..<11).map { edge - side * (1.0 + Double($0) * 3) + SIMD2(4 * sin(Double($0) / 3), 0) }.reversed(), width: 3.0, seed: 4)
        let course = alpineDownhill(from: centre + side * 6.6, way: side)
        alpineStream(course, width: 3.4, seed: 6)
        if course.count > 12 { alpineBridge(over: course[9], along: simd_normalize(course[10] - course[8])) }
        featureCount += 1
        landmarks.insert("alpine.waterfall")
    }

    func alpineBridge(over spot: SIMD2<Double>, along way: SIMD2<Double>) {
        guard lane.locate(spot).distance > 16 else { return }
        let level = Float([-4.0, 4].map { ground.height(at: spot + SIMD2(way.y, -way.x) * $0) }.max() ?? 0), base = RaceFrame(origin: flat(spot, height: level), yaw: Float(atan2(way.y, -way.x)))
        alpineMass(alpineMasonryFinish(), at: spot) { mesh in
            let steps = 14
            func arch(_ t: Float) -> Float { 1.05 * sin(t * .pi) }
            for step in 0..<steps {
                let t = Float(step) / Float(steps), s = Float(step + 1) / Float(steps), za = (t - 0.5) * 10, zb = (s - 0.5) * 10
                for side: Float in [-1, 1] {
                    let x = side * 1.25, bottom = { (q: Float) -> Float in max(-1.4, 0.75 * sin(q * .pi) * 1.4 - 0.95) }
                    let a = base.point(x, bottom(t), za), b = base.point(x, bottom(s), zb), c = base.point(x, arch(s) + 0.75, zb), d = base.point(x, arch(t) + 0.75, za)
                    if side > 0 { mesh.quad(b, a, d, c, tile: RaceTile(low: [zb, 0], high: [za, 1.2])) } else { mesh.quad(a, b, c, d, tile: RaceTile(low: [za, 0], high: [zb, 1.2])) }
                    let i = side * 0.92, e = base.point(i, arch(t) + 0.75, za), f = base.point(i, arch(s) + 0.75, zb), g = base.point(i, arch(s), zb), h = base.point(i, arch(t), za)
                    if side > 0 {
                        mesh.quad(d, e, f, c, tile: RaceTile(low: [za, 0], high: [zb, 0.33]))
                        mesh.quad(e, h, g, f, tile: RaceTile(low: [za, 0], high: [zb, 0.75]))
                    } else {
                        mesh.quad(c, f, e, d, tile: RaceTile(low: [za, 0], high: [zb, 0.33]))
                        mesh.quad(f, g, h, e, tile: RaceTile(low: [za, 0], high: [zb, 0.75]))
                    }
                }
                mesh.quad(base.point(-0.92, arch(t), za), base.point(-0.92, arch(s), zb), base.point(0.92, arch(s), zb), base.point(0.92, arch(t), za), tile: RaceTile(low: [za, 0], high: [zb, 1.8]))
            }
        }
        shade.prism(spot, size: SIMD2(2.6, 9), yaw: Float(atan2(way.y, -way.x)), height: 1.6, strength: 0.7)
    }

    func alpineStream(_ path: [SIMD2<Double>], width: Float, lift: Float = 0.12, seed: Int = 1) {
        guard path.count > 2 else { return }
        let skin = alpineBrook("stream", rough: 0.9, bright: 0.62), foam = alpineFlowing("stream", power: 0.80, pace: 0.30)
        var travelled: Float = 0, dice = RaceDice(seed &* 19)
        func edge(_ index: Int, _ side: Float, _ grow: Float) -> SIMD3<Float> {
            let before = path[max(0, index - 1)], after = path[min(path.count - 1, index + 1)], way = simd_normalize(after - before)
            let half = width * grow * (0.8 + 0.38 * Float(RaceNoise.value(Double(index) / 2.3, Double(side) * 2, seed: seed)))
            let spot = path[index] + SIMD2(way.y, -way.x) * Double(side * half / 2)
            return flat(spot, height: Float(min(ground.height(at: path[index]), ground.height(at: spot) + 0.35)) + lift)
        }
        for index in 0..<(path.count - 1) {
            let a = edge(index, -1, 1), b = edge(index, 1, 1), c = edge(index + 1, 1, 1), d = edge(index + 1, -1, 1), long = simd_distance((a + b) / 2, (c + d) / 2)
            let n = simd_cross(b - a, d - a), up = simd_length_squared(n) > 1e-8 ? simd_normalize(n * (n.y < 0 ? -1 : 1)) : SIMD3<Float>(0, 1, 0), steep = min(1, max(0.20, (1 - up.y) * 16))
            alpineMass(skin, at: path[index]) { mesh in
                let first = mesh.vertex(a, [0, 1, 0], .zero, [1, 1])
                for (spot, shore) in [((a + b) / 2, Float(0.42)), (b, 1), (d, 1), ((c + d) / 2, 0.42), (c, 1)] { mesh.vertex(spot, [0, 1, 0], .zero, [shore, 1]) }
                for (p, q, r) in [(0, 1, 4), (0, 4, 3), (1, 2, 5), (1, 5, 4)] as [(UInt32, UInt32, UInt32)] {
                    let m = simd_cross(mesh.positions[Int(first + q)] - mesh.positions[Int(first + p)], mesh.positions[Int(first + r)] - mesh.positions[Int(first + p)])
                    if m.y > 0 { mesh.triangle(first + p, first + q, first + r) } else { mesh.triangle(first + p, first + r, first + q) }
                }
            }
            alpineMass(foam, at: path[index]) { mesh in
                let first = mesh.vertex(a + [0, 0.05, 0], up, [0, -travelled / 7], [0, 0])
                for (spot, u, run, fade) in [((a + b) / 2, Float(0.5), travelled, steep), (b, 1, travelled, 0), (d, 0, travelled + long, 0), ((c + d) / 2, 0.5, travelled + long, steep), (c, 1, travelled + long, 0)] {
                    mesh.vertex(spot + [0, 0.05, 0], up, [u * width / 3, -run / 7], [0, fade])
                }
                for (p, q, r) in [(0, 1, 4), (0, 4, 3), (1, 2, 5), (1, 5, 4)] as [(UInt32, UInt32, UInt32)] { mesh.triangle(first + p, first + q, first + r) }
            }
            travelled += long
            shade.soil(path[index], radius: Double(width) * 0.95, strength: 0.9, verge: true)
            for side: Float in [-1, 1] where dice.roll() < 0.8 {
                let rim = edge(index, side, dice.float(0.95, 1.5)), spot = SIMD2(Double(rim.x), Double(rim.z)), size = dice.float(0.35, 1.4)
                guard lane.locate(spot).distance > 11 else { continue }
                alpineBoulder(at: spot, size: [size * dice.float(0.9, 1.5), size * 0.75, size], seed: index * 7 + (side > 0 ? 3 : 0) + seed)
            }
        }
        featureCount += 1
    }

    func alpineDownhill(from start: SIMD2<Double>, way first: SIMD2<Double> = SIMD2(0, -1), step: Double = 3, limit: Int = 90) -> [SIMD2<Double>] {
        var path = [start], way = first
        for _ in 0..<limit {
            let spot = path[path.count - 1], here = AlpineLand.height(spot)
            if here < Double(AlpineLand.lakeLevel) - 0.1 { break }
            let slope = SIMD2(AlpineLand.height(spot + SIMD2(4, 0)) - AlpineLand.height(spot - SIMD2(4, 0)), AlpineLand.height(spot + SIMD2(0, 4)) - AlpineLand.height(spot - SIMD2(0, 4)))
            let toward = simd_normalize(SIMD2(-10.0, -70.0) - spot), hit = lane.locate(spot)
            let pull = simd_length(slope) > 1e-6 ? -simd_normalize(slope) * min(1, simd_length(slope) * 1.4) : .zero
            let shy = hit.distance < 24 ? simd_normalize(spot - lane.frame(at: hit.along).position) * (24 - hit.distance) / 12 : .zero
            way = simd_normalize(way * 0.70 + pull * 0.42 + toward * 0.30 + shy * 0.5)
            let next = spot + way * step
            guard lane.locate(next).distance > 12 else { break }
            path.append(next)
        }
        return path
    }
}
