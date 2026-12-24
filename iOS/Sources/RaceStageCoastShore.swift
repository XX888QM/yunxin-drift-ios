import RealityKit
import UIKit
import simd

extension RaceStage {
    func promenade(from: Double, to: Double, width: Double, wall: Bool, lamps: Double = 24, start: Double = 0) {
        let inner = 11.7, outer = 11.7 + width, lift: Float = 0.16
        run(trimFinish(), from: from, to: to, step: 3, reach: .distant) { mesh, frames in
            for index in 0..<(frames.count - 1) {
                let a = frames[index], b = frames[index + 1], lanes = max(1, Int((width / 3).rounded()))
                for lane in 0..<lanes {
                    let p = inner + width * Double(lane) / Double(lanes), q = inner + width * Double(lane + 1) / Double(lanes)
                    mesh.sheet(a.point(p, lift), b.point(p, lift), b.point(q, lift), a.point(q, lift), tile: RaceCoastCell.pavers.tile, light: SIMD4(repeating: 0.94), normal: [0, 1, 0])
                }
                mesh.sheet(b.point(inner, -0.5), a.point(inner, -0.5), a.point(inner, lift), b.point(inner, lift), tile: RaceCoastCell.ashlar.part(0, 0.5, 0, 0.2))
                let drop: Float = wall ? -5.4 : -4.6
                mesh.sheet(a.point(outer, drop), b.point(outer, drop), b.point(outer, lift), a.point(outer, lift), tile: RaceCoastCell.quay.tile, light: [0.55, 0.55, 1, 1])
                mesh.sheet(a.point(outer - 0.45, lift + 0.02), b.point(outer - 0.45, lift + 0.02), b.point(outer + 0.06, lift + 0.02), a.point(outer + 0.06, lift + 0.02), tile: RaceCoastCell.ashlar.part(0, 0.5, 0.35, 0.5), normal: [0, 1, 0])
            }
        }
        var along = from + start
        var index = 0
        while along < to - 2 {
            let frame = lane.frame(at: along).local(outer - 0.9, lift)
            if index.isMultiple(of: 2) { promenadeLamp(at: frame) } else { bench(at: frame.moved(-1.2, 0, 0).turned(-.pi / 2)) }
            along += lamps / 2
            index += 1
        }
    }

    func pavement(from: Double, to: Double, side: Double, inner: Double, outer: Double, lift: Float = 0.16) {
        run(trimFinish(), from: from, to: to, step: 3, reach: .distant) { mesh, frames in
            for index in 0..<(frames.count - 1) {
                let a = side > 0 ? frames[index] : frames[index + 1], b = side > 0 ? frames[index + 1] : frames[index], lanes = max(1, Int(((outer - inner) / 3).rounded()))
                for lane in 0..<lanes {
                    let p = side * (inner + (outer - inner) * Double(lane) / Double(lanes)), q = side * (inner + (outer - inner) * Double(lane + 1) / Double(lanes))
                    mesh.sheet(a.point(p, lift), b.point(p, lift), b.point(q, lift), a.point(q, lift), tile: RaceCoastCell.pavers.tile, light: SIMD4(repeating: 0.9), normal: [0, 1, 0])
                }
                mesh.sheet(b.point(side * inner, -0.5), a.point(side * inner, -0.5), a.point(side * inner, lift), b.point(side * inner, lift), tile: RaceCoastCell.ashlar.part(0, 0.5, 0, 0.2))
            }
        }
    }

    func balustrade(from: Double, to: Double, offset: Double, lift: Float = 0.16) {
        let count = Int((to - from) / 3)
        for index in 0..<count {
            let along = from + (to - from) * Double(index) / Double(count), next = from + (to - from) * Double(index + 1) / Double(count)
            let a = lane.frame(at: along), b = lane.frame(at: next)
            trim(along: along, reach: .distant) { mesh in
                let p = a.point(offset, lift), q = b.point(offset, lift), way = q - p
                let frame = RaceFrame(origin: p, right: -simd_normalize(SIMD3(way.z, 0, -way.x)), forward: simd_normalize(SIMD3(way.x, 0, way.z)))
                let long = simd_length(way)
                mesh.coat(.stone, light: 0.62) { mesh in
                    mesh.box(frame.moved(0, 0.50, 0), size: [0.36, 1.06, 0.36], bevel: 0.03)
                    mesh.box(frame.moved(0, 0.97, long / 2), size: [0.30, 0.12, long])
                    mesh.box(frame.moved(0, 0.07, long / 2), size: [0.30, 0.14, long])
                }
            }
            trim(along: along, reach: .close) { mesh in
                let p = a.point(offset, lift), way = b.point(offset, lift) - p
                mesh.coat(.stone, light: 0.70) { mesh in
                    for post in 1...8 {
                        let spot = p + way * (Float(post) / 9)
                        mesh.lathe(RaceFrame(origin: spot), profile: [[0.055, 0.14], [0.085, 0.34], [0.045, 0.62], [0.065, 0.92]], sides: 6)
                    }
                }
            }
        }
        shadeAlong(from: from, to: to, side: 1, offset: offset, height: 0.9, width: 0.3)
    }

    func promenadeLamp(at frame: RaceFrame) {
        let spot = SIMD2(Double(frame.origin.x), Double(frame.origin.z))
        trim(at: spot, reach: .distant) { mesh in
            mesh.coat(.dark) { mesh in
                mesh.lathe(frame, profile: [[0.24, 0], [0.24, 0.14], [0.13, 0.30], [0.10, 0.9], [0.075, 1.0], [0.055, 3.9], [0.09, 4.0], [0.04, 4.1]], sides: 8)
                for way: Float in [-1, 1] {
                    mesh.tube(frame.point(0, 3.75, 0), frame.point(way * 0.34, 3.98, 0), radius: 0.026, sides: 4)
                    mesh.tube(frame.point(way * 0.34, 3.98, 0), frame.point(way * 0.55, 3.88, 0), radius: 0.024, sides: 4)
                    mesh.lathe(frame.moved(way * 0.55, 3.86, 0), profile: [[0.17, 0], [0.12, 0.10], [0.02, 0.18]], sides: 8)
                }
            }
            mesh.coat(.lantern) { mesh in
                for way: Float in [-1, 1] { mesh.lathe(frame.moved(way * 0.55, 3.46, 0), profile: [[0.02, 0], [0.12, 0.05], [0.16, 0.38]], sides: 8) }
            }
        }
        shade.cast(.post, at: spot, width: 0.42, height: 4.1, strength: 0.75)
        featureCount += 1
    }

    func bench(at frame: RaceFrame) {
        let spot = SIMD2(Double(frame.origin.x), Double(frame.origin.z))
        trim(at: spot, reach: .close) { mesh in
            mesh.coat(.teak) { mesh in
                for z: Float in [0.05, 0.20, 0.35] { mesh.box(frame.moved(0, 0.46, z), size: [1.9, 0.05, 0.12], base: true) }
                for y: Float in [0.66, 0.84] { mesh.box(frame.moved(0, y, -0.08 - (y - 0.66) * 0.25), size: [1.9, 0.12, 0.04], base: true) }
            }
            mesh.coat(.dark) { mesh in
                for x: Float in [-0.78, 0.78] {
                    mesh.box(frame.moved(x, 0.23, 0.19), size: [0.06, 0.46, 0.44])
                    mesh.box(frame.moved(x, 0.68, -0.10), size: [0.06, 0.52, 0.05])
                }
            }
        }
        shade.contact(spot, radius: 1.1, strength: 0.4)
    }

