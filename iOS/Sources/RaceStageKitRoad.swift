import RealityKit
import UIKit
import simd

struct RaceCorner {
    let from: Double
    let to: Double
    let apex: Double
    let sign: Double
    let radius: Double
}

extension RaceLane {
    func corners(tighterThan radius: Double) -> [RaceCorner] {
        let limit = 1 / radius
        guard let calm = frames.indices.first(where: { abs(frames[$0].curvature) < limit }) else { return [] }
        var found = [RaceCorner](), start: Int?, sharpest = calm
        for offset in 0...frames.count {
            let index = calm + offset, bend = self[index].curvature
            if abs(bend) >= limit, start == nil || self[start!].curvature * bend > 0 {
                if start == nil {
                    start = index
                    sharpest = index
                }
                if abs(bend) > abs(self[sharpest].curvature) { sharpest = index }
            } else if let begin = start {
                if index - begin > 5 {
                    found.append(RaceCorner(from: Double(begin) * step, to: Double(index) * step, apex: Double(sharpest) * step,
                                            sign: self[sharpest].curvature > 0 ? 1 : -1, radius: 1 / abs(self[sharpest].curvature)))
                }
                start = nil
            }
        }
        return found
    }
}

extension RaceStage {
    static let railOffset = 8.95

    func buildGround() throws {
        try makeTerrain(groundFinish())
    }

    var skylight: SIMD3<Float> {
        switch track.theme {
        case .coast: return [0.57, 0.46, 0.43]
        case .alpine: return [1.42, 1.21, 1.12]
        default: return [0.93, 0.82, 0.84]
        }
    }

    func groundFinish() -> RaceFinish {
        finish("terrain", layered: true, worldTiled: style.ground.scale) { groundMaterial(base: style.ground, verge: style.verge, accent: style.accent, dry: style.dryTint) }
    }

    func groundMaterial(base: RaceRoadStyle.Layer, verge: RaceRoadStyle.Layer, accent: RaceRoadStyle.Layer, dry: SIMD3<Float>) -> any RealityKit.Material {
        if var material = RaceSurfaces.graph("Ground") as? ShaderGraphMaterial, let plan = shade.planTexture() {
            var values: [String: MaterialParameters.Value] = [
                "Plan": .textureResource(plan), "Origin": .simd2Float(SIMD2(Float(shade.origin.x), Float(shade.origin.y))), "Span": .simd2Float(shade.planScale),
                "BaseTint": RaceSurfaces.color(base.tint), "DryTint": RaceSurfaces.color(dry * base.tint),
                "VergeTint": RaceSurfaces.color(verge.tint), "RockTint": RaceSurfaces.color(style.rock.tint), "AccentTint": RaceSurfaces.color(accent.tint),
                "Shade": RaceSurfaces.color(style.shade), "Lamp": RaceSurfaces.color(style.lamp), "Wet": .float(style.wetness),
                "BaseScale": .float(base.scale), "AccentScale": .float(accent.scale), "RockScale": .float(style.rock.scale),
                "RockLow": .float(style.rockSlope.x), "RockHigh": .float(style.rockSlope.y)]
            for (name, file, raw) in [("BaseDiff", base.texture, false), ("BaseRelief", base.relief ?? "ground_gravel_norm.jpg", true), ("VergeDiff", verge.texture, false),
                                      ("RockDiff", style.rock.texture, false), ("AccentDiff", accent.texture, false), ("Macro", "road_macro.jpg", true)] {
                if let texture = RaceTextures.load(file, raw: raw) { values[name] = .textureResource(texture) }
            }
            if !atmosphere.night { values.merge(["Baked": .float(1), "Skylight": RaceSurfaces.color(skylight)]) { $1 } }
            RaceSurfaces.set(&material, values)
            return material
        }
        return RaceSurfaces.textured(base.texture, relief: base.relief, tint: RaceSurfaces.ui(simd_min(base.tint, [1, 1, 1])), roughness: 0.95)
    }

