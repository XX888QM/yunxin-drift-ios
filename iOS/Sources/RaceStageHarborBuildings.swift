import RealityKit
import UIKit
import simd

extension RaceDockyard {
    func shed(_ base: RaceFrame, front: [RaceDockCell], depth: Float, back: [RaceDockCell]? = nil, height: Float = 9, sides: RaceDockCell = .cladding, roof: RaceDockPaint = .roof, seed: Int = 1, open: [Int: Int] = [:]) {
        let wide = Float(front.count) * 12, spot = base.origin, rise = depth * 0.09
        var dice = RaceDice(seed)
        for (index, cell) in front.enumerated() {
            let place = base.moved((Float(index) - Float(front.count - 1) / 2) * 12, 0, depth / 2)
            if let kind = open[index] {
                openBay(place, brick: cell == .brick, height: height, kind: kind, seed: seed * 17 + index)
                continue
            }
            wall(cell.tile, on: place, width: 12, height: height)
            light(cell, place)
        }
        for index in front.indices {
            let place = base.turned(.pi).moved((Float(index) - Float(front.count - 1) / 2) * 12, 0, depth / 2), cell = back?[index] ?? .bayWindows
            wall(cell.tile, on: place, width: 12, height: height)
            light(cell, place)
        }
        for turn in [Float.pi / 2, -.pi / 2] {
            let bays = max(1, Int((depth / 12).rounded())), size = depth / Float(bays)
            for bay in 0..<bays {
                let face = base.turned(turn).moved((Float(bay) - Float(bays - 1) / 2) * size, 0, wide / 2)
                let cell: RaceDockCell = sides == .cladding ? [.bayWindows, .bayClosed][bay % 2] : sides
                wall(cell.tile, on: face, width: size, height: height)
                light(cell, face)
            }
            let gable = base.turned(turn).moved(0, height, wide / 2)
            sheet(.walls, at: spot) { mesh in
                let a = gable.point(-depth / 2, 0, 0), b = gable.point(depth / 2, 0, 0), c = gable.point(0, rise, 0), tile = RaceDockCell.cladding.tile
                let first = mesh.vertex(a, gable.forward, tile.low)
                mesh.vertex(b, gable.forward, [tile.high.x, tile.low.y])
                mesh.vertex(c, gable.forward, [(tile.low.x + tile.high.x) / 2, tile.high.y])
                mesh.triangle(first, first + 1, first + 2)
            }
        }
        paint(roof, at: spot) { mesh in
            let over: Float = 0.6, w = wide / 2 + over, d = depth / 2 + over, y = height + 0.06
            for part in 0..<front.count {
                let x0 = -w + Float(part) * 2 * w / Float(front.count), x1 = x0 + 2 * w / Float(front.count)
                mesh.quad(base.point(x0, y, d), base.point(x1, y, d), base.point(x1, y + rise, 0), base.point(x0, y + rise, 0), tile: RaceTile(low: [x0, 0], high: [x1, d]))
                mesh.quad(base.point(x1, y, -d), base.point(x0, y, -d), base.point(x0, y + rise, 0), base.point(x1, y + rise, 0), tile: RaceTile(low: [x0, 0], high: [x1, d]))
            }
            mesh.bar(base.point(-w, y - 0.12, d), base.point(w, y - 0.12, d), 0.3, 0.3, pieces: front.count)
            mesh.bar(base.point(-w, y - 0.12, -d), base.point(w, y - 0.12, -d), 0.3, 0.3, pieces: front.count)
        }
        paint(.galvanised, at: spot) { mesh in
            for index in 0..<(front.count * 2) {
                let x = (Float(index) + 0.5) * 6 - wide / 2
                if dice.roll() < 0.7 { mesh.lathe(base.moved(x, height + rise + 0.05, dice.float(-0.4, 0.4)), profile: [[0.36, 0], [0.36, 0.5], [0.62, 0.62], [0.55, 0.95], [0, 1.1]], sides: 10) }
            }
            for index in 0..<front.count where dice.roll() < 0.55 {
                let x = (Float(index) + 0.3) * 12 - wide / 2
                mesh.box(base.moved(x, height + rise * 0.55 + 0.5, -depth * 0.22), size: [2.4, 1.3, 1.6], bevel: 0.05)
            }
        }
        block(base, [wide, height + rise * 0.6, depth])
        let edge = Double(depth / 2 + 1)
        stage.shade.contact(SIMD2(Double(spot.x), Double(spot.z)), radius: max(Double(wide), Double(depth)) * 0.62 + edge * 0.1, strength: 0.25)
        stage.featureCount += 1
    }

