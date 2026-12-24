import RealityKit
import UIKit
import simd

extension RaceStage {
    static let coastIslets: [(spot: SIMD2<Double>, radius: Double)] = [
        (SIMD2(452, -292), 27), (SIMD2(300, 238), 25), (SIMD2(-36, 262), 14), (SIMD2(-182, 184), 15), (SIMD2(-352, -22), 12)]

    func buildCoastSky() throws {
        guard var material = RaceCoastSurfaces.graph("Dome") as? ShaderGraphMaterial,
              let sky = RaceTextures.load("coast_sky.jpg"), let band = RaceTextures.load("coast_sky_near.jpg") else { return }
        RaceSurfaces.set(&material, ["Sky": .textureResource(sky), "Band": .textureResource(band), "Gain": .float(1.12), "Sun": .simd3Float(simd_normalize(atmosphere.sunDirection))])
        material.faceCulling = .none
        material.writesDepth = false
        var mesh = RaceKitMesh()
        let low = -2.7, high = 90.0, radius = 1_640.0, bandLow = -0.8, bandHigh = 21.7, columns = 30, rows = 34
        for quarter in 0..<4 {
            let first = mesh.positions.count
            mesh.patch(columns: columns, rows: rows) { column, row in
                let part = Double(column) / Double(columns), u = (part + Double(quarter)) / 4, t = Double(row) / Double(rows), rise = low + (high - low) * pow(t, 1.8)
                let azimuth = (180 - 360 * (u - 0.5)) * .pi / 180, lift = rise * .pi / 180
                let point = SIMD3<Float>(Float(sin(azimuth) * cos(lift) * radius), Float(sin(lift) * radius), Float(cos(azimuth) * cos(lift) * radius))
                return (point, [Float(u), Float((rise + 5.625) / 95.625)])
            }
            for index in 0...rows {
                let rise = low + (high - low) * pow(Double(index) / Double(rows), 1.8), share = min(0.9985, max(0.0015, (rise - bandLow) / (bandHigh - bandLow)))
                for column in 0...columns {
                    let part = min(0.99976, max(0.00024, Double(column) / Double(columns)))
                    mesh.extras[first + index * (columns + 1) + column] = [Float(part), Float((share + Double(3 - quarter)) / 4)]
                }
            }
        }
        let finish = RaceFinish(name: "coast.sky", material: material, layered: true)
        try fix(mesh, finish)
    }

    private func seaDepth(_ spot: SIMD2<Double>) -> Double {
        let drop = RaceCoastLand.level - ground.height(at: spot)
        var fall = min(4, drop > 0 ? drop * 2.9 : drop)
        for islet in Self.coastIslets { fall = min(fall, (simd_distance(spot, islet.spot) - islet.radius) * 0.20) }
        return fall
    }

    func buildCoastSea() throws {
        let level = RaceCoastLand.level, unit = 3.0, block = 32
        let low = ground.minimum - 150, high = ground.maximum + 150
        var mesh = RaceKitMesh()
        func tile(_ x: Int, _ y: Int, _ size: Int) {
            let corner = low + SIMD2(Double(x), Double(y)) * unit, side = Double(size) * unit
            let probes = [SIMD2(0.0, 0.0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1), SIMD2(0.5, 0.5)].map { seaDepth(corner + $0 * side) }
            let deepest = probes.max() ?? 0, shallowest = probes.min() ?? 0
            if size <= 2, deepest < -0.45 { return }
            if size > 1, size > 4 || (shallowest < 2.6 && deepest > -1.4) || (size > 2 && deepest - shallowest > 1.2) {
                let centre = lane.locate(corner + side / 2)
                if size > 4, centre.lateral < 0, centre.distance > side { return }
                let half = size / 2
                for (dx, dy) in [(0, 0), (half, 0), (0, half), (half, half)] { tile(x + dx, y + dy, half) }
                return
            }
            let first = UInt32(mesh.positions.count)
            for (index, step) in [SIMD2(0.0, 0.0), SIMD2(0, 1), SIMD2(1, 1), SIMD2(1, 0)].enumerated() {
                let spot = corner + step * side
                mesh.vertex(flat(spot, height: Float(level)), [0, 1, 0], [Float(spot.x), Float(spot.y)], [Float(probes[[0, 3, 2, 1][index]]), 0])
            }
            mesh.triangle(first, first + 1, first + 2)
            mesh.triangle(first, first + 2, first + 3)
        }
        let across = Int(((high.x - low.x) / unit / Double(block)).rounded(.up)), down = Int(((high.y - low.y) / unit / Double(block)).rounded(.up))
        for row in 0..<down { for column in 0..<across { tile(column * block, row * block, block) } }
        let a = low, b = low + SIMD2(Double(across), Double(down)) * unit * Double(block), far = 2_600.0
        for (x0, y0, x1, y1) in [(-far, -far, far, a.y), (-far, b.y, far, far), (-far, a.y, a.x, b.y), (b.x, a.y, far, b.y)] {
            let first = UInt32(mesh.positions.count)
            for spot in [SIMD2(x0, y0), SIMD2(x0, y1), SIMD2(x1, y1), SIMD2(x1, y0)] { mesh.vertex(flat(spot, height: Float(level)), [0, 1, 0], [Float(spot.x), Float(spot.y)], [4, 0]) }
            mesh.triangle(first, first + 1, first + 2)
            mesh.triangle(first, first + 2, first + 3)
        }
        try fix(mesh, waterFinish("Sea", "water"))
        try buildSwash()
    }

