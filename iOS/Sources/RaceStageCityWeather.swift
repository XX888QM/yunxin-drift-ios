import RealityKit
import UIKit
import simd

extension RaceCityBuilder {
    func weather(_ length: Double) {
        wetRoad(length)
        shower(length)
        for along in [1_452.0, Self.skylight.lowerBound, Self.skylight.upperBound, 1_552.5] { drips(at: along, height: 7.0, half: 9.2, count: 46) }
        for along in [844.2, 847.8] { drips(at: along, height: 6.2, half: 9.0, count: 26) }
        for along in [313.6, 322.4] { drips(at: along, height: 7.8, half: 9.0, count: 30) }
        stage.landmarks.insert("city.rain")
    }

    private func wetRoad(_ length: Double) {
        let count = Int((length / 2).rounded()), step = length / Double(count), sides = [-8.6, 0, 8.6]
        func strength(_ along: Double) -> Float { along > 1_440 && along < 1_566 ? 0 : 1 }
        for index in 0..<count {
            let one = Double(index) * step, two = one + step, a = lane.frame(at: one), b = lane.frame(at: two)
            stage.draw(RaceCityFinish.sheen, along: one + step / 2, reach: .sidewalk) { mesh in
                let first = UInt32(mesh.positions.count)
                for (frame, along) in [(a, one), (b, two)] {
                    for lateral in sides { mesh.vertex(frame.point(lateral, 0.034), [Float(frame.right.x), 0, Float(frame.right.y)], [Float(lateral), Float(along)], [14.4, strength(along)]) }
                }
                for column in UInt32(0)..<2 {
                    mesh.triangle(first + column, first + column + 3, first + column + 4)
                    mesh.triangle(first + column, first + column + 4, first + column + 1)
                }
            }
        }
    }

    private func streak(_ mesh: inout RaceKitMesh, _ top: SIMD3<Float>, _ right: SIMD3<Float>, wide: Float, tall: Float, seed: Float, drop: Float) {
        let side = right * wide / 2, low = top - SIMD3<Float>(tall * 0.055, tall, tall * 0.03) * SIMD3(-1, 1, -1)
        mesh.pane(top - side, top + side, low + side, low - side, RaceTile(low: [0, 1], high: [1, 0]), [seed, drop])
    }

    private func shower(_ length: Double) {
        let high: Float = 9.5
        for index in 0..<Int(length * 13) {
            let along = (Double(index) + dice.roll()) / 13, lateral = dice.roll(-13, 13)
            guard !(along > 1_449 && along < 1_555 && !Self.skylight.contains(along)) else { continue }
            let frame = lane.frame(at: along), right = SIMD3<Float>(Float(frame.right.x), 0, Float(frame.right.y))
            stage.draw(RaceCityFinish.rain, along: along, reach: .shower) { mesh in
                streak(&mesh, frame.point(lateral, high), right, wide: dice.float(0.014, 0.026), tall: dice.float(0.45, 0.95), seed: dice.float(0, 1), drop: high)
            }
        }
    }

    private func drips(at along: Double, height: Float, half: Double, count: Int) {
        let frame = lane.frame(at: along), right = SIMD3<Float>(Float(frame.right.x), 0, Float(frame.right.y))
        stage.draw(RaceCityFinish.rain, along: along, reach: .shower) { mesh in
            for index in 0..<count {
                let lateral = (Double(index) + dice.roll()) / Double(count) * half * 2 - half
                for _ in 0..<2 { streak(&mesh, frame.point(lateral, height), right, wide: dice.float(0.022, 0.040), tall: dice.float(0.35, 0.8), seed: dice.float(0, 1), drop: height) }
            }
        }
    }

    func heavens() {
        let middle = (lane.low + lane.high) / 2, centre = SIMD3<Float>(Float(middle.x), 0, Float(middle.y))
        let flights: [(SIMD3<Float>, SIMD3<Float>, Float, Float)] = [
            ([-900, 205, 520], [1_800, 60, -180], 44, 0.35), ([760, 240, 700], [-1_500, 40, -1_300], 52, 0.62), ([-560, 180, -820], [260, 90, 1_700], 58, 0.12), ([900, 260, -420], [-1_900, 20, 500], 63, 0.80)]
        for (index, flight) in flights.enumerated() {
            let name = "aircraft.\(index)", start = centre + flight.0, way = simd_normalize(SIMD3(flight.1.x, 0, flight.1.z)), across = simd_cross([0, 1, 0], way)
            movers.append(RaceCityMover(name: name, path: flight.1, period: flight.2, begin: flight.3))
            stage.draw(RaceCityFinish.plain(name), along: 0, reach: .always) { mesh in
                let frame = RaceFrame(origin: start, right: across, forward: way)
                mesh.slab(frame, [2.4, 2.4, 22], RaceCityTile.swatch(.graphite), [0, 0.15])
                mesh.slab(frame, [22, 0.6, 3.4], RaceCityTile.swatch(.graphite), [0, 0.15])
                mesh.slab(frame.moved(-11, 0, 0), [1.4, 1.4, 1.4], RaceCityTile.swatch(.redLight), [0, 7])
                mesh.slab(frame.moved(11, 0, 0), [1.4, 1.4, 1.4], RaceCityTile.swatch(.greenLight), [0, 5])
                mesh.slab(frame.moved(0, -1.8, 0), [2.4, 2.4, 2.4], RaceCityTile.swatch(.redLight), [3.0 + Float(index) * 0.23, 12])
                mesh.slab(frame.moved(0, 0, -11), [2.2, 2.2, 2.2], RaceCityTile.swatch(.coolLight), [3.5 + Float(index) * 0.21, 12])
                for end in [start - [30, 30, 30], start + flight.1 + [30, 30, 30]] {
                    let first = mesh.vertex(end, [0, 1, 0], .zero, .zero)
                    mesh.triangle(first, first, first)
                }
            }
        }
        for (index, place) in [SIMD3<Float>(330, 40, 330), [-330, 30, 240], [330, 45, -330], [-20, 40, -330]].enumerated() {
            stage.draw(RaceCityFinish.beam, along: 0, reach: .always) { mesh in
                for turn in 0..<2 {
                    let angle = Float(turn) * .pi / 2, right = SIMD3<Float>(cos(angle), 0, sin(angle)), top = place + [0, 340, 0]
                    mesh.pane(place - right * 3, place + right * 3, top + right * 26, top - right * 26, .unit, [Float(index) * 0.27, 120])
                }
            }
        }
    }
}
