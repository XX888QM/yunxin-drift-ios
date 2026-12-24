import RealityKit
import UIKit
import simd

extension RaceDockyard {
    func crate(_ frame: RaceFrame, livery: Int, long: Bool, faces: Set<Int> = [0, 1, 2, 3, 4], blank: Bool = false) {
        let half = SIMD3<Float>(1.219, 2.591, long ? 6.096 : 3.029)
        let row = Float(livery % 8), v1 = 1 - (row * 256 + 1.5) / 2_048, v0 = 1 - ((row + 1) * 256 - 1.5) / 2_048
        let side = long ? RaceTile(low: [1 / 2_048, v0], high: [1_199 / 2_048, v1]) : RaceTile(low: [1_441 / 2_048, v0], high: [2_047 / 2_048, v1])
        let door = RaceTile(low: [1_201 / 2_048, v0], high: [1_439 / 2_048, v1])
        let lid = RaceTile(low: [900 / 2_048, v0 + 0.02], high: [1_100 / 2_048, v0 + 0.055])
        let x = half.x, h = half.y, z = half.z
        sheet(livery % 16 < 8 ? .boxes : .freight, at: frame.origin) { mesh in
            if blank, long {
                let bare = RaceTile(low: [686 / 2_048, v0], high: [877.8 / 2_048, v1]), panels = 6
                for turn in [Float(0), .pi] {
                    let place = frame.turned(turn)
                    for panel in 0..<panels {
                        let a = z - 2 * z * Float(panel) / Float(panels), b = z - 2 * z * Float(panel + 1) / Float(panels)
                        mesh.quad(place.point(x, 0, a), place.point(x, 0, b), place.point(x, h, b), place.point(x, h, a), tile: bare)
                    }
                }
                mesh.quad(frame.point(-x, 0, z), frame.point(x, 0, z), frame.point(x, h, z), frame.point(-x, h, z), tile: door)
                mesh.quad(frame.point(x, 0, -z), frame.point(-x, 0, -z), frame.point(-x, h, -z), frame.point(x, h, -z), tile: door)
                return
            }
            for flank in [0, 1] where faces.contains(flank) {
                let place = frame.turned(flank == 0 ? 0 : .pi), panels = long ? 4 : 2
                for panel in 0..<panels {
                    let from = Float(panel) / Float(panels), to = Float(panel + 1) / Float(panels), a = z - 2 * z * from, b = z - 2 * z * to, wide = side.high.x - side.low.x
                    mesh.quad(place.point(x, 0, a), place.point(x, 0, b), place.point(x, h, b), place.point(x, h, a),
                              tile: RaceTile(low: [side.low.x + wide * from, side.low.y], high: [side.low.x + wide * to, side.high.y]))
                }
            }
            if faces.contains(2) { mesh.quad(frame.point(-x, 0, z), frame.point(x, 0, z), frame.point(x, h, z), frame.point(-x, h, z), tile: door) }
            if faces.contains(3) { mesh.quad(frame.point(x, 0, -z), frame.point(-x, 0, -z), frame.point(-x, h, -z), frame.point(x, h, -z), tile: door) }
            if faces.contains(4) { mesh.quad(frame.point(-x, h, z), frame.point(x, h, z), frame.point(x, h, -z), frame.point(-x, h, -z), tile: lid) }
        }
    }

    private func pick(_ dice: inout RaceDice, _ near: [Int]) -> Int {
        for _ in 0..<8 {
            let livery = dice.roll() < 0.06 ? 0 : 1 + dice.pick(15)
            if !near.contains(livery) { return livery }
        }
        return near.contains(6) ? 13 : 6
    }

