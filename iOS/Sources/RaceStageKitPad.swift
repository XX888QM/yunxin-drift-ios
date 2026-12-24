import RealityKit
import UIKit
import simd

extension RaceAtmosphere {
    static var pad: RaceAtmosphere {
        var value = RaceAtmosphere.desert
        value.fog.density = 0.0009
        return value
    }
}

extension RaceRoadStyle {
    static var pad: RaceRoadStyle {
        var style = RaceRoadStyle.desert
        style.asphalt = [1.0, 0.98, 0.95]
        style.kerb = (light: [0.80, 0.80, 0.78], strong: [0.78, 0.13, 0.02])
        style.relief = Relief(ripple: 0.35, hills: 17, hillStart: 74, hillFull: 135, hillScale: 85, hillBias: 0.22)
        return style
    }
}

struct RacePadSite {
    let spot: SIMD2<Double>
    let size: SIMD2<Double>
    let height: Double
    let index: Int
    static let rim = RaceTrack.arenaRadius + RaceTrack.arena.halfWidth
    static let boardLegs = 7.5

    init(_ angle: Double, out: Double, size: SIMD2<Double>, height: Double, index: Int) {
        spot = SIMD2(cos(angle), sin(angle)) * (Self.rim + out)
        self.size = size
        self.height = height
        self.index = index
    }

    static let stands = [20.0, 90, 160, 270].enumerated().flatMap { place, degrees in
        (-1...1).map { block in RacePadSite(degrees * .pi / 180 + Double(block) * 0.182, out: 9.5, size: [21.5, block == 0 ? 14.1 : 10.6], height: block == 0 ? 12.4 : 10.6, index: 3 + place * 2 + block) }
    }
    static let crates = [55.0, 125, 200, 236, 312, 344].enumerated().flatMap { cluster, degrees in
        (0..<4).map { index in
            RacePadSite(degrees * .pi / 180 + Double(index - 2) * 0.062, out: 7.4 + Double(index % 2) * 0.5, size: [6.1, 2.5], height: 2.6 * Double(2 + (index + cluster) % 3), index: cluster * 4 + index)
        }
    }
    static let boards = [67.1, 137.1, 216.2, 294.6, 356.6].enumerated().map { index, degrees in
        RacePadSite(degrees * .pi / 180, out: 7, size: [15, 1], height: boardLegs + 7.5, index: index)
    }
}

extension RaceStage {
    private var rim: Float { Float(RaceTrack.arenaRadius + track.halfWidth) }
    private var island: Float { Float(RaceTrack.arenaRadius - track.halfWidth) }

    func buildPad() throws {
        try padRim()
        padIsland()
        padStands()
        padLines()
        padScrub()
        try padHorizon()
        try padSurface()
        try buildGround()
    }

    private func polar(_ radius: Float, _ angle: Float, _ height: Float = 0) -> SIMD3<Float> { [radius * cos(angle), height, radius * sin(angle)] }

    private func paint(_ print: RaceGroundPrint, _ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>, _ d: SIMD2<Float>) {
        draw(groundInk(), along: 0, reach: .always) { mesh in
            func up(_ v: SIMD2<Float>) -> SIMD3<Float> { [v.x, 0.0335, v.y] }
            mesh.quad(up(a), up(b), up(c), up(d), tile: print.cut(long: simd_distance(a, d), wide: simd_distance(a, b), seed: mesh.positions.count), normal: [0, 1, 0])
        }
    }

    private func ribbon(_ print: RaceGroundPrint, width: Float, dash: Bool = false, _ points: [SIMD2<Float>]) {
        func side(_ at: Int) -> SIMD2<Float> {
            let a = points[max(0, at - 1)], b = points[min(points.count - 1, at + 1)], d = simd_normalize(b - a)
            return SIMD2(d.y, -d.x) * width / 2
        }
        for index in 0..<(points.count - 1) where !dash || index % 4 < 2 {
            let p = points[index], q = points[index + 1], s = side(index), t = side(index + 1)
            paint(print, p - s, q - t, q + t, p + s)
        }
    }

