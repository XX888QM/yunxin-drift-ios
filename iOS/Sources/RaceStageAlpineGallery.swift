import RealityKit
import UIKit
import simd

extension RaceStage {
    static let alpineGallery = 1_132.0...1_262.0

    private func alpineGalleryInside() -> RaceFinish {
        finish("alpine.gallery.inside") {
            var material = UnlitMaterial(color: RaceSurfaces.ui([0.20, 0.205, 0.22]))
            if let texture = Self.alpineFormwork { material.color = .init(tint: RaceSurfaces.ui([0.40, 0.41, 0.44]), texture: .init(texture, sampler: RaceSurfaces.tiling)) }
            material.textureCoordinateTransform = .init(scale: [0.2, 0.1875])
            return material
        }
    }

    static let alpineFormwork: TextureResource? = RaceTextures.draw("alpine.formwork", width: 1_024, height: 1_024) { cg, bounds in
        var dice = RaceDice(407)
        UIColor(white: 0.60, alpha: 1).setFill()
        cg.fill(bounds)
        for column in 0..<4 {
            for row in 0..<4 {
                let panel = CGRect(x: column * 256, y: row * 256, width: 256, height: 256)
                UIColor(white: dice.roll(0.45, 0.72), alpha: 0.30).setFill()
                cg.fill(panel)
                for _ in 0..<26 {
                    UIColor(white: dice.roll(0.3, 0.85), alpha: 0.05).setFill()
                    cg.fill(CGRect(x: panel.minX, y: panel.minY + CGFloat(dice.roll(0, 250)), width: 256, height: CGFloat(dice.roll(2, 14))))
                }
                for (x, y) in [(52.0, 52.0), (204, 52), (52, 204), (204, 204)] {
                    UIColor(white: 0.16, alpha: 0.85).setFill()
                    cg.fillEllipse(in: CGRect(x: panel.minX + x - 5, y: panel.minY + y - 5, width: 10, height: 10))
                }
            }
        }
        for _ in 0..<2_600 {
            let r = dice.roll(0.6, 3.4)
            UIColor(white: dice.roll(0.2, 0.9), alpha: dice.roll(0.05, 0.28)).setFill()
            cg.fillEllipse(in: CGRect(x: dice.roll(0, 1_024), y: dice.roll(0, 1_024), width: r, height: r))
        }
        for index in 0..<30 {
            let x = dice.roll(20, 1_004), top = dice.roll(0, 380), long = dice.roll(160, 620), wide = dice.roll(5, 34), rust = index % 3 == 0
            let tone = rust ? UIColor(red: 0.34, green: 0.17, blue: 0.07, alpha: 1) : index % 3 == 1 ? UIColor(white: 0.09, alpha: 1) : UIColor(white: 0.93, alpha: 1)
            for step in 0..<12 {
                let t = Double(step) / 12
                tone.withAlphaComponent(CGFloat((rust ? 0.20 : 0.14) * (1 - t))).setFill()
                cg.fill(CGRect(x: x - wide * (0.5 - t * 0.2) + dice.roll(-2, 2), y: top + long * t, width: wide * (1 - t * 0.4), height: long / 12 + 2))
            }
        }
        cg.setStrokeColor(UIColor(white: 0.20, alpha: 0.6).cgColor)
        cg.setLineWidth(3)
        for line in 0..<4 {
            cg.stroke(CGRect(x: line * 256, y: -10, width: 256, height: 1_060))
            cg.stroke(CGRect(x: -10, y: line * 256, width: 1_060, height: 256))
        }
    }

    private func alpineGalleryShell() -> RaceFinish {
        finish("alpine.gallery.shell") {
            RaceSurfaces.textured("ground_concrete_diff.jpg", relief: "ground_concrete_norm.jpg", tint: RaceSurfaces.ui([2.2, 2.5, 2.9]), scale: 0.35, roughness: 0.9)
        }
    }

