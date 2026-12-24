import RealityKit
import UIKit
import simd

enum RacePrint {
    case stripDark, stripOrange, stripWhite, stripArrows, boardDark, boardOrange, flagOrange, flagDark, mark100, mark50

    var tile: RaceTile {
        func area(_ x: Float, _ y: Float, _ w: Float, _ h: Float) -> RaceTile {
            RaceTile(low: [(x + 2) / 2_048, 1 - (y + h - 2) / 1_024], high: [(x + w - 2) / 2_048, 1 - (y + 2) / 1_024])
        }
        switch self {
        case .stripDark: return area(0, 0, 2_048, 128)
        case .stripOrange: return area(0, 128, 2_048, 128)
        case .stripWhite: return area(0, 256, 2_048, 128)
        case .stripArrows: return area(0, 384, 2_048, 128)
        case .boardDark: return area(0, 512, 1_024, 512)
        case .boardOrange: return area(1_024, 512, 512, 256)
        case .flagOrange: return area(1_536, 512, 256, 512)
        case .flagDark: return area(1_792, 512, 256, 512)
        case .mark100: return area(1_024, 768, 256, 256)
        case .mark50: return area(1_280, 768, 256, 256)
        }
    }

    @MainActor static let sheet: TextureResource? = RaceTextures.draw("kit.print", width: 2_048, height: 1_024) { cg, _ in
        let orange = UIColor(red: 0.98, green: 0.30, blue: 0.06, alpha: 1), ink = UIColor(red: 0.045, green: 0.05, blue: 0.065, alpha: 1)
        let white = UIColor(white: 0.95, alpha: 1)
        func slashes(_ x: CGFloat, _ y: CGFloat, _ height: CGFloat, _ count: Int, _ color: UIColor, width: CGFloat) {
            color.setFill()
            for index in 0..<count {
                let start = x + CGFloat(index) * width * 1.7
                cg.move(to: CGPoint(x: start, y: y + height))
                cg.addLine(to: CGPoint(x: start + height * 0.5, y: y))
                cg.addLine(to: CGPoint(x: start + height * 0.5 + width, y: y))
                cg.addLine(to: CGPoint(x: start + width, y: y + height))
                cg.closePath()
            }
            cg.fillPath()
        }
        func strip(_ y: CGFloat, back: UIColor, text: UIColor, accent: UIColor) {
            cg.saveGState()
            cg.clip(to: CGRect(x: 0, y: y, width: 2_048, height: 128))
            back.setFill()
            cg.fill(CGRect(x: 0, y: y, width: 2_048, height: 128))
            for half in 0..<2 {
                let x = CGFloat(half) * 1_024
                slashes(x + 24, y, 128, 3, accent, width: 26)
                RaceTextures.write("YUNXIN DRIFT", in: CGRect(x: x + 236, y: y, width: 690, height: 128), size: 98, color: text, on: cg)
            }
            UIColor(white: 0, alpha: 0.2).setFill()
            cg.fill(CGRect(x: 0, y: y + 122, width: 2_048, height: 6))
            cg.restoreGState()
        }
        strip(0, back: ink, text: white, accent: orange)
        strip(128, back: orange, text: white, accent: ink)
        strip(256, back: white, text: ink, accent: orange)
        cg.saveGState()
        cg.clip(to: CGRect(x: 0, y: 384, width: 2_048, height: 128))
        ink.setFill()
        cg.fill(CGRect(x: 0, y: 384, width: 2_048, height: 128))
        orange.setFill()
        for index in 0..<17 {
            let x = CGFloat(index) * 128
            cg.move(to: CGPoint(x: x, y: 384))
            for (dx, dy) in [(56.0, 0.0), (120, 64), (56, 128), (0, 128), (64, 64)] { cg.addLine(to: CGPoint(x: x + dx, y: 384 + dy)) }
            cg.closePath()
        }
        cg.fillPath()
        cg.restoreGState()
        func board(_ rect: CGRect, back: UIColor, text: UIColor, accent: UIColor, size: CGFloat) {
            cg.saveGState()
            cg.clip(to: rect)
            back.setFill()
            cg.fill(rect)
            slashes(rect.minX - rect.height * 0.2, rect.minY, rect.height, 2, accent, width: rect.height * 0.16)
            slashes(rect.maxX - rect.height * 0.62, rect.minY, rect.height, 3, accent, width: rect.height * 0.07)
            RaceTextures.write("YUNXIN", in: CGRect(x: rect.minX + rect.width * 0.2, y: rect.minY + rect.height * 0.14, width: rect.width * 0.62, height: rect.height * 0.4), size: size, color: text, on: cg)
            RaceTextures.write("DRIFT", in: CGRect(x: rect.minX + rect.width * 0.2, y: rect.minY + rect.height * 0.5, width: rect.width * 0.62, height: rect.height * 0.34), size: size * 0.72, color: accent, spacing: size * 0.13, on: cg)
            cg.restoreGState()
        }
        board(CGRect(x: 0, y: 512, width: 1_024, height: 512), back: ink, text: white, accent: orange, size: 190)
        board(CGRect(x: 1_024, y: 512, width: 512, height: 256), back: orange, text: white, accent: ink, size: 96)
        for (x, back, accent) in [(CGFloat(1_536), orange, ink), (1_792, ink, orange)] {
            let rect = CGRect(x: x, y: 512, width: 256, height: 512)
            cg.saveGState()
            cg.clip(to: rect)
            back.setFill()
            cg.fill(rect)
            slashes(x - 60, 512, 150, 4, accent, width: 40)
            slashes(x - 60, 874, 150, 4, accent, width: 40)
            cg.translateBy(x: x + 128, y: 768)
            cg.rotate(by: -.pi / 2)
            RaceTextures.write("YUNXIN", in: CGRect(x: -150, y: -70, width: 300, height: 140), size: 92, color: white, on: cg)
            cg.restoreGState()
        }
        for (x, text) in [(CGFloat(1_024), "100"), (1_280, "50")] {
            let rect = CGRect(x: x, y: 768, width: 256, height: 256)
            ink.setFill()
            cg.fill(rect)
            orange.setFill()
            cg.fill(CGRect(x: x, y: 768, width: 256, height: 34))
            cg.fill(CGRect(x: x, y: 990, width: 256, height: 34))
            RaceTextures.write(text, in: rect.insetBy(dx: 16, dy: 20), size: 136, color: white, slant: 0, on: cg)
        }
    }
}