    private func hatch(_ print: RaceGroundPrint, from: Float, to: Float, count: Int, share: Float, slant: Float, arc: ClosedRange<Float> = 0...1) {
        for index in 0..<count {
            let share0 = Float(index) / Float(count)
            guard arc.contains(share0) else { continue }
            let a = share0 * 2 * .pi, b = a + share / Float(count) * 2 * .pi
            func at(_ radius: Float, _ angle: Float) -> SIMD2<Float> { [radius * cos(angle), radius * sin(angle)] }
            paint(print, at(from, b), at(from, a), at(to, a + slant), at(to, b + slant))
        }
    }

    private func ring(_ centre: SIMD2<Float>, _ radius: Float) -> [SIMD2<Float>] {
        let count = max(48, Int(radius * 4))
        return (0...count).map { centre + SIMD2(cos(Float($0) / Float(count) * 2 * .pi), sin(Float($0) / Float(count) * 2 * .pi)) * radius }
    }

    private func padSurface() throws {
        var pad = RaceKitMesh()
        let rings = 12, spokes = 72, inner = island - 0.8, outer = rim + 1.1
        let first = UInt32(0), wide = UInt32(spokes + 1)
        for ring in 0...rings {
            let radius = inner + (outer - inner) * Float(ring) / Float(rings)
            for spoke in 0...spokes {
                let point = polar(radius, Float(spoke) / Float(spokes) * 2 * .pi, 0.025)
                pad.vertex(point, [0, 1, 0], [0, 0], [(point.x + 120) / 240, (point.z + 120) / 240])
            }
        }
        for ring in 0..<UInt32(rings) {
            for spoke in 0..<UInt32(spokes) {
                let a = first + ring * wide + spoke
                pad.triangle(a, a + 1, a + wide + 1)
                pad.triangle(a, a + wide + 1, a + wide)
            }
        }
        try fix(pad, tarmacFinish(lap: self.padTexture(), dash: 0, edge: 900))
    }

    private func padLines() {
        ribbon(.white, width: 0.26, ring(.zero, rim - 0.55))
        ribbon(.white, width: 0.22, ring(.zero, island + 0.55))
        hatch(.orange, from: rim - 4.6, to: rim - 1.0, count: 96, share: 0.5, slant: 0.03)
        hatch(.white, from: island + 1.0, to: island + 2.4, count: 24, share: 0.5, slant: 0.08)
        for (centre, lead) in [(SIMD2<Float>(62, 0), RaceGroundPrint.orange), (SIMD2<Float>(-62, 0), .white)] {
            ribbon(lead, width: 1.1, ring(centre, 10))
            ribbon(.white, width: 0.16, ring(centre, 11.2))
            ribbon(.white, width: 0.20, dash: true, ring(centre, 19))
            ribbon(lead, width: 0.8, ring(centre, 0.9))
            for index in 0..<8 {
                let angle = Float(index) / 8 * 2 * .pi, out = SIMD2(cos(angle), sin(angle)), across = SIMD2(-out.y, out.x)
                paint(lead, centre + out * 13 - across * 0.9, centre + out * 13 + across * 0.9, centre + out * 16.4 + across * 0.12, centre + out * 16.4 - across * 0.12)
            }
        }
        for z: Float in [-1, 1] {
            let lobe: [SIMD2<Float>] = (0...360).map { step in
                let t = Float(step) / 360 * 2 * .pi, d = 1 + sin(t) * sin(t)
                return SIMD2(38 * cos(t) / d, z * 66 + 38 * 1.35 * sin(t) * cos(t) / d)
            }
            ribbon(z > 0 ? .orange : .white, width: 0.8, lobe)
            for x: Float in [-26, 26] { ribbon(z > 0 ? .white : .orange, width: 0.6, ring([x, z * 66], 1.6)) }
        }
        for (angle, radius) in [(Float.pi / 2, Float(-88)), (.pi / 2, 88), (0, 30), (.pi, 30)] {
            let centre = radius < 0 ? polar(88, -.pi / 2) : polar(abs(radius), angle)
            let yaw = atan2(centre.x, centre.z)
            groundPrint(.wordmark, on: RaceFrame(origin: centre + [0, 0.0345, 0], yaw: yaw + .pi), width: abs(radius) > 50 ? 34 : 17, reach: .always)
        }
        ribbon(.white, width: 0.18, dash: true, ring(.zero, 34))
        ribbon(.white, width: 0.18, dash: true, ring(.zero, 98))
        for index in 0..<24 where index % 6 != 0 {
            let angle = Float(index) / 24 * 2 * .pi, spot = polar(index.isMultiple(of: 2) ? 98 : 34, angle, 0.0345)
            groundPrint(.arrow, on: RaceFrame(origin: spot, yaw: atan2(-sin(angle), cos(angle)) + .pi), width: 2.6, reach: .always)
        }
    }

