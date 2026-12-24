import RealityKit
import UIKit
import simd

enum DesertPrint {
    case motel, yunxin, vacancy, fuel, disc, pump, door, curtain, shop, arrow, cola, mural, railway, garage

    var tile: RaceTile {
        func area(_ x: Float, _ y: Float, _ w: Float, _ h: Float) -> RaceTile {
            RaceTile(low: [(x + 2) / 2_048, 1 - (y + h - 2) / 1_024], high: [(x + w - 2) / 2_048, 1 - (y + 2) / 1_024])
        }
        switch self {
        case .motel: return area(0, 0, 1_024, 256)
        case .yunxin: return area(1_024, 0, 512, 256)
        case .vacancy: return area(1_536, 0, 512, 128)
        case .cola: return area(1_536, 128, 512, 128)
        case .fuel: return area(0, 256, 1_024, 192)
        case .disc: return area(1_024, 256, 512, 512)
        case .pump: return area(1_536, 256, 256, 512)
        case .door: return area(1_792, 256, 256, 512)
        case .curtain: return area(0, 448, 512, 320)
        case .shop: return area(512, 448, 512, 320)
        case .arrow: return area(0, 768, 1_024, 256)
        case .mural: return area(1_024, 768, 512, 256)
        case .railway: return area(1_536, 768, 512, 128)
        case .garage: return area(1_536, 896, 512, 128)
        }
    }

    @MainActor static let sheet: TextureResource? = RaceTextures.draw("desert.print", width: 2_048, height: 1_024) { cg, bounds in
        let cream = UIColor(red: 0.93, green: 0.87, blue: 0.74, alpha: 1), red = UIColor(red: 0.74, green: 0.16, blue: 0.09, alpha: 1)
        let teal = UIColor(red: 0.07, green: 0.40, blue: 0.42, alpha: 1), ink = UIColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 1)
        let gold = UIColor(red: 0.96, green: 0.66, blue: 0.16, alpha: 1)
        cream.setFill()
        cg.fill(bounds)
        func bulbs(_ rect: CGRect, _ step: CGFloat, _ size: CGFloat) {
            var spots = [CGPoint]()
            for x in stride(from: rect.minX, through: rect.maxX, by: step) { spots += [CGPoint(x: x, y: rect.minY), CGPoint(x: x, y: rect.maxY)] }
            for y in stride(from: rect.minY + step, to: rect.maxY, by: step) { spots += [CGPoint(x: rect.minX, y: y), CGPoint(x: rect.maxX, y: y)] }
            for spot in spots {
                UIColor(red: 1, green: 0.86, blue: 0.5, alpha: 1).setFill()
                cg.fillEllipse(in: CGRect(x: spot.x - size / 2, y: spot.y - size / 2, width: size, height: size))
            }
        }
        teal.setFill()
        cg.fill(CGRect(x: 0, y: 0, width: 1_024, height: 256))
        for (index, letter) in "MOTEL".enumerated() {
            let rect = CGRect(x: 58 + CGFloat(index) * 184, y: 38, width: 172, height: 180)
            red.setFill()
            cg.fill(rect)
            RaceTextures.write(String(letter), in: rect, size: 176, color: cream, slant: 0, on: cg)
        }
        bulbs(CGRect(x: 20, y: 18, width: 984, height: 220), 32.8, 12)
        red.setFill()
        cg.fill(CGRect(x: 1_024, y: 0, width: 512, height: 256))
        RaceTextures.write("YUNXIN", in: CGRect(x: 1_050, y: 20, width: 460, height: 216), size: 130, color: cream, slant: 0.24, on: cg)
        ink.setFill()
        cg.fill(CGRect(x: 1_536, y: 0, width: 512, height: 128))
        RaceTextures.write("VACANCY", in: CGRect(x: 1_556, y: 8, width: 472, height: 112), size: 88, color: UIColor(red: 1, green: 0.36, blue: 0.24, alpha: 1), weight: .bold, slant: 0, spacing: 8, on: cg)
        gold.setFill()
        cg.fill(CGRect(x: 1_536, y: 128, width: 512, height: 128))
        RaceTextures.write("COLD DRINKS", in: CGRect(x: 1_556, y: 136, width: 472, height: 112), size: 72, color: red, slant: 0.1, on: cg)
        red.setFill()
        cg.fill(CGRect(x: 0, y: 256, width: 1_024, height: 30))
        cg.fill(CGRect(x: 0, y: 418, width: 1_024, height: 30))
        RaceTextures.write("FUEL  &  SERVICE", in: CGRect(x: 30, y: 286, width: 964, height: 132), size: 118, color: red, slant: 0, on: cg)
        teal.setFill()
        cg.fill(CGRect(x: 1_024, y: 256, width: 512, height: 512))
        cream.setFill()
        cg.fillEllipse(in: CGRect(x: 1_044, y: 276, width: 472, height: 472))
        red.setFill()
        cg.fillEllipse(in: CGRect(x: 1_066, y: 298, width: 428, height: 428))
        cream.setFill()
        cg.fill(CGRect(x: 1_066, y: 440, width: 428, height: 144))
        RaceTextures.write("FUEL", in: CGRect(x: 1_080, y: 440, width: 400, height: 144), size: 150, color: teal, slant: 0, on: cg)
        red.setFill()
        cg.fill(CGRect(x: 1_536, y: 256, width: 256, height: 512))
        cream.setFill()
        cg.fill(CGRect(x: 1_556, y: 300, width: 216, height: 170))
        ink.setFill()
        for row in 0..<3 { cg.fill(CGRect(x: 1_572, y: 314 + CGFloat(row) * 50, width: 184, height: 38)) }
        for row in 0..<3 { RaceTextures.write(["0 4 8", "1 2 6", "0 3 9"][row], in: CGRect(x: 1_572, y: 314 + CGFloat(row) * 50, width: 184, height: 38), size: 32, color: cream, weight: .bold, slant: 0, on: cg) }
        RaceTextures.write("YUNXIN", in: CGRect(x: 1_556, y: 500, width: 216, height: 70), size: 50, color: cream, on: cg)
        cream.setFill()
        cg.fill(CGRect(x: 1_536, y: 610, width: 256, height: 12))
        cream.setFill()
        cg.fill(CGRect(x: 1_792, y: 256, width: 256, height: 512))
        teal.setFill()
        cg.fill(CGRect(x: 1_812, y: 276, width: 216, height: 492))
        cg.setStrokeColor(UIColor(white: 0, alpha: 0.35).cgColor)
        cg.setLineWidth(6)
        for (y, h) in [(CGFloat(300), CGFloat(180)), (510, 220)] { cg.stroke(CGRect(x: 1_840, y: y, width: 160, height: h)) }
        gold.setFill()
        cg.fillEllipse(in: CGRect(x: 1_830, y: 500, width: 18, height: 18))
        func pane(_ rect: CGRect, _ low: UIColor, _ high: UIColor) {
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [high.cgColor, low.cgColor] as CFArray, locations: [0, 1]) else { return }
            cg.saveGState()
            cg.clip(to: rect)
            cg.drawLinearGradient(gradient, start: rect.origin, end: CGPoint(x: rect.minX, y: rect.maxY), options: [])
            cg.restoreGState()
        }
        let night = UIColor(red: 0.05, green: 0.08, blue: 0.10, alpha: 1), sky = UIColor(red: 0.30, green: 0.40, blue: 0.48, alpha: 1)
        pane(CGRect(x: 0, y: 448, width: 512, height: 320), night, sky)
        UIColor(red: 0.80, green: 0.62, blue: 0.40, alpha: 0.75).setFill()
        for fold in 0..<9 where fold != 4 { cg.fill(CGRect(x: 14 + CGFloat(fold) * 55, y: 462, width: 40, height: 292)) }
        pane(CGRect(x: 512, y: 448, width: 512, height: 320), night, sky)
        var dice = RaceDice(33)
        for shelf in 0..<3 {
            let y = 540 + CGFloat(shelf) * 74
            UIColor(white: 0.55, alpha: 0.7).setFill()
            cg.fill(CGRect(x: 526, y: y + 46, width: 484, height: 6))
            for item in 0..<22 where dice.roll() < 0.85 {
                UIColor(hue: dice.roll(), saturation: 0.55, brightness: 0.62, alpha: 0.85).setFill()
                let tall = dice.roll(18, 42)
                cg.fill(CGRect(x: 532 + CGFloat(item) * 21.5, y: y + 46 - tall, width: 15, height: tall))
            }
        }
        for x in [CGFloat(0), 506, 512, 1_018, 250, 764] {
            cream.setFill()
            cg.fill(CGRect(x: x, y: 448, width: 8, height: 320))
        }
        for y in [CGFloat(448), 760] { cg.fill(CGRect(x: 0, y: y, width: 1_024, height: 8)) }
        UIColor(red: 0.10, green: 0.09, blue: 0.09, alpha: 1).setFill()
        cg.fill(CGRect(x: 0, y: 768, width: 1_024, height: 256))
        gold.setFill()
        cg.move(to: CGPoint(x: 30, y: 896))
        for (x, y) in [(300, 788), (300, 850), (990, 850), (990, 942), (300, 942), (300, 1_004)] { cg.addLine(to: CGPoint(x: x, y: y)) }
        cg.closePath()
        cg.fillPath()
        bulbs(CGRect(x: 320, y: 872, width: 640, height: 48), 40, 16)
        let dusk = UIColor(red: 0.90, green: 0.55, blue: 0.24, alpha: 1), clay = UIColor(red: 0.50, green: 0.20, blue: 0.12, alpha: 1), plum = UIColor(red: 0.30, green: 0.16, blue: 0.20, alpha: 1)
        let mural = CGRect(x: 1_024, y: 768, width: 512, height: 256)
        cg.saveGState()
        cg.clip(to: mural)
        dusk.setFill()
        cg.fill(mural)
        for ray in 0..<14 where ray.isMultiple(of: 2) {
            let a = CGFloat(ray) / 14 * .pi, b = CGFloat(ray + 1) / 14 * .pi
            gold.setFill()
            cg.move(to: CGPoint(x: 1_400, y: 930))
            for angle in [a, b] { cg.addLine(to: CGPoint(x: 1_400 + cos(angle) * 460, y: 930 - sin(angle) * 460)) }
            cg.fillPath()
        }
        red.setFill()
        cg.fillEllipse(in: CGRect(x: 1_330, y: 860, width: 140, height: 140))
        for (color, points) in [(clay, [(1_024, 1_024), (1_024, 930), (1_060, 930), (1_078, 872), (1_170, 872), (1_190, 934), (1_290, 940), (1_330, 1_024)]),
                                (plum, [(1_200, 1_024), (1_240, 962), (1_390, 958), (1_410, 926), (1_490, 926), (1_504, 966), (1_536, 966), (1_536, 1_024)])] {
            color.setFill()
            cg.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
            cg.fillPath()
        }
        RaceTextures.write("YUNXIN", in: CGRect(x: 1_040, y: 776, width: 330, height: 104), size: 100, color: cream, slant: 0.2, on: cg)
        cg.restoreGState()
        UIColor(red: 0.42, green: 0.13, blue: 0.09, alpha: 1).setFill()
        cg.fill(CGRect(x: 1_536, y: 768, width: 512, height: 128))
        cg.setStrokeColor(cream.cgColor)
        cg.setLineWidth(5)
        cg.stroke(CGRect(x: 1_546, y: 778, width: 492, height: 108))
        RaceTextures.write("YUNXIN  RAILWAY", in: CGRect(x: 1_560, y: 784, width: 464, height: 96), size: 62, color: cream, slant: 0, spacing: 3, on: cg)
        teal.setFill()
        cg.fill(CGRect(x: 1_536, y: 896, width: 512, height: 128))
        RaceTextures.write("TYRES & REPAIR", in: CGRect(x: 1_552, y: 904, width: 480, height: 112), size: 68, color: gold, slant: 0, on: cg)
        for _ in 0..<2_600 {
            let r = dice.roll(0.8, 5)
            UIColor(red: 0.42, green: 0.26, blue: 0.15, alpha: dice.roll(0.04, 0.30)).setFill()
            cg.fillEllipse(in: CGRect(x: dice.roll(0, 2_048), y: dice.roll(0, 1_024), width: r, height: r * dice.roll(1, 6)))
        }
    }
}