    func stack(_ frame: RaceFrame, rows: Int, bays: Int, tiers: ClosedRange<Int>, seed: Int, gap: Float = 0.10, bayGap: Float = 0.45, shadow: Bool = true, solid: Bool = true) {
        var dice = RaceDice(seed)
        let pitch = 2.438 + gap, length = 12.192 + bayGap
        var tall = [[Int]]()
        for _ in 0..<bays {
            let mood = Double(tiers.lowerBound) + dice.roll() * Double(tiers.upperBound - tiers.lowerBound)
            tall.append((0..<rows).map { _ in max(tiers.lowerBound == 0 ? 0 : 1, min(tiers.upperBound, Int((mood + dice.roll(-0.9, 0.9)).rounded()))) })
        }
        func height(_ bay: Int, _ row: Int) -> Int { bay >= 0 && row >= 0 && bay < bays && row < rows ? tall[bay][row] : 0 }
        var chosen = [SIMD3<Int>: [Int]]()
        for bay in 0..<bays {
            for row in 0..<rows {
                let count = tall[bay][row]
                guard count > 0 else { continue }
                let z = (Float(bay) - Float(bays - 1) / 2) * length, x = (Float(row) - Float(rows - 1) / 2) * pitch
                let split = dice.roll() < 0.28
                for tier in 0..<count {
                    let near = [SIMD3(bay, row, tier - 1), SIMD3(bay, row - 1, tier), SIMD3(bay, row - 1, tier - 1), SIMD3(bay, row - 1, tier + 1), SIMD3(bay - 1, row, tier)].flatMap { chosen[$0] ?? [] }
                    let livery = pick(&dice, near), second = split ? pick(&dice, near + [livery]) : livery
                    chosen[SIMD3(bay, row, tier)] = [livery, second]
                    var faces = Set<Int>()
                    if height(bay, row + 1) <= tier { faces.insert(0) }
                    if height(bay, row - 1) <= tier { faces.insert(1) }
                    faces.insert(2)
                    faces.insert(3)
                    if height(bay + 1, row) > tier, bayGap < 0.6 { faces.remove(2) }
                    if height(bay - 1, row) > tier, bayGap < 0.6 { faces.remove(3) }
                    if tier == count - 1 { faces.insert(4) }
                    guard !faces.isEmpty else { continue }
                    let shift = dice.float(-0.035, 0.035), turn = dice.roll() < 0.5 ? Float.pi : 0
                    if turn != 0 {
                        faces = Set(faces.map { [1, 0, 3, 2, 4][$0] })
                    }
                    let base = frame.moved(x + shift, Float(tier) * 2.605, z + dice.float(-0.05, 0.05)).turned(turn)
                    if split {
                        crate(base.moved(0, 0, 3.067), livery: livery, long: false, faces: faces.union([3]))
                        crate(base.moved(0, 0, -3.067), livery: second, long: false, faces: faces.union([2]))
                    } else {
                        crate(base, livery: livery, long: true, faces: faces)
                    }
                }
            }
            if solid {
                let top = Float(tall[bay].reduce(0, +)) / Float(rows) * 2.605
                block(frame.moved(0, 0, (Float(bay) - Float(bays - 1) / 2) * length), [Float(rows) * pitch, top, length], shadow: false)
            }
        }
        if solid, shadow {
            let mean = Float(tall.joined().reduce(0, +)) / Float(rows * bays) * 2.605
            block(frame, [Float(rows) * pitch, mean, length * Float(bays)])
        }
        stage.featureCount += 1
    }

    func flood(_ head: SIMD3<Float>, aim: SIMD3<Float>, size: Float = 0.9, cool: Bool = false, reach: RaceReach = .always) {
        let look = simd_normalize(aim - head), frame = RaceFrame(origin: head, right: simd_normalize(simd_cross([0, 1, 0.01], look)), up: [0, 1, 0], forward: look)
        let up = simd_cross(look, frame.right), face = RaceFrame(origin: head, right: frame.right, up: up, forward: look)
        paint(.dark, at: head, reach: reach) { $0.box(face.moved(0, 0, -0.13), size: [size, size * 0.7, 0.24], bevel: 0.03, base: true) }
        paint(cool ? .coolLens : .warmLens, at: head, reach: reach) { $0.panel(face.moved(0, 0, 0.012), width: size * 0.86, height: size * 0.56) }
    }

    func beam(from head: SIMD3<Float>, to foot: SIMD3<Float>, radius: Float, strength: Float = 0.55, cool: Bool = false, top: Float = 0.25) {
        guard Self.graph("HarborBeam") != nil else { return }
        let glow = stage.finish("dock.beam", layered: true) { Self.beamMaterial(sweep: 0) }
        stage.draw(glow, along: anchor(zone(head)), reach: .always) { Self.cone(&$0, from: head, to: foot, top: top, radius: radius, extra: [strength, cool ? 1 : 0]) }
    }

    func searchlight(_ base: RaceFrame, phase: Float, height: Float = 260) {
        guard Self.graph("HarborBeam") != nil else { return }
        let glow = stage.finish("dock.search", layered: true) { Self.beamMaterial(sweep: 0.30) }
        stage.draw(glow, along: anchor(zone(base.origin)), reach: .always) { Self.cone(&$0, from: base.point(0, 1.4, 0), to: base.point(0, height, 0), top: 0.8, radius: 9, rows: 8, extra: [0.62, phase]) }
        paint(.dark, at: base.origin) { $0.lathe(base, profile: [[1.1, 0], [1.1, 0.9], [0.9, 1.3], [0.9, 1.6]], sides: 14) }
    }

