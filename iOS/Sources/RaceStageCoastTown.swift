import RealityKit
import UIKit
import simd

struct RaceCoastHouse {
    enum Roof { case gable, flat, terrace, hip }
    var frame: RaceFrame
    var bays: Int
    var deep: Int
    var floors: Int
    var tone: RaceCoastTone
    var roof: Roof
    var shop = false
    var seed: Int
    var near = false
    var left = 0
    var right = 0
    var back = true
    var blooms = false

    static let cell: Float = 2.9
    var size: SIMD3<Float> { [Float(bays) * Self.cell, Float(floors) * Self.cell, Float(deep) * Self.cell] }
    var spot: SIMD2<Double> { SIMD2(Double(frame.origin.x), Double(frame.origin.z)) }
}

struct RaceCoastShadows {
    var blocks = [(origin: SIMD3<Float>, right: SIMD3<Float>, forward: SIMD3<Float>, half: SIMD2<Float>, top: Float)]()
    let sun: SIMD3<Float>

    mutating func add(_ house: RaceCoastHouse) {
        blocks.append((house.frame.origin, house.frame.right, house.frame.forward, SIMD2(house.size.x, house.size.z) / 2, house.size.y + (house.roof == .gable || house.roof == .hip ? 1.2 : 0.4)))
    }

    func light(_ point: SIMD3<Float>, normal: SIMD3<Float>) -> Float {
        guard simd_dot(normal, sun) > 0.02 else { return 1 }
        let start = point + normal * 0.25
        for block in blocks {
            let gap = start - block.origin
            guard simd_length_squared(SIMD2(gap.x, gap.z)) < 1_600 else { continue }
            let p = SIMD3(simd_dot(gap, block.right), gap.y, simd_dot(gap, block.forward)), d = SIMD3(simd_dot(sun, block.right), sun.y, simd_dot(sun, block.forward))
            var enter: Float = 0, leave: Float = 200
            for (axis, low, high) in [(0, -block.half.x, block.half.x), (1, -6, block.top), (2, -block.half.y, block.half.y)] {
                if abs(d[axis]) < 1e-5 {
                    if p[axis] < low || p[axis] > high { leave = -1 }
                    continue
                }
                let a = (low - p[axis]) / d[axis], b = (high - p[axis]) / d[axis]
                enter = max(enter, min(a, b))
                leave = min(leave, max(a, b))
            }
            if leave > enter { return 0.12 }
        }
        return 1
    }
}

extension RaceStage {
    func build(_ houses: [RaceCoastHouse], reach: RaceReach, together: Bool = false) {
        var shadows = RaceCoastShadows(sun: simd_normalize(atmosphere.sunDirection))
        for house in houses { shadows.add(house) }
        for house in houses {
            if together { trim(along: 0, reach: reach) { shell(&$0, house, shadows) } } else { trim(at: house.spot, reach: reach) { shell(&$0, house, shadows) } }
            let size = house.size
            shade.prism(house.spot, size: SIMD2(Double(size.x), Double(size.z)), yaw: atan2(house.frame.forward.x, house.frame.forward.z), height: Double(size.y) + 0.8)
            shade.contact(house.spot, radius: Double(max(size.x, size.z)) * 0.8, strength: 0.4)
            if house.near { dressFront(house) }
            featureCount += 1
        }
    }

