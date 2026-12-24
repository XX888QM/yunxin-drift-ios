import RealityKit
import simd

extension RaceDockyard {
    static let near = RaceReach(near: 0, far: 230)

    private func tyres(_ base: RaceFrame, _ axles: [Float], track: Float, radius: Float, twin: Bool = false, reach: RaceReach) {
        paint(.rubber, at: base.origin, reach: reach) { mesh in
            for z in axles { for x: Float in [-track / 2, track / 2] { mesh.wheel(base.point(x * (twin ? 0.93 : 1), radius, z), axis: base.right, radius: radius, width: twin ? 0.62 : 0.32, sides: 16) } }
        }
        paint(.galvanised, at: base.origin, reach: reach) { mesh in
            for z in axles {
                for side: Float in [-1, 1] {
                    let hub = base.moved(side * (track / 2 * (twin ? 0.93 : 1) + (twin ? 0.315 : 0.165)), radius, z).turned(side * .pi / 2)
                    mesh.lathe(RaceFrame(origin: hub.origin, right: hub.right, up: hub.forward, forward: -hub.up), profile: [[radius * 0.56, 0], [radius * 0.5, -0.06], [radius * 0.22, -0.02], [0, 0.04]], sides: 12)
                }
            }
        }
    }

    func forklift(_ base: RaceFrame, load: Bool = true, paint skin: RaceDockPaint = .yellow, free: Bool = false) {
        guard free || claim(base.moved(0, 0, 0.3), [1.4, 3.6]) else { return }
        let spot = base.origin, reach = RaceReach.close
        paint(skin, at: spot, reach: reach) { mesh in
            mesh.extrude(base, outline: [[0.62, 0.30], [0.62, 0.78], [0.10, 0.80], [-0.16, 1.02], [-1.18, 1.24], [-1.46, 1.06], [-1.50, 0.52], [-1.36, 0.30]], width: 1.16, bevel: 0.08)
        }
        paint(.dark, at: spot, reach: reach) { mesh in
            for x: Float in [-0.5, 0.5] {
                mesh.bar(base.point(x, 1.0, 0.45), base.point(x * 0.92, 2.12, 0.1), 0.07, 0.07)
                mesh.bar(base.point(x, 1.2, -1.15), base.point(x * 0.92, 2.12, -0.95), 0.07, 0.07)
                mesh.bar(base.point(x * 0.62, 0.12, 0.78), base.point(x * 0.62, 3.1, 0.70), 0.10, 0.16)
            }
            mesh.box(base.moved(0, 2.14, -0.42), size: [1.04, 0.06, 1.2], base: true)
            mesh.box(base.moved(0, 1.22, -0.55), size: [0.5, 0.5, 0.12])
            mesh.box(base.moved(0, 1.05, -0.35), size: [0.52, 0.14, 0.5])
            for x: Float in [-0.24, 0.24] { mesh.box(base.moved(x, 0.62, 1.35), size: [0.12, 0.05, 1.15], base: true) }
            for y: Float in [0.75, 1.15] { mesh.box(base.moved(0, y, 0.84), size: [0.95, 0.10, 0.06], base: true) }
        }
        tyres(base, [0.55, -0.95], track: 1.02, radius: 0.32, reach: reach)
        if load { pallet(base.moved(0, 0.66, 1.42), kind: 1, reach: reach, carried: true) }
        paint(.amber, at: spot, reach: reach) { $0.box(base.moved(0, 2.26, -0.85), size: [0.14, 0.18, 0.14]) }
        paint(.coolLens, at: spot, reach: reach) { mesh in for x: Float in [-0.42, 0.42] { mesh.box(base.moved(x, 2.02, 0.2), size: [0.14, 0.10, 0.06]) } }
        stage.shade.contact(SIMD2(Double(spot.x), Double(spot.z)), radius: 1.9, strength: 0.7)
        stage.featureCount += 1
    }

    func pallet(_ base: RaceFrame, kind: Int, reach: RaceReach = .close, carried: Bool = false) {
        guard carried || claim(base, [1.2, 1.05]) else { return }
        paint(.wood, at: base.origin, reach: reach) { mesh in
            for x: Float in [-0.5, 0, 0.5] { mesh.box(base.moved(x, 0.05, 0), size: [0.1, 0.1, 1.0]) }
            mesh.box(base.moved(0, 0.125, 0), size: [1.18, 0.04, 1.0], base: true)
        }
        switch kind % 4 {
        case 0:
            paint(.wood, at: base.origin, reach: reach) { mesh in for level in 0..<5 { mesh.box(base.moved(0, 0.24 + Float(level) * 0.2, 0), size: [1.14, 0.17, 0.98], bevel: 0.02) } }
        case 1:
            paint(.cream, at: base.origin, reach: reach) { mesh in
                for level in 0..<3 { for x: Float in [-0.29, 0.29] { for z: Float in [-0.25, 0.25] { mesh.box(base.moved(x, 0.36 + Float(level) * 0.43, z), size: [0.55, 0.41, 0.48], bevel: 0.02) } } }
            }
        case 2:
            paint(.blue, at: base.origin, reach: reach) { mesh in
                for x: Float in [-0.29, 0.29] { for z: Float in [-0.25, 0.25] { mesh.lathe(base.moved(x, 0.15, z), profile: [[0.27, 0], [0.285, 0.28], [0.27, 0.30], [0.285, 0.58], [0.27, 0.86], [0, 0.85]], sides: 12) } }
            }
        default:
            paint(.tarp, at: base.origin, reach: reach) { $0.box(base.moved(0, 0.75, 0), size: [1.2, 1.2, 1.04], bevel: 0.12) }
        }
    }

