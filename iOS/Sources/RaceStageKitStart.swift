import RealityKit
import UIKit
import simd

@MainActor final class RaceGantry {
    let root = Entity()
    private var red = [[Entity]]()
    private var green = [Entity]()
    private var shownRed = -1
    private var shownGreen = true

    init(frame: RaceFrame, height: Float) throws {
        root.name = "circuit.lights"
        var housing = RaceKitMesh(), off = RaceKitMesh()
        var lamps = [RaceKitMesh](), greens = RaceKitMesh()
        var dark = RaceSurfaces.solid(UIColor(white: 0.03, alpha: 1), roughness: 0.8)
        dark.specular = .init(floatLiteral: 0.08)
        for column in 0..<5 {
            let x = (Float(column) - 2) * 0.92
            let unit = frame.moved(x, height, 0)
            housing.box(unit, size: [0.74, 1.62, 0.30], bevel: 0.05, base: true)
            var lit = RaceKitMesh()
            for row in 0..<3 {
                let y = (1 - Float(row)) * 0.49
                let eye = unit.moved(0, y, 0.152)
                func disc(_ mesh: inout RaceKitMesh, _ radius: Float, _ lift: Float) {
                    let middle = mesh.vertex(eye.point(0, 0, lift), eye.forward, [0.5, 0.5])
                    for side in 0...18 {
                        let angle = Float(side) / 18 * 2 * .pi
                        mesh.vertex(eye.point(cos(angle) * radius, sin(angle) * radius, lift), eye.forward, [0.5 + cos(angle) / 2, 0.5 + sin(angle) / 2])
                        if side > 0 { mesh.triangle(middle, middle + UInt32(side), middle + UInt32(side) + 1) }
                    }
                }
                disc(&off, 0.19, 0.004)
                if row < 2 { disc(&lit, 0.19, 0.012) } else { disc(&greens, 0.19, 0.012) }
                for step in 0..<9 {
                    let a = Float(step) / 9 * .pi, b = Float(step + 1) / 9 * .pi
                    let p = eye.point(cos(a) * 0.215, sin(a) * 0.215, 0), q = eye.point(cos(b) * 0.215, sin(b) * 0.215, 0), out = eye.forward * 0.17
                    housing.quad(p, p + out, q + out, q)
                    housing.quad(q, q + out, p + out, p)
                }
            }
            lamps.append(lit)
        }
        func attach(_ mesh: RaceKitMesh, _ name: String, _ material: any RealityKit.Material) throws -> ModelEntity {
            let entity = ModelEntity(mesh: try mesh.resource(name: name), materials: [material])
            entity.name = name
            root.addChild(entity)
            return entity
        }
        _ = try attach(housing, "lights.housing", dark)
        _ = try attach(off, "lights.off", RaceSurfaces.solid(UIColor(white: 0.10, alpha: 1), roughness: 0.18, clearcoat: 1))
        func lens(_ color: UIColor, _ intensity: Float) -> PhysicallyBasedMaterial {
            var material = RaceSurfaces.light(color, intensity: intensity)
            material.baseColor = .init(tint: .black)
            material.roughness = .init(floatLiteral: 1)
            material.specular = .init(floatLiteral: 0)
            return material
        }
        let hot = lens(UIColor(red: 0.95, green: 0, blue: 0, alpha: 1), 2)
        for (index, mesh) in lamps.enumerated() { red.append([try attach(mesh, "lights.red.\(index)", hot)]) }
        green = [try attach(greens, "lights.green", lens(UIColor(red: 0, green: 0.85, blue: 0.16, alpha: 1), 1.7))]
        set(red: 0, green: false)
    }

    func show(_ race: RaceSimulation) {
        if race.elapsed > 0 || race.countdown >= 3 {
            set(red: 0, green: race.elapsed > 0 && race.elapsed < 4)
        } else {
            showCountdown(race.countdown)
        }
    }

    func showCountdown(_ remaining: Double) {
        if remaining <= 0 { set(red: 0, green: true) } else { set(red: min(5, max(0, Int((3 - remaining).rounded(.down)) * 2 + 1)), green: false) }
    }

    private func set(red count: Int, green on: Bool) {
        if count != shownRed {
            shownRed = count
            for (index, column) in red.enumerated() { for lamp in column { lamp.isEnabled = index < count } }
        }
        if on != shownGreen {
            shownGreen = on
            for lamp in green { lamp.isEnabled = on }
        }
    }
}

extension RaceStage {
    func buildStart() throws {
        let outside = ground.outsideSign
        let gate = Entity()
        gate.name = "circuit.start"
        root.addChild(gate)
        try buildGantry(at: 9, side: outside, in: gate)
        paintGrid()
        for side in [-1.0, 1.0] { boards(from: -44, to: 72, side: side, offset: Self.railOffset + 0.150, base: 0.32, height: 0.52, lean: 0.058) }
        fence(from: -40, to: 68, side: outside, offset: 9.72, base: 0.0, height: 3.2)
        let crowdSide = outside
        for block in 0..<3 {
            let along = 12 + Double(block) * 19.5
            let frame = lane.frame(at: along), spot = frame.plan(crowdSide * 15.5)
            guard lane.locate(spot).distance > 14, lane.locate(frame.plan(crowdSide * 27)).distance > 12 else { continue }
            grandstand(at: spot, facing: facing(from: spot, toward: frame.position), base: Float(frame.height) - 0.1, width: 18.4, rows: 9, seed: 40 + block)
        }
        landmarks.insert("grandstand")
        pitBuilding(side: -outside)
        for index in 0..<7 {
            let along = -34 + Double(index) * 15
            let frame = lane.frame(at: along), spot = frame.plan(-outside * 10.1)
            flag(index.isMultiple(of: 2) ? .flagOrange : .flagDark, at: spot, yaw: Float(atan2(frame.forward.x, frame.forward.y)) + (outside > 0 ? .pi : 0) + 0.25, base: Float(frame.height) - 0.1)
        }
        buildDistanceBoards()
        roadPrint(.wordmark, along: 46, width: 12.4)
    }

