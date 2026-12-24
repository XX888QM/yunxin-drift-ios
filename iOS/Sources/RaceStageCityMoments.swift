import RealityKit
import UIKit
import simd

extension RaceCityBuilder {
    func ribbon(from: Double, to: Double, side: Double, offset: Double, low: Float, height: Float, strip: Int, speed: Float, light: SIMD3<Float>) {
        let count = max(2, Int((to - from) / 3)), step = (to - from) / Double(count), top = 1 - Float(strip) / 8, arrows = [0, 4, 5].contains(strip)
        var travelled: Float = 0
        for index in 0..<count {
            let one = from + Double(index) * step, two = one + step
            let a = lane.frame(at: one).point(side * offset, low), b = lane.frame(at: two).point(side * offset, low), wide = simd_distance(a, b), up = SIMD3<Float>(0, height, 0)
            let u0 = travelled / height / 8, u1 = (travelled + wide) / height / 8
            travelled += wide
            take(lane.frame(at: one + step / 2).local(side * offset), width: 0.4, depth: Float(step))
            stage.draw(RaceCityFinish.screen, along: one + step / 2, reach: .skyline) { mesh in
                let ends = side > 0 ? (u0, u1) : (arrows ? (u1, u0) : (1 - u1, 1 - u0)), tile = RaceTile(low: [ends.0, top - 0.123], high: [ends.1, top - 0.002])
                if side > 0 { mesh.pane(a, b, b + up, a + up, tile, [speed, 70]) } else { mesh.pane(b, a, a + up, b + up, tile, [speed, 70]) }
            }
            stage.draw(RaceCityFinish.block, along: one + step / 2, reach: .street) { mesh in
                let iron = RaceCityTile.swatch(.graphite), out = lane.frame(at: one).local(side * offset, low).right * Float(side) * 0.12
                if side > 0 { mesh.pane(b + out, a + out, a + out + up, b + out + up, iron, .zero) } else { mesh.pane(a + out, b + out, b + out + up, a + out + up, iron, .zero) }
                for y in [low - 0.05, low + height] {
                    let lift = SIMD3<Float>(0, y - low, 0)
                    mesh.pole(a + lift + out / 2, b + lift + out / 2, 0.06, iron, sides: 6)
                }
                mesh.pole(SIMD3(a.x, a.y - low, a.z) + out, a + up + out, 0.07, iron, sides: 6)
            }
            if index.isMultiple(of: 2) { bright(light, at: a + up / 2 - lane.frame(at: one).local().right * Float(side) * 2.0, radius: 6, strength: 0.38) }
        }
    }

