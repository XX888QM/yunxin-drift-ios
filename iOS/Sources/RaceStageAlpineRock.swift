import RealityKit
import UIKit
import simd

enum AlpineTone: Int, CaseIterable {
    case white, green, red, brown, blue, copper, log, cut, orange, bark, stone, pale, dark, steel

    var color: (CGFloat, CGFloat, CGFloat) {
        switch self {
        case .white: return (0.86, 0.84, 0.78)
        case .green: return (0.16, 0.34, 0.20)
        case .red: return (0.52, 0.11, 0.08)
        case .brown: return (0.42, 0.24, 0.12)
        case .blue: return (0.18, 0.30, 0.44)
        case .copper: return (0.22, 0.42, 0.37)
        case .log: return (0.33, 0.25, 0.19)
        case .cut: return (0.76, 0.58, 0.36)
        case .orange: return (0.95, 0.27, 0.05)
        case .bark: return (0.27, 0.22, 0.19)
        case .stone: return (0.52, 0.50, 0.47)
        case .pale: return (0.50, 0.42, 0.34)
        case .dark: return (0.10, 0.10, 0.11)
        case .steel: return (0.46, 0.48, 0.50)
        }
    }
}

struct AlpineDie {
    static func at(_ x: Int, _ y: Int, _ seed: Int) -> Double { (RaceNoise.value(Double(x), Double(y), seed: seed) + 1) / 2 }
}

extension RaceStage {
    func alpineRockFinish() -> RaceFinish {
        finish("alpine.rock") { RaceSurfaces.textured("alpine_rock_diff.jpg", relief: "alpine_rock_norm.jpg", tint: UIColor(red: 1, green: 0.985, blue: 0.96, alpha: 1), roughness: 0.96) }
    }

    func alpineMass(_ finish: RaceFinish, at spot: SIMD2<Double>, _ body: (inout RaceKitMesh) -> Void) { alpineMass(finish, along: lane.locate(spot).along, body) }

    func alpineMass(_ finish: RaceFinish, along: Double, _ body: (inout RaceKitMesh) -> Void) {
        let wide = track.length / 8, wrapped = (along.truncatingRemainder(dividingBy: track.length) + track.length).truncatingRemainder(dividingBy: track.length)
        draw(finish, along: ((wrapped / wide).rounded(.down) + 0.5) * wide, reach: .always, body)
    }

    func alpineCourse(_ finish: RaceFinish, from: Double, to: Double, step: Double, _ body: (inout RaceKitMesh, [RaceLane.Frame]) -> Void) {
        let pieces = max(1, Int(((to - from) / 60).rounded(.up)))
        for piece in 0..<pieces {
            let start = from + (to - from) * Double(piece) / Double(pieces), end = from + (to - from) * Double(piece + 1) / Double(pieces), count = max(1, Int(((end - start) / step).rounded(.up)))
            let frames = (0...count).map { index -> RaceLane.Frame in
                var frame = lane.frame(at: start + (end - start) * Double(index) / Double(count))
                frame.along = start + (end - start) * Double(index) / Double(count)
                return frame
            }
            alpineMass(finish, along: (start + end) / 2) { body(&$0, frames) }
        }
    }

    func alpineTurfFinish() -> RaceFinish { RaceFinish(name: "terrain", material: UnlitMaterial(color: .green), layered: true, worldTiled: style.ground.scale) }

    func alpineMasonryFinish() -> RaceFinish {
        finish("alpine.masonry") { RaceSurfaces.textured("alpine_masonry_diff.jpg", relief: "alpine_masonry_norm.jpg", scale: 0.25, roughness: 0.95) }
    }

    func alpinePaint(_ tone: AlpineTone, at spot: SIMD2<Double>, reach: RaceReach, _ body: (inout RaceKitMesh) -> Void) {
        let skin = finish("alpine.paint") { RaceSurfaces.printed(Self.alpineSwatches, roughness: 0.82) }
        let mark = SIMD2<Float>((Float(tone.rawValue % 4) + 0.5) / 4, 1 - (Float(tone.rawValue / 4) + 0.5) / 4)
        let fill: (inout RaceKitMesh) -> Void = { mesh in
            let first = mesh.uvs.count
            body(&mesh)
            for index in first..<mesh.uvs.count { mesh.uvs[index] = mark }
        }
        if reach == .distant || reach == .always { alpineMass(skin, at: spot, fill) } else { draw(skin, at: spot, reach: reach, fill) }
    }

