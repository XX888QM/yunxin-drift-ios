import RealityKit
import simd

struct RaceDockHull {
    let length: Float
    let half: Float
    let freeboard: Float

    func bottom(_ z: Float) -> Float { -1.5 + 5.2 * RaceDockyard.ease(1 - z / 18) }

    func deck(_ z: Float) -> Float { freeboard + 4.2 * RaceDockyard.ease((z / length - 0.84) / 0.03) }

    func breadth(_ z: Float, _ y: Float) -> Float {
        let rise = max(0, min(1, y / freeboard)), bow = max(0, (z / length - 0.78) / 0.22), stern = max(0, 1 - z / 6)
        let fine = 1 - pow(bow, 1.7 + 1.5 * rise), round = (1 - stern * stern).squareRoot()
        return half * max(0.012, fine) * (0.86 + 0.14 * round) * (1 - 0.30 * (1 - rise) * pow(max(0, 1 - z / 34), 1.5))
    }

    func point(_ z: Float, _ y: Float, _ side: Float, out: Float = 0) -> SIMD3<Float> {
        let rake = max(0, z / length - 0.93) / 0.07 * max(0, min(1, y / freeboard)) * 8.5 - max(0, 1 - z / 6) * max(0, y - 3.7) * 0.16
        let spot = SIMD3<Float>(side * breadth(z, y), y, z - length / 2 + rake)
        return out == 0 ? spot : spot + normal(z, y, side) * out
    }

    func normal(_ z: Float, _ y: Float, _ side: Float) -> SIMD3<Float> {
        let after = point(min(length, z + 1), y, side), before = point(max(0, z - 1), y, side)
        let above = point(z, min(freeboard, y + 0.8), side), below = point(z, max(0, y - 0.8), side)
        return simd_normalize(simd_cross(after - before, above - below) * -side)
    }

    var stations: [Float] {
        var marks: [Float] = [0, 1.2, 2.4, 3.6, 6, 9, 12]
        while let last = marks.last, last < length { marks.append(min(length, last + (last < length * 0.76 ? 6 : 3))) }
        return marks
    }
}

