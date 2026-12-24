import RealityKit
import UIKit
import simd

struct RaceCityPlot {
    let centre: SIMD2<Double>
    let half: SIMD2<Double>
    let across: SIMD2<Double>
    let deep: SIMD2<Double>

    init(_ frame: RaceFrame, width: Float, depth: Float) {
        across = SIMD2(Double(frame.right.x), Double(frame.right.z))
        deep = SIMD2(Double(frame.forward.x), Double(frame.forward.z))
        half = SIMD2(Double(width) / 2, Double(depth) / 2)
        centre = SIMD2(Double(frame.origin.x), Double(frame.origin.z)) - deep * half.y
    }

    func covers(_ spot: SIMD2<Double>, margin: Double = 0) -> Bool {
        let gap = spot - centre
        return abs(simd_dot(gap, across)) < half.x + margin && abs(simd_dot(gap, deep)) < half.y + margin
    }

    func meets(_ other: RaceCityPlot) -> Bool {
        let gap = other.centre - centre
        for axis in [across, deep, other.across, other.deep] {
            let reach = half.x * abs(simd_dot(across, axis)) + half.y * abs(simd_dot(deep, axis)) + other.half.x * abs(simd_dot(other.across, axis)) + other.half.y * abs(simd_dot(other.deep, axis))
            if abs(simd_dot(gap, axis)) > reach - 0.25 { return false }
        }
        return true
    }

    var rim: [SIMD2<Double>] {
        var spots = [SIMD2<Double>]()
        let steps = 6
        for index in 0...steps {
            let t = Double(index) / Double(steps) * 2 - 1
            for (x, y) in [(t, -1.0), (t, 1), (-1, t), (1, t)] { spots.append(centre + across * half.x * x + deep * half.y * y) }
        }
        return spots
    }
}

@MainActor struct RaceCityAdvert {
    let finish: RaceFinish
    let tile: RaceTile
    let shape: Float
    let light: SIMD3<Float>

    static let drift = RaceCityAdvert(finish: RaceCityFinish.neon, tile: RaceCityTile.hero, shape: 2, light: [1.0, 0.55, 0.30])
    static let soda = RaceCityAdvert(finish: RaceCityFinish.neon, tile: RaceCityTile.soda, shape: 1, light: [1.0, 0.25, 0.40])
    static let line = RaceCityAdvert(finish: RaceCityFinish.neon, tile: RaceCityTile.line, shape: 1, light: [0.15, 0.55, 1.0])
    static let film = RaceCityAdvert(finish: RaceCityFinish.signs, tile: RaceTile(low: [0.0015, 0.002], high: [0.1235, 0.248]), shape: 0.5, light: [0.45, 0.45, 0.85])
    static let bloom = RaceCityAdvert(finish: RaceCityFinish.signs, tile: RaceTile(low: [0.1265, 0.002], high: [0.2485, 0.248]), shape: 0.5, light: [1.0, 0.25, 0.60])
    static let noodles = RaceCityAdvert(finish: RaceCityFinish.signs, tile: RaceTile(low: [0.252, 0.002], high: [0.498, 0.248]), shape: 1, light: [1.0, 0.38, 0.14])
    static let phone = RaceCityAdvert(finish: RaceCityFinish.signs, tile: RaceTile(low: [0.502, 0.002], high: [0.748, 0.248]), shape: 1, light: [0.20, 0.55, 1.0])
    static let radio = RaceCityAdvert(finish: RaceCityFinish.signs, tile: RaceTile(low: [0.752, 0.002], high: [0.998, 0.248]), shape: 1, light: [0.50, 0.35, 1.0])
    static let city = [soda, noodles, phone, radio, line]
    static let tall = [film, bloom]
}

struct RaceCityDistrict {
    var styles: [Int]
    var floors: ClosedRange<Int>
    var shops: [Int]
    var hues: [Int] = [0, 1, 2, 3, 4, 5, 7, 8, 9, 10, 12, 13, 15]
    var blades = 0.55
    var blade = Array(0..<48)
    var awnings = 0.4
    var bays: ClosedRange<Int> = 3...6
    var towers = 0.25
    var led = 0.0
}

@MainActor final class RaceCityBuilder {
    static let floor: Float = 3.2
    static let bay: Float = 3.2
    static let street: Float = 4.6
    static let front = 14.6

    let stage: RaceStage
    let lane: RaceLane
    let glow: RaceCityGlow
    var dice = RaceDice(2_026)
    var plots = [RaceCityPlot]()
    var fleet = [(plot: RaceCityPlot, place: () -> Void)]()
    var crowd = [(spot: SIMD2<Double>, place: () -> Void)]()
    private var taken = [RaceCityPlot]()
    var movers = [RaceCityMover]()
    private(set) var hung = [String: [Double]]()
    private var quietest = 0

