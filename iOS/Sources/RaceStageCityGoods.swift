import RealityKit
import UIKit
import simd

extension RaceCityBuilder {
    func display(_ goods: Goods, _ middle: RaceFrame, half: Float) {
        let here = spot(middle), side: Float = dice.roll() < 0.5 ? -1 : 1, near = RaceReach.close
        func put(_ body: (inout RaceKitMesh) -> Void) { stage.draw(RaceCityFinish.block, at: here, reach: near, body) }
        switch goods {
        case .none: break
        case .board:
            sandwich(middle.moved(side * half * 0.62, 0.10, 1.75))
            pot(middle.moved(-side * (half - 0.35), 0.10, 0.55), size: 0.8)
        case .sale:
            put { mesh in
                let bin = middle.moved(side * half * 0.5, 0.10, 0.95)
                mesh.slab(bin.moved(0, 0.38, 0), [1.7, 0.76, 0.8], RaceCityTile.street(.cartons))
                mesh.sheet(bin.moved(0, 0.80, 0.02).tipped(-1.25), 1.6, 0.76, RaceCityTile.street(.magazines), [0, 0.12])
                mesh.sheet(bin.moved(0, 1.25, -0.35), 1.6, 0.8, RaceCityTile.street(.sale), [0, 0.45])
            }
            bin(middle.moved(-side * (half - 0.3), 0.10, 0.6))
        case .tables:
            for x in half > 3 ? [Float(-0.55), 0.35] : [side * 0.45] {
                let table = middle.moved(x * half, 0.10, 1.35), seats = dice.roll() < 0.7
                put { mesh in
                    mesh.slab(table.moved(0, 0.70, 0), [0.95, 0.05, 0.65], RaceCityTile.street(.planks), [0.3, 0])
                    mesh.pole(table.origin, table.point(0, 0.68, 0), 0.04, RaceCityTile.swatch(.iron), sides: 5)
                    for s: Float in [-0.15, 0.2] { mesh.pole(table.point(s, 0.73, 0.05), table.point(s, 0.81, 0.05), 0.09, RaceCityTile.swatch(.cream), [0.4, 0.05], sides: 8, tip: 0.12) }
                }
                guard seats else { continue }
                sitter(table.moved(-0.72, 0, 0.0), pose: 6)
                sitter(table.moved(0.72, 0, 0.0), pose: 7)
            }
        case .plants:
            for x in [-half + 0.45, half - 0.45] { pot(middle.moved(x, 0.10, 0.62), size: dice.float(0.95, 1.25)) }
        case .bikes:
            for step in 0..<(half > 3 ? 4 : 2) { scooter(middle.moved(-half * 0.5 + Float(step) * 0.85, 0.10, 1.35).turned(0.35)) }
        case .tyres:
            for (x, count) in [(side * (half - 0.45), 5), (side * (half - 1.2), 3)] { tyres(middle.moved(x, 0.10, 0.75), count: count) }
            put { mesh in mesh.sheet(middle.moved(-side * (half - 0.65), 1.35, 0.06), 0.9, 0.9, RaceCityTile.street(.sale), [0, 0.35]) }
        case .drums:
            put { mesh in
                for step in 0..<3 {
                    let foot = middle.point(side * (half - 0.4 - Float(step) * 0.62), 0.10, 0.70)
                    mesh.pole(foot, foot + [0, 0.88, 0], 0.28, RaceCityTile.swatch([.red, .navy, .ochre][step]), [0.4, 0], sides: 12)
                }
            }
            tyres(middle.moved(-side * (half - 0.45), 0.10, 0.75), count: 4)
        case .cartons:
            put { mesh in
                for (x, y, s) in [(Float(0), Float(0), Float(0.62)), (0.66, 0, 0.55), (0.25, 0.62, 0.50)] {
                    mesh.slab(middle.moved(side * (half - 0.5 - x), 0.10 + y + s / 2, 0.68).turned(dice.float(-0.2, 0.2)), [s, s, s], RaceCityTile.street(.cartons), .zero)
                }
                for level in 0..<2 { mesh.slab(middle.moved(-side * (half - 0.5), 0.27 + Float(level) * 0.33, 0.70), [0.62, 0.32, 0.46], RaceCityTile.street(.bottleCrate), [0.3, 0.02]) }
            }
        case .rail:
            put { mesh in
                let rail = middle.moved(side * half * 0.5, 0.10, 1.05)
                mesh.sheet(rail.moved(0, 0.95, 0.03), 1.7, 1.2, RaceCityTile.street(.clothes), [0, 0.10])
                mesh.sheet(rail.moved(0, 0.95, -0.03).turned(.pi), 1.7, 1.2, RaceCityTile.street(.clothes), [0, 0.04])
                for x: Float in [-0.88, 0.88] { mesh.pole(rail.point(x, 0, 0), rail.point(x, 1.56, 0), 0.025, RaceCityTile.swatch(.silver), sides: 5) }
            }
            sandwich(middle.moved(-side * half * 0.6, 0.10, 1.75))
        case .blooms, .fruit:
            let tile = RaceCityTile.street(goods == .blooms ? .blooms : .fruit)
            put { mesh in
                for level in 0..<3 {
                    let step = middle.moved(0, 0.10, 1.55 - Float(level) * 0.42), tall = 0.28 + Float(level) * 0.30
                    mesh.slab(step.moved(0, tall / 2, 0), [half * 1.7, tall, 0.40], RaceCityTile.street(.planks))
                    mesh.sheet(step.moved(0, tall + 0.10, 0.02).tipped(-1.0), half * 1.68, 0.46, tile, [0, 0.30])
                }
            }
            bright([1.0, 0.78, 0.50], at: middle.point(0, 1.6, 1.8), radius: 4.5, strength: 0.5)
        }
    }