    private func shell(_ mesh: inout RaceKitMesh, _ house: RaceCoastHouse, _ shadows: RaceCoastShadows) {
        var dice = RaceDice(house.seed)
        let frame = house.frame, unit = RaceCoastHouse.cell, size = house.size
        let windows: [RaceCoastCell] = [.shuttersGreen, .shuttersBlue, .shuttersShut, .stoneWindow], main = windows[dice.pick(4)], other = windows[dice.pick(4)]
        func face(_ side: RaceFrame, _ columns: Int, front: Bool, from: Int = 0) {
            let half = Float(columns) * unit / 2
            var skip = false
            for column in 0..<columns {
                for floor in min(from, house.floors)..<house.floors {
                    let x0 = -half + Float(column) * unit, y0 = Float(floor) * unit
                    var cell = RaceCoastCell.plaster
                    if floor == 0, front {
                        if house.shop {
                            if skip {
                                cell = .shopRight
                            } else if column + 1 < columns, column % 3 == 0 {
                                cell = .shopLeft
                            } else {
                                cell = [.arcade, .door, .archDoor][dice.pick(3)]
                            }
                        } else {
                            cell = column == columns / 2 ? [.door, .archDoor][dice.pick(2)] : [.grille, .grille, .plinth, .garage, .arcade][dice.pick(5)]
                        }
                    } else if floor == 0 {
                        cell = dice.roll() < 0.3 ? .grille : .plinth
                    } else if front {
                        cell = column == columns / 2 && (floor + house.seed) % 2 == 0 ? .balcony : (dice.roll() < 0.10 ? .smallWindows : main)
                    } else {
                        cell = [other, other, .plaster, .smallWindows, .plasterUnit, other][dice.pick(6)]
                    }
                    if floor == 0, front { skip = cell == .shopLeft }
                    let a = side.point(x0, y0, 0), b = side.point(x0 + unit, y0, 0), c = side.point(x0 + unit, y0 + unit, 0), d = side.point(x0, y0 + unit, 0)
                    let foot: Float = floor == 0 ? 0.76 : 1, eave: Float = floor == house.floors - 1 ? 0.80 : 1
                    let light = SIMD4(shadows.light(a, normal: side.forward) * foot, shadows.light(b, normal: side.forward) * foot,
                                      shadows.light(c, normal: side.forward) * eave, shadows.light(d, normal: side.forward) * eave)
                    mesh.sheet(a, b, c, d, tile: cell.tile, tone: house.tone, light: light)
                }
            }
            guard from == 0 else { return }
            mesh.paved(side.point(-half - 0.06, -5, 0.06), side.point(half + 0.06, -5, 0.06), side.point(half + 0.06, 0.02, 0.06), side.point(-half - 0.06, 0.02, 0.06), cell: .rubble, metres: [6, 3], light: (0.6, 0.85))
        }
        face(frame.moved(0, 0, size.z / 2), house.bays, front: true)
        face(frame.moved(size.x / 2, 0, 0).turned(.pi / 2), house.deep, front: false, from: house.right)
        face(frame.moved(-size.x / 2, 0, 0).turned(-.pi / 2), house.deep, front: false, from: house.left)
        if house.back { face(frame.moved(0, 0, -size.z / 2).turned(.pi), house.bays, front: false) }
        let top = frame.moved(0, size.y, 0), out: Float = 0.42
        let w = size.x / 2 + out, d = size.z / 2 + out
        switch house.roof {
        case .gable, .hip:
            let rise = size.z / 2 * 0.42, inset = house.roof == .hip ? size.z / 2 * 0.95 : 0
            for turn in [Float(0), .pi] {
                let side = top.turned(turn)
                mesh.paved(side.point(-w, -0.10, d), side.point(w, -0.10, d), side.point(w - inset, rise + 0.08, 0), side.point(-w + inset, rise + 0.08, 0), cell: .roof, metres: [6, 3], light: (1, 0.94))
                mesh.coat(.walnut, light: 0.55) { $0.quad(side.point(-w, -0.28, d - 0.02), side.point(w, -0.28, d - 0.02), side.point(w, -0.10, d), side.point(-w, -0.10, d)) }
                mesh.coat(.bone, light: 0.5) { $0.quad(side.point(w, -0.28, d - 0.02), side.point(-w, -0.28, d - 0.02), side.point(-w, -0.04, size.z / 2 - 0.02), side.point(w, -0.04, size.z / 2 - 0.02)) }
            }
            for turn in [Float.pi / 2, -.pi / 2] {
                let side = top.turned(turn)
                if house.roof == .hip {
                    mesh.sheet(side.point(-d, -0.10, w), side.point(d, -0.10, w), side.point(0.01, rise + 0.08, w - inset), side.point(-0.01, rise + 0.08, w - inset), tile: RaceCoastCell.roof.part(0, 1), light: [1, 1, 0.94, 0.94])
                } else {
                    let light = shadows.light(side.point(0, rise / 2, size.x / 2), normal: side.forward)
                    mesh.sheet(side.point(-size.z / 2, 0, size.x / 2), side.point(size.z / 2, 0, size.x / 2), side.point(0.01, rise, size.x / 2), side.point(-0.01, rise, size.x / 2), tile: RaceCoastCell.plaster.tile, tone: house.tone, light: SIMD4(repeating: light))
                    mesh.coat(.terracotta, light: 0.85) { mesh in
                        for way: Float in [-1, 1] { mesh.tube(side.point(way * d, -0.06, w), side.point(0, rise + 0.10, w), radius: 0.09, sides: 4) }
                    }
                }
            }
            mesh.coat(.terracotta) { $0.tube(top.point(-w + inset, rise + 0.10, 0), top.point(w - inset, rise + 0.10, 0), radius: 0.12, sides: 5) }
            let stack = top.moved((dice.float(0, 1) - 0.5) * size.x * 0.6, rise * 0.8 + 0.3, -size.z * 0.12)
            mesh.coat(.plaster, tone: house.tone) { $0.box(stack, size: [0.75, 1.5, 0.75]) }
            mesh.coat(.terracotta) { $0.box(stack.moved(0, 0.82, 0), size: [0.95, 0.14, 0.95]) }
        case .flat, .terrace:
            mesh.clad(.pavers, metres: [size.x, size.z], light: 0.95) { $0.quad(top.point(-size.x / 2, 0.02, size.z / 2), top.point(size.x / 2, 0.02, size.z / 2), top.point(size.x / 2, 0.02, -size.z / 2), top.point(-size.x / 2, 0.02, -size.z / 2), tile: RaceTile(low: .zero, high: [size.x, size.z])) }
            mesh.coat(.plaster, tone: house.tone) { mesh in
                for (x, z, wide, deep) in [(Float(0), size.z / 2, size.x + 0.1, Float(0.24)), (0, -size.z / 2, size.x + 0.1, 0.24), (size.x / 2, 0, 0.24, size.z), (-size.x / 2, 0, 0.24, size.z)] {
                    mesh.box(top.moved(x, 0.40, z), size: [wide, 0.95, deep])
                }
            }
            if house.roof == .terrace {
                let shed = top.moved(-size.x * 0.24, 1.25, -size.z * 0.2)
                mesh.coat(.plaster, tone: house.tone) { $0.box(shed, size: [size.x * 0.42, 2.5, size.z * 0.5]) }
                mesh.coat(.teak) { mesh in
                    for x: Float in [0.12, 0.44] { for z: Float in [-0.32, 0.36] { mesh.box(top.moved(size.x * x, 1.2, size.z * z), size: [0.12, 2.4, 0.12]) } }
                    for step in 0..<6 { mesh.box(top.moved(size.x * 0.28, 2.42, size.z * (-0.34 + Float(step) * 0.142)), size: [size.x * 0.40, 0.10, 0.09], base: true) }
                }
                mesh.coat(.linen, light: 0.9) { $0.box(top.moved(size.x * 0.28, 2.52, size.z * 0.02), size: [size.x * 0.36, 0.03, size.z * 0.66], base: true) }
            } else {
                mesh.coat(.steel) { $0.box(top.moved(size.x * 0.2, 0.9, 0), size: [1.2, 0.9, 1.0]) }
            }
        }
    }