enum RaceGroundPrint {
    case wordmark, arrow, slashes, white, orange, black

    var tile: RaceTile {
        switch self {
        case .wordmark: return RaceTile(low: [0, 0.5], high: [1, 1])
        case .arrow: return RaceTile(low: [0, 0], high: [0.25, 0.5])
        case .slashes: return RaceTile(low: [0.25, 0], high: [0.75, 0.5])
        case .white: return Self.swatch(0)
        case .orange: return Self.swatch(1)
        case .black: return Self.swatch(2)
        }
    }

    private static func swatch(_ index: Int) -> RaceTile {
        let left = 1_540 + Float(index) * 170
        return RaceTile(low: [(left + 4) / 2_048, 14 / 512], high: [(left + 162) / 2_048, 232 / 512])
    }

    func cut(long: Float, wide: Float, seed: Int) -> RaceTile {
        let cell = tile, room = cell.high - cell.low, size = simd_min(SIMD2(wide * 40 / 2_048, long * 40 / 512), room)
        var dice = RaceDice(seed)
        let low = cell.low + (room - size) * SIMD2(dice.float(0, 1), dice.float(0, 1))
        return RaceTile(low: low, high: low + size)
    }

    var shape: Float { self == .wordmark ? 8 : (self == .slashes ? 2 : 1) }