    static let alpineSwatches: TextureResource? = RaceTextures.draw("alpine.swatches", width: 256, height: 256) { cg, _ in
        for tone in AlpineTone.allCases {
            let (r, g, b) = tone.color
            UIColor(red: r, green: g, blue: b, alpha: 1).setFill()
            cg.fill(CGRect(x: tone.rawValue % 4 * 64, y: tone.rawValue / 4 * 64, width: 64, height: 64))
        }
    }

    func alpineBank(_ along: Double, _ side: Double, from start: Double, atLeast level: Double) -> (offset: Double, height: Double)? {
        let frame = lane.frame(at: along)
        var offset = start
        while offset < 27 {
            let height = ground.height(at: frame.plan(side * offset)) - frame.height
            if height >= level { return (offset, height) }
            offset += 0.5
        }
        return nil
    }

    func alpineRise(_ along: Double, _ side: Double, _ wanted: Double) -> Double {
        let frame = lane.frame(at: along)
        var best = -1.0
        for offset in stride(from: 16.0, through: 24, by: 2) {
            let spot = frame.plan(side * offset)
            guard lane.locate(spot).distance > min(offset - 1, 15) else { break }
            best = max(best, ground.height(at: spot) - frame.height)
        }
        return min(wanted, best - 0.25)
    }

    private func alpineJut(_ run: Double, _ level: Double, _ seed: Int) -> Double {
        let dip = level + run * 0.13 + 0.7 * RaceNoise.value(run / 10, level / 8, seed: seed)
        let bed = Int((dip / 1.75).rounded(.down)), part = dip / 1.75 - Double(bed)
        let block = Int((run / 3.6 + AlpineDie.at(bed, 3, seed) * 9).rounded(.down)), split = Int((run / 1.3 + Double(bed) * 0.37).rounded(.down))
        let bay = (run / 19).rounded(.down), crack = (bay + 0.25 + 0.5 * AlpineDie.at(Int(bay), 5, seed)) * 19, gap = (run - crack) / 1.9
        let body = AlpineDie.at(bed, 11, seed + 1) * 0.85 + AlpineDie.at(block, bed, seed + 2) * 0.85 + AlpineDie.at(split, bed * 2, seed + 3) * 0.28
        return body + RaceNoise.layered(run / 15, level / 26, octaves: 2, seed: seed + 4) * 2.8 - 2.2 * exp(-gap * gap) - (part > 0.84 ? 0.3 : 0)
    }

    struct AlpineColumn {
        var run: Double
        var low: Double
        var high: Double
        var fade: Double
        var place: (Double, Double) -> SIMD3<Float>
        var back: SIMD3<Float>
    }

