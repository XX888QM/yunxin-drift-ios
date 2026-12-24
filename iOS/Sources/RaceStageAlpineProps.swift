import RealityKit
import UIKit
import simd

enum AlpineSign {
    case rockfall, bends, snow, pass, phone, clock, trail, height

    var tile: RaceTile {
        func area(_ x: Float, _ y: Float, _ w: Float, _ h: Float) -> RaceTile { RaceTile(low: [(x + 1) / 1_024, 1 - (y + h - 1) / 512], high: [(x + w - 1) / 1_024, 1 - (y + 1) / 512]) }
        switch self {
        case .rockfall: return area(0, 0, 192, 192)
        case .bends: return area(192, 0, 192, 192)
        case .snow: return area(384, 0, 192, 192)
        case .phone: return area(576, 0, 192, 192)
        case .clock: return area(768, 0, 192, 192)
        case .pass: return area(0, 192, 512, 256)
        case .trail: return area(512, 192, 384, 96)
        case .height: return area(512, 288, 192, 192)
        }
    }
}

extension RaceStage {
    static let alpineSigns: TextureResource? = RaceTextures.draw("alpine.signs", width: 1_024, height: 512) { cg, bounds in
        UIColor(white: 0.5, alpha: 1).setFill()
        cg.fill(bounds)
        let ink = UIColor(white: 0.05, alpha: 1), red = UIColor(red: 0.78, green: 0.05, blue: 0.05, alpha: 1), white = UIColor(white: 0.96, alpha: 1), yellow = UIColor(red: 1.0, green: 0.78, blue: 0.05, alpha: 1)
        func plate(_ x: CGFloat, _ body: (CGRect) -> Void) {
            let rect = CGRect(x: x, y: 0, width: 192, height: 192)
            yellow.setFill()
            cg.fill(rect)
            ink.setStroke()
            let edge = UIBezierPath(roundedRect: rect.insetBy(dx: 9, dy: 9), cornerRadius: 14)
            edge.lineWidth = 7
            edge.stroke()
            body(rect)
        }
        func fill(_ points: [(CGFloat, CGFloat)], _ x: CGFloat, _ color: UIColor) {
            color.setFill()
            cg.move(to: CGPoint(x: x + points[0].0, y: points[0].1))
            for point in points.dropFirst() { cg.addLine(to: CGPoint(x: x + point.0, y: point.1)) }
            cg.closePath()
            cg.fillPath()
        }
        plate(0) { _ in
            fill([(28, 164), (28, 40), (70, 34), (96, 82), (120, 110), (146, 164)], 0, ink)
            for (x, y, r) in [(118.0, 58.0, 13.0), (142, 88, 10), (152, 124, 14), (104, 34, 8)] { cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
        }
        plate(192) { _ in
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(17)
            cg.setLineCap(.round)
            cg.move(to: CGPoint(x: 262, y: 160))
            cg.addCurve(to: CGPoint(x: 300, y: 84), control1: CGPoint(x: 262, y: 110), control2: CGPoint(x: 322, y: 130))
            cg.addCurve(to: CGPoint(x: 312, y: 46), control1: CGPoint(x: 284, y: 60), control2: CGPoint(x: 296, y: 52))
            cg.strokePath()
            fill([(136, 20), (150, 62), (96, 52)], 192, ink)
        }
        plate(384) { rect in
            cg.setStrokeColor(ink.cgColor)
            cg.setLineWidth(8)
            for arm in 0..<6 {
                let a = CGFloat(arm) * .pi / 3, c = CGPoint(x: rect.midX, y: rect.midY)
                cg.move(to: c)
                cg.addLine(to: CGPoint(x: c.x + cos(a) * 62, y: c.y + sin(a) * 62))
                for flip: CGFloat in [-0.5, 0.5] {
                    let knot = CGPoint(x: c.x + cos(a) * 38, y: c.y + sin(a) * 38)
                    cg.move(to: knot)
                    cg.addLine(to: CGPoint(x: knot.x + cos(a + flip) * 22, y: knot.y + sin(a + flip) * 22))
                }
            }
            cg.strokePath()
        }
        UIColor(red: 0.02, green: 0.36, blue: 0.16, alpha: 1).setFill()
        cg.fill(CGRect(x: 576, y: 0, width: 192, height: 192))
        RaceTextures.write("SOS", in: CGRect(x: 588, y: 20, width: 168, height: 150), size: 92, color: white, slant: 0, on: cg)
        white.setFill()
        cg.fill(CGRect(x: 768, y: 0, width: 192, height: 192))
        ink.setStroke()
        let dial = UIBezierPath(ovalIn: CGRect(x: 780, y: 12, width: 168, height: 168))
        dial.lineWidth = 8
        dial.stroke()
        cg.setStrokeColor(ink.cgColor)
        for hour in 0..<12 {
            let a = CGFloat(hour) * .pi / 6
            cg.setLineWidth(hour % 3 == 0 ? 10 : 5)
            cg.move(to: CGPoint(x: 864 + cos(a) * 60, y: 96 + sin(a) * 60))
            cg.addLine(to: CGPoint(x: 864 + cos(a) * 74, y: 96 + sin(a) * 74))
            cg.strokePath()
        }
        cg.setLineWidth(11)
        cg.move(to: CGPoint(x: 864, y: 96))
        cg.addLine(to: CGPoint(x: 834, y: 70))
        cg.move(to: CGPoint(x: 864, y: 96))
        cg.addLine(to: CGPoint(x: 886, y: 40))
        cg.strokePath()
        UIColor(red: 0.20, green: 0.11, blue: 0.05, alpha: 1).setFill()
        cg.fill(CGRect(x: 0, y: 192, width: 512, height: 256))
        UIColor(red: 0.93, green: 0.90, blue: 0.80, alpha: 1).setStroke()
        let edge = UIBezierPath(roundedRect: CGRect(x: 12, y: 204, width: 488, height: 232), cornerRadius: 16)
        edge.lineWidth = 7
        edge.stroke()
        let cream = UIColor(red: 0.95, green: 0.92, blue: 0.83, alpha: 1)
        RaceTextures.write("YUNXIN", in: CGRect(x: 190, y: 214, width: 296, height: 104), size: 78, color: cream, on: cg)
        RaceTextures.write("2 180 m", in: CGRect(x: 190, y: 318, width: 296, height: 100), size: 74, color: cream, weight: .bold, slant: 0, on: cg)
        fill([(36, 404), (92, 262), (120, 318), (136, 292), (186, 404)], 0, cream)
        yellow.setFill()
        cg.fill(CGRect(x: 512, y: 192, width: 384, height: 96))
        ink.setFill()
        fill([(830, 192), (896, 192), (896, 288), (830, 288), (886, 240)], 0, UIColor(white: 0.5, alpha: 1))
        RaceTextures.write("YUNXIN 2 180", in: CGRect(x: 524, y: 200, width: 290, height: 80), size: 44, color: ink, weight: .bold, slant: 0, on: cg)
        white.setFill()
        cg.fill(CGRect(x: 512, y: 288, width: 192, height: 192))
        red.setStroke()
        let limit = UIBezierPath(ovalIn: CGRect(x: 530, y: 306, width: 156, height: 156))
        limit.lineWidth = 22
        limit.stroke()
        RaceTextures.write("4.5 m", in: CGRect(x: 552, y: 340, width: 112, height: 88), size: 40, color: ink, weight: .bold, slant: 0, on: cg)
    }

    func alpineRoadSign(_ design: AlpineSign, at along: Double, side: Double, offset: Double = 10.4, width: Float = 0.95, height: Float = 0.95, lift: Float = 1.95) {
        let frame = lane.frame(at: along), spot = frame.plan(side * offset)
        guard lane.locate(spot).distance > 9.9 else { return }
        let look = lane.frame(at: along - 30).position, base = RaceFrame(origin: onGround(spot, ground, height: 0), yaw: facing(from: spot, toward: look))
        let floor = Float(frame.height) - base.origin.y + lift
        alpinePaint(.steel, at: spot, reach: .distant) { mesh in
            for x in width > 1.4 ? [-width * 0.32, width * 0.32] : [Float(0)] { mesh.tube(base.point(x, -0.4, -0.05), base.point(x, floor + height * 0.4, -0.05), radius: 0.04, sides: 6) }
            mesh.box(base.moved(0, floor, -0.015), size: [width + 0.05, height + 0.05, 0.03])
        }
        alpineMass(finish("alpine.sign") { RaceSurfaces.printed(Self.alpineSigns, glow: 0.05) }, at: spot) { $0.panel(base.moved(0, floor, 0.012), width: width, height: height, tile: design.tile) }
        shade.cast(.sign, at: spot, width: Double(width), height: Double(floor + height / 2))
    }

    func alpineSnowPoles(from: Double, to: Double, every pitch: Double = 24) {
        let count = Int((to - from) / pitch)
        var dice = RaceDice(311)
        for index in 0...count {
            let along = from + Double(index) * pitch
            for side in [-1.0, 1.0] {
                let frame = lane.frame(at: along + (side > 0 ? pitch * 0.5 : 0)), spot = frame.plan(side * 9.95)
                guard lane.locate(spot).distance > 9.7, !(Self.alpineGallery.lowerBound - 3...Self.alpineGallery.upperBound + 3).contains(frame.along) else { continue }
                let base = frame.point(side * 9.95, -0.35), tip = base + [dice.float(-0.06, 0.06), 3.0, dice.float(-0.06, 0.06)]
                alpinePaint(.pale, at: spot, reach: .distant) { $0.tube(base, tip, radius: 0.055, tip: 0.045, sides: 6, capped: true) }
                alpinePaint(.orange, at: spot, reach: .distant) { mesh in
                    for (low, high) in [(Float(0.68), Float(0.76)), (0.84, 0.95)] { mesh.tube(base + (tip - base) * low, base + (tip - base) * high, radius: 0.060, tip: 0.058, sides: 6) }
                }
                shade.cast(.post, at: spot, width: 0.35, height: 2.6, strength: 0.55)
            }
        }
    }

    func alpineTimberFence(from: Double, to: Double, side: Double, offset: Double, seed: Int = 1) {
        let pitch = 2.3, count = Int((to - from) / pitch)
        var dice = RaceDice(seed &* 41)
        func post(_ index: Int) -> (SIMD2<Double>, SIMD3<Float>) {
            let along = from + Double(index) * pitch, spot = lane.frame(at: along).plan(side * (offset + 0.5 * RaceNoise.value(along / 17, 3, seed: seed)))
            return (spot, onGround(spot, ground, height: 0))
        }
        for index in 0..<count {
            let (spot, a) = post(index), (_, b) = post(index + 1)
            guard lane.locate(spot).distance > 10.2, simd_distance(a, b) < 4.5 else { continue }
            alpinePaint(.pale, at: spot, reach: .distant) { mesh in
                mesh.tube(a - [0, 0.3, 0], a + [dice.float(-0.05, 0.05), dice.float(1.02, 1.22), dice.float(-0.05, 0.05)], radius: 0.075, tip: 0.062, sides: 6, capped: true)
                for y: Float in [0.42, 0.88] { mesh.tube(a + [0, y + dice.float(-0.05, 0.05), 0], b + [0, y + dice.float(-0.05, 0.05), 0], radius: 0.050, sides: 4) }
            }
        }
        shadeAlong(from: from, to: to, side: side, offset: offset, height: 0.9, width: 0.14)
    }

    func alpineHayBale(at spot: SIMD2<Double>, yaw: Float, base level: Float? = nil) {
        let straw = finish("alpine.hay") { RaceSurfaces.textured("ground_gravel_diff.jpg", relief: "ground_turf_norm.jpg", tint: UIColor(red: 1.0, green: 0.86, blue: 0.48, alpha: 1), scale: 1.6, roughness: 1) }
        let base = RaceFrame(origin: level.map { flat(spot, height: $0) } ?? onGround(spot, ground, height: 0.62), yaw: yaw)
        alpineMass(straw, at: spot) { mesh in
            var roll = base
            roll.up = base.forward
            roll.forward = -base.up
            mesh.lathe(roll, profile: [[0.02, -0.62], [0.62, -0.62], [0.70, -0.52], [0.70, 0.52], [0.62, 0.62], [0.02, 0.62]], sides: 14)
        }
        guard level == nil else { return }
        shade.cast(.shrub, at: spot, width: 1.5, height: 1.4, strength: 0.85)
        shade.contact(spot, radius: 1.15, strength: 0.6)
    }

    func alpineLogStack(at spot: SIMD2<Double>, yaw: Float, length: Float = 6, rows: Int = 4) {
        let base = RaceFrame(origin: onGround(spot, ground, height: 0), yaw: yaw)
        var dice = RaceDice(Int(spot.x * 7) &+ 5)
        for row in 0..<rows {
            for index in 0..<(rows + 3 - row) {
                let r = dice.float(0.20, 0.27), x = (Float(index) - Float(rows + 2 - row) / 2) * 0.50, y = 0.22 + Float(row) * 0.43, z = dice.float(-0.25, 0.25)
                let a = base.point(x, y, -length / 2 + z), b = base.point(x, y, length / 2 + z)
                alpinePaint(.log, at: spot, reach: .distant) { $0.tube(a, b, radius: r, tip: r * 0.94, sides: 8) }
                alpinePaint(.cut, at: spot, reach: .distant) { mesh in
                    for (end, way) in [(a, -base.forward), (b, base.forward)] {
                        let first = mesh.vertex(end, way, .zero), u = way.x * base.forward.x + way.z * base.forward.z > 0 ? base.right : -base.right
                        for side in 0...8 {
                            let angle = Float(side) / 8 * 2 * .pi
                            mesh.vertex(end + (u * cos(angle) + base.up * sin(angle)) * r, way, [1, 1])
                            if side > 0 { mesh.triangle(first, first + UInt32(side), first + UInt32(side) + 1) }
                        }
                    }
                }
            }
        }
        shade.prism(spot, size: SIMD2(3.2, Double(length)), yaw: yaw, height: 1.8, strength: 0.85)
        featureCount += 1
    }

    func alpineSnowBank(from: Double, to: Double, side: Double, offset: Double = 11.0, deep: Double = 4.4, tall: Double = 1.1, seed: Int) {
        let snow = finish("alpine.snow") { RaceSurfaces.textured("alpine_snow_diff.jpg", relief: "alpine_snow_norm.jpg", tint: RaceSurfaces.ui([0.60, 0.65, 0.74]), scale: 0.1667, roughness: 0.78) }
        let pitch = 1.6, count = Int((to - from) / pitch), rows = 6
        func point(_ index: Int, _ row: Int) -> SIMD3<Float> {
            let along = from + (to - from) * Double(index) / Double(count), t = Double(row) / Double(rows), fade = RaceTerrain.smoothstep(0, 16, min(along - from, to - along))
            let body = max(0.30, RaceNoise.layered(along / 19, 2.5, octaves: 2, seed: seed) * 1.2 + 0.62) * fade
            let lateral = side * (offset + (t - 0.12) * deep * (0.65 + 0.35 * max(0, body)) + 0.35 * RaceNoise.value(along / 4, t * 2, seed: seed + 3) * (row == 0 ? 0.5 : 1))
            let spot = lane.frame(at: along).plan(lateral), dome = sin(t * .pi).squareRoot() * (0.85 + 0.35 * RaceNoise.value(along / 3, t * 3, seed: seed + 5))
            return onGround(spot, ground, height: Float(row == 0 || row == rows ? -0.16 : tall * body * dome - 0.06 - (1 - fade) * 0.34))
        }
        for index in 0..<count {
            let along = from + (to - from) * (Double(index) + 0.5) / Double(count)
            guard max(point(index, 3).y - Float(lane.frame(at: along).height), point(index + 1, 3).y - Float(lane.frame(at: along).height)) > -3 else { continue }
            func normal(_ i: Int, _ r: Int) -> SIMD3<Float> {
                let u = point(min(count, i + 1), r) - point(max(0, i - 1), r), v = point(i, min(rows, r + 1)) - point(i, max(0, r - 1)), n = simd_cross(u, v)
                return simd_normalize(n * (n.y < 0 ? -1 : 1) + [0, 1e-4, 0])
            }
            let near = (0...rows).map { (point(index, $0), normal(index, $0)) }, next = (0...rows).map { (point(index + 1, $0), normal(index + 1, $0)) }
            alpineMass(snow, along: along) { mesh in
                for row in 0..<rows {
                    let a = near[row].0, b = next[row].0, c = next[row + 1].0, d = near[row + 1].0
                    let first = mesh.vertex(a, near[row].1, [a.x, a.z])
                    mesh.vertex(b, next[row].1, [b.x, b.z])
                    mesh.vertex(c, next[row + 1].1, [c.x, c.z])
                    mesh.vertex(d, near[row + 1].1, [d.x, d.z])
                    if side > 0 {
                        mesh.triangle(first, first + 1, first + 2)
                        mesh.triangle(first, first + 2, first + 3)
                    } else {
                        mesh.triangle(first, first + 2, first + 1)
                        mesh.triangle(first, first + 3, first + 2)
                    }
                }
            }
        }
        featureCount += 1
    }
}

extension RaceStage {
    func alpineSnowBridge(at spot: SIMD2<Double>, along way: SIMD2<Double>, length: Double) {
        let bays = Int(length / 3), across = SIMD2(way.y, -way.x)
        let uphill = AlpineLand.height(spot + across * 3) > AlpineLand.height(spot - across * 3) ? 1.0 : -1.0
        for bay in 0..<bays {
            let a = spot + way * (Double(bay) * 3), b = a + way * 2.85
            let foot = onGround(a, ground, height: -0.3), next = onGround(b, ground, height: -0.3), back = flat(across * uphill)
            let lean = SIMD3<Float>(0, 3.2, 0) + back * 0.9
            alpinePaint(.brown, at: spot, reach: .distant) { mesh in
                for base in [foot, next] {
                    mesh.tube(base, base + lean, radius: 0.10, sides: 5)
                    mesh.tube(base + lean * 0.86, base - back * 2.1 - [0, 0.6, 0], radius: 0.08, sides: 5)
                }
                for rung in 0..<7 {
                    let t = 0.18 + Float(rung) * 0.13
                    mesh.tube(foot + lean * t + back * 0.1, next + lean * t + back * 0.1, radius: 0.075, sides: 5)
                }
            }
        }
        featureCount += 1
    }

