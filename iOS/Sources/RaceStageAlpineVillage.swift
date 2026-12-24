import RealityKit
import UIKit
import simd

struct AlpineHouse {
    var wide: Float = 11
    var deep: Float = 12
    var floors = 1
    var shutter = 0
    var balcony = true
    var barn = false
}

extension RaceStage {
    func alpineTimberFinish() -> RaceFinish {
        finish("alpine.timber") { RaceSurfaces.textured("alpine_timber_diff.jpg", relief: "alpine_timber_norm.jpg", tint: UIColor(red: 1, green: 0.95, blue: 0.90, alpha: 1), scale: 0.4167, roughness: 0.82) }
    }

    func alpineShingleFinish() -> RaceFinish {
        finish("alpine.shingle") { RaceSurfaces.textured("alpine_shingle_diff.jpg", relief: "alpine_shingle_norm.jpg", scale: 0.3333, roughness: 0.85) }
    }

    func alpinePlasterFinish() -> RaceFinish {
        finish("alpine.plaster") { RaceSurfaces.textured("ground_concrete_diff.jpg", relief: "ground_concrete_norm.jpg", tint: RaceSurfaces.ui([3.3, 3.45, 3.55]), scale: 0.22, roughness: 0.92) }
    }

    func alpineHouse(at spot: SIMD2<Double>, yaw: Float, _ kind: AlpineHouse, seed: Int, sink: Float = 0) {
        var dice = RaceDice(seed &* 77 &+ 3)
        let hollow = [SIMD2<Float>(-1, -1), [1, -1], [1, 1], [-1, 1]].map { corner -> Double in
            let x = Double(corner.x * kind.wide / 2), z = Double(corner.y * kind.deep / 2)
            return ground.height(at: spot + SIMD2(Double(cos(yaw)) * x + Double(sin(yaw)) * z, -Double(sin(yaw)) * x + Double(cos(yaw)) * z))
        }
        let floor = Float(hollow.max() ?? 0) - sink, drop = floor - Float(hollow.min() ?? 0)
        let base = RaceFrame(origin: flat(spot, height: floor), yaw: yaw), w = kind.wide, d = kind.deep
        let stone = alpineMasonryFinish(), wood = alpineTimberFinish(), roof = alpineShingleFinish(), plaster = alpinePlasterFinish()
        let plinth: Float = 0.55, ground_: Float = kind.barn ? 0.3 : 2.75, upper = Float(kind.floors) * 2.65 + (kind.barn ? 0.6 : 0.35)
        let eave = plinth + ground_ + upper, pitch: Float = kind.barn ? 0.52 : 0.44, peak = eave + w / 2 * pitch, over: Float = kind.barn ? 0.9 : 1.55, front: Float = kind.barn ? 1.1 : 1.9
        alpineMass(stone, at: spot) { $0.box(base.moved(0, (plinth - drop - 0.7) / 2, 0), size: [w + 0.16, plinth + drop + 0.7, d + 0.16]) }
        if !kind.barn { alpineMass(plaster, at: spot) { $0.box(base.moved(0, plinth + ground_ / 2, 0), size: [w, ground_, d]) } }
        alpineMass(wood, at: spot) { mesh in
            let low = kind.barn ? plinth : plinth + ground_
            mesh.box(base.moved(0, (low + eave) / 2, 0), size: [w + 0.08, eave - low, d + 0.08])
            for turn: Float in [0, .pi] {
                let face = base.turned(turn), z = d / 2 + 0.04
                let a = face.point(-w / 2, eave, z), b = face.point(w / 2, eave, z), c = face.point(0, peak, z)
                let first = mesh.vertex(a, face.forward, [0, eave])
                mesh.vertex(b, face.forward, [w, eave])
                mesh.vertex(c, face.forward, [w / 2, peak])
                mesh.triangle(first, first + 1, first + 2)
            }
            for x in [-w / 2, w / 2] { for z in [-d / 2, d / 2] { mesh.box(base.moved(x, (low + eave) / 2, z), size: [0.32, eave - low, 0.32]) } }
            mesh.box(base.moved(0, low + 0.02, 0), size: [w + 0.34, 0.26, d + 0.34])
        }
        let run = w / 2 + over, slope = (run * run + run * pitch * run * pitch).squareRoot(), long = d + front * 2 - 0.6, back = -d / 2 - front + 0.6 + long / 2
        for side: Float in [-1, 1] {
            let ridge = base.point(0, peak + 0.20, back), edge = base.point(side * run, peak + 0.20 - run * pitch, back), half = base.forward * long / 2
            let normal = simd_normalize(base.up + base.right * side * pitch), thick = normal * 0.20
            alpineMass(roof, at: spot) { mesh in
                let tile = RaceTile(low: [0, 0], high: [long, slope])
                if side > 0 { mesh.quad(edge + half, edge - half, ridge - half, ridge + half, tile: tile) } else { mesh.quad(edge - half, edge + half, ridge + half, ridge - half, tile: tile) }
            }
            alpineMass(wood, at: spot) { mesh in
                let e = edge - thick, r = ridge - thick
                if side > 0 {
                    mesh.quad(e - half, e + half, r + half, r - half, tile: RaceTile(low: .zero, high: [long, slope]))
                    mesh.quad(edge + half, e + half, e - half, edge - half, tile: RaceTile(low: .zero, high: [0.2, long]))
                } else {
                    mesh.quad(e + half, e - half, r - half, r + half, tile: RaceTile(low: .zero, high: [long, slope]))
                    mesh.quad(edge - half, e - half, e + half, edge + half, tile: RaceTile(low: .zero, high: [0.2, long]))
                }
                for end: Float in [-1, 1] {
                    let shift = half * end, out = base.forward * end * 0.05
                    let p = edge + shift + out + base.up * 0.06, q = ridge + shift + out + base.up * 0.06, deep = base.up * -0.34
                    if side * end > 0 { mesh.quad(p + deep, q + deep, q, p, tile: RaceTile(low: .zero, high: [slope, 0.34])) } else { mesh.quad(q + deep, p + deep, p, q, tile: RaceTile(low: .zero, high: [slope, 0.34])) }
                }
            }
            alpineMass(wood, at: spot) { mesh in
                for share: Float in [0.0, 0.45, 0.88] {
                    let x = side * run * share
                    mesh.box(base.moved(x, peak - abs(x) * pitch - 0.12, d / 2 + front / 2 - 0.4), size: [0.20, 0.24, front - 0.2], base: true)
                    mesh.box(base.moved(x, peak - abs(x) * pitch - 0.12, -d / 2 - 0.5), size: [0.20, 0.24, 1.0], base: true)
                }
            }
        }
        alpinePaint(.stone, at: spot, reach: .distant) { $0.box(base.moved(0, peak + 0.26, back), size: [0.34, 0.12, long + 0.06]) }
        shade.prism(spot, size: SIMD2(Double(w + over * 1.4), Double(d + front)), yaw: yaw, height: Double((eave + peak) / 2 + 0.3), strength: 0.9)
        shade.contact(spot, radius: Double(max(w, d)) * 0.86, strength: 0.4)
        featureCount += 1
        guard !kind.barn else {
            alpineMass(darkFinish(), at: spot) { $0.box(base.moved(0, plinth + 1.15, d / 2 + 0.06), size: [2.2, 2.3, 0.08]) }
            alpineMass(wood, at: spot) { mesh in
                for x: Float in [-1.2, 1.2] { mesh.box(base.moved(x, plinth + 1.15, d / 2 + 0.1), size: [0.2, 2.5, 0.14]) }
                for row in 0..<6 { for x in [-w / 2, w / 2] { mesh.box(base.moved(x, plinth + 0.35 + Float(row) * 0.5, d / 2 + 0.16), size: [0.24, 0.24, 0.30]) } }
            }
            return
        }
        for level in 0...kind.floors {
            let y = plinth + (level == 0 ? 1.45 : ground_ + Float(level - 1) * 2.65 + 1.55), columns = level == 0 ? 3 : 4
            for column in 0..<columns {
                let x = (Float(column) - Float(columns - 1) / 2) * (w - 1.8) / Float(columns)
                if level == 0, column == 1 { continue }
                alpineWindow(on: base.moved(x, y, d / 2 + 0.05), seed: dice.pick(900), shutter: kind.shutter, spot: spot, box: level == 0)
            }
            for column in 0..<3 { alpineWindow(on: base.turned(.pi).moved((Float(column) - 1) * (w - 2.6) / 2.4, y, d / 2 + 0.05), seed: dice.pick(900), shutter: kind.shutter, spot: spot, box: level == 1) }
            for turn: Float in [.pi / 2, -.pi / 2] {
                for column in 0..<3 { alpineWindow(on: base.turned(turn).moved((Float(column) - 1) * (d - 3) / 3, y, w / 2 + 0.05), seed: dice.pick(900), shutter: kind.shutter, spot: spot, box: false) }
            }
        }
        for turn: Float in [0, .pi] { alpineWindow(on: base.turned(turn).moved(0, eave + (peak - eave) * 0.42, d / 2 + 0.06), seed: 4, shutter: kind.shutter, spot: spot, box: false) }
        alpineMass(wood, at: spot) { mesh in
            mesh.box(base.moved(0, plinth + 1.1, d / 2 + 0.05), size: [1.15, 2.2, 0.10])
            guard kind.balcony else { return }
            for level in 1...kind.floors {
                let y = plinth + ground_ + Float(level - 1) * 2.65 + 0.05, z = d / 2 + 0.66
                mesh.box(base.moved(0, y, z), size: [w + 0.7, 0.16, 1.35], base: true)
                mesh.box(base.moved(0, y + 1.0, z + 0.62), size: [w + 0.8, 0.10, 0.14], base: true)
                mesh.box(base.moved(0, y + 0.22, z + 0.62), size: [w + 0.8, 0.10, 0.08], base: true)
                for x in [-w / 2 - 0.3, -w / 4, 0, w / 4, w / 2 + 0.3] { mesh.box(base.moved(x, y + 0.5, z + 0.62), size: [0.13, 1.0, 0.13]) }
                for x in [-w / 2 - 0.1, w / 2 + 0.1] { mesh.box(base.moved(x, y - 0.35, z), size: [0.18, 0.55, 1.1]) }
            }
        }
        if kind.balcony {
            draw(wood, at: spot, reach: .close) { mesh in
                for level in 1...kind.floors {
                    let y = plinth + ground_ + Float(level - 1) * 2.65 + 0.05, count = Int((w + 0.6) / 0.21)
                    for slat in 0..<count { mesh.box(base.moved(-w / 2 - 0.25 + Float(slat) * 0.21, y + 0.6, d / 2 + 1.28), size: [0.135, 0.72, 0.03]) }
                }
            }
            alpineMass(alpineGrass(), at: spot) { mesh in
                for level in 1...kind.floors {
                    let y = plinth + ground_ + Float(level - 1) * 2.65 + 0.82, count = Int(w / 1.15)
                    for index in 0..<count {
                        let x = -w / 2 + 0.55 + Float(index) * (w - 1.1) / Float(max(1, count - 1))
                        mesh.card(base.point(x, y, d / 2 + 1.42), right: base.right * 1.25, height: 0.62, tile: index.isMultiple(of: 2) ? AlpinePlant.rose.tile : AlpinePlant.rose.tile.mirrored, sway: 0.2, depth: 0.5, normal: simd_normalize(base.forward + base.up))
                    }
                }
            }
        }
        alpineMass(stone, at: spot) { mesh in
            let x = w * dice.float(0.16, 0.26) * (dice.roll() < 0.5 ? -1 : 1), z = -d * 0.18
            mesh.box(base.moved(x, peak + 0.1, z), size: [0.85, 2.0, 0.85])
            mesh.box(base.moved(0, plinth / 2 - 0.12, d / 2 + 0.7), size: [2.0, plinth * 0.6, 1.2])
        }
        if dice.roll() < 0.7 {
            let side: Float = dice.roll() < 0.5 ? -1 : 1
            alpineWoodpile(on: base.turned(side * .pi / 2).moved(0, 0.05, w / 2 + 0.35), length: d * 0.42, rows: 7, spot: spot, seed: seed)
        }
    }

