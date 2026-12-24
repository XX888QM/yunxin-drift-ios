import RealityKit
import UIKit
import simd

enum RaceCityRiver {
    static let near = 58.0
    static let far = 152.0
    static let east = -148.0
    static let west = -468.0
    static let level: Float = -1.9

    @Sendable static func bed(_ spot: SIMD2<Double>, _ hit: RaceLane.Hit, _ height: Double) -> Double {
        let inside = min(min(east - spot.x, spot.x - west), min(spot.y - near, far - spot.y))
        guard inside > 0, hit.distance > 16 else { return height }
        return height - 4.2 * min(1, inside / 5)
    }

    static func covers(_ spot: SIMD2<Double>, margin: Double) -> Bool {
        spot.x < east + margin && spot.x > west - margin && spot.y > near - margin && spot.y < far + margin
    }
}

extension RaceCityBuilder {
    func riverside() {
        let near = Float(RaceCityRiver.near), far = Float(RaceCityRiver.far), east = Float(RaceCityRiver.east), west = Float(RaceCityRiver.west), level = RaceCityRiver.level
        let stone = RaceCityTile.street(.granite), iron = RaceCityTile.swatch(.graphite), here = 0.0
        stage.draw(RaceCityFinish.water, along: here, reach: .always) { mesh in
            mesh.floor([west, level, near - 1], [east + 1, level, near - 1], [east + 1, level, far + 1], [west, level, far + 1], .unit)
        }
        stage.draw(RaceCityFinish.block, along: here, reach: .always) { mesh in
            let length = east - west, count = Int(length / 8)
            for index in 0..<count {
                let x = west + (Float(index) + 0.5) * 8
                mesh.slab(RaceFrame(origin: [x, -1.2, near + 0.2]), [8, 2.9, 0.8], stone, spread: 4)
                mesh.slab(RaceFrame(origin: [x, -1.2, far - 0.2]), [8, 2.9, 0.8], stone, spread: 4)
                mesh.slab(RaceFrame(origin: [x, 0.05, far - 0.65]), [8, 0.10, 0.10], RaceCityTile.swatch(.warmLight), [0, 3.2])
                mesh.slab(RaceFrame(origin: [x, 3.4, far + 2]), [0.42, 0.42, 0.42], RaceCityTile.swatch(.warmLight), [0, 7])
                mesh.pole([x, 0, far + 2], [x, 3.2, far + 2], 0.06, iron, sides: 4)
            }
            for index in 0..<11 { mesh.slab(RaceFrame(origin: [east + 0.2, -1.2, near + (Float(index) + 0.5) * 8.6]), [0.8, 2.9, 8.6], stone, spread: 4) }
        }
        promenade()
        farBank()
        bridge(x: -338)
        traffic()
        stage.landmarks.insert("city.riverside")
    }

    private func promenade() {
        let near = Float(RaceCityRiver.near), iron = RaceCityTile.swatch(.graphite), rise: Float = 0.10
        for index in 0..<19 {
            let x0 = -146 - Float(index) * 5, along = lane.locate(SIMD2(Double(x0) - 2.5, 52)).along
            guard x0 > -238 else { continue }
            stage.draw(RaceCityFinish.block, along: along, reach: .street) { mesh in
                for row in 0..<2 {
                    let z0 = 49.0 + Float(row) * 4.6
                    for half in 0..<2 {
                        let a = x0 - Float(half) * 2.5
                        mesh.floor([a, rise, z0], [a - 2.5, rise, z0], [a - 2.5, rise, z0 + 4.6], [a, rise, z0 + 4.6], RaceCityTile.street(.paver))
                    }
                }
                mesh.slab(RaceFrame(origin: [x0 - 2.5, 1.18, near]), [5, 0.07, 0.10], RaceCityTile.swatch(.silver), [0.6, 0])
                mesh.slab(RaceFrame(origin: [x0 - 2.5, 0.30, near]), [5, 0.05, 0.05], iron)
                for post in 0..<20 { mesh.slab(RaceFrame(origin: [x0 - Float(post) * 0.25, 0.70, near]), [0.03, 0.9, 0.03], iron, base: false) }
                mesh.slab(RaceFrame(origin: [x0 - 2.5, 0.16, near - 0.25]), [5, 0.05, 0.05], RaceCityTile.swatch(.blueLight), [0, 3])
            }
            if index % 3 == 1 {
                let spot = SIMD3<Float>(x0 - 2.5, rise, 54.6)
                stage.draw(RaceCityFinish.block, along: along, reach: .street) { mesh in
                    mesh.pole(spot, spot + [0, 4.2, 0], 0.07, iron)
                    mesh.slab(RaceFrame(origin: spot + [0, 4.35, 0]), [0.44, 0.44, 0.44], RaceCityTile.swatch(.warmLight), [0, 6])
                }
                bright([1.0, 0.68, 0.38], at: spot + [0, 4.3, 0], radius: 8, strength: 0.9)
            }
            bright([0.12, 0.40, 1.0], at: [x0 - 2.5, 0.8, near - 1], radius: 5, strength: 0.35)
        }
        for index in 0..<7 {
            let along = 1_108 + Double(index) * 11
            tree(at: along, side: 1, offset: 17.5, height: 6.8, seed: 400 + index)
        }
        for (index, along) in [1_060.0, 1_072, 1_084].enumerated() { tree(at: along, side: 1, offset: 15.5 + Double(index % 2) * 3, height: 7.2, seed: 420 + index) }
        metro(at: 1_094)
    }

