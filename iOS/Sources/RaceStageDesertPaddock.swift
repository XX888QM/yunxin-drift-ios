import RealityKit
import UIKit
import simd

extension RaceStage {
    private static let numbers: TextureResource? = RaceTextures.draw("desert.numbers", width: 1_024, height: 128) { cg, bounds in
        UIColor(white: 0.055, alpha: 1).setFill()
        cg.fill(bounds)
        for index in 0..<8 {
            RaceTextures.write("\(index + 1)", in: CGRect(x: CGFloat(index) * 128 + 8, y: 4, width: 112, height: 120), size: 112, color: UIColor(red: 0.86, green: 0.79, blue: 0.64, alpha: 1), slant: 0, on: cg)
        }
        var dice = RaceDice(9)
        for _ in 0..<700 {
            UIColor(red: 0.30, green: 0.20, blue: 0.13, alpha: dice.roll(0.10, 0.45)).setFill()
            cg.fillEllipse(in: CGRect(x: dice.roll(0, 1_024), y: dice.roll(0, 128), width: dice.roll(1, 5), height: dice.roll(1, 9)))
        }
    }

    func dressPaddock() {
        let side = -ground.outsideSign, dark = darkFinish(), wall = stuccoFinish("desert.stucco.pit", tint: [0.56, 0.38, 0.25]), roof = rustFinish(), print = desertPrint()
        let red = finish("kit.desert.red") { RaceSurfaces.solid(UIColor(red: 0.70, green: 0.14, blue: 0.08, alpha: 1), roughness: 0.5) }
        let numbers = finish("desert.numbers") { RaceSurfaces.printed(Self.numbers, glow: 0.05, roughness: 0.7) }
        let lamp = finish("kit.desert.lantern") { RaceSurfaces.light(UIColor(red: 1, green: 0.66, blue: 0.28, alpha: 1), intensity: 2.6) }
        for bay in 0..<7 {
            let frame = lane.frame(at: -30 + Double(bay) * 12.4), spot = frame.plan(side * 21)
            guard lane.locate(spot).distance > 19, lane.locate(frame.plan(side * 30)).distance > 14 else { continue }
            let base = RaceFrame(origin: flat(spot, height: Float(frame.height) - 0.12), yaw: facing(from: spot, toward: frame.position))
            let onward: Float = simd_dot(base.right, flat(frame.forward)) > 0 ? 1 : -1, end: Float = bay == 0 ? -onward : bay == 6 ? onward : 0
            draw(wall, at: spot, reach: .distant) { mesh in
                mesh.box(base.moved(0, 3.85, -3), size: [12.42, 0.56, 9.48], base: true)
                mesh.box(base.moved(-6.0, 1.8, -3), size: [0.58, 4.18, 8.68])
                mesh.box(base.moved(0, 1.9, -6.98), size: [12.42, 4.38, 0.08])
                if end > 0 { mesh.box(base.moved(6.16, 1.8, -3), size: [0.4, 4.18, 8.68]) }
            }
            draw(roof, at: spot, reach: .distant) { $0.box(base.moved(0, 7.35, -2.8), size: [12.42, 0.48, 10.68], base: true) }
            draw(numbers, at: spot, reach: .distant) { mesh in
                mesh.panel(base.moved(0.2, 2.35, -0.41), width: 1.3, height: 1.3, tile: RaceTile(low: [Float(bay) / 8 + 0.004, 0.02], high: [Float(bay + 1) / 8 - 0.004, 0.98]))
            }
            draw(print, at: spot, reach: .distant) { mesh in
                for x: Float in [-4.1, 4.5] { mesh.panel(base.moved(x, 1.75, -6.92), width: 2.9, height: 1.8, tile: DesertPrint.shop.tile) }
            }
            draw(lamp, at: spot, reach: .distant) { mesh in
                for x: Float in [-4.1, 4.5] { mesh.box(base.moved(x, 3.50, -3.2), size: [2.2, 0.06, 0.24], base: true) }
            }
            draw(red, at: spot, reach: .standard) { mesh in
                let x: Float = bay.isMultiple(of: 2) ? -4.6 : 5.0
                mesh.box(base.moved(x, 0.62, -1.7), size: [0.95, 0.86, 0.55], bevel: 0.03)
                mesh.box(base.moved(-x * 0.86, 1.0, -4.9), size: [1.3, 1.6, 0.6], bevel: 0.03)
            }
            draw(dark, at: spot, reach: .standard) { mesh in
                for (x, z, count) in [(Float(-3.5), Float(-1.1), 4), (-3.4, -1.9, 5), (3.6, -1.2, 3 + bay % 3), (5.6, -2.6, 4)] {
                    for row in 0..<count { mesh.lathe(base.moved(x, 0.04 + Float(row) * 0.24, z), profile: [[0.24, 0], [0.33, 0.05], [0.33, 0.19], [0.24, 0.24], [0.17, 0.21]], sides: 12) }
                }
                let cart: Float = bay.isMultiple(of: 2) ? -4.6 : 5.0
                for row in 0..<3 { mesh.box(base.moved(cart, 0.42 + Float(row) * 0.22, -1.41), size: [0.84, 0.02, 0.03], base: true) }
            }
            guard end != 0 else { continue }
            banner(bay == 0 ? .boardOrange : .boardDark, on: base.moved(end * 6.40, 1.95, -3).turned(end * .pi / 2), width: 6.2, height: 3.1)
        }
    }
}