    func tractor(_ base: RaceFrame, livery: Int?, paint skin: RaceDockPaint = .white, lights: Bool = true) {
        guard claim(base.moved(0, 0, 1), [2.7, 15.8]) else { return }
        let spot = base.origin, reach = RaceDockyard.near, cab = base.moved(0, 0, 7.35)
        func pane(_ mesh: inout RaceKitMesh, _ side: Float, _ corners: [SIMD2<Float>], _ out: Float) {
            let points = corners.map { cab.point(side * out, $0.y, $0.x) }
            if side > 0 { mesh.quad(points[1], points[0], points[3], points[2]) } else { mesh.quad(points[0], points[1], points[2], points[3]) }
        }
        paint(skin, at: spot, reach: reach) { mesh in
            mesh.extrude(cab, outline: [[1.20, 0.78], [1.30, 1.42], [1.12, 2.52], [0.72, 2.92], [-0.86, 2.98], [-1.02, 2.84], [-1.02, 0.95], [-0.60, 0.95], [-0.46, 1.16], [0.62, 1.16], [0.76, 0.78]], width: 2.38, bevel: 0.10)
            mesh.extrude(cab.moved(0, 2.94, -0.35), outline: [[0.80, 0.0], [0.42, 0.30], [-0.62, 0.62], [-0.68, 0.0]], width: 2.1, bevel: 0.14)
            mesh.box(cab.moved(0, 0.62, 1.16), size: [2.44, 0.40, 0.34], bevel: 0.07, base: true)
        }
        paint(.glass, at: spot, reach: reach) { mesh in
            mesh.quad(cab.point(-1.02, 1.56, 1.29), cab.point(1.02, 1.56, 1.29), cab.point(0.98, 2.44, 1.145), cab.point(-0.98, 2.44, 1.145))
            for side: Float in [-1, 1] { pane(&mesh, side, [[-0.42, 1.66], [0.98, 1.60], [0.80, 2.42], [-0.42, 2.46]], 1.196) }
        }
        paint(.dark, at: spot, reach: reach) { mesh in
            for level in 0..<4 { mesh.box(cab.moved(0, 0.93 + Float(level) * 0.12, 1.255), size: [1.5, 0.07, 0.06], base: true) }
            mesh.box(cab.moved(0, 0.60, 1.345), size: [1.3, 0.16, 0.02], base: true)
            for side: Float in [-1, 1] {
                mesh.box(cab.moved(side * 1.32, 2.05, 1.16), size: [0.20, 0.52, 0.10], bevel: 0.03, base: true)
                mesh.bar(cab.point(side * 1.12, 2.34, 1.02), cab.point(side * 1.34, 2.30, 1.16), 0.04, 0.04)
                mesh.box(cab.moved(side * 1.196, 1.28, -0.44), size: [0.01, 1.9, 0.02])
                mesh.box(cab.moved(side * 1.10, 0.60, -0.72), size: [0.24, 0.42, 0.5], bevel: 0.04, base: true)
                mesh.bar(base.point(side * 0.44, 0.98, -6.5), base.point(side * 0.44, 0.98, 7.9), 0.17, 0.34)
                mesh.tube(base.point(side * 0.92, 0.72, 5.1), base.point(side * 0.92, 0.72, 6.1), radius: 0.30, sides: 12, capped: true)
                for z: Float in [4.75, -3.2, -4.5, -5.8] { mesh.box(base.moved(side * 0.98, 1.08, z), size: [0.62, 0.05, 1.16], base: true) }
                mesh.bar(base.point(side * 0.8, 0.1, 2.6), base.point(side * 0.8, 1.0, 2.6), 0.14, 0.14)
            }
            for z: Float in [-6.1, -3.4, 0, 3.4, 5.3] { mesh.box(base.moved(0, 1.14, z), size: [2.42, 0.16, 0.24], base: true) }
            mesh.box(base.moved(0, 0.74, -6.62), size: [2.3, 0.14, 0.10], base: true)
        }
        paint(.galvanised, at: spot, reach: reach) { mesh in
            mesh.tube(cab.point(-0.98, 1.2, -1.2), cab.point(-0.98, 3.35, -1.2), radius: 0.085, sides: 10, capped: true)
            mesh.tube(cab.point(0.98, 1.2, -1.2), cab.point(0.98, 3.35, -1.2), radius: 0.085, sides: 10, capped: true)
        }
        tyres(base, [8.12, 4.75, -3.2, -4.5, -5.8], track: 2.14, radius: 0.50, twin: true, reach: reach)
        if let livery { crate(base.moved(0, 1.225, -0.55), livery: livery, long: true) }
        if lights {
            paint(.warmLens, at: spot, reach: reach) { mesh in for x: Float in [-0.92, 0.92] { mesh.box(cab.moved(x, 1.06, 1.27), size: [0.42, 0.20, 0.05]) } }
        } else {
            paint(.glass, at: spot, reach: reach) { mesh in for x: Float in [-0.92, 0.92] { mesh.box(cab.moved(x, 1.06, 1.27), size: [0.42, 0.20, 0.05]) } }
        }
        paint(.beacon, at: spot, reach: reach) { mesh in for x: Float in [-0.95, 0.95] { mesh.box(base.moved(x, 0.92, -6.68), size: [0.36, 0.12, 0.03]) } }
        paint(.amber, at: spot, reach: reach) { mesh in
            mesh.box(cab.moved(0, 3.05, 0.42), size: [1.1, 0.12, 0.16])
            for z: Float in [-5, -1.5, 2, 4.2] { for x: Float in [-1.23, 1.23] { mesh.box(base.moved(x, 1.13, z), size: [0.02, 0.08, 0.14]) } }
        }
        if lights {
            for x: Float in [-0.95, 0.95] { beam(from: base.point(x, 1.08, 8.7), to: base.point(x * 1.4, 0.2, 17), radius: 1.5) }
            stage.shade.glow(SIMD2(Double(base.point(0, 0, 13.5).x), Double(base.point(0, 0, 13.5).z)), radius: 4.6, strength: 0.8)
        }
        let yaw = atan2(base.forward.x, base.forward.z), centre = base.point(0, 0, 1)
        stage.shade.prism(SIMD2(Double(centre.x), Double(centre.z)), size: SIMD2(2.5, 15.2), yaw: yaw, height: 3.4, strength: 0.75)
        stage.featureCount += 1
    }

