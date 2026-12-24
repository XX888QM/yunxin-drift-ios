import RealityKit
import UIKit
import simd

enum DesertPlant: Int {
    case sage, bunch, bramble, yucca, ocotillo, goldenbush, juniper, marram, bloom, tumbleweed, creosote, pear

    var tile: RaceTile { RaceTile(column: rawValue % 4, row: rawValue / 4, columns: 4, rows: 3, inset: 0.004) }
}

extension RaceStage {
    static let desertYards: [(along: Double, lateral: Double, radius: Double)] = [(742, 27, 17.5), (793, 30, 12), (806, 30, 12), (820, 30, 13), (776, 22, 4), (1_040, 25, 4.5), (1_043, 22, 4), (1_392, 11, 5), (1_392, -11, 5)]

    func isBare(_ spot: SIMD2<Double>) -> Bool {
        guard (DesertGround.shared?.rock(at: spot) ?? 0) < 0.12 else { return false }
        let hit = lane.locate(spot), along = hit.along > track.length / 2 ? hit.along - track.length : hit.along
        if along > -48, along < 88, hit.distance < 35 { return false }
        if along > 690, along < 832, hit.lateral > 9, hit.lateral < 20 { return false }
        if along > 826, along < 862, hit.lateral > 9, hit.lateral < 62 { return false }
        return !Self.desertYards.contains { simd_distance(lane.frame(at: $0.along).plan($0.lateral), spot) < $0.radius }
    }

    func desertPlant(_ kind: DesertPlant, at spot: SIMD2<Double>, width: Float, height: Float, yaw: Float, cards: Int) {
        let base = onGround(spot, ground, height: -0.04)
        func grow(_ count: Int, _ mesh: inout RaceKitMesh) {
            for index in 0..<count {
                let angle = yaw + Float(index) / Float(count) * .pi, right = SIMD3<Float>(cos(angle), 0, sin(angle)) * width
                mesh.card(base, right: right, height: height, tile: index.isMultiple(of: 2) ? kind.tile : kind.tile.mirrored,
                          lean: [sin(angle * 3) * height * 0.06, 0, cos(angle * 2) * height * 0.06], sway: 1, depth: 0.28)
            }
        }
        draw(desertCards(), at: spot, reach: .close) { grow(cards, &$0) }
        if height > 0.95 { draw(desertCards(), at: spot, reach: RaceReach.close.beyond(to: 420)) { grow(height > 1.7 ? 3 : 2, &$0) } }
        shade.cast(.shrub, at: spot, width: Double(width) * 0.85, height: Double(height) * 0.8, strength: 0.62)
        shade.contact(spot, radius: Double(width) * 0.52, strength: 0.6)
    }

    private static let ribs: TextureResource? = RaceTextures.draw("desert.ribs", width: 128, height: 256) { cg, bounds in
        UIColor(red: 0.35, green: 0.41, blue: 0.23, alpha: 1).setFill()
        cg.fill(bounds)
        var dice = RaceDice(8)
        for column in 0..<128 {
            let t = abs(CGFloat(column) / 64 - 1)
            UIColor(red: 0.05, green: 0.08, blue: 0.03, alpha: 0.78 * pow(t, 2.4)).setFill()
            cg.fill(CGRect(x: CGFloat(column), y: 0, width: 1, height: 256))
        }
        for row in 0..<16 {
            let y = CGFloat(row) * 16 + 8
            UIColor(red: 0.80, green: 0.72, blue: 0.52, alpha: 0.9).setFill()
            cg.fillEllipse(in: CGRect(x: 60, y: y - 3, width: 8, height: 6))
            cg.setStrokeColor(UIColor(red: 0.88, green: 0.80, blue: 0.62, alpha: 0.75).cgColor)
            cg.setLineWidth(1.4)
            for _ in 0..<9 {
                cg.move(to: CGPoint(x: 64, y: y))
                cg.addLine(to: CGPoint(x: 64 + dice.roll(-24, 24), y: y + dice.roll(-9, 9)))
            }
            cg.strokePath()
        }
    }

