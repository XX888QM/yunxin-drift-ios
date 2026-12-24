import RealityKit
import UIKit
import simd

extension RaceCityBuilder {
    static let kerbLine = 9.68

    func pavement(from: Double, to: Double, side: Double, outer: Double = RaceCityBuilder.front + 0.2) {
        let count = max(1, Int(((to - from) / 2.56).rounded())), step = (to - from) / Double(count)
        let edges = [Self.kerbLine, 12.24, outer]
        for index in 0..<count {
            let a = lane.frame(at: from + Double(index) * step), b = lane.frame(at: from + Double(index + 1) * step)
            stage.draw(RaceCityFinish.block, along: from + (Double(index) + 0.5) * step, reach: .street) { mesh in
                for band in 0..<2 {
                    let near = side * edges[band], far = side * edges[band + 1]
                    mesh.floor(a.point(near, 0.10), a.point(far, 0.10), b.point(far, 0.10), b.point(near, 0.10), RaceCityTile.street(band == 0 ? .wetPaver : .tactile))
                }
                let low = a.point(side * Self.kerbLine, -0.2), next = b.point(side * Self.kerbLine, -0.2), up = SIMD3<Float>(0, 0.3, 0), stone = RaceCityTile.street(.granite)
                if side > 0 { mesh.pane(low, next, next + up, low + up, stone, .zero) } else { mesh.pane(next, low, low + up, next + up, stone, .zero) }
            }
        }
    }

    func parapet(_ length: Double) {
        let step = 2.56, count = Int(length / step), size = length / Double(count)
        let bends = lane.corners(tighterThan: 70), hazard = RaceCityTile.street(.hazard), cap = RaceCityTile.swatch(.graphite)
        for index in 0..<count {
            let one = Double(index) * size, two = one + size, middle = one + size / 2
            guard middle > 75, middle < length - 47 else { continue }
            let a = lane.frame(at: one), b = lane.frame(at: two), corner = bends.first { middle > $0.from - 34 && middle < $0.to + 14 }
            let tone: RaceCityTile.Swatch = middle < 190 || (middle > 612 && middle < 770) ? .amberLight : (middle > 946 && middle < 1_056 ? .pinkLight : (middle > 1_204 && middle < 1_380 ? .greenLight : .blueLight))
            let shine: SIMD3<Float> = corner != nil || tone == .amberLight ? [1.0, 0.50, 0.12] : (tone == .pinkLight ? [1.0, 0.12, 0.42] : (tone == .greenLight ? [0.12, 1.0, 0.42] : [0.12, 0.52, 1.0]))
            for side in [-1.0, 1.0] {
                if index.isMultiple(of: 2) { bright(shine, at: a.point(side * 8.9, 0.6), radius: 3.4, strength: 0.34) }
                let warned = corner.map { $0.sign * side < 0 } ?? false
                let concrete = RaceCityTile.street(index % 9 == (side > 0 ? 3 : 7) ? .barrierSticker : .barrier)
                func strip(_ mesh: inout RaceKitMesh, _ low: (Double, Float), _ high: (Double, Float), _ tile: RaceTile, _ extra: SIMD2<Float>) {
                    let p = a.point(side * low.0, low.1), q = b.point(side * low.0, low.1), r = b.point(side * high.0, high.1), s = a.point(side * high.0, high.1)
                    if side > 0 { mesh.pane(p, q, r, s, tile, extra) } else { mesh.pane(q, p, s, r, tile, extra) }
                }
                stage.draw(RaceCityFinish.block, along: middle, reach: .street) { mesh in
                    let span = concrete.high.y - concrete.low.y, foot = RaceTile(low: concrete.low, high: [concrete.high.x, concrete.low.y + span * 0.28])
                    let face = RaceTile(low: [concrete.low.x, concrete.low.y + span * 0.28], high: [concrete.high.x, concrete.low.y + span * 0.78])
                    strip(&mesh, (8.925, 0.02), (8.935, 0.11), foot, [1.0, 0])
                    strip(&mesh, (8.935, 0.11), (9.105, 0.32), foot, [1.3, 0])
                    if warned { strip(&mesh, (9.105, 0.32), (9.168, 0.86), RaceTile(low: hazard.low, high: [hazard.high.x, hazard.low.y + 0.025]), [1.0, 0.02]) }
                    else { strip(&mesh, (9.105, 0.32), (9.168, 0.86), face, [1.5, 0]) }
                    let u = b.point(side * 9.665, 0.05), v = a.point(side * 9.665, 0.05), w = a.point(side * 9.465, 0.89), x = b.point(side * 9.465, 0.89)
                    if side > 0 { mesh.pane(u, v, w, x, concrete, [0.4, 0]) } else { mesh.pane(v, u, x, w, concrete, [0.4, 0]) }
                    let p = a.local(side * 9.32, 0.925), q = b.local(side * 9.32, 0.925), beam = RaceFrame(origin: (p.origin + q.origin) / 2, right: simd_normalize(p.right + q.right), forward: simd_normalize(q.origin - p.origin))
                    let long = simd_distance(p.origin, q.origin)
                    mesh.slab(beam, [0.36, 0.07, long + 0.02], cap, [0.5, 0])
                    if index.isMultiple(of: 2) || warned { mesh.slab(beam.moved(Float(-side) * 0.19, -0.005, 0), [0.025, 0.03, long * 0.80], RaceCityTile.swatch(warned ? .amberLight : tone), [0, warned ? 2.4 : 1.6]) }
                }
            }
        }
    }