    private static func beamMaterial(sweep: Float) -> any RealityKit.Material {
        guard var material = graph("HarborBeam") as? ShaderGraphMaterial, let cloud = RaceTextures.load("harbor_waves_norm.jpg", raw: true) else { return UnlitMaterial() }
        RaceSurfaces.set(&material, ["Cloud": .textureResource(cloud), "Sweep": .float(sweep)])
        material.faceCulling = .none
        material.writesDepth = false
        return material
    }

    private static func cone(_ mesh: inout RaceKitMesh, from head: SIMD3<Float>, to foot: SIMD3<Float>, top: Float, radius: Float, rows: Int = 3, sides: Int = 16, extra: SIMD2<Float>) {
        let axis = foot - head, way = simd_normalize(axis), side = simd_normalize(simd_cross(way, abs(way.y) > 0.9 ? [1, 0, 0] : [0, 1, 0])), deep = simd_cross(way, side)
        let first = UInt32(mesh.positions.count), wide = UInt32(sides + 1)
        for row in 0...rows {
            let t = Float(row) / Float(rows)
            for step in 0...sides {
                let angle = Float(step) / Float(sides) * 2 * .pi, out = side * cos(angle) + deep * sin(angle)
                mesh.vertex(head + axis * t + out * (top + (radius - top) * t), out, [Float(step) / Float(sides), t], extra)
            }
        }
        for row in 0..<UInt32(rows) {
            for step in 0..<UInt32(sides) {
                let a = first + row * wide + step
                mesh.triangle(a, a + 1, a + wide + 1)
                mesh.triangle(a, a + wide + 1, a + wide)
            }
        }
    }

    func glint(_ foot: SIMD3<Float>, tall: Float, kind: Int, power: Float) {
        guard Self.graph("HarborGlint") != nil else { return }
        let finish = stage.finish("dock.glint", layered: true) {
            guard var material = Self.graph("HarborGlint") as? ShaderGraphMaterial, let waves = RaceTextures.load("harbor_waves_norm.jpg", raw: true) else { return UnlitMaterial() }
            RaceSurfaces.set(&material, ["Relief": .textureResource(waves)])
            material.faceCulling = .none
            material.writesDepth = false
            return material
        }
        let spot = SIMD3<Float>(foot.x, -1.24, foot.z)
        stage.draw(finish, along: anchor(zone(spot)), reach: .always) { mesh in
            let first = mesh.positions.count
            mesh.quad(spot, spot, spot, spot, normal: [0, 1, 0])
            for index in first..<mesh.positions.count { mesh.extras[index] = [Float(kind) + min(0.96, power / 4), tall] }
        }
    }

    func mast(_ x: Float, _ z: Float, height: Float = 30, heads: Int = 8, pool: Double = 26, cool chosen: Bool? = nil) {
        let base = frame(x, z), spot = base.origin
        guard clear(spot, 10.2), claim(base, [2, 2]) else { return }
        masts += 1
        let cool = chosen ?? masts.isMultiple(of: 2)
        paint(.concrete, at: spot) { $0.lathe(base, profile: [[0.95, -0.4], [0.95, 0.55], [0.80, 0.70], [0.0, 0.70]], sides: 12) }
        paint(.galvanised, at: spot) { mesh in
            for part in 0..<4 {
                let a = Float(part) / 4, b = Float(part + 1) / 4
                mesh.tube(base.point(0, 0.6 + (height - 0.6) * a, 0), base.point(0, 0.6 + (height - 0.6) * b, 0), radius: 0.36 - 0.20 * a, tip: 0.36 - 0.20 * b, sides: 10)
            }
            mesh.lathe(base.moved(0, height, 0), profile: [[0.2, -0.35], [1.75, -0.10], [1.75, 0.04], [0.2, 0.10]], sides: 16)
        }
        paint(.beacon, at: spot) { $0.box(base.moved(0, height + 0.9, 0), size: [0.26, 0.30, 0.26]) }
        paint(.dark, at: spot) { $0.tube(base.point(0, height, 0), base.point(0, height + 0.8, 0), radius: 0.05, sides: 5) }
        for index in 0..<heads {
            let angle = Float(index) / Float(heads) * 2 * .pi, way = SIMD3<Float>(cos(angle), 0, sin(angle))
            let head = base.point(0, height - 0.32, 0) + way * 1.85
            flood(head, aim: head + way * 0.75 - [0, 1.2, 0], size: 1.05, cool: cool)
        }
        lamp(base.point(0, height - 1, 0), reach: height * 1.55, power: 0.95, pool: pool, strength: cool ? 0.30 : 0.75, cool: cool)
        beam(from: base.point(0, height - 0.6, 0), to: base.point(0, height * 0.26, 0), radius: height * 0.36, strength: 1.05, cool: cool, top: 2.0)
        let hit = stage.lane.locate(SIMD2(Double(x), Double(z)))
        if !cool, hit.distance < 34 { for step in [-7.0, 7.0] { stage.shade.glow(stage.lane.frame(at: hit.along + step).plan(hit.lateral < 0 ? -3.5 : 3.5), radius: 11, strength: 0.42) } }
        stage.shade.cast(.post, at: SIMD2(Double(x), Double(z)), width: 1.6, height: Double(height), strength: 0.6)
        stage.featureCount += 1
    }