    private static let saguaroShade: RaceSilhouette = {
        let image = RaceTextures.image(width: 96, height: 96, opaque: false) { cg, _ in
            cg.setStrokeColor(UIColor.black.cgColor)
            cg.setLineCap(.round)
            cg.setLineWidth(15)
            cg.move(to: CGPoint(x: 48, y: 96))
            cg.addLine(to: CGPoint(x: 48, y: 9))
            cg.strokePath()
            cg.setLineWidth(11)
            for (x, low, high) in [(CGFloat(17), CGFloat(58), CGFloat(30)), (78, 48, 22)] {
                cg.move(to: CGPoint(x: 48, y: low))
                cg.addQuadCurve(to: CGPoint(x: x, y: low - 14), control: CGPoint(x: x, y: low))
                cg.addLine(to: CGPoint(x: x, y: high))
            }
            cg.strokePath()
        }
        return image.flatMap { RaceSilhouette(image: $0) } ?? .post
    }()

    func saguaro(at spot: SIMD2<Double>, height: Float, arms: Int, seed: Int) {
        var dice = RaceDice(seed &* 31 + 5)
        let skin = finish("desert.saguaro") {
            var material = RaceSurfaces.solid(.white, roughness: 0.8)
            if let ribs = Self.ribs { material.baseColor = .init(tint: UIColor(red: 1, green: 0.98, blue: 0.9, alpha: 1), texture: .init(ribs, sampler: RaceSurfaces.tiling)) }
            material.specular = .init(floatLiteral: 0.25)
            return material
        }
        let base = onGround(spot, ground, height: -0.25), girth = height * dice.float(0.040, 0.050)
        let lean = SIMD3<Float>(dice.float(-0.03, 0.03), 0, dice.float(-0.03, 0.03))
        func column(_ path: [(SIMD3<Float>, Float)], _ sides: Int, _ mesh: inout RaceKitMesh) {
            let first = UInt32(mesh.positions.count), ring = UInt32(sides + 1)
            var gone: Float = 0
            for (index, (centre, radius)) in path.enumerated() {
                let ahead = path[min(path.count - 1, index + 1)].0 - path[max(0, index - 1)].0
                let axis = simd_normalize(ahead), u = simd_normalize(simd_cross(abs(axis.z) > 0.9 ? [0, 1, 0] : [0, 0, 1], axis)), v = simd_cross(axis, u)
                if index > 0 { gone += simd_distance(centre, path[index - 1].0) }
                let slope = index == 0 ? 0 : (path[index - 1].1 - radius) / max(0.02, simd_distance(centre, path[index - 1].0))
                for side in 0...sides {
                    let angle = Float(side) / Float(sides) * 2 * .pi, out = u * cos(angle) + v * sin(angle)
                    mesh.vertex(centre + out * radius, simd_normalize(out + axis * min(3, slope)), [Float(side) / Float(sides) * 11, gone * 1.1])
                }
            }
            for index in 0..<UInt32(path.count - 1) {
                for side in 0..<UInt32(sides) {
                    let a = first + index * ring + side
                    mesh.triangle(a, a + 1, a + ring + 1)
                    mesh.triangle(a, a + ring + 1, a + ring)
                }
            }
        }
        func tip(_ from: SIMD3<Float>, _ to: SIMD3<Float>, _ radius: Float) -> [(SIMD3<Float>, Float)] {
            let axis = simd_normalize(to - from)
            return [(from, radius * 0.86), (from + (to - from) * 0.35, radius), (to - axis * radius, radius * 0.94), (to - axis * radius * 0.35, radius * 0.72), (to, radius * 0.08)]
        }
        var limbs = [tip(base, base + (SIMD3(0, 1, 0) + lean) * height, girth)]
        for index in 0..<arms {
            let angle = Float(index) * 2.5 + dice.float(0, 1.2), low = height * dice.float(0.34, 0.56), out = girth * dice.float(2.6, 3.6), rise = height * dice.float(0.16, 0.38), thick = girth * dice.float(0.58, 0.74)
            let way = SIMD3<Float>(cos(angle), 0, sin(angle)), root = base + (SIMD3(0, 1, 0) + lean) * low
            let elbow = root + way * out + [0, thick * 0.9, 0]
            limbs.append([(root + way * girth * 0.4, thick * 0.7), (root + way * out * 0.62 + [0, thick * 0.05, 0], thick * 0.92), (elbow - way * thick * 0.25, thick)]
                         + tip(elbow + [0, thick * 0.6, 0], elbow + [way.x * 0.12, rise, way.z * 0.12], thick).dropFirst())
        }
        draw(skin, at: spot, reach: .close) { mesh in for limb in limbs { column(limb, 11, &mesh) } }
        draw(skin, at: spot, reach: RaceReach.close.beyond(to: 700)) { mesh in for limb in limbs { column([limb[0], limb[limb.count - 3], limb[limb.count - 1]], 5, &mesh) } }
        shade.cast(arms > 0 ? Self.saguaroShade : .post, at: spot, width: Double(height) * (arms > 0 ? 0.48 : 0.36), height: Double(height), strength: 0.82)
        shade.contact(spot, radius: Double(girth) * 3.2, strength: 0.65)
        featureCount += 1
    }