    private func waterFinish(_ graph: String, _ name: String) -> RaceFinish {
        finish(name, layered: true) {
            if var material = RaceCoastSurfaces.graph(graph) as? ShaderGraphMaterial, let waves = RaceTextures.load("coast_waves.jpg", raw: true) {
                RaceSurfaces.set(&material, ["Waves": .textureResource(waves), "Sun": .simd3Float(simd_normalize(atmosphere.sunDirection))])
                if graph == "Shore" { material.writesDepth = false }
                return material
            }
            var plain = RaceSurfaces.solid(UIColor(red: 0.03, green: 0.19, blue: 0.27, alpha: 1), metallic: 0.5, roughness: 0.14)
            plain.clearcoat = .init(floatLiteral: 1)
            return plain
        }
    }

    private func buildSwash() throws {
        let level = RaceCoastLand.level, cell = 3.0, low = ground.minimum - ground.reach
        for (from, to) in [(322.0, 560.0)] {
            var mesh = RaceKitMesh(), slots = [SIMD2<Int>: UInt32](), seen = Set<SIMD2<Int>>()
            func corner(_ x: Int, _ y: Int) -> UInt32 {
                let key = SIMD2(x, y)
                if let known = slots[key] { return known }
                let spot = low + SIMD2(Double(x), Double(y)) * cell, height = ground.height(at: spot), along = lane.locate(spot).along
                let ends = RaceTerrain.smoothstep(from, from + 22, along) * (1 - RaceTerrain.smoothstep(to - 26, to, along))
                let slot = mesh.vertex(flat(spot, height: Float(height) + 0.07), [0, 1, 0], [Float(spot.x), Float(spot.y)], [Float(height - level), Float(ends)])
                slots[key] = slot
                return slot
            }
            for along in stride(from: from, to: to, by: 2) {
                let frame = lane.frame(at: along)
                for lateral in stride(from: 24.0, to: 62, by: 1.5) {
                    let place = (frame.plan(lateral) - low) / cell, key = SIMD2(Int(place.x.rounded(.down)), Int(place.y.rounded(.down)))
                    guard seen.insert(key).inserted else { continue }
                    let heights = [SIMD2(0, 0), SIMD2(0, 1), SIMD2(1, 1), SIMD2(1, 0)].map { ground.height(at: low + SIMD2(Double(key.x + $0.x), Double(key.y + $0.y)) * cell) - level }
                    guard heights.min()! < 1.0, heights.max()! > -0.35 else { continue }
                    let a = corner(key.x, key.y), b = corner(key.x, key.y + 1), c = corner(key.x + 1, key.y + 1), d = corner(key.x + 1, key.y)
                    mesh.triangle(a, b, c)
                    mesh.triangle(a, c, d)
                }
            }
            try fix(mesh, waterFinish("Shore", "coast.swash"))
        }
    }

    private typealias Headland = (from: Double, to: Double, radius: Double, deep: Double, height: Double, seed: Int)

    private static let coastHeadlands: [Headland] = [
        (60, 136, 620, 260, 84, 3), (122, 222, 900, 300, 158, 8), (198, 276, 720, 240, 98, 15), (30, 78, 1_060, 240, 118, 21), (330, 372, 1_240, 200, 74, 27), (262, 296, 1_280, 180, 58, 33)]