    static let coastYacht: RaceKitMesh = {
        var mesh = RaceKitMesh()
        let deck: Float = 1.9
        mesh.append(boatShell(length: 19, beam: 5.2, height: deck, tone: .snow, stripe: .navy, deck: .teak))
        func cabin(_ y: Float, _ z: Float, _ size: SIMD3<Float>, _ rake: Float) {
            let half = size / 2
            func ring(_ up: Float, _ lift: Float, _ grow: Float) -> [SIMD3<Float>] {
                [[-half.x * grow, y + lift, z - half.z], [half.x * grow, y + lift, z - half.z], [half.x * grow, y + lift, z + half.z * 0.72 - up * rake], [half.x * 0.45 * grow, y + lift, z + half.z - up * rake], [-half.x * 0.45 * grow, y + lift, z + half.z - up * rake], [-half.x * grow, y + lift, z + half.z * 0.72 - up * rake]]
            }
            let levels = [ring(0, 0, 1), ring(0.26, size.y * 0.26, 1), ring(0.78, size.y * 0.78, 0.97), ring(1, size.y, 0.96)]
            for level in 0..<3 {
                mesh.coat(level == 1 ? .glass : .enamel, tone: .snow) { mesh in
                    for side in 0..<6 { mesh.quad(levels[level][(side + 1) % 6], levels[level][side], levels[level + 1][side], levels[level + 1][(side + 1) % 6]) }
                }
            }
            mesh.coat(.enamel, tone: .snow) { mesh in
                let top = levels[3], first = mesh.vertex(top[0] + [0, 0.02, 0], [0, 1, 0], .zero)
                for corner in 1..<6 { mesh.vertex(top[corner] + [0, 0.02, 0], [0, 1, 0], .zero) }
                for corner in 1..<5 { mesh.triangle(first, first + UInt32(corner) + 1, first + UInt32(corner)) }
            }
        }
        cabin(deck, 0.6, [4.2, 2.1, 10.5], 1.9)
        cabin(deck + 2.1, -0.4, [3.7, 1.9, 6.6], 1.6)
        mesh.coat(.enamel, tone: .snow) { mesh in
            mesh.box(RaceFrame().moved(0, deck + 2.12, -1.6), size: [4.9, 0.16, 9.4], bevel: 0.05, base: true)
            mesh.box(RaceFrame().moved(0, deck + 5.3, -1.4), size: [3.5, 0.14, 4.2], bevel: 0.05, base: true)
            for x: Float in [-1.55, 1.55] { mesh.tube([x, deck + 3.9, -2.6], [x * 0.9, deck + 5.3, -1.7], radius: 0.10, sides: 6) }
            mesh.box(RaceFrame().moved(0, 0.75, -10.0), size: [4.6, 0.22, 1.4], bevel: 0.05, base: true)
            mesh.tube([0, deck + 5.3, -2.0], [0, deck + 7.0, -2.7], radius: 0.13, tip: 0.05, sides: 6)
            mesh.lathe(RaceFrame().moved(0.9, deck + 5.36, -1.2), profile: [[0.36, 0], [0.40, 0.25], [0.02, 0.55]], sides: 10)
        }
        mesh.coat(.teak) { $0.box(RaceFrame().moved(0, deck + 0.02, -7.0), size: [4.2, 0.06, 4.4]) }
        mesh.coat(.linen) { mesh in
            mesh.box(RaceFrame().moved(0, deck + 0.35, -8.2), size: [3.4, 0.6, 0.9], bevel: 0.12)
            mesh.box(RaceFrame().moved(0, deck + 0.35, 6.9), size: [2.2, 0.35, 2.0], bevel: 0.12)
        }
        mesh.coat(.chrome) { mesh in
            for side: Float in [-1, 1] {
                for z: Float in [2, 4, 6, 8] { mesh.tube([side * (2.45 - max(0, z - 3.5) * 0.36), deck + 0.05, z], [side * (2.45 - max(0, z - 3.5) * 0.36), deck + 0.95, z], radius: 0.028, sides: 4) }
                mesh.tube([side * 2.45, deck + 0.95, 2], [side * 2.27, deck + 0.95, 4], radius: 0.028, sides: 4)
                mesh.tube([side * 2.27, deck + 0.95, 4], [side * 0.83, deck + 1.0, 8], radius: 0.028, sides: 4)
                for z: Float in [-9, -7.4, -5.8] { mesh.tube([side * 2.3, deck, z], [side * 2.3, deck + 0.9, z], radius: 0.028, sides: 4) }
                mesh.tube([side * 2.3, deck + 0.9, -9], [side * 2.3, deck + 0.9, -5.8], radius: 0.028, sides: 4)
            }
        }
        return mesh
    }()

    static func sloop(_ tone: RaceCoastTone, stripe: RaceCoastSwatch, cover: RaceCoastSwatch, pennant: RaceCoastSwatch) -> RaceKitMesh {
        var mesh = RaceKitMesh()
        mesh.append(boatShell(length: 13, beam: 3.9, height: 1.45, tone: tone, stripe: stripe, deck: .teak))
        mesh.coat(.enamel, tone: .snow) { mesh in
            mesh.box(RaceFrame().moved(0, 1.75, 0.6), size: [2.3, 0.62, 5.2], bevel: 0.2)
            mesh.box(RaceFrame().moved(0, 2.55, -2.1), size: [2.2, 0.06, 1.7], bevel: 0.02, base: true)
        }
        mesh.coat(.glass) { $0.box(RaceFrame().moved(0, 1.80, 0.7), size: [2.36, 0.22, 3.8], bevel: 0.05) }
        mesh.coat(cover) { mesh in
            mesh.box(RaceFrame().moved(0, 2.62, -2.1), size: [2.3, 0.10, 1.8], bevel: 0.03, base: true)
            mesh.tube([0, 3.02, 1.1], [0, 2.92, -4.6], radius: 0.24, tip: 0.13, sides: 7, capped: true)
            mesh.tube([0, 13.0, 1.75], [0, 1.9, 6.2], radius: 0.05, tip: 0.17, sides: 6)
        }
        mesh.coat(.walnut, light: 0.55) { mesh in
            mesh.tube([0, 1.6, 1.4], [0, 17.2, 1.15], radius: 0.145, tip: 0.10, sides: 6)
            mesh.tube([0, 2.76, 1.3], [0, 2.68, -4.7], radius: 0.085, sides: 5)
            for y: Float in [7.4, 12.2] { for x: Float in [-1.25, 1.25] { mesh.tube([0, y, 1.3], [x, y - 0.25, 1.2], radius: 0.045, sides: 4) } }
        }
        mesh.coat(.dark) { mesh in
            for (x, z) in [(Float(0), Float(6.3)), (0, -6.3), (1.8, 0.8), (-1.8, 0.8)] { mesh.tube([0, 17.0, 1.15], [x, 1.5, z], radius: 0.022, sides: 3) }
            for side: Float in [-1, 1] {
                for z: Float in [-5.4, -3.2, -1, 1.2, 3.2] { mesh.tube([side * 1.75, 1.45, z], [side * 1.75, 2.15, z], radius: 0.022, sides: 4) }
                mesh.tube([side * 1.75, 2.15, -5.4], [side * 1.75, 2.15, 3.2], radius: 0.016, sides: 3)
            }
        }
        mesh.coat(pennant) { mesh in
            let a = SIMD3<Float>(0, 17.1, 1.0), b = SIMD3<Float>(0, 16.5, 1.0), c = SIMD3<Float>(0.3, 16.75, -0.9)
            for flip in [false, true] {
                let first = mesh.vertex(a, [1, 0, 0], .zero)
                mesh.vertex(flip ? c : b, [1, 0, 0], .zero)
                mesh.vertex(flip ? b : c, [1, 0, 0], .zero)
                mesh.triangle(first, first + 1, first + 2)
            }
        }
        return mesh
    }

    static let coastSloop: RaceKitMesh = sloop(.lime, stripe: .red, cover: .navy, pennant: .red)
    static let coastSloops: [RaceKitMesh] = [coastSloop, sloop(.navy, stripe: .white, cover: .linen, pennant: .yellow), sloop(.snow, stripe: .teal, cover: .red, pennant: .white), sloop(.cream, stripe: .navy, cover: .teal, pennant: .navy)]

