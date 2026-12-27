import RealityKit
import UIKit
import simd

@MainActor final class RacePickups {
    let root = Entity()
    private var gates = [Entity]()
    private var visibleGate: Int?

    init(race: RaceSimulation) throws {
        root.name = "pickups"
        guard !race.checkpointGates.isEmpty else { return }
        let lane = RaceStage.live.flatMap { $0.track.id == race.track.id ? $0.lane : nil } ?? RaceLane(track: race.track)
        try makeGates(race, lane)
        RaceStage.silenceSceneryShadows(root)
    }

    func update(_ race: RaceSimulation, dt: Double) {
        RaceStage.live?.update(race, dt: dt)
        let passed = race.checkpointsPassed
        let next = race.phase != .finished && gates.indices.contains(passed) ? passed : nil
        if visibleGate != next {
            if let visibleGate { gates[visibleGate].isEnabled = false }
            if let next { gates[next].isEnabled = true }
            visibleGate = next
        }
    }

    private static let beam: TextureResource? = RaceTextures.draw("kit.beam", width: 64, height: 256, opaque: false) { cg, _ in
        for row in 0..<64 {
            let t = CGFloat(row) / 63
            for column in 0..<32 {
                let edge = abs(CGFloat(column) + 0.5 - 16) / 16
                UIColor(white: 1, alpha: pow(max(0, 1 - edge), 2.4) * pow(t, 1.3) * 0.85).setFill()
                cg.fill(CGRect(x: column * 2, y: row * 4, width: 2, height: 4))
            }
        }
    }

    private static let arrows: TextureResource? = RaceTextures.draw("kit.arrows", width: 256, height: 128, opaque: false) { cg, _ in
        cg.setStrokeColor(UIColor.white.cgColor)
        cg.setLineWidth(17)
        cg.setLineJoin(.miter)
        for x in [64.0, 192] {
            cg.move(to: CGPoint(x: x - 44, y: 92))
            cg.addLine(to: CGPoint(x: x, y: 44))
            cg.addLine(to: CGPoint(x: x + 44, y: 92))
            cg.strokePath()
        }
    }

    private func flowing(_ color: SIMD3<Float>, power: Float, pace: Float) -> any RealityKit.Material {
        if var material = RaceSurfaces.graph("Flow") as? ShaderGraphMaterial, let arrows = Self.arrows {
            RaceSurfaces.set(&material, ["Mark": .textureResource(arrows), "Color": RaceSurfaces.color(color), "Power": .float(power), "Pace": .float(pace)])
            material.writesDepth = false
            return material
        }
        return RaceSurfaces.decal(Self.arrows, tint: RaceSurfaces.ui(color), opacity: 0.85)
    }