    func pitLane() {
        let side = -stage.ground.outsideSign, shopTile = RaceCityTile.shop(4)
        for bay in 0..<7 {
            let along = -30 + Double(bay) * 12.4, frame = lane.frame(at: along), here = frame.plan(side * 21)
            guard lane.locate(here).distance > 19, lane.locate(frame.plan(side * 30)).distance > 14 else { continue }
            let base = RaceFrame(origin: SIMD3(Float(here.x), Float(frame.height) - 0.12, Float(here.y)), yaw: stage.facing(from: here, toward: frame.position))
            stage.draw(RaceCityFinish.shop, along: along, reach: .street) { mesh in
                mesh.sheet(base.moved(0.2, 1.72, -0.36), 5.2, 3.5, RaceTile(low: shopTile.low, high: [shopTile.high.x, shopTile.low.y + (shopTile.high.y - shopTile.low.y) * 0.72]), [3 + dice.float(0.85, 0.96), 0.03])
            }
            stage.draw(RaceCityFinish.block, along: along, reach: .street) { mesh in
                mesh.slab(base.moved(0, 4.13, 2.28), [12.3, 0.08, 0.08], RaceCityTile.swatch(.coolLight), [0, 3.2])
                mesh.slab(base.moved(0, 7.10, 2.40), [12.3, 0.08, 0.08], RaceCityTile.swatch(.amberLight), [0, 3.0])
                for x: Float in [-4.4, 4.7] { mesh.sheet(base.moved(x, 1.9, -0.30), 1.8, 2.5, RaceCityTile.street(bay.isMultiple(of: 2) ? .posterWarm : .posterCool), [0.2, 0.9]) }
            }
            bright([0.85, 0.92, 1.0], at: base.point(0, 3, 4), radius: 9, strength: 0.9)
        }
    }

    static let firstLamp = 0.35
    static func lampCount(_ length: Double) -> Int { Int(length / 64) * 2 + 2 }
    static func lampGap(_ length: Double) -> Double { length / Double(lampCount(length)) }

