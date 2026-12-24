import RealityKit
import UIKit
import simd

extension RaceRoadStyle {
    static var coast: RaceRoadStyle {
        var style = RaceRoadStyle()
        style.ground.tint = [1.35, 1.10, 0.86]
        style.dryTint = [1.75, 1.30, 0.88]
        style.verge.tint = [1.12, 0.98, 0.80]
        style.accent.tint = [1.30, 2.00, 2.60]
        style.rock.texture = "coast_rock.jpg"
        style.rock.tint = [0.86, 0.82, 0.78]
        style.rock.scale = 0.145
        style.rockSlope = SIMD2(0.74, 0.86)
        style.relief = Relief(ripple: 0.45, hills: 0, shape: { RaceCoastLand.shape($0, $1, $2) })
        style.dust = [0.36, 0.29, 0.20]
        style.asphalt = [0.94, 0.95, 1.02]
        style.shade = [0.27, 0.30, 0.44]
        style.pits = false
        return style
    }
}

extension RaceStage {
    func layCoast() throws {
        shade.layAccent(from: 316, to: 548, inner: 11.6, outer: 80, feather: 2.4)
        shade.layAccent(from: 560, to: 1_250, inner: 30, outer: 80, feather: 9)
        driftSand(from: 330, to: 540)
        func thicket(_ count: Int, seed: Int, from: Double, to: Double, side: Double, offset: ClosedRange<Double>, spacing: Double = 2.4, reach: RaceReach = .close, _ kinds: [(RaceCoastPlant, Float, Float)]) {
            scatter(count, seed: seed, from: from, to: to, side: side, offset: offset, spacing: spacing) { spot, dice in
                let (kind, width, height) = kinds[dice.pick(kinds.count)], size = dice.float(0.75, 1.25)
                bush(kind, at: spot.position, width: width * size, height: height * size, seed: seed * 1_000 + spot.index, cards: kind == .marram || reach.far > 200 ? 2 : 3, reach: reach, contact: reach.far < 200)
            }
        }
        let dune: [(RaceCoastPlant, Float, Float)] = [(.marram, 1.7, 1.05), (.marram, 1.4, 0.85), (.marram, 2.0, 1.2), (.carpet, 2.2, 0.8)]
        let maquis: [(RaceCoastPlant, Float, Float)] = [(.olive, 2.0, 1.5), (.marram, 1.5, 0.9), (.olive, 1.5, 1.1), (.marram, 1.7, 1.0), (.agave, 1.5, 1.2), (.olive, 1.7, 1.2), (.oleander, 1.7, 1.5), (.marram, 1.3, 0.8)]
        let scrub: [(RaceCoastPlant, Float, Float)] = [(.olive, 3.4, 2.2), (.olive, 4.2, 2.6), (.olive, 2.6, 1.7), (.marram, 2.6, 1.3), (.olive, 3.0, 1.8)]
        for (index, span) in [(312.0, 342.0), (380, 398), (424, 448), (500, 548)].enumerated() { thicket(34, seed: 112 + index, from: span.0, to: span.1, side: 1, offset: 12.2...20, spacing: 1.5, dune) }
        thicket(170, seed: 15, from: 548, to: 846, side: 1, offset: 11.8...30, maquis)
        thicket(150, seed: 16, from: 560, to: 846, side: -1, offset: 11.8...34, maquis)
        thicket(70, seed: 17, from: 1_120, to: 1_224, side: 1, offset: 11.9...26, maquis)
        thicket(110, seed: 18, from: 846, to: 1_120, side: -1, offset: 25...50, spacing: 3, maquis)
        thicket(60, seed: 28, from: 1_120, to: 1_260, side: -1, offset: 11.8...40, spacing: 2, maquis)
        thicket(80, seed: 19, from: 1_260, to: 1_330, side: -1, offset: 11.8...26, spacing: 1.7, maquis)
        for (index, along) in [604.0, 700, 1_190].enumerated() { thicket(16, seed: 90 + index, from: along, to: along + 16, side: index == 1 ? -1 : 1, offset: 12.4...19, spacing: 1.5, [(.broom, 1.8, 1.4), (.broom, 1.4, 1.1), (.marram, 1.4, 0.8)]) }
        thicket(60, seed: 20, from: 312, to: 548, side: -1, offset: 11.8...14, spacing: 2, [(.carpet, 1.8, 0.7), (.marram, 1.2, 0.8), (.carpet, 1.4, 0.55)])
        thicket(210, seed: 22, from: 306, to: 560, side: -1, offset: 38...110, spacing: 4.2, reach: .distant, scrub)
        thicket(320, seed: 24, from: 560, to: 1_130, side: -1, offset: 34...112, spacing: 3.6, reach: .distant, scrub)
        thicket(90, seed: 23, from: 150, to: 306, side: -1, offset: 20...50, spacing: 4, [(.oleander, 1.8, 1.6), (.carpet, 2.0, 0.8), (.marram, 1.5, 0.9), (.olive, 2.2, 1.5)])
        railFringe()
        litter()
        scatter(190, seed: 21, side: -1, offset: 44...170, spacing: 9, clearance: 40) { spot, dice in
            guard spot.along > 306 && spot.along < 1_240 else { return }
            switch dice.pick(4) {
            case 0: cypress(at: spot.position, height: dice.float(7, 11), seed: spot.index + 1_200, casts: false)
            case 1, 2: umbrellaPine(at: spot.position, height: dice.float(8, 12), spread: dice.float(7, 10), seed: spot.index + 1_300, casts: false)
            default: crownTree(at: spot.position, height: dice.float(4, 6), spread: dice.float(5, 7), kind: .olive, seed: spot.index + 1_400, casts: false)
            }
        }
    }