    func stacker(_ base: RaceFrame, livery: Int?) {
        guard claim(base.moved(0, 0, -0.8), [3.6, 9]), claim(base.moved(0.2, 0, 7.1), [12.4, 2.6]) else { return }
        let spot = base.origin, reach = RaceDockyard.near
        func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { base.point(x, y, z) }
        paint(.crane, at: spot, reach: reach) { mesh in
            mesh.extrude(base, outline: [[3.3, 1.25], [3.3, 1.75], [2.7, 2.15], [-2.4, 2.35], [-3.2, 3.05], [-4.7, 3.05], [-5.05, 2.55], [-5.0, 1.45], [-4.4, 1.15], [-2.0, 1.15]], width: 2.35, bevel: 0.14)
            mesh.extrude(base, outline: [[-2.9, 1.35], [-2.9, 2.85], [-3.3, 3.12], [-4.72, 3.12], [-5.12, 2.6], [-5.08, 1.4]], width: 3.3, bevel: 0.24)
            for side: Float in [-1, 1] { mesh.extrude(base.moved(side * 1.5, 0, 0), outline: [[3.5, 1.7], [3.2, 2.02], [1.7, 2.02], [1.35, 1.7], [1.5, 1.62], [3.35, 1.62]], width: 0.95, bevel: 0.05) }
            mesh.bar(p(0.9, 2.6, -2.9), p(0.5, 6.4, 5.2), 0.8, 0.95, pieces: 3)
        }
        paint(.dark, at: spot, reach: reach) { mesh in
            mesh.bar(p(0.5, 6.35, 5.0), p(0.4, 7.2, 7.0), 0.6, 0.72)
            mesh.bar(p(0.9, 1.9, 1.8), p(0.65, 4.9, 1.9), 0.26, 0.26)
            mesh.box(base.moved(0.4, 6.6, 7.1), size: [1.2, 0.9, 1.2], bevel: 0.05, base: true)
        }
        paint(.yellow, at: spot, reach: reach) { mesh in
            mesh.box(base.moved(0.2, 5.95, 7.1), size: [12.1, 0.42, 0.8], base: true)
            for x: Float in [-5.8, 6.2] { mesh.box(base.moved(x, 5.75, 7.1), size: [0.4, 0.5, 2.4], base: true) }
        }
        if let livery { crate(base.moved(0.2, 2.95, 7.1).turned(.pi / 2), livery: livery, long: true) }
        paint(.white, at: spot, reach: reach) { mesh in
            mesh.box(base.moved(-0.55, 2.9, 0.1), size: [1.5, 0.6, 1.9], bevel: 0.05, base: true)
            mesh.box(base.moved(-0.55, 4.62, 0.1), size: [1.55, 0.12, 2.0], base: true)
            for x: Float in [-1.26, 0.16] { for z: Float in [-0.8, 1.0] { mesh.bar(p(x, 3.1, z), p(x, 4.6, z), 0.09, 0.09) } }
        }
        paint(.glass, at: spot, reach: reach) { $0.box(base.moved(-0.55, 3.85, 0.1), size: [1.38, 1.4, 1.75]) }
        tyres(base, [2.4], track: 3.4, radius: 0.88, twin: true, reach: reach)
        tyres(base, [-3.2], track: 2.6, radius: 0.88, reach: reach)
        paint(.amber, at: spot, reach: reach) { $0.box(base.moved(-0.55, 4.8, -0.5), size: [0.25, 0.24, 0.25]) }
        paint(.warmLens, at: spot, reach: reach) { mesh in for x: Float in [-1.0, -0.1] { mesh.box(base.moved(x, 4.5, 1.12), size: [0.26, 0.16, 0.05]) } }
        beam(from: p(-0.5, 4.4, 1.2), to: p(-0.5, 0.2, 9), radius: 2.4)
        stage.shade.contact(SIMD2(Double(spot.x), Double(spot.z)), radius: 5, strength: 0.65)
        stage.shade.glow(SIMD2(Double(p(0, 0, 7).x), Double(p(0, 0, 7).z)), radius: 6, strength: 0.6)
        stage.featureCount += 1
    }