    init(stage: RaceStage) {
        self.stage = stage
        lane = stage.lane
        glow = RaceCityGlow(lane: stage.lane)
    }

    static let shops: [(front: Int, room: Int, goods: Goods)] = [
        (0, 0, .sale), (1, 1, .tables), (2, 2, .plants), (5, 7, .bikes), (4, 3, .tyres), (5, 4, .board), (6, 5, .rail), (7, 9, .board),
        (8, 10, .board), (9, 7, .bikes), (10, 8, .plants), (11, 6, .plants), (12, 6, .plants), (1, 1, .tables), (1, 2, .plants), (13, 15, .none),
        (4, 12, .tyres), (15, 3, .drums), (4, 3, .drums), (6, 12, .cartons), (4, 3, .tyres), (15, 3, .tyres), (4, 12, .drums), (15, 12, .cartons),
        (1, 1, .tables), (1, 1, .tables), (6, 11, .board), (2, 11, .board), (1, 1, .tables), (2, 11, .tables), (1, 1, .drums), (1, 2, .tables),
        (0, 13, .sale), (6, 13, .board), (6, 5, .plants), (2, 14, .blooms), (2, 2, .board), (6, 5, .sale), (6, 0, .sale), (0, 12, .cartons),
        (2, 5, .rail), (0, 14, .cartons), (0, 14, .fruit), (6, 13, .board), (11, 6, .plants), (12, 6, .plants), (12, 4, .none), (15, 12, .none)]
    static let commonShops = [0, 28, 29, 13, 39, 26, 33, 7, 27, 36, 5, 43, 37, 40, 34, 24, 10, 8, 32, 41, 42, 2, 38, 25, 30, 35]
    static let commonBlades = Array(0..<48)

    enum Goods { case none, sale, tables, plants, bikes, tyres, board, rail, drums, cartons, blooms, fruit }

    func claim(_ family: String, _ choices: [Int], _ rest: [Int], at along: Double, apart: Double = 62) -> Int? {
        let length = stage.track.length
        func free(_ index: Int) -> Bool {
            (hung["\(family).\(index)"] ?? []).allSatisfy {
                let gap = abs($0 - along)
                return min(gap, length - gap) >= apart
            }
        }
        for pool in [choices, rest] {
            let open = pool.filter(free)
            guard !open.isEmpty else { continue }
            let pick = open[dice.pick(open.count)]
            hung["\(family).\(pick)", default: []].append(along)
            return pick
        }
        return nil
    }

    static func bladeSheet(_ sign: Int) -> RaceFinish { sign < 32 ? RaceCityFinish.neon : RaceCityFinish.signs }
    static func fasciaSheet(_ sign: Int) -> RaceFinish { sign < 16 ? RaceCityFinish.neon : RaceCityFinish.signs }

    func spot(_ frame: RaceFrame) -> SIMD2<Double> { SIMD2(Double(frame.origin.x), Double(frame.origin.z)) }

    func facing(_ along: Double, _ side: Double, _ offset: Double, rise: Float = 0.10) -> RaceFrame {
        let frame = lane.frame(at: along), out = SIMD3(Float(frame.right.x), 0, Float(frame.right.y)) * Float(-side)
        return RaceFrame(origin: frame.point(side * offset, rise), right: simd_cross([0, 1, 0], out), forward: out)
    }

    func fits(_ plot: RaceCityPlot, clearance: Double = 13.2) -> Bool {
        plot.rim.allSatisfy { lane.locate($0).distance >= clearance } && !plots.contains { $0.meets(plot) }
    }

    func take(_ frame: RaceFrame, width: Float, depth: Float) { taken.append(RaceCityPlot(frame.moved(0, 0, depth / 2), width: width, depth: depth)) }

    func settle() {
        for car in fleet where !taken.contains(where: { $0.meets(car.plot) }) {
            taken.append(car.plot)
            car.place()
        }
        for person in crowd where !taken.contains(where: { $0.covers(person.spot, margin: 0.5) }) { person.place() }
        fleet = []
        crowd = []
    }

    func bright(_ color: SIMD3<Float>, at point: SIMD3<Float>, radius: Float = 7, strength: Float = 0.5) { glow.add(point, color, radius: radius, strength: strength * 0.72) }

