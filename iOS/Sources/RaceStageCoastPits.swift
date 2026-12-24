import RealityKit
import UIKit
import simd

extension RaceStage {
    func pitFront() {
        let side = -ground.outsideSign
        for bay in 0..<7 {
            let along = -30 + Double(bay) * 12.4, track = lane.frame(at: along), spot = track.plan(side * 21)
            let base = RaceFrame(origin: flat(spot, height: Float(track.height) - 0.12), yaw: facing(from: spot, toward: track.position))
            pitBay(base, at: spot, index: bay)
        }
        for along in stride(from: -36.0, to: 54, by: 3) {
            let a = lane.frame(at: along + 3), b = lane.frame(at: along)
            trim(along: along, reach: .distant) { mesh in
                for (inner, outer, light) in [(11.3, 14.0, Float(0.80)), (14.0, 16.8, 0.86), (16.8, 19.6, 0.80)] {
                    mesh.sheet(a.point(side * inner, 0.02), b.point(side * inner, 0.02), b.point(side * outer, 0.02), a.point(side * outer, 0.02), tile: RaceCoastCell.quay.tile, light: SIMD4(repeating: light), normal: [0, 1, 0])
                }
                mesh.coat(.white, light: 0.85) { $0.quad(a.point(side * 16.72, 0.035), b.point(side * 16.72, 0.035), b.point(side * 16.86, 0.035), a.point(side * 16.86, 0.035), normal: [0, 1, 0]) }
            }
        }
        for (index, along) in [-27.0, -9, 11, 24, 42].enumerated() {
            let frame = lane.frame(at: along).local(side * (17.4 + Double(index % 2)), 0.04).turned(side > 0 ? -.pi / 2 : .pi / 2)
            folk([[15, 15], [15], [15, 0], [15, 2], [15, 15, 3]][index], at: frame, seed: 60 + index)
            tyres(at: frame.moved(2.4, 0, -0.6), seed: index)
        }
        park(.hatch, at: lane.frame(at: 3.1).local(side * 17.4, 0.04).turned(.pi * 0.5 + 0.18), tone: .sun)
        park(.wagon, at: lane.frame(at: 32).local(side * 17.7, 0.04).turned(-.pi * 0.5 + 0.12), tone: .lagoon)
    }