    @MainActor static let sheet: TextureResource? = RaceTextures.draw("kit.groundprint", width: 2_048, height: 512, opaque: false) { cg, _ in
        let white = UIColor(white: 0.80, alpha: 1)
        RaceTextures.write("YUNXIN DRIFT", in: CGRect(x: 20, y: 0, width: 2_008, height: 256), size: 236, color: white, on: cg)
        white.setFill()
        cg.move(to: CGPoint(x: 256, y: 276))
        for (x, y) in [(450.0, 400.0), (330, 400), (330, 500), (182, 500), (182, 400), (62, 400)] { cg.addLine(to: CGPoint(x: x, y: y)) }
        cg.closePath()
        cg.fillPath()
        for index in 0..<4 {
            let x = 560 + CGFloat(index) * 230
            cg.move(to: CGPoint(x: x, y: 500))
            for (dx, y) in [(110.0, 268.0), (220, 268), (110, 500)] { cg.addLine(to: CGPoint(x: x + dx, y: y)) }
            cg.closePath()
        }
        cg.fillPath()
        for (index, tone) in [UIColor(white: 0.84, alpha: 1), UIColor(red: 0.88, green: 0.27, blue: 0.06, alpha: 1), UIColor(white: 0.10, alpha: 1)].enumerated() {
            tone.setFill()
            cg.fill(CGRect(x: 1_540 + index * 170, y: 272, width: 166, height: 240))
        }
        var dice = RaceDice(61)
        for _ in 0..<2_600 {
            UIColor(white: 0.10, alpha: dice.roll(0.04, 0.30)).setFill()
            let r = dice.roll(0.4, 1.8)
            cg.fillEllipse(in: CGRect(x: dice.roll(1_540, 2_040), y: dice.roll(272, 508), width: r * 2, height: r))
        }
        cg.setBlendMode(.clear)
        for _ in 0..<3_400 {
            let x = dice.roll(0, 2_048), y = dice.roll(0, 512), r = x > 1_536 && y > 256 ? dice.roll(0.4, 1.7) : dice.roll(0.5, 3.4)
            cg.fillEllipse(in: CGRect(x: x, y: y, width: r * dice.roll(1, 2.4), height: r))
        }
    }
}

enum RacePlant: Int {
    case grass, dryGrass, shrub, fern, reed, flowers, bough, clump

    var tile: RaceTile { RaceTile(column: rawValue % 4, row: rawValue / 4, columns: 4, rows: 2, inset: 0.004) }
}

extension RaceStage {
    func printFinish() -> RaceFinish {
        finish("circuit.banners") { RaceSurfaces.printed(RacePrint.sheet, glow: atmosphere.night ? 0.55 : 0.06, roughness: 0.55) }
    }

    func metalFinish() -> RaceFinish {
        finish("kit.metal") { RaceSurfaces.solid(UIColor(red: 0.50, green: 0.52, blue: 0.55, alpha: 1), metallic: 0.8, roughness: 0.42) }
    }

    func darkFinish() -> RaceFinish {
        finish("kit.dark") { RaceSurfaces.solid(UIColor(red: 0.055, green: 0.06, blue: 0.075, alpha: 1), metallic: 0.35, roughness: 0.5) }
    }

    func leafFinish(tint: SIMD3<Float> = [1, 1, 1], name: String = "circuit.vegetation") -> RaceFinish {
        finish(name, cards: true) {
            RaceSurfaces.cards(RaceTextures.load("kit_foliage.png"), tint: tint * 1.45, through: [0.34, 0.34, 0.18], sun: atmosphere.sunDirection, cut: 0.42, sway: 0.045)
        }
    }

    func banner(_ design: RacePrint, on frame: RaceFrame, width: Float, height: Float, back: RacePrint? = nil, reach: RaceReach = .distant) {
        let spot = SIMD2(Double(frame.origin.x), Double(frame.origin.z))
        draw(printFinish(), at: spot, reach: reach) { $0.board(frame, width: width, height: height, depth: 0.05, tile: design.tile, back: (back ?? design).tile) }
        draw(darkFinish(), at: spot, reach: reach) { $0.box(frame, size: [width + 0.06, height + 0.06, 0.036], base: true) }
    }

    func boards(from: Double, to: Double, side: Double, offset: Double = 9.0, base: Float = 0.12, height: Float = 0.74, designs: [RacePrint] = [.stripDark, .stripOrange, .stripWhite], lean: Float = 0) {
        let print = printFinish(), length = 11.0, count = max(1, Int(((to - from) / length).rounded()))
        let size = (to - from) / Double(count)
        for index in 0..<count {
            let tile = designs[index % designs.count].tile
            let a = from + Double(index) * size, steps = 4
            draw(print, along: a + size / 2, reach: .distant) { mesh in
                for step in 0..<steps {
                    let p = Float(step) / Float(steps), q = Float(step + 1) / Float(steps)
                    let one = self.lane.frame(at: a + size * Double(p)), two = self.lane.frame(at: a + size * Double(q))
                    let low = one.point(side * offset, base), next = two.point(side * offset, base)
                    let top = one.point(side * (offset + Double(lean)), base + height), nextTop = two.point(side * (offset + Double(lean)), base + height)
                    let span = tile.high.x - tile.low.x
                    if side > 0 {
                        mesh.quad(low, next, nextTop, top, tile: RaceTile(low: [tile.low.x + span * p, tile.low.y], high: [tile.low.x + span * q, tile.high.y]))
                    } else {
                        mesh.quad(next, low, top, nextTop, tile: RaceTile(low: [tile.high.x - span * q, tile.low.y], high: [tile.high.x - span * p, tile.high.y]))
                    }
                }
            }
        }
    }