    private func openBay(_ place: RaceFrame, brick: Bool, height: Float, kind: Int, seed: Int) {
        let hole: (x0: Float, x1: Float, top: Float) = brick ? (4.1, 7.5, 6.1) : (1.6, 10.4, 6.2), cell: RaceDockCell = brick ? .brick : .bayRacks
        let u0 = hole.x0 / 12, u1 = hole.x1 / 12, v = hole.top / 9, wide = hole.x1 - hole.x0, scale = height / 9, tall = hole.top * scale
        for (a, b, c, d) in [(Float(0), u0, Float(0), Float(1)), (u1, 1, 0, 1), (u0, u1, v, 1)] {
            wall(cell.part(a, c, b, d), on: place.moved(((a + b) / 2 - 0.5) * 12, c * height, 0), width: (b - a) * 12, height: (d - c) * height)
        }
        let room = place.moved((hole.x0 + hole.x1) / 2 - 6, 0, 0), half = wide / 2 + (brick ? 3.4 : 1.4), deep: Float = kind == 0 ? 11 : 8.5, spot = room.origin
        var dice = RaceDice(seed)
        paint(.concrete, at: spot) { mesh in
            mesh.quad(room.point(-half, 0.05, 0), room.point(half, 0.05, 0), room.point(half, 0.05, -deep), room.point(-half, 0.05, -deep), tile: RaceTile(low: .zero, high: [half * 2, deep]))
        }
        paint(.cream, at: spot) { mesh in
            for side: Float in [-1, 1] {
                let a = room.point(side * half, 0, 0), b = room.point(side * half, 0, -deep), up = SIMD3<Float>(0, tall + 0.7, 0), tile = RaceTile(low: .zero, high: [deep, tall])
                if side > 0 { mesh.quad(b, a, a + up, b + up, tile: tile) } else { mesh.quad(a, b, b + up, a + up, tile: tile) }
            }
        }
        paint(.grey, at: spot) { mesh in
            mesh.quad(room.point(-half, tall + 0.7, -deep), room.point(half, tall + 0.7, -deep), room.point(half, tall + 0.7, 0), room.point(-half, tall + 0.7, 0), tile: RaceTile(low: .zero, high: [half * 2, deep]))
            for z in [-deep * 0.35, -deep * 0.7] { mesh.box(room.moved(0, tall + 0.35, z), size: [half * 2, 0.42, 0.18], base: true) }
            for side: Float in [-1, 1] {
                mesh.box(room.moved(side * (wide / 2 + 0.02), tall / 2, -0.2), size: [0.10, tall, 0.42])
            }
            mesh.box(room.moved(0, tall + 0.02, -0.2), size: [wide, 0.10, 0.42], base: true)
        }
        wall(RaceDockCell.bayRacks.part(1.65 / 12, 0, 10.35 / 12, 6.1 / 9), on: room.moved(0, 0, -deep), width: half * 2, height: tall + 0.7)
        paint(.cabinGlow, at: spot) { mesh in for z in [-1.8, -deep * 0.52, -deep * 0.86] { for x in [-half * 0.45, half * 0.45] { mesh.box(room.moved(x, tall + 0.3, z), size: [2.0, 0.10, 0.22], base: true) } } }
        for side: Float in [-1, 1] {
            let line = side * (half - 0.62)
            paint(.blue, at: spot, reach: .distant) { mesh in for z in stride(from: Float(-1.0), through: -deep + 0.6, by: -2.4) { for x: Float in [-0.45, 0.45] { mesh.box(room.moved(line + x, 2.5, z), size: [0.09, 5.0, 0.10]) } } }
            paint(.orange, at: spot, reach: .distant) { mesh in for y: Float in [1.9, 3.7] { for x: Float in [-0.45, 0.45] { mesh.box(room.moved(line + x, y, -deep / 2 - 0.2), size: [0.05, 0.13, deep - 1.6], base: true) } } }
            for z in stride(from: Float(-1.7), through: -deep + 1.2, by: -1.2) {
                for y: Float in [0.1, 2.0, 3.8] where dice.roll() < 0.86 {
                    let size = SIMD3<Float>(0.84, dice.float(0.75, 1.45), 1.0), goods: RaceDockPaint = [.cream, .wood, .blue, .tarp, .cream, .grey][dice.pick(6)]
                    paint(goods, at: spot, reach: .distant) { $0.box(room.moved(line, y + size.y / 2, z), size: size, bevel: 0.03) }
                }
            }
        }
        switch kind {
        case 0:
            let truck = room.moved(0.3, 0, -8.0).turned(.pi)
            crate(truck.moved(0, 1.18, 0).turned(.pi), livery: 1 + dice.pick(15), long: true)
            paint(.dark, at: spot, reach: .distant) { mesh in
                mesh.box(truck.moved(0, 0.98, 0), size: [2.3, 0.34, 12.2], base: true)
                mesh.box(truck.moved(0, 0.62, -6.05), size: [2.3, 0.14, 0.12], base: true)
                for x: Float in [-0.9, 0.9] { for z: Float in [-4.9, -3.6] { mesh.wheel(truck.point(x, 0.52, z), axis: room.right, radius: 0.5, width: 0.5, sides: 14) } }
            }
            paint(.beacon, at: spot, reach: .distant) { mesh in for x: Float in [-0.9, 0.9] { mesh.box(truck.moved(x, 0.92, -6.13), size: [0.42, 0.16, 0.04]) } }
            paint(.amber, at: spot, reach: .distant) { mesh in for x: Float in [-1.12, 1.12] { mesh.box(truck.moved(x, 3.65, -6.12), size: [0.12, 0.10, 0.04]) } }
        case 1:
            forklift(room.moved(-0.9, 0.05, -2.8).turned(0.5), paint: .orange, free: true)
            for step in 0..<2 { pallet(room.moved(1.2, 0.05, -4.2 - Float(step) * 1.5), kind: step + seed, reach: .distant, carried: true) }
        case 2:
            for step in 0..<4 { pallet(room.moved(-1.0 + Float(step % 2) * 1.5, 0.05, -2.4 - Float(step / 2) * 1.6), kind: step + seed, reach: .distant, carried: true) }
        default:
            for step in 0..<3 { pallet(room.moved(-1.4 + Float(step) * 1.4, 0.05, -3.4 - Float(step % 2) * 0.8), kind: step * 2 + seed, reach: .distant, carried: true) }
        }
        lamp(room.point(0, tall - 0.8, -2.2), reach: 11, power: 1.25)
        lamp(room.point(0, tall - 0.8, -deep * 0.75), reach: 10, power: 1.25)
        lamp(room.point(0, tall - 1.2, 3.5), reach: 9, power: 0.45)
        for (z, radius, strength) in [(Float(1.6), 7.5, Float(0.95)), (6.0, 8.0, 0.55)] {
            let pool = room.point(0, 0, z)
            stage.shade.glow(SIMD2(Double(pool.x), Double(pool.z)), radius: radius, strength: strength)
        }
    }