    func alpineCableway(_ stops: [(SIMD2<Double>, Float)]) {
        let tops = stops.map { onGround($0.0, ground, height: $0.1) }
        for index in stops.indices {
            let spot = stops[index].0, before = stops[max(0, index - 1)].0, after = stops[min(stops.count - 1, index + 1)].0, way = simd_normalize(after - before)
            let base = RaceFrame(origin: onGround(spot, ground, height: 0), yaw: Float(atan2(way.x, way.y))), tall = stops[index].1
            alpinePaint(.steel, at: spot, reach: .always) { mesh in
                mesh.tube(base.point(0, -0.6, 0), base.point(0, tall - 0.4, 0), radius: 0.52, tip: 0.34, sides: 10)
                mesh.box(base.moved(0, tall - 0.15, 0), size: [5.6, 0.42, 0.5], bevel: 0.06, base: true)
                for x: Float in [-2.4, 2.4] { mesh.box(base.moved(x, tall + 0.08, 0), size: [0.34, 0.34, 2.8], bevel: 0.05, base: true) }
            }
            shade.cast(.post, at: spot, width: 2.6, height: Double(tall), strength: 0.7)
        }
        for index in 0..<(tops.count - 1) {
            let one = tops[index], two = tops[index + 1], way = simd_normalize(SIMD3<Float>(two.x - one.x, 0, two.z - one.z)), side = SIMD3<Float>(way.z, 0, -way.x)
            let span = simd_distance(one, two), parts = 14, sag = span * 0.035
            func rope(_ t: Float, _ x: Float) -> SIMD3<Float> { one + (two - one) * t + side * x + [0, 0.28 - sag * 4 * t * (1 - t), 0] }
            for x: Float in [-2.4, 2.4] {
                let line = (0...parts).map { rope(Float($0) / Float(parts), x) }
                alpinePaint(.dark, at: stops[index].0, reach: .always) { mesh in
                    for part in 0..<parts { mesh.tube(line[part], line[part + 1], radius: 0.045, sides: 3) }
                }
                let cabins = Int(span / 62)
                for cabin in 0..<max(1, cabins) {
                    let t = (Float(cabin) + (x < 0 ? 0.32 : 0.74)) / Float(max(1, cabins)), hook = rope(min(0.94, t), x)
                    let frame = RaceFrame(origin: hook - [0, 3.3, 0], yaw: atan2(way.x, way.z)), tone: AlpineTone = (cabin + index).isMultiple(of: 2) ? .red : .white
                    alpinePaint(tone, at: stops[index].0, reach: .always) { mesh in
                        mesh.box(frame.moved(0, 1.10, 0), size: [1.78, 0.20, 2.26], bevel: 0.08, base: true)
                        for a: Float in [-1, 1] { for b: Float in [-1, 1] { mesh.box(frame.moved(a * 0.84, 0.0, b * 1.08), size: [0.11, 2.1, 0.11]) } }
                    }
                    let cab = finish("alpine.cabin") { RaceSurfaces.printed(Self.alpineCabin, glow: 0.10, roughness: 0.18) }
                    alpineMass(cab, along: lane.locate(stops[index].0).along) { mesh in
                        for side in 0..<4 {
                            let face = frame.turned(Float(side) * .pi / 2), long = side.isMultiple(of: 2), half = RaceTile(low: [tone == .red ? 0 : 0.5, 0], high: [tone == .red ? 0.5 : 1, 1])
                            mesh.panel(face.moved(0, 0, long ? 1.10 : 0.86), width: long ? 1.66 : 2.14, height: 2.1, tile: half)
                        }
                    }
                    alpinePaint(.dark, at: stops[index].0, reach: .always) { mesh in
                        mesh.box(frame.moved(0, -1.08, 0), size: [1.60, 0.16, 2.06], base: true)
                        mesh.box(frame.moved(0.95, 0.35, 0), size: [0.06, 0.9, 1.5])
                        mesh.tube(frame.point(0, 1.18, 0), frame.point(0.42, 2.0, 0), radius: 0.06, sides: 5)
                        mesh.tube(frame.point(0.42, 2.0, 0), frame.point(0.42, 2.9, 0), radius: 0.06, sides: 5)
                        mesh.tube(frame.point(0.42, 2.9, 0), hook, radius: 0.06, sides: 5)
                        mesh.box(RaceFrame(origin: hook, yaw: atan2(way.x, way.z)), size: [0.16, 0.2, 0.9], base: true)
                    }
                }
            }
        }
        featureCount += 1
        landmarks.insert("alpine.cableway")
    }