    func matteTarmac(_ values: [String: MaterialParameters.Value?]) -> ShaderGraphMaterial? {
        guard var material = RaceSurfaces.graph("Tarmac") as? ShaderGraphMaterial else { return nil }
        var chosen = values.compactMapValues { $0 }
        if let gloss = chosen.removeValue(forKey: "Shine") { chosen["Gloss"] = gloss }
        RaceSurfaces.set(&material, chosen.merging(["Matte": .float(1), "Baked": .float(1), "Skylight": RaceSurfaces.color(skylight)]) { $1 })
        return material
    }

    func tarmacFinish(lap: @autoclosure () -> TextureResource?, dash: Float = 1, edge: Float = 7.2) -> RaceFinish {
        finish("road.asphalt", layered: true, worldTiled: 0.42) {
            if var material = RaceSurfaces.graph("Tarmac") as? ShaderGraphMaterial, let atlas = lap() {
                var values: [String: MaterialParameters.Value] = [
                    "Lap": .textureResource(atlas), "Tint": RaceSurfaces.color(style.asphalt), "Dust": RaceSurfaces.color(style.dust), "Shade": RaceSurfaces.color(style.shade),
                    "Lamp": RaceSurfaces.color(style.lamp), "Paint": RaceSurfaces.color(style.edgePaint), "CentrePaint": RaceSurfaces.color(style.centrePaint),
                    "Wet": .float(style.wetness), "Dash": .float(dash), "Edge": .float(edge)]
                for (name, file, raw) in [("Detail", "road_asphalt_diff.jpg", false), ("Relief", "road_asphalt_norm.jpg", true), ("Macro", "road_macro.jpg", true)] {
                    if let texture = RaceTextures.load(file, raw: raw) { values[name] = .textureResource(texture) }
                }
                if !atmosphere.night { values.merge(["Baked": .float(1), "Skylight": RaceSurfaces.color(skylight)]) { $1 } }
                RaceSurfaces.set(&material, values)
                return material
            }
            return RaceSurfaces.textured("road_asphalt_diff.jpg", relief: "road_asphalt_norm.jpg", tint: UIColor(white: 0.86, alpha: 1), roughness: 0.88)
        }
    }

    func buildRoad() throws {
        let tarmac = tarmacFinish(lap: self.shade.lapTexture())
        var road = RaceKitMesh(), verge = RaceKitMesh()
        let sides: [Double] = [-8.62, 0, 8.62]
        for strip in 0..<shade.strips {
            let from = Double(strip) * shade.stripLength, to = min(track.length, from + shade.stripLength)
            let rows = Int(((to - from) / 2).rounded(.up))
            let first = UInt32(road.positions.count), wide = UInt32(sides.count)
            for row in 0...rows {
                let along = from + (to - from) * Double(row) / Double(rows)
                let frame = lane.frame(at: along)
                let up = simd_normalize(simd_cross(SIMD3(Float(frame.forward.x), Float(frame.grade), Float(frame.forward.y)), SIMD3(Float(frame.right.x), 0, Float(frame.right.y))))
                for lateral in sides {
                    road.vertex(frame.point(lateral, 0.025), up, [Float(lateral), Float(along)], shade.lapCoordinate(along: along, lateral: lateral, strip: strip))
                }
            }
            for row in 0..<UInt32(rows) {
                for column in 0..<(wide - 1) {
                    let a = first + row * wide + column
                    road.triangle(a, a + wide, a + wide + 1)
                    road.triangle(a, a + wide + 1, a + 1)
                }
            }
        }
        try fix(road, tarmac)
        let slope: [(Double, Float)] = [(8.60, 0.024), (8.66, -0.012), (9.6, -0.045), (11.0, -0.10), (12.4, -0.21), (13.6, -0.46)]
        let steps = Int(track.length / 2)
        for side in [-1.0, 1.0] {
            verge.patch(columns: side > 0 ? steps : slope.count - 1, rows: side > 0 ? slope.count - 1 : steps) { column, row in
                let along = Double(side > 0 ? column : row) * self.track.length / Double(steps), section = slope[side > 0 ? row : column]
                let frame = self.lane.frame(at: along)
                let lump = section.0 > 9 ? Float(RaceNoise.value(along / 2.7, section.0 * side, seed: 4)) * 0.035 : 0
                let point = frame.point(side * section.0, section.1 + lump)
                return (point, [point.x, point.z])
            }
        }
        try fix(verge, groundFinish(), name: "road.verge")
    }