    private func buildDistanceBoards() {
        for corner in lane.corners(tighterThan: 42) {
            for (gap, design) in [(100.0, RacePrint.mark100), (50, .mark50)] {
                let reach = track.theme == .alpine && Self.alpineGallery.contains(corner.from - gap) ? 9.42 : 10.1
                func beside(_ along: Double) -> SIMD2<Double> { lane.frame(at: along).plan(-corner.sign * reach) }
                let along = stride(from: corner.from - gap, through: corner.from - gap - 16, by: -2).first { spot in !signs.contains { simd_distance($0, beside(spot)) < 9 } } ?? corner.from - gap
                guard min(abs(along), track.length - along) > 90, abs(lane.frame(at: along).curvature) < 0.006 else { continue }
                let frame = lane.frame(at: along), spot = frame.plan(-corner.sign * reach)
                guard lane.locate(spot).distance > reach - 0.4 else { continue }
                let base = RaceFrame(origin: frame.point(-corner.sign * reach, 1.62), yaw: Float(atan2(frame.forward.x, frame.forward.y)) + .pi + Float(corner.sign) * -0.12)
                banner(design, on: base, width: 0.95, height: 0.95)
                signs.append(spot)
                draw(metalFinish(), along: along, reach: .distant) { mesh in
                    for x: Float in [-0.3, 0.3] { mesh.tube(base.point(x, -1.9, -0.05), base.point(x, 0.4, -0.05), radius: 0.03, sides: 5) }
                }
            }
        }
    }

    private func buildGantry(at along: Double, side: Double, in gate: Entity) throws {
        let centre = lane.frame(at: along), frame = centre.local()
        let metal = metalFinish(), dark = darkFinish()
        let leg: Float = 10.35, low: Float = 6.0, high: Float = 8.05, depth: Float = 1.15
        func lattice(_ mesh: inout RaceKitMesh, from: SIMD3<Float>, to: SIMD3<Float>, u: SIMD3<Float>, v: SIMD3<Float>, bays: Int, chord: Float) {
            let corners = [u * -0.5 - v * 0.5, u * 0.5 - v * 0.5, u * 0.5 + v * 0.5, u * -0.5 + v * 0.5]
            for corner in corners { mesh.tube(from + corner, to + corner, radius: chord, sides: 6) }
            for bay in 0..<bays {
                let a = from + (to - from) * Float(bay) / Float(bays), b = from + (to - from) * Float(bay + 1) / Float(bays)
                for index in 0..<4 {
                    let p = corners[index], q = corners[(index + 1) % 4]
                    mesh.tube(bay.isMultiple(of: 2) ? a + p : a + q, bay.isMultiple(of: 2) ? b + q : b + p, radius: chord * 0.55, sides: 4)
                    mesh.tube(a + p, a + q, radius: chord * 0.55, sides: 4)
                }
            }
        }
        draw(metal, along: along, reach: .always) { mesh in
            for x in [-leg, leg] {
                lattice(&mesh, from: frame.point(x, 0, 0), to: frame.point(x, high, 0), u: frame.right * 0.72, v: frame.forward * depth, bays: 8, chord: 0.055)
            }
            lattice(&mesh, from: frame.point(-leg, (low + high) / 2 + 0.1, 0), to: frame.point(leg, (low + high) / 2 + 0.1, 0), u: frame.up * (high - low), v: frame.forward * depth, bays: 18, chord: 0.055)
        }
        draw(dark, along: along, reach: .always) { mesh in
            for x in [-leg, leg] {
                mesh.box(frame.moved(x, 0.28, 0), size: [1.35, 0.75, 1.9], bevel: 0.05)
                mesh.box(frame.moved(x, high + 0.1, 0), size: [0.95, 0.12, depth + 0.24], bevel: 0.02, base: true)
            }
            mesh.box(frame.moved(0, 7.08, -depth / 2 - 0.10), size: [17.2, 1.86, 0.08], bevel: 0.02, base: true)
            mesh.box(frame.moved(0, 7.08, depth / 2 + 0.10), size: [17.2, 1.86, 0.08], bevel: 0.02, base: true)
            for x: Float in [-2.2, 2.2] { mesh.box(frame.moved(x, 5.95, -depth / 2 - 0.12), size: [0.08, 0.5, 0.08], base: true) }
        }
        let print = printFinish()
        draw(print, along: along, reach: .always) { mesh in
            for (z, turn) in [(-depth / 2 - 0.145, Float.pi), (depth / 2 + 0.145, 0)] {
                let face = frame.moved(0, 7.08, z).turned(turn), strip = RacePrint.stripDark.tile
                let half = RaceTile(low: strip.low, high: [(strip.low.x + strip.high.x) / 2, strip.high.y])
                mesh.panel(face, width: 14.4, height: 1.76, tile: half)
                let arrows = RacePrint.stripArrows.tile, part = RaceTile(low: arrows.low, high: [arrows.low.x + (arrows.high.x - arrows.low.x) * 0.0625, arrows.high.y])
                mesh.panel(face.moved(-7.9, 0, 0), width: 1.3, height: 1.76, tile: part)
                mesh.panel(face.moved(7.9, 0, 0), width: 1.3, height: 1.76, tile: part.mirrored)
            }
            for x in [-leg, leg] {
                let banner = frame.moved(x, 3.2, -depth / 2 - 0.10).turned(.pi)
                mesh.panel(banner, width: 0.95, height: 4.6, tile: x < 0 ? RacePrint.flagOrange.tile : RacePrint.flagDark.tile)
            }
        }
        let strip = finish("circuit.floodlights") { RaceSurfaces.light(UIColor(red: 1, green: 0.95, blue: 0.86, alpha: 1), intensity: atmosphere.night ? 6 : 2.2) }
        draw(strip, along: along, reach: .always) { mesh in
            for index in -4...4 { mesh.box(frame.moved(Float(index) * 1.9, low + 0.02, 0), size: [1.2, 0.05, 0.22], base: true) }
        }
        if atmosphere.night { for index in -2...2 { shade.glow(centre.plan(Double(index) * 3.4), radius: 8, strength: 0.45) } }
        let lights = try RaceGantry(frame: frame.moved(0, 5.0, -depth / 2 - 0.12).turned(.pi), height: 0)
        gate.addChild(lights.root)
        gantry = lights
        let yaw = Float(atan2(centre.forward.x, centre.forward.y))
        for x in [-10.35, 10.35] { shade.prism(centre.plan(x), size: SIMD2(1.0, 1.3), yaw: yaw, height: 8, strength: 0.8) }
        shade.prism(centre.position, size: SIMD2(17.2, 1.4), yaw: yaw, height: 8.0, base: 6.1, strength: 0.85)
    }