    private func room(_ style: Int, floorOn: Bool) -> Float {
        let office = style == 3 || style == 4 || style == 7
        let on = office ? (floorOn ? dice.roll() < 0.90 : dice.roll() < 0.16) : dice.roll() < 0.62
        guard on else { return Float(office ? dice.pick(4) : [15, 11, 13, 8, 4, 10][dice.pick(6)]) + dice.float(0.20, 0.34) }
        if office { return Float(dice.pick(4)) + dice.float(0.62, 0.95) }
        return Float([4, 5, 6, 7, 8, 9, 10, 10, 11, 11, 12, 13, 14, 5][dice.pick(14)]) + dice.float(0.55, 0.98)
    }

    func walls(_ mesh: inout RaceKitMesh, _ frame: RaceFrame, bays: Int, floors: Int, style: Int, hue: Float, low: Float, stretch: Float = 1, plain: Bool = false) {
        let width = Self.bay * stretch, start = -Float(bays - 1) / 2 * width
        let choices = style == 0 ? [0, 1, 3, 4] : [0, 1, 2, 3, 4, 5], main = (0..<3).map { _ in choices[dice.pick(choices.count)] }
        let service = bays > 3 && dice.roll() < 0.6 ? dice.pick(bays) : -1
        for level in 0..<floors {
            let lit = dice.roll() < 0.52
            for column in 0..<bays {
                var kind = main[(column * 2 + (column > bays / 2 ? 1 : 0)) % 3]
                if (style == 0 || style == 2 || style == 1), dice.roll() < 0.36 { kind = dice.pick(6) }
                if style == 3 || style == 4 { kind = main[0] == 5 || main[0] == 4 ? (level % 5 == 0 ? main[0] : main[1]) : main[0] }
                if column == service { kind = style == 2 ? 6 : 6 + column % 2 }
                if plain { kind = dice.roll() < 0.22 ? dice.pick(6) : (style == 4 ? 0 : (style == 2 || style == 0 ? 6 : 7)) }
                let y = low + (Float(level) + 0.5) * Self.floor
                mesh.sheet(frame.moved(start + Float(column) * width, y, 0), width, Self.floor, RaceCityTile.wall(style, kind), [room(style, floorOn: lit), hue])
            }
        }
    }

    struct Shape {
        var bays: Int
        var floors: Int
        var deep: Int
        var style: Int
        var hue: Int
        var shops: [Int]
        var tower = 0
        var led: RaceCityTile.Swatch?
        var blades: [Int] = []
        var awning = 0.4
        var sides = true
        var ground = true
        var relief = true
        var busy = true
    }

    func building(_ frame: RaceFrame, _ shape: Shape) {
        let width = Float(shape.bays) * Self.bay, depth = Float(shape.deep) * Self.bay, here = spot(frame)
        plots.append(RaceCityPlot(frame, width: width, depth: depth))
        let hue = (Float(shape.hue) + 0.5) / 16, low = shape.ground ? Self.street : 0, top = low + Float(shape.floors) * Self.floor
        let left = frame.moved(-width / 2, 0, -depth / 2).turned(-.pi / 2), right = frame.moved(width / 2, 0, -depth / 2).turned(.pi / 2), back = frame.moved(0, 0, -depth).turned(.pi)
        stage.draw(RaceCityFinish.facade, at: here, reach: .skyline) { mesh in
            walls(&mesh, frame, bays: shape.bays, floors: shape.floors, style: shape.style, hue: hue, low: low)
            guard shape.sides else { return }
            let side = shape.style == 4 || shape.style == 3 || shape.style == 6
            walls(&mesh, left, bays: shape.deep, floors: shape.floors, style: shape.style, hue: hue, low: low, plain: !side && dice.roll() < 0.55)
            walls(&mesh, right, bays: shape.deep, floors: shape.floors, style: shape.style, hue: hue, low: low, plain: !side && dice.roll() < 0.55)
            walls(&mesh, back, bays: shape.bays, floors: shape.floors, style: shape.style, hue: hue, low: low)
            for (face, bays) in [(left, shape.deep), (right, shape.deep), (back, shape.bays)] where shape.ground {
                for column in 0..<bays {
                    mesh.sheet(face.moved((Float(column) - Float(bays - 1) / 2) * Self.bay, Self.street / 2 - 0.3, 0), Self.bay, Self.street + 0.6, RaceCityTile.wall(7, [3, 6, 3, 4][dice.pick(4)]), [15.1, hue])
                }
            }
        }
        if shape.ground { storefronts(frame, width: width, shape: shape) }
        crown(frame, width: width, depth: depth, top: top, shape: shape)
        if shape.relief { relief(frame, width: width, depth: depth, low: low, shape: shape) }
        for (index, sign) in shape.blades.enumerated() {
            let x = -width / 2 + width * (Float(index) + 0.5) / Float(shape.blades.count) + dice.float(-0.6, 0.6)
            let size = dice.float(1.0, 1.45), tall = size * 4, room = max(0.2, top - low - tall - 0.6)
            blade(frame, sign, x: x, low: low + 0.3 + dice.float(0, min(room, 5.5)), width: size)
        }
        if shape.tower > 0 {
            let inner = max(2, shape.bays - 1), deep = max(2, shape.deep - 1), set = frame.moved(0, top + 0.05, -(depth - Float(deep) * Self.bay) / 2 - 0.4)
            var next = shape
            next.bays = inner
            next.deep = deep
            next.floors = shape.tower
            next.tower = 0
            next.blades = []
            next.ground = false
            building(set, next)
        }
        stage.featureCount += 1
    }