    func plate(_ design: RaceDockSign, on frame: RaceFrame, width: Float, glow: Float = 0.10) {
        paint(.dark, at: frame.origin, reach: .distant) { $0.box(frame.moved(0, 0, -0.05), size: [width + 0.12, width / design.shape + 0.12, 0.09], base: true) }
        post(design, on: frame.moved(0, 0, 0.012), width: width, glow: glow)
    }

    func hazardPosts(_ frame: RaceFrame, _ size: SIMD2<Float>, height: Float = 2.0) {
        for (turn, wide, deep) in [(Float(0), size.x, size.y), (.pi / 2, size.y, size.x), (.pi, size.x, size.y), (-.pi / 2, size.y, size.x)] {
            wall(RaceDockCell.hazard.part(0, 0, min(1, wide / 2.7), min(1, height / 2.05)), on: frame.turned(turn).moved(0, 0, deep / 2 + 0.012), width: wide, height: height)
        }
    }

    func shoreCrane(_ base: RaceFrame, gauge: Float, outreach: Float = 52, back: Float = 20, trolley: Float = 0.55, load: Int? = 0, paint skin: RaceDockPaint = .crane, boomUp: Bool = false, legs: Float = 9.2, number: Int = 1) {
        let spot = base.origin, portal: Float = 16.5, girder: Float = 41, apex: Float = 63, half = gauge / 2
        func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { base.point(x, y, z) }
        for z in [-half, half] { claim(base.moved(0, 0, z), [legs * 2 + 5, 2]) }
        claim(base.moved(-legs - 1.55, 0, -half - 1.3), [1.6, 5.2])
        paint(skin, at: spot) { mesh in
            for z in [-half, half] {
                for x in [-legs, legs] {
                    mesh.bar(p(x, 1.6, z), p(x, portal, z), 1.25, 1.55, toward: base.forward, pieces: 3)
                    mesh.bar(p(x, portal, z), p(x * 0.82, girder, z), 1.0, 1.3, toward: base.forward, pieces: 4)
                }
                mesh.bar(p(-legs, 1.75, z), p(legs, 1.75, z), 1.0, 1.0, pieces: 3)
                mesh.bar(p(-legs, portal, z), p(legs, portal, z), 1.1, 1.7, pieces: 3)
                mesh.bar(p(-legs * 0.82, girder - 0.6, z), p(legs * 0.82, girder - 0.6, z), 1.0, 1.5, pieces: 2)
                mesh.bar(p(-legs * 0.96, portal + 0.8, z), p(legs * 0.84, girder - 1.2, z), 0.55, 0.55, pieces: 4)
            }
            for x in [-legs, legs] {
                mesh.bar(p(x, portal, -half), p(x, portal, half), 1.15, 1.75, pieces: 5)
                mesh.bar(p(x * 0.99, portal + 0.8, -half), p(x * 0.84, girder - 1.4, half), 0.6, 0.6, pieces: 4)
                mesh.bar(p(x * 0.90, 28.6, -half), p(x * 0.90, 28.6, half), 0.55, 0.7, pieces: 4)
            }
            let boomStart = half + 1.5
            for x: Float in [-3.1, 3.1] {
                mesh.bar(p(x, girder, -half - back), p(x, girder, boomStart), 1.0, 2.1, pieces: 7)
                if boomUp {
                    mesh.bar(p(x, girder, boomStart), p(x, girder + outreach * 0.965, boomStart + outreach * 0.26), 0.95, 1.9, pieces: 6)
                } else {
                    mesh.bar(p(x, girder, boomStart), p(x, girder, half + outreach), 0.95, 1.9, pieces: 7)
                }
                mesh.bar(p(x * 1.6, girder + 0.5, half), p(x * 0.75, apex, half - 1.5), 0.8, 0.9, pieces: 2)
                mesh.bar(p(x * 0.75, apex, half - 1.5), p(x * 1.6, girder + 0.8, -half + 1), 0.55, 0.6, pieces: 3)
            }
            mesh.bar(p(-2.7, apex, half - 1.5), p(2.7, apex, half - 1.5), 0.9, 1.2)
            for step in 0...4 {
                let z = -half - back + Float(step) * (gauge + back) / 4
                mesh.bar(p(-3.1, girder, z), p(3.1, girder, z), 0.6, 0.9)
            }
            if !boomUp { for step in 1...5 { mesh.bar(p(-3.1, girder, half + Float(step) * outreach / 5), p(3.1, girder, half + Float(step) * outreach / 5), 0.5, 0.8) } }
        }
        let tip = boomUp ? p(0, girder + outreach * 0.965, boomStart(half) + outreach * 0.26) : p(0, girder + 0.9, half + outreach * 0.94)
        let middle = boomUp ? p(0, girder + outreach * 0.5, boomStart(half) + outreach * 0.135) : p(0, girder + 0.9, half + outreach * 0.5)
        paint(.dark, at: spot) { mesh in
            for x: Float in [-2.4, 2.4] {
                let top = p(x, apex + 0.3, half - 1.5), side = base.right * x * 1.2
                mesh.tube(top, tip + side, radius: 0.10, sides: 5)
                mesh.tube(top, middle + side, radius: 0.10, sides: 5)
                mesh.tube(top, p(x * 1.25, girder + 0.9, -half - back * 0.8), radius: 0.10, sides: 5)
            }
            for z in [-half, half] {
                for x in [-legs, legs] {
                    for step in -1...1 {
                        mesh.wheel(p(x + Float(step) * 1.5, 0.42, z), axis: base.forward, radius: 0.42, width: 0.24, sides: 12)
                        mesh.box(base.moved(x + Float(step) * 1.5, 0.78, z), size: [1.25, 0.5, 0.62], base: true)
                    }
                }
            }
        }
        paint(.ladder, at: spot, reach: .distant) { mesh in
            for x: Float in [-4.1, 4.1] {
                let ends = (-half - back, boomUp ? half : half + outreach)
                for y: Float in [1.55, 2.05] { mesh.tube(p(x, girder + y, ends.0), p(x, girder + y, ends.1), radius: 0.045, sides: 4) }
                mesh.bar(p(x, girder + 1.02, ends.0), p(x, girder + 1.02, ends.1), 1.0, 0.07)
                var z = ends.0
                while z <= ends.1 {
                    mesh.tube(p(x, girder + 1, z), p(x, girder + 2.05, z), radius: 0.035, sides: 4)
                    z += 4
                }
            }
            let x = -legs - 1.55, z = -half - 1.3
            for flight in 0..<10 {
                let low = Float(flight) * 4.06, high = low + 4.06, a: Float = flight.isMultiple(of: 2) ? -1.7 : 1.7
                mesh.bar(p(x, low, z + a), p(x, high, z - a), 0.8, 0.10)
                mesh.box(base.moved(x, high, z - a), size: [1.0, 0.08, 1.2], base: true)
                for side: Float in [-0.42, 0.42] { mesh.tube(p(x + side, low + 1, z + a), p(x + side, high + 1, z - a), radius: 0.03, sides: 4) }
            }
            for dx: Float in [-0.55, 0.55] { for dz: Float in [-2.2, 2.2] { mesh.tube(p(x + dx, 0, z + dz), p(x + dx, 41, z + dz), radius: 0.07, sides: 4) } }
        }
        let house = base.moved(0, girder + 1.1, -half - back * 0.42)
        for (turn, wide, deep) in [(Float(0), Float(6.6), Float(11)), (.pi / 2, 11, 6.6), (.pi, 6.6, 11), (-.pi / 2, 11, 6.6)] {
            wall(wide > 8 ? RaceDockCell.house.tile : RaceDockCell.house.part(0.28, 0, 0.72, 1), on: house.turned(turn).moved(0, 0, deep / 2), width: wide, height: 4.9)
        }
        paint(.roof, at: spot) { $0.box(house.moved(0, 5.0, 0), size: [6.9, 0.2, 11.3], base: true) }
        for turn in [Float.pi / 2, -.pi / 2] {
            post(.number(number), on: house.turned(turn).moved(0, 2.5, 3.36), width: 4.2, glow: 0.45)
            for z in [-half * 0.42, half * 0.42] {
                let beam = base.moved(0, portal, z).turned(turn).moved(0, 0, legs + 0.66)
                plate(z * turn > 0 ? .load(0) : .lifting, on: beam.moved(0, 0, 0), width: 3.4)
            }
            let board = base.moved(0, portal + 2.5, 0).turned(turn).moved(0, 0, legs + 0.3)
            paint(.dark, at: spot) { mesh in
                mesh.box(board.moved(0, 0, -0.12), size: [3.6, 3.4, 0.2], base: true)
                for x: Float in [-1.2, 1.2] { mesh.bar(board.point(x, -3.0, -0.35), board.point(x, 1.5, -0.35), 0.18, 0.18) }
            }
            post(.number(number), on: board.moved(0, 0, 0.02), width: 3.2, glow: 0.65)
            post(.number(number), on: board.moved(0, 0, -0.26).turned(.pi), width: 3.2, glow: 0.65)
            for (z, sign) in [(-half, RaceDockSign.hook), (half, .helmet)] { post(sign, on: base.moved(0, 5.0, z).turned(turn).moved(0, 0, legs + 0.80), width: 1.1, glow: 0.05) }
        }
        let run = boomUp ? -half * 0.2 : -half + 6 + (gauge + outreach - 12) * trolley, car = base.moved(0, girder - 1.6, run)
        paint(.yellow, at: spot) { mesh in
            mesh.box(car, size: [5.6, 0.9, 5.2], base: true)
            mesh.box(car.moved(0, -20.6 + (load == nil ? 6 : 0), 0), size: [2.3, 0.5, 12.0], base: true)
            mesh.box(car.moved(0, -19.7 + (load == nil ? 6 : 0), 0), size: [1.6, 1.1, 3.0], base: true)
        }
        paint(.black, at: spot, reach: .distant) { mesh in
            for x: Float in [-0.9, 0.9] { for z: Float in [-1.6, 1.6] { mesh.tube(car.point(x, 0, z), car.point(x * 0.7, -19.4 + (load == nil ? 6 : 0), z * 0.8), radius: 0.035, sides: 4) } }
        }
        if let load { crate(car.moved(0, -23.5, 0), livery: load, long: true) }
        let cab = car.moved(4.6, -3.2, 1.2)
        wall(RaceDockCell.cab.tile, on: cab.moved(0, 0, 1.3), width: 2.4, height: 2.8)
        for turn in [Float.pi / 2, -.pi / 2] { wall(RaceDockCell.cab.part(0, 0, 0.9, 1), on: cab.turned(turn).moved(0, 0, 1.2), width: 2.6, height: 2.8) }
        paint(.white, at: spot) { mesh in
            mesh.box(cab.moved(0, 2.86, 0), size: [2.5, 0.14, 2.7], base: true)
            mesh.box(cab.moved(0, 1.4, -1.28), size: [2.4, 2.8, 0.08], base: true)
            mesh.bar(cab.point(0, 2.9, 0), cab.point(0, 4.0, 0), 0.5, 0.5)
        }
        for z in stride(from: -half - back * 0.5, through: boomUp ? half : half + outreach, by: 13) {
            for x: Float in [-3.9, 3.9] { flood(p(x, girder - 1.3, z), aim: p(x * 1.3, girder - 9, z), size: 0.9, cool: true) }
            lamp(p(0, girder - 5.5, z), reach: 15, power: 0.85, cool: true)
        }
        lamp(p(0, apex - 7, half + 5), reach: 22, power: 0.9, cool: true)
        lamp(p(0, 24, -half * 0.6), reach: 20, power: 0.7, cool: true)
        for z in stride(from: -half + 5, through: half - 5, by: (gauge - 10) / 2) {
            for x in [-legs + 1.0, legs - 1.0] {
                flood(p(x, portal - 1.15, z), aim: p(x * 0.8, 0, z), size: 1.0)
                lamp(p(x, portal - 1.4, z), reach: 19, power: 0.75, pool: 10.5, strength: 0.42)
            }
        }
        beam(from: p(-legs + 1, portal - 1.2, 0), to: p(-legs * 0.6, 6.0, 0), radius: 4.0, strength: 0.5, top: 0.5)
        beam(from: p(legs - 1, portal - 1.2, 0), to: p(legs * 0.6, 6.0, 0), radius: 4.0, strength: 0.5, top: 0.5)
        paint(.beacon, at: spot) { mesh in
            for (x, y, z) in [(Float(-2.6), apex + 1.1, half - 1.5), (2.6, apex + 1.1, half - 1.5), (0, girder + 7, -half - back * 0.42)] { mesh.box(base.moved(x, y, z), size: [0.45, 0.5, 0.45]) }
            if !boomUp { mesh.box(base.moved(0, girder + 1.4, half + outreach), size: [0.45, 0.5, 0.45]) }
        }
        for z in [-half, half] {
            for x in [-legs, legs] {
                hazardPosts(base.moved(x, 1.4, z).turned(.pi / 2), [1.6, 1.3], height: 2.2)
                let foot = base.point(x, 0, z)
                stage.shade.contact(SIMD2(Double(foot.x), Double(foot.z)), radius: 3.2, strength: 0.55)
                stage.shade.cast(.post, at: SIMD2(Double(foot.x), Double(foot.z)), width: 5.2, height: 24, strength: 0.75)
            }
        }
        stage.featureCount += 1
    }