    private func paintGrid() {
        let ink = groundInk()
        func tile(_ print: RaceGroundPrint, _ left: Double, _ right: Double, _ near: Double, _ far: Double) {
            draw(ink, along: 1, reach: .distant) { mesh in
                let a = lane.frame(at: near), b = lane.frame(at: far)
                let p = a.point(left, 0.0335), q = b.point(left, 0.0335), r = b.point(right, 0.0335), s = a.point(right, 0.0335)
                mesh.quad(p, q, r, s, tile: print.cut(long: Float(right - left), wide: Float(far - near), seed: mesh.positions.count))
            }
        }
        for column in 0..<20 {
            for row in 0..<3 {
                let x = -7.0 + Double(column) * 0.7, z = RaceTrack.startLine - 1.05 + Double(row) * 0.7
                tile((column + row).isMultiple(of: 2) ? .white : .black, x, x + 0.7, z, z + 0.7)
            }
        }
        for slot in 0...track.rivals.count {
            let (z, x) = RaceTrack.gridSlot(slot)
            let left = x - RaceTrack.gridHalfWidth, right = x + RaceTrack.gridHalfWidth
            let rear = z - RaceTrack.gridHalfLength, front = z + RaceTrack.gridHalfLength
            tile(.white, left - 0.15, right + 0.15, front, front + 0.15)
            tile(.white, left - 0.15, left, rear, front)
            tile(.white, right, right + 0.15, rear, front)
            tile(.white, left - 0.15, x - 0.55, rear - 0.15, rear)
            tile(.orange, x - 0.55, x + 0.55, rear - 0.15, rear)
            tile(.white, x + 0.55, right + 0.15, rear - 0.15, rear)
        }
    }

    func grandstand(at spot: SIMD2<Double>, facing yaw: Float, base: Float, width: Float, rows: Int, roof: Bool = true, seed: Int = 1) {
        let frame = RaceFrame(origin: flat(spot, height: base), yaw: yaw)
        let concrete = concreteFinish(), metal = metalFinish(), dark = darkFinish()
        let rise: Float = 0.44, tread: Float = 0.88, front: Float = 1.35, deep = Float(rows) * tread
        let seat = finish("kit.seats") { RaceSurfaces.solid(UIColor(red: 0.80, green: 0.22, blue: 0.05, alpha: 1), roughness: 0.55) }
        let shell = finish("kit.shell") { RaceSurfaces.solid(UIColor(white: 0.82, alpha: 1), roughness: 0.6) }
        let reach = RaceReach.distant
        draw(concrete, at: spot, reach: reach) { mesh in
            for row in 0..<rows {
                let y = front + Float(row) * rise, z = -Float(row) * tread
                mesh.quad(frame.point(-width / 2, y - rise, z + 0.42), frame.point(width / 2, y - rise, z + 0.42), frame.point(width / 2, y, z + 0.42), frame.point(-width / 2, y, z + 0.42), tile: RaceTile(low: .zero, high: [width, rise]))
                mesh.quad(frame.point(-width / 2, y, z + 0.42), frame.point(width / 2, y, z + 0.42), frame.point(width / 2, y, z - tread + 0.42), frame.point(-width / 2, y, z - tread + 0.42), tile: RaceTile(low: .zero, high: [width, tread]))
            }
            mesh.box(frame.moved(0, front / 2 - 0.45, 0.42), size: [width, front, 0.2])
        }
        draw(pitFinish(), at: spot, reach: reach) { mesh in
            let top = front + Float(rows - 1) * rise + 0.9, sheet = RacePitPrint.cladding.tile
            for x in [-width / 2, width / 2] {
                let corners = [(Float(-0.6), Float(0.42)), (-0.6, 0.42 - deep), (top, 0.42 - deep), (front + 0.9, 0.42)].map { height, away -> (SIMD3<Float>, SIMD2<Float>) in
                    (frame.point(x, height, away), sheet.low + (sheet.high - sheet.low) * [(0.42 - away) / deep, (height + 0.6) / (top + 0.6)])
                }
                for (order, way) in [([0, 1, 2, 3], Float(-1)), ([1, 0, 3, 2], 1)] {
                    let slots = order.map { mesh.vertex(corners[$0].0, frame.right * way, corners[$0].1) }
                    mesh.triangle(slots[0], slots[1], slots[2])
                    mesh.triangle(slots[0], slots[2], slots[3])
                }
            }
        }
        for way: Float in [-1, 1] {
            banner(way > 0 ? .boardOrange : .boardDark, on: frame.moved(way * (width / 2 + 0.06), front + Float(rows) * rise * 0.36, -deep * 0.66).turned(way * .pi / 2), width: deep * 0.42, height: deep * 0.21, reach: reach)
        }
        draw(seat, at: spot, reach: .standard) { mesh in
            for row in 0..<rows {
                let y = front + Float(row) * rise, z = -Float(row) * tread
                mesh.box(frame.moved(0, y + 0.21, z - 0.16), size: [width - 0.5, 0.05, 0.36])
                mesh.box(frame.moved(0, y + 0.38, z - 0.36), size: [width - 0.5, 0.34, 0.04])
            }
        }
        crowd(on: frame.moved(0, front + 0.12, 0.02), width: width - 0.6, rows: rows, rise: rise, depth: tread, seed: seed, reach: .distant)
        draw(metal, at: spot, reach: reach) { mesh in
            let bays = 6
            for bay in 0...bays {
                let x = -width / 2 + width * Float(bay) / Float(bays)
                mesh.tube(frame.point(x, front, 0.52), frame.point(x, front + 1.0, 0.52), radius: 0.025, sides: 4)
            }
            for y: Float in [0.5, 1.0] { mesh.tube(frame.point(-width / 2, front + y, 0.52), frame.point(width / 2, front + y, 0.52), radius: 0.022, sides: 4) }
            guard roof else { return }
            let top = front + Float(rows) * rise + 2.7
            for bay in 0...3 {
                let x = -width / 2 + 0.3 + (width - 0.6) * Float(bay) / 3, back = 0.2 - deep
                mesh.tube(frame.point(x, -0.6, back), frame.point(x, top + 0.9, back), radius: 0.11, sides: 8)
                mesh.tube(frame.point(x, top + 0.9, back), frame.point(x, top + 1.25, 1.9), radius: 0.07, sides: 6)
                mesh.tube(frame.point(x, top - 0.4, back), frame.point(x, top + 1.1, -deep * 0.35), radius: 0.05, sides: 6)
                mesh.tube(frame.point(x, top + 0.9, back), frame.point(x, top + 0.1, back - 1.3), radius: 0.05, sides: 6)
            }
        }
        if roof {
            let top = front + Float(rows) * rise + 2.7
            draw(shell, at: spot, reach: reach) { mesh in
                let half = width / 2 + 0.35, back = -deep - 0.5
                mesh.patch(columns: 1, rows: 8) { column, row in
                    let t = Float(row) / 8
                    return (frame.point((Float(column) - 0.5) * 2 * half, top + 0.95 + sin(t * .pi * 0.75) * 0.5, 2.4 + (back - 2.4) * t), [Float(column), t])
                }
                mesh.patch(columns: 1, rows: 8) { column, row in
                    let t = Float(row) / 8
                    return (frame.point((0.5 - Float(column)) * 2 * half, top + 0.85 + sin(t * .pi * 0.75) * 0.5, 2.4 + (back - 2.4) * t), [Float(column), t])
                }
            }
            draw(dark, at: spot, reach: reach) { $0.box(frame.moved(0, top + 1.02, 2.42), size: [width + 0.72, 0.56, 0.10], bevel: 0.02, base: true) }
            draw(printFinish(), at: spot, reach: reach) { mesh in
                let strip = RacePrint.stripOrange.tile, tile = RaceTile(low: strip.low, high: [(strip.low.x + strip.high.x) / 2, strip.high.y])
                mesh.panel(frame.moved(-width / 4, top + 1.02, 2.475), width: 3.9, height: 0.48, tile: tile)
                mesh.panel(frame.moved(width / 4, top + 1.02, 2.475), width: 3.9, height: 0.48, tile: tile)
            }
        }
        let centre = frame.point(0, 0, -deep / 2)
        shade.prism(SIMD2(Double(centre.x), Double(centre.z)), size: SIMD2(Double(width), Double(deep) + (roof ? 3 : 0)), yaw: yaw, height: Double(front + Float(rows) * rise + (roof ? 3.6 : 0)))
        featureCount += 1
    }

