import RealityKit
import UIKit
import simd

extension RaceStage {
    enum CoastVehicle: String, CaseIterable { case hatch, mini, suv, wagon, scooter }

    private static var parkedParts = [String: [(role: String, mesh: RaceKitMesh)]]()

    private func parkedMesh(_ kind: CoastVehicle) -> [(role: String, mesh: RaceKitMesh)] {
        if let known = Self.parkedParts[kind.rawValue] { return known }
        guard let source = prop("coast_parked") else { return [] }
        var found = [String: RaceKitMesh]()
        func visit(_ node: Entity) {
            if node.components[ModelComponent.self] != nil {
                var owner: Entity? = node
                while let item = owner, item !== source {
                    let words = item.name.split(separator: "_")
                    if words.count >= 2, words[0] == kind.rawValue {
                        let matrix = node.transformMatrix(relativeTo: source)
                        for part in RaceKitMesh.parts(of: node) { found[String(words[1]), default: RaceKitMesh()].append(part.mesh, matrix) }
                        break
                    }
                    owner = item.parent
                }
            }
            node.children.forEach(visit)
        }
        visit(source)
        let parts = found.sorted { $0.key < $1.key }.map { (role: $0.key, mesh: $0.value) }
        Self.parkedParts[kind.rawValue] = parts
        return parts
    }

    func park(_ kind: CoastVehicle, at frame: RaceFrame, tone: RaceCoastTone, reach: RaceReach = .standard) {
        let spot = SIMD2(Double(frame.origin.x), Double(frame.origin.z)), parts = parkedMesh(kind)
        trim(at: spot, reach: reach) { mesh in
            for (role, part) in parts {
                let swatch: RaceCoastSwatch
                switch role {
                case "paint": swatch = .enamel
                case "glass": swatch = .glass
                case "alloy": swatch = .silver
                case "head": swatch = .bone
                case "tail": swatch = .tail
                case "tyre": swatch = .rubber
                default: swatch = .dark
                }
                mesh.coat(swatch, tone: tone, gloss: role == "paint") { $0.append(part, frame.matrix) }
            }
        }
        let small = kind == .scooter
        shade.prism(spot, size: small ? SIMD2(0.5, 1.7) : SIMD2(1.9, 4.2), yaw: atan2(frame.forward.x, frame.forward.z), height: small ? 0.9 : 1.25, strength: 0.85)
        shade.contact(spot, radius: small ? 0.9 : 2.5, strength: 0.6)
        featureCount += 1
    }

    private func seated(_ frame: RaceFrame, lift: Float) -> RaceFrame {
        let wheels = [SIMD2<Float>(-0.8, 1.35), [0.8, 1.35], [-0.8, -1.35], [0.8, -1.35]].map { wheel in
            let spot = frame.point(wheel.x, 0, wheel.y)
            return onGround(SIMD2(Double(spot.x), Double(spot.z)), ground, height: lift)
        }
        let right = simd_normalize(wheels[1] + wheels[3] - wheels[0] - wheels[2]), ahead = wheels[0] + wheels[1] - wheels[2] - wheels[3], up = simd_normalize(simd_cross(ahead, right))
        return RaceFrame(origin: wheels.reduce(.zero, +) / 4, right: right, up: up, forward: simd_cross(right, up))
    }

    func parkingRow(from: Double, to: Double, side: Double, offset: Double, pitch: Double, seed: Int, lift: Float = 0.16, nose: Float = 0.9) {
        var dice = RaceDice(seed), along = from
        while along < to {
            let track = lane.frame(at: along)
            if dice.roll() < 0.78, lane.locate(track.plan(side * offset)).distance > 12 {
                let kind = CoastVehicle.allCases[dice.pick(4)]
                let base = track.local(side * offset, lift).turned(Float(side) * nose + (dice.roll() < 0.3 ? .pi : 0) + dice.float(-0.04, 0.04))
                park(kind, at: seated(base, lift: lift), tone: RaceCoastTone.cars[dice.pick(10)])
            }
            along += pitch
        }
    }

    func scooters(at along: Double, side: Double, offset: Double, count: Int, seed: Int, lift: Float = 0.16) {
        var dice = RaceDice(seed)
        for index in 0..<count {
            let track = lane.frame(at: along + Double(index) * 0.95)
            park(.scooter, at: track.local(side * offset, lift).turned(Float(side) * (1.25 + dice.float(-0.08, 0.08))), tone: [.crimson, .mint, .cream, .sky, .sun, .snow, .lagoon][dice.pick(7)], reach: .close)
        }
    }