    private func light(_ cell: RaceDockCell, _ face: RaceFrame) {
        func pool(_ x: Float, _ z: Float, _ radius: Double, _ strength: Float) {
            let spot = face.point(x, 0, z)
            stage.shade.glow(SIMD2(Double(spot.x), Double(spot.z)), radius: radius, strength: strength)
        }
        switch cell {
        case .bayRacks:
            for x: Float in [-2.6, 0, 2.6] { pool(x, 1.5, 7.5, 0.50) }
            lamp(face.point(0, 3.4, 1.0), reach: 13, power: 0.7)
        case .bayTruck, .baySpill:
            for x: Float in [-2.8, 2.8] { pool(x, 1.2, 6.0, 0.48) }
            lamp(face.point(0, 3.0, 1.0), reach: 10, power: 0.5)
        case .bayClosed, .bayWindows, .baySign:
            pool(0, 1.4, 5.5, 0.42)
            post(cell == .bayClosed ? .exit : (cell == .bayWindows ? .hose : .helmet), on: face.moved(cell == .bayClosed ? 5.05 : -5.0, 2.1, 0.24), width: 0.75, glow: 0.10)
        case .brick:
            for x: Float in [-3.6, 3.6] { pool(x, 1.4, 4.6, 0.38) }
        default: break
        }
    }

    func gatehouse(_ base: RaceFrame) {
        guard claim(base, [4.4, 3.2]) else { return }
        for (turn, wide, deep) in [(Float(0), Float(4.2), Float(3)), (.pi / 2, 3, 4.2), (.pi, 4.2, 3), (-.pi / 2, 3, 4.2)] {
            wall(RaceDockCell.cab.tile, on: base.turned(turn).moved(0, 0, deep / 2), width: wide, height: 2.9)
        }
        paint(.dark, at: base.origin, reach: .distant) { $0.box(base.moved(0, 3.0, 0), size: [5.2, 0.22, 4.0], base: true) }
        paint(.amber, at: base.origin, reach: .distant) { $0.box(base.moved(1.6, 3.2, 1.2), size: [0.2, 0.2, 0.2]) }
        lamp(base.point(0, 2.6, 2.2), reach: 8, power: 0.8, pool: 6, strength: 0.6)
        stage.featureCount += 1
    }

    private func toRoad(_ spot: SIMD3<Float>) -> RaceFrame {
        let place = SIMD2(Double(spot.x), Double(spot.z)), hit = stage.lane.locate(place)
        return RaceFrame(origin: spot, yaw: stage.facing(from: place, toward: stage.lane.frame(at: hit.along).position))
    }

    func tank(_ base: RaceFrame, radius: Float, height: Float, number: Int = 1, band: RaceDockPaint = .orange) {
        let spot = base.origin, front = toRoad(spot)
        paint(band, at: spot) { $0.lathe(base, profile: [[radius + 0.05, height * 0.80], [radius + 0.05, height * 0.90]], sides: 32) }
        post(.number(number), on: front.turned(-0.25).moved(0, height * 0.52, radius + 0.26), width: min(4.4, height * 0.36), glow: 0.12)
        for side: Float in [-1, 1] {
            let foot = front.turned(side * 0.62), cool = (side > 0) == number.isMultiple(of: 2)
            flood(foot.point(0, 0.4, radius + 1.9), aim: foot.point(0, height, radius), size: 0.6, cool: cool)
            beam(from: foot.point(0, 0.5, radius + 1.8), to: foot.point(0, height * 0.9, radius + 0.7), radius: 2.4, strength: 0.45, cool: cool, top: 0.3)
            for level: Float in [0.22, 0.62] { lamp(foot.point(0, height * level, radius + 4), reach: 11, power: 0.85, cool: cool) }
        }
        drum(.tank, on: base, radius: radius, height: height, sides: 32, repeats: max(4, Int(radius * 6.28 / 6)), rows: max(1, Int((height / 9).rounded())))
        paint(.white, at: spot) { mesh in
            mesh.lathe(base, profile: [[radius + 0.06, height - 0.25], [radius + 0.10, height], [radius * 0.6, height + radius * 0.09], [0, height + radius * 0.13]], sides: 32)
        }
        paint(.ladder, at: spot, reach: .distant) { mesh in
            let steps = 22
            for step in 0..<steps {
                let a = 0.4 + Float(step) / Float(steps) * 2.6, b = 0.4 + Float(step + 1) / Float(steps) * 2.6
                let low = height * Float(step) / Float(steps), high = height * Float(step + 1) / Float(steps), r = radius + 0.55
                let p = base.point(sin(a) * r, low, cos(a) * r), q = base.point(sin(b) * r, high, cos(b) * r)
                mesh.bar(p, q, 0.9, 0.10)
                mesh.tube(p + [0, 1.05, 0], q + [0, 1.05, 0], radius: 0.035, sides: 4)
                mesh.tube(q, q + [0, 1.05, 0], radius: 0.03, sides: 4)
            }
            for step in 0..<20 {
                let a = Float(step) / 20 * 2 * .pi, b = Float(step + 1) / 20 * 2 * .pi
                let p = base.point(sin(a) * radius, height, cos(a) * radius), q = base.point(sin(b) * radius, height, cos(b) * radius)
                mesh.tube(p, p + [0, 1.1, 0], radius: 0.03, sides: 4)
                mesh.tube(p + [0, 1.1, 0], q + [0, 1.1, 0], radius: 0.03, sides: 4)
            }
        }
        paint(.beacon, at: spot) { $0.box(base.moved(0, height + radius * 0.14 + 0.5, 0), size: [0.3, 0.3, 0.3]) }
        for side in 0..<4 { lamp(base.turned(Float(side) * .pi / 2).point(0, height * 0.42, radius + 6.5), reach: 18, power: 0.62) }
        block(base, [radius * 1.75, height, radius * 1.75])
        stage.shade.contact(SIMD2(Double(spot.x), Double(spot.z)), radius: Double(radius) * 1.3, strength: 0.4)
        stage.featureCount += 1
    }