    private func pitFinish() -> RaceFinish {
        finish("kit.pit") {
            var material = RaceSurfaces.printed(RacePitPrint.sheet, roughness: 0.72)
            material.specular = .init(floatLiteral: 0.15)
            if let glow = RacePitPrint.lamps { material.emissiveColor = .init(texture: .init(glow, sampler: RaceSurfaces.tiling)) }
            material.emissiveIntensity = atmosphere.night ? 2.2 : 0.9
            return material
        }
    }

    private func glazingFinish() -> RaceFinish {
        finish("kit.glass") {
            var material = RaceSurfaces.printed(RacePitPrint.sheet, roughness: 0.48)
            material.specular = .init(floatLiteral: 0.14)
            if let glow = RacePitPrint.lamps { material.emissiveColor = .init(texture: .init(glow, sampler: RaceSurfaces.tiling)) }
            material.emissiveIntensity = atmosphere.night ? 1.5 : 0.35
            return material
        }
    }

    private func pitBuilding(side: Double) {
        let bays = (0..<7).compactMap { bay -> (index: Int, along: Double, spot: SIMD2<Double>, base: RaceFrame)? in
            let along = -30 + Double(bay) * 12.4, frame = lane.frame(at: along), spot = frame.plan(side * 21)
            guard lane.locate(spot).distance > 19, lane.locate(frame.plan(side * 30)).distance > 14 else { return nil }
            return (bay, along, spot, RaceFrame(origin: flat(spot, height: Float(frame.height) - 0.12), yaw: facing(from: spot, toward: frame.position)))
        }
        for bay in bays {
            shade.prism(bay.spot + SIMD2(Double(bay.base.forward.x), Double(bay.base.forward.z)) * -3, size: SIMD2(12.4, 10), yaw: Float(atan2(bay.base.forward.x, bay.base.forward.z)), height: 7.6)
            guard style.pits else { continue }
            pitBay(bay.base, at: bay.spot, index: bay.index)
            let across = bay.base.right * 6.2
            for way: Float in [-1, 1] where !bays.contains(where: { simd_distance($0.base.origin, bay.base.origin + across * 2 * way) < 5 }) { pitGable(bay.base, way: way, at: bay.spot) }
        }
        if let first = bays.first, let last = bays.last, [.alpine, .desert].contains(track.theme) {
            pits = (first.along - 12, last.along + 12, side)
            for index in 0..<7 { pitGear(along: first.along - 3 + Double(index) * 13, side: side, seed: index) }
        }
        featureCount += 1
    }