extension RaceKitMesh {
    mutating func timber(_ from: SIMD3<Float>, _ to: SIMD3<Float>, width: Float, height: Float, hint: SIMD3<Float> = [0, 1, 0]) {
        let axis = to - from, length = simd_length(axis)
        guard length > 0.001 else { return }
        let along = axis / length
        let side = simd_normalize(simd_cross(abs(simd_dot(hint, along)) > 0.98 ? [1, 0, 0] : hint, along)), up = simd_cross(along, side)
        let x = side * width / 2, y = up * height / 2, shift = simd_fract(from.x * 0.37 + from.z * 0.61)
        for (a, b, wide) in [(x - y, x + y, height), (x + y, -x + y, width), (-x + y, -x - y, height), (-x - y, x - y, width)] {
            quad(from + a, from + b, to + b, to + a, tile: RaceTile(low: [shift, 0], high: [shift + wide, length]), normal: simd_normalize(a + b))
        }
        quad(to + x - y, to + x + y, to - x + y, to - x - y, tile: RaceTile(low: .zero, high: [height, width]), normal: along)
        quad(from - x - y, from - x + y, from + x + y, from + x - y, tile: RaceTile(low: .zero, high: [height, width]), normal: -along)
    }
}

extension RaceStage {
    func desertPrint() -> RaceFinish { finish("desert.print") { RaceSurfaces.printed(DesertPrint.sheet, glow: 0.12, roughness: 0.6) } }

    func timberFinish() -> RaceFinish { woodFinish("desert.timber", tint: [0.92, 0.56, 0.33]) }

    func woodFinish(_ name: String = "desert.wood", tint: SIMD3<Float> = [0.52, 0.40, 0.30]) -> RaceFinish {
        finish(name) {
            var material = RaceSurfaces.solid(RaceSurfaces.ui(tint), roughness: 0.92)
            if let grain = Self.grain { material.baseColor = .init(tint: RaceSurfaces.ui(tint), texture: .init(grain, sampler: RaceSurfaces.tiling)) }
            material.textureCoordinateTransform = .init(scale: [0.9, 0.22])
            return material
        }
    }