    private func dressFront(_ house: RaceCoastHouse) {
        var dice = RaceDice(house.seed &+ 900)
        let front = house.frame.moved(0, 0, house.size.z / 2), half = house.size.x / 2, unit = RaceCoastHouse.cell
        trim(at: house.spot, reach: .close) { mesh in
            if house.shop {
                for column in stride(from: 0, to: house.bays - 1, by: 3) {
                    let x = -half + (Float(column) + 1) * unit, wide = unit * 1.86, out: Float = 1.7
                    let cell = [RaceCoastCell.redStripe, .blueStripe, .yellowStripe, .canvas][dice.pick(4)]
                    for part in 0..<2 {
                        let a = x - wide / 2 + wide / 2 * Float(part), b = a + wide / 2
                        mesh.cloth(front.point(a, 2.30, out), front.point(b, 2.30, out), front.point(b, 2.86, 0.03), front.point(a, 2.86, 0.03), tile: cell.part(0, 1, 0.1, 0.9))
                        mesh.cloth(front.point(a, 2.06, out + 0.01), front.point(b, 2.06, out + 0.01), front.point(b, 2.30, out), front.point(a, 2.30, out), tile: cell.part(0, 1, 0, 0.1), light: 0.9)
                    }
                    mesh.coat(.dark) { mesh in
                        for way: Float in [-1, 1] { mesh.tube(front.point(x + way * wide / 2, 2.32, out), front.point(x + way * wide / 2, 2.40, 0.02), radius: 0.02, sides: 4) }
                    }
                }
            }
            for column in 0..<house.bays where dice.roll() < 0.55 {
                let x = -half + (Float(column) + 0.08) * unit, pot = front.moved(x, 0, 0.45)
                mesh.coat(.terracotta) { $0.lathe(pot, profile: [[0.17, 0], [0.27, 0.44], [0.30, 0.46], [0.30, 0.52], [0.24, 0.52]], sides: 8) }
            }
            mesh.coat(.dark) { mesh in
                let lamp = front.moved(half * 0.35, 2.75, 0)
                mesh.tube(lamp.point(0, 0, 0), lamp.point(0, 0.12, 0.42), radius: 0.02, sides: 4)
                mesh.lathe(lamp.moved(0, -0.30, 0.42), profile: [[0.05, 0], [0.13, 0.05], [0.16, 0.34], [0.03, 0.46]], sides: 6)
            }
        }
        if house.blooms {
            let side: Float = dice.roll() < 0.5 ? -1 : 1
            climber(on: front.moved(side * (half - 1.0), dice.float(0, 1.2), 0.02), width: dice.float(1.8, 3.0), height: Float(house.floors) * unit * dice.float(0.45, 0.85), seed: house.seed)
        }
        let top = house.frame.moved(0, house.size.y, 0)
        trim(at: house.spot, reach: .distant) { mesh in
            if house.floors > 1, dice.roll() < 0.6 {
                let column = dice.pick(house.bays), x = -half + (Float(column) + 0.5) * unit, y = unit * Float(1 + dice.pick(house.floors - 1))
                mesh.coat(.stone) { $0.box(front.moved(x, y + 0.02, 0.52), size: [2.3, 0.14, 1.04], bevel: 0.02, base: true) }
                mesh.coat(.dark) { mesh in
                    mesh.box(front.moved(x, y + 1.02, 1.0), size: [2.24, 0.05, 0.05], base: true)
                    for way: Float in [-1, 1] { mesh.box(front.moved(x + way * 1.1, y + 1.02, 0.5), size: [0.05, 0.05, 1.0], base: true) }
                    for bar in 0...12 { mesh.box(front.moved(x - 1.1 + Float(bar) * 2.2 / 12, y + 0.55, 1.0), size: [0.022, 0.94, 0.022]) }
                }
            }
            if house.roof == .flat || house.roof == .terrace, dice.roll() < 0.6 {
                let line = top.moved(0, 0.8, house.size.z * 0.1), wide = house.size.x * 0.7
                mesh.coat(.steel) { mesh in
                    for way: Float in [-1, 1] { mesh.tube(line.point(way * wide / 2, 0, 0), line.point(way * wide / 2, 1.5, 0), radius: 0.03, sides: 4) }
                    mesh.tube(line.point(-wide / 2, 1.4, 0), line.point(wide / 2, 1.4, 0), radius: 0.010, sides: 3)
                }
                var x = -wide / 2 + 0.3
                while x < wide / 2 - 0.9 {
                    let long = dice.float(0.5, 1.1)
                    mesh.coat([.white, .linen, .navy, .red, .teal, .white][dice.pick(6)]) { mesh in
                        for turn in [Float(0), .pi] { mesh.panel(line.moved(x + long / 2, 1.0, turn == 0 ? 0.01 : -0.01).turned(turn), width: long, height: 0.8) }
                    }
                    x += long + 0.12
                }
            }
            mesh.coat(.dark) { mesh in
                let mast = top.moved((dice.float(0, 1) - 0.5) * house.size.x * 0.5, 0.6, -house.size.z * 0.2)
                mesh.tube(mast.point(0, 0, 0), mast.point(0, 2.6, 0), radius: 0.022, sides: 4)
                for bar in 0..<4 { mesh.box(mast.moved(0, 2.5 - Float(bar) * 0.16, 0), size: [0.9 - Float(bar) * 0.12, 0.02, 0.02], base: true) }
            }
        }
    }