    private func pitBay(_ base: RaceFrame, at spot: SIMD2<Double>, index: Int) {
        let shell = finish("kit.shell") { RaceSurfaces.solid(UIColor(white: 0.82, alpha: 1), roughness: 0.6) }
        let trim = finish("kit.shell.trim") { RaceSurfaces.solid(UIColor(red: 0.30, green: 0.315, blue: 0.34, alpha: 1), roughness: 0.7) }
        let open = index % 3 != 1
        draw(trim, at: spot, reach: .distant) { mesh in
            mesh.box(base.moved(0, 3.85, -3), size: [12.4, 0.5, 9.4], base: true)
            mesh.box(base.moved(-2.6, 7.86, -3.2), size: [2.2, 0.62, 1.5], bevel: 0.05)
            mesh.box(base.moved(2.9, 7.80, -4.6), size: [1.2, 0.50, 1.2], bevel: 0.05)
        }
        draw(shell, at: spot, reach: .distant) { $0.box(base.moved(0, 7.35, -2.8), size: [12.4, 0.42, 10.6], base: true) }
        draw(pitFinish(), at: spot, reach: .distant) { mesh in
            func sheet(_ frame: RaceFrame, _ low: SIMD2<Float>, _ high: SIMD2<Float>, _ print: RacePitPrint) {
                mesh.quad(frame.point(low.x, low.y, 0), frame.point(high.x, low.y, 0), frame.point(high.x, high.y, 0), frame.point(low.x, high.y, 0), tile: print.tile)
            }
            let front = base.moved(0, 0, -0.42)
            sheet(front, [-6.2, 0], [-2.35, 3.6], index.isMultiple(of: 2) ? .doorway : .vents)
            sheet(front, [2.75, 0], [6.2, 3.6], index.isMultiple(of: 2) ? .vents : .doorway)
            if open {
                let deep: Float = 4.4, back = base.moved(0, 0, -0.42 - deep)
                sheet(back, [-2.35, 0.03], [2.75, 3.5], .workshop)
                let left = base.point(-2.35, 0.03, -0.42), right = base.point(2.75, 0.03, -0.42), up = base.up * 3.47, inward = base.forward * -deep
                mesh.quad(left, left + inward, left + inward + up, left + up, tile: RacePitPrint.flank.tile)
                mesh.quad(right + inward, right, right + up, right + inward + up, tile: RacePitPrint.flank.tile.mirrored)
                mesh.quad(left, right, right + inward, left + inward, tile: RacePitPrint.floor.tile)
                mesh.quad(left + up + inward, right + up + inward, right + up, left + up, tile: RacePitPrint.ceiling.tile)
            } else {
                sheet(base.moved(0, 0, -0.52), [-2.35, 0], [2.75, 3.5], .shutter)
            }
            sheet(base.moved(0, 0, -7.5).turned(.pi), [-6.2, 0], [6.2, 7.1], .cladding)
            for (x, z, turn, wide) in [(Float(-6.0), Float(1.30), Float(0), Float(0.5)), (-5.75, 0.44, .pi / 2, 1.72), (-6.25, 0.44, -.pi / 2, 1.72)] {
                mesh.panel(base.moved(x, 1.8, z).turned(turn), width: wide, height: 3.7, tile: RacePitPrint.pillar.tile)
            }
            let plate = base.moved(-6.0, 2.75, 1.305), number = RacePitPrint.number(index + 1)
            mesh.quad(plate.point(-0.24, -0.24, 0), plate.point(0.24, -0.24, 0), plate.point(0.24, 0.24, 0), plate.point(-0.24, 0.24, 0), tile: number)
        }
        draw(glazingFinish(), at: spot, reach: .distant) { mesh in
            let tile = RacePitPrint.lounge.tile, window = base.moved(0, 5.6, 0.6)
            mesh.panel(window, width: 12.3, height: 3.1, tile: index.isMultiple(of: 2) ? tile : tile.mirrored)
        }
        draw(darkFinish(), at: spot, reach: .distant) { mesh in
            mesh.box(base.moved(0.2, 3.52, -0.36), size: [5.3, 0.24, 0.30], base: true)
            for x: Float in [-2.40, 2.80] { mesh.box(base.moved(x, 1.75, -0.38), size: [0.12, 3.5, 0.22]) }
            for x: Float in [-6.15, -3.1, 0, 3.1] { mesh.box(base.moved(x, 5.6, 0.62), size: [0.09, 3.1, 0.08]) }
            mesh.box(base.moved(0, 4.75, 1.5), size: [12.4, 0.05, 0.05])
        }
        draw(metalFinish(), at: spot, reach: .standard) { mesh in
            mesh.tube(base.point(-6.2, 4.95, 1.55), base.point(6.2, 4.95, 1.55), radius: 0.03, sides: 5)
            for x: Float in [-6, -4.5, -3, -1.5, 0, 1.5, 3, 4.5, 6] { mesh.tube(base.point(x, 4.1, 1.55), base.point(x, 4.95, 1.55), radius: 0.02, sides: 4) }
        }
        banner(index.isMultiple(of: 2) ? .stripDark : .stripOrange, on: base.moved(0, 7.35, 2.55), width: 6.6, height: 0.41)
    }

    private func pitGable(_ base: RaceFrame, way: Float, at spot: SIMD2<Double>) {
        let end = base.moved(way * 6.21, 0, -2.75).turned(way * .pi / 2)
        draw(pitFinish(), at: spot, reach: .distant) { $0.panel(end.moved(0, 3.6, 0), width: 9.5, height: 7.2, tile: RacePitPrint.cladding.tile) }
        banner(.boardOrange, on: end.moved(0, 5.55, 0.06), width: 4.4, height: 2.2)
    }

    func layPitLane() {
        guard let (from, to, side) = pits else { return }
        let skin = finish("kit.apron", layered: true, worldTiled: 0.3) {
            let slab = RaceRoadStyle.Layer(texture: "ground_concrete_diff.jpg", relief: "ground_concrete_norm.jpg", tint: [0.62, 0.62, 0.62], scale: 0.3)
            return groundMaterial(base: slab, verge: slab, accent: slab, dry: [1.12, 1.10, 1.06])
        }
        run(skin, from: from, to: to, step: 4, reach: .distant) { mesh, frames in
            let edges: [(Double, Float)] = [(9.72, -0.05), (15.6, -0.05), (21.5, -0.07)]
            mesh.patch(columns: side > 0 ? frames.count - 1 : edges.count - 1, rows: side > 0 ? edges.count - 1 : frames.count - 1) { column, row in
                let frame = frames[side > 0 ? column : row], edge = edges[side > 0 ? row : column], point = frame.point(side * edge.0, edge.1)
                return (point, [point.x, point.z])
            }
        }
        run(pitFinish(), from: from, to: to, step: 4, reach: .distant) { mesh, frames in
            for (inner, outer, print) in [(12.3, 12.46, RacePitPrint.white), (17.6, 17.7, .orange)] {
                for (a, b) in zip(frames, frames.dropFirst()) {
                    let p = a.point(side * inner, -0.032), q = b.point(side * inner, -0.032), r = b.point(side * outer, -0.032), s = a.point(side * outer, -0.032)
                    if side > 0 { mesh.quad(p, q, r, s, tile: print.tile) } else { mesh.quad(s, r, q, p, tile: print.tile) }
                }
            }
        }
    }