extension RaceDockyard {
    func ship(_ base: RaceFrame, length: Float, beam wide: Float, freeboard: Float = 13, bays: Int, tiers: ClosedRange<Int>, seed: Int, houseAt: Float = -0.26, funnelAt: Float? = nil,
              skin: RaceDockCell = .hull, quay: Float = 1, name: SIMD4<Float>, teal: Bool = false) {
        let half = wide / 2, shape = RaceDockHull(length: length, half: half, freeboard: freeboard), marks = shape.stations
        var dice = RaceDice(seed)
        func at(_ local: SIMD3<Float>) -> SIMD3<Float> { base.point(local.x, local.y, local.z) }
        func turn(_ local: SIMD3<Float>) -> SIMD3<Float> { base.right * local.x + base.up * local.y + base.forward * local.z }
        for index in 0..<(marks.count - 1) {
            let a = marks[index], b = marks[index + 1], centre = base.point(0, 0, (a + b) / 2 - length / 2)
            let from = a.truncatingRemainder(dividingBy: 6) / 6, to = from + (b - a) / 6
            for side: Float in [-1, 1] {
                sheet(.walls, at: centre) { mesh in
                    for band in 0..<4 {
                        let u = Float(band) / 4, v = Float(band + 1) / 4
                        func rise(_ z: Float, _ t: Float) -> Float { let low = max(2, shape.bottom(z)); return low + (shape.deck(z) - low) * t }
                        let corners = side > 0 ? [(b, u), (a, u), (a, v), (b, v)] : [(a, u), (b, u), (b, v), (a, v)]
                        let spots = corners.map { at(shape.point($0.0, rise($0.0, $0.1), side)) }, first = mesh.positions.count
                        mesh.quad(spots[0], spots[1], spots[2], spots[3], tile: side > 0 ? skin.part(1 - to, u, 1 - from, v) : skin.part(from, u, to, v))
                        for corner in 0..<4 { mesh.normals[first + corner] = turn(shape.normal(corners[corner].0, rise(corners[corner].0, corners[corner].1), side)) }
                    }
                }
                let low = (shape.bottom(a), shape.bottom(b)), high = (max(2, shape.bottom(a)), max(2, shape.bottom(b)))
                if high.0 - low.0 > 0.02 || high.1 - low.1 > 0.02 {
                    paint(.boot, at: centre) { mesh in
                        let p = at(shape.point(a, low.0, side)), q = at(shape.point(b, low.1, side)), r = at(shape.point(b, high.1, side)), s = at(shape.point(a, high.0, side)), tile = RaceTile(low: [a, 0], high: [b, 3.5])
                        if side > 0 { mesh.quad(q, p, s, r, tile: tile) } else { mesh.quad(p, q, r, s, tile: tile) }
                    }
                }
                if a > length * 0.82 {
                    paint(.white, at: centre) { $0.bar(at(shape.point(a, shape.deck(a), side) + [0, 0.45, 0]), at(shape.point(b, shape.deck(b), side) + [0, 0.45, 0]), 0.3, 1.1) }
                } else if side == quay {
                    paint(.white, at: centre, reach: .distant) { mesh in
                        let p = shape.point(a, shape.deck(a), side), q = shape.point(b, shape.deck(b), side)
                        for y: Float in [0.55, 1.1] { mesh.tube(at(p + [0, y, 0]), at(q + [0, y, 0]), radius: 0.035, sides: 4) }
                        mesh.tube(at(p), at(p + [0, 1.1, 0]), radius: 0.035, sides: 4)
                    }
                }
            }
            paint(.green, at: centre) { mesh in
                mesh.quad(at(shape.point(a, shape.deck(a), -1)), at(shape.point(b, shape.deck(b), -1)), at(shape.point(b, shape.deck(b), 1)), at(shape.point(a, shape.deck(a), 1)), tile: RaceTile(low: .zero, high: [6, wide]))
            }
            if a < 18 {
                paint(.boot, at: centre) { mesh in
                    mesh.quad(at(shape.point(a, shape.bottom(a), -1)), at(shape.point(a, shape.bottom(a), 1)), at(shape.point(b, shape.bottom(b), 1)), at(shape.point(b, shape.bottom(b), -1)), tile: RaceTile(low: .zero, high: [wide, 6]))
                }
            }
        }
        transom(base, shape, skin)
        forecastle(base, shape, quay)
        for side in [quay] {
            lettering(.name, base, shape, from: name.x, to: name.y, low: name.z, high: name.w, side: side, glow: 0.85)
            lettering(.draught, base, shape, from: name.y + 5, to: name.y + 7.5, low: 0, high: 6.2, side: side, glow: 0.04)
            for slot in 0..<3 {
                let z = 8 + Float(slot) * 5.2
                func strip(_ skin: RaceDockPaint, _ z0: Float, _ z1: Float, _ y0: Float, _ y1: Float, _ out: Float) {
                    paint(skin, at: at(shape.point(z, 9, side))) { mesh in
                        let p = at(shape.point(z0, y0, side, out: out)), q = at(shape.point(z1, y0, side, out: out)), r = at(shape.point(z1, y1, side, out: out)), s = at(shape.point(z0, y1, side, out: out))
                        if side > 0 { mesh.quad(q, p, s, r) } else { mesh.quad(p, q, r, s) }
                    }
                }
                strip(.white, z - 0.15, z + 4.15, freeboard - 3.55, freeboard - 1.05, 0.05)
                strip(.black, z, z + 4, freeboard - 3.4, freeboard - 1.2, 0.09)
                strip(.cabinGlow, z + 0.3, z + 3.7, freeboard - 1.75, freeboard - 1.4, 0.12)
            }
        }
        cargo(base, shape, bays: bays, tiers: tiers, seed: seed, dice: &dice, teal: teal, gaps: [(houseAt * length, 13), ((funnelAt ?? houseAt) * length - (funnelAt == nil ? 17 : 0), 11)])
        bridge(base.moved(0, freeboard, houseAt * length), wide: wide, quay: quay, teal: teal)
        let funnel = base.moved(0, freeboard, funnelAt.map { $0 * length } ?? houseAt * length - 17)
        paint(.white, at: funnel.origin) { $0.box(funnel.moved(0, 9, 0), size: [15, 18, 9]) }
        paint(.navy, at: funnel.origin) { $0.box(funnel.moved(0, 22, 0), size: [7, 10, 8], bevel: 0.6) }
        paint(.orange, at: funnel.origin) { $0.box(funnel.moved(0, 23.6, 0), size: [7.1, 2.6, 8.1], bevel: 0.6) }
        paint(.black, at: funnel.origin) { mesh in for x: Float in [-1.6, 0, 1.6] { mesh.tube(funnel.point(x, 26, 0), funnel.point(x, 29.4, -0.6), radius: 0.55, sides: 8, capped: true) } }
        for side: Float in [-1, 1] {
            for step in 0..<Int(length / 22) {
                let z = length * 0.06 + Float(step) * 22, edge = shape.breadth(z, freeboard), foot = base.point(side * (edge - 0.3), shape.deck(z), z - length / 2)
                paint(.galvanised, at: foot, reach: .distant) { $0.tube(foot, foot + [0, 2.7, 0], radius: 0.06, sides: 5) }
                paint(teal ? .coolLens : .sodiumLens, at: foot) { $0.box(RaceFrame(origin: foot + [0, 2.75, 0], right: base.right, forward: base.forward), size: [0.34, 0.18, 0.34]) }
                lamp(foot + base.right * side * 0.9 + [0, 1.6, 0], reach: 12, power: 0.5, cool: teal)
                if side != quay { glint(foot, tall: 15, kind: teal ? 1 : 0, power: 0.5) }
            }
        }
        for step in 0..<Int(length / 24) {
            let z = 12 + Float(step) * 24, foot = base.point(quay * (half + 6.4), 1.0, z - length / 2), cool = teal
            flood(foot + [0, 0.7, 0], aim: base.point(quay * half, 7, z - length / 2), size: 0.8, cool: cool)
            lamp(foot + [0, 2.2, 0], reach: 20, power: 1.0, cool: cool)
        }
        for (z, power, cool) in [(length * 0.86, Float(1.0), teal), (length * 0.93, 0.9, teal), (length * 0.99, 1.1, teal)] {
            lamp(base.point(quay * (shape.breadth(z, 7) + 9), 4.0, z - length / 2), reach: 27, power: power, cool: cool)
        }
        block(base, [wide * 0.96, freeboard + 12, length * 0.86], shadow: false)
        stage.featureCount += 1
    }