    private func metro(at along: Double) {
        let frame = facing(along, 1, 21), here = spot(frame), iron = RaceCityTile.swatch(.graphite), stone = RaceCityTile.street(.granite)
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            for x: Float in [-2.3, 2.3] { mesh.slab(frame.moved(x, 0.65, -2.5), [0.35, 1.3, 6.4], stone) }
            mesh.slab(frame.moved(0, 0.65, -5.6), [4.9, 1.3, 0.35], stone)
            mesh.slab(frame.moved(0, 3.4, -1.8), [5.6, 0.18, 7.4], RaceCityTile.swatch(.ink), [1.4, 0])
            mesh.slab(frame.moved(0, 3.28, -1.8), [4.6, 0.05, 0.35], RaceCityTile.swatch(.coolLight), [0, 6])
            for x: Float in [-2.4, 2.4] { for z: Float in [-5, 1.2] { mesh.pole(frame.point(x, 0, z), frame.point(x, 3.35, z), 0.09, iron) } }
            mesh.sheet(frame.moved(0, 0.12, -2.4).tipped(-.pi / 2), 4.2, 5.8, RaceCityTile.swatch(.coolLight), [0, 0.6])
            mesh.pole(frame.point(3.6, 0, 1.6), frame.point(3.6, 4.6, 1.6), 0.10, iron)
        }
        stage.draw(RaceCityFinish.neon, at: here, reach: .skyline) { mesh in
            mesh.sheet(frame.moved(0, 3.95, 1.95), 4.4, 1.1, RaceCityTile.fascia(15), [0.1, 1.3])
            for turn: Float in [0, .pi / 2, .pi, -.pi / 2] { mesh.sheet(frame.moved(3.6, 5.2, 1.6).turned(turn).moved(0, 0, 0.62), 1.24, 1.24, RaceTile(low: [0.77, 0.51], high: [0.83, 0.55]), [0.1, 1.2]) }
        }
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            for turn: Float in [0, .pi] { mesh.sheet(frame.moved(-3.4, 1.5, 1.4).turned(turn).moved(0, 0, 0.06), 1.5, 1.5, RaceCityTile.street(.metro), [0.2, 0.7]) }
        }
        bright([0.5, 0.75, 1.0], at: frame.point(0, 3, 2), radius: 9, strength: 0.9)
    }

    private func farBank() {
        var x = Float(RaceCityRiver.east) + 2, index = 0
        while x > Float(RaceCityRiver.west) + 6 {
            let bays = 5 + dice.pick(4), wide = Float(bays) * Self.bay, frame = RaceFrame(origin: [x - wide / 2, 0, Float(RaceCityRiver.far) + 9], yaw: .pi)
            x -= wide + (dice.roll() < 0.3 ? dice.float(5, 9) : 0.4)
            index += 1
            guard fits(RaceCityPlot(frame, width: wide, depth: 12.8), clearance: 20) else { continue }
            var shape = Shape(bays: bays, floors: 7 + dice.pick(12), deep: 4, style: [4, 3, 5, 0, 4, 6][index % 6], hue: dice.pick(16), shops: [0, 9, 5, 1, 6, 11])
            shape.led = [.coolLight, .violetLight, .amberLight, .blueLight, .pinkLight][index % 5]
            shape.busy = false
            shape.blades = index.isMultiple(of: 2) ? [index * 5 % 48, (index * 11 + 4) % 48] : []
            building(frame, shape)
if index % 3 == 1 { poster([RaceCityAdvert.phone, .noodles, .soda, .radio][index / 3 % 4], frame.moved(0, Float(shape.floors) * 3.2 + 9.5, -1), height: 9, power: 1.2, legs: 1.8, glows: false) }
        }
    }

    private func traffic() {
        let z = Float(RaceCityRiver.far) + 5, gap: Float = 19, count = 14, east = Float(RaceCityRiver.east) - gap * 2 - 4
        for (index, way) in [Float(1), -1].enumerated() {
            let name = "traffic.\(index)", path = SIMD3<Float>(way * gap * 2, 0, 0), first = way > 0 ? east : east - gap * Float(count - 1)
            movers.append(RaceCityMover(name: name, path: path, period: 3.1 + Float(index) * 0.6))
            stage.draw(RaceCityFinish.plain(name), along: 0, reach: .always) { mesh in
                for car in 0..<count {
                    let frame = RaceFrame(origin: SIMD3(first - way * gap * Float(car), 0.7, z - way * 1.7), yaw: way * .pi / 2)
                    mesh.slab(frame, [1.8, 0.8, 4.3], RaceCityTile.swatch(car.isMultiple(of: 2) ? .navy : .silver), [0.6, 0])
                    mesh.slab(frame.moved(0, 0.6, -0.2), [1.5, 0.55, 2.2], RaceCityTile.swatch(.ink), [0.8, 0])
                    for side: Float in [-0.62, 0.62] {
                        mesh.slab(frame.moved(side, 0.05, 2.17), [0.34, 0.20, 0.06], RaceCityTile.swatch(.coolLight), [0, 7])
                        mesh.slab(frame.moved(side, 0.08, -2.17), [0.42, 0.14, 0.06], RaceCityTile.swatch(.redLight), [0, 5])
                    }
                }
            }
        }
    }

    private func bridge(x: Float) {
        let near = Float(RaceCityRiver.near) - 10, far = Float(RaceCityRiver.far) + 10, deck: Float = 5.2, span = far - near, along = 0.0
        let concrete = RaceCityTile.street(.concrete), steps = 26
        func arch(_ t: Float, _ side: Float) -> SIMD3<Float> { [x + side * (7 - 3 * sin(t * .pi)), deck - 3 + sin(t * .pi) * 34, near + span * t] }
        stage.draw(RaceCityFinish.block, along: along, reach: .always) { mesh in
            for index in 0..<12 { mesh.slab(RaceFrame(origin: [x, deck, near + (Float(index) + 0.5) * span / 12]), [15, 1.1, span / 12], concrete, spread: 6) }
            for side: Float in [-1, 1] {
                for step in 0..<steps {
                    let p = Float(step) / Float(steps), q = Float(step + 1) / Float(steps)
                    mesh.pole(arch(p, side), arch(q, side), 0.75, RaceCityTile.swatch(.white), [0.4, 0.03], sides: 7)
                    mesh.pole(arch(p, side) + [side * 0.8, 0, 0], arch(q, side) + [side * 0.8, 0, 0], 0.16, RaceCityTile.swatch(p < 0.5 ? .blueLight : .violetLight), [0, 5], sides: 4)
                    if step > 1, step < steps - 1 { mesh.pole(arch(p, side), [x + side * 7, deck + 0.5, arch(p, side).z], 0.05, RaceCityTile.swatch(.coolLight), [0, 0.9], sides: 3) }
                }
                mesh.slab(RaceFrame(origin: [x + side * 7.6, deck, (near + far) / 2]), [0.14, 0.22, span], RaceCityTile.swatch(.amberLight), [0, 4])
            }
            for t: Float in [0.3, 0.5, 0.7] { mesh.pole(arch(t, -1), arch(t, 1), 0.3, RaceCityTile.swatch(.white), [0.4, 0.03]) }
        }
    }
}