    func lamps() {
        let count = Self.lampCount(stage.track.length), warm = SIMD3<Float>(1.0, 0.62, 0.30)
        for index in 0..<count {
            let along = (Double(index) + Self.firstLamp) * Self.lampGap(stage.track.length), side: Double = index.isMultiple(of: 2) ? 1 : -1
            guard !covered(along) else { continue }
            lamp(facing(along, side, 10.05), along: along)
            stage.shade.glow(lane.frame(at: along).plan(side * 6.8), radius: 7.5, strength: 0.40)
            bright(warm, at: lane.frame(at: along).point(side * 9.5, 8), radius: 11, strength: 0.42)
        }
    }

    private func lamp(_ frame: RaceFrame, along: Double) {
        let iron = RaceCityTile.swatch(.graphite), tall: Float = 8.1, arm: Float = 3.4
        stage.draw(RaceCityFinish.block, along: along, reach: .street) { mesh in
            mesh.pole(frame.point(0, -0.2, 0), frame.point(0, 1.1, 0), 0.15, iron, [0.4, 0], sides: 8)
            mesh.pole(frame.point(0, 1.1, 0), frame.point(0, tall - 0.7, 0), 0.095, iron, [0.4, 0], sides: 8, tip: 0.07)
            var last = frame.point(0, tall - 0.7, 0)
            for step in 1...5 {
                let t = Float(step) / 5 * .pi / 2, next = frame.point(0, tall - 0.7 + 0.95 * sin(t), arm * (1 - cos(t)))
                mesh.pole(last, next, 0.06, iron, [0.4, 0], sides: 6)
                last = next
            }
            let head = frame.moved(0, tall + 0.27, arm)
            mesh.slab(head, [0.34, 0.11, 0.95], iron, [0.4, 0])
            mesh.slab(head.moved(0, -0.065, 0), [0.24, 0.03, 0.78], RaceCityTile.swatch(.warmLight), [0, 7])
            mesh.slab(frame.moved(0, 3.3, 0.10), [0.12, 1.1, 0.05], RaceCityTile.swatch(.blueLight), [0, 2.2])
        }
        stage.featureCount += 1
    }

    func covered(_ along: Double) -> Bool { along > 1_446 && along < 1_560 }

    func parked(at along: Double, side: Double, offset: Double = 11.6, turn: Float = 0) {
        let frame = lane.frame(at: along).local(side * offset, 0.10).turned(turn + (dice.roll() < 0.5 ? 0 : .pi)), here = spot(frame)
        guard lane.locate(here).distance > 10.9 else { return }
        car(frame, at: here, reach: .sidewalk) { [stage] in stage.shade.contact(here, radius: 2.4, strength: 0.7) }
    }

    func car(_ frame: RaceFrame, at here: SIMD2<Double>, reach: RaceReach, finish: RaceFinish = RaceCityFinish.block, lit: Bool = false, tone: RaceCityTile.Swatch? = nil, stacked: Bool = false, _ extra: @escaping () -> Void = {}) {
        guard !Self.models.isEmpty else { return }
        let kind = dice.pick(Self.models.count)
        let paints: [RaceCityTile.Swatch] = [.cream, .black, .red, .navy, .silver, .white, .graphite, .bottle, .ochre, .silver, .white]
        let paint = RaceCityTile.swatch(tone ?? paints[dice.pick(paints.count)]).low
        let codes: [(SIMD2<Float>, SIMD2<Float>)] = [
            (paint, [0.9, 0]), (RaceCityTile.swatch(.ink).low, [0.25, 0]), (RaceCityTile.swatch(.black).low, [2.0, 0]), (RaceCityTile.swatch(.silver).low, [0.9, 0]),
            (RaceCityTile.swatch(.ink).low, .zero), (RaceCityTile.swatch(.coolLight).low, [0.6, lit ? 5 : 0.05]), (RaceCityTile.swatch(.redLight).low, [0.4, lit ? 3 : 0.10]), (paint, [0.9, 0])]
        func paintWork(_ model: RaceKitMesh, _ mesh: inout RaceKitMesh) {
            let first = mesh.positions.count
            mesh.append(model, frame.matrix)
            for index in first..<mesh.positions.count {
                let code = codes[max(0, min(7, Int(mesh.uvs[index].x * 8)))]
                mesh.uvs[index] = code.0
                mesh.extras[index] = code.1
            }
        }
        func place() {
            let near = RaceReach(near: 0, far: 74)
            stage.draw(finish, at: here, reach: near) { paintWork(Self.models[kind], &$0) }
            extra()
            guard Self.farModels.indices.contains(kind) else { return }
            stage.draw(finish, at: here, reach: near.beyond(to: reach.far)) { paintWork(Self.farModels[kind], &$0) }
        }
        if stacked { place() } else { fleet.append((RaceCityPlot(frame.moved(0, 0, 2.7), width: 2.5, depth: 5.4), place)) }
    }

