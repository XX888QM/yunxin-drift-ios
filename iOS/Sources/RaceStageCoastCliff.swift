import RealityKit
import UIKit
import simd

struct RaceCoastCliff {
    let from: Double
    let to: Double
    private let blocks: [[(end: Double, out: Double, turn: Double, rise: Double)]]

    init(from: Double, to: Double, seed: Int) {
        self.from = from
        self.to = to
        var dice = RaceDice(seed)
        blocks = (0..<3).map { bench in
            var found = [(end: Double, out: Double, turn: Double, rise: Double)](), along = from
            while along < to {
                along += dice.roll(3.0, 9.5) + (bench == 1 ? 1 : 0)
                found.append((along, dice.roll(-0.75, 0.95), dice.roll(-0.13, 0.13), dice.roll(-0.9, 0.9)))
            }
            return found
        }
    }

    private func block(_ bench: Int, _ along: Double) -> (out: Double, rise: Double) {
        let row = blocks[bench], index = row.firstIndex { $0.end > along } ?? row.count - 1
        let start = index == 0 ? from : row[index - 1].end, middle = (start + row[index].end) / 2
        return (row[index].out + (along - middle) * row[index].turn, row[index].rise)
    }

    func ledge(_ along: Double, _ bench: Int, rise: Double) -> (lateral: Double, height: Double) {
        let hit = block(bench, along), tall = rise * [0.34, 0.70, 1.0][bench] + hit.rise * min(1, rise / 8)
        return (12.9 + Double(bench) * 3.1 - hit.out * 0.8 + tall * 0.045, tall)
    }

    static let rows = 20

    func point(_ along: Double, _ row: Int) -> (lateral: Double, height: Double) {
        let ends = min(1, min(along - from, to - along) / 20), rise = RaceCoastLand.cutting(at: along) * max(0, ends)
        if row >= 18 {
            let last = ledge(along, 2, rise: rise)
            return (last.lateral + (row == 18 ? 1.6 : 6.5), last.height + (row == 18 ? 0.35 : -1.2))
        }
        let bench = row / 6, step = row % 6, top = ledge(along, bench, rise: rise)
        let low = bench == 0 ? -0.9 : ledge(along, bench - 1, rise: rise).height
        let t = [0.0, 0.10, 0.40, 0.66, 0.90, 1.0][step]
        let foot = 12.9 + Double(bench) * 3.1 - block(bench, along).out * 0.8
        let split = RaceNoise.value(along / 2.6, Double(row) * 1.7, seed: 31) * 0.34 + RaceNoise.value(along / 6.5, Double(row) * 0.9 + 5, seed: 57) * 0.42
        let crack = pow(max(0, 1 - abs(RaceNoise.value(along / 4.4, Double(bench) * 3 + 0.5, seed: 77)) * 5), 2) * 0.8
        let lip = step == 4 || step == 5 ? -0.38 : (step == 1 ? 0.30 : 0)
        let lateral = foot + (top.lateral - foot) * t + (split + lip + crack) * min(1, rise / 6)
        return (max(11.7, lateral), low + (top.height - low) * t + split * 0.3 * (step == 0 ? 0 : 1))
    }
}

extension RaceStage {
    static let coastCliff = RaceCoastCliff(from: 824, to: 1_132, seed: 1_207)