    func stuccoFinish(_ name: String, tint: SIMD3<Float>) -> RaceFinish {
        finish(name) {
            var material = RaceSurfaces.solid(RaceSurfaces.ui(tint), roughness: 0.92)
            if let plaster = Self.plaster { material.baseColor = .init(tint: RaceSurfaces.ui(tint), texture: .init(plaster, sampler: RaceSurfaces.tiling)) }
            if let relief = RaceTextures.load("ground_concrete_norm.jpg", raw: true) { material.normal = .init(texture: .init(relief, sampler: RaceSurfaces.tiling)) }
            material.textureCoordinateTransform = .init(scale: [0.25, 0.25])
            return material
        }
    }

    private static let plaster: TextureResource? = RaceTextures.draw("desert.plaster", width: 512, height: 512) { cg, bounds in
        UIColor(white: 0.95, alpha: 1).setFill()
        cg.fill(bounds)
        var dice = RaceDice(91)
        for _ in 0..<420 {
            let r = dice.roll(6, 70)
            UIColor(red: 0.56, green: 0.42, blue: 0.30, alpha: dice.roll(0.02, 0.10)).setFill()
            cg.fillEllipse(in: CGRect(x: dice.roll(-40, 512), y: dice.roll(-40, 512), width: r, height: r * dice.roll(0.6, 2.6)))
        }
        for _ in 0..<46 {
            UIColor(red: 0.34, green: 0.24, blue: 0.17, alpha: dice.roll(0.05, 0.18)).setFill()
            cg.fill(CGRect(x: dice.roll(0, 512), y: dice.roll(0, 420), width: dice.roll(1, 5), height: dice.roll(40, 190)))
        }
    }

    func rustFinish() -> RaceFinish {
        finish("desert.rust") {
            var material = RaceSurfaces.solid(.white, metallic: 0.25, roughness: 0.72)
            if let rust = Self.rust { material.baseColor = .init(tint: .white, texture: .init(rust, sampler: RaceSurfaces.tiling)) }
            if let ribs = RaceTextures.load("kit_container_norm.jpg", raw: true) { material.normal = .init(texture: .init(ribs, sampler: RaceSurfaces.tiling)) }
            material.textureCoordinateTransform = .init(scale: [0.8, 0.5])
            return material
        }
    }

    private static let grain: TextureResource? = RaceTextures.draw("desert.grain", width: 256, height: 1_024) { cg, bounds in
        UIColor(white: 0.80, alpha: 1).setFill()
        cg.fill(bounds)
        var dice = RaceDice(71)
        for _ in 0..<900 {
            let x = dice.roll(0, 256), y = dice.roll(-200, 1_024), long = dice.roll(60, 520)
            UIColor(white: dice.roll() < 0.62 ? 0.22 : 0.98, alpha: dice.roll(0.04, 0.26)).setFill()
            cg.fill(CGRect(x: x, y: y, width: dice.roll(0.6, 3.4), height: long))
        }
        for _ in 0..<16 {
            UIColor(white: 0.06, alpha: dice.roll(0.35, 0.75)).setFill()
            cg.fill(CGRect(x: dice.roll(0, 256), y: dice.roll(0, 900), width: dice.roll(1, 3), height: dice.roll(80, 320)))
        }
    }

    private static let rust: TextureResource? = RaceTextures.draw("desert.rust", width: 512, height: 512) { cg, bounds in
        UIColor(red: 0.56, green: 0.50, blue: 0.45, alpha: 1).setFill()
        cg.fill(bounds)
        var dice = RaceDice(52)
        for _ in 0..<520 {
            let r = dice.roll(4, 46)
            UIColor(red: dice.roll(0.36, 0.58), green: dice.roll(0.17, 0.27), blue: 0.10, alpha: dice.roll(0.05, 0.28)).setFill()
            cg.fillEllipse(in: CGRect(x: dice.roll(-20, 512), y: dice.roll(-20, 512), width: r, height: r * dice.roll(1, 4)))
        }
    }

    private static let patina: TextureResource? = RaceTextures.draw("desert.patina", width: 1_024, height: 256) { cg, bounds in
        UIColor(red: 0.50, green: 0.475, blue: 0.44, alpha: 1).setFill()
        cg.fill(bounds)
        var dice = RaceDice(63)
        for _ in 0..<900 {
            let r = dice.roll(3, 26)
            UIColor(red: dice.roll(0.36, 0.52), green: dice.roll(0.22, 0.32), blue: 0.15, alpha: dice.roll(0.03, 0.16)).setFill()
            cg.fillEllipse(in: CGRect(x: dice.roll(-20, 1_024), y: dice.roll(-10, 256), width: r * dice.roll(1, 4), height: r))
        }
        for joint in 0..<4 {
            let x = CGFloat(joint) * 256
            UIColor(white: 0.14, alpha: 0.42).setFill()
            cg.fill(CGRect(x: x, y: 0, width: 3, height: 256))
            for bolt in 0..<4 {
                UIColor(red: 0.30, green: 0.15, blue: 0.09, alpha: 0.9).setFill()
                cg.fillEllipse(in: CGRect(x: x + 10, y: CGFloat(bolt) * 62 + 24, width: 7, height: 12))
                UIColor(red: 0.36, green: 0.18, blue: 0.10, alpha: 0.35).setFill()
                cg.fill(CGRect(x: x + 11, y: CGFloat(bolt) * 62 + 32, width: 5, height: dice.roll(18, 60)))
            }
        }
    }

    func weatherRails() {
        let steel = finish("desert.rail") {
            var material = RaceSurfaces.solid(.white, metallic: 0.12, roughness: 0.78)
            if let patina = Self.patina { material.baseColor = .init(tint: .white, texture: .init(patina, sampler: RaceSurfaces.tiling)) }
            material.specular = .init(floatLiteral: 0.3)
            material.textureCoordinateTransform = .init(scale: [0.0625, 2.2])
            return material
        }
        let wave: [SIMD2<Float>] = [[-0.002, 0.432], [0.022, 0.448], [-0.012, 0.485], [-0.012, 0.529], [0.050, 0.570], [0.050, 0.610], [-0.012, 0.651], [-0.012, 0.695], [0.022, 0.732], [-0.002, 0.748]]
        let block = 8.0, count = Int(track.length / block), size = track.length / Double(count)
        for side in [-1.0, 1.0] {
            let front = wave.map { SIMD2(Float(side) * (Float(Self.railOffset) + $0.x), $0.y) }
            let kinds = (0..<count).map { barrier(at: (Double($0) + 0.5) * size, side: side) }
            var index = 0
            while index < count {
                let end = kinds[index...].firstIndex { $0 != kinds[index] } ?? count
                if kinds[index] == .rail {
                    run(steel, from: Double(index) * size, to: Double(end) * size, step: 4, reach: .distant) { mesh, frames in
                        mesh.sweep(frames.map { $0.local() }, profile: side > 0 ? front : front.reversed(), along: frames.map { Float($0.along) }, smooth: true)
                    }
                }
                index = end
            }
        }
    }