    private func pitBay(_ base: RaceFrame, at spot: SIMD2<Double>, index: Int) {
        let accent: RaceCoastSwatch = [.navy, .teal, .terracotta][index % 3]
        trim(at: spot, reach: .distant) { mesh in
            for door in 0..<3 {
                let x = -4.1 + Float(door) * 4.1, open = (index + door) % 2 == 0, wide: Float = 3.5
                if open {
                    let inner = base.moved(x, 0, 0.02)
                    mesh.sheet(inner.point(-wide / 2, 0.12, 0), inner.point(wide / 2, 0.12, 0), inner.point(wide / 2, 3.2, 0), inner.point(-wide / 2, 3.2, 0), tile: door % 2 == 0 ? RaceCoastCell.garageWall.tile : RaceCoastCell.garageWall.tile.mirrored, light: [0.78, 0.78, 1, 1])
                    mesh.coat(.concrete, light: 0.8) { $0.quad(inner.point(-wide / 2, 0.14, 1.8), inner.point(wide / 2, 0.14, 1.8), inner.point(wide / 2, 0.14, 0), inner.point(-wide / 2, 0.14, 0)) }
                    mesh.coat(.white, light: 0.72) { mesh in
                        mesh.quad(inner.point(-wide / 2, 0.14, 1.8), inner.point(-wide / 2, 0.14, 0), inner.point(-wide / 2, 3.2, 0), inner.point(-wide / 2, 3.2, 1.8))
                        mesh.quad(inner.point(wide / 2, 0.14, 0), inner.point(wide / 2, 0.14, 1.8), inner.point(wide / 2, 3.2, 1.8), inner.point(wide / 2, 3.2, 0))
                    }
                    mesh.coat(.lantern) { mesh in for light: Float in [-0.9, 0.9] { mesh.box(inner.moved(light, 3.12, 0.9), size: [1.2, 0.06, 0.12], base: true) } }
                } else {
                    let shut = base.moved(x, 0, 1.50)
                    mesh.sheet(shut.point(-wide / 2, 0.12, 0), shut.point(wide / 2, 0.12, 0), shut.point(wide / 2, 3.2, 0), shut.point(-wide / 2, 3.2, 0), tile: RaceCoastCell.garage.part(0.12, 0.88, 0.02, 0.74), light: [0.8, 0.8, 1, 1])
                    mesh.coat(.dark) { $0.box(shut.moved(0, 0.62, 0.04), size: [0.7, 0.07, 0.05], base: true) }
                }
                if door < 2 || index == 6 { pier(&mesh, base.moved(x + 2.05, 0, 1.78)) }
            }
            pier(&mesh, base.moved(-6.15, 0, 1.78))
            mesh.coat(.walnut, light: 0.85) { $0.box(base.moved(0, 3.44, 1.86), size: [12.4, 0.42, 0.44], base: true) }
            mesh.coat(.plaster, tone: .lime) { $0.box(base.moved(0, 3.92, 1.80), size: [12.4, 0.58, 0.32]) }
            for part in 0..<4 {
                let x = -4.65 + Float(part) * 3.1
                mesh.sheet(base.point(x - 1.55, 4.16, 0.74), base.point(x + 1.55, 4.16, 0.74), base.point(x + 1.55, 7.12, 0.74), base.point(x - 1.55, 7.12, 0.74), tile: (index + part) % 3 == 0 ? RaceCoastCell.hotelLit.tile : RaceCoastCell.hotel.tile, tone: .lime, light: [0.75, 0.75, 0.92, 0.92])
                mesh.coat(.plaster, tone: .lime) { $0.box(base.moved(x - 1.55, 5.64, 0.86), size: [0.34, 3.0, 0.40]) }
                mesh.coat(.terracotta) { $0.box(base.moved(x, 4.42, 1.72), size: [2.3, 0.30, 0.34], bevel: 0.03, base: true) }
            }
            for part in 0..<3 {
                let x = -4.1 + Float(part) * 4.1, cell: RaceCoastCell = accent == .terracotta ? .redStripe : .blueStripe
                mesh.cloth(base.point(x - 1.9, 2.82, 3.35), base.point(x + 1.9, 2.82, 3.35), base.point(x + 1.9, 3.48, 2.06), base.point(x - 1.9, 3.48, 2.06), tile: cell.part(0, 1, 0.1, 0.9))
                mesh.cloth(base.point(x - 1.9, 2.58, 3.36), base.point(x + 1.9, 2.58, 3.36), base.point(x + 1.9, 2.82, 3.35), base.point(x - 1.9, 2.82, 3.35), tile: cell.part(0, 1, 0, 0.1), light: 0.9)
            }
            for half in 0..<2 {
                let x = Float(half) * 6.2 - 6.2
                mesh.sheet(base.point(x, 7.42, 3.10), base.point(x + 6.2, 7.42, 3.10), base.point(x + 6.2, 9.05, -0.6), base.point(x, 9.05, -0.6), tile: RaceCoastCell.roof.tile, light: [1, 1, 0.92, 0.92])
                mesh.sheet(base.point(x + 6.2, 7.36, 2.6), base.point(x, 7.36, 2.6), base.point(x, 7.30, 3.10), base.point(x + 6.2, 7.30, 3.10), tile: RaceCoastCell.decking.tile, light: SIMD4(repeating: 0.5))
            }
            for half in 0..<2 {
                let x = Float(half) * 6.2 - 6.2
                mesh.sheet(base.point(x + 6.2, 7.0, -8.0), base.point(x, 7.0, -8.0), base.point(x, 9.05, -0.6), base.point(x + 6.2, 9.05, -0.6), tile: RaceCoastCell.roof.tile, light: [0.9, 0.9, 0.92, 0.92])
            }
            mesh.coat(.terracotta) { $0.tube(base.point(-6.25, 9.06, -0.6), base.point(6.25, 9.06, -0.6), radius: 0.14, sides: 6) }
            for way: Float in [-1, 1] where way > 0 ? index == 0 : index == 6 {
                let end = base.moved(way * 6.26, 0, -3).turned(way * .pi / 2), half: Float = 4.9
                mesh.paved(end.point(-half, 0, 0), end.point(half, 0, 0), end.point(half, 7.3, 0), end.point(-half, 7.3, 0), cell: .plaster, metres: [3.3, 3.6], tone: .lime, light: (0.7, 0.95))
                mesh.coat(.plaster, tone: .lime) { mesh in
                    let a = end.point(-half - 0.1, 7.2, 0), b = end.point(half + 0.2, 7.2, 0), c = end.point(way * -2.4, 9.0, 0)
                    mesh.quad(a, b, c, c + end.right * 0.01, normal: end.forward)
                }
                mesh.sheet(end.point(-1.45, 3.9, 0.03), end.point(1.45, 3.9, 0.03), end.point(1.45, 6.8, 0.03), end.point(-1.45, 6.8, 0.03), tile: RaceCoastCell.shuttersBlue.tile, tone: .lime)
                mesh.sheet(end.point(-3.9, 0.1, 0.03), end.point(-1.0, 0.1, 0.03), end.point(-1.0, 3.0, 0.03), end.point(-3.9, 3.0, 0.03), tile: RaceCoastCell.archDoor.tile, tone: .lime)
            }
            mesh.coat(.walnut, light: 0.7) { mesh in
                mesh.box(base.moved(0, 7.36, 3.10), size: [12.4, 0.16, 0.10], base: true)
                for rafter in 0..<10 { mesh.box(base.moved(-5.6 + Float(rafter) * 1.24, 7.18, 2.72), size: [0.12, 0.16, 0.8], base: true) }
            }
            if index % 2 == 1 {
                let dish = base.moved(2.6, 9.0, -2.6)
                mesh.coat(.white) { mesh in
                    mesh.lathe(dish.moved(0, 1.0, 0).tipped(0.9), profile: [[0.05, 0], [0.55, 0.12], [0.85, 0.34]], sides: 12)
                    mesh.tube(dish.origin, dish.point(0, 1.0, 0), radius: 0.06, sides: 5)
                    mesh.box(base.moved(-3.0, 8.2, -3.4), size: [2.6, 1.5, 1.8], bevel: 0.05)
                }
            }
        }
        banner([.boardOrange, .boardDark, .boardOrange][index % 3], on: base.moved(0, 3.93, 1.99), width: 3.6, height: 0.52)
        draw(floraFinish(), at: spot, reach: .distant) { mesh in
            for part in 0..<8 {
                let x = -5.4 + Float(part) * 1.55
                mesh.leafCard(base.point(x, 4.72, 1.94), right: base.right * 1.25, up: [0, 0.85, 0], normal: base.forward + [0, 0.6, 0], tile: (part + index) % 3 == 0 ? RaceCoastPlant.oleander.tile : RaceCoastPlant.bougainvillea.tile, sway: 0.2, light: 0.95)
            }
        }
    }