    func neonGate(at along: Double, height: Float, tones: [RaceCityTile.Swatch], light: SIMD3<Float>) {
        let frame = lane.frame(at: along).local(), here = spot(frame), reach: Float = 10.6, iron = RaceCityTile.swatch(.graphite)
        for x in [-reach, reach] { take(frame.moved(x, 0, 0), width: 1.3, depth: 1.6) }
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            for x in [-reach, reach] {
                mesh.slab(frame.moved(x, height / 2, 0), [0.7, height, 0.9], iron, [0.5, 0])
                mesh.slab(frame.moved(x, 0.35, 0), [1.3, 1.1, 1.6], RaceCityTile.street(.concrete))
            }
            mesh.slab(frame.moved(0, height - 0.3, 0), [reach * 2 + 0.7, 0.6, 0.9], iron, [0.5, 0])
            for (index, tone) in tones.enumerated() {
                let inset = 0.42 + Float(index) * 0.26, color = RaceCityTile.swatch(tone)
                for z: Float in [-0.50, 0.50] {
                    for x in [-reach + inset, reach - inset] { mesh.slab(frame.moved(x, (height - 0.6 - inset) / 2 + 0.7, z), [0.09, height - 0.6 - inset - 0.7, 0.09], color, [0, 2.4]) }
                    mesh.slab(frame.moved(0, height - 0.62 - inset, z), [(reach - inset) * 2 + 0.09, 0.09, 0.09], color, [0, 2.4])
                }
            }
        }
        for x: Float in [-7, 0, 7] { bright(light, at: frame.point(x, height * 0.7, 0), radius: 13, strength: 0.7) }
        stage.featureCount += 1
    }

    func archway(at along: Double) {
        let frame = lane.frame(at: along).local().turned(.pi), here = spot(frame), red = RaceCityTile.street(.lacquer), green = RaceCityTile.street(.glazed), gold = RaceCityTile.swatch(.brass), stone = RaceCityTile.street(.granite)
        for x: Float in [-14.0, -10.7, 10.7, 14.0] { take(frame.moved(x, 0, 0), width: 1.4, depth: 1.9) }
        func roof(_ mesh: inout RaceKitMesh, x: Float, y: Float, wide: Float, deep: Float, rise: Float) {
            let steps = 10
            for step in 0..<steps {
                let p = Float(step) / Float(steps) * 2 - 1, q = Float(step + 1) / Float(steps) * 2 - 1
                func edge(_ t: Float, _ z: Float) -> SIMD3<Float> { frame.point(x + t * wide / 2, y + pow(abs(t), 3.2) * rise * 0.75, z) }
                func ridge(_ t: Float) -> SIMD3<Float> { frame.point(x + t * wide * 0.43, y + rise + pow(abs(t), 3) * rise * 0.30, 0) }
                let tile = RaceTile(low: green.low, high: [green.high.x, green.high.y])
                mesh.pane(edge(p, deep / 2), edge(q, deep / 2), ridge(q), ridge(p), tile, [0.6, 0.03])
                mesh.pane(edge(q, -deep / 2), edge(p, -deep / 2), ridge(p), ridge(q), tile, [0.6, 0.03])
                mesh.pane(edge(q, deep / 2), edge(p, deep / 2), edge(p, -deep / 2), edge(q, -deep / 2), red, [0, 0.35])
                mesh.pole(ridge(p), ridge(q), 0.16, green, [0.5, 0.02], sides: 6)
                for z in [-deep / 2, deep / 2] { mesh.pole(edge(p, z), edge(q, z), 0.07, gold, [0.6, 0.6], sides: 5) }
            }
        }
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            for x: Float in [-14.0, -10.7, 10.7, 14.0] {
                mesh.slab(frame.moved(x, 0.55, 0), [1.4, 1.5, 1.9], stone)
                let tall: Float = abs(x) > 12 ? 6.6 : 8.9
                mesh.pole(frame.point(x, 1.2, 0), frame.point(x, tall, 0), 0.42, red, [0.5, 0.10], sides: 14)
            }
            mesh.slab(frame.moved(0, 7.35, 0), [21.6, 1.15, 0.62], red, [0.3, 0.32])
            mesh.slab(frame.moved(0, 8.75, 0), [21.8, 0.75, 0.70], red, [0.3, 0.32])
            for x: Float in [-12.4, 12.4] { mesh.slab(frame.moved(x, 5.9, 0), [3.4, 1.0, 0.55], red, [0.3, 0.32]) }
            roof(&mesh, x: 0, y: 9.15, wide: 25, deep: 3.6, rise: 1.7)
            for x: Float in [-13.0, 13.0] { roof(&mesh, x: x, y: 6.5, wide: 6.4, deep: 2.9, rise: 1.2) }
            for x: Float in [-8.5, -5.5, 5.5, 8.5] { lantern(&mesh, at: frame.point(x, 5.35, 0), size: 1.15) }
            for z: Float in [-0.42, 0.42] { mesh.slab(frame.moved(0, 6.70, z), [21.0, 0.09, 0.09], RaceCityTile.swatch(.amberLight), [0, 4]) }
        }
        for turn: Float in [0, .pi] {
            stage.draw(RaceCityFinish.neon, at: here, reach: .skyline) { mesh in
                let face = frame.turned(turn)
                mesh.sheet(face.moved(0, 7.9, 0.46), 7.2, 1.8, RaceCityTile.fascia(14), [0.1, 1.3])
            }
        }
        for x: Float in [-9, 0, 9] { bright([1.0, 0.30, 0.10], at: frame.point(x, 7, 0), radius: 13, strength: 0.75) }
        stage.featureCount += 1
        stage.landmarks.insert("city.old-gate")
    }

    func railway(at along: Double) {
        let cross = lane.frame(at: along), out = SIMD3<Float>(Float(cross.right.x), 0, Float(cross.right.y)), far: Float = 330
        let deck = RaceFrame(origin: cross.point(0, 9.0), right: simd_cross([0, 1, 0], out), forward: out)
        let concrete = RaceCityTile.street(.concrete), iron = RaceCityTile.swatch(.graphite)
        let segment: Float = 12, count = Int(far * 2 / segment)
        for index in 0..<count {
            let z = -far + (Float(index) + 0.5) * segment, piece = deck.moved(0, 0, z)
            stage.draw(RaceCityFinish.block, along: 0, reach: .always) { mesh in
                mesh.slab(piece.moved(0, 0.4, 0), [8.6, 0.8, segment], concrete, base: true, spread: 6)
                mesh.slab(piece.moved(0, -0.35, 0), [5.0, 0.8, segment], concrete, base: true, spread: 6)
                for x: Float in [-4.2, 4.2] {
                    mesh.slab(piece.moved(x, 1.35, 0), [0.24, 1.2, segment], concrete, spread: 6)
                    mesh.slab(piece.moved(x * 1.035, 0.86, 0), [0.05, 0.10, segment], RaceCityTile.swatch(.blueLight), [0, 2.6])
                }
                for x: Float in [-2.7, -1.3, 1.3, 2.7] { mesh.slab(piece.moved(x, 0.88, 0), [0.09, 0.16, segment], RaceCityTile.swatch(.silver)) }
            }
            guard index.isMultiple(of: 2) else { continue }
            let foot = deck.moved(0, 0, z), ground = lane.locate(spot(foot))
            guard ground.distance > 11.4 else { continue }
            stage.draw(RaceCityFinish.block, along: 0, reach: .always) { mesh in
                let level = foot.origin.y - Float(cross.height) + 1
                mesh.pole(foot.point(0, -level - 9, 0), foot.point(0, -1.7, 0), 0.95, concrete, sides: 14)
                mesh.slab(foot.moved(0, -1.15, 0), [6.4, 0.9, 1.8], concrete)
                mesh.pole(foot.point(3.9, 1.9, 0), foot.point(3.9, 5.6, 0), 0.08, iron)
                mesh.pole(foot.point(-3.9, 1.9, 0), foot.point(-3.9, 5.6, 0), 0.08, iron)
                mesh.pole(foot.point(-3.9, 5.5, 0), foot.point(3.9, 5.5, 0), 0.06, iron)
            }
        }
        stage.draw(RaceCityFinish.block, along: along, reach: .street) { mesh in
            for z: Float in [-11.6, 11.6] {
                mesh.slab(deck.moved(0, -5.0, z), [2.6, 10.4, 1.5], concrete)
                for y: Float in [-7.4, -6.6] { mesh.slab(deck.moved(0, y, z), [2.64, 0.5, 1.54], RaceCityTile.street(.hazard)) }
            }
            for z: Float in [-5.2, 0, 5.2] { mesh.slab(deck.moved(0, -0.80, z), [3.0, 0.08, 0.16], RaceCityTile.swatch(.coolLight), [0, 5]) }
        }
        stage.draw(RaceCityFinish.neon, along: along, reach: .skyline) { mesh in
            for turn: Float in [.pi / 2, -.pi / 2] {
                mesh.sheet(deck.turned(turn).moved(0, 1.25, 4.40), 6.4, 1.6, RaceCityTile.fascia(15), [0.1, 1.3])
            }
        }
        for x in [-5.0, 5] { stage.shade.glow(cross.plan(x), radius: 5, strength: 0.16) }
        for z: Float in [-14, 0, 14] { bright([0.55, 0.75, 1.0], at: deck.point(0, -1, z), radius: 14, strength: 0.7) }
        train(deck, lane: -2.0, far: far, name: "train.out", period: 23, begin: 0.30, back: false)
        train(deck, lane: 2.0, far: far, name: "train.home", period: 31, begin: 0.80, back: true)
        stage.landmarks.insert("city.railway")
        stage.featureCount += 2
    }

    private func train(_ deck: RaceFrame, lane x: Float, far: Float, name: String, period: Float, begin: Float, back: Bool) {
        let length: Float = 78, travel = far * 2 + length, way: Float = back ? -1 : 1
        let head = deck.moved(x, 0.98, -way * (far + length / 2)), finish = RaceCityFinish.plain(name)
        movers.append(RaceCityMover(name: name, path: deck.forward * way * travel, period: period, begin: begin))
        stage.draw(finish, along: 0, reach: .always) { mesh in
            let side = RaceCityTile.street(.train), front = RaceCityTile.street(.trainFront)
            for coach in 0..<4 {
                let middle = head.moved(0, 0, (Float(coach) - 1.5) * 19.4), units = 7, wide: Float = 18.9 / Float(units)
                for unit in 0..<units {
                    let z = (Float(unit) - Float(units - 1) / 2) * wide
                    for turn: Float in [.pi / 2, -.pi / 2] { mesh.sheet(RaceFrame(origin: middle.point(0, 1.75, z), right: middle.right, forward: middle.forward).turned(turn).moved(0, 0, 1.42), wide, 2.9, side, [0.4, 0.75]) }
                }
                mesh.slab(middle.moved(0, 3.3, 0), [2.5, 0.28, 18.7], RaceCityTile.swatch(.silver), [0.4, 0])
                mesh.slab(middle.moved(0, 0.25, 0), [2.5, 0.5, 17.5], RaceCityTile.swatch(.ink))
                for turn: Float in [0, .pi] { mesh.sheet(middle.turned(turn).moved(0, 1.75, 9.45), 2.84, 2.9, front, [0.4, 0.8]) }
            }
            for end in [head.point(0, 0, -length), head.point(0, 0, way * travel + length)] {
                let first = mesh.vertex(end, [0, 1, 0], .zero, .zero)
                mesh.triangle(first, first, first)
            }
        }
    }

    static let skylight = 1_498.0...1_510.0

    func expressway(from: Double, to: Double) {
        let concrete = RaceCityTile.street(.concrete), soffit = RaceCityTile.street(.soffit), iron = RaceCityTile.swatch(.graphite), low: Float = 7.2, half = 12.6
        let count = Int((to - from) / 4), step = (to - from) / Double(count)
        for index in 0..<count {
            let one = from + Double(index) * step, a = lane.frame(at: one), b = lane.frame(at: one + step), open = Self.skylight.contains(one + step / 2)
            let frame = RaceFrame(origin: (a.point(0) + b.point(0)) / 2, right: a.local().right, forward: a.local().forward), long = Float(step)
            stage.draw(RaceCityFinish.block, along: one + step / 2, reach: .street) { mesh in
                let panels = 9
                for panel in 0..<panels where !open || panel == 0 || panel == panels - 1 {
                    let l = -half + Double(panel) * half * 2 / Double(panels), r = l + half * 2 / Double(panels)
                    if simd_cross(a.point(r, low) - a.point(l, low), b.point(l, low) - a.point(l, low)).y > 0 { mesh.pane(a.point(r, low), a.point(l, low), b.point(l, low), b.point(r, low), soffit, [0, 0]) }
                    else { mesh.pane(a.point(l, low), a.point(r, low), b.point(r, low), b.point(l, low), soffit, [0, 0]) }
                }
                for side in [-1.0, 1] {
                    let base = a.point(side * half, low), next = b.point(side * half, low), up = SIMD3<Float>(0, 2.6, 0)
                    if side > 0 { mesh.pane(base, next, next + up, base + up, concrete, .zero); mesh.pane(next, base, base + up, next + up, concrete, .zero) }
                    else { mesh.pane(next, base, base + up, next + up, concrete, .zero); mesh.pane(base, next, next + up, base + up, concrete, .zero) }
                }
                for (x, r, tone) in [(Float(-9.2), Float(0.16), RaceCityTile.swatch(.rust)), (-8.75, 0.09, iron), (8.9, 0.13, RaceCityTile.swatch(.iron)), (8.5, 0.05, iron), (8.35, 0.05, iron)] {
                    mesh.pole(frame.point(x, low - 0.32, -long / 2), frame.point(x, low - 0.32, long / 2), r, tone, [0.3, 0], sides: 6)
                }
                guard index % 5 < 2, !open else { return }
                for x: Float in [-3.4, 3.4] {
                    mesh.slab(frame.moved(x, low - 0.12, 0), [0.62, 0.16, long * 0.9], iron, [0.3, 0])
                    mesh.slab(frame.moved(x, low - 0.21, 0), [0.30, 0.04, long * 0.78], RaceCityTile.swatch(.coolLight), [0, 5.5])
                }
            }
            if index % 5 == 0, !open {
                for lateral in [-4.0, 4.0] { stage.shade.glow(b.plan(lateral), radius: 5.0, strength: 0.34) }
                for lateral in [-9.5, 0, 9.5] { bright([0.70, 0.85, 1.0], at: b.point(lateral, 6), radius: 8, strength: 0.62) }
            }
            if open {
                for side in [-1.0, 1] { bright([1.0, 0.16, 0.45], at: a.point(side * 7, 7), radius: 8, strength: 0.35) }
                stage.draw(RaceCityFinish.block, along: one, reach: .street) { mesh in
                    for x: Float in [-9.7, 9.7] { mesh.slab(frame.moved(x, low + 0.03, 0), [0.10, 0.10, long], RaceCityTile.swatch(.pinkLight), [0, 3.4]) }
                }
            }
            guard index % 4 == 1 else { continue }
            let post = a.local(), kind = index / 4 % 4
            for x: Float in [-11.4, 11.4] { take(post.moved(x, 0, 0), width: 1.6, depth: 1.6) }
            stage.draw(RaceCityFinish.block, along: one, reach: .street) { mesh in
                for x: Float in [-11.4, 11.4] {
                    let skin = RaceCityTile.street([.subway, .pillarPaint, .concrete, .muralKoi][(kind + (x > 0 ? 1 : 0)) % 4])
                    mesh.slab(post.moved(x, low / 2 - 0.3, 0), [1.5, low + 0.6, 1.5], concrete)
                    mesh.slab(post.moved(x, 1.95, 0), [1.56, 3.1, 1.56], skin, [0.6, 0.02], spread: 1.56)
                    mesh.slab(post.moved(x, 0.62, 0), [1.60, 0.42, 1.60], RaceCityTile.street(.hazard), [0.3, 0.02])
                    if kind % 2 == 0 { mesh.sheet(post.moved(x, 4.4, -0.77).turned(.pi), 1.3, 1.3, RaceCityTile.street([.exit, .parkingSign][index / 8 % 2]), [0.2, 0.75]) }
                    else { for z: Float in [-0.78, 0.78] { mesh.slab(post.moved(x, 4.9, z), [1.2, 0.08, 0.05], RaceCityTile.swatch(kind == 1 ? .blueLight : .pinkLight), [0, 3.4]) } }
                }
                mesh.slab(post.moved(0, low - 0.35, 0), [24.4, 0.75, 1.3], soffit, spread: 8)
                for x: Float in [-6.4, 0.6, 5.8] { mesh.pole(post.point(x, low - 0.7, 0.4), post.point(x + 0.25, low - 1.5, 0.4), 0.03, iron, sides: 4) }
            }
            for x: Float in [-9.6, 9.6] { bright(kind == 1 ? [0.10, 0.45, 1.0] : [1.0, 0.10, 0.42], at: post.point(x, 4.5, 0), radius: 5, strength: 0.42) }
        }
        for (along, turn) in [(from, Float.pi), (to, 0)] {
            let mouth = lane.frame(at: along).local().turned(turn)
            stage.draw(RaceCityFinish.block, along: along, reach: .street) { mesh in
                mesh.slab(mouth.moved(0, low - 0.62, 0.45), [18.4, 0.34, 0.16], RaceCityTile.street(.hazard), [0.3, 0.12])
                for x: Float in [-8.6, -3, 3, 8.6] { mesh.pole(mouth.point(x, low - 0.45, 0.45), mouth.point(x, low + 0.4, 0.45), 0.03, iron, sides: 4) }
                mesh.sheet(mouth.moved(0, low + 1.3, 0.50), 2.3, 2.3, RaceCityTile.street(.heightSign), [0.2, 0.55])
            }
        }
        stage.landmarks.insert("city.expressway")
        stage.featureCount += 1
    }

    func footbridge(at along: Double, strip: Int) {
        let frame = lane.frame(at: along).local(), here = spot(frame), iron = RaceCityTile.swatch(.graphite), white = RaceCityTile.swatch(.white), low: Float = 6.4
        for x: Float in [-12.2, 12.2] { take(frame.moved(x, 0, 0), width: 0.7, depth: 3.1) }
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            mesh.slab(frame.moved(0, low, 0), [27, 0.4, 3.4], RaceCityTile.street(.concrete), spread: 7)
            mesh.slab(frame.moved(0, low + 3.1, 0), [27, 0.18, 3.8], white, [0.3, 0])
            mesh.slab(frame.moved(0, low + 2.96, 0), [26, 0.05, 0.3], RaceCityTile.swatch(.coolLight), [0, 5])
            for z: Float in [-1.65, 1.65] {
                mesh.slab(frame.moved(0, low + 1.5, z), [27, 2.6, 0.05], RaceCityTile.swatch(.ink), [1.8, 0])
                for index in 0...9 { mesh.slab(frame.moved(-13.5 + Float(index) * 3, low + 1.6, z), [0.14, 3.0, 0.14], iron) }
            }
            for x: Float in [-12.2, 12.2] {
                for z: Float in [-1.2, 1.2] { mesh.slab(frame.moved(x, low / 2 - 0.3, z), [0.55, low + 0.6, 0.55], RaceCityTile.street(.concrete)) }
                mesh.slab(frame.moved(x, 1.2, 0), [0.7, 0.5, 3.1], RaceCityTile.street(.hazard))
            }
        }
        for turn: Float in [0, .pi] { screen(frame.turned(turn).moved(0, low + 0.2, 1.95), width: 18, height: 1.5, strip: strip, speed: 0.05, light: [1.0, 0.85, 0.7], repeats: 1.5) }
        stage.featureCount += 1
    }
}