    private static let coastTowns: [(range: Int, at: Double, wide: Double, rows: Int, seed: Int, church: Double)] = [
        (0, 0.44, 190, 6, 5, 0.36), (1, 0.30, 230, 6, 9, 0.62), (1, 0.72, 170, 5, 13, 0.30), (2, 0.55, 200, 6, 17, 0.5)]

    private func headland(_ index: Int, _ u: Double, _ v: Double) -> SIMD3<Float> {
        let range = Self.coastHeadlands[index]
        let middle = (ground.minimum + ground.maximum) / 2, angle = (range.from + (range.to - range.from) * u) * .pi / 180
        let ends = sin(min(1, min(u, 1 - u) * 4.2) * .pi / 2)
        let bay = RaceNoise.layered(angle * 7, 1.3, octaves: 3, seed: range.seed) * 74
        let spot = middle + SIMD2(cos(angle), sin(angle)) * (range.radius + bay + (1 - ends) * range.deep * 0.4 + range.deep * v)
        let crag = 1 - abs(RaceNoise.layered(spot.x / 150, spot.y / 150, octaves: 4, seed: range.seed + 2)) * 1.7
        let massif = 0.52 + 0.62 * RaceNoise.layered(angle * 4.2, 5, octaves: 3, seed: range.seed + 5)
        let profile = sin(min(1, v * 1.18) * .pi / 2)
        var rise = range.height * ends * max(0.06, massif) * profile * (0.55 + 0.45 * max(0, crag)) + max(0, crag - 0.4) * 11 * min(1, v * 4) * ends
        for town in Self.coastTowns where town.range == index {
            let across = abs(u - town.at) * (range.to - range.from) * .pi / 180 * range.radius, share = 1 - RaceTerrain.smoothstep(town.wide * 0.36, town.wide * 0.5 + 60, across)
            rise += (max(rise, min(range.deep * v / 12, Double(town.rows)) * 7 + 1.5) - rise) * share
        }
        return flat(spot, height: v <= 0 ? -5 : Float(rise + 1.0 * min(1, v * 8) - (1 - ends) * 9 - 1.6))
    }

    func buildHeadlands(_ rocks: RaceCoastRocks) throws {
        for (index, range) in Self.coastHeadlands.enumerated() {
            let columns = Int((range.to - range.from) * 1.5), rows = 18
            draw(groundFinish(), along: 0, reach: .always) { mesh in
                mesh.patch(columns: columns, rows: rows) { (headland(index, Double($0) / Double(columns), pow(Double($1) / Double(rows), 1.35)), .zero) }
            }
        }
        for town in Self.coastTowns { harbourTown(on: Self.coastHeadlands[town.range], at: town.at, wide: town.wide, rows: town.rows, seed: town.seed, church: town.church, rocks: rocks) }
    }