    func silos(_ base: RaceFrame, count: Int, radius: Float = 5.2, height: Float = 27) {
        let spot = base.origin, pitch = radius * 2 + 0.5
        for index in 0..<count {
            let place = base.moved((Float(index) - Float(count - 1) / 2) * pitch, 0, 0)
            drum(.silo, on: place, radius: radius, height: height, sides: 28, repeats: 6, rows: 3)
            paint(.galvanised, at: spot) { $0.lathe(place, profile: [[radius + 0.1, height - 0.1], [radius + 0.1, height + 0.1], [1.1, height + 3.0], [1.1, height + 3.6]], sides: 24) }
            let cool = index.isMultiple(of: 2)
            flood(place.point(0, 0.4, radius + 1.9), aim: place.point(0, height, radius), size: 0.6, cool: cool)
            beam(from: place.point(0, 0.5, radius + 1.8), to: place.point(0, height * 0.72, radius + 0.6), radius: 2.8, strength: 0.5, cool: cool, top: 0.3)
            for level: Float in [0.12, 0.42, 0.72] { lamp(place.point(0, height * level, radius + 5), reach: 14, power: 0.95 - level * 0.5, cool: cool) }
        }
        let long = Float(count) * pitch
        paint(.grey, at: spot) { mesh in
            mesh.box(base.moved(0, height + 4.9, 0), size: [long, 2.6, 2.8], base: true)
            for x in [-long / 2 - 2.4] {
                for dx: Float in [-1.8, 1.8] { for dz: Float in [-1.8, 1.8] { mesh.bar(base.point(x + dx, 0, dz), base.point(x + dx, height + 7, dz), 0.35, 0.35, pieces: 4) } }
                for level in 0..<7 {
                    let y = Float(level) * 4.8 + 2.4
                    for (a, b) in [(SIMD2<Float>(-1.8, -1.8), SIMD2<Float>(1.8, -1.8)), ([1.8, -1.8], [1.8, 1.8]), ([1.8, 1.8], [-1.8, 1.8]), ([-1.8, 1.8], [-1.8, -1.8])] {
                        mesh.bar(base.point(x + a.x, y, a.y), base.point(x + b.x, y, b.y), 0.2, 0.2)
                        mesh.bar(base.point(x + a.x, y, a.y), base.point(x + b.x, y + 4.8, b.y), 0.14, 0.14)
                    }
                }
            }
        }
        paint(.beacon, at: spot) { mesh in for x in [-long / 2, long / 2] { mesh.box(base.moved(x, height + 6.6, 0), size: [0.4, 0.4, 0.4]) } }
        for index in 0..<count where index < 8 { post(.number(index + 1), on: base.moved((Float(index) - Float(count - 1) / 2) * pitch, height * 0.60, radius + 0.12), width: 3.6, glow: 0.05) }
        block(base, [long, height, radius * 2])
        stage.featureCount += 1
    }