    func sandwich(_ frame: RaceFrame) {
        stage.draw(RaceCityFinish.block, at: spot(frame), reach: .close) { mesh in
            for turn: Float in [0, .pi] {
                let face = frame.turned(turn + 0.3)
                mesh.sheet(face.moved(0, 0.46, 0.14).tipped(-0.22), 0.66, 0.92, RaceCityTile.street(.chalkboard), [0.1, 0.22])
            }
        }
    }

    func bin(_ frame: RaceFrame) {
        stage.draw(RaceCityFinish.block, at: spot(frame), reach: .close) { mesh in
            for (x, tone) in [(Float(-0.33), RaceCityTile.Swatch.bottle), (0.33, .navy)] {
                mesh.slab(frame.moved(x, 0.48, 0), [0.60, 0.96, 0.62], RaceCityTile.swatch(tone), [0.4, 0])
                mesh.slab(frame.moved(x, 1.0, 0.02), [0.64, 0.08, 0.68], RaceCityTile.swatch(.ink), [0.4, 0])
            }
        }
    }

    func pot(_ frame: RaceFrame, size: Float) {
        let here = spot(frame), crown = frame.point(0, 0.42 * size, 0)
        stage.draw(RaceCityFinish.block, at: here, reach: .close) { $0.pole(frame.origin, crown, 0.17 * size, RaceCityTile.swatch([.graphite, .rust, .sand][dice.pick(3)]), [0.3, 0], sides: 10, tip: 0.25 * size) }
        stage.draw(RaceCityFinish.canopy, at: here, reach: .close) { mesh in
            for index in 0..<7 {
                let angle = Float(index) * 0.9 + dice.float(0, 0.4), out = SIMD3<Float>(cos(angle), 0, sin(angle)), right = SIMD3<Float>(-sin(angle), 0, cos(angle)) * 0.36 * size
                let base = crown + out * 0.05 * size - [0, 0.08 * size, 0], tip = base + out * 0.34 * size + [0, dice.float(0.62, 0.95) * size, 0]
                mesh.pane(base - right, base + right, tip + right, tip - right, RacePlant.clump.tile, [0.5, dice.float(0.55, 0.95)])
            }
        }
    }

    func tyres(_ frame: RaceFrame, count: Int) {
        stage.draw(RaceCityFinish.block, at: spot(frame), reach: .close) { mesh in
            for index in 0..<count {
                let level = frame.moved(dice.float(-0.03, 0.03), Float(index) * 0.205, dice.float(-0.03, 0.03)), first = mesh.positions.count
                mesh.lathe(level, profile: [[0.20, 0.02], [0.30, 0], [0.345, 0.05], [0.345, 0.15], [0.30, 0.20], [0.20, 0.18], [0.18, 0.10]], sides: 14)
                mesh.recast(from: first, RaceCityTile.swatch(.ink), [0.5, 0])
            }
        }
    }