    private func lettering(_ design: RaceDockSign, _ base: RaceFrame, _ shape: RaceDockHull, from: Float, to: Float, low: Float, high: Float, side: Float, glow: Float) {
        let columns = max(2, Int((to - from) / 1.6)), rows = 4, tile = design.tile
        sheet(.signs, at: base.point(0, 0, (from + to) / 2 - shape.length / 2)) { mesh in
            for column in 0..<columns {
                for row in 0..<rows {
                    let a = Float(column) / Float(columns), b = Float(column + 1) / Float(columns), c = Float(row) / Float(rows), d = Float(row + 1) / Float(rows)
                    func spot(_ t: Float, _ v: Float) -> SIMD3<Float> {
                        let local = shape.point(side > 0 ? to + (from - to) * t : from + (to - from) * t, low + (high - low) * v, side, out: 0.14)
                        return base.point(local.x, local.y, local.z)
                    }
                    let size = tile.high - tile.low, first = mesh.positions.count
                    mesh.quad(spot(a, c), spot(b, c), spot(b, d), spot(a, d), tile: RaceTile(low: tile.low + size * [a, c], high: tile.low + size * [b, d]))
                    for index in first..<mesh.positions.count { mesh.extras[index] = [glow, 1] }
                }
            }
        }
    }