    private func pitGear(along: Double, side: Double, seed: Int) {
        let frame = lane.frame(at: along).local(side * (18.6 + Double(seed % 2) * 0.5), -0.06), spot = SIMD2(Double(frame.origin.x), Double(frame.origin.z))
        let rubber = finish("circuit.tyres") { RaceSurfaces.solid(UIColor(white: 0.045, alpha: 1), roughness: 0.82) }
        draw(rubber, at: spot, reach: .close) { mesh in
            for stack in 0..<(1 + seed % 3) {
                for level in 0..<4 { mesh.lathe(frame.moved(0, Float(level) * 0.26, Float(stack) * 0.74), profile: [[0.17, 0.02], [0.30, 0], [0.34, 0.13], [0.30, 0.25], [0.17, 0.24]], sides: 12) }
            }
        }
        let chest = frame.moved(0, 0, -1.3)
        draw(finish(seed % 2 == 0 ? "kit.seats" : "kit.dark") { RaceSurfaces.solid(UIColor(red: 0.80, green: 0.22, blue: 0.05, alpha: 1), roughness: 0.55) }, at: spot, reach: .close) { $0.box(chest.moved(0, 0.58, 0), size: [0.52, 0.86, 0.94], bevel: 0.03, base: true) }
        draw(metalFinish(), at: spot, reach: .close) { mesh in
            for row in 0..<4 { mesh.box(chest.moved(Float(-side) * 0.27, 0.30 + Float(row) * 0.19, 0), size: [0.03, 0.03, 0.74], base: true) }
            mesh.box(chest.moved(0, 1.03, 0), size: [0.54, 0.04, 0.96], base: true)
            for z: Float in [-0.38, 0.38] { mesh.box(chest.moved(0, 0.07, z), size: [0.40, 0.14, 0.10]) }
        }
        shade.contact(spot, radius: 1.5, strength: 0.5)
    }
}

enum RacePitPrint {
    case shutter, workshop, doorway, vents, cladding, lounge, flank, floor, ceiling, white, orange, pillar

    private var area: CGRect {
        switch self {
        case .shutter: return CGRect(x: 0, y: 0, width: 640, height: 440)
        case .workshop: return CGRect(x: 640, y: 0, width: 640, height: 440)
        case .doorway: return CGRect(x: 1_280, y: 0, width: 384, height: 440)
        case .vents: return CGRect(x: 1_664, y: 0, width: 384, height: 440)
        case .lounge: return CGRect(x: 0, y: 440, width: 2_048, height: 330)
        case .cladding: return CGRect(x: 0, y: 770, width: 640, height: 254)
        case .flank: return CGRect(x: 640, y: 770, width: 300, height: 254)
        case .floor: return CGRect(x: 940, y: 770, width: 300, height: 254)
        case .ceiling: return CGRect(x: 1_240, y: 770, width: 300, height: 254)
        case .white: return CGRect(x: 1_540, y: 770, width: 40, height: 254)
        case .orange: return CGRect(x: 1_580, y: 770, width: 40, height: 254)
        case .pillar: return CGRect(x: 1_660, y: 0, width: 4, height: 440)
        }
    }

    private static func tile(_ area: CGRect) -> RaceTile {
        let r = area.insetBy(dx: 2, dy: 2)
        return RaceTile(low: [Float(r.minX) / 2_048, 1 - Float(r.maxY) / 1_024], high: [Float(r.maxX) / 2_048, 1 - Float(r.minY) / 1_024])
    }

    var tile: RaceTile { Self.tile(area) }

    static func number(_ index: Int) -> RaceTile { tile(CGRect(x: 1_620 + (index - 1) % 4 * 104, y: 770 + (index - 1) / 4 * 104, width: 104, height: 104)) }

    private static let ink = UIColor(red: 0.045, green: 0.05, blue: 0.065, alpha: 1), flame = UIColor(red: 0.92, green: 0.29, blue: 0.06, alpha: 1)

    private static func lit(_ cg: CGContext) {
        let shop = workshop.area, roof = ceiling.area, bar = lounge.area
        UIColor(red: 1, green: 0.96, blue: 0.88, alpha: 1).setFill()
        for x in [150.0, 390] { cg.fill(CGRect(x: shop.minX + x, y: 14, width: 110, height: 7)) }
        for row in [70.0, 170] { for x in [40.0, 180] { cg.fill(CGRect(x: roof.minX + x, y: roof.minY + row, width: 80, height: 12)) } }
        for index in 0..<9 { cg.fill(CGRect(x: 60 + CGFloat(index) * 226, y: bar.minY + 26 + CGFloat(index % 2) * 9, width: 120, height: 5)) }
        UIColor(red: 0.30, green: 0.72, blue: 1, alpha: 1).setFill()
        for (x, y) in [(262.0, 118.0), (330, 118)] { cg.fill(CGRect(x: shop.minX + x, y: y, width: 56, height: 34)) }
        for x in [300.0, 1_180, 1_700] { cg.fill(CGRect(x: x, y: bar.minY + 74, width: 74, height: 42)) }
        UIColor(red: 0.95, green: 0.62, blue: 0.36, alpha: 0.10).setFill()
        for index in 0..<8 where index % 3 != 1 { cg.fill(CGRect(x: CGFloat(index) * 256 + 6, y: bar.minY + 34, width: 244, height: 150)) }
    }

    @MainActor static let lamps: TextureResource? = RaceTextures.draw("kit.pit.lamps", width: 2_048, height: 1_024) { cg, bounds in
        UIColor.black.setFill()
        cg.fill(bounds)
        lit(cg)
    }