    func row(from: Double, to: Double, side: Double, offset: Double, lift: Float? = nil, floors: ClosedRange<Int>, bays: ClosedRange<Int> = 2...4, deep: Int = 2, shops: Bool = false, tones: [RaceCoastTone] = RaceCoastTone.town, near: Bool = false,
             gaps: Double = 0.14, gap: Double = 3.2, seed: Int, _ open: ((RaceFrame) -> Void)? = nil) -> [RaceCoastHouse] {
        var dice = RaceDice(seed), along = from, found = [RaceCoastHouse](), attached = false
        func front(_ along: Double) -> SIMD2<Double> { lane.frame(at: along).plan(side * offset) }
        while along < to {
            let count = bays.lowerBound + dice.pick(bays.count), wide = Double(count) * Double(RaceCoastHouse.cell), pace = max(0.2, simd_distance(front(along), front(along + 1)))
            let next = along + wide / pace
            guard next <= to + 3 else { break }
            let a = front(along), b = front(next), across = simd_normalize(b - a), track = lane.frame(at: (along + next) / 2), way = simd_dot(SIMD2(across.y, -across.x), track.right) * side > 0 ? SIMD2(-across.y, across.x) : SIMD2(across.y, -across.x)
            let line = (a + b) / 2 - way * dice.roll(0, 0.35), centre = line - way * Double(deep) * Double(RaceCoastHouse.cell) / 2
            let height = lift.map { Float(track.height) + $0 } ?? Float(ground.height(at: line - way * 1.5)) + 0.06
            let frame = RaceFrame(origin: flat(centre, height: height), yaw: atan2(Float(way.x), Float(way.y)))
            let storeys = floors.lowerBound + dice.pick(floors.count)
            var house = RaceCoastHouse(frame: frame, bays: count, deep: deep, floors: storeys, tone: tones[dice.pick(tones.count)], roof: [.gable, .gable, .hip, .flat, .terrace, .gable, .terrace][dice.pick(7)],
                                       shop: shops && dice.roll() < 0.75, seed: seed * 50 + found.count, near: near)
            house.back = near && gaps > 0.3
            if attached, let last = found.indices.last {
                let forward = simd_dot(SIMD2(Double(frame.right.x), Double(frame.right.z)), across) > 0
                if forward {
                    house.left = found[last].floors
                    found[last].right = storeys
                } else {
                    house.right = found[last].floors
                    found[last].left = storeys
                }
            }
            found.append(house)
            attached = true
            along = next
            if dice.roll() < gaps {
                open?(RaceFrame(origin: flat(front(along + gap / pace / 2) - way * 0.6, height: height), yaw: frame.forward.z == 0 && frame.forward.x == 0 ? 0 : atan2(frame.forward.x, frame.forward.z)))
                along += gap / pace
                attached = false
            }
        }
        return found
    }