    private func padHorizon() throws {
        let skin = cliffMaterial(scale: 0.028, depth: 1.3)
        for chunk in DesertChunk.load() where chunk.distant {
            let mesh: MeshResource
            if skin is ShaderGraphMaterial { mesh = try chunk.mesh() } else { mesh = try chunk.plain().resource(name: "canyon") }
            let entity = ModelEntity(mesh: mesh, materials: [skin])
            entity.name = "desert.mesa"
            entity.scale = [0.74, 0.86, 0.74]
            root.addChild(entity)
        }
        try hangSky()
    }

    private func padScrub() {
        var dice = RaceDice(515)
        let stands = [20.0, 90, 160, 270].map { $0 * .pi / 180 }
        for index in 0..<210 {
            let angle = dice.roll(0, 2 * .pi), out = dice.roll(0, 1), spot = SIMD2(cos(angle), sin(angle)) * (Double(rim) + 14 + out * out * 90)
            guard out > 0.45 || !stands.contains(where: { abs(raceAngle($0 - angle)) < 0.34 }) else { continue }
            let kind = dice.roll(), yaw = dice.float(0, 6), size = dice.float(0.8, 1.3)
            if kind < 0.16 { saguaro(at: spot, height: 5.4 * size, arms: dice.pick(4), seed: 900 + index) }
            else if kind < 0.30 { juniper(at: spot, height: 3.1 * size, seed: 1_300 + index) }
            else { desertPlant([.sage, .yucca, .bunch, .pear][dice.pick(4)], at: spot, width: 1.7 * size, height: 1.2 * size, yaw: yaw, cards: 3) }
        }
    }

