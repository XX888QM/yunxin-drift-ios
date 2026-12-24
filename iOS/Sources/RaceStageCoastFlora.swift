import RealityKit
import UIKit
import simd

enum RaceCoastPlant {
    case frond, frondWild, frondDry, pine, cypress, bougainvillea, olive, agave, marram, carpet, skirt, oleander, broom

    var tile: RaceTile {
        func cell(_ column: Float, _ row: Float, _ tall: Float = 1) -> RaceTile {
            RaceTile(low: SIMD2(column, 4 - row - tall) / 4 + 0.0016, high: SIMD2(column + 1, 4 - row) / 4 - 0.0016)
        }
        switch self {
        case .frond: return cell(0, 0, 2)
        case .frondWild: return cell(1, 0, 2)
        case .frondDry: return cell(2, 0, 2)
        case .pine: return cell(3, 0)
        case .cypress: return cell(3, 1)
        case .bougainvillea: return cell(0, 2)
        case .olive: return cell(1, 2)
        case .agave: return cell(2, 2)
        case .marram: return cell(3, 2)
        case .carpet: return cell(0, 3)
        case .skirt: return cell(1, 3)
        case .oleander: return cell(2, 3)
        case .broom: return cell(3, 3)
        }
    }
}

extension RaceKitMesh {
    mutating func leafCard(_ centre: SIMD3<Float>, right: SIMD3<Float>, up: SIMD3<Float>, normal: SIMD3<Float>, tile: RaceTile, sway: Float, light: Float, root: Float? = nil, round: Float = 0.7) {
        let level = simd_normalize(right), rise = simd_normalize(up)
        let first = UInt32(positions.count)
        for (sx, sy, u, v) in [(Float(-0.5), Float(-0.5), tile.low.x, tile.low.y), (0.5, -0.5, tile.high.x, tile.low.y), (0.5, 0.5, tile.high.x, tile.high.y), (-0.5, 0.5, tile.low.x, tile.high.y)] {
            vertex(centre + right * sx + up * sy, simd_normalize(normal + level * sx * round + rise * sy * 0.5), [u, v], [sy > 0 ? sway : sway * 0.6, sy > 0 ? light : (root ?? light * 0.8)])
        }
        triangle(first, first + 1, first + 2)
        triangle(first, first + 2, first + 3)
    }

    mutating func frond(_ root: SIMD3<Float>, yaw: Float, pitch: Float, length: Float, droop: Float, tile: RaceTile, segments: Int, light: Float, wide: Float = 0.5) {
        let out = SIMD3<Float>(cos(yaw), 0, sin(yaw)), side = SIMD3<Float>(-sin(yaw), 0, cos(yaw))
        var point = root, angle = pitch
        let step = length / Float(segments), half = length * wide / 2
        let middle = (tile.low.x + tile.high.x) / 2
        var last: UInt32 = 0
        for index in 0...segments {
            let t = Float(index) / Float(segments)
            let up = simd_normalize(-out * sin(angle) + [0, cos(angle), 0])
            let fold = half * (0.26 + 0.40 * t), reach = half * 0.93
            let v = tile.low.y + (tile.high.y - tile.low.y) * t
            let sway = t * t * 1.3, shine = light * (0.62 + 0.38 * t)
            let first = vertex(point - side * reach - up * fold, simd_normalize(up * 0.8 - side * 0.55 + [0, 0.25, 0]), [tile.low.x, v], [sway * 1.25, shine])
            vertex(point, simd_normalize(up + [0, 0.35, 0]), [middle, v], [sway, shine])
            vertex(point + side * reach - up * fold, simd_normalize(up * 0.8 + side * 0.55 + [0, 0.25, 0]), [tile.high.x, v], [sway * 1.25, shine])
            if index > 0 {
                triangle(last, last + 1, first + 1)
                triangle(last, first + 1, first)
                triangle(last + 1, last + 2, first + 2)
                triangle(last + 1, first + 2, first + 1)
            }
            last = first
            angle -= droop * (0.35 + 1.3 * t) / Float(segments)
            point += (out * cos(angle) + [0, sin(angle), 0]) * step
        }
    }
}