    func hillsideTown() {
        let rows = RaceCoastLand.terraces, start = RaceCoastLand.terraceStart, depth = RaceCoastLand.terraceDepth, rise = Float(RaceCoastLand.terraceRise)
        var houses = [RaceCoastHouse]()
        for row in 0..<rows {
            let offset = start + Double(row) * depth
            let spans: [(Double, Double)] = row == 0 ? [(1_352, 1_526), (1_646, 1_706)] : [(1_346 + Double(row) * 5, 1_706 - Double(row) * 5)]
            for (index, span) in spans.enumerated() {
                houses += self.row(from: span.0, to: span.1, side: -1, offset: offset + 2.6, floors: row == rows - 1 ? 1...2 : 2...3, gaps: 0.16 + Double(row) * 0.05, gap: 3.6 + Double(row) * 0.9, seed: 31 + row * 7 + index) { frame in
                    if row < rows - 1 { self.steps(at: frame.moved(0, 0, -2.6), rise: rise) }
                }
                if row == 0, index > 0 { continue }
                run(trimFinish(), from: span.0 - 8, to: (spans.last ?? span).1 + 6, step: 6, reach: .distant) { mesh, frames in
                    for index in 0..<(frames.count - 1) {
                        let a = frames[index], b = frames[index + 1], lateral = -(offset - 1.5)
                        func at(_ frame: RaceLane.Frame, _ rise: Float) -> SIMD3<Float> { frame.point(lateral, rise) }
                        let low = Float(row) * rise - 1.2, high = Float(row + 1) * rise + 0.55
                        mesh.sheet(at(b, low), at(a, low), at(a, high), at(b, high), tile: RaceCoastCell.rubble.tile, light: [0.55, 0.55, 0.96, 0.96])
                        let cap = -(offset - 1.9)
                        mesh.sheet(at(b, high), at(a, high), a.point(cap - 0.8, high), b.point(cap - 0.8, high), tile: RaceCoastCell.ashlar.part(0, 0.5, 0.3, 0.5), normal: [0, 1, 0])
                        mesh.sheet(a.point(lateral - 0.02, high - 0.02), b.point(lateral - 0.02, high - 0.02), b.point(-(offset + 2.7), high - 0.52), a.point(-(offset + 2.7), high - 0.52), tile: RaceCoastCell.pavers.tile, light: SIMD4(repeating: 0.8), normal: [0, 1, 0])
                    }
                }
            }
        }
        build(houses, reach: .distant)
        var dice = RaceDice(4_646)
        for row in 0..<rows {
            let offset = start + Double(row) * depth - 0.4
            var along = 1_352.0
            while along < 1_704 {
                let place = lane.frame(at: along).plan(-offset)
                if row > 0 || along < 1_520 || along > 1_648 {
                    let base = Float(lane.frame(at: along).height) + Float(row + 1) * rise
                    switch dice.pick(7) {
                    case 0, 1: cypress(at: place, height: dice.float(6, 9.5), seed: Int(along) + row * 1_000, casts: false, base: base)
                    case 2: crownTree(at: place, height: dice.float(4.4, 5.8), spread: dice.float(3.6, 4.8), kind: .olive, seed: Int(along) + row * 900, casts: false, base: base)
                    case 3:
                        let frame = lane.frame(at: along).local(-(offset - 1.24), Float(row + 1) * rise - 2.4)
                        climber(on: RaceFrame(origin: frame.origin, right: frame.forward, forward: frame.right), width: dice.float(3, 6), height: 2.8, kind: dice.roll() < 0.5 ? .bougainvillea : .oleander, seed: Int(along))
                    case 4: bush(.oleander, at: place, width: 2.0, height: 1.8, seed: Int(along), base: base, reach: .distant, contact: false)
                    default: break
                    }
                }
                along += dice.roll(5.5, 11)
            }
        }
        for along in stride(from: 1_356.0, to: 1_704, by: 6.5) {
            let track = lane.frame(at: along), away = start + Double(rows) * depth + dice.roll(2, 14), place = track.plan(-away)
            if dice.roll() < 0.5 { umbrellaPine(at: place, height: dice.float(8, 12), spread: dice.float(8, 10.5), seed: Int(along) + 60, casts: false) } else { cypress(at: place, height: dice.float(8, 12), seed: Int(along) + 61, casts: false) }
        }
        for index in 0..<26 {
            let spot = lane.frame(at: dice.roll(1_322, 1_352)).plan(-dice.roll(24, 88))
            guard lane.locate(spot).distance > 18, !houses.contains(where: { simd_distance($0.spot, spot) < 9 }) else { continue }
            switch index % 4 {
            case 0: umbrellaPine(at: spot, height: dice.float(8, 11), spread: dice.float(7.5, 10), seed: 4_700 + index, casts: false)
            case 1: cypress(at: spot, height: dice.float(7, 11), seed: 4_700 + index, casts: false)
            default: crownTree(at: spot, height: dice.float(4.4, 6), spread: dice.float(5, 7), kind: .olive, seed: 4_700 + index, casts: false)
            }
        }
        let square = lane.frame(at: 1_448), high = Float(square.height) + Float(rows - 1) * rise
        church(at: RaceFrame(origin: square.point(-(start + Double(rows - 1) * depth + 15), high - Float(square.height)), yaw: atan2(Float(square.right.x), Float(square.right.y))))
    }