    private func boomStart(_ half: Float) -> Float { half + 1.5 }

    func yardCrane(_ base: RaceFrame, span: Float, height: Float = 18, trolley: Float = 0.3, load: Int? = 1, paint skin: RaceDockPaint = .yellow, rails: Bool = false, number: Int = 1) {
        let spot = base.origin, half = span / 2
        func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { base.point(x, y, z) }
        for x in [-half, half] { claim(base.moved(x, 0, 0), [1.1, 11.6]) }
        paint(skin, at: spot) { mesh in
            for x in [-half, half] {
                for z: Float in [-3.8, 3.8] { mesh.bar(p(x, 1.9, z), p(x * 0.985, height, z * 0.72), 0.75, 0.95, toward: base.forward, pieces: 3) }
                mesh.bar(p(x, 1.75, -5.4), p(x, 1.75, 5.4), 0.85, 0.95, pieces: 2)
                mesh.bar(p(x, height * 0.58, -3.2), p(x, height * 0.58, 3.2), 0.45, 0.5)
                mesh.bar(p(x, 2.2, -3.6), p(x, height * 0.58, 2.8), 0.28, 0.28)
            }
            for z: Float in [-2.4, 2.4] { mesh.bar(p(-half - 1.2, height + 0.6, z), p(half + 1.2, height + 0.6, z), 0.85, 1.7, pieces: 6) }
            for x in [-half, 0, half] { mesh.bar(p(x, height + 0.6, -2.4), p(x, height + 0.6, 2.4), 0.5, 0.9) }
        }
        paint(.rubber, at: spot, reach: .distant) { mesh in
            for x in [-half, half] {
                for z: Float in [-5.0, -3.4, 3.4, 5.0] { mesh.wheel(p(x, 0.78, z), axis: base.right, radius: rails ? 0.45 : 0.78, width: rails ? 0.2 : 0.62) }
            }
        }
        paint(.dark, at: spot) { mesh in
            for x in [-half, half] { mesh.box(base.moved(x, 1.25, 0), size: [0.7, 0.8, 5.4], base: true) }
            mesh.box(base.moved(half + 0.9, 3.3, 0), size: [1.5, 2.2, 4.2], bevel: 0.05, base: true)
        }
        let x = -half + 3 + (span - 6) * trolley, car = base.moved(x, height - 0.7, 0), drop: Float = load == nil ? 5 : 8.4
        paint(.grey, at: spot) { mesh in
            mesh.box(car.moved(0, 1.9, 0), size: [4.2, 1.0, 5.4], base: true)
            mesh.box(car.moved(0, 3.0, 0.6), size: [2.4, 1.4, 2.6], bevel: 0.05)
        }
        paint(.yellow, at: spot) { $0.box(car.moved(0, -drop, 0), size: [2.3, 0.45, 12.0], base: true) }
        paint(.black, at: spot, reach: .distant) { mesh in
            for dx: Float in [-0.8, 0.8] { for z: Float in [-1.8, 1.8] { mesh.tube(car.point(dx, 1.4, z), car.point(dx, -drop, z), radius: 0.035, sides: 4) } }
        }
        if let load { crate(car.moved(0, -drop - 2.85, 0), livery: load, long: true) }
        let cab = car.moved(0, -2.4, 3.9)
        wall(RaceDockCell.cab.tile, on: cab.moved(0, 0, 1.0), width: 2.0, height: 2.3)
        for turn in [Float.pi / 2, -.pi / 2] { wall(RaceDockCell.cab.part(0, 0, 0.8, 1), on: cab.turned(turn).moved(0, 0, 1.0), width: 2.0, height: 2.3) }
        paint(.white, at: spot) { mesh in
            mesh.box(cab.moved(0, 2.36, 0), size: [2.1, 0.12, 2.1], base: true)
            mesh.box(cab.moved(0, 1.15, -0.98), size: [2.0, 2.3, 0.06], base: true)
        }
        for turn in [Float(0), .pi] {
            let face = base.moved(0, height + 0.6, 0).turned(turn).moved(0, 0, 2.90)
            post(.number(number), on: face.moved(-3.4, 0, 0), width: 1.75, glow: 0.5)
            plate(.load(1), on: face.moved(0, 0, 0.05), width: 2.9, glow: 0.12)
            post(.stripes, on: face.moved(4.9, -0.55, 0), width: 5.6, height: 0.45, glow: 0.05)
            post(.stripes, on: face.moved(-7.4, -0.55, 0), width: 5.6, height: 0.45, glow: 0.05)
        }
        for x in stride(from: -half + 2, through: half - 2, by: (span - 4) / 3) {
            for z: Float in [-3.0, 3.0] { flood(p(x, height - 0.6, z), aim: p(x, 0, z * 1.4), size: 0.8) }
            lamp(p(x, height - 0.9, 0), reach: 22, power: 0.6, pool: 9.5, strength: 0.40)
        }
        for x: Float in [-0.32, 0.32] { beam(from: p(span * x, height - 0.6, 3), to: p(span * x, 4.9, 3.5), radius: 4.2, strength: 0.42, top: 0.4) }
        paint(.amber, at: spot) { mesh in for x in [-half, half] { mesh.box(base.moved(x, 2.45, 5.2), size: [0.24, 0.26, 0.24]) } }
        for x in [-half, half] {
            hazardPosts(base.moved(x, 1.35, 5.5), [0.86, 0.2], height: 0.85)
            hazardPosts(base.moved(x, 1.35, -5.5), [0.86, 0.2], height: 0.85)
            let foot = base.point(x, 0, 0)
            stage.shade.contact(SIMD2(Double(foot.x), Double(foot.z)), radius: 5, strength: 0.5)
        }
        stage.featureCount += 1
    }