    private func alpineCrag(_ columns: [AlpineColumn], seed: Int, rows: Int = 12, depth: Double = 1, grown: Double = 0.5) {
        guard columns.count > 2 else { return }
        let rock = alpineRockFinish(), turf = alpineTurfFinish(), grass = alpineGrass()
        var dice = RaceDice(seed &* 53 &+ 11)
        let grid = columns.indices.map { index -> [SIMD3<Float>] in
            let column = columns[index]
            return (0...rows).map { row in
                let t = Double(row) / Double(rows), rim = row == 0 || row == rows
                let level = column.low + (column.high - column.low) * t + (rim ? 0 : (AlpineDie.at(index, row, seed + 6) - 0.5) * 0.45)
                let shift = column.run + (AlpineDie.at(index, row, seed + 5) - 0.5) * 0.7
                return column.place(level, (self.alpineJut(shift, level, seed) - 0.9) * depth * column.fade)
            }
        }
        for index in 0..<(columns.count - 1) {
            guard max(columns[index].high - columns[index].low, columns[index + 1].high - columns[index + 1].low) > 0.3 else { continue }
            let near = grid[index], next = grid[index + 1], spot = SIMD2(Double(near[0].x), Double(near[0].z))
            let outward = simd_cross(next[0] - near[0], near[rows] - near[0])
            let look = (columns[index].place(columns[index].low, 1) - columns[index].place(columns[index].low, 0)), sign: Float = simd_dot(outward, look) >= 0 ? 1 : -1
            let fault = Float(AlpineDie.at(Int((columns[index].run / 6.3 + 0.8 * RaceNoise.value(columns[index].run / 9, 1, seed: seed)).rounded(.down)), 2, seed + 12)) * 0.6
            alpineMass(rock, at: spot) { mesh in
                func face(_ p: SIMD3<Float>, _ q: SIMD3<Float>, _ r: SIMD3<Float>) {
                    let n = simd_cross(q - p, r - p) * sign
                    guard simd_length_squared(n) > 1e-8 else { return }
                    let normal = simd_normalize(n), turn = (atan2(normal.x, normal.z) / (.pi / 4)).rounded() * .pi / 4, across = SIMD3<Float>(cos(turn), 0, -sin(turn))
                    func uv(_ s: SIMD3<Float>) -> SIMD2<Float> { abs(normal.y) > 0.8 ? [s.x / 8, s.z / 8] : [simd_dot(s, across) / 8, (s.y + s.x * 0.10 + s.z * 0.07) / 8 + fault] }
                    let first = mesh.vertex(p, normal, uv(p))
                    mesh.vertex(q, normal, uv(q))
                    mesh.vertex(r, normal, uv(r))
                    if sign > 0 { mesh.triangle(first, first + 1, first + 2) } else { mesh.triangle(first, first + 2, first + 1) }
                }
                for row in 0..<rows {
                    let a = near[row], b = next[row], c = next[row + 1], d = near[row + 1]
                    if AlpineDie.at(index, row, seed + 8) > 0.5 {
                        face(a, b, c)
                        face(a, c, d)
                    } else {
                        face(a, b, d)
                        face(b, c, d)
                    }
                }
            }
            let lift = SIMD3<Float>(0, 0.04, 0)
            alpineMass(turf, at: spot) { self.alpineStrip(&$0, near[rows] + lift, next[rows] + lift, columns[index + 1].back, columns[index].back, 1) }
            for row in 1..<rows where dice.roll() < grown * 0.16 {
                let step = near[row] - near[row + 1], level = simd_length(SIMD2(step.x, step.z))
                guard level > 0.30, near[row + 1].y - near[row].y < 1.1 else { continue }
                let base = (near[row] + near[row + 1]) / 2 - [0, 0.12, 0], wide = dice.float(0.6, 1.3), turn = dice.float(0, 3)
                if dice.roll() < 0.14, columns[index].fade > 0.8 {
                    alpineSprig(at: base, height: dice.float(1.6, 3.6), turn: turn, along: spot)
                } else {
                    draw(grass, at: spot, reach: .standard) { mesh in
                        for card in 0..<2 {
                            let angle = turn + Float(card) * .pi / 2
                            mesh.card(base, right: [cos(angle) * wide, 0, sin(angle) * wide], height: wide * 0.62, tile: AlpinePlant.grass.tile, depth: 0.55)
                        }
                    }
                }
            }
        }
    }

    func alpineSprig(at base: SIMD3<Float>, height: Float, turn: Float, along spot: SIMD2<Double>) {
        let kind: AlpinePlant = turn > 1.5 ? .spruce2 : .spruce1, wide = height * kind.wide * 1.1
        alpineMass(alpineCrown(), at: spot) { mesh in
            for index in 0..<2 {
                let angle = turn + Float(index) * .pi / 2, level = SIMD3<Float>(cos(angle), 0, sin(angle)), mark = simd_normalize(level + [0, turn / 3 - 0.5, 0])
                let first = mesh.vertex(base - level * wide / 2, mark, kind.tile.low, [0, 0.5])
                mesh.vertex(base + level * wide / 2, mark, [kind.tile.high.x, kind.tile.low.y], [0, 0.5])
                mesh.vertex(base + level * wide / 2 + [0, height, 0], mark, kind.tile.high, [1, 1])
                mesh.vertex(base - level * wide / 2 + [0, height, 0], mark, [kind.tile.low.x, kind.tile.high.y], [1, 1])
                mesh.triangle(first, first + 1, first + 2)
                mesh.triangle(first, first + 2, first + 3)
            }
        }
    }