    func alpineGlassFinish() -> RaceFinish {
        finish("alpine.window") {
            var material = RaceSurfaces.printed(Self.alpinePanes, roughness: 0.12)
            material.metallic = .init(floatLiteral: 0.25)
            if let lamps = Self.alpineLamps { material.emissiveColor = .init(texture: .init(lamps, sampler: RaceSurfaces.tiling)) }
            material.emissiveIntensity = 0.75
            return material
        }
    }

    static let alpinePanes: TextureResource? = RaceTextures.draw("alpine.panes", width: 1_024, height: 320) { cg, bounds in alpineRooms(cg, bounds, lamps: false) }
    static let alpineLamps: TextureResource? = RaceTextures.draw("alpine.lamps", width: 1_024, height: 320) { cg, bounds in alpineRooms(cg, bounds, lamps: true) }

    private static func alpineRooms(_ cg: CGContext, _ bounds: CGRect, lamps: Bool) {
        UIColor.black.setFill()
        cg.fill(bounds)
        for room in 0..<4 {
            let box = CGRect(x: room * 256, y: 0, width: 256, height: 320), warm = room == 3
            guard !lamps || warm else { continue }
            cg.saveGState()
            cg.clip(to: box)
            let colors = warm ? [UIColor(red: 0.78, green: 0.42, blue: 0.13, alpha: 1), UIColor(red: 0.42, green: 0.17, blue: 0.04, alpha: 1)] : [UIColor(red: 0.26, green: 0.34, blue: 0.43, alpha: 1), UIColor(red: 0.05, green: 0.07, blue: 0.09, alpha: 1)]
            if let ramp = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: [0, 1]) {
                if warm { cg.drawRadialGradient(ramp, startCenter: CGPoint(x: box.midX + 20, y: 110), startRadius: 6, endCenter: CGPoint(x: box.midX, y: 150), endRadius: 210, options: .drawsAfterEndLocation) }
                else { cg.drawLinearGradient(ramp, start: CGPoint(x: box.minX, y: 0), end: CGPoint(x: box.minX + 60, y: 260), options: .drawsAfterEndLocation) }
            }
            if warm {
                UIColor(red: 0.20, green: 0.08, blue: 0.02, alpha: 0.9).setFill()
                cg.fill(CGRect(x: box.minX, y: 236, width: 256, height: 84))
            }
            if room != 1 {
                let cloth = warm ? UIColor(red: 0.62, green: 0.30, blue: 0.12, alpha: 1) : UIColor(red: 0.62, green: 0.60, blue: 0.56, alpha: 1)
                for side: CGFloat in [0, 1] {
                    for fold in 0..<5 {
                        let x = CGFloat(fold) * 15, drop = 300 - CGFloat(fold * fold) * (room == 2 ? 14 : 5)
                        cloth.withAlphaComponent(fold.isMultiple(of: 2) ? 0.92 : 0.66).setFill()
                        cg.fill(CGRect(x: side == 0 ? box.minX + x : box.maxX - x - 15, y: 0, width: 15, height: drop))
                    }
                }
                cloth.withAlphaComponent(0.8).setFill()
                cg.fill(CGRect(x: box.minX, y: 0, width: 256, height: 34))
            }
            cg.restoreGState()
        }
    }

    func alpineWindow(on frame: RaceFrame, seed: Int, shutter: Int, spot: SIMD2<Double>, box: Bool, wide: Float = 0.95, tall: Float = 1.2) {
        let kind = seed % 13 == 0 ? 3 : seed % 3, tile = RaceTile(column: kind, row: 0, columns: 4, rows: 1, inset: 0.004)
        alpineMass(alpineGlassFinish(), at: spot) { $0.panel(frame.moved(0, 0, 0.012), width: wide, height: tall, tile: seed.isMultiple(of: 2) ? tile : tile.mirrored) }
        alpinePaint(.white, at: spot, reach: .distant) { mesh in
            for x in [-wide / 2, wide / 2] { mesh.box(frame.moved(x, 0, 0.03), size: [0.09, tall + 0.12, 0.09]) }
            for y in [-tall / 2, tall / 2] { mesh.box(frame.moved(0, y, 0.03), size: [wide + 0.1, 0.09, 0.09]) }
            mesh.box(frame.moved(0, 0, 0.025), size: [0.05, tall, 0.05])
            mesh.box(frame.moved(0, tall * 0.16, 0.025), size: [wide, 0.045, 0.05])
        }
        let leaf: AlpineTone = [.green, .red, .brown, .blue][shutter % 4]
        alpinePaint(leaf, at: spot, reach: .distant) { mesh in
            for side: Float in [-1, 1] { mesh.box(frame.moved(side * (wide / 2 + 0.33), 0, 0.03), size: [0.52, tall + 0.08, 0.06]) }
        }
        alpinePaint(leaf, at: spot, reach: .close) { mesh in
            for side: Float in [-1, 1] { for y in [-tall * 0.25, tall * 0.25] { mesh.box(frame.moved(side * (wide / 2 + 0.33), y, 0.065), size: [0.36, tall * 0.34, 0.02]) } }
        }
        guard box else { return }
        alpineMass(alpineTimberFinish(), at: spot) { $0.box(frame.moved(0, -tall / 2 - 0.16, 0.20), size: [wide + 0.2, 0.22, 0.28], base: true) }
        alpineMass(alpineGrass(), at: spot) { $0.card(frame.point(0, -tall / 2 - 0.12, 0.24), right: frame.right * (wide + 0.35), height: 0.52, tile: AlpinePlant.rose.tile, sway: 0.2, depth: 0.55, normal: simd_normalize(frame.forward + frame.up)) }
    }

    func alpineWoodpile(on frame: RaceFrame, length: Float, rows: Int, spot: SIMD2<Double>, seed: Int) {
        var dice = RaceDice(seed &+ 9)
        alpinePaint(.log, at: spot, reach: .close) { mesh in
            mesh.box(frame.moved(0, Float(rows) * 0.105, -0.06), size: [length, Float(rows) * 0.2, 0.52])
            mesh.box(frame.moved(0, Float(rows) * 0.21 + 0.06, 0), size: [length + 0.4, 0.06, 0.85])
        }
        alpinePaint(.cut, at: spot, reach: .close) { mesh in
            for row in 0..<rows {
                for index in 0..<Int(length / 0.22) {
                    let x = -length / 2 + 0.12 + Float(index) * 0.22 + (row.isMultiple(of: 2) ? 0 : 0.09), r = dice.float(0.075, 0.105)
                    let middle = frame.moved(min(length / 2 - 0.1, x), 0.11 + Float(row) * 0.205, 0.21 + dice.float(-0.02, 0.03))
                    let first = mesh.vertex(middle.origin, frame.forward, [0, 0])
                    for side in 0...6 {
                        let angle = Float(side) / 6 * 2 * .pi
                        mesh.vertex(middle.point(cos(angle) * r, sin(angle) * r, 0), frame.forward, [1, 1])
                        if side > 0 { mesh.triangle(first, first + UInt32(side), first + UInt32(side) + 1) }
                    }
                }
            }
        }
    }

    func alpineChurch(at spot: SIMD2<Double>, yaw: Float) {
        let floor = Float(ground.height(at: spot)), base = RaceFrame(origin: flat(spot, height: floor), yaw: yaw)
        let plaster = alpinePlasterFinish(), stone = alpineMasonryFinish(), roof = alpineShingleFinish()
        let glass = finish("alpine.window.plain") { RaceSurfaces.solid(UIColor(red: 0.10, green: 0.14, blue: 0.19, alpha: 1), metallic: 0.55, roughness: 0.10) }
        let w: Float = 8.4, d: Float = 15, h: Float = 6.2, peak = h + 5.2, tower = base.moved(0, 0, d / 2 + 1.7), t: Float = 4.6, top: Float = 16.5
        alpineMass(stone, at: spot) { mesh in
            mesh.box(base.moved(0, -0.6, 0), size: [w + 0.3, 2.6, d + 0.3])
            mesh.box(tower.moved(0, -0.6, 0), size: [t + 0.3, 3.0, t + 0.3])
            for z: Float in [-5, -1.7, 1.7, 5] { for x: Float in [-1, 1] { mesh.box(base.moved(x * (w / 2 + 0.25), 1.8, z), size: [0.7, 4.4, 0.7]) } }
        }
        alpineMass(plaster, at: spot) { mesh in
            mesh.box(base.moved(0, h / 2, 0), size: [w, h, d])
            mesh.box(tower.moved(0, top / 2, 0), size: [t, top, t])
            for turn: Float in [0, .pi] {
                let face = base.turned(turn), first = mesh.vertex(face.point(-w / 2, h, d / 2), face.forward, [0, h])
                mesh.vertex(face.point(w / 2, h, d / 2), face.forward, [w, h])
                mesh.vertex(face.point(0, peak, d / 2), face.forward, [w / 2, peak])
                mesh.triangle(first, first + 1, first + 2)
            }
        }
        let run = w / 2 + 0.5, slant = (peak - h) / (w / 2)
        for side: Float in [-1, 1] {
            let ridge = base.point(0, peak + 0.12, 0), edge = base.point(side * run, peak + 0.12 - run * slant, 0), half = base.forward * (d / 2 + 0.35)
            alpineMass(roof, at: spot) { mesh in
                let tile = RaceTile(low: .zero, high: [d + 0.7, 7])
                if side > 0 { mesh.quad(edge + half, edge - half, ridge - half, ridge + half, tile: tile) } else { mesh.quad(edge - half, edge + half, ridge + half, ridge - half, tile: tile) }
            }
        }
        alpinePaint(.copper, at: spot, reach: .distant) { mesh in
            let eave = tower.moved(0, top, 0), r = t / 2 + 0.45
            let ring: [(Float, Float)] = [(r, 0), (r * 0.62, 2.0), (r * 0.40, 5.2), (0.05, 11.6)]
            for index in 0..<(ring.count - 1) {
                for side in 0..<4 {
                    let face = eave.turned(Float(side) * .pi / 2), (a, y) = ring[index], (b, z) = ring[index + 1]
                    mesh.quad(face.point(-a, y, a), face.point(a, y, a), face.point(b, z, b), face.point(-b, z, b))
                }
            }
            mesh.box(eave.moved(0, 12.3, 0), size: [0.09, 1.7, 0.09])
            mesh.box(eave.moved(0, 12.6, 0), size: [0.75, 0.09, 0.09], base: true)
        }
        alpinePaint(.white, at: spot, reach: .distant) { mesh in
            mesh.box(tower.moved(0, top - 0.08, 0), size: [t + 0.5, 0.35, t + 0.5], base: true)
            mesh.box(tower.moved(0, 10.2, 0), size: [t + 0.24, 0.22, t + 0.24], base: true)
        }
        alpineMass(glass, at: spot) { mesh in
            for side in 0..<4 {
                let face = tower.turned(Float(side) * .pi / 2)
                for x: Float in [-0.62, 0.62] { mesh.panel(face.moved(x, 13.4, t / 2 + 0.02), width: 0.8, height: 2.2) }
            }
            for side: Float in [-1, 1] { for z: Float in [-5, -1.7, 1.7, 5] { mesh.panel(base.turned(side * .pi / 2).moved(z * side * -1 + 1.65, 3.7, w / 2 + 0.02), width: 1.0, height: 2.6) } }
            mesh.panel(tower.moved(0, 1.4, t / 2 + 0.03), width: 1.5, height: 2.8)
        }
        let clock = finish("alpine.sign") { RaceSurfaces.printed(Self.alpineSigns, glow: 0.05) }
        alpineMass(clock, at: spot) { mesh in
            for side in 0..<4 { mesh.panel(tower.turned(Float(side) * .pi / 2).moved(0, 11.35, t / 2 + 0.04), width: 1.7, height: 1.7, tile: AlpineSign.clock.tile) }
        }
        shade.prism(spot, size: SIMD2(Double(w + 1), Double(d + 1)), yaw: yaw, height: 9)
        shade.prism(SIMD2(Double(tower.origin.x), Double(tower.origin.z)), size: SIMD2(4.8, 4.8), yaw: yaw, height: 22)
        featureCount += 1
        landmarks.insert("alpine.church")
    }
}