    func buildCliff(_ rocks: RaceCoastRocks) {
        let cliff = Self.coastCliff, step = 1.0, total = Int((cliff.to - cliff.from) / step), lane = lane, block = 44
        for start in stride(from: 0, to: total, by: block) {
            let count = min(block, total - start), middle = lane.frame(at: cliff.from + Double(start + count / 2) * step).point(-14)
            rocks.add(start / block + 100) { mesh in
                mesh.hide(columns: RaceCoastCliff.rows - 1, rows: count, centre: middle, vary: 0.5, blend: 0.18, open: { column, _, _ in
                    [0.42, 0.52, 0.76, 0.92, 0.95, 1][column % 6] * (column >= 18 ? 1 : 0.62 + 0.38 * Float(column) / 18)
                }) { column, row in
                    let along = cliff.from + Double(start + row) * step, spot = cliff.point(along, column)
                    return lane.frame(at: along).point(-spot.lateral, Float(spot.height))
                }
            }
        }
        var dice = RaceDice(55)
        for along in stride(from: 846.0, to: 1_112, by: 2.4) {
            let bench = dice.pick(3), rise = RaceCoastLand.cutting(at: along), spot = cliff.ledge(along, bench, rise: rise)
            guard dice.roll() < 0.62 else { continue }
            let frame = lane.frame(at: along), size = dice.float(1.1, 2.1), place = frame.plan(-(spot.lateral + dice.roll(0.5, 1.6)))
            let kind: RaceCoastPlant = [.olive, .marram, .olive, .carpet, .broom, .olive, .marram][dice.pick(7)]
            bush(kind, at: place, width: size * 1.2, height: size * (kind == .marram ? 0.75 : 0.95), seed: Int(along * 10), base: Float(frame.height + spot.height) - 0.25, reach: .distant, contact: false)
        }
        for (index, along) in [871.0, 903, 1_037, 1_044, 1_083].enumerated() {
            let rise = RaceCoastLand.cutting(at: along), spot = cliff.ledge(along, 1, rise: rise), frame = lane.frame(at: along)
            let wall = RaceFrame(origin: frame.point(-(spot.lateral - 0.55), Float(spot.height) - 4.2), right: frame.local().forward, forward: frame.local().right)
            climber(on: wall, width: 5.2, height: 4.4, kind: index % 2 == 0 ? .carpet : .oleander, seed: 300 + index)
        }
        for (index, along) in stride(from: 838.0, to: 1_120, by: 5.6).enumerated() where index % 3 != 1 {
            let frame = lane.frame(at: along + dice.roll(-1.5, 1.5)), size = dice.float(0.45, 1.25)
            rocks.boulder(at: frame.point(-dice.roll(11.5, 12.4), -0.1), size: [size * 1.3, size, size * 1.1], seed: 500 + index)
        }
        for index in 0..<64 {
            let along = 830 + Double(index) * 4.7 + dice.roll(-1.5, 1.5), frame = lane.frame(at: along), lateral = 18.5 + dice.roll(0, 12) * dice.roll(), size = dice.float(1.6, 5.4)
            let spot = frame.plan(lateral)
            guard lane.locate(spot).distance > 16 else { continue }
            rocks.boulder(at: flat(spot, height: max(Float(RaceCoastLand.level) - 0.8, Float(ground.height(at: spot)) - 0.3)), size: [size * dice.float(0.9, 1.5), size * dice.float(0.7, 1.2), size * dice.float(0.9, 1.4)], seed: 700 + index)
        }
        for along in stride(from: 846.0, to: 1_110, by: 11) {
            let tall = 3.2 + 2.4 * RaceNoise.value(along / 17, 2.5, seed: 9)
            shadeAlong(from: along, to: along + 11, side: -1, offset: 13.4, height: min(tall, RaceCoastLand.cutting(at: along)), width: 1.6)
        }
    }