    func steps(at frame: RaceFrame, rise: Float) {
        let spot = SIMD2(Double(frame.origin.x), Double(frame.origin.z)), count = 14
        trim(at: spot, reach: .distant) { mesh in
            mesh.coat(.stone, light: 0.9) { mesh in
                for step in 0..<count {
                    let y = Float(step + 1) * rise / Float(count)
                    mesh.box(frame.moved(0, y - rise / 2, 1.6 - Float(step) * 0.36), size: [2.3, rise, 0.37])
                }
            }
            mesh.coat(.plaster) { mesh in
                for way: Float in [-1, 1] {
                    let a = frame.point(way * 1.3, 0.8, 1.8), b = frame.point(way * 1.3, rise + 0.8, 1.6 - Float(count) * 0.36), foot = SIMD3<Float>(0, -rise - 1, 0), wide = frame.right * 0.14
                    for shift in [wide, -wide] {
                        mesh.quad(a + shift + foot, b + shift + foot, b + shift, a + shift)
                        mesh.quad(b + shift + foot, a + shift + foot, a + shift, b + shift)
                    }
                    mesh.quad(a - wide, a + wide, b + wide, b - wide)
                }
            }
        }
    }

    func church(at frame: RaceFrame) {
        let spot = SIMD2(Double(frame.origin.x), Double(frame.origin.z))
        trim(along: 0, reach: .always) { mesh in
            func tower(_ base: RaceFrame, _ wide: Float, _ from: Float, _ to: Float, _ cell: RaceCoastCell, _ metres: SIMD2<Float>, _ tone: RaceCoastTone) {
                for turn in 0..<4 {
                    let side = base.turned(Float(turn) * .pi / 2)
                    mesh.paved(side.point(-wide / 2, from, wide / 2), side.point(wide / 2, from, wide / 2), side.point(wide / 2, to, wide / 2), side.point(-wide / 2, to, wide / 2), cell: cell, metres: metres, tone: tone)
                }
            }
            let bell = frame.moved(-7.4, 0, 1.5)
            tower(bell, 4.8, -6, 3, .ashlar, [6, 3], .lime)
            tower(bell, 4.6, 3, 13, .plaster, [4.6, 3.4], .cream)
            tower(bell, 4.6, 13, 17.6, .belfry, [4.6, 4.6], .cream)
            mesh.coat(.stone) { mesh in
                for y: Float in [3, 12.8, 17.7] { mesh.box(bell.moved(0, y, 0), size: [5.1, 0.34, 5.1], base: true) }
            }
            tower(bell, 3.6, 17.8, 19.4, .plaster, [3.6, 3], .cream)
            mesh.coat(.enamel, tone: .lagoon) { $0.lathe(bell.moved(0, 19.3, 0), profile: (0...7).map { step in
                let a = Float(step) / 7 * .pi / 2
                return [cos(a) * 1.95 + 0.02, sin(a) * 2.5]
            }, sides: 16) }
            mesh.coat(.dark) { mesh in
                mesh.box(bell.moved(0, 22.7, 0), size: [0.10, 1.9, 0.10])
                mesh.box(bell.moved(0, 23.0, 0), size: [0.85, 0.10, 0.10], base: true)
            }
            for turn in [Float(0), .pi / 2, .pi, -.pi / 2] {
                let side = frame.turned(turn), long: Float = abs(turn) == .pi / 2 ? 17 : 10, away: Float = abs(turn) == .pi / 2 ? 5 : 8.5
                mesh.paved(side.point(-long / 2, -6, away), side.point(long / 2, -6, away), side.point(long / 2, 8.2, away), side.point(-long / 2, 8.2, away), cell: .plaster, metres: [3, 3.5], tone: .cream)
                if abs(turn) == .pi / 2 {
                    mesh.paved(side.point(-long / 2 - 0.4, 8.0, away + 0.4), side.point(long / 2 + 0.4, 8.0, away + 0.4), side.point(long / 2 + 0.4, 10.6, 0), side.point(-long / 2 - 0.4, 10.6, 0), cell: .roof, metres: [6, 3])
                } else {
                    mesh.sheet(side.point(-5, 8.2, away), side.point(5, 8.2, away), side.point(0.01, 10.5, away), side.point(-0.01, 10.5, away), tile: RaceCoastCell.plaster.tile, tone: .cream)
                }
            }
            let gate = frame.moved(0, 0, 8.56)
            mesh.sheet(gate.point(-2.2, 0, 0), gate.point(2.2, 0, 0), gate.point(2.2, 4.4, 0), gate.point(-2.2, 4.4, 0), tile: RaceCoastCell.archDoor.tile, tone: .cream)
            mesh.coat(.tinted) { mesh in
                let first = UInt32(mesh.positions.count)
                mesh.vertex(gate.point(0, 6.3, 0.03), gate.forward, .zero)
                for side in 0...16 {
                    let a = Float(side) / 16 * 2 * .pi
                    mesh.vertex(gate.point(cos(a) * 0.95, 6.3 + sin(a) * 0.95, 0.03), gate.forward, .zero)
                    if side > 0 { mesh.triangle(first, first + UInt32(side), first + UInt32(side) + 1) }
                }
            }
        }
        shade.prism(spot, size: SIMD2(17, 17), yaw: atan2(frame.forward.x, frame.forward.z), height: 14)
        featureCount += 1
    }