    func alpineGallery() {
        let from = Self.alpineGallery.lowerBound, to = Self.alpineGallery.upperBound, bays = 26, pitch = (to - from) / Double(bays)
        let inside = alpineGalleryInside(), shell = alpineGalleryShell(), turf = alpineTurfFinish(), dark = darkFinish()
        let lens = finish("alpine.gallery.lamp") { RaceSurfaces.light(UIColor(red: 1, green: 0.78, blue: 0.48, alpha: 1), intensity: 3) }
        let halo = alpineFlowing("halo", mark: Self.alpineGlow, power: 0.62, pace: 0, color: [1, 0.70, 0.38])
        alpineCourse(inside, from: from, to: to, step: 5) { mesh, frames in
            let path = frames.map { $0.local() }, along = frames.map { Float($0.along) }
            mesh.sweep(path, profile: [[9.98, -0.3], [9.98, 0.9], [10.10, 1.0], [10.10, 6.3]], along: along)
            mesh.sweep(path, profile: [[10.2, 6.28], [-11.0, 6.28]], along: along)
            mesh.sweep(path, profile: [[-10.62, 0.95], [-10.62, -0.4]].reversed(), along: along)
        }
        alpineCourse(shell, from: from, to: to, step: 5) { mesh, frames in
            let path = frames.map { $0.local() }, along = frames.map { Float($0.along) }
            mesh.sweep(path, profile: [[-10.05, -0.3], [-10.05, 0.92], [-10.62, 0.98]].reversed(), along: along)
            mesh.sweep(path, profile: [[-11.0, 6.0], [-11.25, 6.0], [-11.25, 7.35], [-10.85, 7.45], [-10.85, 7.05]], along: along)
        }
        for bay in 0...bays {
            let along = from + Double(bay) * pitch, frame = lane.frame(at: along).local()
            alpineMass(inside, along: along) { mesh in
                mesh.box(frame.moved(-0.4, 6.05, 0), size: [21.2, 0.72, 0.55], base: true)
                mesh.box(frame.moved(10.02, 3.0, 0), size: [0.42, 6.2, 0.62], bevel: 0.05)
            }
            alpineMass(shell, along: along) { mesh in
                let post = frame.moved(-10.42, 0.9, 0)
                var lean = post
                lean.up = simd_normalize(post.up - post.right * 0.09)
                mesh.box(lean.moved(0, 2.7, 0), size: [0.74, 5.6, 0.72], bevel: 0.08)
                mesh.box(frame.moved(-10.42, 0.62, 0), size: [0.95, 1.0, 1.05], bevel: 0.06)
            }
            shade.prism(lane.frame(at: along).plan(-10.45), size: SIMD2(0.75, 0.75), yaw: Float(atan2(Double(frame.forward.x), Double(frame.forward.z))), height: 6.1, strength: 0.88)
            guard bay < bays else { continue }
            let middle = along + pitch / 2, place = lane.frame(at: middle), under = place.local()
            for lateral: Float in [6.2, -4.6] where bay.isMultiple(of: 2) == (lateral > 0) {
                draw(dark, along: middle, reach: .standard) { $0.box(under.moved(lateral, 6.19, 0), size: [0.42, 0.16, 1.6], base: true) }
                alpineMass(lens, along: middle) { $0.box(under.moved(lateral, 6.09, 0), size: [0.30, 0.06, 1.45], base: true) }
                draw(halo, along: middle, reach: .standard) { mesh in
                    mesh.quad(under.point(lateral - 2.6, 6.265, -2.6), under.point(lateral + 2.6, 6.265, -2.6), under.point(lateral + 2.6, 6.265, 2.6), under.point(lateral - 2.6, 6.265, 2.6), normal: [0, -1, 0])
                    if lateral > 0 { mesh.quad(under.point(10.05, 0.9, 2.15), under.point(10.05, 0.9, -2.15), under.point(10.05, 7.6, -2.15), under.point(10.05, 7.6, 2.15), normal: -under.right) }
                }
                shade.glow(place.plan(Double(lateral) * 0.9), radius: 5.6, strength: 0.95)
            }
            if bay % 6 == 3 {
                draw(finish("alpine.gallery.sos") { RaceSurfaces.printed(Self.alpineSigns, glow: 0.8) }, along: middle, reach: .standard) {
                    $0.panel(RaceFrame(origin: under.point(9.90, 2.5, 0), right: under.forward, forward: -under.right), width: 0.8, height: 0.8, tile: AlpineSign.phone.tile)
                }
            }
        }
        var drip = RaceDice(219)
        for index in 0..<230 {
            let along = drip.roll(from + 0.5, to - 0.5), frame = lane.frame(at: along), long = drip.float(0.18, index % 5 == 0 ? 1.15 : 0.6), top = frame.point(-11.12 + drip.roll(-0.1, 0.1), 6.02)
            draw(finish("alpine.ice") { RaceSurfaces.solid(UIColor(red: 0.78, green: 0.88, blue: 0.95, alpha: 1), metallic: 0.1, roughness: 0.12, clearcoat: 1) }, along: along, reach: .standard) { $0.tube(top, top - [0, long, 0], radius: 0.055 * min(1, long * 2), tip: 0.004, sides: 5) }
        }
        run(dark, from: from + 1, to: to - 1, step: 5, reach: .standard) { mesh, frames in
            mesh.sweep(frames.map { $0.local() }, profile: [[9.35, 5.92], [8.85, 5.92], [8.85, 6.02]].reversed())
            for frame in frames { mesh.box(frame.local(9.1, 6.12), size: [0.56, 0.3, 0.05]) }
        }
        let steps = Int((to - from) / 5)
        let rows: [(Double, Double)] = [(-10.9, 7.1), (-6, 7.55), (0, 8.0), (6, 8.6), (11, 9.4)]
        for step in 0..<steps {
            let one = from + (to - from) * Double(step) / Double(steps), two = from + (to - from) * Double(step + 1) / Double(steps)
            func line(_ along: Double) -> [SIMD3<Float>] {
                let frame = self.lane.frame(at: along)
                var points = rows.map { frame.point($0.0, Float($0.1 + 0.25 * RaceNoise.value(along / 6, $0.0 / 4, seed: 91))) }
                let back = self.alpineBank(along, 1, from: 13.5, atLeast: 9.9) ?? (offset: 20, height: ground.height(at: frame.plan(20)) - frame.height)
                points.append(frame.point(back.offset, Float(back.height) - 0.1))
                return points
            }
            let a = line(one), b = line(two)
            alpineMass(turf, along: (one + two) / 2) { mesh in
                for index in 0..<(a.count - 1) { self.alpineStrip(&mesh, a[index], b[index], b[index + 1], a[index + 1], 1) }
            }
        }
        let middle = lane.frame(at: (from + to) / 2)
        shade.prism(middle.plan(0), size: SIMD2(22.2, to - from + 0.6), yaw: Float(atan2(middle.forward.x, middle.forward.y)), height: 7.4, base: 6.05, strength: 0.90)
        for (along, way) in [(from, -1.0), (to, 1.0)] { alpinePortal(at: along, facing: way) }
        var dice = RaceDice(83)
        for index in 0..<64 {
            let along = dice.roll(from + 3, to - 3), offset = dice.roll(-9.5, 10), frame = lane.frame(at: along)
            let level = 7.1 + (offset + 10.9) / 21.9 * 2.3
            let base = frame.point(offset, Float(level) - 0.15), kind: AlpinePlant = index % 4 == 0 ? .mugo : .grass, wide = kind == .mugo ? dice.float(1.6, 2.8) : dice.float(0.9, 1.5)
            let turn = dice.float(0, 3)
            draw(kind == .mugo ? alpineLeaf() : alpineGrass(), along: along, reach: .standard) { mesh in
                for card in 0..<2 {
                    let angle = turn + Float(card) * .pi / 2
                    mesh.card(base, right: [cos(angle) * wide, 0, sin(angle) * wide], height: wide * 0.8, tile: kind.tile, depth: 0.3)
                }
            }
        }
        featureCount += bays
        landmarks.insert("alpine.tunnel")
    }