    func rockArch(at along: Double, _ rocks: RaceCoastRocks) {
        let track = lane.frame(at: along), frame = track.local(0, 0)
        var dice = RaceDice(4_141)
        rocks.add(at: track.position) { mesh in
            for (index, x) in [Float(-15.2), -11.4, -7.2, -2.6, 2.2, 6.9, 11.2, 14.6].enumerated() {
                let y = 11.2 - 0.024 * x * x, lean = 2 * 0.024 * x, tall = 5.0 + abs(x) * 0.07 + dice.float(-0.4, 0.5)
                let side = frame.moved(x, y + (tall - 5.0) * 0.5, dice.float(-0.8, 0.8))
                var place = side.turned(dice.float(-0.12, 0.12))
                let right = place.right * cos(-lean) + place.up * sin(-lean), up = place.up * cos(-lean) - place.right * sin(-lean)
                place.right = right
                place.up = up
                mesh.crag(place, size: [6.9, tall, 11.5 + dice.float(-1.4, 1.8) + abs(x) * 0.16], seed: 60 + index, detail: 12, cuts: 6, rough: 0.045, keep: 0.74...0.94)
            }
            for index in 0..<16 {
                let x = -12.5 + Float(index) * 1.66 + dice.float(-0.7, 0.7), top = index % 3 != 0, size = dice.float(2.2, 4.8), y = 11.2 - 0.024 * x * x + (top ? dice.float(1.6, 2.8) : dice.float(-1.6, -0.6))
                guard top || abs(x) > 9 else { continue }
                mesh.crag(frame.moved(x, y, dice.float(-5.4, 5.4)).turned(dice.float(0, 3)), size: [size * dice.float(0.9, 1.5), size * dice.float(0.5, 0.8), size * dice.float(0.9, 1.4)], seed: 140 + index, detail: 7, keep: 0.70...0.92)
            }
            for (index, spot) in [(Float(-17.6), Float(-3.6), Float(4.4), Float(17.2)), (-18.4, 4.2, 4.8, 15.0), (-21.5, 0.5, 5.5, 17.6), (-16.2, 7.6, 3.2, 10.6), (-17.0, -8.2, 3.4, 11.8)].enumerated() {
                mesh.pillar(at: frame.point(spot.0, -1.5, spot.1), radius: spot.2, height: spot.3, seed: 80 + index)
            }
            for (index, spot) in [(Float(15.6), Float(-2.6), Float(3.7), Float(20.4)), (16.2, 3.4, 3.9, 18.4), (19.6, 0.4, 3.9, 15.0), (17.0, 7.4, 2.8, 11.6), (18.0, -7.4, 3.0, 12.8), (22.6, 4.2, 2.6, 9.4)].enumerated() {
                mesh.pillar(at: frame.point(spot.0, Float(RaceCoastLand.level - track.height) - 1.6, spot.1), radius: spot.2, height: spot.3, seed: 90 + index)
            }
        }
        for index in 0..<12 {
            let spot = track.plan(19 + dice.roll(0, 9)) + track.forward * dice.roll(-17, 17), size = dice.float(1.8, 4.4)
            rocks.boulder(at: flat(spot, height: Float(RaceCoastLand.level) - 0.4), size: [size * 1.2, size, size], seed: 980 + index)
        }
        shade.prism(track.position, size: SIMD2(40, 13), yaw: atan2(frame.forward.x, frame.forward.z), height: 14.5, base: 9.0, strength: 0.92)
        for (x, z, kind, size) in [(Float(-9), Float(1), RaceCoastPlant.olive, Float(2.6)), (-3, -2, .marram, 1.7), (-5.4, 2.6, .olive, 1.9), (3, 2, .olive, 2.8), (10, -1, .marram, 1.8), (0, 3, .marram, 1.6), (6.4, -3, .oleander, 1.7), (-13, 0, .olive, 3.0)] {
            let height = 11.2 - 0.024 * x * x + 2.0
            draw(floraFinish(), along: along, reach: .distant) { mesh in
                for turn in [Float(0.4), 1.9, 2.7] { mesh.card(frame.point(x, height, z), right: SIMD3(cos(turn), 0, sin(turn)) * size, height: size * 0.8, tile: kind.tile, sway: 0.4, depth: 0.3) }
            }
        }
        umbrellaPine(at: track.plan(-20.5), height: 8.5, spread: 8, seed: 341, base: Float(track.height) + 14.6, casts: false)
        featureCount += 1
    }