    func grandHotel(at frame: RaceFrame) {
        let spot = SIMD2(Double(frame.origin.x), Double(frame.origin.z)), floors = 6, unit: Float = 3.0
        trim(at: spot, reach: .distant) { mesh in
            for floor in 0..<floors {
                let bays = 13 - max(0, floor - 2) * 2, half = Float(bays) * unit / 2, back = Float(max(0, floor - 1)) * 1.3, y = Float(floor) * 3.15 + 1.2
                var dice = RaceDice(floor + 31)
                func bend(_ x: Float) -> RaceFrame {
                    let turn = x / 60
                    return frame.moved(sin(turn) * 60, y, -back - (1 - cos(turn)) * 60).turned(turn)
                }
                for bay in 0..<bays {
                    let a = bend(-half + Float(bay) * unit), b = bend(-half + Float(bay + 1) * unit)
                    let cell = floor == 0 ? RaceCoastCell.glazing : (dice.roll() < 0.38 ? .hotelLit : .hotel)
                    mesh.sheet(a.point(0, 0, 0), b.point(0, 0, 0), b.point(0, 3.0, 0), a.point(0, 3.0, 0), tile: cell.tile, tone: .lime, light: [0.86, 0.86, 0.94, 0.94])
                    for (low, high, out) in [(Float(2.92), Float(3.18), Float(1.5)), (-0.10, 0.06, 1.35)] {
                        mesh.coat(.plaster, tone: .snow, light: low > 1 ? 1 : 0.8) { mesh in
                            mesh.quad(a.point(0, low, out), b.point(0, low, out), b.point(0, high, out), a.point(0, high, out))
                            mesh.quad(a.point(0, high, out), b.point(0, high, out), b.point(0, high, -0.1), a.point(0, high, -0.1))
                            mesh.quad(b.point(0, low, out), a.point(0, low, out), a.point(0, low, -0.1), b.point(0, low, -0.1))
                        }
                    }
                    if floor > 0 {
                        mesh.coat(.tinted) { $0.quad(a.point(0, 0.06, 1.32), b.point(0, 0.06, 1.32), b.point(0, 1.05, 1.32), a.point(0, 1.05, 1.32)) }
                        mesh.coat(.chrome) { $0.tube(a.point(0, 1.08, 1.32), b.point(0, 1.08, 1.32), radius: 0.035, sides: 4) }
                    }
                }
                for (x, way) in [(-half, Float(-1)), (half, 1)] {
                    let end = bend(x)
                    mesh.coat(.plaster, tone: .snow) { mesh in
                        if way > 0 { mesh.quad(end.point(0, -1.4, 1.5), end.point(0, -1.4, -11), end.point(0, 3.2, -11), end.point(0, 3.2, 1.5)) } else { mesh.quad(end.point(0, -1.4, -11), end.point(0, -1.4, 1.5), end.point(0, 3.2, 1.5), end.point(0, 3.2, -11)) }
                    }
                }
                mesh.coat(.chalk, light: 0.9) { mesh in
                    for bay in 0..<bays {
                        let a = bend(-half + Float(bay) * unit), b = bend(-half + Float(bay + 1) * unit)
                        mesh.quad(a.point(0, 3.18, 1.5), b.point(0, 3.18, 1.5), b.point(0, 3.18, -11), a.point(0, 3.18, -11))
                    }
                }
            }
            mesh.clad(.rubble, metres: [44, 5]) { $0.box(frame.moved(0, -1.6, 1), size: [44, 5.4, 12]) }
        }
        shade.prism(spot, size: SIMD2(40, 12), yaw: atan2(frame.forward.x, frame.forward.z), height: 16)
        featureCount += 1
    }