    func billboard(_ design: RacePrint, at spot: SIMD2<Double>, yaw: Float, width: Float = 9, height: Float = 4.5, legs: Float = 4.2, lit: Bool = true, reach: RaceReach = .distant) {
        let base = RaceFrame(origin: onGround(spot, ground, height: 0), yaw: yaw), middle = legs + height / 2
        banner(design, on: base.moved(0, middle, 0), width: width, height: height, reach: reach)
        draw(metalFinish(), at: spot, reach: reach) { mesh in
            for x in [-width * 0.3, width * 0.3] {
                mesh.tube(base.point(x, -0.6, -0.42), base.point(x, legs + height * 0.92, -0.42), radius: 0.16, tip: 0.13, sides: 8)
                mesh.tube(base.point(x, -0.6, -height * 0.55), base.point(x, legs + height * 0.5, -0.42), radius: 0.08, sides: 6)
            }
            for y in [legs + height * 0.15, legs + height * 0.5, legs + height * 0.85] { mesh.tube(base.point(-width / 2, y, -0.2), base.point(width / 2, y, -0.2), radius: 0.06, sides: 5) }
        }
        if lit {
            let lens = finish("kit.floodlens") { RaceSurfaces.light(UIColor(red: 1, green: 0.95, blue: 0.85, alpha: 1), intensity: atmosphere.night ? 5 : 1.6) }
            for index in 0..<3 {
                let x = (Float(index) - 1) * width * 0.33, head = base.moved(x, legs - 0.25, 1.1)
                draw(darkFinish(), at: spot, reach: reach) { mesh in
                    mesh.tube(base.point(x, legs, 0), head.origin, radius: 0.03, sides: 4)
                    mesh.box(head.tipped(-0.5), size: [0.5, 0.12, 0.26], base: true)
                }
                draw(lens, at: spot, reach: .close) { $0.box(head.moved(0, 0.08, 0).tipped(-0.5), size: [0.42, 0.03, 0.2]) }
            }
        }
        shade.cast(.sign, at: spot, width: Double(width), height: Double(legs + height))
        featureCount += 1
    }

    func groundInk() -> RaceFinish { finish(Self.groundInkName, cards: true) { RaceSurfaces.cards(RaceGroundPrint.sheet, cut: 0.45) } }

    func shadedInk() -> (any RealityKit.Material)? {
        guard !atmosphere.night, var material = RaceSurfaces.graph("Ink") as? ShaderGraphMaterial, let plan = shade.planTexture(), let sheet = RaceGroundPrint.sheet else { return nil }
        RaceSurfaces.set(&material, ["Atlas": .textureResource(sheet), "Plan": .textureResource(plan), "Origin": .simd2Float(SIMD2(Float(shade.origin.x), Float(shade.origin.y))), "Span": .simd2Float(shade.planScale),
                                     "Shade": RaceSurfaces.color(style.shade), "Baked": .float(1), "Skylight": RaceSurfaces.color(skylight)])
        material.faceCulling = .back
        return material
    }

    func groundPrint(_ design: RaceGroundPrint, on frame: RaceFrame, width: Float, reach: RaceReach = .distant) {
        let ink = groundInk()
        let w = width / 2, h = width / design.shape / 2, tile = design.tile
        draw(ink, at: SIMD2(Double(frame.origin.x), Double(frame.origin.z)), reach: reach) { mesh in
            mesh.quad(frame.point(-w, 0, h), frame.point(w, 0, h), frame.point(w, 0, -h), frame.point(-w, 0, -h), tile: tile, normal: [0, 1, 0])
        }
    }