    func buildRoadside() throws {
        let corners = lane.corners(tighterThan: 70)
        layKerbs(corners)
        buildBarriers(corners)
        buildDelineators(corners)
        buildChevrons()
        buildTyreWalls(corners)
    }

    func layKerbs(_ corners: [RaceCorner]) {
        let kerb = finish("curb.accent") {
            var material = RaceSurfaces.solid(.white, roughness: 0.8)
            material.specular = .init(floatLiteral: 0.12)
            if let print = kerbPrint() { material.baseColor = .init(tint: .white, texture: .init(print, sampler: RaceSurfaces.tiling)) }
            if let relief = RaceTextures.load("road_kerb_norm.jpg", raw: true) { material.normal = .init(texture: .init(relief, sampler: RaceSurfaces.tiling)) }
            return material
        }
        func lay(_ from: Double, _ to: Double, _ side: Double) {
            var travelled = 0.0
            run(kerb, from: from, to: to, step: 2, reach: .distant) { mesh, frames in
                let profile: [(Double, Float)] = [(7.46, 0.0), (7.56, 0.014), (7.74, 0.021), (7.98, 0.024), (8.20, 0.018), (8.36, 0.0)]
                var gone = travelled
                var marks = [Double]()
                for (index, frame) in frames.enumerated() {
                    if index > 0 { gone += simd_distance(frames[index - 1].position, frame.position) }
                    marks.append(gone)
                }
                func at(_ along: Int, _ across: Int) -> (SIMD3<Float>, SIMD2<Float>) {
                    let edge = min(marks[along], to - from - marks[along])
                    let rise = Float(max(0, min(1, edge / 3)))
                    let (lateral, height) = profile[across]
                    return (frames[along].point(side * lateral, 0.0262 + height * rise), [Float(marks[along] / 4.8), Float(across) / Float(profile.count - 1)])
                }
                if side > 0 {
                    mesh.patch(columns: frames.count - 1, rows: profile.count - 1) { at($0, $1) }
                } else {
                    mesh.patch(columns: profile.count - 1, rows: frames.count - 1) { at($1, $0) }
                }
                travelled = gone
            }
        }
        for corner in corners {
            let long = corner.to - corner.from
            lay(corner.from - min(6, long * 0.2), corner.to + min(5, long * 0.15), corner.sign)
            lay(corner.apex + long * 0.18, corner.to + 24, -corner.sign)
            if corner.radius < 40 { lay(corner.from - 30, corner.from - 4, -corner.sign) }
        }
    }