    private func padTexture() -> TextureResource? {
        let side = 2_048, scale = 240 / Float(side)
        var light = [Float](repeating: 1, count: side * side)
        for index in 0..<(side * side) {
            let spot = SIMD2<Double>(Double((Float(index % side) + 0.5) * scale - 120), Double((Float(index / side) + 0.5) * scale - 120))
            let x = Int((spot.x - shade.origin.x) / shade.texel), y = Int((spot.y - shade.origin.y) / shade.texel)
            if x >= 0, y >= 0, x < shade.width, y < shade.height { light[index] = shade.light[y * shade.width + x] }
        }
        let gray = CGColorSpaceCreateDeviceGray()
        var ink = [UInt8](repeating: 0, count: side * side)
        ink.withUnsafeMutableBytes { buffer in
            guard let cg = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side, space: gray, bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            cg.translateBy(x: 0, y: CGFloat(side))
            cg.scaleBy(x: 1 / CGFloat(scale), y: -1 / CGFloat(scale))
            cg.translateBy(x: 120, y: 120)
            var dice = RaceDice(88)
            cg.setBlendMode(.normal)
            func arc(_ centre: CGPoint, _ radius: Double, _ from: Double, _ sweep: Double, _ alpha: Double) {
                for tyre in [-0.8, 0.8] {
                    cg.setStrokeColor(UIColor(white: 1, alpha: alpha).cgColor)
                    cg.setLineWidth(dice.roll(0.18, 0.34))
                    cg.addArc(center: centre, radius: max(2, radius + tyre), startAngle: from, endAngle: from + sweep, clockwise: false)
                    cg.strokePath()
                }
            }
            for x in [62.0, -62] {
                for _ in 0..<90 { arc(CGPoint(x: x + dice.roll(-1.6, 1.6), y: dice.roll(-1.6, 1.6)), dice.roll(11.5, 19), dice.roll(0, 6.28), dice.roll(0.8, 4.6), dice.roll(0.10, 0.42)) }
            }
            for _ in 0..<230 {
                let angle = dice.roll(0, 6.28), reach = dice.roll(22, 98)
                arc(CGPoint(x: cos(angle) * reach, y: sin(angle) * reach), dice.roll(8, 40), dice.roll(0, 6.28), dice.roll(0.3, 1.9), dice.roll(0.08, 0.36))
            }
            for _ in 0..<110 { arc(.zero, dice.roll(26, 101), dice.roll(0, 6.28), dice.roll(0.3, 1.5), dice.roll(0.08, 0.34)) }
        }
        var patch = [UInt8](repeating: 0, count: side * side)
        let slab = 14 / scale
        for row in 0..<side {
            for column in 0..<side {
                let u = Float(column).truncatingRemainder(dividingBy: slab), v = Float(row).truncatingRemainder(dividingBy: slab)
                if u < 1.4 || v < 1.4 { patch[row * side + column] = 150 }
                else if (Int(Float(column) / slab) &* 7 &+ Int(Float(row) / slab) &* 13) % 9 == 0 { patch[row * side + column] = 58 }
            }
        }
        return shade.composite(width: side, height: side) { index in
            (UInt8(max(0, min(1, light[index])) * 255), ink[index], patch[index], 0)
        }
    }