    func folk(_ kinds: [Int], at frame: RaceFrame, seed: Int, scale: Float = 1, reach: RaceReach = .close) {
        let people = finish("coast.people", cards: true) {
            RaceCoastSurfaces.leaf("coast_people.png", tint: [1.25, 1.18, 1.10], through: [0.12, 0.09, 0.05], sun: atmosphere.sunDirection, cut: 0.45, sway: 0.010, pace: 1.1)
        }
        var dice = RaceDice(seed &* 19 &+ 3)
        draw(people, at: SIMD2(Double(frame.origin.x), Double(frame.origin.z)), reach: reach) { mesh in
            for (index, kind) in kinds.enumerated() {
                let tall = 2.2 * scale * dice.float(0.92, 1.03), x = (Float(index) - Float(kinds.count - 1) / 2) * 0.72 + dice.float(-0.12, 0.12)
                let place = frame.moved(x, -0.02, dice.float(-0.25, 0.25)).turned(dice.float(-0.45, 0.45)), tile = RaceTile(column: kind % 8, row: kind / 8, columns: 8, rows: 2, inset: 0.002)
                mesh.card(place.origin, right: place.right * tall / 2, height: tall, tile: dice.roll() < 0.5 ? tile : tile.mirrored, sway: 1, depth: 0.80, normal: simd_normalize(place.forward + place.up * 0.9))
                shade.contact(SIMD2(Double(place.origin.x), Double(place.origin.z)), radius: 0.55, strength: 0.4)
            }
        }
    }

    func bystanders(from: Double, to: Double, side: Double, offset: Double, lift: Float = 0.16, gap: ClosedRange<Double> = 9...21, seed: Int) {
        var dice = RaceDice(seed), along = from + dice.roll(1, 6), last = -1
        let groups = side > 0 ? [[2], [3, 1], [5], [10, 10], [4], [1, 14], [6, 0], [11], [3, 6, 0]] : [[0, 3], [12], [5], [14], [1, 2, 6], [4], [3, 5], [2, 0]]
        while along < to {
            var pick = dice.pick(groups.count)
            if pick == last { pick = (pick + 1) % groups.count }
            last = pick
            let track = lane.frame(at: along), away = offset + dice.roll(0, 1.4)
            folk(groups[pick], at: RaceFrame(origin: track.point(side * away, lift), yaw: atan2(Float(-side * track.right.x), Float(-side * track.right.y)) + dice.float(-0.4, 0.4)), seed: seed + Int(along * 10))
            along += dice.roll(gap.lowerBound, gap.upperBound)
        }
    }

    func bunting(at along: Double, height: Float = 7.2, reach: Float = 13.4, seed: Int) {
        let frame = lane.frame(at: along).local(0, 0), colors: [RaceCoastSwatch] = [.red, .white, .yellow, .navy, .white, .teal]
        trim(along: along, reach: .distant) { mesh in
            let parts = 30
            func rope(_ index: Int) -> SIMD3<Float> {
                let x = Float(index) / Float(parts) * 2 - 1
                return frame.point(x * reach, height - 1.15 * (1 - x * x), Float(seed % 3) - 1)
            }
            for index in 0..<parts {
                let a = rope(index), b = rope(index + 1), middle = a + (b - a) * 0.5 - [0, 0.52, 0] + frame.forward * 0.06
                mesh.coat(.linen) { $0.tube(a, b, radius: 0.012, sides: 3) }
                let p = a + (b - a) * 0.12, q = a + (b - a) * 0.88
                mesh.coat(colors[(index + seed) % 6]) { mesh in
                    for face in 0..<2 {
                        let normal = face == 0 ? frame.forward : -frame.forward
                        let first = mesh.vertex(p, normal, .zero)
                        mesh.vertex(q, normal, .zero)
                        mesh.vertex(middle, normal, .zero)
                        if face == 0 { mesh.triangle(first, first + 2, first + 1) } else { mesh.triangle(first, first + 1, first + 2) }
                    }
                }
            }
            for way: Float in [-1, 1] {
                let foot = frame.point(way * (reach + 0.1), -0.3, Float(seed % 3) - 1)
                mesh.coat(.graphite, light: 0.8) { $0.tube(foot, foot + [0, height + 0.9, 0], radius: 0.13, tip: 0.10, sides: 8) }
                mesh.coat(.amber) { $0.lathe(RaceFrame(origin: foot + [0, height + 0.85, 0]), profile: [[0.02, 0], [0.19, 0.12], [0.02, 0.3]], sides: 8) }
            }
        }
    }

    func cafe(at frame: RaceFrame, seed: Int) {
        var dice = RaceDice(seed)
        let spot = SIMD2(Double(frame.origin.x), Double(frame.origin.z))
        parasol(at: frame, radius: 1.35, color: [.linen, .red, .yellow, .teal, .linen][dice.pick(5)], height: 2.25)
        trim(at: spot, reach: .close) { mesh in
            mesh.coat(.bone) { $0.lathe(frame, profile: [[0.42, 0.72], [0.44, 0.75], [0.02, 0.76]], sides: 10) }
            mesh.coat(.dark) { $0.lathe(frame, profile: [[0.24, 0], [0.05, 0.05], [0.04, 0.72]], sides: 6) }
            let count = 3
            for index in 0..<count {
                let seat = frame.turned(Float(index) / Float(count) * 2 * .pi + dice.float(0, 0.5)).moved(0, 0, 0.85)
                mesh.coat(.teak) { mesh in
                    mesh.box(seat.moved(0, 0.45, 0), size: [0.42, 0.04, 0.40], base: true)
                    mesh.box(seat.moved(0, 0.72, 0.20), size: [0.42, 0.34, 0.03], base: true)
                    for x: Float in [-0.18, 0.18] { for z: Float in [-0.17, 0.19] { mesh.box(seat.moved(x, 0.22, z), size: [0.03, 0.45, 0.03]) } }
                }
            }
        }
    }
}