    func locomotive(_ base: RaceFrame) {
        let spot = base.origin
        paint(.orange, at: spot) { mesh in
            mesh.box(base.moved(0, 2.75, -2.6), size: [2.05, 2.3, 10.8], bevel: 0.14, base: true)
            mesh.box(base.moved(0, 1.95, 4.5), size: [2.94, 0.9, 3.2], bevel: 0.06, base: true)
            mesh.box(base.moved(0, 3.72, 4.5), size: [2.94, 0.34, 3.2], bevel: 0.06, base: true)
            for x: Float in [-1.40, 1.40] { for z: Float in [2.98, 4.5, 6.02] { mesh.box(base.moved(x, 2.95, z), size: [0.14, 1.3, 0.16]) } }
            for z: Float in [2.98, 6.02] { mesh.box(base.moved(0, 2.95, z), size: [0.16, 1.3, 0.14]) }
            mesh.box(base.moved(0, 2.25, 7.4), size: [2.1, 1.5, 2.6], bevel: 0.18, base: true)
        }
        paint(.white, at: spot) { mesh in
            mesh.box(base.moved(0, 2.72, -2.6), size: [2.08, 0.34, 10.7])
            mesh.box(base.moved(0, 3.98, 4.5), size: [3.14, 0.16, 3.5], bevel: 0.03, base: true)
        }
        paint(.cabinGlow, at: spot) { $0.box(base.moved(0, 2.95, 4.5), size: [2.5, 1.2, 2.7]) }
        paint(.dark, at: spot) { mesh in
            mesh.box(base.moved(0, 1.3, 0), size: [2.95, 0.42, 18.4], bevel: 0.05, base: true)
            mesh.box(base.moved(0, 0.82, 0), size: [2.5, 0.72, 4.4], bevel: 0.12, base: true)
            mesh.box(base.moved(0.35, 2.75, 4.3), size: [0.62, 1.0, 0.5], bevel: 0.1)
            for z: Float in [-5.8, 5.8] {
                for x: Float in [-1.06, 1.06] { mesh.box(base.moved(x, 0.70, z), size: [0.16, 0.42, 4.0], bevel: 0.04, base: true) }
                for step: Float in [-1.2, 0, 1.2] { for x: Float in [-1.12, 1.12] { mesh.box(base.moved(x, 0.52, z + step), size: [0.16, 0.40, 0.40], bevel: 0.05, base: true) } }
            }
            for z in stride(from: Float(-7.4), through: 1.8, by: 1.84) {
                for side: Float in [-1, 1] {
                    mesh.box(base.moved(side * 1.03, 3.32, z), size: [0.03, 0.72, 1.5])
                    mesh.box(base.moved(side * 1.03, 2.02, z), size: [0.03, 0.74, 1.4])
                }
            }
            for z: Float in [-6.4, -4.2, -2.0] { mesh.lathe(base.moved(0, 3.88, z), profile: [[0.82, 0], [0.82, 0.18], [0.3, 0.24], [0, 0.24]], sides: 16) }
            mesh.box(base.moved(0, 4.0, 0.6), size: [0.5, 0.5, 0.9], bevel: 0.05)
            for z: Float in [-9.3, 9.3] { mesh.box(base.moved(0, 0.95, z), size: [0.4, 0.4, 0.7], base: true) }
        }
        paint(.galvanised, at: spot) { mesh in
            for z in stride(from: Float(-7.4), through: 1.8, by: 1.84) { for side: Float in [-1, 1] { for y in 0..<5 { mesh.box(base.moved(side * 1.055, 3.04 + Float(y) * 0.14, z), size: [0.03, 0.05, 1.44], base: true) } } }
            for side: Float in [-1, 1] {
                for y: Float in [2.0, 2.5] { mesh.tube(base.point(side * 1.42, y, -9.0), base.point(side * 1.42, y, 2.8), radius: 0.028, sides: 5) }
                for z in stride(from: Float(-9.0), through: 2.8, by: 1.68) { mesh.tube(base.point(side * 1.42, 1.5, z), base.point(side * 1.42, 2.5, z), radius: 0.028, sides: 5) }
                mesh.tube(base.point(side * 1.42, 2.5, 6.4), base.point(side * 1.42, 2.5, 9.0), radius: 0.028, sides: 5)
                mesh.tube(base.point(side * 1.42, 2.5, 9.0), base.point(side * 0.4, 2.5, 9.0), radius: 0.028, sides: 5)
                for z: Float in [7.7, 9.0] { mesh.tube(base.point(side * 1.42, 1.5, z), base.point(side * 1.42, 2.5, z), radius: 0.028, sides: 5) }
                for step in 0..<3 { mesh.box(base.moved(side * 1.40, 0.45 + Float(step) * 0.34, 8.6), size: [0.34, 0.05, 0.6], base: true) }
            }
            mesh.tube(base.point(-0.5, 4.06, 5.4), base.point(-0.5, 4.20, 6.1), radius: 0.09, sides: 8, capped: true)
        }
        for (turn, off) in [(Float(0), Float(9.21)), (.pi, 9.21)] { post(.stripes, on: base.turned(turn).moved(0, 1.28, off), width: 2.9, height: 0.42, glow: 0.05) }
        for turn in [Float.pi / 2, -.pi / 2] { post(.number(5), on: base.moved(0, 1.96, 4.5).turned(turn).moved(0, 0, 1.49), width: 0.86, glow: 0.10) }
        paint(.rail, at: spot) { mesh in for z: Float in [-7, -5.8, -4.6, 4.6, 5.8, 7] { for x: Float in [-0.75, 0.75] { mesh.wheel(base.point(x, 0.48, z), axis: base.right, radius: 0.48, width: 0.14) } } }
        paint(.warmLens, at: spot) { mesh in
            for x: Float in [-0.22, 0.22] { mesh.box(base.moved(x, 4.02, 6.22), size: [0.34, 0.30, 0.10]) }
            for x: Float in [-0.95, 0.95] { mesh.box(base.moved(x, 1.72, 9.20), size: [0.30, 0.30, 0.10]) }
        }
        paint(.beacon, at: spot) { mesh in for x: Float in [-1.1, 1.1] { mesh.box(base.moved(x, 1.75, -9.22), size: [0.22, 0.22, 0.08]) } }
        beam(from: base.point(0, 4.0, 6.4), to: base.point(0, 2.0, 21), radius: 2.0, strength: 0.95, top: 0.35)
        for x: Float in [-0.95, 0.95] { beam(from: base.point(x, 1.72, 9.3), to: base.point(x * 1.3, 0.6, 19), radius: 1.3, strength: 0.7) }
        for (z, radius) in [(Float(15), 6.0), (24, 8.0)] { let pool = base.point(0, 0, z); stage.shade.glow(SIMD2(Double(pool.x), Double(pool.z)), radius: radius, strength: 0.9) }
        for z: Float in [-6, 0, 6] { lamp(base.point(-4.5, 3.2, z), reach: 10, power: 0.8) }
        block(base, [2.9, 3.6, 18])
        stage.featureCount += 1
    }