    private func harbourTown(on range: Headland, at u: Double, wide: Double, rows: Int, seed: Int, church: Double, rocks: RaceCoastRocks) {
        let middle = (ground.minimum + ground.maximum) / 2, angle = (range.from + (range.to - range.from) * u) * .pi / 180
        let out = SIMD2(cos(angle), sin(angle)), bay = RaceNoise.layered(angle * 7, 1.3, octaves: 3, seed: range.seed) * 74
        let front = middle + out * (range.radius + bay - 6), yaw = Float(atan2(-out.x, -out.y))
        let base = RaceFrame(origin: flat(front, height: Float(RaceCoastLand.level)), yaw: yaw), half = Float(wide) / 2, step: Float = 7.0, deep: Float = 12.0
        var dice = RaceDice(seed * 91)
        func bow(_ x: Float) -> Float { -(x / half) * (x / half) * 26 }
        func reach(_ row: Int) -> Float { half * (1 - pow(Float(row) / Float(rows), 1.6) * 0.62) }
        trim(along: 0, reach: .always) { mesh in
            for row in 0..<rows {
                let floor = 2.6 + Float(row) * step, back = -Float(row) * deep, wide = reach(row), shift = (Float(row % 3) - 1) * 7
                var x = -wide
                while x < wide {
                    let long = min(14, wide - x + 0.01), low = row == 0 ? Float(-3) : floor - step - 1.5, z = back + bow(x + shift), next = back + bow(x + long + shift)
                    mesh.paved(base.point(x + shift, low, z + 1.6), base.point(x + long + shift, low, next + 1.6), base.point(x + long + shift, floor, next + 1.6), base.point(x + shift, floor, z + 1.6),
                               cell: .rubble, metres: [14, 7], light: (0.30, 0.50))
                    mesh.sheet(base.point(x + shift, floor, z + 1.6), base.point(x + long + shift, floor, next + 1.6), base.point(x + long + shift, floor, next - deep), base.point(x + shift, floor, z - deep), tile: RaceCoastCell.pavers.tile, light: SIMD4(repeating: 0.62), normal: [0, 1, 0])
                    x += long
                }
                x = -wide + dice.float(0, 4)
                while x < wide - 6 {
                    let size = dice.float(6.5, 11.5)
                    if dice.roll() < 0.10 + Double(row) * 0.035 { x += size * 0.9; continue }
                    let tall = dice.float(5.5, 7.6) + (dice.roll() < 0.35 ? 3.0 : 0), place = base.moved(x + size / 2 + shift, floor, back + bow(x + size / 2 + shift) - 3.4)
                    let tone = RaceCoastTone.walls[dice.pick(12)], depth: Float = 6.4
                    for (turn, away, across) in [(Float(0), depth / 2, size), (.pi / 2, size / 2, depth), (-.pi / 2, size / 2, depth)] {
                        let side = place.turned(turn), light: Float = turn == 0 ? 0.66 : 0.52
                        mesh.paved(side.point(-across / 2, 0, away), side.point(across / 2, 0, away), side.point(across / 2, tall, away), side.point(-across / 2, tall, away),
                                   cell: turn == 0 ? [.shuttersGreen, .stoneWindow, .shuttersShut, .smallWindows][dice.pick(4)] : .smallWindows, metres: [3.6, 3.2], tone: tone, light: (light * 0.62, light))
                    }
                    if dice.roll() < 0.74 {
                        mesh.coat(.terracotta, light: 0.66) { mesh in
                            for turn in [Float(0), .pi] {
                                let side = place.turned(turn)
                                mesh.quad(side.point(-size / 2 - 0.3, tall - 0.1, depth / 2 + 0.4), side.point(size / 2 + 0.3, tall - 0.1, depth / 2 + 0.4), side.point(size / 2 + 0.3, tall + 1.7, 0), side.point(-size / 2 - 0.3, tall + 1.7, 0))
                            }
                        }
                        mesh.coat(.plaster, tone: tone, light: 0.8) { mesh in
                            for way: Float in [-1, 1] {
                                let a = place.point(way * size / 2, tall, depth / 2 * way), b = place.point(way * size / 2, tall, -depth / 2 * way)
                                mesh.quad(b, a, place.point(way * size / 2, tall + 1.6, 0), place.point(way * size / 2, tall + 1.6, 0))
                            }
                        }
                    } else {
                        mesh.coat(.plaster, tone: tone, light: 0.72) { $0.box(place.moved(0, tall + 0.2, 0), size: [size, 0.7, depth]) }
                    }
                    x += size
                }
            }
            mesh.clad(.quay, metres: [30, 5]) { $0.box(base.moved(half * 0.62, 0.4, 24), size: [half * 0.9, 5.0, 5]) }
            mesh.clad(.quay, metres: [30, 5]) { $0.box(base.moved(half * 1.05, 0.4, 14), size: [6, 5.0, 25]) }
            mesh.coat(.white) { $0.lathe(base.moved(half * 0.20, 2.6, 24), profile: [[1.7, 0], [1.2, 7.5], [1.9, 7.6], [1.9, 8.1], [0.9, 8.2], [0.9, 10], [0.05, 11.5]], sides: 10) }
            let tower = base.moved(Float(church - 0.5) * half, 2.6 + step * 2, -deep * 2 + bow(Float(church - 0.5) * half) - 5)
            for turn in 0..<4 {
                let side = tower.turned(Float(turn) * .pi / 2)
                mesh.paved(side.point(-3, 0, 3), side.point(3, 0, 3), side.point(3, 17, 3), side.point(-3, 17, 3), cell: .plaster, metres: [6, 6], tone: .lime, light: (0.62, 0.95))
                mesh.sheet(side.point(-3, 17, 3), side.point(3, 17, 3), side.point(3, 23, 3), side.point(-3, 23, 3), tile: RaceCoastCell.belfry.tile, tone: .lime)
            }
            mesh.coat(.terracotta) { $0.lathe(tower.moved(0, 23, 0), profile: [[3.9, 0], [2.4, 2.2], [0.1, 6]], sides: 8) }
        }
        draw(floraFinish(), along: 0, reach: .always) { mesh in
            func tree(_ x: Float, _ y: Float, _ z: Float, _ size: Float) {
                let kind: RaceCoastPlant = dice.roll() < 0.35 ? .cypress : (dice.roll() < 0.5 ? .pine : .olive), slim: Float = kind == .cypress ? 0.42 : 1.25
                for turn in [Float(0.35), -0.55] {
                    let way = base.right * cos(turn) + base.forward * sin(turn)
                    mesh.card(base.point(x, y - 0.6, z), right: way * size * slim, height: size, tile: kind.tile, sway: 0, depth: 0.12)
                }
            }
            for row in 0..<rows {
                let floor = 2.6 + Float(row) * step, wide = reach(row), shift = (Float(row % 3) - 1) * 7
                for _ in 0..<13 {
                    let x = dice.float(-wide, wide) + shift
                    tree(x, floor, -Float(row) * deep + bow(x) + dice.float(-9.5, -7.4), dice.float(6, 9.5))
                }
                for side: Float in [-1, 1] {
                    for index in 0..<6 {
                        let x = side * (wide + Float(index) * 3.4 + dice.float(0, 2)) + shift
                        tree(x, floor - 3.2, -Float(row) * deep + bow(x) + dice.float(-6, 1), dice.float(7, 11))
                    }
                }
            }
            for index in 0..<Int(wide / 3.6) { let x = -half + Float(index) * 3.6 + dice.float(-1, 1); tree(x * 0.7, 2.6 + Float(rows - 1) * step + 2, -Float(rows) * deep - 2 + bow(x), dice.float(8, 12)) }
        }
        for index in 0..<7 {
            let x = half * (0.28 + Float(index) * 0.09), spot = base.point(x, 0, 14 + Float(index % 2) * 3)
            moor(index % 2 == 0 ? Self.coastSloop : Self.coastTrawler, at: SIMD2(Double(spot.x), Double(spot.z)), yaw: yaw + Float(index) * 0.5, scale: 1.1, together: true)
        }
        for index in 0..<10 {
            let x = (Float(index) - 4.5) * Float(wide) / 9 * 1.12 + dice.float(-3, 3), spot = base.point(x, 0, 4 + bow(x) + dice.float(-1, 2))
            rocks.boulder(at: SIMD3(spot.x, Float(RaceCoastLand.level), spot.z), size: [dice.float(5, 11), dice.float(3, 7), dice.float(5, 9)], seed: seed * 40 + index, far: true)
        }
    }