    func gardenWall(from: Double, to: Double, side: Double, offset: Double, height: Float, cell: RaceCoastCell = .rubble, tone: RaceCoastTone = .lime, coping: Bool = true) {
        let wall = trimFinish(), ground = ground
        run(wall, from: from, to: to, step: 3, reach: .distant) { mesh, frames in
            for index in 0..<(frames.count - 1) {
                let a = frames[index], b = frames[index + 1]
                func low(_ f: RaceLane.Frame, _ lateral: Double) -> Float { Float(ground.height(at: f.plan(side * lateral)) - f.height) }
                let base = max(low(a, offset), low(b, offset)), top = base + height
                let ends: [(RaceLane.Frame, RaceLane.Frame)] = side > 0 ? [(a, b)] : [(b, a)]
                for (p, q) in ends {
                    mesh.sheet(p.point(side * offset, base - 0.6), q.point(side * offset, base - 0.6), q.point(side * offset, top), p.point(side * offset, top), tile: cell.part(0, cell == .rubble || cell == .ashlar ? 0.5 : 1, 0, min(1, (height + 0.6) / 3)), tone: tone, light: [0.72, 0.72, 1, 1])
                    mesh.sheet(q.point(side * (offset + 0.4), base - 0.6), p.point(side * (offset + 0.4), base - 0.6), p.point(side * (offset + 0.4), top), q.point(side * (offset + 0.4), top), tile: cell.part(0, cell == .rubble || cell == .ashlar ? 0.5 : 1, 0, min(1, (height + 0.6) / 3)), tone: tone, light: [0.72, 0.72, 1, 1])
                }
                if coping {
                    let middle = a.local(side * (offset + 0.2), top + 0.05), long = Float(simd_distance(a.plan(side * offset), b.plan(side * offset)))
                    mesh.coat(.stone) { $0.box(middle.moved(0, 0, long / 2).turned(0), size: [0.54, 0.12, long + 0.03]) }
                }
            }
        }
        for along in [from, to] {
            let end = lane.frame(at: along), rise = Float(ground.height(at: end.plan(side * (offset + 0.2))) - end.height) + height
            trim(along: along, reach: .distant) { mesh in
                mesh.clad(.ashlar, metres: [6, 3]) { $0.box(end.local(side * (offset + 0.2), rise / 2 - 0.3), size: [0.72, rise + 1.0, 0.72]) }
                mesh.coat(.stone) { $0.box(end.local(side * (offset + 0.2), rise + 0.26), size: [0.90, 0.14, 0.90], bevel: 0.02, base: true) }
            }
        }
        shadeAlong(from: from, to: to, side: side, offset: offset + 0.2, height: Double(height), width: 0.4)
    }
}