    func telegraph(from: Double, to: Double, side: Double, offset: Double, spacing: Double = 44, seed: Int) {
        var dice = RaceDice(seed)
        let wood = woodFinish(), glass = finish("kit.desert.insulator") { RaceSurfaces.solid(UIColor(red: 0.46, green: 0.62, blue: 0.60, alpha: 1), roughness: 0.25) }
        let wire = wireFinish()
        let count = max(1, Int((to - from) / spacing))
        var last: [SIMD3<Float>]?
        for index in 0...count {
            let along = from + (to - from) * Double(index) / Double(count)
            let frame = lane.frame(at: along), spot = frame.plan(side * offset)
            guard lane.locate(spot).distance > 10.2, (DesertGround.shared?.rock(at: spot) ?? 0) < 0.2 else {
                last = nil
                continue
            }
            let base = RaceFrame(origin: onGround(spot, ground, height: -0.4), yaw: Float(atan2(frame.forward.x, frame.forward.y)) + dice.float(-0.05, 0.05)).tipped(dice.float(-0.022, 0.022))
            let tall: Float = 8.9 + dice.float(-0.3, 0.3)
            var tips = [SIMD3<Float>]()
            draw(wood, along: along, reach: .distant) { mesh in
                mesh.tube(base.origin, base.point(0, tall, 0), radius: 0.15, tip: 0.095, sides: 8, capped: true)
                for (y, half) in [(tall - 0.45, Float(1.25)), (tall - 1.25, Float(0.95))] {
                    mesh.timber(base.point(-half, y, 0.13), base.point(half, y, 0.13), width: 0.12, height: 0.10)
                    for x in [-half * 0.55, half * 0.55] { mesh.timber(base.point(x, y, 0.13), base.point(0, y - 0.55, 0.10), width: 0.05, height: 0.03) }
                    for x in [-half + 0.1, -half * 0.45, half * 0.45, half - 0.1] { tips.append(base.point(x, y + 0.20, 0.13)) }
                }
            }
            draw(glass, along: along, reach: .close) { mesh in
                for tip in tips { mesh.tube(tip - [0, 0.15, 0], tip, radius: 0.045, tip: 0.03, sides: 5, capped: true) }
            }
            if let last {
                func hang(_ chosen: [Int], _ steps: Int, _ mesh: inout RaceKitMesh) {
                    for (one, two) in chosen.map({ (last[$0], tips[$0]) }) {
                        let sag = simd_distance(one, two) * 0.022
                        let path = (0...steps).map { Float($0) / Float(steps) }.map { one + (two - one) * $0 - [0, sag * 4 * $0 * (1 - $0), 0] }
                        for (p, q) in zip(path, path.dropFirst()) { string(p, q, on: &mesh) }
                    }
                }
                draw(wire, along: along - spacing / 2, reach: RaceReach(near: 0, far: 300)) { hang([0, 3, 6], 9, &$0) }
                draw(wire, along: along - spacing / 2, reach: .detail) { hang([1, 2, 4, 5, 7], 7, &$0) }
            }
            last = tips
            shade.cast(.post, at: spot, width: 0.7, height: Double(tall) - 0.4, strength: 0.75)
            shade.contact(spot, radius: 0.7, strength: 0.5)
            featureCount += 1
        }
    }

    func ranchFence(from: Double, to: Double, side: Double, offset: Double, seed: Int) {
        var dice = RaceDice(seed)
        let wood = woodFinish(), wire = wireFinish()
        var last: (base: SIMD3<Float>, up: SIMD3<Float>)?
        var along = from
        while along < to {
            let spot = lane.frame(at: along).plan(side * (offset + dice.roll(-0.15, 0.15)))
            guard lane.locate(spot).distance > 10.0, (DesertGround.shared?.rock(at: spot) ?? 0) < 0.15 else {
                last = nil
                along += 3.4
                continue
            }
            let base = onGround(spot, ground, height: -0.25), up = simd_normalize(SIMD3<Float>(dice.float(-0.09, 0.09), 1, dice.float(-0.09, 0.09)))
            let tall = dice.float(1.35, 1.6)
            draw(wood, along: along, reach: .close) { $0.tube(base, base + up * tall, radius: 0.062, tip: 0.05, sides: 6, capped: true) }
            shade.contact(spot, radius: 0.35, strength: 0.4)
            if let last {
                draw(wire, along: along, reach: .detail) { mesh in
                    for height: Float in [0.55, 0.88, 1.2] { string(last.base + last.up * height, base + up * height, on: &mesh) }
                }
            }
            last = (base, up)
            along += 3.4
        }
    }