extension RaceStage {
    func palm(at spot: SIMD2<Double>, height: Float = 8.5, seed: Int, lean: SIMD2<Float>? = nil, base: Float? = nil, casts: Bool = true) {
        var dice = RaceDice(seed &* 31 &+ 5)
        let foot = base.map { flat(spot, height: $0) } ?? onGround(spot, ground, height: -0.15)
        let tilt = lean ?? SIMD2(dice.float(-0.9, 0.9), dice.float(-0.9, 0.9)), turn = dice.float(0, 6.28)
        func trunk(_ t: Float) -> SIMD3<Float> { foot + [tilt.x * t * t, height * t, tilt.y * t * t] }
        func stem(_ mesh: inout RaceKitMesh, _ sides: Int, _ rings: Int) {
            let tile = RaceCoastCell.palmBark.tile, size = tile.high - tile.low
            var last: UInt32 = 0
            for ring in 0...rings {
                let t = Float(ring) / Float(rings), centre = trunk(t)
                let radius = 0.155 + 0.13 * pow(1 - min(1, t * 5), 2) + 0.055 * RaceTerrain.bulge(t)
                let first = UInt32(mesh.positions.count)
                for side in 0...sides {
                    let share = Float(side) / Float(sides), angle = share * 2 * .pi, out = SIMD3<Float>(cos(angle), 0, sin(angle))
                    mesh.vertex(centre + out * radius, out, tile.low + size * [min(0.98, share), t * min(1, height / 7.5)], [0, 0.62 + 0.38 * min(1, t * 3)])
                }
                if ring > 0 {
                    for side in 0..<UInt32(sides) {
                        mesh.triangle(last + side, first + side, first + side + 1)
                        mesh.triangle(last + side, first + side + 1, last + side + 1)
                    }
                }
                last = first
            }
        }
        let crown = trunk(1) + [0, 0.12, 0], size = min(4.4, 2.6 + height * 0.17) * dice.float(0.92, 1.1)
        func leaves(_ mesh: inout RaceKitMesh, _ count: Int, _ segments: Int, _ wide: Float) {
            var local = RaceDice(seed &* 17 &+ 3)
            for index in 0..<count {
                let share = (Float(index) + 0.5) / Float(count), yaw = turn + Float(index) * 2.39996 + local.float(-0.14, 0.14)
                let pitch = 1.32 - 1.95 * pow(share, 0.82) + local.float(-0.09, 0.09)
                let tile = index % 3 == 1 ? RaceCoastPlant.frondWild.tile : RaceCoastPlant.frond.tile
                mesh.frond(crown + [0, 0.18 * (1 - share), 0], yaw: yaw, pitch: pitch, length: size * (0.80 + 0.30 * sin(share * .pi)) * local.float(0.93, 1.07), droop: 0.95 + 0.55 * (1 - share),
                           tile: tile, segments: segments, light: 1.04 - 0.50 * share, wide: wide)
            }
            for index in 0..<(count / 5) {
                mesh.frond(crown - [0, 0.12, 0], yaw: turn + Float(index) * 1.31 + 0.6, pitch: -0.78 + local.float(-0.2, 0.2), length: size * 0.66, droop: 0.55, tile: RaceCoastPlant.frondDry.tile, segments: max(2, segments - 2), light: 0.52, wide: wide)
            }
            for index in 0..<2 {
                let angle = turn + Float(index) * .pi / 2, right = SIMD3<Float>(cos(angle), 0, sin(angle))
                mesh.leafCard(crown - [0, 0.62, 0], right: right * 1.25, up: [0, 1.3, 0], normal: [0, 0.3, 0], tile: RaceCoastPlant.skirt.tile, sway: 0, light: 0.6)
            }
        }
        let near = RaceReach.close
        trim(at: spot) { stem(&$0, 7, 6) }
        draw(floraFinish(), at: spot, reach: near) { leaves(&$0, 25, 6, 0.50) }
        draw(floraFinish(), at: spot, reach: near.beyond(to: 900)) { leaves(&$0, 12, 3, 0.66) }
        if casts {
            shade.cast(.palm, at: spot, width: Double(size) * 1.85, height: Double(height + size * 0.35), strength: 0.86)
            shade.contact(spot, radius: 1.3, strength: 0.55)
        }
        featureCount += 1
    }