    func gallery(from: SIMD3<Float>, to: SIMD3<Float>, sign: Bool = true) {
        let axis = to - from, length = simd_length(axis), way = axis / length
        let side = simd_normalize(SIMD3<Float>(way.z, 0, -way.x)), up = simd_cross(way, side) * -1
        let lift = up.y < 0 ? -up : up
        let pieces = max(1, Int(length / 8)), middle = (from + to) / 2
        paint(.grey, at: middle) { mesh in
            mesh.bar(from, to, 3.4, 0.3, pieces: pieces)
            for s: Float in [-1, 1] {
                mesh.bar(from + side * s * 1.7 + lift * 0.1, to + side * s * 1.7 + lift * 0.1, 0.25, 0.4, pieces: pieces)
                mesh.bar(from + side * s * 1.7 - lift * 2.0, to + side * s * 1.7 - lift * 2.0, 0.25, 0.3, pieces: pieces)
                for step in 0..<(pieces * 2) {
                    let a = from + axis * Float(step) / Float(pieces * 2), b = from + axis * Float(step + 1) / Float(pieces * 2)
                    mesh.bar(a + side * s * 1.7 - lift * (step.isMultiple(of: 2) ? 2.0 : 0), b + side * s * 1.7 - lift * (step.isMultiple(of: 2) ? 0 : 2.0), 0.13, 0.13)
                }
            }
        }
        for s: Float in [-1, 1] {
            for piece in 0..<pieces {
                let centre = from + axis * (Float(piece) + 0.5) / Float(pieces) + side * s * 1.66 + lift * 0.15
                let face = RaceFrame(origin: centre, right: way * -s * (simd_dot(simd_cross(way, lift), side) > 0 ? -1 : 1), up: lift, forward: side * s)
                wall(piece % 3 == 1 ? RaceDockCell.bayWindows.part(0.02, 0.62, 0.98, 0.84) : RaceDockCell.cladding.tile, on: face, width: length / Float(pieces), height: 2.5)
            }
        }
        paint(.roof, at: middle) { $0.bar(from + lift * 2.8, to + lift * 2.8, 3.8, 0.25, pieces: pieces) }
        if sign {
            for s: Float in [-1, 1] {
                let face = RaceFrame(origin: middle + side * s * 1.95 - lift * 0.1, right: way * -s * (simd_dot(simd_cross(way, lift), side) > 0 ? -1 : 1), up: lift, forward: side * s)
                plate(.lifting, on: face.moved(-3.4, 1.2, 0), width: 4.4, glow: 0.2)
                plate(.berth(s > 0 ? 3 : 4), on: face.moved(3.4, 1.2, 0), width: 4.4, glow: 0.2)
            }
        }
    }

    func trestle(_ base: RaceFrame, height: Float, wide: Float = 3.4) {
        claim(base, [wide * 1.6, 1])
        paint(.grey, at: base.origin) { mesh in
            for x in [-wide / 2, wide / 2] { mesh.bar(base.point(x * 1.5, 0, 0), base.point(x, height, 0), 0.55, 0.55, pieces: 3) }
            for t: Float in [0.3, 0.65, 0.95] { mesh.bar(base.point(-wide / 2 * (1.5 - 0.5 * t), height * t, 0), base.point(wide / 2 * (1.5 - 0.5 * t), height * t, 0), 0.3, 0.4) }
            mesh.bar(base.point(-wide * 0.68, height * 0.3, 0), base.point(wide * 0.58, height * 0.65, 0), 0.2, 0.2)
        }
        stage.shade.contact(SIMD2(Double(base.origin.x), Double(base.origin.z)), radius: 3, strength: 0.5)
    }

    func pipeRack(along: Double, from: Double, to: Double, height: Float = 6.4) {
        let road = stage.lane.frame(at: along), a = road.point(from, height), b = road.point(to, height), middle = (a + b) / 2
        let base = road.local()
        for off in [from, to] { claim(road.local(off), [1, 4.4]) }
        paint(.grey, at: middle) { mesh in
            for z: Float in [-1.6, 1.6] {
                for y: Float in [0, 2.1] { mesh.bar(a + base.forward * z + [0, y, 0], b + base.forward * z + [0, y, 0], 0.32, 0.36, pieces: 6) }
                let bays = 14
                for bay in 0..<bays {
                    let p = a + (b - a) * Float(bay) / Float(bays) + base.forward * z, q = a + (b - a) * Float(bay + 1) / Float(bays) + base.forward * z
                    mesh.bar(p + [0, bay.isMultiple(of: 2) ? 0 : 2.1, 0], q + [0, bay.isMultiple(of: 2) ? 2.1 : 0, 0], 0.16, 0.16)
                }
            }
            for off in [from, to] {
                let foot = road.local(off)
                for z: Float in [-1.6, 1.6] {
                    mesh.bar([foot.point(0, 0, z).x, -0.3, foot.point(0, 0, z).z], foot.point(0, height + 2.1, z), 0.5, 0.5, pieces: 2)
                }
                mesh.bar(foot.point(0, 1.2, -1.6), foot.point(0, height, 1.6), 0.2, 0.2)
            }
        }
        for (skin, y, z, r) in [(RaceDockPaint.galvanised, Float(2.7), Float(-1.1), Float(0.34)), (.green, 2.6, -0.25, 0.24), (.yellow, 2.55, 0.35, 0.18), (.galvanised, 2.75, 1.1, 0.38), (.blue, 0.42, -0.9, 0.2), (.red, 0.40, 0, 0.16), (.white, 0.5, 0.95, 0.26)] {
            paint(skin, at: middle) { mesh in
                let p = a + base.forward * z + [0, y, 0], q = b + base.forward * z + [0, y, 0]
                for piece in 0..<4 { mesh.tube(p + (q - p) * Float(piece) / 4, p + (q - p) * Float(piece + 1) / 4, radius: r, sides: 8) }
                for end in [(p, base.right * (from < to ? -1 : 1)), (q, base.right * (from < to ? 1 : -1))] {
                    let elbow = end.0 + end.1 * (0.6 + r)
                    mesh.tube(end.0, elbow, radius: r, sides: 8)
                    mesh.tube(elbow, [elbow.x, 0, elbow.z], radius: r, sides: 8)
                }
            }
        }
        for t: Float in [0.22, 0.5, 0.78] {
            let spot = a + (b - a) * t - [0, 0.25, 0]
            for z: Float in [-1.75, 1.75] { flood(spot + base.forward * z, aim: spot + base.forward * z * 3 - [0, 5, 0], size: 0.7) }
            lamp(spot, reach: 14, power: 0.6, pool: 8.5, strength: 0.5)
        }
        for turn in [Float(0), .pi] {
            let face = RaceFrame(origin: middle + [0, 0.1, 0], right: base.right, forward: base.forward).turned(turn).moved(0, 0, 1.95)
            plate(.clearance, on: face.moved(-2.4, 0.9, 0), width: 3.8, glow: 0.35)
            plate(.berth(2), on: face.moved(2.4, 0.9, 0), width: 3.8, glow: 0.35)
        }
        stage.featureCount += 1
    }