    func alpineRockFace(from: Double, to: Double, side: Double, foot: Double = 11.5, tapers: (Double, Double) = (22, 22), seed: Int, netted: ClosedRange<Double>? = nil, _ height: @escaping (Double) -> Double) {
        let count = Int((to - from) / 1.05)
        guard count > 2 else { return }
        let columns = (0...count).map { index -> AlpineColumn in
            let along = from + (to - from) * Double(index) / Double(count), frame = lane.frame(at: along)
            let fade = RaceTerrain.smoothstep(0, 1, min((along - from) / tapers.0, (to - along) / tapers.1))
            let crest = height(along) * (0.92 + 0.26 * RaceNoise.value(along / 11, 2, seed: seed + 9)) + 1.1 * RaceNoise.value(along / 3.1, 5, seed: seed + 10)
            let top = max(-0.5, self.alpineRise(along, side, crest) * fade - (1 - fade) * 0.5), edge = foot + top * 0.20
            let back = self.alpineBank(along, side, from: edge + 1.4, atLeast: top + 0.1) ?? (offset: edge + 4, height: ground.height(at: frame.plan(side * (edge + 4))) - frame.height)
            return AlpineColumn(run: along, low: -0.55, high: top, fade: min(1, fade + 0.25), place: { level, out in
                frame.point(side * max(10.05, foot + level * 0.20 - out), Float(level))
            }, back: frame.point(side * back.offset, Float(back.height) - 0.12))
        }
        alpineCrag(columns, seed: seed)
        if alpineFalls(at: (from + to) / 2, side: side) { shadeAlong(from: from, to: to, side: side, offset: foot + 1.4, height: 3.2, width: 2.2) }
        alpineScree(from: from + tapers.0 * 0.6, to: to - tapers.1 * 0.6, side: side, seed: seed)
        guard let netted else { return }
        alpineNet(from: netted.lowerBound, to: netted.upperBound, side: side, foot: foot, seed: seed, height)
    }

    func alpineScarp(from: Double, to: Double, side: Double, taper: Double = 14, seed: Int) {
        let count = Int((to - from) / 1.1)
        guard count > 2 else { return }
        let columns = (0...count).map { index -> AlpineColumn in
            let along = from + (to - from) * Double(index) / Double(count), frame = lane.frame(at: along)
            let fade = RaceTerrain.smoothstep(0, 1, min((along - from) / taper, (to - along) / taper))
            let slope = (0...22).map { ground.height(at: frame.plan(side * (11.6 + Double($0) * 0.5))) - frame.height }
            func reach(_ level: Double) -> Double { 11.6 + Double(slope.firstIndex { $0 <= level } ?? 22) * 0.5 }
            let low = (slope.min() ?? -1) + 0.6 - (1 - fade) * 1.4
            return AlpineColumn(run: along + 700, low: low, high: -0.75, fade: fade, place: { level, out in
                frame.point(side * (reach(level) + 2.1 * fade - (1 - fade) * 0.9 + out * (level > -1 ? 0.3 : 1)), Float(level))
            }, back: frame.point(side * 11.3, -0.42))
        }
        alpineCrag(columns, seed: seed, depth: 1.35, grown: 1)
        featureCount += 1
    }

    func alpineScree(from: Double, to: Double, side: Double, seed: Int) {
        var dice = RaceDice(seed &* 29)
        for index in 0..<max(0, Int((to - from) / 2.4)) {
            let along = dice.roll(from, to), frame = lane.frame(at: along), spot = frame.plan(side * dice.roll(10.5, 11.6)), size = dice.float(0.25, 0.8)
            guard lane.locate(spot).distance > 10.2 + Double(size) * 0.6 else { continue }
            alpineBoulder(at: spot, size: [size * dice.float(0.9, 1.5), size * dice.float(0.6, 0.9), size], seed: seed * 100 + index, sink: 0.25)
        }
    }

    nonisolated func alpineStrip(_ mesh: inout RaceKitMesh, _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ side: Double) {
        let n = simd_cross(b - a, d - a), up = simd_length_squared(n) > 1e-8 ? simd_normalize(n) * (n.y < 0 ? -1 : 1) : SIMD3<Float>(0, 1, 0)
        let first = UInt32(mesh.positions.count)
        for p in [a, b, c, d] { mesh.vertex(p, up, [p.x, p.z]) }
        if n.y >= 0 {
            mesh.triangle(first, first + 1, first + 2)
            mesh.triangle(first, first + 2, first + 3)
        } else {
            mesh.triangle(first, first + 2, first + 1)
            mesh.triangle(first, first + 3, first + 2)
        }
    }