    private func transom(_ base: RaceFrame, _ shape: RaceDockHull, _ skin: RaceDockCell) {
        let spot = base.point(0, 6, -shape.length / 2), low = shape.bottom(0), high = shape.freeboard, deck = high - 1.5, sill = high - 4.6
        func at(_ share: Float, _ y: Float) -> SIMD3<Float> { let edge = shape.point(0, y, 1); return base.point(edge.x * share, edge.y, edge.z) }
        sheet(.walls, at: spot) { mesh in
            let solid: [(Float, Float, Float, Float)] = [(-1, 1, low, sill), (-1, 1, deck, high)] + [(Float(-1), Float(-0.84)), (-0.31, -0.23), (0.23, 0.31), (0.84, 1)].map { ($0.0, $0.1, sill, deck) }
            for (from, to, y0, y1) in solid {
                let count = max(1, Int((to - from) * 3))
                for step in 0..<count {
                    let a = from + (to - from) * Float(step) / Float(count), b = from + (to - from) * Float(step + 1) / Float(count)
                    mesh.quad(at(b, y0), at(a, y0), at(a, y1), at(b, y1), tile: skin.part(0, (y0 - low) / (high - low), 1, (y1 - low) / (high - low)))
                }
            }
        }
        let room = base.moved(0, 0, -shape.length / 2 + 4.5), reach = shape.half * 0.80
        paint(.cream, at: spot) { mesh in
            mesh.panel(room.turned(.pi).moved(0, (sill + deck) / 2, 0), width: reach * 2, height: deck - sill)
            mesh.box(room.moved(0, sill - 0.1, -2.8), size: [reach * 2, 0.2, 5.8])
        }
        paint(.cabinGlow, at: spot) { mesh in for x in stride(from: -reach * 0.8, through: reach * 0.8, by: reach * 0.4) { mesh.box(room.moved(x, deck - 0.1, -2.6), size: [2.2, 0.12, 0.3], base: true) } }
        paint(.green, at: spot) { mesh in
            for x in stride(from: -reach * 0.75, through: reach * 0.75, by: reach * 0.5) {
                mesh.wheel(room.point(x, sill + 0.9, -2.4), axis: base.right, radius: 0.75, width: 2.2, sides: 12)
                mesh.box(room.moved(x + 1.6, sill + 0.7, -2.4), size: [0.8, 1.4, 1.3], bevel: 0.05)
            }
        }
        paint(.white, at: spot) { mesh in
            for y: Float in [0.55, 1.1] { mesh.tube(at(-0.99, high) + [0, y, 0], at(0.99, high) + [0, y, 0], radius: 0.04, sides: 4) }
            for step in 0...12 { let p = at(-0.99 + Float(step) * 0.165, high); mesh.tube(p, p + [0, 1.1, 0], radius: 0.035, sides: 4) }
            mesh.bar(at(-0.84, sill), at(0.84, sill), 0.24, 0.24)
        }
        paint(.boot, at: spot) { mesh in
            mesh.box(base.moved(0, 0.8, -shape.length / 2 + 2.4), size: [0.7, 5.6, 4.6], bevel: 0.2, base: true)
            mesh.tube(base.point(0, 0.2, -shape.length / 2 + 7), base.point(0, 0.2, -shape.length / 2 + 18), radius: 1.3, tip: 2.4, sides: 12)
        }
        paint(.rail, at: spot) { mesh in
            let hub = base.moved(0, 0.2, -shape.length / 2 + 6.4)
            mesh.tube(hub.point(0, 0, 0.8), hub.point(0, 0, -0.8), radius: 0.8, tip: 0.3, sides: 12, capped: true)
            for blade in 0..<5 {
                let angle = Float(blade) / 5 * 2 * .pi, way = base.right * cos(angle) + base.up * sin(angle)
                mesh.bar(hub.origin + way * 0.5, hub.origin + way * 3.4, 0.18, 1.5, toward: base.right * -sin(angle) + base.up * cos(angle) + base.forward * 0.8)
            }
        }
        let middle = (low + sill) / 2, face = base.moved(0, middle, shape.point(0, middle, 1).z - 0.12).turned(.pi).tipped(0.158)
        post(.port, on: face, width: 12.5, glow: 0.7)
        paint(.coolLens, at: spot) { $0.box(RaceFrame(origin: at(0, high) + [0, 1.5, 0]), size: [0.4, 0.4, 0.4]) }
        lamp(room.point(0, (sill + deck) / 2, -2.6), reach: 12, power: 1.0)
        for x: Float in [-0.6, 0, 0.6] { lamp(base.point(x * shape.half, 4, -shape.length / 2 - 9), reach: 20, power: 0.8, cool: true) }
    }

    private func forecastle(_ base: RaceFrame, _ shape: RaceDockHull, _ quay: Float) {
        let length = shape.length, spot = base.point(0, 0, length * 0.45)
        paint(.boot, at: spot) { mesh in
            mesh.lathe(RaceFrame(origin: base.point(0, -1.0, length / 2), right: base.right, up: base.forward, forward: -base.up), profile: [[2.6, -9], [2.7, -3], [2.5, 0.4], [1.9, 2.4], [0.9, 3.7], [0, 4.1]], sides: 14)
        }
        paint(.yellow, at: spot) { mesh in
            let mast = base.moved(0, shape.freeboard + 4, length * 0.44)
            mesh.bar(mast.point(0, 0, 0), mast.point(0, 13, 0), 0.6, 0.6)
            mesh.bar(mast.point(-2.2, 9, 0), mast.point(2.2, 9, 0), 0.25, 0.25)
        }
        flood(base.point(0, shape.freeboard + 15, length * 0.44), aim: base.point(0, shape.freeboard, length * 0.40), size: 1.1, cool: true)
        lamp(base.point(0, shape.freeboard + 15, length * 0.43), reach: 30, power: 0.9, cool: true)
        for side: Float in [-1, 1] {
            let z = length * 0.970, y = shape.freeboard - 1.4, out = shape.normal(z, y, side), level = simd_normalize(SIMD3<Float>(-out.z, 0, out.x))
            func at(_ x: Float, _ y: Float, _ o: Float) -> SIMD3<Float> { let local = shape.point(z, shape.freeboard - 1.4, side) + level * x + [0, y, 0] + out * o; return base.point(local.x, local.y, local.z) }
            paint(.dark, at: spot) { mesh in
                mesh.tube(at(0, 0.5, -0.2), at(0, 0.5, 0.35), radius: 1.15, sides: 14, capped: true)
                mesh.bar(at(0, 0.5, 0.45), at(0, -3.0, 0.8), 0.34, 0.34)
                for x: Float in [-1, 1] { mesh.bar(at(0, -3.0, 0.8), at(x * 1.7, -1.6, 0.75), 0.42, 0.5) }
                mesh.bar(at(-1.2, -3.1, 0.8), at(1.2, -3.1, 0.8), 0.5, 0.5, capped: true)
            }
        }
        paint(.rope, at: spot) { mesh in
            func line(_ z: Float, _ foot: Float, _ sag: Float) {
                let edge = shape.point(z, shape.deck(z) - (z < 30 ? 2.6 : -0.2), quay)
                mesh.rope(base.point(edge.x, edge.y, edge.z), base.point(quay * (shape.half + 5.4), 1.6, foot), sag: sag, radius: 0.075)
            }
            for (index, foot) in [length / 2 + 9, length / 2 + 4, length * 0.36, length * 0.28].enumerated() { line(length * (0.955 - Float(index) * 0.012), foot, 1.0 + Float(index) * 0.2) }
            for (index, foot) in [-length / 2 - 7, -length / 2 - 2, -length * 0.38, -length * 0.31].enumerated() { line(9 + Float(index) * 5, foot, 1.0 + Float(index) * 0.2) }
        }
    }