    private static func palmShade(_ variant: Int) -> TextureResource? {
        RaceTextures.draw("coast.palmshade.\(variant)", width: 128, height: 512, opaque: false) { cg, rect in
            var dice = RaceDice(variant * 31 + 9)
            let wide = rect.width / 11, long = rect.height / 1.36
            func spot(_ p: SIMD3<Float>) -> CGPoint { CGPoint(x: rect.midX + CGFloat(p.x) * wide, y: rect.height - (CGFloat(p.y) / 9 - CGFloat(p.z) / (9 * 3)) * long) }
            UIColor.black.setStroke()
            UIColor.black.setFill()
            cg.setLineCap(.round)
            cg.setLineWidth(wide * 0.42)
            cg.move(to: spot([0, 0, 0]))
            cg.addLine(to: spot([0, 9, 0]))
            cg.strokePath()
            for index in 0..<22 {
                let share = (Float(index) + 0.5) / 22, yaw = Float(index) * 2.39996 + dice.float(-0.14, 0.14)
                var angle = 1.32 - 1.95 * pow(share, 0.82), point = SIMD3<Float>(0, 9.1, 0)
                let step: Float = 4.0 / 9
                for part in 0..<9 {
                    let t = Float(part) / 9, next = point + [sin(yaw) * cos(angle) * step, sin(angle) * step, cos(yaw) * cos(angle) * step]
                    let half = 0.95 * sin(min(1, t * 1.7 + 0.2) * .pi / 2) * (1 - max(0, t - 0.5) * 1.5)
                    cg.setLineWidth(wide * 0.10)
                    for leaf in 0..<3 {
                        let root = point + (next - point) * (Float(leaf) / 3)
                        for side: Float in [-1, 1] where dice.roll() < 0.78 {
                            let long = half * dice.float(0.7, 1.12), rake = dice.float(0.18, 0.55)
                            cg.setLineWidth(wide * CGFloat(dice.float(0.08, 0.19)))
                            cg.move(to: spot(root))
                            cg.addLine(to: spot(root + [cos(yaw) * long * side + sin(yaw) * rake, -0.22 * half, -sin(yaw) * long * side + cos(yaw) * rake]))
                            cg.strokePath()
                        }
                    }
                    cg.setLineWidth(wide * 0.10)
                    cg.move(to: spot(point))
                    cg.addLine(to: spot(next))
                    cg.strokePath()
                    angle -= (0.95 + 0.55 * (1 - share)) * (0.35 + 1.3 * t) / 9
                    point = next
                }
            }
        }
    }

    func frondShade(at spot: SIMD2<Double>, height: Float, seed: Int, paved: Bool) {
        let variant = seed % 3, ink = finish("coast.palmshade.\(variant)") { RaceSurfaces.decal(Self.palmShade(variant), tint: UIColor(red: 0.03, green: 0.035, blue: 0.075, alpha: 1), opacity: 0.48) }
        let sun = atmosphere.sunDirection, way = -simd_normalize(SIMD2(Double(sun.x), Double(sun.z))), side = SIMD2(-way.y, way.x), hit = lane.locate(spot)
        let pace = -simd_dot(way, lane.frame(at: hit.along).right) * (hit.lateral < 0 ? -1 : 1), goal = [1.5, -2.5, 3.4, -0.5, -4.2][seed % 5]
        let reach = Double(height) * 1.36 * (pace > 0.12 ? min(5.2, max(1.8, (hit.distance - goal) / pace / Double(height))) : 5.2)
        let limits: ClosedRange<Double> = paved ? -13.8...13.8 : -11.0...11.0
        let laterals = stride(from: limits.lowerBound, through: limits.upperBound + 0.01, by: (limits.upperBound - limits.lowerBound) / 12).map { $0 }
        func rise(_ lateral: Double) -> Float {
            let away = abs(lateral)
            if away < 8.4 { return 0.036 }
            if paved, away > 11.4 { return 0.185 }
            return away < 9.4 ? 0.02 : -0.02
        }
        func place(_ point: SIMD2<Double>) -> SIMD2<Double> { [simd_dot(point - spot, side), simd_dot(point - spot, way)] }
        var rows = [(along: Double, spots: [SIMD2<Double>])](), along = hit.along - reach - 4
        while along < hit.along + reach + 4 {
            let frame = lane.frame(at: along), spots = laterals.map { place(frame.plan($0)) }
            rows.append((along, spots))
            along += 2.4
        }
        draw(ink, at: spot, reach: .close) { mesh in
            for index in 0..<(rows.count - 1) {
                for column in 0..<(laterals.count - 1) {
                    let corners = [rows[index].spots[column], rows[index + 1].spots[column], rows[index + 1].spots[column + 1], rows[index].spots[column + 1]]
                    guard corners.contains(where: { $0.y > 0 && $0.y < reach }), corners.map(\.x).min()! < 5.4, corners.map(\.x).max()! > -5.4, corners.allSatisfy({ abs($0.x) < 14 }) else { continue }
                    let a = lane.frame(at: rows[index].along), b = lane.frame(at: rows[index + 1].along), p = laterals[column], q = laterals[column + 1]
                    let first = UInt32(mesh.positions.count)
                    for (point, corner) in [(a.point(p, rise(p)), corners[0]), (b.point(p, rise(p)), corners[1]), (b.point(q, rise(q)), corners[2]), (a.point(q, rise(q)), corners[3])] {
                        mesh.vertex(point, [0, 1, 0], [Float(min(0.996, max(0.004, corner.x / 11 + 0.5))), Float(min(0.997, max(0.003, corner.y / reach)))])
                    }
                    mesh.triangle(first, first + 1, first + 2)
                    mesh.triangle(first, first + 2, first + 3)
                }
            }
        }
    }