    private func alpineNet(from: Double, to: Double, side: Double, foot: Double, seed: Int, _ height: @escaping (Double) -> Double) {
        let wire = finish("alpine.net", cards: true) { RaceSurfaces.cards(Self.alpineNetting, tint: [0.15, 0.155, 0.16], cut: 0.34) }
        let count = Int((to - from) / 3), rows = 6
        func spot(_ index: Int, _ row: Int) -> SIMD3<Float> {
            let along = from + (to - from) * Double(index) / Double(count), top = max(0.4, self.alpineRise(along, side, height(along) * 0.86) - 0.2)
            let level = 0.2 + (top - 0.2) * Double(row) / Double(rows)
            var out = -9.0
            for shift in stride(from: -1.6, through: 1.6, by: 0.4) { for lift in [-0.7, 0, 0.7] { out = max(out, self.alpineJut(along + shift, level + lift, seed) - 0.9) } }
            return self.lane.frame(at: along).point(side * max(9.95, foot + level * 0.20 - out - 0.08), Float(level))
        }
        for index in 0..<count {
            let along = from + (to - from) * (Double(index) + 0.5) / Double(count), frame = lane.frame(at: along)
            let near = (0...rows).map { spot(index, $0) }, next = (0...rows).map { spot(index + 1, $0) }
            draw(wire, along: along, reach: RaceReach(near: 0, far: 90)) { mesh in
                for row in 0..<rows {
                    mesh.quad(near[row], next[row], next[row + 1], near[row + 1], tile: RaceTile(low: [Float(index) * 1.05, Float(row) * 0.6], high: [Float(index + 1) * 1.05, Float(row + 1) * 0.6]))
                }
            }
            alpinePaint(.dark, at: frame.position, reach: .standard) { mesh in
                for row in [0, 2, 4, rows] { mesh.tube(near[row], next[row], radius: row == 0 || row == rows ? 0.05 : 0.034, sides: 4) }
                for row in 0..<rows { mesh.tube(near[row], near[row + 1], radius: 0.034, sides: 4) }
            }
            alpinePaint(.steel, at: frame.position, reach: .standard) { mesh in
                for row in [0, 2, 4, rows] { mesh.box(RaceFrame(origin: near[row], yaw: Float(atan2(frame.forward.x, frame.forward.y))), size: [0.10, 0.34, 0.34]) }
            }
            if index % 3 == 1 {
                var dice = RaceDice(index &+ seed)
                for stone in 0..<4 {
                    let size = dice.float(0.18, 0.42), place = near[0] + (next[0] - near[0]) * dice.float(0.1, 0.9), out = frame.right * -side * 0.12
                    alpineBoulder(at: SIMD2(Double(place.x) + out.x, Double(place.z) + out.y), size: [size, size * 0.8, size], seed: index * 9 + stone, sink: 0, base: place.y + dice.float(-0.1, 0.35))
                }
            }
        }
    }

    static let alpineNetting: TextureResource? = RaceTextures.draw("alpine.netting", width: 256, height: 256, opaque: false) { cg, _ in
        cg.setStrokeColor(UIColor(white: 0.62, alpha: 1).cgColor)
        cg.setLineWidth(6)
        for column in -1...4 {
            for row in -1...4 {
                let x = CGFloat(column) * 64 + (row.isMultiple(of: 2) ? 0 : 32), y = CGFloat(row) * 64
                cg.move(to: CGPoint(x: x, y: y))
                cg.addLine(to: CGPoint(x: x + 32, y: y + 64))
                cg.move(to: CGPoint(x: x + 64, y: y))
                cg.addLine(to: CGPoint(x: x + 32, y: y + 64))
            }
        }
        cg.strokePath()
    }

    private func alpineFalls(at along: Double, side: Double) -> Bool {
        let right = lane.frame(at: along).right
        return simd_dot(shade.away, SIMD2(Float(right.x * -side), Float(right.y * -side))) > 0.1
    }