    private func cargo(_ base: RaceFrame, _ shape: RaceDockHull, bays: Int, tiers: ClosedRange<Int>, seed: Int, dice: inout RaceDice, teal: Bool, gaps: [(Float, Float)]) {
        let bay: Float = 14.2, rows = max(6, Int(shape.half * 2 / 2.56)), length = shape.length, freeboard = shape.freeboard
        var z = length * 0.33
        for index in 0..<bays {
            for (place, room) in gaps where abs(z - place) < room { z = place - room - 1 - bay / 2 }
            guard z > -length / 2 + 14 else { break }
            let narrow = max(4, min(rows, Int(shape.breadth(z + length / 2, freeboard) * 2 / 2.56)))
            let top = max(tiers.lowerBound, min(tiers.upperBound, tiers.upperBound - (index == 0 ? 2 : 0) - dice.pick(3)))
            stack(base.moved(0, freeboard + 1.5, z), rows: narrow, bays: 1, tiers: max(1, top - 1)...top, seed: seed * 31 + index, gap: 0.08, shadow: false, solid: false)
            paint(.grey, at: base.point(0, 0, z)) { mesh in
                mesh.box(base.moved(0, freeboard + 0.75, z), size: [Float(narrow) * 2.52, 1.5, 12.6])
                for x in stride(from: -Float(narrow) * 1.26, through: Float(narrow) * 1.26, by: Float(narrow) * 0.63) { mesh.bar(base.point(x, freeboard, z + bay / 2), base.point(x, freeboard + 8.2, z + bay / 2), 0.35, 0.6) }
                for y: Float in [4.0, 8.2] { mesh.bar(base.point(-Float(narrow) * 1.26, freeboard + y, z + bay / 2), base.point(Float(narrow) * 1.26, freeboard + y, z + bay / 2), 0.7, 0.22) }
            }
            for side: Float in [-1, 1] { lamp(base.point(side * (Float(narrow) * 1.28 + 5), freeboard + 9, z + bay / 2), reach: 13, power: 0.55, cool: teal) }
            z -= bay
        }
    }