    private func pier(_ mesh: inout RaceKitMesh, _ frame: RaceFrame) {
        mesh.coat(.plaster, tone: .lime) { $0.box(frame.moved(0, 1.75, 0), size: [0.62, 3.3, 0.42]) }
        mesh.clad(.ashlar, metres: [6, 3], light: 0.9) { $0.box(frame.moved(0, 0.42, 0.03), size: [0.72, 0.84, 0.46]) }
    }

    private func tyres(at frame: RaceFrame, seed: Int) {
        trim(at: SIMD2(Double(frame.origin.x), Double(frame.origin.z)), reach: .close) { mesh in
            for stack in 0..<(1 + seed % 2) {
                for level in 0..<4 {
                    let tyre = frame.moved(Float(stack) * 0.75, Float(level) * 0.25, 0)
                    mesh.coat(.rubber) { $0.lathe(tyre, profile: [[0.20, 0.0], [0.33, 0.02], [0.35, 0.12], [0.33, 0.23], [0.20, 0.25]], sides: 12) }
                    mesh.coat(.silver, light: 0.7) { $0.lathe(tyre, profile: [[0.20, 0.20], [0.02, 0.18]], sides: 10) }
                }
            }
            let cart = frame.moved(-1.1, 0, 0.1)
            mesh.coat([.red, .teal, .dark][seed % 3]) { $0.box(cart.moved(0, 0.55, 0), size: [0.8, 0.78, 0.5], bevel: 0.03, base: true) }
            mesh.coat(.silver, light: 0.8) { mesh in for row in 0..<4 { mesh.box(cart.moved(0, 0.28 + Float(row) * 0.17, 0.26), size: [0.66, 0.03, 0.03]) } }
            mesh.coat(.rubber) { mesh in for x: Float in [-0.32, 0.32] { for z: Float in [-0.18, 0.18] { mesh.lathe(cart.moved(x, 0, z), profile: [[0.06, 0], [0.07, 0.08], [0.05, 0.16]], sides: 6) } } }
        }
        shade.contact(SIMD2(Double(frame.origin.x), Double(frame.origin.z)), radius: 1.2, strength: 0.5)
    }
}