    func tower(_ base: RaceFrame, height: Float = 34) {
        let spot = base.origin
        paint(.concrete, at: spot) { mesh in
            for part in 0..<4 {
                let low = height * Float(part) / 4, high = height * Float(part + 1) / 4
                mesh.lathe(base, profile: [[3.1 - 0.12 * Float(part), low], [3.1 - 0.12 * Float(part + 1), high]], sides: 16)
            }
            mesh.lathe(base, profile: [[2.6, height - 2], [6.6, height + 1.0], [6.9, height + 1.6]], sides: 20)
        }
        for side in 0..<10 {
            let turn = Float(side) / 10 * 2 * .pi, face = base.turned(turn).moved(0, height + 1.6, 6.1)
            wall(RaceDockCell.offices.part(Float(side % 3) / 3 + 0.01, 0.345, Float(side % 3) / 3 + 0.32, 0.66), on: face, width: 4.0, height: 4.2)
            if side.isMultiple(of: 5) { for level in 0..<4 { wall(RaceDockCell.offices.part(0.04, 0.68, 0.16, 0.98), on: base.turned(turn).moved(0, 5 + Float(level) * 7, 3.05), width: 1.3, height: 2.0) } }
        }
        paint(.white, at: spot) { mesh in
            mesh.lathe(base, profile: [[6.9, height + 5.8], [7.2, height + 6.0], [7.2, height + 6.6], [2, height + 7.4], [0, height + 7.4]], sides: 20)
            mesh.bar(base.point(0, height + 7.2, 0), base.point(0, height + 17, 0), 0.5, 0.5, pieces: 2)
            mesh.box(base.moved(0, height + 12, 0.7).turned(0.7), size: [5.2, 0.4, 0.5], base: true)
            mesh.lathe(base.moved(2.6, height + 8.1, 1.4), profile: [[0, 0], [1.1, 0.4], [1.4, 1.4], [1.0, 2.3], [0, 2.7]], sides: 14)
        }
        paint(.orange, at: spot) { $0.lathe(base, profile: [[7.25, height + 6.05], [7.25, height + 6.5]], sides: 20) }
        paint(.beacon, at: spot) { mesh in
            mesh.box(base.moved(0, height + 17.2, 0), size: [0.5, 0.5, 0.5])
            for side in 0..<5 { mesh.box(base.turned(Float(side) / 5 * 2 * .pi).moved(0, height + 6.9, 7.1), size: [0.3, 0.3, 0.3]) }
        }
        for side in 0..<4 { lamp(base.turned(Float(side) * .pi / 2).point(0, 6, 5.5), reach: 12, power: 0.8, pool: 8, strength: 0.5) }
        block(base, [6, height, 6])
        stage.shade.contact(SIMD2(Double(spot.x), Double(spot.z)), radius: 5, strength: 0.5)
        stage.featureCount += 1
    }

    func beaconTower(_ base: RaceFrame, height: Float = 24) {
        let spot = base.origin
        for band in 0..<5 {
            let low = height * Float(band) / 5, high = height * Float(band + 1) / 5
            paint(band.isMultiple(of: 2) ? .red : .white, at: spot) { $0.lathe(base, profile: [[3.0 - low * 0.055, low], [3.0 - high * 0.055, high]], sides: 16) }
        }
        paint(.dark, at: spot) { mesh in
            mesh.lathe(base, profile: [[1.6, height], [2.6, height + 0.2], [2.6, height + 0.45], [1.3, height + 0.5]], sides: 16)
            mesh.lathe(base, profile: [[1.7, height + 3.0], [1.7, height + 3.2], [0, height + 4.4]], sides: 14)
        }
        paint(.sodiumLens, at: spot) { $0.lathe(base, profile: [[1.15, height + 0.5], [1.25, height + 1.8], [1.15, height + 3.0]], sides: 14) }
        lamp(base.point(0, height + 2, 0), reach: 18, power: 1)
    }