    static let models = shapes("city_cars.usdz"), farModels = shapes("city_cars_far.usdz")

    private static func shapes(_ file: String) -> [RaceKitMesh] {
        guard let source = try? Entity.load(named: file) else { return [] }
        return RaceKitMesh.parts(of: source).map(\.mesh)
    }

    func tree(at along: Double, side: Double, offset: Double = 12.3, height: Float = 6.6, seed: Int, lights: RaceCityTile.Swatch? = .warmLight) {
        let frame = lane.frame(at: along).local(side * offset, 0.10), here = spot(frame)
        guard lane.locate(here).distance > 10.4 else { return }
        take(frame, width: 1.0, depth: 1.0)
        var own = RaceDice(seed)
        let bark = RaceCityTile.street(.bark), near = RaceReach.sidewalk, form = seed % 3, fork = height * [0.40, 0.34, 0.46][form], thick = height * 0.024
        let wide = height * [0.36, 0.27, 0.42][form], top = height * [0.96, 1.18, 0.90][form], lean = own.float(-0.05, 0.05) * height
        let split = frame.point(lean, fork, 0)
        var limbs = [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, Float)]()
        let arms = [6, 5, 7][form]
        for index in 0..<arms {
            let angle = Float(index) / Float(arms) * 2 * .pi + own.float(-0.35, 0.35), out = SIMD3<Float>(cos(angle), 0, sin(angle))
            let reach = wide * own.float(0.72, 1.05) * (index.isMultiple(of: 2) ? 1 : 0.72), rise = (top - fork) * (index.isMultiple(of: 2) ? own.float(0.42, 0.62) : own.float(0.78, 0.95))
            let knee = split + out * reach * 0.45 + [0, rise * 0.62, 0], tip = split + out * reach + [0, rise, 0]
            limbs.append((split, knee, tip, thick * own.float(0.42, 0.58)))
            let twig = simd_normalize(out + SIMD3(-out.z, 0.5, out.x) * own.float(-0.8, 0.8))
            limbs.append((knee, knee + twig * reach * 0.28, knee + twig * reach * 0.62 + [0, rise * 0.18, 0], thick * 0.26))
        }
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            mesh.slab(frame.moved(0, 0.03, 0), [1.5, 0.05, 1.5], RaceCityTile.street(.grate))
            mesh.pole(frame.origin, frame.point(lean * 0.4, fork * 0.55, 0), thick * 1.35, bark, sides: 8, tip: thick * 1.05)
            mesh.pole(frame.point(lean * 0.4, fork * 0.55, 0), split, thick * 1.05, bark, sides: 8, tip: thick * 0.9)
            for limb in limbs {
                mesh.pole(limb.0, limb.1, limb.3, bark, sides: 5, tip: limb.3 * 0.7)
                mesh.pole(limb.1, limb.2, limb.3 * 0.7, bark, sides: 4, tip: limb.3 * 0.25)
            }
        }
        func leaves(_ each: Int, _ size: Float, _ mesh: inout RaceKitMesh) {
            for limb in limbs {
                for index in 0..<each {
                    let t = each == 1 ? 0.8 : 0.40 + 0.66 * Float(index) / Float(each - 1), along = limb.1 + (limb.2 - limb.1) * t
                    let jitter = SIMD3<Float>(own.float(-1, 1), own.float(-0.5, 0.7), own.float(-1, 1)) * size * 0.34, middle = along + jitter
                    let turn = own.float(0, 2 * .pi), scale = size * own.float(0.75, 1.2), right = SIMD3<Float>(cos(turn), own.float(-0.35, 0.35), sin(turn)) * scale
                    let up = SIMD3<Float>(own.float(-0.3, 0.3), own.float(0.65, 1.0), own.float(-0.3, 0.3)) * scale
                    let lit = max(0.18, min(0.9, 0.86 - (middle.y - split.y) / max(0.1, top - fork) * 0.55 + own.float(-0.10, 0.12)))
                    mesh.pane(middle - right / 2 - up / 2, middle + right / 2 - up / 2, middle + right / 2 + up / 2, middle - right / 2 + up / 2, RacePlant.clump.tile, [0.7, lit])
                }
            }
        }
        stage.draw(RaceCityFinish.canopy, at: here, reach: near) { leaves(4, wide * 0.62, &$0) }
        stage.draw(RaceCityFinish.canopy, at: here, reach: near.beyond(to: 700)) { leaves(1, wide * 1.15, &$0) }
        stage.shade.contact(here, radius: Double(wide) * 0.8, strength: 0.35)
        guard let lights else { return }
        let bulb = RaceCityTile.swatch(lights)
        let toward = RaceFrame(origin: .zero, right: frame.right * -1, forward: frame.forward * -1)
        stage.draw(RaceCityFinish.block, at: here, reach: .close) { mesh in
            func spark(_ point: SIMD3<Float>, _ size: Float, _ power: Float) {
                let r = toward.right * size, up = SIMD3<Float>(0, size, 0)
                mesh.pane(point - r - up * 0.2, point + r * 0.2 - up, point + r + up * 0.2, point - r * 0.2 + up, bulb, [0, power])
            }
            for index in 1...40 {
                let t = Float(index) / 40, angle = t * 6 * 2 * .pi, r = thick * (1.55 - 0.5 * t), next = frame.point(lean * t + cos(angle) * r, 0.35 + t * (fork - 0.4), sin(angle) * r)
                if index % 2 == 0 { spark(next, 0.040, 2.6) }
            }
            for limb in limbs where limb.3 > thick * 0.3 {
                for (a, b) in [(limb.0, limb.1), (limb.1, limb.2)] {
                    let count = max(3, Int(simd_distance(a, b) / 0.20))
                    for index in 0..<count {
                        let point = a + (b - a) * (Float(index) + 0.5) / Float(count) + [0, -0.05 - limb.3, 0]
                        spark(point, 0.042, 3.0)
                    }
                }
            }
        }
        bright([1.0, 0.70, 0.38], at: frame.point(0, fork + 1, 0), radius: 4.6, strength: 0.85)
    }

    func lantern(_ mesh: inout RaceKitMesh, at point: SIMD3<Float>, size: Float) {
        let frame = RaceFrame(origin: point), first = mesh.positions.count
        mesh.lathe(frame, profile: [[0.30, 0], [0.50, 0.12], [0.62, 0.38], [0.62, 0.62], [0.50, 0.88], [0.30, 1.0]].map { $0 * size }, sides: 10)
        mesh.recast(from: first, RaceCityTile.street(.lantern), [0, 1.35])
        mesh.slab(frame.moved(0, -0.10 * size, 0), SIMD3(0.10, 0.36, 0.10) * size, RaceCityTile.swatch(.amberLight), [0, 0.8])
    }

    func garland(from a: SIMD3<Float>, to b: SIMD3<Float>, sag: Float, count: Int, size: Float, at along: Double, lanterns: Bool = true, bulb: RaceCityTile.Swatch = .warmLight) {
        let steps = 14, iron = RaceCityTile.swatch(.ink)
        func place(_ t: Float) -> SIMD3<Float> { a + (b - a) * t - SIMD3(0, sag * 4 * t * (1 - t), 0) }
        stage.draw(RaceCityFinish.block, along: along, reach: .street) { mesh in
            for step in 0..<steps { mesh.pole(place(Float(step) / Float(steps)), place(Float(step + 1) / Float(steps)), 0.018, iron, sides: 3) }
            for index in 0..<count {
                let point = place((Float(index) + 0.5) / Float(count))
                if lanterns { lantern(&mesh, at: point - SIMD3(0, size * 1.08, 0), size: size) }
                else { mesh.slab(RaceFrame(origin: point - SIMD3(0, 0.12, 0)), [0.13, 0.16, 0.13], RaceCityTile.swatch(bulb), [0, 6]) }
            }
        }
    }

    func stall(at along: Double, side: Double, offset: Double = 11.5, kind: Int) {
        let frame = facing(along, side, offset), here = spot(frame), wide: Float = 3.4
        guard lane.locate(here).distance > 11 else { return }
        let cloth = RaceCityTile.street([.redStripe, .greenStripe, .blueCloth][kind % 3]), wood = RaceCityTile.street(.planks), iron = RaceCityTile.swatch(.silver)
        stage.draw(RaceCityFinish.block, at: here, reach: .sidewalk) { mesh in
            for x in [-wide / 2, wide / 2] { for z: Float in [-1.0, 1.0] { mesh.pole(frame.point(x, 0, z), frame.point(x, 2.55, z), 0.035, iron, sides: 5) } }
            let ridge = SIMD3<Float>(0, 0.55, 0)
            for (z, way) in [(Float(1.25), Float(1)), (-1.25, -1)] {
                let a = frame.point(-wide / 2 - 0.15, 2.5, z), b = frame.point(wide / 2 + 0.15, 2.5, z), c = frame.point(wide / 2 + 0.15, 2.5, 0) + ridge, d = frame.point(-wide / 2 - 0.15, 2.5, 0) + ridge
                if way > 0 { mesh.pane(a, b, c, d, cloth, [0, 0.10]); mesh.pane(b, a, d, c, cloth, [0, 0.45]) } else { mesh.pane(b, a, d, c, cloth, [0, 0.10]); mesh.pane(a, b, c, d, cloth, [0, 0.45]) }
                let drop = SIMD3<Float>(0, -0.28, 0), hem = RaceTile(low: cloth.low, high: [cloth.high.x, cloth.low.y + 0.03])
                if way > 0 { mesh.pane(a + drop, b + drop, b, a, hem, [0, 0.15]) } else { mesh.pane(b + drop, a + drop, a, b, hem, [0, 0.15]) }
            }
            mesh.slab(frame.moved(0, 0.48, 0.55), [wide - 0.1, 0.96, 0.75], wood)
            mesh.sheet(frame.moved(0, 1.12, 0.60).tipped(-0.75), wide - 0.2, 0.80, RaceCityTile.street(kind % 3 == 1 ? .magazines : .fruit), [0, 0.38])
            mesh.sheet(frame.moved(0, 1.3, -0.95), wide, 2.4, RaceCityTile.street(kind % 3 == 0 ? .planks : .blueCloth), [0, 0.10])
            mesh.sheet(frame.moved(dice.float(-0.8, 0.8), 1.95, -0.92), 1.5, 0.75, RaceCityTile.street(kind % 2 == 0 ? .menu : .magazines), [0, 0.5])
            for x: Float in [-1, 0, 1] { mesh.slab(frame.moved(x, 2.38, 0.5), [0.16, 0.20, 0.16], RaceCityTile.swatch(.warmLight), [0, 7]) }
        }
        person(at: frame.point(dice.float(-0.7, 0.7), 0, -0.35), facing: frame.forward, pose: 8, own: 0.18)
        if kind % 3 != 1 {
            let guest = frame.point(dice.float(-1.0, 1.0), 0, 1.15)
            if lane.locate(SIMD2(Double(guest.x), Double(guest.z))).distance > 10.1 { person(at: guest, facing: frame.right, pose: 6 + dice.pick(2), own: 0.14) }
        }
        if kind % 4 == 0 { vapour(at: frame.point(0.9, 1.0, 0.3), height: 2.4, width: 0.7, strength: 0.45, grate: false) }
        bright([1.0, 0.66, 0.34], at: frame.point(0, 2.6, 0.8), radius: 5.5, strength: 0.85)
        stage.shade.contact(here, radius: 2.2, strength: 0.4)
    }

    func vending(at along: Double, side: Double, offset: Double = 13.9, count: Int) {
        for index in 0..<count {
            let frame = facing(along + Double(index) * 1.12, side, offset), here = spot(frame), cool = dice.roll() < 0.5
            stage.draw(RaceCityFinish.block, at: here, reach: .sidewalk) { mesh in
                mesh.slab(frame.moved(0, 0.95, 0), [1.04, 1.9, 0.78], RaceCityTile.swatch(cool ? .navy : .red), [0.4, 0])
                mesh.sheet(frame.moved(0, 0.95, 0.395), 1.0, 1.84, RaceCityTile.street([[.vendingRed, .vendingCream], [.vendingBlue, .vendingTeal]][cool ? 1 : 0][index % 2]), [0.3, 1.0])
            }
            bright(cool ? [0.6, 0.85, 1.0] : [1.0, 0.7, 0.55], at: frame.point(0, 1.4, 1.2), radius: 3.6, strength: 0.55)
        }
    }

    func shelter(at along: Double, side: Double, offset: Double = 11.6) {
        let frame = facing(along, side, offset), here = spot(frame), iron = RaceCityTile.swatch(.graphite)
        take(frame, width: 5.2, depth: 1.7)
        stage.draw(RaceCityFinish.block, at: here, reach: .sidewalk) { mesh in
            mesh.slab(frame.moved(0, 2.6, 0.1), [5.2, 0.12, 1.7], iron, [0.5, 0])
            mesh.slab(frame.moved(0, 2.52, 0.1), [4.8, 0.03, 0.18], RaceCityTile.swatch(.coolLight), [0, 4])
            for x: Float in [-2.5, 0.6, 2.5] { mesh.slab(frame.moved(x, 1.3, -0.65), [0.08, 2.6, 0.08], iron) }
            mesh.slab(frame.moved(-0.95, 1.35, -0.68), [3.0, 1.9, 0.03], RaceCityTile.swatch(.ink), [1.8, 0])
            mesh.slab(frame.moved(-0.9, 0.48, -0.35), [2.8, 0.07, 0.42], RaceCityTile.street(.planks))
            mesh.slab(frame.moved(1.55, 1.25, -0.55), [1.5, 2.2, 0.20], iron)
            mesh.sheet(frame.moved(1.55, 1.25, -0.44), 1.36, 2.04, RaceCityTile.street([.lightboxRun, .lightboxJazz, .posterCool][dice.pick(3)]), [0.3, 1.3])
            mesh.sheet(frame.moved(-1.9, 1.75, -0.63), 0.9, 0.9, RaceCityTile.street(.busStop), [0.2, 0.5])
        }
        bright([0.75, 0.88, 1.0], at: frame.point(0, 2.5, 0.6), radius: 6, strength: 0.7)
    }

    func signal(at along: Double, side: Double, phase: Int) {
        let frame = facing(along, side, 10.4), here = spot(frame), iron = RaceCityTile.swatch(.graphite), arm: Float = 4.8
        let colors: [RaceCityTile.Swatch] = [.redLight, .amberLight, .greenLight]
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            mesh.pole(frame.point(0, 0, 0), frame.point(0, 6.6, 0), 0.11, iron, sides: 8, tip: 0.08)
            mesh.pole(frame.point(0, 6.3, 0), frame.point(0, 6.5, arm), 0.07, iron, sides: 6, tip: 0.05)
            for (z, y) in [(Float(2.0), Float(5.85)), (arm, 5.95), (0.3, 3.1)] {
                let head = frame.moved(z < 1 ? 0.0 : 0, y, z), face = head.turned(side > 0 ? .pi / 2 : -.pi / 2)
                mesh.slab(face, [0.38, 1.10, 0.28], iron, [0.2, 0])
                for lamp in 0..<3 {
                    let on = lamp == phase
                    mesh.slab(face.moved(0, 0.33 - Float(lamp) * 0.33, 0.13), [0.22, 0.22, 0.06], on ? RaceCityTile.swatch(colors[lamp]) : RaceCityTile.swatch(.ink), [0.3, on ? 7 : 0])
                }
            }
        }
    }

    func vapour(at point: SIMD3<Float>, height: Float = 4.5, width: Float = 1.6, strength: Float = 0.42, grate: Bool = true) {
        let here = SIMD2(Double(point.x), Double(point.z))
        stage.draw(RaceCityFinish.steam, at: here, reach: .sidewalk) { mesh in
            for index in 0..<2 {
                let angle = Float(index) * .pi / 2 + 0.6, right = SIMD3<Float>(cos(angle), 0, sin(angle)) * width / 2, seed = dice.float(0, 1)
                mesh.pane(point - right, point + right, point + right * 1.8 + SIMD3(0.4, height, 0.2), point - right * 1.8 + SIMD3(0.4, height, 0.2), .unit, [seed, strength])
            }
        }
        guard grate else { return }
        stage.draw(RaceCityFinish.block, at: here, reach: .sidewalk) { mesh in
            mesh.slab(RaceFrame(origin: point - SIMD3(0, 0.02, 0)), [1.3, 0.06, 1.3], RaceCityTile.street(.grate))
        }
    }

    func furniture(from: Double, to: Double, side: Double, cars: Double, trees: Bool, seed: Int, skip: [ClosedRange<Double>] = []) {
        var along = from + 4, index = 0
        while along < to - 4 {
            defer { index += 1 }
            if skip.contains(where: { $0.contains(along) }) {
                along += 5
                continue
            }
            if trees {
                if index % 5 != 3 { tree(at: along, side: side, height: dice.float(5.6, 8.0), seed: seed + index) }
                along += dice.roll(6, 9)
                if dice.roll() < cars { parked(at: along, side: side) } else { folk(at: along, side: side, offset: dice.roll(10.8, 13.2)) }
                along += dice.roll(6, 8.5)
            } else if dice.roll() < cars {
                parked(at: along, side: side)
                along += dice.roll(6.4, 8.2)
            } else {
                switch dice.pick(7) {
                case 0: vending(at: along, side: side, count: 1 + dice.pick(3))
                case 1, 2:
                    folk(at: along, side: side, offset: dice.roll(10.6, 12.8))
                    folk(at: along + 0.9, side: side, offset: dice.roll(10.6, 12.8))
                case 3: vapour(at: lane.frame(at: along).point(side * 12.6, 0.12))
                case 4: for step in 0..<(2 + dice.pick(3)) { scooter(facing(along + Double(step) * 0.9, side, 11.2).turned(dice.float(0.2, 0.4))) }
                case 5:
                    let box = facing(along, side, 10.7)
                    stage.draw(RaceCityFinish.block, at: spot(box), reach: .sidewalk) { mesh in mesh.slab(box.moved(0, 0.75, 0), [1.5, 1.5, 0.55], RaceCityTile.street(.cabinet), [0.4, 0]) }
                default: bin(facing(along, side, 12.9))
                }
                along += dice.roll(7, 12)
            }
        }
    }
}