    private func padRim() throws {
        let count = 96
        let concrete = concreteFinish(), kerb = finish("curb.accent") { RaceSurfaces.solid(RaceSurfaces.ui(style.kerb.strong), roughness: 0.6) }
        let light = finish("curb.white") { RaceSurfaces.solid(RaceSurfaces.ui(style.kerb.light), roughness: 0.6) }
        func arc(_ from: Float, _ to: Float, outward: Bool) -> [RaceFrame] {
            (0...2).map { step in
                let angle = from + (to - from) * Float(step) / 2, radial = SIMD3<Float>(cos(angle), 0, sin(angle)), ahead = SIMD3<Float>(-sin(angle), 0, cos(angle))
                return RaceFrame(origin: .zero, right: radial, forward: outward ? -ahead : ahead)
            }
        }
        let shape: [SIMD2<Float>] = [[0, -0.1], [0, 0.10], [0.17, 0.30], [0.235, 0.86], [0.26, 0.90], [0.40, 0.90], [0.425, 0.86], [0.49, 0.30], [0.66, 0.10], [0.66, -0.1]]
        for index in 0..<count {
            let a = Float(index) / Float(count) * 2 * .pi, b = Float(index + 1) / Float(count) * 2 * .pi, gap: Float = 0.0002
            let along = Double((a + b) / 2) / (2 * .pi) * track.length
            let frames = Array(arc(a + gap, b - gap, outward: true).reversed())
            draw(concrete, along: along, reach: .always) { $0.sweep(frames, profile: shape.map { [self.rim + 1.46 + $0.x, $0.y] }) }
            draw(index.isMultiple(of: 2) ? kerb : light, along: along, reach: .always) { mesh in
                mesh.sweep(frames, profile: [[self.rim + 0.2, 0.026], [self.rim + 0.45, 0.05], [self.rim + 0.8, 0.05], [self.rim + 1.05, 0.022]], smooth: true)
            }
        }
        for index in 0..<32 {
            let a = Float(index) / 32 * 2 * .pi, b = Float(index + 1) / 32 * 2 * .pi
            let design: RacePrint = [.stripDark, .stripOrange, .stripWhite, .stripOrange][index % 4]
            draw(printFinish(), along: Double(a) / (2 * .pi) * track.length, reach: .always) { mesh in
                let steps = 6, tile = design.tile
                for step in 0..<steps {
                    let p = Float(step) / Float(steps), q = Float(step + 1) / Float(steps)
                    let u = tile.low.x + (tile.high.x - tile.low.x) * p, v = tile.low.x + (tile.high.x - tile.low.x) * q
                    let one = a + (b - a) * p, two = a + (b - a) * q, low = self.rim + 1.55, top = self.rim + 1.70
                    mesh.quad(self.polar(low, one, 0.22), self.polar(low, two, 0.22), self.polar(top, two, 0.84), self.polar(top, one, 0.84), tile: RaceTile(low: [u, tile.low.y], high: [v, tile.high.y]))
                }
            }
        }
        let rubber = finish("circuit.tyres") { RaceSurfaces.solid(UIColor(white: 0.045, alpha: 1), roughness: 0.82) }
        for run in 0..<10 {
            let middle = (Float(run) + 0.5) / 10 * 2 * .pi + 0.1
            for index in 0..<20 {
                let angle = middle + (Float(index) - 9.5) * 0.66 / (rim + 2.6), frame = RaceFrame(origin: polar(rim + 2.62, angle, -0.05))
                let paint = index / 5 % 2 == 0 ? kerb : light
                for (from, to, finish) in [(0, 3, rubber), (3, 5, paint)] {
                    draw(finish, along: Double(angle) / (2 * .pi) * track.length, reach: .always) { mesh in
                        var profile = [SIMD2<Float>]()
                        for tyre in from..<to {
                            let y = Float(tyre) * 0.235
                            profile += [[0.275, y], [0.32, y + 0.06], [0.32, y + 0.175]]
                        }
                        profile.append([0.275, Float(to) * 0.235])
                        if to == 5 { profile.append([0.16, Float(to) * 0.235 - 0.01]) }
                        mesh.lathe(frame, profile: profile, sides: 8)
                    }
                }
            }
        }
    }

    private func padIsland() {
        let kerb = finish("curb.accent") { RaceSurfaces.solid(RaceSurfaces.ui(style.kerb.strong), roughness: 0.6) }
        let light = finish("curb.white") { RaceSurfaces.solid(RaceSurfaces.ui(style.kerb.light), roughness: 0.6) }
        let gravel = finish("pad.island") { RaceSurfaces.textured("ground_gravel_diff.jpg", relief: "ground_gravel_norm.jpg", tint: UIColor(red: 1, green: 0.86, blue: 0.70, alpha: 1), scale: 0.5, roughness: 0.95) }
        let edge = island - 1.46
        draw(gravel, along: 0, reach: .always) { mesh in
            mesh.lathe(RaceFrame(), profile: [[self.island - 0.3, 0.03], [edge - 0.5, 0.10], [edge - 1.6, 0.36], [1.2, 0.62], [0, 0.66]], sides: 40)
            for index in mesh.positions.indices { mesh.uvs[index] = [mesh.positions[index].x, mesh.positions[index].z] }
        }
        for index in 0..<24 {
            let a = Float(index) / 24 * 2 * .pi, b = Float(index + 1) / 24 * 2 * .pi
            draw(index.isMultiple(of: 2) ? kerb : light, along: 0, reach: .always) { mesh in
                for (r0, h0, r1, h1) in [(edge, Float(0.02), edge - 0.10, Float(0.42)), (edge - 0.10, 0.42, edge - 0.42, 0.42)] {
                    mesh.quad(self.polar(r0, b, h0), self.polar(r0, a, h0), self.polar(r1, a, h1), self.polar(r1, b, h1))
                }
            }
        }
        padMast()
    }