    private func kerbPrint() -> TextureResource? {
        let light = RaceSurfaces.ui(style.kerb.light), strong = RaceSurfaces.ui(style.kerb.strong)
        return RaceTextures.draw("kit.kerb.\(style.kerb.strong)", width: 1_024, height: 256) { cg, bounds in
            for block in 0..<4 {
                (block.isMultiple(of: 2) ? strong : light).setFill()
                cg.fill(CGRect(x: CGFloat(block) * 256, y: 0, width: 256, height: 256))
            }
            var dice = RaceDice(77)
            for block in 0..<4 {
                UIColor(white: 0, alpha: 0.35).setFill()
                cg.fill(CGRect(x: CGFloat(block) * 256 - 1.5, y: 0, width: 3, height: 256))
            }
            for _ in 0..<1_500 {
                let r = dice.roll(0.6, 3.6)
                UIColor(white: dice.roll() < 0.6 ? 0.14 : 0.62, alpha: dice.roll(0.10, 0.55)).setFill()
                cg.fillEllipse(in: CGRect(x: dice.roll(0, 1_024), y: dice.roll(0, 256), width: r * dice.roll(1, 3), height: r))
            }
            for _ in 0..<34 {
                let y = dice.roll(110, 250), x = dice.roll(-200, 900)
                cg.setStrokeColor(UIColor(white: 0.03, alpha: dice.roll(0.05, 0.22)).cgColor)
                cg.setLineWidth(dice.roll(4, 20))
                cg.move(to: CGPoint(x: x, y: y))
                cg.addLine(to: CGPoint(x: x + dice.roll(160, 600), y: y + dice.roll(-14, 14)))
                cg.strokePath()
            }
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 0.05, alpha: 0.0).cgColor, UIColor(white: 0.05, alpha: 0.34).cgColor] as CFArray, locations: [0.72, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 256), options: [])
            }
        }
    }

    enum BarrierKind { case rail, concrete }

    func barrier(at along: Double, side: Double) -> BarrierKind {
        let start = min(along, track.length - along)
        if start < (along < track.length / 2 ? 74 : 46) { return .concrete }
        switch style.barrier {
        case .rail: return .rail
        case .concrete: return .concrete
        case .mixed: return RaceNoise.value(along / 90, side * 5, seed: track.id) > 0.05 ? .rail : .concrete
        }
    }

    func buildBarriers(_ corners: [RaceCorner]) {
        let block = 8.0, count = Int(track.length / block), size = track.length / Double(count)
        for side in [-1.0, 1.0] {
            var index = 0
            while index < count {
                let kind = barrier(at: Double(index) * size + size / 2, side: side)
                var end = index + 1
                while end < count, barrier(at: Double(end) * size + size / 2, side: side) == kind { end += 1 }
                let from = Double(index) * size, to = Double(end) * size
                if kind == .rail { buildRail(from: from, to: to, side: side) } else { buildWall(from: from, to: to, side: side) }
                index = end
            }
        }
    }

    func steelFinish() -> RaceFinish {
        finish("guard.rail") {
            var material = RaceSurfaces.solid(RaceSurfaces.ui(style.rail), metallic: 0.45, roughness: 0.62)
            if let texture = RaceTextures.load("kit_steel_diff.jpg") { material.baseColor = .init(tint: RaceSurfaces.ui(style.rail), texture: .init(texture, sampler: RaceSurfaces.tiling)) }
            material.textureCoordinateTransform = .init(scale: [0.25, 1])
            return material
        }
    }

    func buildRail(from: Double, to: Double, side: Double) {
        let steel = steelFinish()
        let post = finish("guard.posts") { RaceSurfaces.solid(UIColor(red: 0.36, green: 0.37, blue: 0.38, alpha: 1), metallic: 0.55, roughness: 0.55) }
        let s = Float(side), face = Float(Self.railOffset)
        let wave: [SIMD2<Float>] = [[0.010, 0.44], [0.034, 0.452], [0.0, 0.487], [0.0, 0.527], [0.062, 0.568], [0.062, 0.612], [0.0, 0.653], [0.0, 0.693], [0.034, 0.728], [0.010, 0.74]]
        let front = wave.map { SIMD2(s * (face + $0.x), $0.y) }
        run(steel, from: from, to: to, step: 4, reach: .distant) { mesh, frames in
            let path = frames.map { $0.local() }, along = frames.map { Float($0.along) }
            mesh.sweep(path, profile: side > 0 ? front : front.reversed(), along: along, smooth: true)
            mesh.sweep(path, profile: side > 0 ? front.reversed().map { $0 + [0.006, 0] } : front.map { $0 - [0.006, 0] }, along: along, smooth: true)
        }
        let posts = Int((to - from) / 4)
        guard posts > 0 else { return }
        for index in 0...posts {
            let along = from + (to - from) * Double(index) / Double(posts)
            let frame = lane.frame(at: along).local(side * Self.railOffset)
            draw(post, along: along, reach: .close) { mesh in
                mesh.box(frame.moved(s * 0.20, 0.32, 0), size: [0.012, 0.92, 0.12])
                mesh.box(frame.moved(s * 0.26, 0.32, 0.054), size: [0.12, 0.92, 0.012])
                mesh.box(frame.moved(s * 0.26, 0.32, -0.054), size: [0.12, 0.92, 0.012])
                mesh.box(frame.moved(s * 0.128, 0.59, 0), size: [0.13, 0.26, 0.10])
            }
        }
        let reflector = finish("guard.reflectors") { RaceSurfaces.light(UIColor(red: 1, green: 0.62, blue: 0.12, alpha: 1), intensity: 0.7) }
        for index in stride(from: 2, to: posts, by: 4) {
            let along = from + (to - from) * Double(index) / Double(posts)
            let frame = lane.frame(at: along).local(side * Self.railOffset)
            draw(reflector, along: along, reach: .detail) { mesh in
                mesh.box(frame.moved(s * 0.045, 0.80, 0).turned(0), size: [0.035, 0.085, 0.05])
            }
        }
        for (end, direction) in [(from, 1.0), (to, -1.0)] {
            let frame = lane.frame(at: end).local(side * Self.railOffset)
            draw(steel, along: end, reach: .close) { mesh in
                let flare = (0...4).map { step -> RaceFrame in
                    let t = Float(step) / 4
                    return frame.moved(s * t * t * 0.32, -t * t * 0.18, -Float(direction) * t * 1.1).turned(-s * Float(direction) * t * 0.35)
                }
                let shape = wave.map { SIMD2(s * $0.x, 0.59 + ($0.y - 0.59) * 0.98) }
                let path = direction > 0 ? Array(flare.reversed()) : flare
                mesh.sweep(path, profile: side > 0 ? shape : shape.reversed(), smooth: true)
                mesh.sweep(path, profile: side > 0 ? shape.reversed() : shape, smooth: true)
            }
        }
    }

    func concreteFinish() -> RaceFinish {
        finish("circuit.barrier") {
            RaceSurfaces.textured("ground_concrete_diff.jpg", relief: "ground_concrete_norm.jpg", tint: UIColor(white: atmosphere.night ? 0.78 : 1, alpha: 1), scale: 0.4, roughness: 0.86)
        }
    }

    func buildWall(from: Double, to: Double, side: Double) {
        let concrete = concreteFinish()
        let s = Float(side), face = Float(Self.railOffset)
        let shape: [SIMD2<Float>] = [[0, -0.12], [0, 0.10], [0.17, 0.30], [0.235, 0.86], [0.26, 0.90], [0.40, 0.90], [0.425, 0.86], [0.49, 0.30], [0.66, 0.10], [0.66, -0.12]]
        let profile = shape.map { SIMD2(s * (face + 0.02 + $0.x), $0.y) }
        let length = 4.0, count = max(1, Int(((to - from) / length).rounded())), size = (to - from) / Double(count)
        for index in 0..<count {
            let a = from + Double(index) * size + 0.012, b = from + Double(index + 1) * size - 0.012
            draw(concrete, along: (a + b) / 2, reach: .distant) { mesh in
                let frames = [a, (a + b) / 2, b].map { self.lane.frame(at: $0).local() }
                mesh.sweep(frames, profile: side > 0 ? profile : profile.reversed(), along: [Float(a), Float((a + b) / 2), Float(b)])
            }
        }
        shadeAlong(from: from, to: to, side: side, offset: 9.3, height: 0.88, width: 0.5)
        for end in [from, to] {
            let frame = lane.frame(at: end).local()
            draw(concrete, along: end, reach: .close) { mesh in
                for index in 0..<4 {
                    let a = profile[index], b = profile[index + 1], c = profile[8 - index], d = profile[9 - index]
                    mesh.quad(frame.point(a.x, a.y, 0), frame.point(d.x, d.y, 0), frame.point(c.x, c.y, 0), frame.point(b.x, b.y, 0))
                    mesh.quad(frame.point(a.x, a.y, 0), frame.point(b.x, b.y, 0), frame.point(c.x, c.y, 0), frame.point(d.x, d.y, 0))
                }
            }
        }
    }

    func shadeAlong(from: Double, to: Double, side: Double, offset: Double, height: Double, width: Double = 0.2) {
        var along = from
        while along < to {
            let length = min(6, to - along)
            let frame = lane.frame(at: along + length / 2)
            shade.prism(frame.plan(side * offset), size: SIMD2(width, length), yaw: Float(atan2(frame.forward.x, frame.forward.y)), height: height, strength: 0.85)
            along += 6
        }
    }

    func buildDelineators(_ corners: [RaceCorner]) {
        let white = finish("pace.posts") { RaceSurfaces.solid(UIColor(white: 0.90, alpha: 1), roughness: 0.5) }
        let black = finish("pace.bands") { RaceSurfaces.solid(UIColor(white: 0.035, alpha: 1), roughness: 0.5) }
        let flash = finish("pace.reflectors") { RaceSurfaces.light(UIColor(red: 1, green: 0.58, blue: 0.16, alpha: 1), intensity: 0.9) }
        let count = Int(track.length / 25)
        for index in 0..<count {
            let along = (Double(index) + 0.5) * track.length / Double(count)
            guard !corners.contains(where: { along > $0.from - 20 && along < $0.to + 12 }), min(along, track.length - along) > 80 else { continue }
            for side in [-1.0, 1.0] where barrier(at: along, side: side) == .rail {
                let frame = lane.frame(at: along).local(side * 9.62)
                let shape: [SIMD2<Float>] = [[-0.055, -0.03], [0, 0.03], [0.055, -0.03]]
                func prism(_ mesh: inout RaceKitMesh, _ low: Float, _ high: Float, _ tilt: Float) {
                    for corner in 0..<3 {
                        let a = shape[corner], b = shape[(corner + 1) % 3]
                        mesh.quad(frame.point(b.x, low + b.x * tilt, b.y), frame.point(a.x, low + a.x * tilt, a.y), frame.point(a.x, high + a.x * tilt, a.y), frame.point(b.x, high + b.x * tilt, b.y))
                    }
                    mesh.quad(frame.point(shape[0].x, high + shape[0].x * tilt, shape[0].y), frame.point(shape[1].x, high, shape[1].y),
                              frame.point(shape[2].x, high + shape[2].x * tilt, shape[2].y), frame.point(0, high, -0.03))
                }
                draw(white, along: along, reach: .close) { mesh in
                    prism(&mesh, -0.3, 0.78, 0)
                    prism(&mesh, 0.98, 1.08, 0.5)
                }
                draw(black, along: along, reach: .close) { prism(&$0, 0.78, 0.98, 0.5) }
                draw(flash, along: along, reach: .close) { mesh in
                    mesh.panel(frame.moved(0, 0.88, -0.033).turned(.pi), width: 0.045, height: 0.13)
                }
            }
        }
    }

    func buildChevrons() {
        let sheet = finish("circuit.reflectors") { RaceSurfaces.printed(chevronPrint(), glow: atmosphere.night ? 0.55 : 0.10, roughness: 0.4) }
        let frame = finish("circuit.chevrons") { RaceSurfaces.solid(UIColor(white: 0.42, alpha: 1), metallic: 0.6, roughness: 0.5) }
        let corners = lane.corners(tighterThan: 105)
        for corner in corners {
            let long = corner.to - corner.from, spacing = corner.radius < 45 ? 8.0 : 12.0
            let count = max(3, Int((long * 0.9 + 6) / spacing))
            let side = -corner.sign
            for index in 0..<count {
                let along = corner.from - 2 + Double(index) * spacing
                guard min(track.length - along, along) > 60 || along > track.length else { continue }
                let lane = self.lane.frame(at: along), spot = lane.plan(side * 10.5)
                guard self.lane.locate(spot).distance > 10.1, !signs.contains(where: { simd_distance($0, spot) < 7 }) else { continue }
                signs.append(spot)
                let look = self.lane.frame(at: along - 26).plan(side * 1)
                let yaw = facing(from: spot, toward: look)
                let base = RaceFrame(origin: onGround(spot, ground, height: 0), yaw: yaw)
                let size: Float = 1.18
                draw(frame, at: spot, reach: .distant) { mesh in
                    for x: Float in [-0.36, 0.36] { mesh.tube(base.point(x, -0.3, -0.05), base.point(x, 2.06, -0.05), radius: 0.032, sides: 6) }
                    mesh.box(base.moved(0, 1.56, 0), size: [size, size, 0.03])
                    for y: Float in [1.2, 1.92] { mesh.box(base.moved(0, y, -0.03), size: [size * 0.92, 0.05, 0.03]) }
                }
                draw(sheet, at: spot, reach: .distant) { mesh in
                    let tile = corner.sign > 0 ? RaceTile.unit.mirrored : RaceTile.unit
                    mesh.panel(base.moved(0, 1.56, 0.018), width: size - 0.02, height: size - 0.02, tile: tile)
                }
                shade.cast(.sign, at: spot, width: 1.2, height: 2.15)
                featureCount += 1
            }
        }
    }

    private func chevronPrint() -> TextureResource? {
        let face = RaceSurfaces.ui(style.sign.face), mark = RaceSurfaces.ui(style.sign.mark)
        return RaceTextures.draw("kit.chevron.\(style.sign.mark)", width: 256, height: 256) { cg, bounds in
            face.setFill()
            cg.fill(bounds)
            mark.setFill()
            cg.move(to: CGPoint(x: 58, y: 24))
            for (x, y) in [(134, 24), (206, 128), (134, 232), (58, 232), (130, 128)] { cg.addLine(to: CGPoint(x: x, y: y)) }
            cg.closePath()
            cg.fillPath()
            cg.setStrokeColor(mark.cgColor)
            cg.setLineWidth(5)
            cg.addPath(UIBezierPath(roundedRect: bounds.insetBy(dx: 8, dy: 8), cornerRadius: 14).cgPath)
            cg.strokePath()
            var dice = RaceDice(5)
            for _ in 0..<60 {
                UIColor(white: 0.2, alpha: dice.roll(0.02, 0.10)).setFill()
                cg.fillEllipse(in: CGRect(x: dice.roll(0, 256), y: dice.roll(150, 256), width: dice.roll(2, 20), height: dice.roll(2, 14)))
            }
        }
    }

    func buildTyreWalls(_ corners: [RaceCorner]) {
        for corner in corners where corner.radius < 48 {
            tyreWall(from: corner.apex - min(8, (corner.apex - corner.from) * 0.4), to: corner.to + 10, side: -corner.sign)
        }
    }

    func tyreWall(from: Double, to: Double, side: Double, offset: Double = 9.98) {
        let rubber = finish("circuit.tyres") { RaceSurfaces.solid(UIColor(white: 0.045, alpha: 1), roughness: 0.82) }
        let light = finish("circuit.tyres.light") { RaceSurfaces.solid(RaceSurfaces.ui(style.kerb.light), roughness: 0.7) }
        let strong = finish("circuit.tyres.accent") { RaceSurfaces.solid(RaceSurfaces.ui(style.kerb.strong), roughness: 0.7) }
        let pitch = 0.62, count = Int((to - from) / pitch)
        guard count > 2 else { return }
        for index in 0..<count {
            let along = from + (Double(index) + 0.5) * pitch
            for row in 0..<2 {
                let lateral = side * (offset + Double(row) * 0.56)
                let spot = lane.frame(at: along + Double(row) * 0.31).plan(lateral)
                guard lane.locate(spot).distance > 9.62 else { continue }
                let height = Float(lane.frame(at: along).height)
                let frame = RaceFrame(origin: flat(spot, height: height - 0.06))
                let tint = row > 0 ? rubber : (index / 5 % 2 == 0 ? strong : light)
                for (low, high, paint) in row > 0 ? [(3, 5, tint)] : [(0, 2, rubber), (2, 4, tint), (4, 5, rubber)] {
                    draw(paint, along: along, reach: .close) { mesh in
                        var profile = [SIMD2<Float>]()
                        for tyre in low..<high { profile += [[0.268, Float(tyre) * 0.235], [0.322, Float(tyre) * 0.235 + 0.117]] }
                        profile.append([0.268, Float(high) * 0.235])
                        if high == 5 { profile.append([0.16, Float(high) * 0.235 - 0.02]) }
                        mesh.lathe(frame, profile: profile, sides: 7)
                    }
                }
            }
        }
        shadeAlong(from: from, to: to, side: side, offset: offset + 0.3, height: 1.15, width: 1.1)
    }
}