    func roadPrint(_ design: RaceGroundPrint, along: Double, lateral: Double = 0, width: Float, reach: RaceReach = .distant) {
        let frame = lane.frame(at: along), slope = Float(atan(frame.grade))
        groundPrint(design, on: RaceFrame(origin: frame.point(lateral, 0.034), yaw: Float(atan2(frame.forward.x, frame.forward.y))).turned(.pi).tipped(slope), width: width, reach: reach)
    }

    func flag(_ design: RacePrint, at spot: SIMD2<Double>, yaw: Float, height: Float = 5.4, base: Float? = nil) {
        let frame = RaceFrame(origin: base.map { flat(spot, height: $0) } ?? onGround(spot, ground, height: 0), yaw: yaw)
        draw(metalFinish(), at: spot, reach: .distant) { mesh in
            mesh.tube(frame.point(0, 0, 0), frame.point(0, height, 0), radius: 0.045, tip: 0.022, sides: 6)
            mesh.tube(frame.point(0, height, 0), frame.point(0.42, height + 0.16, 0), radius: 0.022, tip: 0.014, sides: 5)
            mesh.box(frame.moved(0, 0.05, 0), size: [0.5, 0.1, 0.5])
        }
        let cloth = finish("circuit.flags", layered: true) {
            RaceSurfaces.cards(RacePrint.sheet, through: [0.25, 0.25, 0.25], sun: atmosphere.sunDirection, cut: 0.02, sway: 0.07, pace: 3.1)
        }
        let rows = 8
        draw(cloth, at: spot, reach: .distant) { mesh in
            for (face, tile) in [(Float(1), design.tile), (-1, design.tile.mirrored)] {
                let first = UInt32(mesh.positions.count)
                for row in 0...rows {
                    let t = Float(row) / Float(rows), y = height * (0.28 + 0.72 * t)
                    let reachOut = 0.62 + 0.36 * sin(t * .pi * 0.62) - (row == rows ? 0.30 : 0)
                    for column in 0...1 {
                        let x = Float(column) * reachOut + 0.03
                        let ripple = Float(column) * 0.07 * sin(t * 9)
                        mesh.vertex(frame.point(x, y + (row == rows ? Float(column) * 0.10 : 0), ripple), simd_normalize(frame.forward * face + frame.up * 0.4),
                                    [tile.low.x + (tile.high.x - tile.low.x) * Float(column), tile.low.y + (tile.high.y - tile.low.y) * t], [Float(column), 1])
                    }
                }
                for row in 0..<UInt32(rows) {
                    let a = first + row * 2, order = face > 0 ? [a, a + 1, a + 3, a, a + 3, a + 2] : [a, a + 3, a + 1, a, a + 2, a + 3]
                    mesh.triangle(order[0], order[1], order[2])
                    mesh.triangle(order[3], order[4], order[5])
                }
            }
        }
        shade.cast(.post, at: spot, width: 0.9, height: Double(height), strength: 0.7)
    }

    func fence(from: Double, to: Double, side: Double, offset: Double = 9.9, base: Float = 0, height: Float = 2.6) {
        let mesh = finish("kit.fence") {
            var material = RaceSurfaces.solid(UIColor(white: atmosphere.night ? 0.34 : 0.56, alpha: 1), metallic: 0.4, roughness: 0.5)
            if let wire = Self.wire { material.blending = .transparent(opacity: .init(texture: .init(wire, sampler: RaceSurfaces.tiling))) }
            material.faceCulling = .none
            return material
        }
        let posts = Int(((to - from) / 3).rounded(.up))
        run(mesh, from: from, to: to, step: 3, reach: .standard) { sheet, frames in
            for index in 0..<(frames.count - 1) {
                let a = frames[index].point(side * offset, base), b = frames[index + 1].point(side * offset, base), up = SIMD3<Float>(0, height, 0)
                let wide = simd_distance(a, b) / 1.6
                sheet.quad(a, b, b + up, a + up, tile: RaceTile(low: .zero, high: [wide, height / 1.6]))
            }
        }
        for index in 0...max(1, posts) {
            let along = from + (to - from) * Double(index) / Double(max(1, posts))
            let frame = lane.frame(at: along).local(side * offset, base)
            draw(metalFinish(), along: along, reach: .close) { pole in
                pole.tube(frame.point(0, 0, 0), frame.point(0, height, 0), radius: 0.04, sides: 6)
                pole.tube(frame.point(0, height, 0), frame.point(Float(-side) * 0.35, height + 0.42, 0), radius: 0.03, sides: 5)
            }
        }
        run(metalFinish(), from: from, to: to, step: 4, reach: .close) { rail, frames in
            for index in 0..<(frames.count - 1) {
                rail.tube(frames[index].point(side * offset, base + height), frames[index + 1].point(side * offset, base + height), radius: 0.022, sides: 4)
            }
        }
    }