    private func padMast() {
        let metal = metalFinish(), dark = darkFinish(), top: Float = 17
        draw(metal, along: 0, reach: .always) { mesh in
            func radius(_ y: Float) -> Float { 1.15 - 0.65 * (y - 0.4) / (top - 0.4) }
            for index in 0..<3 {
                let a = Float(index) / 3 * 2 * .pi, b = Float(index + 1) / 3 * 2 * .pi
                mesh.tube(self.polar(radius(0.4), a, 0.4), self.polar(radius(top), a, top), radius: 0.09, sides: 6)
                for step in 0..<11 {
                    let y = 0.8 + Float(step) * 1.45, next = min(top, y + 1.45)
                    mesh.tube(self.polar(radius(y), a, y), self.polar(radius(y), b, y), radius: 0.035, sides: 4)
                    mesh.tube(self.polar(radius(y), a, y), self.polar(radius(next), b, next), radius: 0.035, sides: 4)
                }
            }
        }
        for index in 0..<3 {
            let angle = Float(index) / 3 * 2 * .pi + 0.4
            let frame = RaceFrame(origin: polar(2.1, angle, 12.4), yaw: atan2(cos(angle), sin(angle)))
            banner(index == 1 ? .boardOrange : .boardDark, on: frame, width: 7.2, height: 3.6, reach: .always)
        }
        let lamp = finish("pad.flood") { RaceSurfaces.light(UIColor(red: 1, green: 0.96, blue: 0.88, alpha: 1), intensity: 3) }
        for index in 0..<6 {
            let angle = Float(index) / 6 * 2 * .pi, frame = RaceFrame(origin: polar(1.1, angle, top + 0.5), yaw: atan2(cos(angle), sin(angle))).tipped(0.5)
            draw(dark, along: 0, reach: .always) { $0.box(frame, size: [0.9, 0.62, 0.22], bevel: 0.04, base: true) }
            draw(lamp, along: 0, reach: .always) { $0.panel(frame.moved(0, 0, 0.115), width: 0.76, height: 0.48) }
        }
        for index in 0..<8 { padCable(from: polar(0.6, Self.towerAngle(index), top - 0.3), to: polar(rim + 5.0, Self.towerAngle(index), 19.4), lamp: lamp) }
        shade.cast(.post, at: .zero, width: 2.2, height: 17, strength: 0.7)
        shade.contact(.zero, radius: 5, strength: 0.35)
    }

    private static func towerAngle(_ index: Int) -> Float { (Float(index) + 0.5) / 8 * 2 * .pi + 0.12 }

    private func padCable(from: SIMD3<Float>, to: SIMD3<Float>, lamp: RaceFinish) {
        let long = simd_distance(from, to), count = Int(long / 1.7)
        func at(_ t: Float) -> SIMD3<Float> { from + (to - from) * t - [0, 26 * t * (1 - t), 0] }
        draw(darkFinish(), along: 0, reach: .always) { mesh in
            for step in 0..<28 { mesh.tube(at(Float(step) / 28), at(Float(step + 1) / 28), radius: 0.035, sides: 4) }
        }
        let cloths = [finish("kit.seats") { RaceSurfaces.solid(UIColor(red: 0.80, green: 0.22, blue: 0.05, alpha: 1), roughness: 0.55) },
                      finish("kit.shell") { RaceSurfaces.solid(UIColor(white: 0.82, alpha: 1), roughness: 0.6) }]
        for index in 1..<count {
            let a = at((Float(index) - 0.30) / Float(count)), b = at((Float(index) + 0.30) / Float(count)), tip = (a + b) / 2 - [0, 1.35, 0]
            draw(cloths[index % 2], along: 0, reach: .always) { mesh in
                mesh.quad(a, tip, tip + [0.001, 0, 0.001], b)
                mesh.quad(b, tip, tip + [0.001, 0, 0.001], a)
            }
            if index % 3 == 0 { draw(lamp, along: 0, reach: .always) { $0.box(RaceFrame(origin: at((Float(index) + 0.5) / Float(count)) - [0, 0.14, 0]), size: [0.16, 0.20, 0.16], base: true) } }
        }
    }