    func trestle(at along: Double) {
        let centre = lane.frame(at: along), frame = centre.local(), wood = timberFinish(), dark = rustFinish(), rail = darkFinish()
        let low: Float = 7.5, high: Float = 9.5, half: Float = 1.75, reach: Float = 20
        draw(wood, along: along, reach: .distant) { mesh in
            for z in [-half, half] {
                mesh.timber(frame.point(-reach, low, z), frame.point(reach, low, z), width: 0.34, height: 0.42)
                mesh.timber(frame.point(-reach, high, z), frame.point(reach, high, z), width: 0.34, height: 0.36)
                for bay in -8..<8 {
                    let a = Float(bay) * 2.5, b = a + 2.5
                    mesh.timber(frame.point(a, low, z), frame.point(a, high, z), width: 0.24, height: 0.24, hint: frame.forward)
                    mesh.timber(frame.point(bay < 0 ? a : b, low, z), frame.point(bay < 0 ? b : a, high, z), width: 0.18, height: 0.22, hint: frame.forward)
                }
            }
            for sleeper in 0..<72 {
                let x = -reach + (Float(sleeper) + 0.5) * reach * 2 / 72
                mesh.timber(frame.point(x, high + 0.27, -half - 0.55), frame.point(x, high + 0.27, half + 0.55), width: 0.24, height: 0.18)
            }
            for x: Float in [-10.9, 10.9] {
                for (z, foot) in [(-half, -half - 1.5), (half, half + 1.5), (Float(0), Float(0))] {
                    mesh.timber(frame.point(x, -0.6, foot), frame.point(x, low - 0.15, z), width: 0.36, height: 0.36, hint: frame.right)
                }
                mesh.timber(frame.point(x, low - 0.32, -half - 0.8), frame.point(x, low - 0.32, half + 0.8), width: 0.42, height: 0.38)
                mesh.timber(frame.point(x, 3.9, -half - 1.0), frame.point(x, 3.9, half + 1.0), width: 0.2, height: 0.26)
                mesh.timber(frame.point(x + 0.2, 0.3, -half - 1.35), frame.point(x + 0.2, 3.9, half + 0.7), width: 0.1, height: 0.24, hint: frame.right)
                mesh.timber(frame.point(x - 0.2, 0.3, half + 1.35), frame.point(x - 0.2, 3.9, -half - 0.7), width: 0.1, height: 0.24, hint: frame.right)
                mesh.timber(frame.point(x + 0.2, 3.9, -half - 0.7), frame.point(x + 0.2, low - 0.4, half + 0.2), width: 0.1, height: 0.24, hint: frame.right)
                let inward: Float = x < 0 ? 1 : -1
                for z in [-half, half] { mesh.timber(frame.point(x, 5.0, z), frame.point(x + inward * 2.6, low - 0.1, z), width: 0.22, height: 0.26, hint: frame.forward) }
            }
        }
        draw(rail, along: along, reach: .distant) { mesh in
            for z: Float in [-0.72, 0.72] { mesh.timber(frame.point(-reach, high + 0.42, z), frame.point(reach, high + 0.42, z), width: 0.08, height: 0.14) }
        }
        draw(dark, along: along, reach: .distant) { mesh in
            for x: Float in [-6.8, -3.9, -1.0] {
                let cart = frame.moved(x, high + 0.95, 0)
                let foot: [SIMD2<Float>] = [[-1.0, -0.55], [1.0, -0.55], [1.0, 0.55], [-1.0, 0.55]], lip: [SIMD2<Float>] = [[-1.28, -0.92], [1.28, -0.92], [1.28, 0.92], [-1.28, 0.92]]
                for index in 0..<4 {
                    let n = (index + 1) % 4
                    let a = cart.point(foot[index].x, 0, foot[index].y), b = cart.point(foot[n].x, 0, foot[n].y), c = cart.point(lip[n].x, 1.15, lip[n].y), d = cart.point(lip[index].x, 1.15, lip[index].y)
                    mesh.quad(b, a, d, c, tile: RaceTile(low: .zero, high: [2, 1.2]))
                    mesh.quad(a, b, c, d, tile: RaceTile(low: .zero, high: [2, 1.2]))
                }
                mesh.box(cart.moved(0, -0.12, 0), size: [2.1, 0.16, 1.1], base: true)
                for wx: Float in [-0.62, 0.62] { for wz: Float in [-0.72, 0.72] { mesh.tube(cart.point(wx, -0.26, wz - 0.05), cart.point(wx, -0.26, wz + 0.05), radius: 0.24, sides: 10, capped: true) } }
            }
        }
        draw(rail, along: along, reach: .close) { mesh in
            for z in [-half, half] {
                let out: Float = z < 0 ? -0.19 : 0.19
                for bay in -8...8 {
                    for y in [low, high] { mesh.box(frame.moved(Float(bay) * 2.5, y, z + out), size: [0.34, 0.30, 0.03], base: true) }
                }
            }
            for x: Float in [-10.9, 10.9] {
                for z in [-half, half] { mesh.box(frame.moved(x, low - 0.32, z * 1.02), size: [0.46, 0.30, 0.46], base: true) }
                for z in [-half - 1.42, half + 1.42] { mesh.box(frame.moved(x, 0.12, z), size: [0.52, 0.5, 0.52], bevel: 0.03) }
            }
            mesh.tube(frame.point(4.6, low - 0.2, -half), frame.point(4.6, low - 0.75, -half), radius: 0.02, sides: 4)
            mesh.lathe(frame.moved(4.6, low - 1.28, -half), profile: [[0.13, 0], [0.15, 0.05], [0.11, 0.09]], sides: 8)
            mesh.lathe(frame.moved(4.6, low - 0.94, -half), profile: [[0.15, 0], [0.17, 0.04], [0.05, 0.16], [0.01, 0.2]], sides: 8)
        }
        draw(finish("kit.desert.lantern") { RaceSurfaces.light(UIColor(red: 1, green: 0.66, blue: 0.28, alpha: 1), intensity: 2.6) }, along: along, reach: .close) { mesh in
            mesh.lathe(frame.moved(4.6, low - 1.2, -half), profile: [[0.07, 0], [0.10, 0.06], [0.10, 0.20], [0.06, 0.27]], sides: 8)
        }
        draw(desertPrint(), along: along, reach: .distant) { mesh in
            for turn in [Float.pi, 0] { mesh.board(frame.moved(0, (low + high) / 2 + 0.02, turn == 0 ? half + 0.24 : -half - 0.24).turned(turn), width: 5.6, height: 1.4, depth: 0.05, tile: DesertPrint.railway.tile) }
        }
        let load = finish("desert.ore") { self.rockSurface(UIColor(red: 0.72, green: 0.45, blue: 0.34, alpha: 1)) }
        draw(load, along: along, reach: .distant) { mesh in
            for x: Float in [-6.8, -3.9, -1.0] { mesh.lathe(frame.moved(x, high + 1.85, 0), profile: [[1.05, 0.1], [0.7, 0.45], [0.25, 0.62], [0.01, 0.64]], sides: 9) }
            var dice = RaceDice(17)
            for (lateral, z) in [(13.6, Float(-1.6)), (-13.2, 0.8)] {
                let foot = SIMD2(Double(frame.point(Float(lateral), 0, z).x), Double(frame.point(Float(lateral), 0, z).z))
                let pile = RaceFrame(origin: onGround(foot, ground, height: -0.1), yaw: 0.4)
                mesh.lathe(pile, profile: [[1.9, 0], [1.35, 0.34], [0.7, 0.78], [0.2, 1.0], [0.01, 1.02]], sides: 9)
                for _ in 0..<16 {
                    let turn = dice.float(0, 6.28), gap = dice.float(1.2, 3.1), size = dice.float(0.10, 0.30)
                    let spot = foot + SIMD2(Double(cos(turn) * gap), Double(sin(turn) * gap))
                    guard lane.locate(spot).distance > 10.6 else { continue }
                    mesh.lathe(RaceFrame(origin: onGround(spot, ground, height: -size * 0.3), yaw: turn).tipped(dice.float(-0.5, 0.5)), profile: [[size, 0], [size * 1.1, size * 0.6], [size * 0.6, size * 1.2], [0.01, size * 1.3]], sides: 5, smooth: false)
                }
                shade.contact(foot, radius: 2.6, strength: 0.5)
            }
        }
        let yaw = Float(atan2(centre.forward.x, centre.forward.y))
        shade.prism(centre.position, size: SIMD2(40, 3.9), yaw: yaw, height: 9.9, base: 9.3, strength: 0.7)
        for z in [-1.75, 1.75] { shade.prism(centre.position + centre.forward * z, size: SIMD2(40, 0.3), yaw: yaw, height: 7.7, base: 7.3, strength: 0.6) }
        for x in [-10.9, 10.9] { shade.prism(centre.plan(x), size: SIMD2(0.4, 5.0), yaw: yaw, height: 7.4, strength: 0.55) }
        landmarks.insert("desert.trestle")
        featureCount += 1
    }

    private func pad(at along: Double, lateral: Double) -> RaceFrame {
        let frame = lane.frame(at: along), spot = frame.plan(lateral)
        return RaceFrame(origin: onGround(spot, ground, height: 0), yaw: facing(from: spot, toward: frame.position))
    }

    private func plan(_ frame: RaceFrame, _ x: Float, _ z: Float) -> SIMD2<Double> {
        let p = frame.point(x, 0, z)
        return SIMD2(Double(p.x), Double(p.z))
    }