    private func bridge(_ tower: RaceFrame, wide: Float, quay: Float, teal: Bool) {
        let floors: Float = 27, deep: Float = 12, span = wide - 4, spot = tower.origin
        for level in 0..<3 {
            for (turn, long, off) in [(Float(0), span, deep / 2), (.pi, span, deep / 2), (.pi / 2, deep, span / 2), (-.pi / 2, deep, span / 2)] {
                let face = tower.moved(0, Float(level) * 9, 0).turned(turn).moved(0, 0, off), count = max(1, Int((long / 12).rounded()))
                for column in 0..<count {
                    let size = long / Float(count), tile = RaceDockCell.bridge.tile
                    wall((column + level) % 2 == 0 ? tile : tile.mirrored, on: face.moved((Float(column) - Float(count - 1) / 2) * size, 0, 0), width: size, height: 9)
                }
            }
        }
        paint(.white, at: spot) { mesh in
            mesh.box(tower.moved(0, floors + 0.2, 0), size: [wide - 3, 0.5, deep + 1], base: true)
            mesh.box(tower.moved(0, floors + 0.85, 0.5), size: [span, 1.0, 8.4])
            mesh.box(tower.moved(0, floors + 3.35, 0.5), size: [span + 0.8, 0.5, 9.2], bevel: 0.08, base: true)
            for side: Float in [-1, 1] {
                mesh.box(tower.moved(side * (wide / 2 - 0.2), floors + 0.5, 1.8), size: [4.4, 0.35, 3.6], base: true)
                mesh.box(tower.moved(side * (wide / 2 + 1.8), floors + 1.2, 1.8), size: [0.25, 1.2, 3.6])
                mesh.bar(tower.point(side * (wide / 2 + 1.0), floors + 0.4, 1.8), tower.point(side * (span / 2), floors - 3.2, 1.8), 0.3, 0.4)
            }
            for x in stride(from: -span / 2, through: span / 2, by: 1.6) { for z: Float in [4.73, -3.73] { mesh.box(tower.moved(x, floors + 2.2, z), size: [0.14, 1.9, 0.10]) } }
            mesh.bar(tower.point(0, floors + 3.6, -1), tower.point(0, floors + 14, -1), 0.7, 0.9, pieces: 2)
            for y: Float in [7.5, 10] { mesh.bar(tower.point(-3.4, floors + y, -1), tower.point(3.4, floors + y, -1), 0.24, 0.3) }
            mesh.box(tower.moved(0, floors + 12.2, -0.4), size: [4.6, 0.35, 0.4], base: true)
            mesh.lathe(tower.moved(5, floors + 3.6, 0), profile: [[0, 0], [0.9, 0.3], [1.1, 1.1], [0.8, 1.9], [0, 2.2]], sides: 12)
        }
        paint(.glass, at: spot) { $0.box(tower.moved(0, floors + 2.2, 0.5), size: [span - 0.1, 1.8, 8.3]) }
        paint(.tarp, at: spot) { mesh in for x in stride(from: -span / 2 + 3, through: span / 2 - 3, by: 5.5) { mesh.box(tower.moved(x, floors + 1.75, 4.66), size: [1.3, 0.4, 0.05]) } }
        paint(.cabinGlow, at: spot) { mesh in for x in stride(from: -span / 2 + 3, through: span / 2 - 3, by: 5.5) { mesh.box(tower.moved(x + 0.4, floors + 1.62, 4.68), size: [0.6, 0.14, 0.05]) } }
        for side: Float in [-1, 1] {
            let boat = tower.moved(side * (span / 2 + 1.7), 11.2, 0)
            paint(.orange, at: spot) { mesh in
                mesh.lathe(RaceFrame(origin: boat.origin, right: tower.right, up: tower.forward, forward: -tower.up), profile: [[0, -3.9], [0.95, -3.3], [1.35, -1.6], [1.35, 1.6], [0.95, 3.3], [0, 3.9]], sides: 14)
                mesh.box(boat.moved(0, 1.2, 1.6), size: [1.3, 0.8, 1.6], bevel: 0.15)
            }
            paint(.white, at: spot) { mesh in
                for z: Float in [-2.7, 2.7] {
                    mesh.bar(boat.point(-side * 1.6, -2.2, z), boat.point(-side * 1.0, 3.0, z), 0.3, 0.4)
                    mesh.bar(boat.point(-side * 1.0, 3.0, z), boat.point(side * 0.3, 2.7, z), 0.26, 0.3)
                    mesh.tube(boat.point(0, 1.3, z), boat.point(0, 2.7, z), radius: 0.05, sides: 4)
                }
            }
        }
        paint(.ladder, at: spot, reach: .distant) { mesh in
            let x = quay * (span / 2 + 0.75)
            for flight in 0..<9 {
                let low = Float(flight) * 3, way: Float = flight.isMultiple(of: 2) ? 1 : -1
                mesh.bar(tower.point(x, low, -4 - way * 1.5), tower.point(x, low + 3, -4 + way * 1.5), 0.9, 0.1)
                for y: Float in [1.0] { mesh.tube(tower.point(x + quay * 0.45, low + y, -4 - way * 1.5), tower.point(x + quay * 0.45, low + 3 + y, -4 + way * 1.5), radius: 0.035, sides: 4) }
                mesh.box(tower.moved(x, low + 3, -4 + way * 2.0), size: [1.4, 0.08, 1.2], base: true)
            }
            let head = tower.point(quay * (wide / 2 + 0.9), 0.4, 11), foot = tower.point(quay * (wide / 2 + 1.4), -spot.y - 0.1, -9)
            mesh.bar(head, foot, 1.0, 0.12, pieces: 3)
            for side: Float in [-0.5, 0.5] { mesh.tube(head + tower.right * side + [0, 1, 0], foot + tower.right * side + [0, 1, 0], radius: 0.035, sides: 4) }
        }
        paint(.beacon, at: spot) { mesh in
            mesh.box(tower.moved(0, floors + 14.3, -1), size: [0.5, 0.5, 0.5])
            mesh.box(tower.moved(-wide / 2 - 1.9, floors + 2.0, 1.8), size: [0.4, 0.5, 0.6])
        }
        paint(.goLight, at: spot) { $0.box(tower.moved(wide / 2 + 1.9, floors + 2.0, 1.8), size: [0.4, 0.5, 0.6]) }
        for x in [-span * 0.3, span * 0.3] {
            for turn in [Float(0), .pi] {
                let side = tower.turned(turn)
                flood(side.point(x, floors - 0.4, deep / 2 + 0.7), aim: side.point(x, 0, deep / 2 + 12), size: 0.8, cool: teal)
                lamp(side.point(x, floors - 3, deep / 2 + 4.5), reach: 17, power: 0.7, cool: teal)
            }
        }
    }