    private func storefronts(_ frame: RaceFrame, width: Float, shape: Shape) {
        let count = max(1, Int((width / Self.street).rounded())), wide = width / Float(count), here = spot(frame), along = lane.locate(here).along
        let graphite = RaceCityTile.swatch(.graphite), hues = [0, 0, 0, 7, 15, 12, 6, 1]
        var index = 0
        while index < count {
            let first = Float(index) - Float(count - 1) / 2, x = first * wide, base = frame.moved(x, 0, 0)
            let sign = shape.busy ? claim("shop", shape.shops, Self.commonShops, at: along) : shape.shops[dice.pick(shape.shops.count)]
            guard let sign, !(shape.busy && dice.roll() < 0.10) else {
                blank(base, wide: wide, here: here)
                index += 1
                continue
            }
            let shop = Self.shops[sign], double = index + 1 < count && dice.roll() < 0.42, hue = (Float(hues[dice.pick(hues.count)]) + 0.5) / 16
            let power = shop.front == 15 ? dice.float(0.80, 0.92) : dice.float(0.72, 0.92)
            for part in 0..<(double ? 2 : 1) {
                let front = part == 0 ? shop.front : [0: 6, 1: 1, 2: 2, 4: 15, 15: 4, 7: 6, 8: 6, 13: 6][shop.front] ?? shop.front
                stage.draw(RaceCityFinish.shop, at: here, reach: .street) { mesh in
                    mesh.sheet(base.moved(Float(part) * wide, Self.street / 2, 0), wide, Self.street, RaceCityTile.shop(front), [Float(shop.room) + power, hue])
                }
                bright(RaceCityTile.roomLight[shop.room], at: base.point(Float(part) * wide, 2.0, 1.9), radius: 6, strength: 0.42)
            }
            let middle = base.moved(double ? wide / 2 : 0, 0, 0), span = wide * (double ? 1.9 : 0.92), board = min(4.5, wide * 0.92)
            let shift = double && dice.roll() < 0.5 ? (span - board) / 2 * (dice.roll() < 0.5 ? -1 : 1) : 0
            stage.draw(Self.fasciaSheet(sign), at: here, reach: .skyline) { mesh in
                mesh.sheet(middle.moved(shift, 3.92, 0.212), board, 1.02, RaceCityTile.fascia(sign), [dice.float(0, 0.93), dice.float(0.80, 1.10)])
            }
            stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
                mesh.slab(middle.moved(0, 3.92, 0.10), [span + 0.08, 1.10, 0.20], graphite, [0.4, 0])
                mesh.slab(middle.moved(0, 3.36, 0.26), [span, 0.05, 0.07], RaceCityTile.swatch(dice.roll() < 0.5 ? .warmLight : .coolLight), [0, 2.2])
                for side: Float in [-1, 1] { mesh.slab(middle.moved(side * (span / 2 + 0.05), 1.70, 0.12), [0.16, 3.4, 0.26], RaceCityTile.street(.granite)) }
            }
            bright(RaceCityTile.fasciaLight[sign], at: middle.point(shift, 3.9, 1.7), radius: 6.5, strength: 0.40)
            if ![3, 4, 11, 12, 15].contains(shop.front), dice.roll() < shape.awning { awning(middle, half: span / 2) }
            if shape.busy, lane.locate(spot(middle.moved(0, 0, 1.2))).distance > 11.6 { display(shop.goods, middle, half: span / 2) }
            index += double ? 2 : 1
        }
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            mesh.slab(frame.moved(0, -0.42, 0.06), [width, 0.95, 0.24], RaceCityTile.street(.granite))
            mesh.slab(frame.moved(0, Self.street + 0.02, 0.10), [width + 0.1, 0.16, 0.36], RaceCityTile.street(.concrete))
        }
    }

    private func blank(_ base: RaceFrame, wide: Float, here: SIMD2<Double>) {
        if dice.roll() < 0.80 {
            let quiet = [(6, 5), (11, 6), (2, 11), (6, 13), (0, 0), (1, 1), (13, 15), (2, 14), (6, 10), (12, 6), (10, 8), (4, 12)], last = quietest, pick = (last + 1 + dice.pick(quiet.count - 2)) % quiet.count, shop = quiet[pick]
            quietest = pick
            stage.draw(RaceCityFinish.shop, at: here, reach: .street) { mesh in
                mesh.sheet(base.moved(0, Self.street / 2, 0), wide, Self.street, RaceCityTile.shop(shop.0), [Float(shop.1) + dice.float(0.62, 0.80), (Float([0, 7, 12, 15][dice.pick(4)]) + 0.5) / 16])
            }
            bright(RaceCityTile.roomLight[shop.1], at: base.point(0, 2.0, 1.9), radius: 6, strength: 0.36)
            if ![4, 11, 12].contains(shop.0) { awning(base, half: wide * 0.46) }
            return
        }
        let kind = [3, 14, 3, 14, 15][dice.pick(5)], dark = Float(kind == 15 ? 3 : 15) + (kind == 15 ? 0.62 : 0.10)
        stage.draw(RaceCityFinish.shop, at: here, reach: .street) { mesh in
            mesh.sheet(base.moved(0, Self.street / 2, 0), wide, Self.street, RaceCityTile.shop(kind), [dark, (Float([0, 6, 11, 14, 2][dice.pick(5)]) + 0.5) / 16])
        }
        guard kind == 14 else { return }
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            mesh.sheet(base.moved(wide * 0.18, 1.55, 0.02), 1.7, 1.7, RaceCityTile.street(dice.roll() < 0.35 ? .muralKoi : .pasteups), [0.2, 0.02])
        }
    }

    private func awning(_ middle: RaceFrame, half: Float) {
        let cloth = RaceCityTile.street([.redStripe, .greenStripe, .blueCloth, .umbrella][dice.pick(4)]), here = spot(middle)
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            let parts = max(1, Int((half * 2 / 2.4).rounded())), step = half * 2 / Float(parts), drop = SIMD3<Float>(0, -0.26, 0), hem = RaceTile(low: cloth.low, high: [cloth.high.x, cloth.low.y + 0.015])
            for part in 0..<parts {
                let l = -half + Float(part) * step, r = l + step
                let a = middle.point(l, 2.72, 1.45), b = middle.point(r, 2.72, 1.45), c = middle.point(r, 3.30, 0.06), d = middle.point(l, 3.30, 0.06)
                mesh.pane(a, b, c, d, cloth, [0.5, 0.03])
                mesh.pane(b, a, d, c, cloth.mirrored, [0, 0.16])
                mesh.pane(a + drop, b + drop, b, a, hem, [0, 0.04])
                mesh.pane(b + drop, a + drop, a, b, hem, [0, 0.14])
            }
        }
    }

    private func crown(_ frame: RaceFrame, width: Float, depth: Float, top: Float, shape: Shape) {
        let here = spot(frame), stone = RaceCityTile.street(shape.style == 6 ? .granite : (shape.style == 1 ? .brick : (shape.style == 4 ? .enamel : .concrete)))
        let rise: Float = shape.style == 4 ? 0.7 : 1.1
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            for (x, z, w, d) in [(Float(0), Float(0.04), width + 0.24, Float(0.34)), (0, -depth, width + 0.24, 0.34)] { mesh.slab(frame.moved(x, top + rise / 2 - 0.1, z), [w, rise, d], stone) }
            for x in [-width / 2, width / 2] { mesh.slab(frame.moved(x, top + rise / 2 - 0.1, -depth / 2), [0.34, rise, depth], stone) }
            if shape.style != 4 { mesh.slab(frame.moved(0, top - 0.16, 0.14), [width + 0.5, 0.18, 0.56], stone) }
            mesh.floor(frame.point(-width / 2, top + 0.02, 0), frame.point(width / 2, top + 0.02, 0), frame.point(width / 2, top + 0.02, -depth), frame.point(-width / 2, top + 0.02, -depth), RaceCityTile.street(.roofing))
            guard shape.tower == 0 else { return }
            let hut = frame.moved(dice.float(-width * 0.25, width * 0.25), top + 1.3, -depth * 0.55)
            mesh.slab(hut, [3.4, 2.7, 3.0], RaceCityTile.street(.concrete))
            for index in 0..<2 {
                let unit = frame.moved(-width * 0.3 + Float(index) * 2.1, top + 0.75, -2.2)
                mesh.slab(unit, [1.5, 1.4, 1.2], RaceCityTile.street(.zinc))
            }
            if dice.roll() < 0.5 {
                let tank = frame.moved(dice.float(-width * 0.3, width * 0.3), top + 1.4, -depth * 0.35), first = mesh.positions.count
                mesh.lathe(tank, profile: [[1.1, 0], [1.15, 2.2], [0.1, 3.0]], sides: 12)
                mesh.recast(from: first, RaceCityTile.street(.planks), .zero)
                for (x, z) in [(Float(-0.7), Float(-0.7)), (0.7, -0.7), (0.7, 0.7), (-0.7, 0.7)] { mesh.pole(tank.point(x, -1.5, z), tank.point(x, 0.05, z), 0.07, RaceCityTile.swatch(.iron)) }
            } else {
                let mast = frame.moved(dice.float(-width * 0.3, width * 0.3), top, -depth * 0.4), tall = dice.float(4, 8)
                mesh.pole(mast.origin, mast.point(0, tall, 0), 0.07, RaceCityTile.swatch(.iron), tip: 0.03)
                mesh.slab(mast.moved(0, tall, 0), [0.22, 0.22, 0.22], RaceCityTile.swatch(.redLight), [0, 5])
            }
        }
        if let led = shape.led {
            stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
                let color = RaceCityTile.swatch(led)
                mesh.slab(frame.moved(0, top + rise - 0.16, 0.24), [width + 0.3, 0.12, 0.08], color, [0, 3.2])
                for x in [-width / 2 - 0.16, width / 2 + 0.16] {
                    mesh.slab(frame.moved(x, top + rise - 0.16, -depth / 2), [0.08, 0.12, depth + 0.4], color, [0, 3.2])
                    if shape.style == 4 { mesh.slab(frame.moved(x * 0.997, (Self.street + top) / 2, 0.10), [0.10, top - Self.street, 0.10], color, [0, 2.6]) }
                }
            }
        }
    }

    private func relief(_ frame: RaceFrame, width: Float, depth: Float, low: Float, shape: Shape) {
        let here = spot(frame), near = RaceReach.sidewalk, top = low + Float(shape.floors) * Self.floor
        let concrete = RaceCityTile.street(.concrete), iron = RaceCityTile.swatch(.iron)
        stage.draw(RaceCityFinish.block, at: here, reach: near) { mesh in
            switch shape.style {
            case 0, 2:
                for level in 1..<max(2, shape.floors) where level % 2 == 0 { mesh.slab(frame.moved(0, low + Float(level) * Self.floor, 0.07), [width, 0.14, 0.18], concrete) }
                for level in 0..<shape.floors {
                    for column in 0..<shape.bays where dice.roll() < 0.20 {
                        let unit = frame.moved((Float(column) - Float(shape.bays - 1) / 2) * Self.bay + dice.float(-1.1, 1.1), low + Float(level) * Self.floor + 0.55, 0.22)
                        mesh.slab(unit, [0.86, 0.58, 0.40], RaceCityTile.swatch(.white), [0.1, 0])
                        mesh.sheet(unit.moved(-0.10, 0, 0.205), 0.46, 0.46, RaceCityTile.street(.grate), .zero)
                    }
                }
            case 1:
                for level in [1, shape.floors] where level <= shape.floors { mesh.slab(frame.moved(0, low + Float(level) * Self.floor - 0.1, 0.10), [width + 0.1, 0.26, 0.26], RaceCityTile.street(.granite)) }
                guard shape.floors > 2, shape.bays > 3 else { break }
                let column = frame.moved((Float(dice.pick(shape.bays - 1)) - Float(shape.bays - 2) / 2) * Self.bay, 0, 0.62)
                for level in 1..<shape.floors {
                    let y = low + Float(level) * Self.floor - 0.1
                    mesh.slab(column.moved(0, y, 0), [3.6, 0.07, 1.15], RaceCityTile.street(.grate))
                    for rail: Float in [0.5, 1.0] { mesh.slab(column.moved(0, y + rail, 0.56), [3.6, 0.04, 0.04], iron) }
                    for post in 0...6 { mesh.slab(column.moved(-1.78 + Float(post) * 0.593, y + 0.5, 0.56), [0.035, 1.0, 0.035], iron) }
                    guard level + 1 < shape.floors else { continue }
                    let way: Float = level.isMultiple(of: 2) ? 1 : -1
                    let a = column.point(-1.5 * way, y + 0.05, 0.2), b = column.point(1.2 * way, y + Self.floor - 0.05, 0.2)
                    for z: Float in [0, 0.55] { mesh.pole(a + column.forward * z, b + column.forward * z, 0.05, iron, sides: 4) }
                    for step in 1..<11 {
                        let t = Float(step) / 11
                        mesh.slab(RaceFrame(origin: a + (b - a) * t + column.forward * 0.275, right: column.right, forward: column.forward), [0.24, 0.03, 0.55], iron)
                    }
                }
            case 3:
                for level in 0..<shape.floors { mesh.slab(frame.moved(0, low + Float(level) * Self.floor + 1.0, 0.09), [width, 0.10, 0.22], RaceCityTile.swatch(.silver), [0.5, 0]) }
            case 4:
                for column in 0...shape.bays { mesh.slab(frame.moved((Float(column) - Float(shape.bays) / 2) * Self.bay, (low + top) / 2, 0.13), [0.09, top - low, 0.30], RaceCityTile.swatch(.graphite), [0.8, 0]) }
            case 5:
                let panel: (RaceCityTile.Swatch, Float) = [(.graphite, 1.4), (.sand, 0.2), (.bottle, 0.7), (.white, 0.2), (.graphite, 1.4)][dice.pick(5)]
                for level in 0..<shape.floors {
                    for column in 0..<shape.bays where (column + shape.bays) % 3 != 0 || dice.roll() < 0.4 {
                        let deck = frame.moved((Float(column) - Float(shape.bays - 1) / 2) * Self.bay, low + Float(level) * Self.floor, 0.62)
                        mesh.slab(deck, [2.95, 0.16, 1.24], RaceCityTile.swatch(.white))
                        mesh.slab(deck.moved(0, 0.58, 0.60), [2.90, 0.95, 0.03], RaceCityTile.swatch(panel.0), [panel.1, 0])
                        mesh.slab(deck.moved(0, 1.08, 0.60), [2.95, 0.05, 0.07], RaceCityTile.swatch(.iron), [0.6, 0])
                        if dice.roll() < 0.35 { mesh.slab(deck.moved(dice.float(-1.0, 1.0), 0.45, 0.25), [0.5, 0.75, 0.45], RaceCityTile.swatch(.leaf)) }
                    }
                }
            case 6:
                for column in 0...shape.bays { mesh.slab(frame.moved((Float(column) - Float(shape.bays) / 2) * Self.bay, (low + top) / 2, 0.10), [0.46, top - low, 0.34], RaceCityTile.street(.granite), .zero) }
                for level in [1, shape.floors] where level <= shape.floors { mesh.slab(frame.moved(0, low + Float(level) * Self.floor - 0.05, 0.22), [width + 0.5, 0.30, 0.56], RaceCityTile.street(.granite)) }
            default:
                for column in 0...shape.bays where column.isMultiple(of: 2) { mesh.pole(frame.point((Float(column) - Float(shape.bays) / 2) * Self.bay + 0.2, low, 0.10), frame.point((Float(column) - Float(shape.bays) / 2) * Self.bay + 0.2, top, 0.10), 0.08, RaceCityTile.swatch(.iron)) }
            }
        }
    }

    func blade(_ frame: RaceFrame, _ sign: Int, x: Float, low: Float, width: Float, gap: Float = 0.35) {
        let tall = width * 4, here = spot(frame), centre = frame.moved(x, low + tall / 2, gap + width / 2), face = centre.turned(.pi / 2), iron = RaceCityTile.swatch(.graphite)
        let extra = SIMD2<Float>(dice.float(0, 0.95), dice.float(0.9, 1.3)), tile = RaceCityTile.blade(sign)
        stage.draw(Self.bladeSheet(sign), at: here, reach: .skyline) { mesh in
            mesh.sheet(face.moved(0, 0, 0.115), width, tall, tile, extra)
            mesh.sheet(face.turned(.pi).moved(0, 0, 0.115), width, tall, tile, extra)
        }
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            mesh.slab(face, [width + 0.07, tall + 0.07, 0.21], iron, [0.4, 0])
            for y in [low + 0.35, low + tall - 0.35] { mesh.slab(frame.moved(x, y, gap / 2), [0.08, 0.08, gap + 0.3], iron) }
        }
        bright(RaceCityTile.bladeLight[sign], at: centre.point(0, 0, 0.4), radius: 8, strength: 0.46)
    }

    func poster(_ advert: RaceCityAdvert, _ frame: RaceFrame, height: Float, power: Float = 1.0, legs: Float = 0, glows: Bool = true) {
        let here = spot(frame), iron = RaceCityTile.swatch(.graphite), width = height * advert.shape
        stage.draw(advert.finish, at: here, reach: .skyline) { $0.sheet(frame.moved(0, 0, 0.16), width, height, advert.tile, [1 + dice.float(0.05, 0.9), power]) }
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            mesh.slab(frame, [width + 0.3, height + 0.3, 0.28], iron, [0.3, 0])
            guard legs > 0 else { return }
            for step in 0...3 {
                let x = -width * 0.42 + width * 0.84 * Float(step) / 3
                mesh.pole(frame.point(x, -height / 2 - legs, -0.2), frame.point(x, height / 2, -0.2), 0.09, iron)
                mesh.pole(frame.point(x, -height / 2 - legs, -2.4), frame.point(x, height * 0.2, -0.2), 0.06, iron, sides: 4)
            }
        }
        if glows { bright(advert.light, at: frame.point(0, 0, 3), radius: 14, strength: 0.42) }
    }

    func screen(_ frame: RaceFrame, width: Float, height: Float, strip: Int, speed: Float, dots: Float = 90, light: SIMD3<Float>, repeats: Float? = nil) {
        let here = spot(frame), top = 1 - Float(strip) / 8, span = repeats ?? max(0.1, width / height / 8)
        stage.draw(RaceCityFinish.screen, at: here, reach: .skyline) { mesh in
            mesh.sheet(frame.moved(0, 0, 0.18), width, height, RaceTile(low: [0, top - 0.124], high: [span, top - 0.001]), [speed, dots * 4])
        }
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { $0.slab(frame, [width + 0.4, height + 0.4, 0.32], RaceCityTile.swatch(.graphite), [0.4, 0]) }
        bright(light, at: frame.point(0, 0, 4), radius: 20, strength: 0.6)
    }

    @discardableResult func lot(at along: Double, side: Double, offset: Double = RaceCityBuilder.front, bays: Int, floors: Int, district: RaceCityDistrict, deep: [Int] = [4, 3, 2], adjust: ((inout Shape) -> Void)? = nil) -> Bool {
        let frame = facing(along, side, offset)
        for depth in deep {
            guard fits(RaceCityPlot(frame, width: Float(bays) * Self.bay, depth: Float(depth) * Self.bay)) else { continue }
            let style = district.styles[dice.pick(district.styles.count)]
            var shape = Shape(bays: bays, floors: floors, deep: depth, style: style, hue: style == 1 || style == 4 ? [0, 12, 15][dice.pick(3)] : district.hues[dice.pick(district.hues.count)], shops: [])
            shape.shops = district.shops
            shape.awning = district.awnings
            for _ in 0..<max(1, bays / 2) where dice.roll() < district.blades {
                if let sign = claim("blade", district.blade, Self.commonBlades, at: along) { shape.blades.append(sign) }
            }
            if dice.roll() < district.towers, bays > 3 { shape.tower = 5 + dice.pick(9) }
            if style == 4 || style == 3 || dice.roll() < district.led { shape.led = [.coolLight, .blueLight, .violetLight, .amberLight, .warmLight, .pinkLight][dice.pick(6)] }
            adjust?(&shape)
            building(frame, shape)
            return true
        }
        return false
    }

    func terrace(from: Double, to: Double, side: Double, offset: Double = RaceCityBuilder.front, district: RaceCityDistrict, gaps: [ClosedRange<Double>] = []) {
        var along = from
        while along < to - 5 {
            if let gap = gaps.first(where: { $0.contains(along + 0.5) }) {
                along = gap.upperBound
                continue
            }
            let next = gaps.map(\.lowerBound).filter { $0 > along }.min() ?? to, room = min(next, to) - along
            let middle = lane.frame(at: along + 6), bend = max(0.4, 1 - side * offset * middle.curvature)
            let limit = Int((room * bend / Double(Self.bay)).rounded(.down))
            guard limit >= 2 else {
                along = min(next, to) + 0.01
                continue
            }
            var bays = district.bays.lowerBound + dice.pick(district.bays.count)
            if abs(middle.curvature) > 0.008 { bays = min(bays, 3) }
            if bays > limit || limit - bays == 1 { bays = min(limit, district.bays.upperBound + 1) }
            let floors = district.floors.lowerBound + dice.pick(district.floors.count)
            var moved = 1.6
            for size in Set([bays, 3, 2]).filter({ $0 <= bays }).sorted(by: >) {
                let width = Double(Float(size) * Self.bay) / bend
                if lot(at: along + width / 2, side: side, offset: offset, bays: size, floors: floors, district: district) {
                    moved = width
                    break
                }
            }
            along += moved
        }
    }
}