    func stacks(_ rocks: RaceCoastRocks) {
        let level = Float(RaceCoastLand.level)
        func group(_ index: Int, _ parts: [(x: Double, y: Double, radius: Float, height: Float)], skirt: Int) {
            let islet = Self.coastIslets[index]
            var dice = RaceDice(index * 71 + 3)
            for (part, item) in parts.enumerated() {
                let spot = islet.spot + SIMD2(item.x, item.y)
                rocks.add(index + 200) { $0.pillar(at: flat(spot, height: level - 1.8), radius: item.radius, height: item.height, seed: index * 100 + part, lean: [dice.float(-0.7, 0.7), dice.float(-0.7, 0.7)]) }
            }
            for part in 0..<skirt {
                let angle = dice.roll(0, 6.28), size = dice.float(2.4, 6.0), spot = islet.spot + SIMD2(cos(angle), sin(angle)) * (islet.radius * dice.roll(0.62, 1.02))
                rocks.add(index + 200) { $0.crag(RaceFrame(origin: flat(spot, height: level + size * 0.12), yaw: dice.float(0, 3)), size: [size * 1.4, size, size * 1.1], seed: index * 300 + part, detail: 7) }
            }
        }
        group(0, [(0, 0, 13, 7.6), (9, 8, 11, 5.4), (-11, 5, 10, 5.8), (4, -11, 10, 4.8), (-9, -8, 9, 4.4), (15, -3, 8, 3.8)], skirt: 14)
        group(1, [(0, 0, 11, 11.4), (8, 7, 9.5, 8.6), (-10, 4, 9, 7.4), (2, -11, 9, 8.8), (-8, -8, 7.5, 5.6), (12, -6, 7, 5.2)], skirt: 14)
        group(2, [(0, 0, 6.4, 31), (5.6, 3.6, 4.6, 22), (-5.0, 3.0, 4.4, 14), (13.5, -2.0, 3.4, 17), (-2.4, -5.2, 3.8, 9.6)], skirt: 9)
        group(3, [(0, 0, 9.2, 15.0), (8.4, 4.0, 7.4, 13.4), (-8.2, 1.4, 6.2, 9.0), (2.0, -7.4, 6.0, 11.6)], skirt: 9)
        group(4, [(0, 0, 6.8, 7.2), (7.4, 3.2, 4.6, 5.0), (-6.0, 4.0, 4.4, 4.4)], skirt: 8)
        for (index, size, height) in [(3, Float(5.0), Float(12.6)), (3, 4.2, 12.4), (1, 5.4, 9.4), (2, 2.6, 28.6), (3, 3.4, 11.4), (1, 4.6, 7.4)] {
            let spot = Self.coastIslets[index].spot
            draw(floraFinish(), along: 0, reach: .always) { mesh in
                for part in 0..<3 {
                    let turn = Float(part) * 1.05 + size, away = SIMD2(Double(cos(turn * 2)), Double(sin(turn * 2))) * Double(size) * 0.7
                    mesh.card(flat(spot + away, height: height), right: SIMD3(cos(turn), 0, sin(turn)) * size, height: size * 0.62, tile: RaceCoastPlant.olive.tile, sway: 0.2, depth: 0.3)
                }
            }
        }
        umbrellaPine(at: Self.coastIslets[3].spot + SIMD2(1.4, -0.6), height: 8, spread: 8.4, seed: 343, base: 11.6, casts: false)
        umbrellaPine(at: Self.coastIslets[3].spot + SIMD2(8.0, 3.6), height: 6, spread: 6, seed: 344, base: 10.4, casts: false)
    }