    nonisolated static func ease(_ value: Float) -> Float {
        let t = max(0, min(1, value))
        return t * t * (3 - 2 * t)
    }

    func buoy(_ x: Float, _ z: Float, green: Bool) {
        let base = RaceFrame(origin: [x, -1.3, z], yaw: x), spot = base.origin
        paint(green ? .green : .red, at: spot) { mesh in
            mesh.lathe(base, profile: [[1.5, -0.3], [1.6, 0.5], [1.2, 0.9], [0.5, 1.0]], sides: 12)
            for side in 0..<3 { let place = base.turned(Float(side) * 2.094); mesh.bar(place.point(0, 0.9, 0.9), place.point(0, 4.6, 0.25), 0.14, 0.14) }
            mesh.box(base.moved(0, 3.0, 0), size: [1.0, 1.3, 1.0], bevel: 0.1)
        }
        paint(green ? .goLight : .beacon, at: spot) { $0.box(base.moved(0, 4.95, 0), size: [0.55, 0.55, 0.55]) }
        glint(spot, tall: 5, kind: green ? 3 : 2, power: 0.9)
    }

    func ferry(_ base: RaceFrame) {
        let shape = RaceDockHull(length: 62, half: 7.5, freeboard: 6), marks = shape.stations, spot = base.origin
        func at(_ local: SIMD3<Float>) -> SIMD3<Float> { base.point(local.x, local.y, local.z) }
        paint(.white, at: spot) { mesh in
            for index in 0..<(marks.count - 1) {
                let a = marks[index], b = marks[index + 1]
                for side: Float in [-1, 1] {
                    let p = at(shape.point(a, -1, side)), q = at(shape.point(b, -1, side)), r = at(shape.point(b, 5, side)), s = at(shape.point(a, 5, side))
                    if side > 0 { mesh.quad(q, p, s, r) } else { mesh.quad(p, q, r, s) }
                }
                mesh.quad(at(shape.point(a, 5, -1)), at(shape.point(b, 5, -1)), at(shape.point(b, 5, 1)), at(shape.point(a, 5, 1)), normal: [0, 1, 0])
            }
            for (y, long) in [(Float(10.4), Float(44)), (15.6, 32)] { mesh.box(base.moved(0, y, -3), size: [13.4, 0.35, long], base: true) }
            mesh.bar(base.point(0, 15, 6), base.point(0, 23, 5), 0.4, 0.5)
        }
        for (level, long) in [(Float(5), Float(42)), (10.5, 30)] {
            for (turn, size, off) in [(Float.pi / 2, long, Float(6)), (-.pi / 2, long, 6), (0, 12, long / 2), (.pi, 12, long / 2)] {
                let count = max(1, Int(size / 10))
                for column in 0..<count { wall(RaceDockCell.offices.part(0.01, 0.35, 0.99, 0.98), on: base.moved(0, level, -3).turned(turn).moved((Float(column) - Float(count - 1) / 2) * size / Float(count), 0, off), width: size / Float(count), height: 5) }
            }
        }
        paint(.orange, at: spot) { $0.box(base.moved(0, 18.4, -9), size: [4, 5.6, 5], bevel: 0.5) }
        paint(.goLight, at: spot) { $0.box(base.moved(7, 14, 10), size: [0.6, 0.6, 0.6]) }
        paint(.beacon, at: spot) { $0.box(base.moved(-7, 14, 10), size: [0.6, 0.6, 0.6]) }
        paint(.warmLens, at: spot) { mesh in for z: Float in [-22, -11, 0, 11, 20] { for x: Float in [-7, 7] { mesh.box(base.moved(x, 5.6, z), size: [0.4, 0.3, 0.8]) } } }
        for z: Float in [-22, -14, -6, 2, 10, 18] { for x: Float in [-8, 8] { glint(base.point(x, 0, z), tall: 9, kind: 0, power: 0.75) } }
        for z: Float in [-20, 0, 20] { for x: Float in [-14, 14] { lamp(base.point(x, 5, z), reach: 18, power: 0.7) } }
        stage.featureCount += 1
    }