    private func alpinePortal(at along: Double, facing way: Double) {
        let stone = alpineMasonryFinish(), shell = alpineGalleryShell()
        let base = lane.frame(at: along + way * 0.45).local(), face = way > 0 ? base : base.turned(.pi), s: Float = way > 0 ? 1 : -1
        alpineMass(stone, along: along) { mesh in
            mesh.box(face.moved(s * 12.6, 4.1, 0), size: [5.0, 9.4, 1.1])
            mesh.box(face.moved(-s * 11.0, 4.0, 0), size: [1.7, 9.2, 1.1])
            mesh.box(face.moved(s * 0.0, 7.55, 0), size: [20.4, 2.3, 1.1], base: true)
            mesh.box(face.moved(s * 15.8, 5.2, 0), size: [2.4, 8.6, 1.0])
        }
        alpineMass(shell, along: along) { mesh in
            mesh.box(face.moved(s * 10.0, 3.0, 0.08), size: [0.5, 6.7, 1.2], bevel: 0.06)
            mesh.box(face.moved(-s * 10.05, 3.0, 0.08), size: [0.5, 6.7, 1.2], bevel: 0.06)
            mesh.box(face.moved(0, 6.32, 0.08), size: [20.6, 0.5, 1.2], bevel: 0.06, base: true)
        }
        alpinePaint(.stone, at: lane.frame(at: along).position, reach: .distant) { mesh in
            mesh.box(face.moved(s * 1.7, 8.82, 0), size: [27.2, 0.26, 1.4], bevel: 0.05, base: true)
            mesh.box(face.moved(s * 16.0, 9.6, 0), size: [2.8, 0.26, 1.3], bevel: 0.05, base: true)
        }
        banner(.stripDark, on: face.moved(0, 7.62, 0.64), width: 11.6, height: 0.95)
        shade.prism(lane.frame(at: along).plan(13.2), size: SIMD2(6.4, 1.1), yaw: Float(atan2(Double(base.forward.x), Double(base.forward.z))), height: 8.8, strength: 0.7)
    }

    static let alpineGlow: TextureResource? = RaceTextures.draw("alpine.glow", width: 128, height: 128, opaque: false) { cg, _ in
        let colors = [UIColor(white: 1, alpha: 0.95).cgColor, UIColor(white: 1, alpha: 0.30).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.4, 1]) else { return }
        cg.drawRadialGradient(gradient, startCenter: CGPoint(x: 64, y: 64), startRadius: 0, endCenter: CGPoint(x: 64, y: 64), endRadius: 63, options: [])
    }
}