    func juniper(at spot: SIMD2<Double>, height: Float, seed: Int) {
        var dice = RaceDice(seed &* 17 + 3)
        let bark = finish("kit.desert.bark") { RaceSurfaces.solid(UIColor(red: 0.34, green: 0.27, blue: 0.21, alpha: 1), roughness: 0.95) }
        let base = onGround(spot, ground, height: -0.15), wide = height * dice.float(0.85, 1.15)
        var hubs = [SIMD3<Float>]()
        draw(bark, at: spot, reach: .standard) { mesh in
            for index in 0..<5 {
                let angle = Float(index) * 1.3 + dice.float(0, 0.7), knee = base + SIMD3(cos(angle) * wide * 0.12, height * dice.float(0.22, 0.34), sin(angle) * wide * 0.12)
                let end = base + SIMD3(cos(angle + 0.4) * wide * 0.32, height * dice.float(0.52, 0.8), sin(angle + 0.4) * wide * 0.32)
                mesh.tube(base, knee, radius: height * 0.034, tip: height * 0.024, sides: 6)
                mesh.tube(knee, end, radius: height * 0.024, tip: height * 0.008, sides: 5)
                hubs.append(end)
            }
        }
        hubs.append(base + [0, height * 0.72, 0])
        func crown(_ count: Int, _ size: Float, _ mesh: inout RaceKitMesh) {
            let tile = DesertPlant.juniper.tile
            for index in 0..<count {
                let hub = hubs[index % hubs.count]
                let out = simd_normalize(SIMD3<Float>(dice.float(-1, 1), dice.float(-0.35, 1), dice.float(-1, 1)))
                let centre = hub + out * SIMD3(wide * 0.17, height * 0.15, wide * 0.17), turn = dice.float(0, 6.28), scale = size * dice.float(0.8, 1.2)
                let right = SIMD3<Float>(cos(turn), dice.float(-0.3, 0.3), sin(turn)) * scale, up = simd_normalize(simd_cross(right, out) + [0, 0.7, 0]) * scale
                let lit = simd_normalize(centre - base - [0, height * 0.35, 0]), light = 0.35 + 0.65 * max(0, min(1, (centre.y - base.y) / height))
                let first = UInt32(mesh.positions.count)
                for (sx, sy, u, w) in [(Float(-0.5), Float(-0.5), tile.low.x, tile.low.y), (0.5, -0.5, tile.high.x, tile.low.y), (0.5, 0.5, tile.high.x, tile.high.y), (-0.5, 0.5, tile.low.x, tile.high.y)] {
                    mesh.vertex(centre + right * sx + up * sy, simd_normalize(lit + right / scale * sx * 0.5 + up / scale * sy * 0.5), [u, w], [0.4, light])
                }
                mesh.triangle(first, first + 1, first + 2)
                mesh.triangle(first, first + 2, first + 3)
            }
        }
        draw(desertCards(), at: spot, reach: .close) { crown(20, wide * 0.46, &$0) }
        draw(desertCards(), at: spot, reach: RaceReach.close.beyond(to: 700)) { crown(7, wide * 0.68, &$0) }
        shade.cast(.crown, at: spot, width: Double(wide), height: Double(height))
        shade.contact(spot, radius: Double(wide) * 0.45, strength: 0.6)
        featureCount += 1
    }

    private func isDune(_ spot: RaceSpot) -> Bool { spot.lateral > 0 && spot.along > 920 && spot.along < 1_160 }