    func umbrellaPine(at spot: SIMD2<Double>, height: Float = 11, spread: Float = 9.5, seed: Int, base: Float? = nil, casts: Bool = true) {
        var dice = RaceDice(seed &* 13 &+ 9)
        let foot = base.map { flat(spot, height: $0) } ?? onGround(spot, ground, height: -0.25), tilt = SIMD3<Float>(dice.float(-0.12, 0.12), 0, dice.float(-0.12, 0.12)) * height
        let bend = SIMD3<Float>(dice.float(-0.05, 0.05), 0, dice.float(-0.05, 0.05)) * height, layout = dice.pick(3), turn = dice.float(0, 6.28)
        let crown = foot + tilt + [0, height * 0.82, 0], split: Float = [0.62, 0.44, 0.70][layout], thick = height * 0.034
        func bole(_ t: Float) -> SIMD3<Float> { foot + tilt * t + [0, height * 0.82 * t, 0] + bend * sin(t * 4.4) }
        var limbs = [[(SIMD3<Float>, Float)]]()
        limbs.append([(bole(0), thick * 1.75), (bole(0.035), thick * 1.22), (bole(0.12), thick), (bole(split * 0.55), thick * 0.88), (bole(split), thick * 0.74)])
        let fork = bole(split), count = [7, 5, 8][layout]
        for index in 0..<count {
            let angle = turn + Float(index) / Float(count) * 2 * .pi + dice.float(-0.25, 0.25), reach = spread * dice.float(0.24, 0.42), late = layout == 2 ? Float(index) / Float(count) * 0.20 : dice.float(0, 0.06)
            let start = bole(min(0.94, split + late)), end = crown + SIMD3(cos(angle) * reach, dice.float(-0.03, 0.05) * height, sin(angle) * reach)
            let middle = start + (end - start) * 0.5 + [cos(angle) * reach * 0.12, -height * dice.float(0.02, 0.05), sin(angle) * reach * 0.12]
            limbs.append([(start, thick * (layout == 1 ? 0.52 : 0.40)), (middle, thick * 0.28), (end, thick * 0.12)])
        }
        if layout != 1 { limbs.append([(fork, thick * 0.70), (bole(0.86), thick * 0.42), (crown, thick * 0.14)]) }
        func wood(_ mesh: inout RaceKitMesh, _ sides: Int) {
            let tile = RaceCoastCell.pineBark.tile, size = tile.high - tile.low
            for limb in limbs {
                var last: UInt32 = 0, gone: Float = 0
                for (ring, node) in limb.enumerated() {
                    let next = limb[min(limb.count - 1, ring + 1)].0, before = limb[max(0, ring - 1)].0, axis = simd_normalize(next - before)
                    let u = simd_normalize(simd_cross(axis, abs(axis.x) > 0.9 ? [0, 0, 1] : [1, 0, 0])), v = simd_cross(axis, u)
                    if ring > 0 { gone += simd_distance(node.0, limb[ring - 1].0) }
                    let first = UInt32(mesh.positions.count)
                    for side in 0...sides {
                        let share = Float(side) / Float(sides), angle = share * 2 * .pi, out = u * cos(angle) + v * sin(angle)
                        let flare = ring == 0 ? 1 + 0.22 * cos(angle * 3 + turn) : 1
                        mesh.vertex(node.0 + out * node.1 * flare, out, tile.low + size * [min(0.99, max(0.01, share * min(1, node.1 * 5.2))), min(0.99, gone / 6)], [0, ring == 0 ? 0.6 : 0.94])
                    }
                    if ring > 0 {
                        for side in 0..<UInt32(sides) {
                            mesh.triangle(last + side, last + side + 1, first + side + 1)
                            mesh.triangle(last + side, first + side + 1, first + side)
                        }
                    }
                    last = first
                }
            }
        }
        func canopy(_ mesh: inout RaceKitMesh, _ count: Int, _ size: Float) {
            var local = RaceDice(seed &* 7 &+ 1)
            for index in 0..<count {
                let share = (Float(index) + 0.5) / Float(count), ring = share.squareRoot(), angle = Float(index) * 2.39996
                let bump = 0.5 + 0.5 * Float(RaceNoise.value(Double(cos(angle) * ring * 2.3) + Double(seed), Double(sin(angle) * ring * 2.3), seed: 5))
                let lift = height * 0.155 * (1 - ring * ring * 0.86) * (0.72 + bump * 0.5)
                let centre = crown + SIMD3(cos(angle) * ring * spread * 0.5, lift - height * 0.02, sin(angle) * ring * spread * 0.5)
                let turn = local.float(0, .pi), lean = local.float(0.25, 0.80), scale = size * local.float(0.85, 1.18)
                let right = SIMD3<Float>(cos(turn), 0, sin(turn)) * scale
                let up = simd_normalize(SIMD3<Float>(-sin(turn) * lean, 1 - lean * 0.45, cos(turn) * lean)) * scale * 0.80
                let outward = simd_normalize(SIMD3<Float>(cos(angle) * ring * 0.7, 0.9, sin(angle) * ring * 0.7))
                mesh.leafCard(centre, right: right, up: up, normal: outward, tile: RaceCoastPlant.pine.tile, sway: 0.35, light: 0.82 + 0.20 * bump, root: 0.42)
            }
        }
        let near = RaceReach.close
        trim(at: spot) { wood(&$0, 8) }
        draw(floraFinish(), at: spot, reach: near) { canopy(&$0, 44, spread * 0.36) }
        draw(floraFinish(), at: spot, reach: near.beyond(to: 900)) { canopy(&$0, 15, spread * 0.56) }
        if casts {
            shade.cast(Self.parasol, at: spot, width: Double(spread) * 1.05, height: Double(height), strength: 0.88)
            shade.contact(spot, radius: 2.2, strength: 0.5)
        }
        featureCount += 1
    }