    private static let wire: TextureResource? = RaceTextures.draw("kit.wire", width: 512, height: 512, opaque: false) { cg, _ in
        cg.setLineWidth(3.4)
        cg.setStrokeColor(UIColor.white.cgColor)
        let pitch: CGFloat = 32
        for index in -17...33 {
            let x = CGFloat(index) * pitch
            cg.move(to: CGPoint(x: x, y: 0))
            cg.addLine(to: CGPoint(x: x + 512, y: 512))
            cg.move(to: CGPoint(x: x, y: 512))
            cg.addLine(to: CGPoint(x: x + 512, y: 0))
        }
        cg.strokePath()
    }

    func crowd(on frame: RaceFrame, width: Float, rows: Int, rise: Float = 0.42, depth: Float = 0.86, density: Double = 0.86, seed: Int = 1, reach: RaceReach = .standard) {
        let people = finish("kit.crowd", cards: true) {
            RaceSurfaces.cards(RaceTextures.load("kit_crowd.png"), tint: style.crowd * (atmosphere.night ? [0.75, 0.8, 0.95] : [1, 1, 1]), through: [0.10, 0.10, 0.10], sun: atmosphere.sunDirection, cut: 0.45, sway: 0.012, bob: 0.05, pace: 1.7)
        }
        var dice = RaceDice(seed)
        let spot = SIMD2(Double(frame.origin.x), Double(frame.origin.z)), poses = [2, 3, 4, 7, 2, 4, 7, 3, 0, 1, 6, 5, 4, 7]
        draw(people, at: spot, reach: reach) { mesh in
            for row in 0..<rows {
                var x = -width / 2 + 0.3 + dice.float(0, 0.25)
                while x < width / 2 - 0.25 {
                    if dice.roll() < density {
                        let tall = dice.float(1.28, 1.52), base = frame.point(x, Float(row) * rise, -Float(row) * depth + dice.float(-0.08, 0.08))
                        let tile = RaceTile(column: poses[dice.pick(poses.count)], row: dice.pick(4), columns: 8, rows: 4, inset: 0.003)
                        let first = mesh.positions.count
                        mesh.card(base, right: frame.right * tall * 0.52, height: tall, tile: dice.roll() < 0.5 ? tile : tile.mirrored, sway: 1, depth: 0.55, normal: simd_normalize(frame.forward + frame.up * 0.8))
                        let excited = dice.float(0.3, 1), phase = dice.float(0.80, 1)
                        for index in first..<mesh.positions.count { mesh.extras[index] = [excited, phase] }
                    }
                    x += dice.float(0.46, 0.60)
                }
            }
        }
    }