    func alpineStoneWall(from: Double, to: Double, side: Double, offset: Double = 10.15, taper: Double = 15, filled: Bool = true, _ height: @escaping (Double) -> Double) {
        let stone = alpineMasonryFinish(), turf = alpineTurfFinish(), s = Float(side)
        nonisolated func tall(_ along: Double) -> Double {
            let share = max(0, min(1, min(along - from, to - along) / taper))
            return filled ? height(along) * share - (1 - share) * 0.7 : height(along)
        }
        alpineCourse(stone, from: from, to: to, step: 2) { mesh, frames in
            for index in 0..<(frames.count - 1) {
                let one = frames[index], two = frames[index + 1], long = Float(two.along - one.along)
                func post(_ frame: RaceLane.Frame, _ level: Double) -> SIMD3<Float> { frame.point(side * (offset + level * 0.07), Float(level)) }
                let p = Float(one.along)
                let a = post(one, -0.5), b = post(two, -0.5), c = post(two, tall(two.along)), d = post(one, tall(one.along))
                let na = simd_normalize(SIMD3<Float>(Float(-one.right.x) * s, 0.07, Float(-one.right.y) * s))
                let first = UInt32(mesh.positions.count)
                mesh.vertex(a, na, [p, -0.5])
                mesh.vertex(b, na, [p + long, -0.5])
                mesh.vertex(c, na, [p + long, Float(tall(two.along))])
                mesh.vertex(d, na, [p, Float(tall(one.along))])
                if !filled {
                    let deep = SIMD3<Float>(Float(one.right.x), 0, Float(one.right.y)) * s * 0.42, start = UInt32(mesh.positions.count)
                    for (spot, across, up) in [(a, p, Float(-0.5)), (b, p + long, -0.5), (c, p + long, Float(tall(two.along))), (d, p, Float(tall(one.along)))] { mesh.vertex(spot + deep, -na, [across, up]) }
                    for face in side > 0 ? [(0, 2, 1), (0, 3, 2)] : [(0, 1, 2), (0, 2, 3)] as [(UInt32, UInt32, UInt32)] { mesh.triangle(start + face.0, start + face.1, start + face.2) }
                }
                if side > 0 {
                    mesh.triangle(first, first + 1, first + 2)
                    mesh.triangle(first, first + 2, first + 3)
                } else {
                    mesh.triangle(first, first + 2, first + 1)
                    mesh.triangle(first, first + 3, first + 2)
                }
            }
        }
        let stones = max(1, Int((to - from) / 1.1))
        for index in 0..<stones {
            let along = from + (Double(index) + 0.5) * (to - from) / Double(stones), frame = lane.frame(at: along), level = tall(along), slant = Float(atan((tall(along + 0.4) - tall(along - 0.4)) / 0.8 + frame.grade))
            alpinePaint(.stone, at: frame.plan(side * offset), reach: .distant) { mesh in
                mesh.box(frame.local(side * (offset + level * 0.07 + 0.20), Float(level) + 0.075).tipped(-slant), size: [0.56, 0.17, Float((to - from) / Double(stones)) - 0.025], bevel: 0.03, base: true)
            }
        }
        if !filled {
            shadeAlong(from: from, to: to, side: side, offset: offset + 0.25, height: height((from + to) / 2), width: 0.5)
            featureCount += 1
            return
        }
        for index in 1..<max(2, Int((to - from) / 12.5)) {
            let along = from + Double(index) * 12.5, level = Float(tall(along)) - 0.42, frame = lane.frame(at: along)
            guard level > 0.9, along < to - taper else { continue }
            let rib = frame.local(side * (offset + 0.04), 0)
            alpineMass(stone, along: along) { mesh in
                mesh.box(rib.moved(0, level / 2 - 0.3, 0), size: [0.78, level + 0.6, 1.25])
                mesh.box(rib.moved(0, level * 0.22 - 0.3, 0), size: [0.96, level * 0.44 + 0.6, 1.45])
            }
            alpinePaint(.stone, at: frame.position, reach: .distant) { $0.box(rib.moved(0, level + 0.07, 0), size: [0.92, 0.15, 1.42], bevel: 0.03, base: true) }
            guard index % 3 == 2 else { continue }
            let hole = lane.frame(at: along + 6.2).local(side * (offset - 0.012), 0)
            alpinePaint(.dark, at: frame.position, reach: .distant) { $0.box(hole.moved(0, 0.95, 0), size: [0.05, 0.62, 0.72], base: true) }
            alpinePaint(.stone, at: frame.position, reach: .distant) { mesh in
                mesh.box(hole.moved(0, 1.36, 0), size: [0.20, 0.22, 1.2], bevel: 0.03, base: true)
                for z: Float in [-0.47, 0.47] { mesh.box(hole.moved(0, 0.92, z), size: [0.16, 0.72, 0.22], bevel: 0.03, base: true) }
                mesh.box(hole.moved(-s * 0.06, 0.56, 0), size: [0.36, 0.12, 0.9], bevel: 0.03, base: true)
            }
            draw(alpineFlowing("wet", mark: Self.alpineGlow, power: 1, pace: 0, color: [0.030, 0.034, 0.036]), along: along, reach: .distant) { mesh in
                let inner = hole.moved(-s * 0.03, 0, 0), first = mesh.vertex(inner.point(0, -0.8, -1.0), -inner.right * s, [0, 0], [0, 0.85])
                mesh.vertex(inner.point(0, -0.8, 1.0), -inner.right * s, [1, 0], [0, 0.85])
                mesh.vertex(inner.point(0, 1.5, 1.0), -inner.right * s, [1, 1], [0, 0.85])
                mesh.vertex(inner.point(0, 1.5, -1.0), -inner.right * s, [0, 1], [0, 0.85])
                mesh.triangle(first, first + 1, first + 2)
                mesh.triangle(first, first + 2, first + 3)
            }
        }
        let benches = max(1, Int((to - from) / 2))
        for index in 0..<benches {
            let one = from + (to - from) * Double(index) / Double(benches), two = from + (to - from) * Double(index + 1) / Double(benches)
            func lip(_ along: Double) -> (SIMD3<Float>, SIMD3<Float>) {
                let frame = self.lane.frame(at: along), level = tall(along), edge = offset + level * 0.07 + 0.3
                let back = self.alpineBank(along, side, from: edge + 0.5, atLeast: level) ?? (offset: edge + 4, height: level * 0.4)
                return (frame.point(side * edge, Float(level) + 0.03), frame.point(side * back.offset, Float(back.height) - 0.08))
            }
            let (a, d) = lip(one), (b, c) = lip(two)
            alpineMass(turf, along: (one + two) / 2) { self.alpineStrip(&$0, a, b, c, d, side) }
        }
        if alpineFalls(at: (from + to) / 2, side: side) { shadeAlong(from: from, to: to, side: side, offset: offset + 0.25, height: height((from + to) / 2), width: 0.5) }
        featureCount += 1
    }