    @MainActor static let sheet: TextureResource? = RaceTextures.draw("kit.pit", width: 2_048, height: 1_024) { cg, bounds in
        var dice = RaceDice(314)
        func fill(_ rect: CGRect, _ color: UIColor) {
            color.setFill()
            cg.fill(rect)
        }
        func fade(_ rect: CGRect, _ from: UIColor, _ to: UIColor) {
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [from.cgColor, to.cgColor] as CFArray, locations: [0, 1]) else { return }
            cg.saveGState()
            cg.clip(to: rect)
            cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: rect.minY), end: CGPoint(x: 0, y: rect.maxY), options: [])
            cg.restoreGState()
        }
        func grime(_ rect: CGRect, _ count: Int) {
            cg.saveGState()
            cg.clip(to: rect)
            for _ in 0..<count {
                let x = dice.roll(rect.minX, rect.maxX), long = dice.roll(20, rect.height * 0.7)
                fade(CGRect(x: x, y: rect.minY + dice.roll(0, rect.height * 0.3), width: dice.roll(1.5, 9), height: long), UIColor(white: 0.12, alpha: dice.roll(0.03, 0.12)), UIColor(white: 0.12, alpha: 0))
            }
            fade(CGRect(x: rect.minX, y: rect.maxY - rect.height * 0.22, width: rect.width, height: rect.height * 0.22), UIColor(red: 0.20, green: 0.17, blue: 0.14, alpha: 0), UIColor(red: 0.20, green: 0.17, blue: 0.14, alpha: 0.42))
            cg.restoreGState()
        }
        func seams(_ rect: CGRect, _ pitch: CGFloat) {
            for x in stride(from: rect.minX + pitch, to: rect.maxX, by: pitch) {
                fill(CGRect(x: x, y: rect.minY, width: 2, height: rect.height), UIColor(white: 0.16, alpha: 0.55))
                fill(CGRect(x: x + 2, y: rect.minY, width: 2, height: rect.height), UIColor(white: 1, alpha: 0.16))
            }
        }
        fill(bounds, UIColor(white: 0.4, alpha: 1))

        let gate = shutter.area
        for y in stride(from: CGFloat(0), to: gate.height, by: 14.6) { fade(CGRect(x: 0, y: y, width: gate.width, height: 14.6), UIColor(red: 0.47, green: 0.49, blue: 0.52, alpha: 1), UIColor(red: 0.24, green: 0.25, blue: 0.27, alpha: 1)) }
        fill(CGRect(x: 0, y: 300, width: gate.width, height: 34), flame.withAlphaComponent(0.9))
        RaceTextures.write("YUNXIN DRIFT", in: CGRect(x: 90, y: 118, width: 460, height: 110), size: 78, color: UIColor(white: 0.88, alpha: 0.9), on: cg)
        fill(CGRect(x: 0, y: 424, width: gate.width, height: 16), UIColor(white: 0.07, alpha: 1))
        fade(CGRect(x: 0, y: 0, width: gate.width, height: 70), UIColor(white: 0, alpha: 0.62), UIColor(white: 0, alpha: 0))
        grime(gate, 40)

        let shop = workshop.area
        fade(shop, UIColor(red: 0.30, green: 0.31, blue: 0.33, alpha: 1), UIColor(red: 0.17, green: 0.175, blue: 0.19, alpha: 1))
        fill(CGRect(x: shop.minX, y: 238, width: shop.width, height: 12), flame.withAlphaComponent(0.85))
        fill(CGRect(x: shop.minX, y: 250, width: shop.width, height: 190), UIColor(red: 0.085, green: 0.09, blue: 0.105, alpha: 1))
        RaceTextures.write("YUNXIN", in: CGRect(x: shop.minX + 400, y: 60, width: 220, height: 80), size: 58, color: UIColor(white: 0.62, alpha: 1), on: cg)
        for row in 0..<2 {
            let y = CGFloat(70 + row * 84)
            fill(CGRect(x: shop.minX + 16, y: y + 62, width: 208, height: 6), UIColor(white: 0.32, alpha: 1))
            for index in 0..<4 {
                let disc = CGRect(x: shop.minX + 20 + CGFloat(index) * 51, y: y + 14, width: 48, height: 48)
                fill(disc.insetBy(dx: 30, dy: 30), .clear)
                UIColor(white: 0.035, alpha: 1).setFill()
                cg.fillEllipse(in: disc)
                UIColor(white: 0.30, alpha: 1).setFill()
                cg.fillEllipse(in: disc.insetBy(dx: 13, dy: 13))
                UIColor(white: 0.10, alpha: 1).setFill()
                cg.fillEllipse(in: disc.insetBy(dx: 20, dy: 20))
            }
        }
        for (x, width, tone) in [(22.0, 130.0, flame), (160, 96, UIColor(red: 0.16, green: 0.18, blue: 0.21, alpha: 1)), (268, 150, flame), (430, 90, UIColor(red: 0.16, green: 0.18, blue: 0.21, alpha: 1)), (530, 94, UIColor(red: 0.42, green: 0.44, blue: 0.47, alpha: 1))] {
            let box = CGRect(x: shop.minX + x, y: 300, width: width, height: 118)
            fade(box, tone.withAlphaComponent(0.75), tone.withAlphaComponent(0.38))
            for drawer in 0..<5 {
                fill(CGRect(x: box.minX + 6, y: box.minY + 10 + CGFloat(drawer) * 21, width: box.width - 12, height: 2.5), UIColor(white: 0.02, alpha: 0.75))
                fill(CGRect(x: box.midX - 15, y: box.minY + 15 + CGFloat(drawer) * 21, width: 30, height: 3), UIColor(white: 0.68, alpha: 0.8))
            }
            fill(CGRect(x: box.minX - 3, y: box.minY - 6, width: box.width + 6, height: 7), UIColor(white: 0.36, alpha: 1))
        }
        fade(CGRect(x: shop.minX, y: 380, width: shop.width, height: 60), UIColor(white: 0, alpha: 0), UIColor(white: 0, alpha: 0.7))

        for (cell, door) in [(doorway.area, true), (vents.area, false)] {
            fade(cell, UIColor(red: 0.50, green: 0.515, blue: 0.53, alpha: 1), UIColor(red: 0.66, green: 0.67, blue: 0.68, alpha: 1))
            seams(cell, 96)
            fill(CGRect(x: cell.minX, y: 318, width: cell.width, height: 12), flame.withAlphaComponent(0.88))
            fill(CGRect(x: cell.minX, y: 330, width: cell.width, height: 110), UIColor(red: 0.19, green: 0.20, blue: 0.225, alpha: 1))
            if door {
                let leaf = CGRect(x: cell.minX + 128, y: 170, width: 118, height: 262)
                fill(leaf.insetBy(dx: -8, dy: -8), UIColor(white: 0.10, alpha: 1))
                fade(leaf, UIColor(red: 0.22, green: 0.24, blue: 0.27, alpha: 1), UIColor(red: 0.29, green: 0.31, blue: 0.34, alpha: 1))
                fade(CGRect(x: leaf.minX + 26, y: 194, width: 66, height: 92), UIColor(red: 0.10, green: 0.14, blue: 0.18, alpha: 1), UIColor(red: 0.30, green: 0.36, blue: 0.40, alpha: 1))
                fill(CGRect(x: leaf.maxX - 20, y: 312, width: 8, height: 26), UIColor(white: 0.75, alpha: 1))
                fill(CGRect(x: leaf.minX, y: 122, width: 118, height: 30), ink)
                RaceTextures.write("YUNXIN", in: CGRect(x: leaf.minX + 6, y: 124, width: 106, height: 26), size: 22, color: UIColor(white: 0.85, alpha: 1), on: cg)
            } else {
                for column in 0..<2 {
                    let grille = CGRect(x: cell.minX + 54 + CGFloat(column) * 150, y: 96, width: 124, height: 150)
                    fill(grille.insetBy(dx: -6, dy: -6), UIColor(white: 0.24, alpha: 1))
                    for y in stride(from: grille.minY, to: grille.maxY, by: 12.5) { fade(CGRect(x: grille.minX, y: y, width: grille.width, height: 12.5), UIColor(white: 0.42, alpha: 1), UIColor(white: 0.05, alpha: 1)) }
                }
                fill(CGRect(x: cell.minX + 170, y: 346, width: 30, height: 66), UIColor(red: 0.62, green: 0.05, blue: 0.03, alpha: 1))
                fill(CGRect(x: cell.minX + 178, y: 338, width: 14, height: 10), UIColor(white: 0.06, alpha: 1))
            }
            fade(CGRect(x: cell.minX, y: 0, width: cell.width, height: 96), UIColor(white: 0, alpha: 0.58), UIColor(white: 0, alpha: 0))
            grime(cell, 26)
        }

        let bar = lounge.area
        fade(bar, UIColor(red: 0.060, green: 0.085, blue: 0.11, alpha: 1), UIColor(red: 0.16, green: 0.20, blue: 0.235, alpha: 1))
        fill(CGRect(x: 0, y: bar.maxY - 96, width: 2_048, height: 96), UIColor(red: 0.07, green: 0.08, blue: 0.095, alpha: 1))
        for index in 0..<8 where index % 3 != 1 { fade(CGRect(x: CGFloat(index) * 256 + 6, y: bar.minY + 34, width: 244, height: 150), UIColor(red: 0.27, green: 0.215, blue: 0.17, alpha: 1), UIColor(red: 0.13, green: 0.115, blue: 0.105, alpha: 1)) }
        for index in 0..<44 {
            let x = dice.roll(20, 2_010), tall = dice.roll(128, 168), foot = bar.maxY - 26, tone = UIColor(red: dice.roll(0.02, 0.22), green: dice.roll(0.02, 0.12), blue: dice.roll(0.03, 0.14), alpha: 0.95)
            tone.setFill()
            cg.addPath(UIBezierPath(roundedRect: CGRect(x: x, y: foot - tall * 0.80, width: 44, height: tall * 0.80), cornerRadius: 15).cgPath)
            cg.fillPath()
            UIColor(red: 0.30, green: 0.20, blue: 0.15, alpha: 1).setFill()
            cg.fillEllipse(in: CGRect(x: x + 11, y: foot - tall, width: 22, height: 27))
            if index % 3 == 0 { fill(CGRect(x: x - 46, y: foot - 64, width: 70, height: 6), UIColor(white: 0.34, alpha: 1)) }
        }
        for index in 0..<8 where index % 3 == 1 {
            let blind = CGRect(x: CGFloat(index) * 256 + 8, y: bar.minY, width: 240, height: CGFloat(90 + index * 13 % 70))
            for y in stride(from: blind.minY, to: blind.maxY, by: 8) { fade(CGRect(x: blind.minX, y: y, width: blind.width, height: 8), UIColor(white: 0.62, alpha: 1), UIColor(white: 0.36, alpha: 1)) }
        }
        for index in 0..<8 { fill(CGRect(x: CGFloat(index) * 256 - 3, y: bar.minY, width: 6, height: bar.height), UIColor(white: 0.03, alpha: 1)) }
        fade(CGRect(x: 0, y: bar.minY, width: 2_048, height: 40), UIColor(white: 0, alpha: 0.7), UIColor(white: 0, alpha: 0))

        let wall = cladding.area
        fade(wall, UIColor(red: 0.44, green: 0.455, blue: 0.47, alpha: 1), UIColor(red: 0.50, green: 0.51, blue: 0.525, alpha: 1))
        seams(wall, 40)
        for y in [126.0, 134] { fill(CGRect(x: 0, y: wall.minY + y, width: wall.width, height: y > 130 ? 2 : 6), UIColor(white: 0.26, alpha: 0.7)) }
        fill(CGRect(x: 0, y: wall.maxY - 34, width: wall.width, height: 34), UIColor(red: 0.24, green: 0.25, blue: 0.27, alpha: 1))
        grime(wall, 46)
        let flat = flank.area
        fade(flat, UIColor(red: 0.13, green: 0.135, blue: 0.145, alpha: 1), UIColor(red: 0.10, green: 0.105, blue: 0.115, alpha: 1))
        fill(CGRect(x: flat.minX, y: flat.minY + 140, width: flat.width, height: 8), flame.withAlphaComponent(0.6))
        fill(CGRect(x: flat.minX, y: flat.minY + 148, width: flat.width, height: 106), UIColor(red: 0.05, green: 0.055, blue: 0.065, alpha: 1))
        fade(floor.area, UIColor(red: 0.11, green: 0.115, blue: 0.12, alpha: 1), UIColor(red: 0.24, green: 0.245, blue: 0.25, alpha: 1))
        for x in stride(from: floor.area.minX, to: floor.area.maxX, by: 75) { fill(CGRect(x: x, y: floor.area.minY, width: 2, height: floor.area.height), UIColor(white: 0.04, alpha: 0.6)) }
        fill(ceiling.area, UIColor(red: 0.055, green: 0.058, blue: 0.065, alpha: 1))
        for (cell, tone) in [(white.area, UIColor(white: 0.80, alpha: 1)), (orange.area, flame)] {
            fill(cell, tone)
            for _ in 0..<240 { fill(CGRect(x: dice.roll(cell.minX, cell.maxX - 3), y: dice.roll(cell.minY, cell.maxY - 3), width: dice.roll(1, 4), height: dice.roll(1, 4)), UIColor(white: 0.3, alpha: dice.roll(0.1, 0.6))) }
        }
        for index in 1...8 {
            let plate = CGRect(x: 1_620 + (index - 1) % 4 * 104, y: 770 + (index - 1) / 4 * 104, width: 104, height: 104)
            fill(plate, flame)
            RaceTextures.write("\(index)", in: plate.insetBy(dx: 8, dy: 4), size: 84, color: UIColor(white: 0.95, alpha: 1), slant: 0.12, on: cg)
        }
        lit(cg)
    }
}