    static let alpineCabin: TextureResource? = RaceTextures.draw("alpine.cabin", width: 512, height: 320) { cg, _ in
        for half in 0..<2 {
            let x = CGFloat(half) * 256, body = half == 0 ? UIColor(red: 0.62, green: 0.09, blue: 0.06, alpha: 1) : UIColor(red: 0.86, green: 0.85, blue: 0.80, alpha: 1)
            body.setFill()
            cg.fill(CGRect(x: x, y: 0, width: 256, height: 320))
            if let ramp = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(red: 0.62, green: 0.76, blue: 0.88, alpha: 1).cgColor, UIColor(red: 0.20, green: 0.28, blue: 0.36, alpha: 1).cgColor] as CFArray, locations: [0, 1]) {
                cg.saveGState()
                cg.clip(to: CGRect(x: x + 18, y: 24, width: 220, height: 168))
                cg.drawLinearGradient(ramp, start: CGPoint(x: 0, y: 24), end: CGPoint(x: 0, y: 192), options: [])
                for (px, tall, tone) in [(62.0, 106.0, 0.16), (118, 122, 0.10), (178, 98, 0.22)] {
                    UIColor(red: tone, green: tone * 0.9, blue: tone * 1.2, alpha: 1).setFill()
                    cg.fillEllipse(in: CGRect(x: x + px - 15, y: 192 - tall, width: 30, height: 36))
                    cg.fill(CGRect(x: x + px - 27, y: 192 - tall + 36, width: 54, height: tall))
                }
                cg.restoreGState()
            }
            body.setFill()
            cg.fill(CGRect(x: x + 123, y: 20, width: 10, height: 176))
            RaceTextures.write(half == 0 ? "14" : "27", in: CGRect(x: x + 70, y: 208, width: 116, height: 90), size: 74, color: half == 0 ? UIColor(white: 0.95, alpha: 1) : UIColor(red: 0.62, green: 0.09, blue: 0.06, alpha: 1), slant: 0, on: cg)
        }
    }

    func alpineShrine(at spot: SIMD2<Double>, yaw: Float) {
        let base = RaceFrame(origin: onGround(spot, ground, height: 0), yaw: yaw)
        alpineMass(alpineMasonryFinish(), at: spot) { mesh in
            mesh.box(base.moved(0, 0.35, 0), size: [1.5, 1.3, 1.3])
            for x: Float in [-0.62, 0.62] { mesh.box(base.moved(x, 1.75, 0), size: [0.26, 1.6, 1.1]) }
            mesh.box(base.moved(0, 1.75, -0.45), size: [1.2, 1.6, 0.2])
        }
        alpineMass(alpineShingleFinish(), at: spot) { mesh in
            for s: Float in [-1, 1] {
                let a = base.point(s * 1.1, 2.4, 0.95), b = base.point(s * 1.1, 2.4, -0.8), c = base.point(0, 3.35, -0.8), d = base.point(0, 3.35, 0.95)
                if s > 0 { mesh.quad(a, b, c, d, tile: RaceTile(low: .zero, high: [1.7, 1.5])) } else { mesh.quad(b, a, d, c, tile: RaceTile(low: .zero, high: [1.7, 1.5])) }
            }
        }
        alpinePaint(.white, at: spot, reach: .distant) { mesh in
            let first = mesh.vertex(base.point(-0.95, 2.45, 0.56), base.forward, .zero)
            mesh.vertex(base.point(0.95, 2.45, 0.56), base.forward, .zero)
            mesh.vertex(base.point(0, 3.25, 0.56), base.forward, .zero)
            mesh.triangle(first, first + 1, first + 2)
            mesh.box(base.moved(0, 1.75, -0.32), size: [0.96, 1.5, 0.04])
        }
        alpinePaint(.brown, at: spot, reach: .distant) { mesh in
            mesh.box(base.moved(0, 1.75, -0.24), size: [0.10, 1.1, 0.08])
            mesh.box(base.moved(0, 1.98, -0.24), size: [0.62, 0.10, 0.08])
        }
        alpineMass(alpineGrass(), at: spot) { $0.card(base.point(0, 0.98, 0.35), right: base.right * 1.0, height: 0.5, tile: AlpinePlant.rose.tile, sway: 0.1, depth: 0.6, normal: simd_normalize(base.forward + base.up)) }
        shade.prism(spot, size: SIMD2(1.7, 1.6), yaw: yaw, height: 2.8, strength: 0.88)
        featureCount += 1
    }

    func alpineTrailer(at spot: SIMD2<Double>, yaw: Float) {
        let base = RaceFrame(origin: onGround(spot, ground, height: 0), yaw: yaw)
        alpinePaint(.brown, at: spot, reach: .distant) { mesh in
            mesh.box(base.moved(0, 1.0, 0), size: [2.2, 0.14, 5.2], base: true)
            for x: Float in [-1.06, 1.06] { for y: Float in [1.25, 1.55] { mesh.box(base.moved(x, y, 0), size: [0.06, 0.2, 5.2], base: true) } }
            for z: Float in [-2.55, 2.55] { for y: Float in [1.25, 1.55] { mesh.box(base.moved(0, y, z), size: [2.1, 0.2, 0.06], base: true) } }
            for x: Float in [-1.06, 1.06] { for z: Float in [-2.5, -0.8, 0.8, 2.5] { mesh.box(base.moved(x, 1.4, z), size: [0.09, 0.75, 0.09]) } }
            mesh.tube(base.point(0, 0.95, 2.6), base.point(0, 0.35, 4.3), radius: 0.07, sides: 5)
        }
        alpinePaint(.dark, at: spot, reach: .distant) { mesh in
            for x: Float in [-1.0, 1.0] {
                for z: Float in [-1.4, 1.4] {
                    mesh.tube(base.point(x - 0.12, 0.44, z), base.point(x + 0.12, 0.44, z), radius: 0.44, sides: 12, capped: true)
                }
            }
        }
        for (x, z) in [(Float(-0.45), Float(-1.5)), (0.5, -0.2), (-0.35, 1.2)] {
            let place = base.point(x, 0, z)
            alpineHayBale(at: SIMD2(Double(place.x), Double(place.z)), yaw: yaw + x, base: base.origin.y + 1.76)
        }
        shade.prism(spot, size: SIMD2(2.3, 5.2), yaw: yaw, height: 2.2, strength: 0.88)
        featureCount += 1
    }

    func alpineLookout(at along: Double, side: Double) {
        let frame = lane.frame(at: along), spot = frame.plan(side * 10.85), base = RaceFrame(origin: onGround(spot, ground, height: 0), yaw: Float(atan2(frame.right.x * side, frame.right.y * side)))
        guard lane.locate(spot).distance > 10.4 else { return }
        alpinePaint(.log, at: spot, reach: .distant) { mesh in
            for x: Float in [-0.85, 0.85] {
                for z: Float in [-0.20, 0.20] { mesh.box(base.moved(x - 0.6, 0.21, z), size: [0.09, 0.44, 0.09]) }
            }
            mesh.box(base.moved(-0.6, 0.44, 0), size: [2.1, 0.06, 0.46], base: true)
            mesh.box(base.moved(-0.6, 0.78, -0.24), size: [2.1, 0.26, 0.06], base: true)
        }
        alpinePaint(.steel, at: spot, reach: .distant) { mesh in
            mesh.tube(base.point(3.2, 0, 0.1), base.point(3.2, 1.25, 0.1), radius: 0.055, sides: 7)
            mesh.tube(base.point(3.2, 1.30, -0.12), base.point(3.2, 1.38, 0.32), radius: 0.075, sides: 8, capped: true)
        }
        featureCount += 1
    }

    func alpineJetty(at spot: SIMD2<Double>, toward way: SIMD2<Double>) {
        let level = AlpineLand.lakeLevel, base = RaceFrame(origin: flat(spot, height: level), yaw: Float(atan2(way.x, way.y)))
        alpinePaint(.pale, at: spot, reach: .always) { mesh in
            for plank in 0..<42 { mesh.box(base.moved(0, 0.62, Float(plank) * 0.36 - 1.5), size: [1.9, 0.07, 0.31], base: true) }
            for z in stride(from: Float(0), through: 13.2, by: 2.2) { for x: Float in [-0.9, 0.9] { mesh.tube(base.point(x, -2.6, z), base.point(x, 1.25, z), radius: 0.09, sides: 6, capped: true) } }
        }
        for (x, z, turn, tone) in [(Float(2.4), Float(8.5), Float(0.12), AlpineTone.green), (-2.5, 11.0, -0.25, .red)] {
            let hull = base.moved(x, 0.12, z).turned(turn)
            func rib(_ t: Float) -> [SIMD3<Float>] {
                let half = 0.78 * pow(max(0, 1 - pow(abs(t), 2.6)), 0.7) + 0.02, lift = 0.10 * t * t
                return [hull.point(-half, 0.42 + lift, t * 2.3), hull.point(-half * 0.72, -0.12, t * 2.1), hull.point(half * 0.72, -0.12, t * 2.1), hull.point(half, 0.42 + lift, t * 2.3)]
            }
            alpinePaint(tone, at: spot, reach: .always) { mesh in
                for step in 0..<10 {
                    let a = rib(Float(step) / 5 - 1), b = rib(Float(step + 1) / 5 - 1)
                    for edge in 0..<3 {
                        mesh.quad(a[edge], a[edge + 1], b[edge + 1], b[edge])
                        mesh.quad(b[edge], b[edge + 1], a[edge + 1], a[edge])
                    }
                }
            }
            alpinePaint(.cut, at: spot, reach: .always) { mesh in for z: Float in [-0.9, 0.5] { mesh.box(hull.moved(0, 0.26, z), size: [1.3, 0.06, 0.3], base: true) } }
        }
        featureCount += 1
    }

    func alpineFans(at along: Double, side: Double, offset: Double, width: Float, seed: Int) {
        let frame = lane.frame(at: along), spot = frame.plan(side * offset)
        guard lane.locate(spot).distance > 10.4 else { return }
        let level = [-0.4, 0, 0.4].map { Float(ground.height(at: spot + frame.forward * Double(width) * $0)) }.max() ?? 0
        let base = RaceFrame(origin: flat(spot, height: level - 0.05), yaw: facing(from: spot, toward: frame.position))
        crowd(on: base, width: width, rows: 2, rise: 0.12, depth: 1.0, density: 0.62, seed: seed, reach: .standard)
        shade.contact(spot, radius: Double(width) * 0.5, strength: 0.3)
        featureCount += 1
    }
}