    static let alpinePebble = alpineBall(2)
    static let alpineGrit = alpineBall(1)

    private static func alpineBall(_ depth: Int) -> RaceKitMesh {
        var mesh = RaceKitMesh()
        let corners: [SIMD3<Float>] = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]
        func split(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ depth: Int) {
            if depth == 0 {
                let first = mesh.vertex(a, a, .zero)
                mesh.vertex(b, b, .zero)
                mesh.vertex(c, c, .zero)
                mesh.triangle(first, first + 1, first + 2)
                return
            }
            let p = simd_normalize(a + b), q = simd_normalize(b + c), r = simd_normalize(c + a)
            split(a, p, r, depth - 1)
            split(p, b, q, depth - 1)
            split(r, q, c, depth - 1)
            split(p, q, r, depth - 1)
        }
        for (a, b, c) in [(2, 4, 0), (2, 0, 5), (2, 5, 1), (2, 1, 4), (3, 0, 4), (3, 5, 0), (3, 1, 5), (3, 4, 1)] { split(corners[a], corners[b], corners[c], depth) }
        return mesh
    }

    func alpineBoulder(at spot: SIMD2<Double>, size: SIMD3<Float>, seed: Int, sink: Float = 0.3, base: Float? = nil) {
        var dice = RaceDice(seed &* 13 &+ 5)
        var cuts = [(SIMD3<Float>, Float)]()
        for _ in 0..<9 {
            let way = simd_normalize(SIMD3<Float>(dice.float(-1, 1), dice.float(-0.6, 1), dice.float(-1, 1)) + [0.001, 0, 0])
            cuts.append((way, dice.float(0.52, 0.86)))
        }
        let origin = base.map { flat(spot, height: $0) } ?? onGround(spot, ground, height: 0), frame = RaceFrame(origin: origin + [0, size.y * (0.5 - sink), 0], yaw: dice.float(0, 6))
        let ball = max(size.x, size.z) < 1.3 ? Self.alpineGrit : Self.alpinePebble
        alpineMass(alpineRockFinish(), at: spot) { mesh in
            for face in stride(from: 0, to: ball.indices.count, by: 3) {
                var p = [SIMD3<Float>]()
                for corner in 0..<3 {
                    let way = ball.positions[Int(ball.indices[face + corner])]
                    var out: Float = 1
                    for (normal, limit) in cuts { out = min(out, limit / max(0.05, simd_dot(way, normal)) > 0 && simd_dot(way, normal) > 0.05 ? limit / simd_dot(way, normal) : 1) }
                    let rough = 1 + Float(RaceNoise.value(Double(way.x * 2 + way.y) + Double(seed), Double(way.z * 2 - way.y), seed: 7)) * 0.07
                    let local = way * out * rough * size / 2
                    p.append(frame.point(local.x, local.y, local.z))
                }
                let n = simd_cross(p[1] - p[0], p[2] - p[0])
                guard simd_length_squared(n) > 1e-9 else { continue }
                let normal = simd_normalize(n)
                func uv(_ q: SIMD3<Float>) -> SIMD2<Float> { abs(normal.y) > 0.7 ? [q.x / 6, q.z / 6] : [(q.x + q.z) / 6, q.y / 6] }
                let first = mesh.vertex(p[0], normal, uv(p[0]))
                mesh.vertex(p[1], normal, uv(p[1]))
                mesh.vertex(p[2], normal, uv(p[2]))
                mesh.triangle(first, first + 1, first + 2)
            }
        }
        shade.cast(.shrub, at: spot, width: Double(max(size.x, size.z)) * 1.05, height: Double(size.y * (1 - sink)) * 1.1, strength: 0.85)
        shade.contact(spot, radius: Double(max(size.x, size.z)) * 0.72, strength: 0.6)
    }
}