    func plantDesert() {
        let brush = desertPlant, sand = { (spot: SIMD2<Double>) in DesertGround.shared?.sand(at: spot) ?? 0 }
        scatter(1_250, seed: 1, offset: 10.8...24, spacing: 1.7, clearance: 10.6, where: { self.isBare($0.position) && !self.isDune($0) }) { spot, dice in
            let roll = dice.roll(), yaw = dice.float(0, 3)
            if roll < 0.42 { let s = dice.float(0.55, 1.05); brush(.bunch, spot.position, s * 1.15, s, yaw, 3) }
            else if roll < 0.62 { let s = dice.float(0.7, 1.35); brush(.sage, spot.position, s * 1.35, s, yaw, 3) }
            else if roll < 0.76 { let s = dice.float(0.8, 1.5); brush(.creosote, spot.position, s * 1.05, s, yaw, 3) }
            else if roll < 0.87 { let s = dice.float(0.6, 1.0); brush(.goldenbush, spot.position, s * 1.3, s, yaw, 3) }
            else { let s = dice.float(0.8, 1.5); brush(.bramble, spot.position, s * 1.3, s * 1.25, yaw, 2) }
        }
        scatter(900, seed: 2, offset: 22...95, spacing: 3.6, clearance: 12, where: { self.isBare($0.position) && !self.isDune($0) }) { spot, dice in
            let s = dice.float(1.0, 2.1), roll = dice.roll()
            brush(roll < 0.42 ? .sage : roll < 0.74 ? .creosote : roll < 0.88 ? .goldenbush : .bramble, spot.position, s * 1.35, s, dice.float(0, 3), 2)
        }
        scatter(46, seed: 3, offset: 13...44, spacing: 11, clearance: 12.4, where: { self.isBare($0.position) && !self.isDune($0) }) { spot, dice in
            let tall = dice.float(3.0, 4.8)
            brush(.ocotillo, spot.position, tall * 0.92, tall, dice.float(0, 3), 3)
        }
        var blooms = [SIMD2<Double>]()
        scatter(96, seed: 4, offset: 11.6...38, spacing: 6, clearance: 11.2, where: { self.isBare($0.position) && !self.isDune($0) }) { spot, dice in
            if dice.roll() < 0.5 { let s = dice.float(1.2, 2.1); brush(.pear, spot.position, s * 1.15, s, dice.float(0, 3), 3) }
            else if dice.roll() < 0.3, !blooms.contains(where: { simd_distance($0, spot.position) < 45 }) {
                blooms.append(spot.position)
                let s = dice.float(2.3, 3.1)
                brush(.bloom, spot.position, s, s, dice.float(0, 3), 3)
            } else { let s = dice.float(1.0, 1.8); brush(.yucca, spot.position, s * 1.15, s, dice.float(0, 3), 4) }
        }
        let groves: [(Double, Double, Int, Double)] = [(40, 330, 16, 0), (500, 700, 24, 0), (680, 900, 14, -1), (858, 966, 9, 1), (1_120, 1_330, 18, 0), (1_470, 1_660, 46, 0), (1_730, 1_930, 14, 1), (1_950, 2_090, 10, -1)]
        for (index, grove) in groves.enumerated() {
            scatter(grove.2, seed: 20 + index, from: grove.0, to: grove.1, side: grove.3, offset: 13.5...78, spacing: 8, clearance: 13, where: { self.isBare($0.position) && sand($0.position) < 0.2 }) { spot, dice in
                let tall = dice.float(3.6, 8.6)
                saguaro(at: spot.position, height: tall, arms: tall < 4.6 ? 0 : dice.pick(4), seed: spot.index + index * 100)
            }
        }
        scatter(44, seed: 40, offset: 15...80, spacing: 12, clearance: 14.5, where: { self.isBare($0.position) && sand($0.position) < 0.15 }) { spot, dice in
            juniper(at: spot.position, height: dice.float(2.6, 5.0), seed: spot.index)
        }
        scatter(110, seed: 50, from: 925, to: 1_155, side: 1, offset: 10.9...58, spacing: 2.6, clearance: 10.8, where: { place in
            let around = [SIMD2(7.0, 0), SIMD2(-7, 0), SIMD2(0, 7), SIMD2(0, -7)].map { self.ground.height(at: place.position + $0) }
            return self.isBare(place.position) && (place.distance < 15 || self.ground.height(at: place.position) < around.reduce(0, +) / 4 - 0.12)
        }) { spot, dice in
            let s = dice.float(0.55, 1.15)
            brush(.marram, spot.position, s * 1.35, s, dice.float(0, 3), 3)
        }
    }
}