    func fuelStop(at along: Double, lateral: Double) {
        let base = pad(at: along, lateral: lateral), spot = plan(base, 0, 0), yaw = Float(atan2(base.forward.x, base.forward.z))
        let wall = stuccoFinish("desert.stucco.cream", tint: [0.72, 0.60, 0.43]), slab = concreteFinish(), metal = metalFinish(), print = desertPrint(), dark = darkFinish()
        let red = finish("kit.desert.red") { RaceSurfaces.solid(UIColor(red: 0.70, green: 0.14, blue: 0.08, alpha: 1), roughness: 0.5) }
        let white = finish("kit.desert.white") { RaceSurfaces.solid(UIColor(red: 0.90, green: 0.85, blue: 0.75, alpha: 1), roughness: 0.6) }
        draw(slab, at: spot, reach: .distant) { mesh in
            mesh.box(base.moved(0, 0.03, 1.5), size: [24, 0.34, 17], bevel: 0.04)
            mesh.box(base.moved(-1.5, 0.28, 5.2), size: [6.6, 0.24, 1.3], bevel: 0.06)
        }
        draw(wall, at: spot, reach: .distant) { mesh in
            mesh.box(base.moved(2.5, 2.05, -3.4), size: [11, 3.9, 6])
            mesh.box(base.moved(2.5, 4.35, -0.55), size: [11.3, 1.15, 0.4], bevel: 0.05, base: true)
            mesh.box(base.moved(-6.4, 1.85, -3.7), size: [6.8, 3.5, 5.4])
        }
        draw(red, at: spot, reach: .distant) { mesh in
            mesh.box(base.moved(2.5, 0.75, -0.385), size: [11.02, 0.9, 0.05])
            mesh.box(base.moved(2.5, 5.0, -0.55), size: [11.5, 0.16, 0.5], bevel: 0.03, base: true)
            mesh.box(base.moved(-1.5, 5.12, 5.2), size: [13.4, 0.18, 6.6], bevel: 0.05, base: true)
            mesh.box(base.moved(-6.4, 3.68, -3.7), size: [7.1, 0.2, 5.7], base: true)
        }
        draw(white, at: spot, reach: .distant) { mesh in
            mesh.box(base.moved(-1.5, 4.82, 5.2), size: [13.2, 0.46, 6.4], bevel: 0.05, base: true)
            for x: Float in [-6.4, 3.4] { mesh.tube(base.point(x, 0.3, 5.2), base.point(x, 4.7, 5.2), radius: 0.16, sides: 10) }
        }
        draw(print, at: spot, reach: .distant) { mesh in
            mesh.panel(base.moved(2.5, 4.35, -0.335), width: 8.6, height: 1.0, tile: DesertPrint.fuel.tile)
            mesh.panel(base.moved(0.0, 2.25, -0.385), width: 4.1, height: 1.9, tile: DesertPrint.shop.tile)
            mesh.panel(base.moved(6.2, 2.25, -0.385), width: 2.9, height: 1.9, tile: DesertPrint.shop.tile)
            mesh.panel(base.moved(3.4, 1.45, -0.36), width: 1.25, height: 2.6, tile: DesertPrint.door.tile)
            mesh.panel(base.moved(-1.5, 4.83, 8.42), width: 3.6, height: 0.42, tile: DesertPrint.cola.tile)
            mesh.panel(base.moved(-8.22, 4.83, 5.2).turned(-.pi / 2), width: 3.0, height: 0.42, tile: DesertPrint.yunxin.tile)
            mesh.panel(base.moved(5.22, 4.83, 5.2).turned(.pi / 2), width: 3.0, height: 0.42, tile: DesertPrint.yunxin.tile)
            for x: Float in [-3.2, 0.2] {
                for (z, turn) in [(Float(5.49), Float(0)), (4.91, .pi)] { mesh.panel(base.moved(x, 1.35, z).turned(turn), width: 0.72, height: 1.55, tile: DesertPrint.pump.tile) }
            }
        }
        draw(red, at: spot, reach: .standard) { mesh in
            for x: Float in [-3.2, 0.2] {
                mesh.box(base.moved(x, 1.25, 5.2), size: [0.78, 1.9, 0.56], bevel: 0.06)
                mesh.tube(base.point(x, 2.3, 5.12), base.point(x, 2.3, 5.28), radius: 0.24, sides: 14, capped: true)
            }
            for (x, z) in [(Float(7.2), Float(0.5)), (7.9, 0.2), (8.4, 0.9)] { mesh.lathe(base.moved(x, 0.2, z), profile: [[0.29, 0], [0.30, 0.3], [0.285, 0.32], [0.30, 0.6], [0.29, 0.88], [0.01, 0.86]], sides: 12) }
        }
        draw(rustFinish(), at: spot, reach: .distant) { mesh in
            mesh.box(base.moved(-6.4, 1.6, -0.97), size: [4.6, 2.9, 0.08])
            mesh.box(base.moved(5.2, 5.2, -4.2), size: [1.5, 0.9, 1.2])
        }
        draw(dark, at: spot, reach: .standard) { mesh in
            for x: Float in [-3.2, 0.2] {
                mesh.tube(base.point(x + 0.42, 1.7, 5.2), base.point(x + 0.62, 0.7, 5.3), radius: 0.025, sides: 5)
                mesh.tube(base.point(x + 0.62, 0.7, 5.3), base.point(x + 0.44, 1.3, 5.42), radius: 0.025, sides: 5)
            }
            for (x, z, count) in [(Float(-10.6), Float(0.3), 5), (-9.85, 0.55, 3), (-10.45, 1.1, 2)] {
                for row in 0..<count { mesh.lathe(base.moved(x + sin(Float(row) * 2.1) * 0.04, 0.2 + Float(row) * 0.22, z), profile: [[0.26, 0], [0.33, 0.05], [0.33, 0.17], [0.26, 0.22], [0.17, 0.20]], sides: 12) }
            }
        }
        draw(red, at: spot, reach: .distant) { mesh in
            mesh.box(base.moved(-2.72, 1.18, 0.05), size: [0.96, 1.96, 0.78], bevel: 0.05)
            mesh.box(base.moved(9.7, 0.62, -1.2), size: [1.5, 0.86, 0.9], bevel: 0.04)
        }
        draw(print, at: spot, reach: .distant) { mesh in
            mesh.panel(base.moved(-2.72, 1.92, 0.45), width: 0.84, height: 0.30, tile: DesertPrint.cola.tile)
            mesh.panel(base.moved(-2.72, 1.12, 0.45), width: 0.80, height: 1.12, tile: DesertPrint.pump.tile)
            mesh.panel(base.moved(9.7, 0.66, -0.74), width: 1.36, height: 0.34, tile: DesertPrint.cola.tile)
            mesh.panel(base.moved(-9.83, 1.95, -3.7).turned(-.pi / 2), width: 5.0, height: 2.5, tile: DesertPrint.mural.tile)
            mesh.panel(base.moved(-6.4, 3.30, -0.96), width: 4.4, height: 0.52, tile: DesertPrint.garage.tile)
        }
        parkedCar("parkedPickup", at: base.moved(-1.6, 0.2, 7.55).turned(.pi / 2), paint: 0)
        parkedCar("parkedSedan", at: base.moved(-9.6, 0.2, 5.6).turned(0.35), paint: 1)
        let post = base.moved(10.6, 0, 9.2)
        draw(metal, at: spot, reach: .distant) { mesh in
            mesh.tube(post.point(0, -0.4, 0), post.point(0, 7.2, 0), radius: 0.13, sides: 8)
            mesh.tube(base.point(4.5, 5.4, -3), base.point(4.5, 7.8, -3), radius: 0.03, sides: 4)
        }
        draw(print, at: spot, reach: .distant) { $0.board(post.moved(0, 8.4, 0).turned(-0.5), width: 2.7, height: 2.7, depth: 0.24, tile: DesertPrint.disc.tile) }
        draw(white, at: spot, reach: .distant) { $0.box(post.moved(0, 8.4, 0).turned(-0.5), size: [2.8, 2.8, 0.22], bevel: 0.05, base: true) }
        shade.prism(plan(base, 2.5, -3.4), size: SIMD2(11, 6), yaw: yaw, height: 4.9)
        shade.prism(plan(base, -6.4, -3.7), size: SIMD2(6.8, 5.4), yaw: yaw, height: 3.7)
        shade.prism(plan(base, -1.5, 5.2), size: SIMD2(13.4, 6.6), yaw: yaw, height: 5.2, base: 4.6)
        for x: Float in [-3.2, 0.2] { shade.contact(plan(base, x, 5.2), radius: 1.0, strength: 0.6) }
        shade.cast(.sign, at: plan(base, 10.6, 9.2), width: 2.6, height: 9.8, strength: 0.7)
        landmarks.insert("desert.fuel")
        featureCount += 1
    }