    private func railFringe() {
        var dice = RaceDice(3_317)
        for (from, to, side, chance) in [(548.0, 846.0, 1.0, 0.55), (560, 1_260, -1, 0.42), (1_120, 1_224, 1, 0.5), (1_258, 1_332, -1, 0.6), (306, 560, -1, 0.4), (312, 344, 1, 0.5), (500, 548, 1, 0.5)] {
            for along in stride(from: from, to: to, by: 1.7) where dice.roll() < chance * (0.55 + 0.9 * max(0, RaceNoise.value(along / 13, side * 3, seed: 5) + 0.4)) {
                if dice.roll() < 0.4 {
                    let track = lane.frame(at: along), swatch: RaceCoastSwatch = dice.roll() < 0.6 ? .stone : .concrete, tone = dice.float(0.5, 0.85)
                    let stones = (0..<(2 + dice.pick(4))).map { _ in (track.plan(side * dice.roll(9.9, 12.0)) + track.forward * dice.roll(-1, 1), dice.float(0.05, 0.17)) }
                    trim(along: along, reach: .detail) { mesh in
                        for (spot, size) in stones { mesh.coat(swatch, light: tone) { $0.lathe(RaceFrame(origin: self.onGround(spot, self.ground, height: -size * 0.35), yaw: size * 40), profile: [[size, 0], [size * 1.12, size * 0.4], [size * 0.62, size * 0.95], [0.01, size * 1.1]], sides: 5) } }
                    }
                }
                for _ in 0..<(1 + dice.pick(3)) {
                    let spot = lane.frame(at: along + dice.roll(-0.9, 0.9)).plan(side * dice.roll(10.3, 12.6)), size = dice.float(0.45, 1.05)
                    bush(dice.roll() < 0.12 ? .carpet : .marram, at: spot, width: size * 1.25, height: size * 0.70, seed: Int(along * 10) + Int(side) * 7 + dice.pick(50), cards: 2, reach: .detail, contact: false)
                }
            }
        }
    }