    func mole(from: SIMD2<Float>, to: SIMD2<Float>, wide: Float, seed: Int) {
        var dice = RaceDice(seed)
        let way = simd_normalize(to - from), side = SIMD2(way.y, -way.x), length = simd_distance(from, to)
        var gone: Float = 0
        while gone < length {
            let centre = from + way * gone
            paint(.concrete, at: [centre.x, 0, centre.y]) { mesh in
                for row in 0..<3 {
                    for s: Float in [-1, 1] {
                        let out = wide / 2 + Float(row) * 2.0, spot = centre + side * s * out + way * dice.float(-1.4, 1.4)
                        let size = dice.float(1.9, 3.1)
                        mesh.box(RaceFrame(origin: [spot.x, -0.2 - Float(row) * 0.85 + dice.float(-0.2, 0.2), spot.y], yaw: dice.float(0, 3)).tipped(dice.float(-0.6, 0.6)), size: [size, size * 0.8, size * 1.1], bevel: 0.35, base: true)
                    }
                }
                let base = RaceFrame(origin: [centre.x, 0.4, centre.y], yaw: atan2(way.x, way.y))
                mesh.box(base, size: [wide, 2.2, 3.7], bevel: 0.1)
            }
            gone += 3.6
        }
    }

    func quay() {
        let lane = stage.lane, outside = stage.ground.outsideSign
        let count = Int(lane.length / 4)
        func edge(_ index: Int, _ offset: Double) -> SIMD2<Double>? {
            let frame = lane.frame(at: Double(index) * lane.length / Double(count)), spot = frame.plan(outside * offset)
            return lane.locate(spot).distance > offset - 0.6 ? spot : nil
        }
        for index in 0..<count {
            guard let a = edge(index, 33.2), let b = edge(index + 1, 33.2), let c = edge(index, 30.2), let d = edge(index + 1, 30.2) else { continue }
            func up(_ p: SIMD2<Double>, _ y: Float) -> SIMD3<Float> { [Float(p.x), y, Float(p.y)] }
            let middle = up((a + b) / 2, 0), long = Float(simd_distance(a, b)), out = simd_normalize(up(a, 0) - up(c, 0))
            guard long > 0.3 else { continue }
            paint(.concrete, at: middle) { mesh in
                let tile = RaceTile(low: [0, 0], high: [long, 3])
                if outside > 0 {
                    mesh.quad(up(a, -0.12), up(b, -0.12), up(d, -0.12), up(c, -0.12), tile: tile, normal: [0, 1, 0])
                    mesh.quad(up(b, -4), up(a, -4), up(a, -0.12), up(b, -0.12), tile: tile, normal: out)
                    mesh.quad(up(d, -0.5), up(c, -0.5), up(c, -0.12), up(d, -0.12), tile: tile, normal: -out)
                    mesh.quad(up(c, -0.5), up(d, -0.5), up(d, -0.12), up(c, -0.12), tile: tile, normal: -out)
                } else {
                    mesh.quad(up(b, -0.12), up(a, -0.12), up(c, -0.12), up(d, -0.12), tile: tile, normal: [0, 1, 0])
                    mesh.quad(up(a, -4), up(b, -4), up(b, -0.12), up(a, -0.12), tile: tile, normal: out)
                }
            }
            if index % 2 == 0 {
                paint(.yellow, at: middle, reach: .distant) { mesh in
                    let p = up(a, -0.10) - out * 0.35, q = up(b, -0.10) - out * 0.35, r = up(b, -0.10) - out * 0.75, s = up(a, -0.10) - out * 0.75
                    if outside > 0 { mesh.quad(p, q, r, s, normal: [0, 1, 0]) } else { mesh.quad(q, p, s, r, normal: [0, 1, 0]) }
                }
            }
            if index % 4 == 1 {
                let face = RaceFrame(origin: up(a, -1.0) + out * 0.25, yaw: atan2(out.x, out.z))
                paint(.rubber, at: middle, reach: .distant) { mesh in
                    mesh.box(face, size: [1.2, 1.7, 0.5], bevel: 0.1)
                    mesh.box(face.moved(0, 0, 0.3), size: [1.7, 2.1, 0.2], bevel: 0.05)
                }
                bollard(RaceFrame(origin: up(a, -0.12) - out * 1.6))
            }
        }
    }

    func skyline() {
        let centre = SIMD2<Float>(Float(stage.lane.low.x + stage.lane.high.x) / 2, Float(stage.lane.low.y + stage.lane.high.y) / 2)
        let glass = stage.finish("dock.city", layered: false) {
            var material = UnlitMaterial()
            if let texture = RaceTextures.load("harbor_skyline.png") { material.color = .init(tint: RaceSurfaces.ui([1.5, 1.5, 1.5]), texture: .init(texture, sampler: RaceSurfaces.tiling)) }
            material.opacityThreshold = 0.5
            return material
        }
        let sun = atan2(stage.atmosphere.sunDirection.x, stage.atmosphere.sunDirection.z)
        let segments = 160
        stage.draw(glass, along: 1, reach: .always) { mesh in
            for index in 0..<segments {
                let a = Float(index) / Float(segments) * 2 * .pi, b = Float(index + 1) / Float(segments) * 2 * .pi
                func gap(_ angle: Float) -> Float { abs(atan2(sin(angle - sun), cos(angle - sun))) }
                func tall(_ angle: Float) -> Float { 34 + 118 * Self.ease((gap(angle) - 0.45) / 1.0) }
                func radius(_ angle: Float) -> Float { 760 + 60 * sin(angle * 3 + 1) }
                func at(_ angle: Float, _ y: Float) -> SIMD3<Float> { [centre.x + sin(angle) * radius(angle), y, centre.y + cos(angle) * radius(angle)] }
                let u0 = Float(index) / Float(segments) * 5 + 0.31, u1 = Float(index + 1) / Float(segments) * 5 + 0.31
                let first = mesh.vertex(at(b, -1.4), [0, 1, 0], [u1, 0])
                mesh.vertex(at(a, -1.4), [0, 1, 0], [u0, 0])
                mesh.vertex(at(a, tall(a)), [0, 1, 0], [u0, 0.995])
                mesh.vertex(at(b, tall(b)), [0, 1, 0], [u1, 0.995])
                mesh.triangle(first, first + 1, first + 2)
                mesh.triangle(first, first + 2, first + 3)
            }
        }
    }