    func jib(_ base: RaceFrame, reachOut: Float, tilt: Float, paint skin: RaceDockPaint = .crane) {
        let spot = base.origin
        guard claim(base, [8.4, 8.4]) else { return }
        func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { base.point(x, y, z) }
        let tip = p(0, 22 + sin(tilt) * reachOut, 3 + cos(tilt) * reachOut)
        paint(skin, at: spot) { mesh in
            for x: Float in [-3.4, 3.4] { for z: Float in [-3.4, 3.4] { mesh.bar(p(x, 1.2, z), p(x * 0.55, 13, z * 0.55), 0.7, 0.7, pieces: 2) } }
            for z: Float in [-3.4, 3.4] { mesh.bar(p(-3.4, 1.3, z), p(3.4, 1.3, z), 0.7, 0.8) }
            for x: Float in [-3.4, 3.4] { mesh.bar(p(x, 1.3, -3.4), p(x, 1.3, 3.4), 0.7, 0.8) }
            mesh.lathe(base, profile: [[2.4, 13], [2.4, 14.2], [1.9, 14.4], [1.9, 16]], sides: 14)
            for x: Float in [-1.1, 1.1] {
                mesh.bar(p(x, 18, 2), tip + base.right * x * 0.35, 0.34, 0.5, pieces: 5)
                mesh.bar(p(x, 20.2, 1.4), tip + base.right * x * 0.35 + [0, 0.7, 0], 0.26, 0.26, pieces: 5)
                mesh.bar(p(x, 19, -2.6), p(x * 0.4, 29, -1.6), 0.4, 0.4, pieces: 2)
            }
            for step in 1..<8 {
                let t = Float(step) / 8, a = p(0, 18, 2) + (tip - p(0, 18, 2)) * t
                mesh.bar(a - base.right * (1.1 - 0.7 * t), a + base.right * (1.1 - 0.7 * t) + [0, 1.6 - t, 0], 0.14, 0.14)
            }
        }
        for (turn, wide, deep) in [(Float(0), Float(4.6), Float(7)), (.pi / 2, 7, 4.6), (.pi, 4.6, 7), (-.pi / 2, 7, 4.6)] {
            wall(RaceDockCell.house.tile, on: base.moved(0, 16, -1.6).turned(turn).moved(0, 0, deep / 2), width: wide, height: 3.6)
        }
        paint(.roof, at: spot) { $0.box(base.moved(0, 19.7, -1.6), size: [4.8, 0.18, 7.2], base: true) }
        wall(RaceDockCell.cab.tile, on: base.moved(2.6, 16.2, 2.6), width: 1.8, height: 2.4)
        paint(.dark, at: spot) { mesh in
            for x: Float in [-0.5, 0.5] { mesh.tube(p(x, 29, -1.6), tip + base.right * x * 0.5, radius: 0.06, sides: 4) }
            mesh.tube(tip, tip - [0, 14, 0], radius: 0.05, sides: 4)
            mesh.box(RaceFrame(origin: tip - [0, 14.5, 0]), size: [0.7, 1.0, 0.7], base: true)
        }
        paint(.beacon, at: spot) { $0.box(RaceFrame(origin: tip + [0, 1.1, 0]), size: [0.4, 0.4, 0.4]) }
        flood(p(0, 21.5, 2.2), aim: p(0, 0, 16), size: 1.0)
        lamp(p(0, 20, 3), reach: 26, power: 0.9, pool: 14, strength: 0.6, cool: skin == .green)
        stage.featureCount += 1
    }
}