    private func makeGates(_ race: RaceSimulation, _ lane: RaceLane) throws {
        let shell = RaceSurfaces.solid(UIColor(red: 0.07, green: 0.08, blue: 0.10, alpha: 1), metallic: 0.55, roughness: 0.32, clearcoat: 1)
        let accent = RaceSurfaces.light(UIColor(red: 1, green: 0.40, blue: 0.10, alpha: 1), intensity: 2.6)
        let cyan = RaceSurfaces.light(UIColor(red: 0.16, green: 0.78, blue: 1, alpha: 1), intensity: 3.4)
        let flow = flowing([0.05, 0.55, 1], power: 2.2, pace: 1.1)
        let half = Float(CheckpointGate.precisionHalfWidth)
        for (index, checkpoint) in race.checkpointGates.enumerated() {
            let centre = lane.frame(at: checkpoint.distance)
            let gate = Entity()
            gate.name = "checkpoint.gate.\(index)"
            let yaw = Float(atan2(centre.forward.x, centre.forward.y))
            gate.position = centre.point(0)
            gate.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0])
            let frame = RaceFrame(), offset = Float(checkpoint.bonusLateral)
            func attach(_ mesh: RaceKitMesh, _ name: String, _ material: any RealityKit.Material, layered: Bool = false, parent: Entity = gate) throws {
                let model = ModelEntity(mesh: try layered ? mesh.layered(name: name) : mesh.resource(name: name), materials: [material])
                model.name = name
                parent.addChild(model)
            }
            var body = RaceKitMesh(), glow = RaceKitMesh(), lane2 = RaceKitMesh(), ring = RaceKitMesh()
            func arch(_ inset: Float) -> [SIMD2<Float>] {
                [[-9.95 + inset, -0.3], [-9.95 + inset, 4.5 - inset * 0.5], [-8.2 + inset * 0.45, 6.2 - inset], [8.2 - inset * 0.45, 6.2 - inset], [9.95 - inset, 4.5 - inset * 0.5], [9.95 - inset, -0.3]]
            }
            let outer = arch(0), inner = arch(0.62), deep: Float = 0.42
            for step in 0..<(outer.count - 1) {
                let a = outer[step], b = outer[step + 1], c = inner[step + 1], d = inner[step]
                for z in [-deep, deep] {
                    let p = [a, b, c, d].map { frame.point($0.x, $0.y, z) }
                    if z < 0 { body.quad(p[0], p[1], p[2], p[3]) } else { body.quad(p[3], p[2], p[1], p[0]) }
                    for (share, half) in [(Float(0.36), Float(0.075)), (0.70, 0.022)] {
                        let m0 = a + (d - a) * share, m1 = b + (c - b) * share, n = simd_normalize(SIMD2(-(m1 - m0).y, (m1 - m0).x)) * half
                        let line = [m0 + n, m1 + n, m1 - n, m0 - n].map { frame.point($0.x, $0.y, z * 1.03) }
                        if z < 0 { glow.quad(line[0], line[1], line[2], line[3]) } else { glow.quad(line[3], line[2], line[1], line[0]) }
                    }
                }
                body.quad(frame.point(a.x, a.y, deep), frame.point(b.x, b.y, deep), frame.point(b.x, b.y, -deep), frame.point(a.x, a.y, -deep))
                body.quad(frame.point(d.x, d.y, -deep), frame.point(c.x, c.y, -deep), frame.point(c.x, c.y, deep), frame.point(d.x, d.y, deep))
                let lift = simd_normalize(SIMD2(-(c - d).y, (c - d).x)) * -0.01
                glow.quad(frame.point(d.x + lift.x, d.y + lift.y, -0.09), frame.point(c.x + lift.x, c.y + lift.y, -0.09), frame.point(c.x + lift.x, c.y + lift.y, 0.09), frame.point(d.x + lift.x, d.y + lift.y, 0.09))
            }
            for x: Float in [-1, 1] {
                body.box(frame.moved(x * 9.86, 0.2, 0), size: [0.9, 1.0, 1.5], bevel: 0.08)
                body.box(frame.moved(x * 10.07, 2.6, 0), size: [0.14, 4.4, 0.5], bevel: 0.03)
            }
            for x in [offset - half, offset + half] {
                body.box(frame.moved(x, 5.32, 0), size: [0.12, 0.6, 0.26], base: true)
                ring.box(frame.moved(x, 4.72, 0), size: [0.12, 0.62, 0.30], base: true)
            }
            ring.box(frame.moved(offset, 5.40, 0), size: [half * 2, 0.16, 0.92], base: true)
            var beam = RaceKitMesh()
            for x in [offset - half, offset + half] {
                for turn in [Float(0), .pi / 2] {
                    beam.panel(frame.moved(x, 2.2, 0).turned(turn), width: 0.62, height: 4.4)
                    beam.panel(frame.moved(x, 2.2, 0).turned(turn + .pi), width: 0.62, height: 4.4)
                }
            }
            try attach(beam, "gate.beams", RaceSurfaces.decal(Self.beam, tint: UIColor(red: 0.45, green: 0.90, blue: 1, alpha: 1), opacity: 0.8))
            try attach(body, "gate.body", shell)
            try attach(glow, "gate.glow", accent)
            try attach(ring, "gate.ring", cyan)
            let strip = Entity()
            strip.name = "checkpoint.ground"
            strip.orientation = simd_quatf(angle: -Float(atan(centre.grade)), axis: [1, 0, 0])
            gate.addChild(strip)
            let long: Float = 26, rows = 12
            for side in 0...rows {
                let t = Float(side) / Float(rows), z = -long + (long + 1.5) * t
                let along = lane.frame(at: checkpoint.distance + Double(z))
                let world = along.point(checkpoint.bonusLateral, 0.046)
                let local = gate.convert(position: world, from: nil), right = gate.convert(direction: [Float(along.right.x), 0, Float(along.right.y)], from: nil)
                let fade = min(1, t * 2.2) * 0.9
                lane2.vertex(local - right * half - [offset, 0, 0], [0, 1, 0], [0, t * (long + 1.5) / 2.2], [0, fade])
                lane2.vertex(local + right * half - [offset, 0, 0], [0, 1, 0], [1, t * (long + 1.5) / 2.2], [0, fade])
                if side > 0 {
                    let a = UInt32(side - 1) * 2
                    lane2.triangle(a, a + 2, a + 3)
                    lane2.triangle(a, a + 3, a + 1)
                }
            }
            let precision = Entity()
            precision.name = "precision.lane"
            precision.position = [offset, 0, 0]
            gate.addChild(precision)
            try attach(lane2, "precision.arrows", flow, layered: true, parent: precision)
            var edges = RaceKitMesh()
            for x in [offset - half, offset + half] { edges.box(frame.moved(x, 0.045, -2.2), size: [0.08, 0.02, 5.4]) }
            edges.box(frame.moved(offset, 0.045, 0.45), size: [half * 2, 0.02, 0.10])
            try attach(edges, "precision.edges", cyan, parent: strip)
            gate.isEnabled = false
            root.addChild(gate)
            gates.append(gate)
        }
    }
}