    func scooter(_ frame: RaceFrame) {
        let paint = RaceCityTile.swatch([RaceCityTile.Swatch.red, .cream, .bottle, .navy, .ochre, .silver, .black][dice.pick(7)]), ink = RaceCityTile.swatch(.ink), iron = RaceCityTile.swatch(.silver), here = spot(frame)
        take(frame, width: 0.7, depth: 1.9)
        stage.draw(RaceCityFinish.block, at: here, reach: .close) { mesh in
            for z: Float in [-0.58, 0.62] {
                let hub = RaceFrame(origin: frame.point(-0.05, 0.24, z), right: frame.forward, up: frame.right, forward: frame.up), first = mesh.positions.count
                mesh.lathe(hub, profile: [[0.12, 0.0], [0.23, 0.0], [0.24, 0.05], [0.23, 0.10], [0.12, 0.10]], sides: 14)
                mesh.recast(from: first, ink, [0.4, 0])
                mesh.pole(frame.point(-0.07, 0.24, z), frame.point(0.07, 0.24, z), 0.11, iron, [0.6, 0], sides: 10)
            }
            mesh.slab(frame.moved(0, 0.32, 0.06), [0.28, 0.08, 0.60], ink, [0.4, 0])
            mesh.slab(frame.moved(0, 0.52, -0.46).tipped(0.10), [0.30, 0.42, 0.66], paint, [1.2, 0])
            mesh.slab(frame.moved(0, 0.79, -0.42), [0.27, 0.11, 0.72], ink, [0.7, 0])
            mesh.slab(frame.moved(0, 0.62, 0.40).tipped(0.30), [0.36, 0.72, 0.09], paint, [1.2, 0])
            mesh.slab(frame.moved(0, 0.42, 0.62), [0.17, 0.10, 0.44], paint, [1.2, 0])
            mesh.pole(frame.point(0, 0.24, 0.62), frame.point(0, 1.06, 0.36), 0.032, iron, sides: 6)
            mesh.pole(frame.point(-0.33, 1.08, 0.34), frame.point(0.33, 1.08, 0.34), 0.022, ink, sides: 5)
            mesh.slab(frame.moved(0, 0.98, 0.44), [0.22, 0.17, 0.14], paint, [1.0, 0])
            mesh.slab(frame.moved(0, 0.98, 0.515), [0.13, 0.10, 0.02], RaceCityTile.swatch(.coolLight), [0.4, 0.10])
            mesh.slab(frame.moved(0, 0.66, -0.80), [0.18, 0.06, 0.03], RaceCityTile.swatch(.redLight), [0.4, 0.22])
            for x: Float in [-0.30, 0.30] {
                mesh.pole(frame.point(x, 1.08, 0.36), frame.point(x * 1.15, 1.30, 0.34), 0.010, ink, sides: 4)
                mesh.slab(frame.moved(x * 1.15, 1.32, 0.33), [0.11, 0.08, 0.02], ink, [0.9, 0])
            }
            if dice.roll() < 0.4 { mesh.slab(frame.moved(0, 1.02, -0.74), [0.36, 0.34, 0.36], RaceCityTile.swatch([.ochre, .graphite][dice.pick(2)]), [0.4, 0]) }
        }
        stage.shade.contact(here, radius: 0.8, strength: 0.4)
    }

    func sitter(_ frame: RaceFrame, pose: Int) {
        person(at: frame.origin, facing: frame.forward, pose: pose)
    }

    func person(at point: SIMD3<Float>, facing: SIMD3<Float>, pose: Int, scale: Float = 1, own: Float = 0.10) {
        let forward = simd_normalize(SIMD3(facing.x, 0, facing.z)), frame = RaceFrame(origin: point, right: simd_cross([0, 1, 0], forward), forward: forward)
        let tall = 2.30 * scale, wide = 1.15 * scale, tile = RaceCityTile.figure(pose)
        stage.draw(RaceCityFinish.people, at: spot(frame), reach: .close) { $0.sheet(frame.moved(0, tall / 2 - 0.02, 0), wide, tall, tile, [own, 0]) }
    }

    func folk(at along: Double, side: Double, offset: Double, pose: Int? = nil) {
        let frame = lane.frame(at: along), place = frame.point(side * offset, 0.10), here = SIMD2(Double(place.x), Double(place.z))
        guard lane.locate(here).distance > 10.2, !plots.contains(where: { $0.covers(here, margin: 0.25) }) else { return }
        let back = SIMD3<Float>(Float(-frame.forward.x), 0, Float(-frame.forward.y)), road = SIMD3<Float>(Float(-frame.right.x), 0, Float(-frame.right.y)) * Float(side)
        let facing = back + road * dice.float(0.25, 0.75), pose = pose ?? [0, 1, 2, 3, 4, 5, 9, 10, 12, 13, 14, 15, 0, 1, 5][dice.pick(15)], scale = dice.float(0.96, 1.05)
        crowd.append((here, { self.person(at: place, facing: facing, pose: pose, scale: scale) }))
    }

    func strollers(from: Double, to: Double, side: Double, every gap: ClosedRange<Double>, offsets: ClosedRange<Double> = 10.6...13.6, skip: [ClosedRange<Double>] = []) {
        var along = from + dice.roll(0, gap.lowerBound)
        while along < to {
            if !skip.contains(where: { $0.contains(along) }) { folk(at: along, side: side, offset: dice.roll(offsets.lowerBound, offsets.upperBound)) }
            along += dice.roll(gap.lowerBound, gap.upperBound)
        }
    }
}