    func lighthouse(at spot: SIMD2<Double>, base: Float) {
        let frame = RaceFrame(origin: flat(spot, height: base), yaw: 0.6)
        trim(along: 0, reach: .always) { mesh in
            for band in 0..<5 {
                let y0 = Float(band) * 4.2, y1 = y0 + 4.2
                func wide(_ y: Float) -> Float { 3.1 - y * 0.062 }
                mesh.coat(band.isMultiple(of: 2) ? .white : .red) { $0.lathe(frame, profile: [[wide(y0), y0], [wide(y1), y1]], sides: 18) }
            }
            mesh.coat(.stone) { $0.lathe(frame, profile: [[4.4, -2], [4.4, 0.5], [3.1, 0.5]], sides: 18) }
            mesh.coat(.white) { $0.lathe(frame, profile: [[1.8, 20.6], [2.9, 21.3], [2.9, 21.6], [1.6, 21.6]], sides: 18) }
            mesh.coat(.glass) { $0.lathe(frame, profile: [[1.45, 21.6], [1.45, 24.0]], sides: 12) }
            mesh.coat(.lantern) { $0.lathe(frame, profile: [[0.6, 21.8], [0.75, 22.8], [0.6, 23.8]], sides: 8) }
            mesh.coat(.red) { $0.lathe(frame, profile: [[1.9, 24.0], [1.75, 24.4], [0.2, 25.8], [0.05, 27.2]], sides: 14) }
            mesh.coat(.dark) { mesh in
                for side in 0..<14 {
                    let angle = Float(side) / 14 * 2 * .pi, p = frame.point(cos(angle) * 2.8, 21.6, sin(angle) * 2.8)
                    mesh.tube(p, p + [0, 1.05, 0], radius: 0.035, sides: 4)
                }
                mesh.lathe(frame, profile: [[2.76, 22.62], [2.84, 22.68], [2.76, 22.74]], sides: 14)
            }
            let hut = frame.moved(7.5, 1.7, 1.5)
            mesh.coat(.plaster, tone: .lime) { $0.box(hut, size: [6.5, 3.8, 5]) }
            mesh.coat(.terracotta) { $0.box(hut.moved(0, 2.1, 0), size: [7.1, 0.5, 5.6]) }
        }
    }