    func wagon(_ base: RaceFrame, seed: Int) {
        var dice = RaceDice(seed)
        let spot = base.origin, reach = RaceReach.distant
        paint(.rust, at: spot, reach: reach) { mesh in
            for x: Float in [-0.9, 0.9] { mesh.bar(base.point(x, 1.05, -6.9), base.point(x, 1.05, 6.9), 0.24, 0.4) }
            for z: Float in [-6.4, -3, 0, 3, 6.4] { mesh.bar(base.point(-1.2, 1.12, z), base.point(1.2, 1.12, z), 0.3, 0.18) }
        }
        paint(.dark, at: spot, reach: reach) { mesh in for z: Float in [-5, 5] { mesh.box(base.moved(0, 0.62, z), size: [2.0, 0.36, 2.6], base: true) } }
        paint(.rail, at: spot, reach: reach) { mesh in for z: Float in [-5.9, -4.1, 4.1, 5.9] { for x: Float in [-0.75, 0.75] { mesh.wheel(base.point(x, 0.46, z), axis: base.right, radius: 0.46, width: 0.14, sides: 10) } } }
        if dice.roll() < 0.62 { crate(base.moved(0, 1.24, 0), livery: 1 + (seed * 5) % 15, long: true) } else {
            crate(base.moved(0, 1.24, 3.12), livery: 1 + (seed * 5) % 15, long: false)
            if dice.roll() < 0.7 { crate(base.moved(0, 1.24, -3.12), livery: 1 + (seed * 5 + 7) % 15, long: false) }
        }
        block(base, [2.5, 3.8, 13.6])
    }