    func haze() {
        let centre = SIMD2<Float>(Float(stage.lane.low.x + stage.lane.high.x) / 2, Float(stage.lane.low.y + stage.lane.high.y) / 2)
        let sun = atan2(stage.atmosphere.sunDirection.x, stage.atmosphere.sunDirection.z), segments = 96
        let veil = stage.finish("dock.haze", layered: false) {
            let shape = RaceTextures.draw("dock.haze", width: 256, height: 128, opaque: false) { cg, _ in
                for x in 0..<256 {
                    let side = Double(x) / 255, fade = min(1, min(side, 1 - side) * 5)
                    for y in 0..<128 {
                        let rise = 1 - Double(y) / 127
                        cg.setFillColor(gray: 1, alpha: CGFloat(fade * fade * (3 - 2 * fade) * pow(max(0, 1 - rise), 2.2) * min(1, 0.35 + rise * 14)))
                        cg.fill(CGRect(x: x, y: y, width: 1, height: 1))
                    }
                }
            }
            return RaceSurfaces.decal(shape, tint: RaceSurfaces.ui([0.105, 0.150, 0.190]), opacity: 0.62)
        }
        stage.draw(veil, along: 1, reach: .always) { mesh in
            for index in 0..<segments {
                func at(_ step: Int, _ y: Float) -> SIMD3<Float> {
                    let angle = sun + 0.62 + (2 * .pi - 1.24) * Float(step) / Float(segments)
                    return [centre.x + sin(angle) * 640, y, centre.y + cos(angle) * 640]
                }
                let a = Float(index) / Float(segments), b = Float(index + 1) / Float(segments)
                mesh.quad(at(index + 1, -1.2), at(index, -1.2), at(index, 44), at(index + 1, 44), tile: RaceTile(low: [b, 0], high: [a, 1]), normal: [0, 1, 0])
            }
        }
    }

    func dome() throws {
        guard var material = Self.graph("HarborSky") as? ShaderGraphMaterial, let picture = RaceTextures.load("harbor_sky.jpg") else { return }
        RaceSurfaces.set(&material, ["Picture": .textureResource(picture)])
        material.faceCulling = .none
        material.writesDepth = false
        var mesh = RaceKitMesh()
        mesh.patch(columns: 72, rows: 18) { column, row in
            let azimuth = Float.pi - 2 * .pi * (Float(column) / 72 - 0.5), level = (-4 + 94 * Float(row) / 18) * .pi / 180
            return (SIMD3<Float>(sin(azimuth) * cos(level), sin(level), cos(azimuth) * cos(level)) * 1_500, [Float(column) / 72, min(0.999, Float(row) / 18 * 94 / 90)])
        }
        let entity = ModelEntity(mesh: try mesh.layered(name: "dock.sky"), materials: [material])
        entity.name = "dock.sky"
        stage.root.addChild(entity)
    }

    func sea() throws {
        let level = Float(stage.atmosphere.waterLevel)
        var material: any RealityKit.Material
        if var graph = Self.graph("HarborWater") as? ShaderGraphMaterial, let waves = RaceTextures.load("harbor_waves_norm.jpg", raw: true) {
            let centre = SIMD2<Float>(Float(stage.lane.low.x + stage.lane.high.x) / 2, Float(stage.lane.low.y + stage.lane.high.y) / 2)
            RaceSurfaces.set(&graph, ["Relief": .textureResource(waves), "Deep": RaceSurfaces.color([0.006, 0.020, 0.024]), "Chop": .float(0.34), "Centre": .simd2Float(centre), "Gain": .float(1.5)])
            if let city = RaceTextures.load("harbor_glimmer.jpg") { RaceSurfaces.set(&graph, ["City": .textureResource(city)]) }
            material = graph
        } else {
            var plain = RaceSurfaces.solid(UIColor(red: 0.05, green: 0.11, blue: 0.13, alpha: 1), metallic: 0.6, roughness: 0.14)
            if let waves = RaceTextures.load("harbor_waves_norm.jpg", raw: true) {
                plain.normal = .init(texture: .init(waves, sampler: RaceSurfaces.tiling))
                plain.textureCoordinateTransform = .init(scale: [0.03, 0.03])
            }
            material = plain
        }
        var mesh = RaceKitMesh()
        let far: Float = 1_500, step = 10
        mesh.patch(columns: step, rows: step) { column, row in
            let x = -far + 2 * far * Float(row) / Float(step), z = -far + 2 * far * Float(column) / Float(step)
            return ([x, level, z], [x, z])
        }
        let entity = ModelEntity(mesh: try material is PhysicallyBasedMaterial ? mesh.resource(name: "water") : mesh.layered(name: "water"), materials: [material])
        entity.name = "water"
        stage.root.addChild(entity)
    }
}