    static let coastSkiff: [RaceKitMesh] = [(RaceCoastTone.lagoon, RaceCoastSwatch.white), (.crimson, .white), (.sun, .navy), (.snow, .teal)].map { tone, stripe in
        var mesh = RaceKitMesh()
        mesh.append(boatShell(length: 5.6, beam: 2.0, height: 0.78, tone: tone, stripe: stripe, deck: .walnut))
        mesh.coat(.teak) { mesh in
            for z: Float in [-1.7, -0.3, 1.1] { mesh.box(RaceFrame().moved(0, 0.80, z), size: [1.75, 0.05, 0.32], base: true) }
        }
        mesh.coat(.dark) { $0.box(RaceFrame().moved(0, 1.0, -2.78), size: [0.30, 0.55, 0.34], bevel: 0.05) }
        return mesh
    }

    static let coastTrawler: RaceKitMesh = {
        var mesh = RaceKitMesh()
        mesh.append(boatShell(length: 10.5, beam: 3.6, height: 1.55, tone: .lagoon, stripe: .white, deck: .walnut))
        mesh.coat(.enamel, tone: .snow) { mesh in
            mesh.box(RaceFrame().moved(0, 2.55, -1.6), size: [2.2, 2.1, 2.6], bevel: 0.08)
            mesh.box(RaceFrame().moved(0, 3.68, -1.5), size: [2.6, 0.14, 3.1], bevel: 0.04, base: true)
        }
        mesh.coat(.glass) { $0.box(RaceFrame().moved(0, 2.95, -1.58), size: [2.24, 0.62, 2.3]) }
        mesh.coat(.red) { $0.box(RaceFrame().moved(0, 3.85, -1.5), size: [1.2, 0.22, 1.2]) }
        mesh.coat(.steel) { mesh in
            mesh.tube([0, 1.5, 1.6], [0, 7.0, 1.4], radius: 0.07, tip: 0.05, sides: 6)
            mesh.tube([0, 3.0, 1.5], [0, 4.9, 4.4], radius: 0.05, sides: 5)
            mesh.tube([0, 6.9, 1.4], [0, 1.9, 5.0], radius: 0.012, sides: 3)
            mesh.tube([0, 6.9, 1.4], [0, 3.8, -2.8], radius: 0.012, sides: 3)
        }
        mesh.coat(.amber) { $0.box(RaceFrame().moved(0.7, 1.75, 0.8), size: [0.7, 0.42, 0.9], bevel: 0.04) }
        return mesh
    }()

    static func boatShell(length: Float, beam: Float, height: Float, tone: RaceCoastTone, stripe: RaceCoastSwatch, deck: RaceCoastSwatch) -> RaceKitMesh {
        var mesh = RaceKitMesh()
        RaceCoastHull.build(&mesh, length: length, beam: beam, height: height, tone: tone, stripe: stripe, deck: deck)
        return mesh
    }

    func moor(_ mesh: RaceKitMesh, at spot: SIMD2<Double>, yaw: Float, lift: Float = 0, roll: Float = 0, scale: Float = 1, reach: RaceReach = .distant, together: Bool = false) {
        var matrix = RaceFrame(origin: flat(spot, height: Float(RaceCoastLand.level) + lift), yaw: yaw).matrix * simd_float4x4(simd_quatf(angle: roll, axis: [0, 0, 1]))
        for column in 0..<3 { matrix[column] *= scale }
        if together { trim(along: 0, reach: .always) { $0.append(mesh, matrix) } } else { trim(at: spot, reach: reach) { $0.append(mesh, matrix) } }
    }

    func marina(from: Double, to: Double) {
        promenade(from: from, to: to, width: 4.6, wall: true, lamps: 26)
        balustrade(from: from + 1, to: from + 13, offset: 15.8)
        balustrade(from: to - 13, to: to - 1, offset: 15.8)
        let level = Float(RaceCoastLand.level)
        for along in stride(from: from + 16, to: to - 15, by: 3.4) {
            let frame = lane.frame(at: along).local(15.7, 0.16)
            trim(along: along, reach: .close) { mesh in
                mesh.coat(.dark) { $0.lathe(frame, profile: [[0.24, 0], [0.16, 0.10], [0.14, 0.42], [0.24, 0.50], [0.20, 0.60], [0.02, 0.62]], sides: 8) }
            }
        }
        var dice = RaceDice(404)
        for (index, along) in stride(from: from + 20, to: to - 12, by: 7.3).enumerated() {
            let track = lane.frame(at: along), kind = index % 6
            guard index % 7 != 5 else { continue }
            let long = kind == 2 ? 10.6 : 7.6, spot = track.plan(16.6 + long + dice.roll(0, 0.8)), yaw = atan2(Float(track.right.x), Float(track.right.y)) + dice.float(-0.04, 0.04) + (kind == 4 ? .pi : 0)
            if kind == 2 { moor(Self.coastYacht, at: spot, yaw: yaw, scale: 0.98) } else { moor(Self.coastSloops[index % 4], at: spot, yaw: yaw, roll: dice.float(-0.03, 0.03), scale: dice.float(0.94, 1.08)) }
            let near = track.local(16.4, 0.05)
            trim(along: along, reach: .close) { mesh in
                mesh.clad(.decking, metres: [6, 3]) { mesh in
                    let a = near.point(-0.35, 0.02, 0), b = near.point(0.35, 0.02, 0), out = near.right * 0
                    mesh.quad(a, b, b + out + [Float(track.right.x) * 2.6, -1.4, Float(track.right.y) * 2.6], a + [Float(track.right.x) * 2.6, -1.4, Float(track.right.y) * 2.6], tile: RaceTile(low: .zero, high: [1, 3]))
                }
            }
        }
        for pier in 0..<3 {
            let along = from + (to - from) * (Double(pier) + 0.5) / 3, track = lane.frame(at: along), frame = track.local(0, 0)
            let quay = RaceFrame(origin: SIMD3(frame.origin.x, level + 0.75, frame.origin.z), right: -frame.forward, forward: frame.right)
            trim(at: track.plan(48), reach: .distant) { mesh in
                for part in 0..<8 {
                    let z = 36 + 5 * (Float(part) + 0.5)
                    mesh.clad(.decking, metres: [6, 3]) { $0.box(quay.moved(0, 0, z).turned(.pi / 2), size: [4.96, 0.4, 2.4], base: true) }
                    for x: Float in [-1.3, 1.3] { mesh.coat(.walnut, light: 0.8) { $0.tube(quay.point(x, -3, z + 2.4), quay.point(x, 2.2, z + 2.4), radius: 0.17, sides: 6, capped: true) } }
                }
            }
            for berth in 0..<5 {
                for side: Float in [-1, 1] where dice.roll() < 0.92 {
                    let place = quay.point(side * 8.4, 0, 40 + Float(berth) * 7.4 + dice.float(-0.4, 0.4)), at = SIMD2(Double(place.x), Double(place.z))
                    let yaw = atan2(quay.right.x, quay.right.z) + (side > 0 ? 0 : .pi) + dice.float(-0.04, 0.04)
                    if dice.pick(5) < 4 { moor(Self.coastSloops[dice.pick(4)], at: at, yaw: yaw, roll: dice.float(-0.03, 0.03), scale: dice.float(0.84, 1.0)) } else { moor(Self.coastYacht, at: at, yaw: yaw, scale: 0.72) }
                }
            }
            featureCount += 1
        }
        harbourGate(at: from + 8)
        clubhouse(at: to - 8)
    }