    func track(from: SIMD2<Float>, to: SIMD2<Float>, bed: Bool = false) {
        let way = simd_normalize(to - from), side = SIMD2(way.y, -way.x), length = simd_distance(from, to), pieces = max(1, Int(length / 16)), lift: Float = bed ? 0.34 : 0.03
        for piece in 0..<pieces {
            let a = from + way * length * Float(piece) / Float(pieces), b = from + way * length * Float(piece + 1) / Float(pieces), long = length / Float(pieces)
            func at(_ p: SIMD2<Float>, _ off: Float, _ y: Float) -> SIMD3<Float> { let q = p + side * off; return [q.x, ground(p.x, p.y) + y, q.y] }
            if bed {
                paint(.ballast, at: at(a, 0, 0), reach: .distant) { mesh in
                    for (x0, y0, x1, y1) in [(Float(-2.2), Float(-0.05), Float(-1.5), Float(0.17)), (-1.5, 0.17, 1.5, 0.17), (1.5, 0.17, 2.2, -0.05)] {
                        mesh.quad(at(a, x0, y0), at(b, x0, y0), at(b, x1, y1), at(a, x1, y1), tile: RaceTile(low: .zero, high: [long, 3]))
                    }
                }
                paint(.concrete, at: at(a, 0, 0), reach: .close) { mesh in
                    let count = Int(long / 0.7)
                    for step in 0..<count {
                        let p = a + way * long * (Float(step) + 0.5) / Float(count)
                        mesh.box(RaceFrame(origin: at(p, 0, 0.19), yaw: atan2(way.x, way.y)), size: [2.5, 0.12, 0.26])
                    }
                }
            } else {
                paint(.black, at: at(a, 0, 0), reach: .distant) { mesh in
                    for off: Float in [-0.72, 0.72] { mesh.quad(at(a, off - 0.20, 0.022), at(b, off - 0.20, 0.022), at(b, off + 0.20, 0.022), at(a, off + 0.20, 0.022), tile: RaceTile(low: .zero, high: [0.3, 30])) }
                }
            }
            paint(.rail, at: at(a, 0, 0), reach: .distant) { mesh in
                for off: Float in [-0.72, 0.72] {
                    mesh.quad(at(a, off - 0.065, lift), at(b, off - 0.065, lift), at(b, off + 0.065, lift), at(a, off + 0.065, lift), tile: RaceTile(low: .zero, high: [0.13, long]))
                    guard bed else { continue }
                    mesh.quad(at(a, off - 0.065, 0.18), at(b, off - 0.065, 0.18), at(b, off - 0.065, lift), at(a, off - 0.065, lift), tile: RaceTile(low: .zero, high: [long, 0.16]))
                    mesh.quad(at(b, off + 0.065, 0.18), at(a, off + 0.065, 0.18), at(a, off + 0.065, lift), at(b, off + 0.065, lift), tile: RaceTile(low: .zero, high: [long, 0.16]))
                }
            }
        }
    }

    func yardLight(_ x: Float, _ z: Float, height: Float = 6.2, toward yaw: Float, cool: Bool = false) {
        let base = frame(x, z, yaw: yaw), spot = base.origin
        guard clear(spot, 9.6), claim(base, [0.6, 0.6]) else { return }
        paint(.galvanised, at: spot, reach: .distant) { mesh in
            mesh.tube(base.point(0, 0, 0), base.point(0, height, 0), radius: 0.11, tip: 0.07, sides: 8)
            mesh.box(base.moved(0, 0.2, 0), size: [0.5, 0.4, 0.5], bevel: 0.05)
            mesh.bar(base.point(-0.9, height, 0.05), base.point(0.9, height, 0.05), 0.1, 0.1)
        }
        for off: Float in [-0.6, 0.6] { flood(base.point(off, height + 0.05, 0.25), aim: base.point(off * 3, 0.6, 5.5), size: 0.62, cool: cool, reach: .distant) }
        beam(from: base.point(0, height, 0.4), to: base.point(0, 0.8, 5.6), radius: 2.6, strength: 0.62, cool: cool, top: 0.6)
        lamp(base.point(0, height - 0.5, -0.8), reach: 18, power: 1.15, cool: cool)
        let pool = base.point(0, 0, 2)
        if !cool { stage.shade.glow(SIMD2(Double(pool.x), Double(pool.z)), radius: 7.5, strength: 0.75) }
    }

    func signpost(_ base: RaceFrame, _ design: RaceDockSign, width: Float = 0.85) {
        guard clear(base.origin, 9.7), claim(base, [0.3, 0.3]) else { return }
        let height = width / design.shape
        paint(.galvanised, at: base.origin, reach: .close) { $0.tube(base.point(0, -0.2, -0.06), base.point(0, 2.1 + height, -0.06), radius: 0.04, sides: 6) }
        plate(design, on: base.moved(0, 2.1 + height / 2, 0), width: width, glow: 0.06)
    }

    func bollard(_ base: RaceFrame) {
        paint(.yellow, at: base.origin, reach: .close) { $0.lathe(base, profile: [[0.42, 0], [0.40, 0.08], [0.24, 0.14], [0.22, 0.48], [0.36, 0.58], [0.38, 0.72], [0.22, 0.80], [0, 0.81]], sides: 12) }
        stage.shade.contact(SIMD2(Double(base.origin.x), Double(base.origin.z)), radius: 0.8, strength: 0.6)
    }

    func reel(_ base: RaceFrame, paint skin: RaceDockPaint) {
        guard claim(base, [1.4, 2.0]) else { return }
        paint(.wood, at: base.origin, reach: .close) { mesh in for x: Float in [-0.55, 0.55] { mesh.wheel(base.point(x, 0.95, 0), axis: base.right, radius: 0.95, width: 0.09, sides: 18) } }
        paint(skin, at: base.origin, reach: .close) { $0.tube(base.point(-0.5, 0.95, 0), base.point(0.5, 0.95, 0), radius: 0.72, sides: 16) }
        stage.shade.contact(SIMD2(Double(base.origin.x), Double(base.origin.z)), radius: 1.2, strength: 0.6)
    }

    func blocks(_ base: RaceFrame, count: Int) {
        guard claim(base, [0.95, Float(count) * 1.66]) else { return }
        paint(.concrete, at: base.origin, reach: .close) { mesh in
            for index in 0..<count {
                let place = base.moved(0, 0.4, (Float(index) - Float(count - 1) / 2) * 1.66)
                mesh.box(place, size: [0.8, 0.8, 1.6], bevel: 0.05)
                if index % 3 != 1 { mesh.box(place.moved(0, 0.8, 0.1).turned(0.05), size: [0.78, 0.78, 1.55], bevel: 0.05) }
            }
        }
        stage.shade.contact(SIMD2(Double(base.origin.x), Double(base.origin.z)), radius: Double(count) * 0.95, strength: 0.4)
    }