    static let parasol: RaceSilhouette = {
        let image = RaceTextures.image(width: RaceSilhouette.side, height: RaceSilhouette.side, opaque: false) { cg, rect in
            let s = rect.width
            UIColor.black.setFill()
            cg.fill(CGRect(x: s * 0.47, y: s * 0.3, width: s * 0.06, height: s * 0.7))
            var dice = RaceDice(8)
            for _ in 0..<620 {
                let x = dice.roll(-1, 1), y = dice.roll(-1, 1)
                guard x * x + y * y < 1 else { continue }
                let r = s * dice.roll(0.018, 0.05)
                cg.fillEllipse(in: CGRect(x: s * (0.5 + x * 0.45) - r, y: s * (0.20 + y * 0.16) - r * 0.8, width: r * 2, height: r * 1.6))
            }
        }
        return image.flatMap { RaceSilhouette(image: $0) } ?? .crown
    }()

    func cypress(at spot: SIMD2<Double>, height: Float = 9, seed: Int, casts: Bool = true, base: Float? = nil) {
        var dice = RaceDice(seed &* 5 &+ 2)
        let foot = base.map { flat(spot, height: $0) } ?? onGround(spot, ground, height: -0.2), girth = height * dice.float(0.15, 0.19), turn = dice.float(0, 3)
        func column(_ mesh: inout RaceKitMesh, _ tiers: Int, _ around: Int, _ overlap: Float) {
            var local = RaceDice(seed &+ 77)
            for tier in 0..<tiers {
                let t = Float(tier) / Float(tiers - 1), y = height * t * 0.86
                let wide = girth * (0.70 + 0.42 * sin(min(1, t * 1.9 + 0.25) * .pi / 2)) * pow(max(0.03, 1 - t * 0.965), 0.62) * 1.62, tall = height / Float(tiers) * overlap * (1 - t * 0.25)
                for index in 0..<around {
                    let angle = turn + Float(tier) * 1.21 + Float(index) / Float(around) * .pi + local.float(-0.3, 0.3), right = SIMD3<Float>(cos(angle), 0, sin(angle))
                    let slip = SIMD3<Float>(-right.z, 0, right.x) * wide * local.float(-0.22, 0.22)
                    mesh.leafCard(foot + slip + [0, y + tall * 0.44 + local.float(-0.2, 0.2), 0], right: right * wide * local.float(0.88, 1.1), up: [0, tall, 0], normal: [0, 0.95, 0],
                                  tile: index.isMultiple(of: 2) ? RaceCoastPlant.cypress.tile : RaceCoastPlant.cypress.tile.mirrored, sway: 0.25 * t, light: 0.94 + 0.12 * t, root: 0.86, round: 1.15)
                }
            }
        }
        let near = RaceReach.close
        draw(floraFinish(), at: spot, reach: near) { column(&$0, 13, 3, 3.1) }
        draw(floraFinish(), at: spot, reach: near.beyond(to: 900)) { column(&$0, 5, 2, 2.3) }
        if casts {
            shade.cast(.shrub, at: spot, width: Double(girth) * 1.3, height: Double(height) * 1.15)
            shade.contact(spot, radius: Double(girth) * 0.8, strength: 0.6)
        }
        featureCount += 1
    }