extension RaceStage {
    func alpinePaddock() {
        let side = -ground.outsideSign, wood = alpineTimberFinish(), roof = alpineShingleFinish(), stone = alpineMasonryFinish(), dark = darkFinish(), bright = finish("alpine.paddock.lamp") { RaceSurfaces.light(UIColor(red: 1, green: 0.86, blue: 0.64, alpha: 1), intensity: 2) }
        for bay in 0..<7 {
            let along = -30 + Double(bay) * 12.4, frame = lane.frame(at: along), spot = frame.plan(side * 21)
            guard lane.locate(spot).distance > 19, lane.locate(frame.plan(side * 30)).distance > 14 else { continue }
            let base = RaceFrame(origin: flat(spot, height: Float(frame.height) - 0.12), yaw: facing(from: spot, toward: frame.position)), peak: Float = 10.3, eave: Float = 7.62, front: Float = 3.3, back: Float = -8.6, long = front - back
            alpineMass(roof, at: spot) { mesh in
                for s: Float in [-1, 1] {
                    let a = base.point(s * 6.2, eave, front), b = base.point(s * 6.2, eave, back), c = base.point(0, peak, back), d = base.point(0, peak, front), tile = RaceTile(low: .zero, high: [long, 6.8])
                    if s > 0 { mesh.quad(a, b, c, d, tile: tile) } else { mesh.quad(b, a, d, c, tile: tile) }
                }
            }
            alpineMass(wood, at: spot) { mesh in
                for turn: Float in [0, .pi] {
                    let face = base.turned(turn), z = turn == 0 ? Float(2.62) : 8.2
                    let first = mesh.vertex(face.point(-6.2, eave - 0.04, z), face.forward, [0, 0])
                    mesh.vertex(face.point(6.2, eave - 0.04, z), face.forward, [12.4, 0])
                    mesh.vertex(face.point(0, peak - 0.02, z), face.forward, [6.2, 2.7])
                    mesh.triangle(first, first + 1, first + 2)
                }
                for s: Float in [-1, 1] {
                    let low = base.point(s * 6.2, eave + 0.07, front + 0.05), high = base.point(0, peak + 0.07, front + 0.05), deep = base.up * -0.34
                    if s > 0 { mesh.quad(low + deep, high + deep, high, low, tile: RaceTile(low: .zero, high: [6.8, 0.34])) } else { mesh.quad(high + deep, low + deep, low, high, tile: RaceTile(low: .zero, high: [6.8, 0.34])) }
                    for z: Float in [2.95, 2.7] { mesh.box(base.moved(s * 5.6, eave + 0.02, z), size: [0.2, 0.24, 0.8], base: true) }
                }
                mesh.box(base.moved(0, 7.35, 2.53), size: [12.42, 0.62, 0.05], base: true)
                mesh.box(base.moved(0, 3.85, 1.74), size: [12.42, 0.66, 0.12], base: true)
                for x: Float in [-2.55, 2.95] { mesh.box(base.moved(x, 1.75, 0.6), size: [0.30, 3.6, 0.30]) }
                mesh.box(base.moved(-6.0, 1.75, 0.9), size: [0.62, 3.7, 0.92])
                for x: Float in [-6.1, -2.05, 2.05, 6.1] { mesh.box(base.moved(x, 5.65, 1.25), size: [0.24, 3.3, 0.24]) }
                mesh.box(base.moved(-4.32, 2.35, 0.42), size: [3.4, 2.4, 0.16])
                mesh.box(base.moved(4.52, 2.35, 0.42), size: [3.1, 2.4, 0.16])
                mesh.box(base.moved(0.2, 3.35, 0.42), size: [5.4, 0.5, 0.16], base: true)
                mesh.box(base.moved(0, 4.98, 1.66), size: [12.4, 0.10, 0.16], base: true)
                mesh.box(base.moved(0, 4.26, 1.66), size: [12.4, 0.10, 0.10], base: true)
                for slat in 0..<41 { mesh.box(base.moved(-6.1 + Float(slat) * 0.305, 4.62, 1.67), size: [0.17, 0.62, 0.03]) }
                if bay == 0 || bay == 6 {
                    mesh.box(base.moved(bay == 0 ? 6.28 : -6.28, 1.9, -3), size: [0.12, 4.4, 9.4])
                    mesh.box(base.moved(bay == 0 ? 6.28 : -6.28, 5.7, -3), size: [0.12, 3.9, 9.4])
                }
                mesh.box(base.moved(0, 5.6, -8.0), size: [12.5, 3.8, 0.12])
                mesh.box(base.moved(0, 1.9, -7.42), size: [12.5, 4.5, 0.1])
            }
            if bay == 0 {
                let end = base.turned(.pi / 2)
                for (z, y) in [(Float(-1), Float(2.2)), (-1, 5.5), (2, 5.5), (5, 5.5), (5, 2.2)] { alpineWindow(on: end.moved(z, y, 6.36), seed: Int(z * 3 + y), shutter: 0, spot: spot, box: true, wide: 1.15, tall: 1.25) }
                banner(.stripDark, on: end.moved(2, 3.9, 6.40), width: 8.6, height: 0.72)
                alpineMass(stone, at: spot) { $0.box(end.moved(3, 0.5, 6.32), size: [9.6, 1.4, 0.24]) }
                alpineMass(wood, at: spot) { mesh in for z: Float in [-1.6, 0.6, 5.0, 7.4] { mesh.box(end.moved(z, 4.1, 6.38), size: [0.24, 7.2, 0.14]) } }
            }
            alpineMass(stone, at: spot) { mesh in
                mesh.box(base.moved(-4.32, 0.5, 0.44), size: [3.42, 1.3, 0.28])
                mesh.box(base.moved(4.52, 0.5, 0.44), size: [3.12, 1.3, 0.28])
            }
            for x: Float in [-4.3, 4.5] { alpineWindow(on: base.moved(x, 2.3, 0.52), seed: bay * 5 + Int(x), shutter: 0, spot: spot, box: true, wide: 1.15, tall: 1.15) }
            alpineMass(alpineGrass(), at: spot) { mesh in
                for index in 0..<9 { mesh.card(base.point(-5.6 + Float(index) * 1.4, 4.80, 1.80), right: base.right * 1.45, height: 0.66, tile: index.isMultiple(of: 2) ? AlpinePlant.rose.tile : AlpinePlant.rose.tile.mirrored, sway: 0.2, depth: 0.5, normal: simd_normalize(base.forward + base.up)) }
            }
            var dice = RaceDice(bay &* 7 &+ 3)
            draw(bright, at: spot, reach: .standard) { $0.box(base.moved(0.2, 3.02, -0.1), size: [3.6, 0.05, 0.14], base: true) }
            alpinePaint([.red, .blue, .orange, .steel][bay % 4], at: spot, reach: .standard) { mesh in
                mesh.box(base.moved(-1.5, 0.55, 0.25), size: [0.85, 0.9, 0.5], bevel: 0.03)
                mesh.box(base.moved(1.9, 1.05, -0.30), size: [1.1, 1.9, 0.12], bevel: 0.02)
            }
            draw(dark, at: spot, reach: .standard) { mesh in
                for row in 0..<4 { mesh.lathe(base.moved(2.35, 0.03 + Float(row) * 0.27, 0.55), profile: [[0.18, 0], [0.34, 0.02], [0.36, 0.13], [0.34, 0.25], [0.18, 0.26]], sides: 12) }
                for drawer in 0..<4 { mesh.box(base.moved(-1.5, 0.30 + Float(drawer) * 0.2, 0.51), size: [0.75, 0.02, 0.02]) }
            }
            if dice.roll() < 0.85 { crowd(on: base.moved(0.2, 0.02, 1.0), width: 3.0, rows: 1, rise: 0, depth: 0.4, density: 0.7, seed: 310 + bay, reach: .standard) }
        }
        featureCount += 1
    }
}