    func slabs() {
        let low = SIMD2<Int>(-228, -170), high = SIMD2<Int>(230, 190), pitch = 9
        for axis in 0..<2 {
            for line in stride(from: low[axis], through: high[axis], by: pitch) {
                for start in stride(from: low[1 - axis], to: high[1 - axis], by: pitch) {
                    let a = axis == 0 ? SIMD2(Float(line), Float(start)) : SIMD2(Float(start), Float(line)), b = axis == 0 ? a + [0, Float(pitch)] : a + [Float(pitch), 0], middle = (a + b) / 2
                    let gap = stage.lane.locate(SIMD2(Double(middle.x), Double(middle.y))).distance
                    guard gap > 13, gap < 46, bulk.top(middle.x, middle.y) < 0.2, ground(middle.x, middle.y) > -0.5 else { continue }
                    stripe(a, b, wide: 0.06, paint: .dark)
                }
            }
        }
    }

    func stripe(_ from: SIMD2<Float>, _ to: SIMD2<Float>, wide: Float = 0.16, paint skin: RaceDockPaint = .yellow) {
        let way = simd_normalize(to - from), side = SIMD2(way.y, -way.x) * wide / 2, length = simd_distance(from, to), pieces = max(1, Int(length / 9))
        for piece in 0..<pieces {
            let a = from + way * length * Float(piece) / Float(pieces), b = from + way * length * Float(piece + 1) / Float(pieces)
            guard clear([a.x, 0, a.y], 11.2), clear([b.x, 0, b.y], 11.2) else { continue }
            func up(_ p: SIMD2<Float>) -> SIMD3<Float> { [p.x, ground(p.x, p.y) + 0.018, p.y] }
            paint(skin, at: up(a), reach: wide < 0.1 ? .close : .standard) { $0.quad(up(a - side), up(b - side), up(b + side), up(a + side), tile: RaceTile(low: [a.x, a.y], high: [a.x + wide, a.y + 9]), normal: [0, 1, 0]) }
        }
    }

    func parking(_ base: RaceFrame, bays: Int, pitch: Float = 3.6, length: Float = 15) {
        for bay in 0...bays {
            let x = (Float(bay) - Float(bays) / 2) * pitch, a = base.point(x, 0, -length / 2), b = base.point(x, 0, length / 2)
            stripe([a.x, a.z], [b.x, b.z], wide: 0.12, paint: .white)
        }
        let a = base.point(-Float(bays) / 2 * pitch, 0, -length / 2), b = base.point(Float(bays) / 2 * pitch, 0, -length / 2)
        stripe([a.x, a.z], [b.x, b.z], wide: 0.12, paint: .white)
    }

    func stains() {
        stage.scatter(420, seed: 812, offset: 10.5...70, spacing: 4, clearance: 10.2) { spot, dice in
            let parts = 2 + dice.pick(4), wide = dice.roll(0.7, 3.2)
            for _ in 0..<parts {
                let place = spot.position + SIMD2(dice.roll(-1, 1), dice.roll(-1, 1)) * wide
                if spot.index % 3 == 0 { self.stage.shade.soil(place, radius: wide * dice.roll(0.7, 1.5), strength: 1) }
                self.stage.shade.contact(place, radius: wide * dice.roll(0.6, 1.4), strength: dice.float(0.18, 0.46))
            }
        }
    }

    func edgeLines() {
        let lane = stage.lane, count = Int(lane.length / 6)
        for side in [-1.0, 1.0] {
            for index in 0..<count {
                let a = lane.frame(at: Double(index) * 6).plan(side * 11.9), b = lane.frame(at: Double(index) * 6 + 6).plan(side * 11.9)
                guard lane.locate(a).distance > 11.5, lane.locate(b).distance > 11.5, bulk.top(Float(a.x), Float(a.y)) < 0.3 else { continue }
                stripe([Float(a.x), Float(a.y)], [Float(b.x), Float(b.y)], wide: 0.2, paint: side > 0 ? .yellow : .white)
            }
        }
    }