    func viewpoint(at along: Double) {
        let track = lane.frame(at: along)
        trim(at: track.plan(14), reach: .distant) { mesh in
            for index in 0..<9 {
                let a = lane.frame(at: along - 13.5 + Double(index) * 3), b = lane.frame(at: along - 10.5 + Double(index) * 3)
                for (p, q) in [(11.3, 13.8), (13.8, 16.4)] { mesh.sheet(a.point(p, 0.05), b.point(p, 0.05), b.point(q, 0.05), a.point(q, 0.05), tile: RaceCoastCell.pavers.tile, light: SIMD4(repeating: 0.75), normal: [0, 1, 0]) }
                mesh.sheet(a.point(16.4, -4), b.point(16.4, -4), b.point(16.4, 0.05), a.point(16.4, 0.05), tile: RaceCoastCell.rubble.part(0, 0.5), light: [0.5, 0.5, 0.9, 0.9])
                mesh.sheet(b.point(11.3, -0.5), a.point(11.3, -0.5), a.point(11.3, 0.05), b.point(11.3, 0.05), tile: RaceCoastCell.ashlar.part(0, 0.5, 0, 0.2))
            }
            for (end, flip) in [(along - 13.5, true), (along + 13.5, false)] {
                let edge = lane.frame(at: end), p = edge.point(11.3, -4), q = edge.point(16.4, -4), r = edge.point(16.4, 0.05), t = edge.point(11.3, 0.05)
                if flip { mesh.sheet(p, q, r, t, tile: RaceCoastCell.rubble.tile, light: [0.5, 0.5, 0.9, 0.9]) } else { mesh.sheet(q, p, t, r, tile: RaceCoastCell.rubble.tile, light: [0.5, 0.5, 0.9, 0.9]) }
            }
            for index in 0..<8 {
                let a = lane.frame(at: along - 13 + Double(index) * 3.7).local(16.0, 0.05)
                mesh.coat(.stone, light: 0.85) { $0.box(a.moved(0, 0.42, 0), size: [0.42, 0.9, 0.42], bevel: 0.04) }
                if index < 7 { mesh.coat(.steel) { mesh in for y: Float in [0.35, 0.72] { mesh.tube(a.point(0, y, 0), lane.frame(at: along - 13 + Double(index + 1) * 3.7).point(16.0, 0.05 + y), radius: 0.03, sides: 5) } } }
            }
            let scope = track.local(15.4, 0.05).turned(.pi / 2)
            mesh.coat(.teal) { mesh in
                mesh.lathe(scope, profile: [[0.22, 0], [0.08, 0.12], [0.06, 1.15]], sides: 8)
                mesh.tube(scope.point(0, 1.32, -0.28), scope.point(0, 1.42, 0.30), radius: 0.10, tip: 0.13, sides: 8, capped: true)
            }
        }
        park(.mini, at: track.local(13.5, 0.07).turned(0.12), tone: .crimson)
        bench(at: lane.frame(at: along + 8).local(14.6, 0.05).turned(.pi / 2))
        featureCount += 1
    }

    func watchtower(at spot: SIMD2<Double>, base: Float, height: Float = 13) {
        let frame = RaceFrame(origin: flat(spot, height: base), yaw: 0)
        trim(along: 0, reach: .always) { mesh in
            func drum(_ r0: Float, _ r1: Float, _ y0: Float, _ y1: Float, _ cell: RaceCoastCell) {
                let sides = 16, rows = max(1, Int((y1 - y0) / 3))
                for row in 0..<rows {
                    let t0 = Float(row) / Float(rows), t1 = Float(row + 1) / Float(rows)
                    for side in 0..<sides {
                        let a = Float(side) / Float(sides) * 2 * .pi, b = Float(side + 1) / Float(sides) * 2 * .pi
                        func at(_ angle: Float, _ t: Float) -> SIMD3<Float> {
                            let r = r0 + (r1 - r0) * t
                            return frame.point(cos(angle) * r, y0 + (y1 - y0) * t, sin(angle) * r)
                        }
                        let first = mesh.positions.count, part = Float(side % 4) / 4
                        mesh.sheet(at(b, t0), at(a, t0), at(a, t1), at(b, t1), tile: cell.part(part, part + 0.25))
                        for corner in 0..<4 {
                            let angle = [b, a, a, b][corner]
                            mesh.normals[first + corner] = frame.right * cos(angle) + frame.forward * sin(angle)
                        }
                    }
                }
            }
            drum(5.6, 4.6, -3, height, .rubble)
            drum(5.1, 5.2, height, height + 0.5, .ashlar)
            drum(5.2, 5.2, height + 0.5, height + 1.6, .rubble)
            for side in 0..<10 {
                let turned = frame.turned(Float(side) / 10 * 2 * .pi)
                mesh.clad(.rubble, metres: [6, 3]) { $0.box(turned.moved(0, height + 2.1, 4.9), size: [1.6, 1.1, 0.6]) }
            }
            mesh.coat(.stone, light: 0.5) { mesh in
                mesh.lathe(frame, profile: [[5.0, height + 0.9], [0.05, height + 0.92]], sides: 16)
            }
            for turn: Float in [0.5, 2.2, 3.6, 5.1] {
                let slit = frame.turned(turn).moved(0, height * 0.62, 5.02)
                mesh.coat(.dark) { $0.box(slit, size: [0.5, 1.5, 0.3]) }
                mesh.coat(.stone) { $0.box(slit.moved(0, -0.85, 0.06), size: [0.9, 0.18, 0.4], base: true) }
            }
            mesh.coat(.white) { $0.tube(frame.point(0, height, 0), frame.point(0, height + 7.5, 0), radius: 0.06, sides: 5) }
        }
        featureCount += 1
    }