    private func harbourGate(at along: Double) {
        let frame = lane.frame(at: along).local(14.0, 0.16)
        trim(along: along, reach: .distant) { mesh in
            for z: Float in [-3.4, 3.4] {
                let post = frame.moved(0, 0, z)
                mesh.clad(.ashlar, metres: [6, 3]) { $0.box(post.moved(0, 2.3, 0), size: [1.0, 4.6, 1.0]) }
                mesh.coat(.stone) { mesh in
                    mesh.box(post.moved(0, 4.72, 0), size: [1.3, 0.24, 1.3], bevel: 0.03, base: true)
                    mesh.lathe(post.moved(0, 4.84, 0), profile: [[0.18, 0], [0.40, 0.25], [0.42, 0.5], [0.02, 0.86]], sides: 12)
                }
            }
            mesh.coat(.dark) { mesh in
                for part in 0..<12 {
                    func at(_ index: Int, _ rise: Float) -> SIMD3<Float> {
                        let t = Float(index) / 12, z = -2.9 + 5.8 * t
                        return frame.point(0, 4.2 + rise + sin(t * .pi) * 1.1, z)
                    }
                    mesh.tube(at(part, 0), at(part + 1, 0), radius: 0.05, sides: 5)
                    mesh.tube(at(part, 0.7), at(part + 1, 0.7), radius: 0.05, sides: 5)
                    mesh.tube(at(part, 0), at(part, 0.7), radius: 0.025, sides: 4)
                }
            }
        }
        shade.prism(lane.frame(at: along).plan(14), size: SIMD2(1, 8), yaw: atan2(frame.forward.x, frame.forward.z), height: 5, strength: 0.6)
        featureCount += 1
    }

    private func clubhouse(at along: Double) {
        let track = lane.frame(at: along), spot = track.plan(24)
        let frame = RaceFrame(origin: SIMD3(Float(spot.x), Float(track.height) + 0.1, Float(spot.y)), yaw: atan2(Float(-track.right.x), Float(-track.right.y)))
        trim(at: spot, reach: .distant) { mesh in
            mesh.clad(.quay, metres: [20, 5]) { $0.box(frame.moved(0, -2.4, 0), size: [20, 4.8, 14]) }
            for turn in 0..<4 {
                let side = frame.moved(0, 0, -1).turned(Float(turn) * .pi / 2), long: Float = turn % 2 == 0 ? 14 : 8, away: Float = turn % 2 == 0 ? 4 : 7
                mesh.paved(side.point(-long / 2, 0, away), side.point(long / 2, 0, away), side.point(long / 2, 3.1, away), side.point(-long / 2, 3.1, away), cell: .glazing, metres: [3, 3.1])
                mesh.paved(side.point(-long / 2 + 1.5, 3.4, away - 1.5), side.point(long / 2 - 1.5, 3.4, away - 1.5), side.point(long / 2 - 1.5, 6.2, away - 1.5), side.point(-long / 2 + 1.5, 6.2, away - 1.5), cell: .whiteBoards, metres: [3, 3])
            }
            mesh.coat(.white) { mesh in
                mesh.box(frame.moved(0, 3.25, -0.6), size: [16.4, 0.32, 10.6], bevel: 0.05, base: true)
                mesh.box(frame.moved(0, 6.35, -1), size: [12.6, 0.26, 6.6], bevel: 0.05, base: true)
                for x: Float in [-7.6, -3.8, 0, 3.8, 7.6] { mesh.tube(frame.point(x, 0, 4.4), frame.point(x, 3.2, 4.4), radius: 0.09, sides: 6) }
                mesh.tube(frame.point(5.2, 6.4, -1), frame.point(5.2, 13.5, -1), radius: 0.09, tip: 0.05, sides: 6)
                mesh.tube(frame.point(3.6, 10.8, -1), frame.point(6.8, 10.8, -1), radius: 0.045, sides: 5)
            }
            mesh.coat(.glass) { $0.box(frame.moved(0, 4.8, -1), size: [10.2, 1.3, 5.1]) }
            for (x, y, cell) in [(Float(5.2), Float(12.6), RaceCoastCell.redStripe), (3.9, 10.0, .blueStripe), (6.5, 10.0, .yellowStripe)] {
                let pole = frame.moved(x, y, -1)
                mesh.cloth(pole.point(0, -0.5, 0), pole.point(1.5, -0.62, 0.3), pole.point(1.5, 0.38, 0.3), pole.point(0, 0.5, 0), tile: cell.part(0, 0.6))
            }
            mesh.clad(.navyStripe, metres: [16, 1.6]) { $0.box(frame.moved(0, 2.85, 5.0).tipped(0.3), size: [15.6, 0.06, 1.7], base: true) }
        }
        banner(.boardDark, on: frame.moved(0, 4.05, 4.75), width: 6.4, height: 0.9)
        for index in 0..<3 { cafe(at: frame.moved(-5.4 + Float(index) * 5.2, 0, 5.9), seed: 740 + index) }
        shade.prism(spot, size: SIMD2(15, 9), yaw: atan2(frame.forward.x, frame.forward.z), height: 6.3)
        featureCount += 1
    }

    func parasol(at foot: RaceFrame, radius: Float = 1.5, color: RaceCoastSwatch, height: Float = 2.3, reach: RaceReach = .distant, tilt: Float = 0, second: RaceCoastSwatch = .linen, folded: Bool = false) {
        let spot = SIMD2(Double(foot.origin.x), Double(foot.origin.z)), frame = foot.tipped(tilt)
        trim(at: spot, reach: reach) { mesh in
            mesh.coat(.white) { $0.tube(foot.point(0, -0.2, 0), frame.point(0, height + 0.32, 0), radius: 0.032, sides: 5) }
            guard !folded else {
                mesh.coat(color) { $0.lathe(frame, profile: [[0.05, height - 1.35], [0.17, height - 1.25], [0.12, height - 0.4], [0.05, height + 0.28]], sides: 8) }
                return
            }
            let sides = 10
            for side in 0..<sides {
                let a = Float(side) / Float(sides) * 2 * .pi, b = Float(side + 1) / Float(sides) * 2 * .pi, tip = frame.point(0, height + 0.34, 0), tone = side.isMultiple(of: 2) ? color : second
                func ring(_ angle: Float, _ share: Float, _ drop: Float) -> SIMD3<Float> { frame.point(cos(angle) * radius * share, height + 0.34 - drop, sin(angle) * radius * share) }
                let p = ring(a, 1, 0.62), q = ring(b, 1, 0.62), m = ring(a, 0.58, 0.20), n = ring(b, 0.58, 0.20), sag = ring((a + b) / 2, 0.96, 0.58)
                let out = simd_normalize(frame.right * cos((a + b) / 2) + frame.forward * sin((a + b) / 2) + [0, 1.6, 0])
                mesh.coat(tone) { mesh in
                    let first = mesh.vertex(tip, [0, 1, 0], .zero)
                    mesh.vertex(n, simd_normalize(out + [0, 1, 0]), .zero)
                    mesh.vertex(m, simd_normalize(out + [0, 1, 0]), .zero)
                    mesh.vertex(q, out, .zero)
                    mesh.vertex(p, out, .zero)
                    mesh.vertex(sag, out, .zero)
                    mesh.triangle(first, first + 1, first + 2)
                    mesh.triangle(first + 2, first + 1, first + 5)
                    mesh.triangle(first + 2, first + 5, first + 4)
                    mesh.triangle(first + 1, first + 3, first + 5)
                    mesh.quad(sag - [0, 0.16, 0], p - [0, 0.20, 0], p, sag, normal: out)
                    mesh.quad(q - [0, 0.20, 0], sag - [0, 0.16, 0], sag, q, normal: out)
                }
                mesh.coat(tone, light: 0.42) { mesh in
                    let first = mesh.vertex(tip - [0, 0.03, 0], [0, -1, 0], .zero)
                    mesh.vertex(p, [0, -1, 0], .zero)
                    mesh.vertex(q, [0, -1, 0], .zero)
                    mesh.triangle(first, first + 1, first + 2)
                }
            }
        }
        shade.cast(Self.brolly, at: spot, width: Double(folded ? 0.4 : radius * 2), height: Double(height) + 0.3, strength: 0.8)
    }