    func coils(_ base: RaceFrame, rows: Int, count: Int) {
        guard claim(base.moved(Float(rows - 1) * 0.875, 0, 0), [Float(rows) * 1.75, Float(count) * 1.92 + 0.4]) else { return }
        for row in 0..<rows {
            paint(row.isMultiple(of: 2) ? .galvanised : .rail, at: base.origin, reach: Self.near) { mesh in
                for index in 0..<count {
                    let spot = base.point(Float(row) * 1.75, 0.92, (Float(index) - Float(count - 1) / 2) * 1.92)
                    mesh.tube(spot - base.right * 0.65, spot + base.right * 0.65, radius: 0.90, sides: 18)
                    for side: Float in [-1, 1] {
                        let face = RaceFrame(origin: spot + base.right * side * 0.65, right: base.forward, up: base.right * side, forward: base.up * side)
                        mesh.lathe(face, profile: [[0.90, 0], [0.30, 0]], sides: 18)
                        mesh.lathe(face, profile: [[0.30, 0], [0.28, -0.6]], sides: 12)
                    }
                    if index > 0, index % 3 != 0 {
                        let high = spot + base.up * 1.62 - base.forward * 0.96
                        mesh.tube(high - base.right * 0.65, high + base.right * 0.65, radius: 0.90, sides: 18, capped: true)
                        mesh.tube(high + base.right * 0.65, high - base.right * 0.65, radius: 0.90, sides: 18, capped: true)
                    }
                }
            }
        }
        paint(.wood, at: base.origin, reach: .close) { mesh in
            for index in 0...count { for row in 0..<rows { mesh.box(base.moved(Float(row) * 1.75, 0.09, (Float(index) - Float(count) / 2) * 1.92), size: [1.4, 0.18, 0.24]) } }
        }
        let middle = base.point(Float(rows - 1) * 0.87, 0, 0)
        stage.shade.contact(SIMD2(Double(middle.x), Double(middle.z)), radius: Double(max(Float(rows) * 1.7, Float(count) * 1.15)), strength: 0.55)
    }

    func pipes(_ base: RaceFrame, across: Int, radius: Float = 0.42, length: Float = 12, paint skin: RaceDockPaint = .green) {
        guard claim(base, [Float(across) * radius * 2.05, length + 0.4]) else { return }
        paint(skin, at: base.origin, reach: Self.near) { mesh in
            for layer in 0..<min(3, across) {
                for index in 0..<(across - layer) {
                    let x = (Float(index) - Float(across - layer - 1) / 2) * radius * 2.02, y = radius + 0.2 + Float(layer) * radius * 1.74
                    mesh.tube(base.point(x, y, -length / 2), base.point(x, y, length / 2), radius: radius, sides: 12)
                }
            }
        }
        paint(.black, at: base.origin, reach: Self.near) { mesh in
            for layer in 0..<min(3, across) {
                for index in 0..<(across - layer) {
                    let x = (Float(index) - Float(across - layer - 1) / 2) * radius * 2.02, y = radius + 0.2 + Float(layer) * radius * 1.74
                    for side: Float in [-1, 1] { mesh.tube(base.point(x, y, side * (length / 2 - 0.3)), base.point(x, y, side * (length / 2 - 0.02)), radius: radius * 0.93, sides: 12, capped: true) }
                }
            }
        }
        paint(.wood, at: base.origin, reach: .close) { mesh in for z in [-length * 0.36, 0, length * 0.36] { mesh.box(base.moved(0, 0.1, z), size: [Float(across) * radius * 2.1, 0.2, 0.3]) } }
        stage.shade.contact(SIMD2(Double(base.origin.x), Double(base.origin.z)), radius: Double(length) * 0.5, strength: 0.4)
    }

    func blade(_ base: RaceFrame, length: Float, lift: Float) {
        guard claim(base, [3.8, length]) || lift > 3 else { return }
        let stations = 22, ring = 14
        paint(.white, at: base.origin) { mesh in
            var rows = [[SIMD3<Float>]]()
            for station in 0...stations {
                let t = Float(station) / Float(stations), swell = Self.ease(t / 0.2), taper = pow(max(0, 1 - t), 0.85)
                let chord = (1.5 + (3.3 - 1.5) * swell) * (t < 0.2 ? 1 : 0.10 + 0.90 * taper / pow(0.8, 0.85)), deep = 1.5 * (1 - swell) + chord * 0.24 * swell, twist = 0.35 * (1 - t)
                rows.append((0...ring).map { side in
                    let a = Float(side) / Float(ring) * 2 * .pi, x = cos(a) * chord / 2 + (chord / 2 - 0.75) * 0.5, y = sin(a) * deep / 2
                    return base.point(x * cos(twist) - y * sin(twist), lift + x * sin(twist) + y + t * t * 1.4, (t - 0.5) * length)
                })
            }
            mesh.patch(columns: ring, rows: stations) { side, station in (rows[station][side], [Float(side) * 0.4, Float(station) * length / Float(stations)]) }
        }
        paint(.red, at: base.origin) { $0.tube(base.point(0.2, lift + 1.1, length * 0.44), base.point(0.2, lift + 1.2, length * 0.47), radius: 0.34, sides: 8) }
        paint(.dark, at: base.origin) { mesh in mesh.tube(base.point(0, lift, -length / 2 + 0.2), base.point(0, lift, -length / 2 - 0.02), radius: 0.73, sides: 14, capped: true) }
        paint(.yellow, at: base.origin) { mesh in
            for z in [-length * 0.46, length * 0.12] {
                for x: Float in [-1.5, 1.7] { mesh.bar(base.point(x, 0, z), base.point(x, lift + 0.5, z), 0.22, 0.3) }
                mesh.bar(base.point(-1.7, lift - 1.0, z), base.point(1.9, lift - 1.0, z), 0.3, 0.3)
            }
        }
        let yaw = atan2(base.forward.x, base.forward.z)
        stage.shade.prism(SIMD2(Double(base.origin.x), Double(base.origin.z)), size: SIMD2(2.6, Double(length) * 0.9), yaw: yaw, height: Double(lift) + 0.6, base: Double(lift) - 0.8, strength: 0.6)
        stage.featureCount += 1
    }
}