    private func padStands() {
        for stand in RacePadSite.stands {
            grandstand(at: stand.spot, facing: facing(from: stand.spot, toward: .zero), base: -0.15, width: Float(stand.size.x), rows: stand.size.y > 12 ? 16 : 12, roof: true, seed: stand.index)
        }
        landmarks.insert("grandstand")
        let colors = [UIColor(red: 0.72, green: 0.13, blue: 0.08, alpha: 1), UIColor(red: 0.07, green: 0.25, blue: 0.46, alpha: 1), UIColor(red: 0.86, green: 0.47, blue: 0.07, alpha: 1), UIColor(red: 0.30, green: 0.33, blue: 0.36, alpha: 1)]
        for crate in RacePadSite.crates {
            let (cluster, index) = crate.index.quotientAndRemainder(dividingBy: 4), spot = crate.spot
            let yaw = facing(from: spot, toward: .zero) + .pi / 2 + Float(index % 3) * 0.05
            for level in 0..<Int((crate.height / 2.6).rounded()) {
                container(at: RaceFrame(origin: flat(spot, height: Float(ground.height(at: spot)) + Float(level) * 2.6), yaw: yaw + Float(level) * 0.03), color: colors[(index * 3 + level + cluster) % 4], reach: .always)
            }
            shade.prism(spot, size: SIMD2(crate.size.y, crate.size.x), yaw: yaw, height: crate.height)
            featureCount += 1
        }
        for board in RacePadSite.boards {
            billboard(board.index.isMultiple(of: 2) ? .boardDark : .boardOrange, at: board.spot, yaw: facing(from: board.spot, toward: .zero), width: Float(board.size.x), height: Float(board.height - RacePadSite.boardLegs), legs: Float(RacePadSite.boardLegs))
        }
        for index in 0..<8 {
            let angle = Double(Self.towerAngle(index)), spot = SIMD2(cos(angle), sin(angle)) * (Double(rim) + 5.2)
            floodTower(at: spot, yaw: facing(from: spot, toward: .zero))
        }
        for index in 0..<24 {
            let angle = (Double(index) + 0.25) / 24 * 2 * .pi, spot = SIMD2(cos(angle), sin(angle)) * (Double(rim) + 3.7)
            flag(index.isMultiple(of: 2) ? .flagOrange : .flagDark, at: spot, yaw: facing(from: spot, toward: .zero) + .pi / 2 + 0.3, height: 5.0)
        }
    }

    func floodTower(at spot: SIMD2<Double>, yaw: Float, height: Float = 20) {
        let frame = RaceFrame(origin: onGround(spot, ground, height: 0), yaw: yaw), metal = metalFinish(), dark = darkFinish()
        draw(metal, at: spot, reach: .always) { mesh in
            mesh.tube(frame.point(0, -0.3, 0), frame.point(0, height, 0), radius: 0.24, tip: 0.13, sides: 10)
            for y: Float in [0, 0.95] { mesh.tube(frame.point(-1.7, height - 0.2 + y, 0.12), frame.point(1.7, height - 0.2 + y, 0.12), radius: 0.05, sides: 5) }
        }
        let lamp = finish("pad.flood") { RaceSurfaces.light(UIColor(red: 1, green: 0.96, blue: 0.88, alpha: 1), intensity: 3) }
        for row in 0..<2 {
            for column in 0..<4 {
                let head = frame.moved((Float(column) - 1.5) * 0.9, height - 0.1 + Float(row) * 0.95, 0.3).tipped(-0.45)
                draw(dark, at: spot, reach: .always) { $0.box(head, size: [0.72, 0.62, 0.24], bevel: 0.05, base: true) }
                draw(lamp, at: spot, reach: .always) { $0.panel(head.moved(0, 0, 0.125), width: 0.60, height: 0.50) }
            }
        }
        shade.cast(.post, at: spot, width: 1.1, height: Double(height), strength: 0.75)
        featureCount += 1
    }
}