    func crownTree(at spot: SIMD2<Double>, height: Float, spread: Float, kind: RaceCoastPlant, seed: Int, casts: Bool = true, base: Float? = nil) {
        var dice = RaceDice(seed &* 11 &+ 4)
        let foot = base.map { flat(spot, height: $0) } ?? onGround(spot, ground, height: -0.15), crown = foot + SIMD3(dice.float(-0.3, 0.3), height * 0.66, dice.float(-0.3, 0.3))
        trim(at: spot, reach: .distant) { mesh in
            mesh.coat(.walnut, light: 0.8) { mesh in
                mesh.tube(foot, foot + [0, height * 0.34, 0], radius: height * 0.045, tip: height * 0.034, sides: 6)
                for index in 0..<4 {
                    let angle = Float(index) * 1.57 + 0.4
                    mesh.tube(foot + [0, height * 0.32, 0], crown + SIMD3(cos(angle) * spread * 0.25, 0, sin(angle) * spread * 0.25), radius: height * 0.022, tip: height * 0.008, sides: 4)
                }
            }
        }
        func cards(_ mesh: inout RaceKitMesh, _ count: Int, _ size: Float) {
            var local = RaceDice(seed), lobes = [(SIMD3<Float>, Float)]()
            let turn = local.float(0, 6.28)
            for index in 0..<4 {
                let angle = turn + Float(index) * 1.9 + local.float(-0.4, 0.4), out = index == 0 ? 0 : spread * local.float(0.20, 0.32)
                lobes.append((crown + [cos(angle) * out, height * local.float(index == 0 ? 0.05 : -0.10, index == 0 ? 0.13 : 0.06), sin(angle) * out], local.float(0.50, 0.70)))
            }
            for index in 0..<count {
                let (middle, part) = lobes[index % 4], step = Float(index / 4) + 0.5, share = Float(count / 4)
                let v = 1 - 2 * min(1, step / share), ring = max(0, 1 - v * v).squareRoot(), angle = Float(index) * 2.39996
                let outward = SIMD3<Float>(cos(angle) * ring, v, sin(angle) * ring), reach = local.float(0.55, 0.85) * part
                let centre = middle + outward * SIMD3(spread * 0.44, height * 0.27, spread * 0.44) * reach
                let turn = angle + .pi / 2 + local.float(-0.5, 0.5), scale = size * local.float(0.80, 1.15)
                let right = SIMD3<Float>(cos(turn), local.float(-0.25, 0.25), sin(turn)) * scale
                let up = simd_normalize(simd_cross(right, outward) + [0, 0.6, 0]) * scale
                let lift = (centre.y - crown.y) / (height * 0.34)
                mesh.leafCard(centre, right: right, up: up, normal: simd_normalize(centre - crown + [0, spread * 0.12, 0]) + [0, 0.3, 0], tile: kind.tile, sway: 0.5, light: 0.62 + 0.38 * max(-0.7, min(1, lift)))
            }
        }
        let near = RaceReach.close
        draw(floraFinish(), at: spot, reach: near) { cards(&$0, 32, spread * 0.42) }
        draw(floraFinish(), at: spot, reach: near.beyond(to: 900)) { cards(&$0, 12, spread * 0.58) }
        if casts {
            shade.cast(.crown, at: spot, width: Double(spread) * 1.05, height: Double(height))
            shade.contact(spot, radius: Double(spread) * 0.5, strength: 0.45)
        }
        featureCount += 1
    }