    func tug(_ base: RaceFrame, paint skin: RaceDockPaint) {
        let spot = base.origin
        func rim(_ t: Float, _ y: Float) -> SIMD3<Float> {
            let z = -11 + 22 * t, wide = 3.9 * (1 - pow(max(0, (t - 0.55) / 0.45), 2.2)) * (0.86 + 0.14 * min(1, t * 6)) * (0.82 + 0.18 * y / 2.4)
            return SIMD3(wide, y + pow(max(0, t - 0.5) * 2, 2) * 1.3 * (y > 0.5 ? 1 : 0), z)
        }
        paint(skin, at: spot) { mesh in
            for step in 0..<14 {
                let a = Float(step) / 14, b = Float(step + 1) / 14
                let p = rim(a, -1), q = rim(b, -1), r = rim(b, 2.4), s = rim(a, 2.4)
                mesh.quad(base.point(q.x, q.y, q.z), base.point(p.x, p.y, p.z), base.point(s.x, s.y, s.z), base.point(r.x, r.y, r.z), tile: RaceTile(low: .zero, high: [1.6, 3.4]))
                mesh.quad(base.point(-p.x, p.y, p.z), base.point(-q.x, q.y, q.z), base.point(-r.x, r.y, r.z), base.point(-s.x, s.y, s.z), tile: RaceTile(low: .zero, high: [1.6, 3.4]))
            }
            mesh.box(base.moved(0, 0.7, -11), size: [6.0, 3.4, 0.1])
        }
        paint(.grey, at: spot) { mesh in
            for step in 0..<14 {
                let r = rim(Float(step + 1) / 14, 2.2), s = rim(Float(step) / 14, 2.2)
                mesh.quad(base.point(s.x, s.y, s.z), base.point(r.x, r.y, r.z), base.point(-r.x, r.y, r.z), base.point(-s.x, s.y, s.z), tile: RaceTile(low: .zero, high: [2, 7]))
            }
        }
        paint(.rubber, at: spot) { mesh in
            for step in 0..<14 {
                let r = rim(Float(step + 1) / 14, 2.4), s = rim(Float(step) / 14, 2.4)
                for side: Float in [-1, 1] { mesh.tube(base.point(side * s.x, s.y, s.z), base.point(side * r.x, r.y, r.z), radius: 0.30, sides: 6) }
            }
        }
        let cabin = base.moved(0, 2.3, 1.5)
        paint(.white, at: spot) { mesh in
            mesh.box(cabin.moved(0, 1.35, -1), size: [4.8, 2.7, 9], bevel: 0.1)
            mesh.box(cabin.moved(0, 5.5, 0.8), size: [3.7, 0.2, 3.9], base: true)
            mesh.bar(cabin.point(0, 5.6, 0), cabin.point(0, 10.5, -0.4), 0.2, 0.24)
            for y: Float in [7.4, 8.8] { mesh.bar(cabin.point(-1.2, y, -0.2), cabin.point(1.2, y, -0.2), 0.08, 0.1) }
        }
        for (turn, wide, off) in [(Float(0), Float(3.3), Float(1.75)), (.pi, 3.3, 1.75), (.pi / 2, 3.5, 1.65), (-.pi / 2, 3.5, 1.65)] {
            wall(RaceDockCell.cab.tile, on: cabin.moved(0, 2.7, 0.8).turned(turn).moved(0, 0, off), width: wide, height: 2.75)
        }
        paint(.orange, at: spot) { $0.lathe(cabin.moved(0, 2.7, -3.6), profile: [[0.75, 0], [0.70, 2.8], [0.55, 2.9]], sides: 12) }
        paint(.sodiumLens, at: spot) { mesh in for y: Float in [7.6, 9.0] { mesh.box(cabin.moved(0, y, 0), size: [0.3, 0.22, 0.3]) } }
        flood(cabin.point(0, 6.2, -1.2), aim: cabin.point(0, 0, -9), size: 0.6)
        lamp(cabin.point(0, 6, -3), reach: 14, power: 0.9)
        for y: Float in [7, 10] { glint(base.point(0, 0, 0), tall: y, kind: y > 8 ? 0 : 1, power: 0.8) }
        stage.featureCount += 1
    }

    func barge(_ base: RaceFrame, length: Float, wide: Float, seed: Int) {
        let spot = base.origin
        paint(.rust, at: spot) { $0.box(base.moved(0, 0.6, 0), size: [wide, 3.2, length], bevel: 0.2) }
        paint(.rubber, at: spot) { mesh in for z in stride(from: -length / 2 + 2, through: length / 2 - 2, by: 5) { for x in [-wide / 2, wide / 2] { mesh.wheel(base.point(x, 1.1, z), axis: base.right, radius: 0.55, width: 0.34, sides: 10) } } }
        stack(base.moved(0, 2.2, 0), rows: max(2, Int(wide / 2.7)), bays: max(1, Int(length / 13)), tiers: 1...2, seed: seed, shadow: false, solid: false)
    }
}