    func sail(at spot: SIMD2<Double>, yaw: Float, scale: Float = 1, tone: RaceCoastTone = .snow, heel: Float = 0.10) {
        let frame = RaceFrame(origin: flat(spot, height: Float(RaceCoastLand.level)), yaw: yaw)
        var body = RaceKitMesh()
        RaceCoastHull.build(&body, length: 11, beam: 3.2, height: 1.15, tone: tone, stripe: .navy, deck: .teak)
        body.coat(.bone) { $0.box(RaceFrame().moved(0, 1.32, -0.2), size: [1.9, 0.5, 4.2], bevel: 0.15) }
        body.coat(.chrome) { $0.tube([0, 1.1, 0.9], [0, 14.6, 0.75], radius: 0.075, tip: 0.045, sides: 6) }
        body.coat(.chrome) { $0.tube([0, 2.3, 0.8], [0, 2.35, -4.3], radius: 0.06, sides: 5) }
        func bellied(_ mesh: inout RaceKitMesh, _ foot: SIMD3<Float>, _ clew: SIMD3<Float>, _ head: SIMD3<Float>, _ belly: Float) {
            let rows = 7
            for row in 0..<rows {
                let t0 = Float(row) / Float(rows), t1 = Float(row + 1) / Float(rows)
                func at(_ t: Float, _ u: Float) -> SIMD3<Float> {
                    let left = foot + (head - foot) * t, right = clew + (head - clew) * t
                    return left + (right - left) * u + [belly * sin(u * .pi) * (1 - t * 0.55), 0, 0]
                }
                for part in 0..<3 {
                    let u0 = Float(part) / 3, u1 = Float(part + 1) / 3
                    mesh.cloth(at(t0, u0), at(t0, u1), at(t1, u1), at(t1, u0), tile: RaceCoastCell.canvas.part(u0, u1, t0, t1))
                }
            }
        }
        bellied(&body, [0, 2.5, 0.7], [0.35, 2.5, -4.2], [0, 14.3, 0.72], 0.55)
        bellied(&body, [0, 1.4, 5.1], [0.5, 1.7, 0.6], [0, 12.6, 0.9], 0.5)
        var matrix = frame.matrix * simd_float4x4(simd_quatf(angle: heel, axis: [0, 0, 1]))
        for column in 0..<3 { matrix[column] *= scale }
        trim(along: 0, reach: .always) { $0.append(body, matrix) }
    }

    func gulls(at spot: SIMD2<Double>, height: Float, count: Int, seed: Int) {
        let feather = finish("coast.gulls", cards: true) {
            let white = RaceTextures.draw("coast.white", width: 4, height: 4) { cg, rect in
                UIColor.white.setFill()
                cg.fill(rect)
            }
            return RaceSurfaces.cards(white, tint: [0.62, 0.61, 0.60], through: [0.25, 0.20, 0.14], sun: atmosphere.sunDirection, cut: 0.1, bob: 0.42, pace: 1.7)
        }
        var dice = RaceDice(seed)
        draw(feather, at: spot, reach: .distant) { mesh in
            for _ in 0..<count {
                let origin = flat(spot + SIMD2(dice.roll(-26, 26), dice.roll(-26, 26)), height: height + dice.float(-4, 7))
                let frame = RaceFrame(origin: origin, yaw: dice.float(0, 6.28)), depth = dice.float(0.75, 1), size = dice.float(0.85, 1.15)
                func bird(_ x: Float, _ y: Float, _ z: Float, _ lift: Float) -> UInt32 { mesh.vertex(frame.point(x * size, y * size, z * size), [0, 1, 0], [0.5, 0.5], [lift, depth]) }
                for side: Float in [-1, 1] {
                    let a = bird(0, 0, 0.16, 0), b = bird(0, 0, -0.14, 0), c = bird(side * 0.34, 0.09, 0.12, 0.35), d = bird(side * 0.34, 0.09, -0.10, 0.35), e = bird(side * 0.80, 0.02, -0.12, 1)
                    mesh.triangle(a, b, d)
                    mesh.triangle(a, d, c)
                    mesh.triangle(c, d, e)
                }
                let nose = bird(0, 0.02, 0.34, 0), left = bird(-0.06, 0, 0, 0), right = bird(0.06, 0, 0, 0), tail = bird(0, 0, -0.36, 0)
                mesh.triangle(nose, left, right)
                mesh.triangle(left, tail, right)
            }
        }
    }
}