    func bush(_ kind: RaceCoastPlant, at spot: SIMD2<Double>, width: Float, height: Float, seed: Int, cards: Int = 3, base: Float? = nil, reach: RaceReach = .close, contact: Bool = true) {
        var dice = RaceDice(seed &+ 71)
        let foot = base.map { flat(spot, height: $0) } ?? onGround(spot, ground, height: -0.08), turn = dice.float(0, .pi)
        draw(floraFinish(), at: spot, reach: reach) { mesh in
            guard [.marram, .agave, .carpet].contains(kind) else {
                let heart = foot + [0, height * 0.40, 0]
                for index in 0..<(cards * 2) {
                    let angle = turn + Float(index) * 2.39996, ring: Float = index == 0 ? 0 : 0.24, size = width * dice.float(0.62, 0.86)
                    let centre = heart + SIMD3(cos(angle) * width * ring, height * dice.float(-0.06, 0.20) + (index == 0 ? height * 0.14 : 0), sin(angle) * width * ring)
                    let across = angle + .pi / 2 + dice.float(-0.45, 0.45), lean = dice.float(-0.32, 0.32)
                    let right = SIMD3<Float>(cos(across), dice.float(-0.15, 0.15), sin(across)) * size, up = simd_normalize(SIMD3<Float>(-sin(across) * lean, 1, cos(across) * lean)) * size * min(1.05, height / width * 1.05)
                    let out = simd_normalize(centre - foot + [0, height * 0.25, 0])
                    mesh.leafCard(centre, right: right, up: up, normal: out, tile: index.isMultiple(of: 2) ? kind.tile : kind.tile.mirrored, sway: 0.5, light: 0.98, root: 0.36, round: 0.9)
                }
                return
            }
            for index in 0..<cards {
                let angle = turn + Float(index) / Float(cards) * .pi
                mesh.card(foot, right: SIMD3(cos(angle), 0, sin(angle)) * width, height: height, tile: index.isMultiple(of: 2) ? kind.tile : kind.tile.mirrored, sway: kind == .agave ? 0 : 0.8, depth: 0.25)
            }
        }
        if contact { shade.contact(spot, radius: Double(width) * 0.55, strength: 0.5) }
    }

    func climber(on frame: RaceFrame, width: Float, height: Float, kind: RaceCoastPlant = .bougainvillea, seed: Int, reach: RaceReach = .distant) {
        var dice = RaceDice(seed &* 3 &+ 8)
        draw(floraFinish(), at: SIMD2(Double(frame.origin.x), Double(frame.origin.z)), reach: reach) { mesh in
            let count = max(4, Int(width * height * 1.1))
            for index in 0..<count {
                let u = dice.float(-0.5, 0.5), v = Float(index) / Float(count), size = dice.float(1.1, 1.7)
                let taper = 0.45 + 0.55 * v
                let centre = frame.point(u * width * taper, height * (0.12 + 0.86 * v), 0.12 + dice.float(0, 0.30))
                let lean = dice.float(-0.5, 0.5)
                mesh.leafCard(centre, right: (frame.right * cos(lean) + frame.forward * sin(lean)) * size, up: frame.up * size, normal: frame.forward * 0.8 + [0, 0.5, 0], tile: index.isMultiple(of: 4) ? RaceCoastPlant.olive.tile : kind.tile, sway: 0.25, light: 0.62 + 0.38 * v)
            }
        }
    }
}

extension RaceTerrain {
    static func bulge(_ t: Float) -> Float { t > 0.90 ? sin((t - 0.90) / 0.10 * .pi * 0.8) : 0 }
}