    func lamp(at along: Double, side: Double, offset: Double = 10.0, height: Float = 7.4, arm: Float = 2.6, color: SIMD3<Float>? = nil, pool: Double = 9, lit: Bool? = nil) {
        let frame = lane.frame(at: along), spot = frame.plan(side * offset)
        guard lane.locate(spot).distance >= 9.6 else { return }
        let on = lit ?? atmosphere.night, tone = color ?? style.lamp
        let base = RaceFrame(origin: onGround(spot, ground, height: 0), right: frame.local().right * Float(-side), forward: frame.local().forward * Float(-side))
        let head = base.point(arm, height + 0.35, 0)
        draw(darkFinish(), along: along, reach: .distant) { mesh in
            mesh.tube(base.point(0, -0.2, 0), base.point(0, 0.9, 0), radius: 0.13, sides: 8)
            mesh.tube(base.point(0, 0.9, 0), base.point(0, height - 0.6, 0), radius: 0.085, tip: 0.06, sides: 8)
            var last = base.point(0, height - 0.6, 0)
            for step in 1...5 {
                let t = Float(step) / 5, next = base.point(arm * (1 - cos(t * .pi / 2)), height - 0.6 + 0.95 * sin(t * .pi / 2), 0)
                mesh.tube(last, next, radius: 0.052, tip: 0.045, sides: 6)
                last = next
            }
            mesh.box(RaceFrame(origin: head, right: base.right, forward: base.forward), size: [0.82, 0.10, 0.30], bevel: 0.03, base: true)
        }
        let lens = finish(on ? "kit.lamp.\(tone)" : "kit.lamp.off") {
            on ? RaceSurfaces.light(RaceSurfaces.ui(tone), intensity: 6) : RaceSurfaces.solid(UIColor(white: 0.75, alpha: 1), roughness: 0.2)
        }
        draw(lens, along: along, reach: .distant) { mesh in
            let y = head - SIMD3<Float>(0, 0.056, 0), r = base.right * 0.34, f = base.forward * 0.11
            mesh.quad(y - r - f, y + r - f, y + r + f, y - r + f, normal: [0, -1, 0])
            mesh.quad(y - r + f, y + r + f, y + r - f, y - r - f, normal: [0, -1, 0])
        }
        if on { shade.glow(SIMD2(Double(head.x), Double(head.z)), radius: pool, strength: 0.85) }
        shade.cast(.post, at: spot, width: 0.5, height: Double(height), strength: atmosphere.night ? 0.2 : 0.8)
        featureCount += 1
    }

    func plant(_ kind: RacePlant, at spot: SIMD2<Double>, width: Float, height: Float? = nil, cards: Int = 2, yaw: Float = 0, finish chosen: RaceFinish? = nil, reach: RaceReach = .close, contact: Bool = true) {
        let base = onGround(spot, ground, height: -0.05), tall = height ?? width
        draw(chosen ?? leafFinish(), at: spot, reach: reach) { mesh in
            for index in 0..<cards {
                let angle = yaw + Float(index) / Float(cards) * .pi
                let right = SIMD3<Float>(cos(angle), 0, sin(angle)) * width
                mesh.card(base, right: right, height: tall, tile: index.isMultiple(of: 2) ? kind.tile : kind.tile.mirrored, lean: [sin(angle * 3) * tall * 0.08, 0, cos(angle * 2) * tall * 0.08], depth: 0.1)
            }
        }
        if contact { shade.contact(spot, radius: Double(width) * 0.62, strength: 0.5) }
    }

    func container(at frame: RaceFrame, color: UIColor, reach: RaceReach = .distant) {
        let skin = finish("kit.container.\(color.hash)") {
            var material = RaceSurfaces.solid(color, metallic: 0.15, roughness: 0.55)
            if let grime = RaceTextures.load("kit_container_diff.jpg") { material.baseColor = .init(tint: color, texture: .init(grime, sampler: RaceSurfaces.tiling)) }
            if let ribs = RaceTextures.load("kit_container_norm.jpg", raw: true) { material.normal = .init(texture: .init(ribs, sampler: RaceSurfaces.tiling)) }
            material.textureCoordinateTransform = .init(scale: [0.5, 0.386])
            return material
        }
        let spot = SIMD2(Double(frame.origin.x), Double(frame.origin.z))
        draw(skin, at: spot, reach: reach) { mesh in
            mesh.box(frame.moved(0, 1.295, 0), size: [2.36, 2.47, 6.0])
            for x: Float in [-1.18, 1.18] {
                for z: Float in [-2.99, 2.99] { mesh.box(frame.moved(x, 1.295, z), size: [0.14, 2.59, 0.14]) }
                for y: Float in [0.07, 2.53] { mesh.box(frame.moved(x, y, 0), size: [0.10, 0.12, 5.9]) }
            }
            for z: Float in [-3.01, 3.01] { for y: Float in [0.07, 2.53] { mesh.box(frame.moved(0, y, z), size: [2.3, 0.12, 0.08]) } }
        }
        draw(metalFinish(), at: spot, reach: .close) { mesh in
            for x: Float in [-0.72, -0.28, 0.28, 0.72] { mesh.tube(frame.point(x, 0.15, 3.05), frame.point(x, 2.45, 3.05), radius: 0.02, sides: 5) }
        }
    }
}