    func chapel(at spot: SIMD2<Double>, yaw: Float) {
        let frame = RaceFrame(origin: onGround(spot, ground, height: 0.2), yaw: yaw)
        trim(at: spot, reach: .distant) { mesh in
            for turn in 0..<4 {
                let side = frame.turned(Float(turn) * .pi / 2), long: Float = turn % 2 == 0 ? 5.4 : 8.4, away: Float = turn % 2 == 0 ? 4.2 : 2.7
                mesh.paved(side.point(-long / 2, -4, away), side.point(long / 2, -4, away), side.point(long / 2, 4.6, away), side.point(-long / 2, 4.6, away), cell: .plaster, tone: .lime)
            }
            mesh.coat(.plaster, tone: .lime) { mesh in
                mesh.box(frame.moved(0, 4.7, 0), size: [5.8, 0.4, 8.8], base: true)
                mesh.lathe(frame.moved(0, 4.8, -0.6), profile: [[2.15, 0], [2.15, 1.1], [2.35, 1.1], [2.35, 1.3]], sides: 18)
                for x: Float in [-0.85, 0.85] { mesh.box(frame.moved(x, 6.1, 3.9), size: [0.5, 2.6, 0.6]) }
                mesh.box(frame.moved(0, 7.5, 3.9), size: [2.6, 0.45, 0.7], base: true)
            }
            mesh.coat(.enamel, tone: .lagoon) { $0.lathe(frame.moved(0, 6.0, -0.6), profile: (0...8).map { step in
                let a = Float(step) / 8 * .pi / 2
                return [cos(a) * 2.2 + 0.02, sin(a) * 2.2]
            }, sides: 18) }
            mesh.coat(.amber) { $0.lathe(frame.moved(0, 6.2, 3.9), profile: [[0.36, 0], [0.24, 0.5], [0.05, 0.75]], sides: 8) }
            mesh.coat(.white) { mesh in
                mesh.box(frame.moved(0, 8.9, -0.6), size: [0.09, 1.4, 0.09])
                mesh.box(frame.moved(0, 9.15, -0.6), size: [0.7, 0.09, 0.09], base: true)
            }
            let gate = frame.moved(0, 0, 4.23)
            mesh.sheet(gate.point(-1.3, 0, 0), gate.point(1.3, 0, 0), gate.point(1.3, 2.7, 0), gate.point(-1.3, 2.7, 0), tile: RaceCoastCell.archDoor.tile, tone: .lime)
        }
        shade.prism(spot, size: SIMD2(5.6, 8.6), yaw: yaw, height: 6.5)
        featureCount += 1
    }
}