    func motel(at along: Double, lateral: Double) {
        let base = pad(at: along, lateral: lateral), spot = plan(base, 0, 0), yaw = Float(atan2(base.forward.x, base.forward.z))
        let wall = stuccoFinish("desert.stucco.rose", tint: [0.70, 0.40, 0.27]), slab = concreteFinish(), print = desertPrint(), wood = woodFinish()
        let trim = finish("kit.desert.teal") { RaceSurfaces.solid(UIColor(red: 0.08, green: 0.40, blue: 0.41, alpha: 1), roughness: 0.55) }
        let rooms = 7, room: Float = 4.6, long = Float(rooms) * room
        draw(slab, at: spot, reach: .distant) { $0.box(base.moved(0, 0.05, 0.4), size: [long + 2, 0.34, 9.6], bevel: 0.04) }
        draw(wall, at: spot, reach: .distant) { mesh in
            mesh.box(base.moved(0, 1.75, -1.4), size: [long, 3.3, 5.6])
            mesh.box(base.moved(-long / 2 - 3.2, 2.35, -0.6), size: [6.4, 4.5, 7.2])
        }
        draw(trim, at: spot, reach: .distant) { mesh in
            mesh.box(base.moved(0, 3.5, 0.2), size: [long + 0.8, 0.28, 9.4], bevel: 0.03, base: true)
            mesh.box(base.moved(-long / 2 - 3.2, 4.72, -0.6), size: [6.9, 0.3, 7.7], bevel: 0.03, base: true)
            mesh.box(base.moved(0, 0.5, 1.42), size: [long, 0.55, 0.05])
        }
        draw(print, at: spot, reach: .distant) { mesh in
            for index in 0..<rooms {
                let x = -long / 2 + (Float(index) + 0.5) * room
                mesh.panel(base.moved(x - 1.3, 1.35, 1.425), width: 1.05, height: 2.2, tile: DesertPrint.door.tile)
                mesh.panel(base.moved(x + 0.75, 1.75, 1.425), width: 2.1, height: 1.35, tile: DesertPrint.curtain.tile)
            }
            mesh.panel(base.moved(-long / 2 - 3.2, 2.1, 3.02), width: 4.6, height: 2.4, tile: DesertPrint.shop.tile)
            mesh.panel(base.moved(-long / 2 - 3.2, 4.0, 3.02), width: 3.6, height: 0.8, tile: DesertPrint.vacancy.tile)
        }
        draw(wood, at: spot, reach: .distant) { mesh in
            for index in 0...rooms {
                let x = -long / 2 + Float(index) * room
                mesh.timber(base.point(x, 0.15, 4.5), base.point(x, 3.4, 4.5), width: 0.18, height: 0.18)
                mesh.timber(base.point(x, 2.7, 4.5), base.point(x + (index == rooms ? -0.7 : 0.7), 3.35, 4.5), width: 0.10, height: 0.12)
            }
        }
        draw(metalFinish(), at: spot, reach: .close) { mesh in
            for index in 0..<rooms { mesh.box(base.moved(-long / 2 + (Float(index) + 0.5) * room + 0.75, 0.72, 1.6), size: [0.9, 0.46, 0.4], bevel: 0.03, base: true) }
        }
        for (x, kind, paint) in [(Float(-11.4), "parkedWagon", 2), (-2.2, "parkedSUV", 3), (6.8, "parkedSedan", 4)] {
            let place = plan(base, x, 8.3)
            parkedCar(kind, at: RaceFrame(origin: onGround(place, ground, height: 0.02), yaw: yaw + .pi + x * 0.006), paint: paint)
        }
        for step in 0..<12 { shade.soil(plan(base, Float(step) * 3 - 16.5, 7.6), radius: 4.2, strength: 0.85, verge: true) }
        shade.prism(plan(base, 0, 0.2), size: SIMD2(Double(long) + 0.8, 9.4), yaw: yaw, height: 3.6, base: 0.4)
        shade.prism(plan(base, -long / 2 - 3.2, -0.6), size: SIMD2(6.9, 7.7), yaw: yaw, height: 4.9)
        landmarks.insert("desert.motel")
        featureCount += 1
    }

    private static let carPaint: TextureResource? = RaceTextures.draw("desert.paint", width: 64, height: 64) { cg, _ in
        let paints: [(CGFloat, CGFloat, CGFloat)] = [(0.30, 0.52, 0.52), (0.80, 0.72, 0.56), (0.56, 0.20, 0.14), (0.36, 0.40, 0.33), (0.62, 0.64, 0.64), (0.74, 0.50, 0.20), (0.24, 0.30, 0.42), (0.70, 0.68, 0.62)]
        for (row, paint) in paints.enumerated() {
            let body = UIColor(red: paint.0, green: paint.1, blue: paint.2, alpha: 1)
            let codes = [body, UIColor(white: 0.10, alpha: 1), UIColor(red: 0.07, green: 0.09, blue: 0.11, alpha: 1), UIColor(white: 0.55, alpha: 1), UIColor(white: 0.09, alpha: 1),
                         UIColor(white: 0.80, alpha: 1), UIColor(red: 0.42, green: 0.05, blue: 0.04, alpha: 1), body]
            for (column, color) in codes.enumerated() {
                color.setFill()
                cg.fill(CGRect(x: column * 8, y: row * 8, width: 8, height: 8))
            }
        }
    }

    func parkedCar(_ name: String, at frame: RaceFrame, paint: Int) {
        guard let cars = prop("city_cars"), let source = cars.findEntity(named: name) else { return }
        let coat = finish("desert.cars") {
            var material = RaceSurfaces.solid(.white, roughness: 0.42)
            if let paint = Self.carPaint { material.baseColor = .init(tint: .white, texture: .init(paint)) }
            return material
        }
        let spot = plan(frame, 0, 0), matrix = frame.matrix * source.transformMatrix(relativeTo: cars)
        draw(coat, at: spot, reach: .standard) { mesh in
            for part in RaceKitMesh.parts(of: source) {
                let first = mesh.uvs.count
                mesh.append(part.mesh, matrix)
                for index in first..<mesh.uvs.count { mesh.uvs[index] = [mesh.uvs[index].x, 1 - (Float(paint) + 0.5) / 8] }
            }
        }
        shade.prism(spot, size: SIMD2(1.9, 4.5), yaw: atan2(frame.forward.x, frame.forward.z), height: 1.35, strength: 0.85)
        shade.contact(spot, radius: 2.6, strength: 0.6)
        featureCount += 1
    }