    static let brolly: RaceSilhouette = {
        let image = RaceTextures.image(width: RaceSilhouette.side, height: RaceSilhouette.side, opaque: false) { cg, rect in
            let s = rect.width
            UIColor.black.setFill()
            cg.fill(CGRect(x: s * 0.485, y: s * 0.1, width: s * 0.03, height: s * 0.9))
            cg.fillEllipse(in: CGRect(x: 0, y: 0, width: s, height: s * 0.42))
        }
        return image.flatMap { RaceSilhouette(image: $0) } ?? .crown
    }()

    func lounger(at frame: RaceFrame, towel: RaceCoastSwatch?) {
        let spot = SIMD2(Double(frame.origin.x), Double(frame.origin.z))
        trim(at: spot, reach: .close) { mesh in
            mesh.coat(.teak) { mesh in
                mesh.box(frame.moved(0, 0.30, 0.32), size: [0.62, 0.05, 1.25], base: true)
                mesh.box(frame.moved(0, 0.50, -0.55).tipped(-0.62), size: [0.62, 0.05, 0.72], base: true)
                for x: Float in [-0.27, 0.27] { for z: Float in [-0.25, 0.85] { mesh.box(frame.moved(x, 0.13, z), size: [0.05, 0.32, 0.05]) } }
            }
            if let towel { mesh.coat(towel) { $0.box(frame.moved(0, 0.345, 0.30), size: [0.56, 0.04, 1.15]) } }
        }
    }

    private func onSand(_ along: Double, _ lateral: Double, turn: Float = 0, lift: Float = 0) -> RaceFrame {
        let track = lane.frame(at: along), spot = track.plan(lateral)
        return RaceFrame(origin: onGround(spot, ground, height: lift), yaw: atan2(Float(track.right.x), Float(track.right.y)) + turn)
    }

    func beach(from: Double, to: Double, seed: Int) {
        var dice = RaceDice(616 + seed), along = from
        let schemes: [(RaceCoastSwatch, RaceCoastSwatch)] = [(.red, .linen), (.teal, .linen), (.yellow, .white), (.navy, .linen), (.linen, .linen), (.green, .white), (.terracotta, .linen)]
        while along < to {
            let long = dice.roll(7, 15), scheme = schemes[dice.pick(7)], centre = dice.roll(27, 35)
            for _ in 0..<(3 + dice.pick(4)) {
                let place = along + dice.roll(0, long), lateral = centre + dice.roll(-4.5, 4.5), frame = onSand(place, lateral, turn: dice.float(-0.4, 0.4), lift: -0.02)
                let mixed = dice.roll() < 0.3 ? schemes[dice.pick(7)] : scheme
                parasol(at: frame, radius: dice.float(1.15, 1.75), color: mixed.0, height: dice.float(1.85, 2.45), tilt: dice.float(-0.22, 0.22), second: mixed.1, folded: dice.roll() < 0.12)
                switch dice.pick(5) {
                case 0, 1:
                    for x: Float in [-0.95, 0.95] where dice.roll() < 0.85 {
                        let seat = frame.moved(x, 0, 0.4).turned(dice.float(-0.12, 0.12)), foot = SIMD2(Double(seat.origin.x), Double(seat.origin.z))
                        lounger(at: RaceFrame(origin: onGround(foot, ground, height: 0), right: seat.right, forward: seat.forward), towel: dice.roll() < 0.5 ? schemes[dice.pick(7)].0 : nil)
                        if dice.roll() < 0.4 { sunbather(at: seat.moved(0, 0.42, 0.1), seed: dice.pick(900)) }
                    }
                case 2, 3:
                    let mat = onSand(place + dice.roll(-1.6, 1.6), lateral + dice.roll(0.8, 2.0), turn: dice.float(-0.7, 0.7), lift: 0.03)
                    trim(at: SIMD2(Double(mat.origin.x), Double(mat.origin.z)), reach: .close) { mesh in
                        let cell: RaceCoastCell = [.redStripe, .blueStripe, .yellowStripe, .navyStripe][dice.pick(4)]
                        mesh.sheet(mat.point(-0.5, 0, 0.95), mat.point(0.5, 0, 0.95), mat.point(0.5, 0.04, -0.95), mat.point(-0.5, 0.04, -0.95), tile: cell.tile, normal: [0, 1, 0])
                    }
                    if dice.roll() < 0.7 { sunbather(at: mat.moved(0, 0.12, 0), seed: dice.pick(900)) }
                default: break
                }
                if dice.roll() < 0.35 { folk([[13], [6], [1], [9, 6], [3], [13, 6], [7]][dice.pick(7)], at: onSand(place + 2, lateral + 1.5, turn: .pi), seed: dice.pick(900)) }
            }
            along += long + dice.roll(4, 13)
        }
        for index in 0..<Int((to - from) / 9) {
            let place = from + (Double(index) + dice.roll()) * 9, reach = RaceCoastLand.shoreline(at: place).reach
            folk([[13], [6, 6], [1], [13, 3], [5], [7], [6], [11]][dice.pick(8)], at: onSand(place, reach - dice.roll(0.5, 5), turn: .pi), seed: 40 + index, reach: .standard)
        }
        featureCount += 3
    }

    private func sunbather(at frame: RaceFrame, seed: Int) {
        var dice = RaceDice(seed)
        let suit = [RaceCoastSwatch.red, .navy, .teal, .yellow, .white][dice.pick(5)]
        trim(at: SIMD2(Double(frame.origin.x), Double(frame.origin.z)), reach: .close) { mesh in
            mesh.coat(.skin, light: 0.82) { mesh in
                mesh.tube(frame.point(0, 0.02, -0.36), frame.point(0, 0.02, -0.02), radius: 0.17, tip: 0.13, sides: 7, capped: true)
                mesh.lathe(frame.moved(0, -0.06, -0.66), profile: [[0.02, 0], [0.11, 0.05], [0.12, 0.13], [0.02, 0.22]], sides: 7)
                for x: Float in [-0.09, 0.09] { mesh.tube(frame.point(x, 0.0, 0.1), frame.point(x * 1.3, -0.02, 0.92), radius: 0.085, tip: 0.05, sides: 6, capped: true) }
                for x: Float in [-0.20, 0.20] { mesh.tube(frame.point(x, 0.02, -0.38), frame.point(x * 1.7, -0.02, 0.08), radius: 0.05, tip: 0.035, sides: 5) }
            }
            mesh.coat(suit) { $0.tube(frame.point(0, 0.02, -0.04), frame.point(0, 0.02, 0.18), radius: 0.155, tip: 0.165, sides: 7, capped: true) }
        }
    }