    private static let litterSheet: TextureResource? = RaceTextures.draw("coast.litter", width: 1_024, height: 1_024, opaque: false) { cg, _ in
        var dice = RaceDice(7_321)
        for tile in 0..<4 {
            let corner = CGPoint(x: CGFloat(tile % 2) * 512, y: CGFloat(tile / 2) * 512)
            func at(_ margin: Double) -> CGPoint { CGPoint(x: corner.x + CGFloat(dice.roll(margin, 512 - margin)), y: corner.y + CGFloat(dice.roll(margin, 512 - margin))) }
            for _ in 0..<[9, 5, 15, 3][tile] {
                let centre = at(52), size = dice.roll(20, 48), green = dice.roll()
                for _ in 0..<130 {
                    let angle = dice.roll(0, 6.283), long = size * dice.roll(0.45, 1.05), shade = CGFloat(dice.roll(0.55, 1.05))
                    UIColor(red: (0.52 - 0.18 * CGFloat(green)) * shade, green: (0.46 - 0.05 * CGFloat(green)) * shade, blue: 0.24 * shade, alpha: 1).setStroke()
                    cg.setLineWidth(CGFloat(dice.roll(1.6, 3.2)))
                    cg.move(to: CGPoint(x: centre.x + CGFloat(cos(angle) * long * 0.12), y: centre.y + CGFloat(sin(angle) * long * 0.12)))
                    cg.addQuadCurve(to: CGPoint(x: centre.x + CGFloat(cos(angle + 0.25) * long), y: centre.y + CGFloat(sin(angle + 0.25) * long)), control: CGPoint(x: centre.x + CGFloat(cos(angle) * long * 0.6), y: centre.y + CGFloat(sin(angle) * long * 0.6)))
                    cg.strokePath()
                }
            }
            for _ in 0..<[190, 260, 120, 330][tile] {
                let centre = at(14), size = dice.roll(2.2, 5) + pow(dice.roll(), 5) * 11, tone = CGFloat(dice.roll(0.42, 0.80)), turn = CGFloat(dice.roll(0, 3))
                cg.saveGState()
                cg.translateBy(x: centre.x, y: centre.y)
                cg.rotate(by: turn)
                for (grow, light) in [(1.0, 0.50), (0.80, 0.86), (0.46, 1.08)] {
                    let part = CGFloat(size * grow), level = tone * CGFloat(light)
                    UIColor(red: level, green: level * 0.92, blue: level * 0.82, alpha: 1).setFill()
                    cg.fillEllipse(in: CGRect(x: -part * 1.25, y: -part, width: part * 2.5, height: part * 2))
                }
                cg.restoreGState()
            }
        }
    }

    private func litter() {
        let sheet = finish("coast.litter", cards: true) { RaceSurfaces.cards(Self.litterSheet, tint: [1.10, 1.0, 0.86], sun: atmosphere.sunDirection, cut: 0.42) }
        var dice = RaceDice(6_006)
        for (from, to, side, chance) in [(306.0, 1_232.0, 1.0, 0.85), (300, 1_340, -1, 0.85), (1_322, 1_340, 1, 0.7), (150, 306, -1, 0.7)] {
            for along in stride(from: from, to: to, by: 2.7) where dice.roll() < chance {
                let a = lane.frame(at: along), b = lane.frame(at: along + 2.7), column = dice.pick(2), row = dice.pick(2), inner = 8.62 + dice.roll(0, 0.25), outer = inner + 2.7
                let tile = RaceTile(low: SIMD2(Float(column), Float(row)) / 2 + 0.004, high: SIMD2(Float(column + 1), Float(row + 1)) / 2 - 0.004), flip = dice.roll() < 0.5
                draw(sheet, along: along, reach: .detail) { mesh in
                    let lift: Float = 0.045, p = side > 0 ? a : b, q = side > 0 ? b : a
                    let first = mesh.positions.count
                    mesh.quad(p.point(side * inner, lift - 0.012), q.point(side * inner, lift - 0.012), q.point(side * outer, lift - 0.115), p.point(side * outer, lift - 0.115), tile: flip ? tile.mirrored : tile, normal: [0, 1, 0])
                    for index in first..<mesh.positions.count { mesh.extras[index] = [0, 1] }
                }
            }
        }
    }

    private func driftSand(from: Double, to: Double) {
        var dice = RaceDice(909)
        for along in stride(from: from, to: to, by: 7) where dice.roll() < 0.75 { shade.soil(lane.frame(at: along).plan(dice.roll(9.6, 11.2)), radius: dice.roll(1.4, 3.2), strength: 0.9) }
    }
}