    func oldHighway(_ route: [(along: Double, lateral: Double)], width: Double) {
        let points = route.map { lane.frame(at: $0.along).plan($0.lateral) }
        for (a, b) in zip(points, points.dropFirst()) {
            let steps = max(1, Int(simd_distance(a, b) / 1.1))
            for step in 0..<steps {
                let spot = a + (b - a) * (Double(step) / Double(steps))
                if lane.locate(spot).distance > 9.4 + width * 0.62 { shade.glow(spot, radius: width * 0.62, strength: 0.42) }
            }
        }
    }

    func motelSign(at along: Double, side: Double, offset: Double) {
        let frame = lane.frame(at: along), spot = frame.plan(side * offset)
        guard lane.locate(spot).distance > 11 else { return }
        let base = RaceFrame(origin: onGround(spot, ground, height: 0), yaw: facing(from: spot, toward: lane.frame(at: along - 60).position) + 0.12 * Float(side))
        let steel = finish("kit.desert.teal") { RaceSurfaces.solid(UIColor(red: 0.08, green: 0.40, blue: 0.41, alpha: 1), roughness: 0.55) }, print = desertPrint()
        draw(steel, at: spot, reach: .distant) { mesh in
            mesh.box(base.moved(-2.2, 5.0, 0), size: [0.42, 10.6, 0.42], bevel: 0.03)
            mesh.box(base.moved(1.2, 3.2, 0), size: [0.26, 7.0, 0.26], bevel: 0.03)
            mesh.box(base.moved(0.5, 8.0, 0), size: [6.6, 1.72, 0.46], bevel: 0.05, base: true)
            mesh.box(base.moved(-0.2, 9.75, 0), size: [4.0, 1.5, 0.40], bevel: 0.05, base: true)
            mesh.box(base.moved(0.9, 6.4, 0), size: [4.4, 1.02, 0.34], bevel: 0.05, base: true)
            mesh.box(base.moved(1.0, 5.35, 0), size: [2.7, 0.72, 0.30], bevel: 0.05, base: true)
        }
        draw(print, at: spot, reach: .distant) { mesh in
            for turn: Float in [0, .pi] {
                let s: Float = turn == 0 ? 1 : -1, face = base.turned(turn)
                mesh.panel(face.moved(0.5 * s, 8.0, 0.24), width: 6.4, height: 1.6, tile: DesertPrint.motel.tile)
                mesh.panel(face.moved(-0.2 * s, 9.75, 0.21), width: 3.8, height: 1.36, tile: DesertPrint.yunxin.tile)
                mesh.panel(face.moved(0.9 * s, 6.4, 0.18), width: 4.2, height: 0.94, tile: turn == 0 ? DesertPrint.arrow.tile : DesertPrint.arrow.tile.mirrored)
                mesh.panel(face.moved(1.0 * s, 5.35, 0.16), width: 2.56, height: 0.64, tile: DesertPrint.vacancy.tile)
            }
        }
        shade.cast(.sign, at: spot, width: 5.6, height: 10.5, strength: 0.8)
        shade.contact(spot, radius: 1.6, strength: 0.5)
        featureCount += 1
    }

    func windPump(at along: Double, lateral: Double) {
        let base = pad(at: along, lateral: lateral), spot = plan(base, 0, 0), rust = rustFinish(), metal = metalFinish(), wood = woodFinish()
        let hub: Float = 11.4
        draw(metal, at: spot, reach: .distant) { mesh in
            let feet: [SIMD2<Float>] = [[-1.5, -1.5], [1.5, -1.5], [1.5, 1.5], [-1.5, 1.5]]
            func leg(_ index: Int, _ t: Float) -> SIMD3<Float> { base.point(feet[index % 4].x * (1 - t * 0.88), -0.3 + (hub - 0.4) * t, feet[index % 4].y * (1 - t * 0.88)) }
            for index in 0..<4 {
                mesh.tube(leg(index, 0), leg(index, 1), radius: 0.05, sides: 5)
                for bay in 0..<5 {
                    let a = Float(bay) / 5, b = Float(bay + 1) / 5
                    mesh.tube(leg(index, a), leg(index + 1, b), radius: 0.018, sides: 3)
                    mesh.tube(leg(index + 1, a), leg(index, b), radius: 0.018, sides: 3)
                    mesh.tube(leg(index, b), leg(index + 1, b), radius: 0.024, sides: 4)
                }
            }
            let wheel = base.moved(0, hub, 0).turned(-0.9).moved(0, 0, 0.55)
            for (ring, steps) in [(Float(0.7), 16), (1.72, 24)] {
                for index in 0..<steps {
                    let a = Float(index) / Float(steps) * 2 * .pi, b = Float(index + 1) / Float(steps) * 2 * .pi
                    mesh.tube(wheel.point(cos(a) * ring, sin(a) * ring, 0), wheel.point(cos(b) * ring, sin(b) * ring, 0), radius: 0.02, sides: 3)
                }
            }
            mesh.tube(wheel.point(0, 0, -0.9), wheel.point(0, 0, 0.16), radius: 0.11, sides: 8, capped: true)
        }
        draw(rust, at: spot, reach: .distant) { mesh in
            let wheel = base.moved(0, hub, 0).turned(-0.9).moved(0, 0, 0.55)
            for index in 0..<18 {
                let a = Float(index) / 18 * 2 * .pi, w: Float = 0.13
                let radial = wheel.right * cos(a) + wheel.up * sin(a), across = wheel.right * -sin(a) + wheel.up * cos(a), tilt = wheel.forward * 0.13
                let p = wheel.origin + radial * 0.62, q = wheel.origin + radial * 1.86
                mesh.quad(p - across * w * 0.6 - tilt, p + across * w * 0.6 + tilt, q + across * w * 1.5 + tilt, q - across * w * 1.5 - tilt)
                mesh.quad(p + across * w * 0.6 + tilt, p - across * w * 0.6 - tilt, q - across * w * 1.5 - tilt, q + across * w * 1.5 + tilt)
            }
            let vane = wheel.moved(0, 0, -2.4).turned(.pi / 2)
            mesh.box(vane, size: [1.7, 0.95, 0.03], base: true)
            mesh.box(wheel.moved(0, 0, -1.2), size: [0.05, 0.05, 1.6], base: true)
            mesh.lathe(base.moved(4.2, -0.1, 1.2), profile: [[1.75, 0], [1.75, 1.5], [1.66, 1.5], [1.66, 1.1], [0.01, 1.1]], sides: 20)
        }
        draw(wood, at: spot, reach: .standard) { mesh in
            for x: Float in [-1.3, 1.3] { mesh.timber(base.point(x + 9, -0.1, 0), base.point(x + 9, 0.75, 0), width: 0.12, height: 0.7) }
            mesh.box(base.moved(9, 0.55, 0), size: [2.9, 0.42, 0.72])
        }
        shade.cast(.truss, at: spot, width: 2.0, height: 10, strength: 0.4)
        shade.cast(.shrub, at: spot + SIMD2(Double(shade.away.x), Double(shade.away.y)) * Double(9.6 * shade.drop), width: 3.8, height: 3.6, strength: 0.5)
        shade.prism(plan(base, 4.2, 1.2), size: SIMD2(3.1, 3.1), yaw: 0.4, height: 1.5)
        shade.contact(plan(base, 4.2, 1.2), radius: 2.5, strength: 0.5)
        landmarks.insert("desert.windpump")
        featureCount += 1
    }
}