    func beachBar(at along: Double, lateral: Double) {
        let track = lane.frame(at: along), spot = track.plan(lateral)
        let base = RaceFrame(origin: onGround(spot, ground, height: 0.9), yaw: atan2(Float(-track.right.x), Float(-track.right.y)))
        var dice = RaceDice(12)
        trim(at: spot, reach: .distant) { mesh in
            mesh.clad(.decking, metres: [14, 9]) { $0.box(base, size: [14, 0.30, 9.4]) }
            mesh.coat(.walnut, light: 0.7) { mesh in
                for x: Float in [-5.6, -1.9, 1.9, 5.6] { for z: Float in [-3.4, 3.4] { mesh.tube(base.point(x, -2.4, z), base.point(x, 3.1, z), radius: 0.12, sides: 6) } }
                for z: Float in [-3.4, 3.4] { mesh.tube(base.point(-6.8, 3.05, z), base.point(6.8, 3.05, z), radius: 0.10, sides: 6) }
                for x: Float in [-5.6, -1.9, 1.9, 5.6] { mesh.tube(base.point(x, 3.05, -4.6), base.point(x, 3.05, 4.6), radius: 0.08, sides: 6) }
            }
            let over: Float = 1.4, w = 6 + over, d = 4 + over, rise: Float = 3.2, ridge: Float = 2.4
            let sun = simd_normalize(atmosphere.sunDirection)
            for turn in [Float(0), .pi / 2, .pi, -.pi / 2] {
                let side = base.moved(0, 2.80, 0).turned(turn), glow = simd_normalize(side.forward * 0.5 + [0, 1.1, 0] + sun * 0.55), long = abs(turn) == .pi / 2 ? d : w, away = abs(turn) == .pi / 2 ? w : d, top: Float = abs(turn) == .pi / 2 ? 0.02 : ridge, back: Float = abs(turn) == .pi / 2 ? ridge : 0
                func at(_ u: Float, _ t: Float, _ puff: Float) -> SIMD3<Float> { side.point(u * (long + (top - long) * t), rise * t + puff, away + (back - away) * t) }
                for layer in 0..<4 {
                    let t0 = Float(layer) / 4, t1 = Float(layer + 1) / 4, parts = 6
                    for part in 0..<parts {
                        let a = Float(part) / Float(parts) * 2 - 1, b = Float(part + 1) / Float(parts) * 2 - 1
                        let tile = RaceCoastCell.thatch.part(Float(part % 2) / 2, Float(part % 2) / 2 + 0.5)
                        let low = SIMD2<Float>(dice.float(-0.05, 0.05), dice.float(-0.05, 0.05))
                        mesh.sheet(at(a, max(0, t0 - 0.05), 0.20 + low.x), at(b, max(0, t0 - 0.05), 0.20 + low.y), at(b, t1, 0.02), at(a, t1, 0.02), tile: tile, light: [1, 1, 0.70, 0.70], normal: glow)
                        mesh.sheet(at(a, max(0, t0 - 0.05), -0.02), at(b, max(0, t0 - 0.05), -0.02), at(b, max(0, t0 - 0.05), 0.20 + low.y), at(a, max(0, t0 - 0.05), 0.20 + low.x), tile: RaceCoastCell.thatch.part(0, 0.5, 0, 0.12), light: SIMD4(repeating: 0.72))
                    }
                }
                mesh.sheet(at(1, 0, -0.03), at(-1, 0, -0.03), at(-1, 1, -0.10), at(1, 1, -0.10), tile: RaceCoastCell.straw.tile, light: [0.62, 0.62, 0.35, 0.35])
                mesh.coat(.walnut, light: 0.5) { mesh in
                    for u: Float in [-0.6, -0.2, 0.2, 0.6] { mesh.tube(at(u, 0.02, -0.10), at(u, 0.98, -0.16), radius: 0.05, sides: 4) }
                }
            }
            for part in 0..<150 {
                let turn = Float(part % 4) * .pi / 2, side = base.moved(0, 2.80, 0).turned(turn), long = part % 2 == 1 ? d : w, away = part % 2 == 1 ? w : d, x = dice.float(-long, long), drop = dice.float(0.14, 0.42)
                mesh.coat(.sand, light: dice.float(0.45, 0.85)) { mesh in
                    let p = side.point(x, 0.10, away + 0.03), q = side.point(x + dice.float(0.04, 0.09), 0.10, away + 0.03), r = side.point(x + dice.float(-0.05, 0.08), -drop, away + dice.float(-0.02, 0.07))
                    let first = mesh.vertex(p, side.forward, .zero)
                    mesh.vertex(r, side.forward, .zero)
                    mesh.vertex(q, side.forward, .zero)
                    mesh.triangle(first, first + 1, first + 2)
                }
            }
            mesh.clad(.tealBoards, metres: [6, 3]) { mesh in
                mesh.box(base.moved(0, 0.70, 0.9), size: [6.0, 1.1, 0.5])
                mesh.box(base.moved(0, 1.5, -2.9), size: [7.0, 2.7, 0.2])
            }
            mesh.coat(.teak) { mesh in
                mesh.box(base.moved(0, 1.29, 1.0), size: [6.4, 0.08, 0.8], base: true)
                for y: Float in [1.42, 1.97] { mesh.box(base.moved(0, y, -2.72), size: [6.4, 0.05, 0.28], base: true) }
            }
            for shelf in 0..<2 {
                for bottle in 0..<16 {
                    mesh.coat([.green, .amber, .teal, .red, .bone][dice.pick(5)]) { $0.lathe(base.moved(-3 + Float(bottle) * 0.4, 1.45 + Float(shelf) * 0.55, -2.7), profile: [[0.05, 0], [0.05, 0.2], [0.02, 0.3]], sides: 5) }
                }
            }
            for stool in 0..<5 {
                let seat = base.moved(-2.4 + Float(stool) * 1.2, 0.15, 1.95)
                mesh.coat(.dark) { $0.tube(seat.point(0, 0, 0), seat.point(0, 0.74, 0), radius: 0.03, sides: 5) }
                mesh.coat(.red) { $0.lathe(seat, profile: [[0.19, 0.74], [0.20, 0.80], [0.02, 0.82]], sides: 8) }
            }
            for (from, to) in [(base.point(-6.8, 2.9, 4.6), base.point(6.8, 2.9, 4.6)), (base.point(-6.8, 2.9, 4.6), base.point(-11, 3.2, 9)), (base.point(6.8, 2.9, 4.6), base.point(11, 3.2, 9)), (base.point(-11, 3.2, 9), base.point(11, 3.2, 9))] {
                let count = Int(simd_distance(from, to) / 0.9)
                func at(_ index: Int) -> SIMD3<Float> {
                    let t = Float(index) / Float(count)
                    return from + (to - from) * t - [0, sin(t * .pi) * 0.5, 0]
                }
                for index in 0..<count {
                    mesh.coat(.dark) { $0.tube(at(index), at(index + 1), radius: 0.010, sides: 3) }
                    mesh.coat(.lantern) { $0.lathe(RaceFrame(origin: at(index) - [0, 0.17, 0]), profile: [[0.01, 0], [0.075, 0.07], [0.02, 0.17]], sides: 6) }
                }
            }
            for x: Float in [-11, 11] { mesh.coat(.walnut) { $0.tube(base.point(x, -2.4, 9), base.point(x, 3.4, 9), radius: 0.06, sides: 5) } }
            for (index, x) in [Float(-6.9), -7.5, -8.1].enumerated() {
                let board = base.moved(x - 0.6, 1.0, 2.6 - Float(index) * 0.5).turned(0.3).tipped(-0.20)
                mesh.coat([.yellow, .teal, .white][index]) { mesh in
                    for way: Float in [1, -1] {
                        mesh.patch(columns: 8, rows: 1) { column, row in
                            let t = Float(column) / 8, half = 0.29 * sin(min(1, t * 1.1 + 0.05) * .pi)
                            return (board.point((row == 0 ? half : -half) * way, t * 2.3 - 1.0, 0.03 * way), .zero)
                        }
                    }
                }
            }
        }
        folk([10], at: base.moved(-1.8, 0.15, 2.0), seed: 1)
        folk([10], at: base.moved(0.8, 0.15, 2.1), seed: 2)
        folk([5], at: base.moved(3.6, 0.15, 3.2), seed: 3)
        folk([12], at: base.moved(-4.4, 0.15, 3.0), seed: 4)
        folk([2, 3], at: base.moved(5.6, 0.15, 3.8), seed: 5)
        for (index, place) in [(Float(-6), Float(7.4)), (-2.4, 8.2), (2.2, 7.6), (6.2, 8.4)].enumerated() {
            let foot = base.point(place.0, 0, place.1)
            cafe(at: RaceFrame(origin: SIMD3(foot.x, Float(ground.height(at: SIMD2(Double(foot.x), Double(foot.z)))), foot.z), yaw: Float(index)), seed: 820 + index)
        }
        shade.prism(spot, size: SIMD2(14, 10), yaw: atan2(base.forward.x, base.forward.z), height: 6, base: 0.4, strength: 0.8)
        featureCount += 1
    }