extension RaceStage {
    @discardableResult func alpineCliff(from: Double, to: Double, search: ClosedRange<Double>, turned: Bool = false, notch: Double = -9_999, seed: Int) -> [(SIMD2<Double>, SIMD2<Double>)] {
        let count = Int((to - from) / 1.1)
        guard count > 2 else { return [] }
        func plan(_ x: Double, _ y: Double) -> SIMD2<Double> { turned ? SIMD2(y, x) : SIMD2(x, y) }
        var edge = (0...count).map { index -> SIMD2<Double> in
            let x = from + (to - from) * Double(index) / Double(count)
            var best = 0.0, y = (search.lowerBound + search.upperBound) / 2
            for spot in stride(from: search.lowerBound, through: search.upperBound, by: 0.5) {
                let fall = ground.height(at: plan(x, spot + 1.5)) - ground.height(at: plan(x, spot - 1.5))
                if fall > best { best = fall; y = spot }
            }
            return plan(x, y)
        }
        for _ in 0..<3 { edge = edge.indices.map { (edge[max(0, $0 - 1)] + edge[$0] * 2 + edge[min(count, $0 + 1)]) / 4 } }
        let toward = plan(0, -1)
        var run = 400.0
        let columns = edge.indices.map { index -> AlpineColumn in
            let way = simd_normalize(edge[min(count, index + 2)] - edge[max(0, index - 2)])
            var out = SIMD2(way.y, -way.x)
            if simd_dot(out, toward) < 0 { out = -out }
            if index > 0 { run += simd_distance(edge[index], edge[index - 1]) }
            let spot = edge[index], low = ground.height(at: spot + out * 4.8) - 0.8, high = ground.height(at: spot - out * 4) + 0.3 + 1.1 * RaceNoise.value(run / 3.4, 7, seed: seed + 3) + 2.6 * RaceNoise.value(run / 15, 3, seed: seed + 5)
            let calm = exp(-pow(((turned ? spot.y : spot.x) - notch) / 5.5, 4)), fade = min(1, Double(min(index, count - index)) / 9) * (1 - 0.72 * calm), rear = spot - out * 4.6
            return AlpineColumn(run: run, low: low, high: max(low + 0.1, high), fade: fade, place: { level, push in
                let t = (level - low) / max(0.5, high - low), away = (1 - t) * 2.8 + 1.5 - (1 - fade) * 1.4 + push * (t > 0.97 ? 0.5 : 1)
                return self.flat(spot + out * away, height: Float(level))
            }, back: flat(rear, height: Float(ground.height(at: rear)) + 0.02))
        }
        alpineCrag(columns, seed: seed, rows: 16, depth: 1.15, grown: 0.8)
        var dice = RaceDice(seed &* 17)
        let sides = edge.indices.map { index -> SIMD2<Double> in
            let way = simd_normalize(edge[min(count, index + 2)] - edge[max(0, index - 2)]), out = SIMD2(way.y, -way.x)
            return simd_dot(out, toward) < 0 ? -out : out
        }
        for index in stride(from: 4, to: count - 3, by: 1) where dice.roll() < 0.75 {
            let out = sides[index]
            let far = dice.roll(4.2, 9.5), size = dice.float(0.4, far < 6.5 ? 2.0 : 1.1), spot = edge[index] + out * far
            guard lane.locate(spot).distance > 11.5 + Double(size) * 0.7 else { continue }
            alpineBoulder(at: spot, size: [size * dice.float(0.9, 1.5), size * dice.float(0.6, 0.95), size * dice.float(0.8, 1.2)], seed: seed * 100 + index)
            shade.soil(spot, radius: Double(size) * 1.6 + 0.8, strength: 0.8, verge: true)
        }
        featureCount += 1
        return Array(zip(edge, sides))
    }
}