    func volleyball(at along: Double, lateral: Double) {
        let track = lane.frame(at: along), spot = track.plan(lateral)
        let base = RaceFrame(origin: onGround(spot, ground, height: 0), yaw: atan2(Float(track.forward.x), Float(track.forward.y)))
        trim(at: spot, reach: .distant) { mesh in
            mesh.coat(.teak) { mesh in
                for x: Float in [-4.6, 4.6] { mesh.tube(base.point(x, -0.5, 0), base.point(x, 2.6, 0), radius: 0.07, sides: 6) }
            }
            for row in 0..<4 { mesh.coat(.linen) { $0.tube(base.point(-4.6, 1.6 + Float(row) * 0.29, 0), base.point(4.6, 1.6 + Float(row) * 0.29, 0), radius: row % 3 == 0 ? 0.035 : 0.012, sides: 3) } }
            for column in 1..<23 { mesh.coat(.linen) { $0.tube(base.point(-4.6 + Float(column) * 0.4, 1.6, 0), base.point(-4.6 + Float(column) * 0.4, 2.47, 0), radius: 0.010, sides: 3) } }
        }
    }

    func catamaran(at along: Double, lateral: Double, seed: Int) {
        let track = lane.frame(at: along), spot = track.plan(lateral), cell = [RaceCoastCell.redStripe, .blueStripe, .yellowStripe, .navyStripe][seed % 4]
        let base = RaceFrame(origin: onGround(spot, ground, height: 0.25), yaw: atan2(Float(track.right.x), Float(track.right.y)) + Float(seed % 3) * 0.12)
        trim(at: spot, reach: .distant) { mesh in
            for x: Float in [-1.1, 1.1] {
                mesh.coat(.enamel, tone: .snow) { mesh in
                    mesh.tube(base.point(x, 0.1, -2.2), base.point(x, 0.16, 1.4), radius: 0.24, tip: 0.24, sides: 8)
                    mesh.tube(base.point(x, 0.16, 1.4), base.point(x, 0.42, 2.7), radius: 0.24, tip: 0.05, sides: 8)
                }
            }
            mesh.coat(.dark) { $0.box(base.moved(0, 0.36, -0.4), size: [2.2, 0.05, 2.2], base: true) }
            mesh.coat(.chrome) { $0.tube(base.point(0, 0.4, 0.8), base.point(0, 7.6, 0.5), radius: 0.05, sides: 5) }
            for row in 0..<5 {
                let t0 = Float(row) / 5, t1 = Float(row + 1) / 5
                func at(_ t: Float, _ u: Float) -> SIMD3<Float> { base.point(sin(u * 3) * 0.3 * (1 - t), 1.0 + t * 6.4, 0.75 - t * 0.24 - u * 2.7 * pow(1 - t, 0.8)) }
                mesh.cloth(at(t0, 0), at(t0, 1), at(t1, 1), at(t1, 0), tile: cell.part(0, 1, t0, t1))
            }
        }
        shade.cast(.sign, at: spot, width: 1.6, height: 7, strength: 0.6)
        featureCount += 1
    }

    func lifeguardTower(at along: Double, lateral: Double) {
        let track = lane.frame(at: along), spot = track.plan(lateral)
        let base = RaceFrame(origin: onGround(spot, ground, height: 0), yaw: atan2(Float(track.right.x), Float(track.right.y)))
        trim(at: spot, reach: .distant) { mesh in
            mesh.coat(.white) { mesh in
                for x: Float in [-1.2, 1.2] { for z: Float in [-1.0, 1.0] { mesh.tube(base.point(x * 1.25, -0.6, z * 1.25), base.point(x, 2.4, z), radius: 0.08, sides: 6) } }
                mesh.box(base.moved(0, 2.42, 0.3), size: [3.0, 0.12, 3.4], base: true)
                for x: Float in [-1.45, 1.45] { mesh.tube(base.point(x, 3.35, -1.4), base.point(x, 3.35, 2.0), radius: 0.035, sides: 4) }
                mesh.tube(base.point(-1.45, 3.35, 2.0), base.point(1.45, 3.35, 2.0), radius: 0.035, sides: 4)
            }
            mesh.clad(.whiteBoards, metres: [3, 3]) { $0.box(base.moved(0, 3.4, -0.5), size: [2.4, 1.9, 1.9]) }
            mesh.coat(.glass) { $0.box(base.moved(0, 3.7, 0.47), size: [1.7, 0.8, 0.04]) }
            mesh.coat(.red) { mesh in
                mesh.box(base.moved(0, 4.45, -0.35).tipped(0.10), size: [3.1, 0.12, 2.9], base: true)
                mesh.box(base.moved(0, 2.75, 0.47), size: [1.8, 0.35, 0.05])
            }
            mesh.coat(.teak) { mesh in
                for step in 0..<7 { mesh.box(base.moved(0, 0.2 + Float(step) * 0.32, 3.6 - Float(step) * 0.26), size: [0.9, 0.05, 0.2], base: true) }
            }
        }
        shade.prism(spot, size: SIMD2(3, 3), yaw: 0, height: 4.4, base: 2.2, strength: 0.8)
        featureCount += 1
    }

    func footbridge(at along: Double) {
        let track = lane.frame(at: along), frame = track.local(0, 0), deck: Float = 6.4, reach: Float = 13.2
        trim(along: along, reach: .distant) { mesh in
            func arc(_ x: Float) -> Float { deck + 0.75 * (1 - (x / reach) * (x / reach)) }
            let parts = 14
            for part in 0..<parts {
                let x0 = -reach + 2 * reach * Float(part) / Float(parts), x1 = -reach + 2 * reach * Float(part + 1) / Float(parts)
                for (z, way) in [(Float(-1.5), Float(-1)), (1.5, 1)] {
                    let a = frame.point(x0, arc(x0), z), b = frame.point(x1, arc(x1), z)
                    let p = way > 0 ? a : b, q = way > 0 ? b : a
                    mesh.coat(.enamel, tone: .snow) { mesh in
                        mesh.quad(p - [0, 0.62, 0], q - [0, 0.62, 0], q + [0, 0.05, 0], p + [0, 0.05, 0])
                        mesh.quad(q - [0, 0.62, 0], p - [0, 0.62, 0], p + [0, 0.05, 0], q + [0, 0.05, 0])
                        mesh.tube(a + [0, 1.15, 0], b + [0, 1.15, 0], radius: 0.045, sides: 5)
                        mesh.tube(a, a + [0, 1.15, 0], radius: 0.035, sides: 4)
                    }
                    mesh.coat(.steel) { mesh in
                        for y: Float in [0.35, 0.62, 0.89] { mesh.tube(a + [0, y, 0], b + [0, y, 0], radius: 0.012, sides: 3) }
                    }
                }
                mesh.clad(.decking, metres: [6, 3]) { $0.quad(frame.point(x1, arc(x1), -1.5), frame.point(x0, arc(x0), -1.5), frame.point(x0, arc(x0), 1.5), frame.point(x1, arc(x1), 1.5), tile: RaceTile(low: .zero, high: [2, 3])) }
                mesh.coat(.graphite, light: 0.55) { $0.quad(frame.point(x0, arc(x0) - 0.62, -1.5), frame.point(x1, arc(x1) - 0.62, -1.5), frame.point(x1, arc(x1) - 0.62, 1.5), frame.point(x0, arc(x0) - 0.62, 1.5)) }
            }
            for part in stride(from: 1, to: parts, by: 2) {
                let x = -reach + 2 * reach * Float(part) / Float(parts)
                mesh.coat(.dark, light: 0.6) { $0.box(frame.moved(x, arc(x) - 0.30, 0), size: [0.05, 0.62, 3.06], base: true) }
                for way: Float in [-1, 1] {
                    let pot = frame.moved(x + 0.9, arc(x) + 0.62, way * 1.72)
                    mesh.coat(.terracotta) { $0.box(pot, size: [1.5, 0.30, 0.30], bevel: 0.03, base: true) }
                }
            }
            for side: Float in [-1, 1] {
                let tower = frame.moved(side * (reach + 1.2), 0, 0)
                mesh.clad(.rubble, metres: [6, 3], light: 0.78) { mesh in
                    for level in 0..<3 { mesh.box(tower.moved(0, Float(level) * 2.6 + 0.4 - 0.05, 0), size: [2.6, 2.62, 4.2]) }
                    mesh.box(tower.moved(0, -2.6, 0), size: [2.8, 3.6, 4.4])
                }
                mesh.coat(.stone, light: 0.85) { mesh in
                    for y: Float in [1.55, 7.0] { mesh.box(tower.moved(0, y, 0), size: [2.95, 0.26, 4.55], bevel: 0.04, base: true) }
                    for x: Float in [-1.25, 1.25] { for z: Float in [-2.05, 2.05] { mesh.box(tower.moved(x, 3.2, z), size: [0.34, 7.2, 0.34]) } }
                }
                let count = 18
                for step in 0..<count {
                    let y = 6.9 - Float(step + 1) * 6.7 / Float(count), z = 2.45 + Float(step) * 0.40
                    mesh.coat(.stone, light: 0.80) { $0.box(tower.moved(0, y, z), size: [2.1, 0.12, 0.44], base: true) }
                    mesh.coat(.plaster, light: 0.55) { $0.box(tower.moved(0, y - 0.24, z + 0.18), size: [2.1, 0.40, 0.06], base: true) }
                }
                for way: Float in [-1, 1] {
                    let high = tower.point(way * 1.12, 6.7, 2.2), low = tower.point(way * 1.12, 0.0, 2.45 + Float(count) * 0.40)
                    mesh.coat(.enamel, tone: .snow, light: 0.85) { mesh in
                        for shift: Float in [0.07, -0.07] {
                            let s = tower.right * shift, foot = SIMD3<Float>(0, -0.46, 0), lip = SIMD3<Float>(0, 0.10, 0)
                            mesh.quad(low + s + foot, high + s + foot, high + s + lip, low + s + lip)
                            mesh.quad(high + s + foot, low + s + foot, low + s + lip, high + s + lip)
                        }
                        mesh.tube(low + [0, 1.05, 0], high + [0, 1.05, 0], radius: 0.045, sides: 5)
                        for bar in 0...9 {
                            let p = low + (high - low) * (Float(bar) / 9)
                            mesh.tube(p, p + [0, 1.05, 0], radius: 0.028, sides: 4)
                        }
                    }
                    mesh.coat(.steel) { mesh in for y: Float in [0.40, 0.72] { mesh.tube(low + [0, y, 0], high + [0, y, 0], radius: 0.012, sides: 3) } }
                }
                mesh.clad(.rubble, metres: [6, 3], light: 0.7) { $0.box(tower.moved(0, 1.0, 6.3), size: [2.0, 4.4, 0.7]) }
                mesh.coat(.dark) { mesh in
                    for z: Float in [-1.9, 1.9] { mesh.lathe(tower.moved(0, 7.1, z), profile: [[0.09, 0], [0.05, 0.2], [0.04, 1.7], [0.10, 1.8]], sides: 6) }
                }
                mesh.coat(.lantern) { mesh in
                    for z: Float in [-1.9, 1.9] { mesh.lathe(tower.moved(0, 8.9, z), profile: [[0.02, 0], [0.17, 0.1], [0.17, 0.28], [0.02, 0.4]], sides: 8) }
                }
            }
        }
        for (index, x) in [Float(-8.6), -6.9, 6.4, 8.8].enumerated() {
            let rise = deck + 0.75 * (1 - (x / reach) * (x / reach))
            for way: Float in [-1, 1] where index % 2 == 0 || way < 0 { folk([[10], [10], [2], [3]][index], at: frame.moved(x, rise + 0.02, way * 1.1).turned(way < 0 ? .pi : 0), seed: index) }
        }
        for part in 0..<7 {
            let x = -reach + 2 * reach * (Float(part) * 2 + 1) / 14 + 0.9, rise = deck + 0.75 * (1 - (x / reach) * (x / reach))
            for way: Float in [-1, 1] {
                draw(floraFinish(), along: along, reach: .distant) { mesh in
                    for index in 0..<3 { mesh.leafCard(frame.point(x - 0.5 + Float(index) * 0.5, rise + 0.72 - Float(index % 2) * 0.16, way * 1.84), right: frame.right * 0.95, up: [0, 0.85, 0], normal: frame.forward * way + [0, 0.6, 0], tile: part % 2 == 0 ? RaceCoastPlant.bougainvillea.tile : RaceCoastPlant.oleander.tile, sway: 0.2, light: 0.95) }
                }
            }
        }
        for (z, turn) in [(Float(-1.62), Float.pi), (1.62, 0)] {
            draw(printFinish(), along: along, reach: .distant) { mesh in
                let strip = RacePrint.stripDark.tile
                mesh.panel(frame.moved(0, 6.72, z).turned(turn), width: 8.6, height: 1.05, tile: RaceTile(low: strip.low, high: [(strip.low.x + strip.high.x) / 2, strip.high.y]))
            }
        }
        shade.prism(track.position, size: SIMD2(28, 3), yaw: atan2(frame.forward.x, frame.forward.z), height: 8, base: 6, strength: 0.85)
        featureCount += 1
    }
}

enum RaceCoastHull {
    static func build(_ mesh: inout RaceKitMesh, length: Float, beam: Float, height: Float, tone: RaceCoastTone, stripe: RaceCoastSwatch, deck: RaceCoastSwatch) {
        let stations = 10
        func rib(_ t: Float) -> (half: Float, sheer: Float, keel: Float, z: Float) {
            let bow = max(0, (t - 0.45) / 0.55)
            return (max(0.03, beam / 2 * (1 - pow(bow, 2.3)) * (0.82 + 0.18 * min(1, t * 3.4))), height * (1 + 0.30 * bow * bow), -0.42 * height * (1 - bow * 0.8), (t - 0.5) * length)
        }
        for side: Float in [-1, 1] {
            for station in 0..<stations {
                let a = rib(Float(station) / Float(stations)), b = rib(Float(station + 1) / Float(stations))
                func ring(_ r: (half: Float, sheer: Float, keel: Float, z: Float)) -> [SIMD3<Float>] {
                    let rake: Float = r.half < beam * 0.1 ? 0.35 : 0
                    return [[0.02 * side, r.keel, r.z - rake], [r.half * 0.78 * side, r.keel * 0.2 + 0.05, r.z - rake * 0.5], [r.half * 0.95 * side, r.sheer * 0.62, r.z], [r.half * side, r.sheer * 0.80, r.z], [r.half * side, r.sheer, r.z]]
                }
                let p = ring(a), q = ring(b)
                for level in 0..<4 {
                    mesh.coat(level == 2 ? stripe : .satin, tone: tone, light: level == 0 ? 0.7 : 1) {
                        if side > 0 { $0.quad(q[level], p[level], p[level + 1], q[level + 1]) } else { $0.quad(p[level], q[level], q[level + 1], p[level + 1]) }
                    }
                }
                mesh.coat(.white) {
                    let lip = SIMD3<Float>(side * 0.05, 0.05, 0)
                    if side > 0 { $0.quad(q[4] + lip, p[4] + lip, p[4] - [0.10, -0.05, 0], q[4] - [0.10, -0.05, 0], normal: [0, 1, 0]) } else { $0.quad(p[4] + lip, q[4] + lip, q[4] + [0.10, 0.05, 0], p[4] + [0.10, 0.05, 0], normal: [0, 1, 0]) }
                }
                if side > 0 {
                    mesh.coat(deck, light: 0.9) { $0.quad([-a.half, a.sheer - 0.08, a.z], [a.half, a.sheer - 0.08, a.z], [b.half, b.sheer - 0.08, b.z], [-b.half, b.sheer - 0.08, b.z], normal: [0, 1, 0]) }
                }
            }
        }
        let stern = rib(0)
        mesh.coat(.satin, tone: tone) { $0.quad([stern.half, stern.keel * 0.2, stern.z], [-stern.half, stern.keel * 0.2, stern.z], [-stern.half, stern.sheer, stern.z], [stern.half, stern.sheer, stern.z]) }
    }
}
