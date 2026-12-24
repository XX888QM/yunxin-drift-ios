import RealityKit
import UIKit
import simd

extension RaceAtmosphere {
    static var harbor: RaceAtmosphere {
        var value = RaceAtmosphere(environment: "harbor_dusk", sky: UIColor(red: 0.30, green: 0.32, blue: 0.38, alpha: 1),
                                   sunIntensity: 920, sunColor: UIColor(red: 1, green: 0.64, blue: 0.37, alpha: 1))
        value.showsSkybox = false
        value.sunDirection = [0.9744, 0.1228, -0.2250]
        value.lightingExponent = -0.05
        value.waterLevel = -1.3
        value.night = true
        value.wetness = 0.62
        value.fog.color = [0.070, 0.088, 0.115]
        value.fog.sunColor = [0.86, 0.34, 0.16]
        value.fog.density = 0.0013
        value.fog.start = 25
        value.fog.heightFalloff = 0.016
        value.fog.baseHeight = 0
        value.fog.maximum = 0.82
        value.fog.sunSharpness = 9
        value.fog.sky = 0.10
        value.look.exposure = 1.26
        value.look.reflectionStrength = 0.82
        value.look.contrast = 1.10
        value.look.saturation = 1.10
        value.look.shadowTint = [0.88, 1.0, 1.10]
        value.look.highlightTint = [1.05, 1.0, 0.93]
        value.look.bloomThreshold = 0.72
        value.look.bloomKnee = 0.20
        value.look.bloomStrength = 0.75
        value.look.headlights = 0.55
        value.look.sunGlow = 1.3
        value.look.flare = 0.7
        value.look.vignette = 0.26
        return value
    }
}

extension RaceStage {
    func makeHarbor(_ track: RaceTrack, ground: RaceTerrain) throws {
        let yard = RaceDockyard(stage: self)
        yard.quay()
        yard.skyline()
        mainQuay(yard)
        sunsetQuay(yard)
        eastSheds(yard)
        canyon(yard)
        hairpin(yard)
        brickRow(yard)
        shipBerth(yard)
        southQuay(yard)
        silosAndLoader(yard)
        westYard(yard)
        fillYard(yard)
        streetLamps(yard)
        stands(yard)
        bay(yard)
        apron(yard)
        try yard.finish()
        yard.haze()
        try yard.sea()
        try yard.dome()
        landmarks.insert("harbor.cranes")
    }

    private func onLane(_ along: Double, _ lateral: Double, turn: Float = 0) -> RaceFrame {
        let spot = lane.frame(at: along).local(lateral)
        return RaceFrame(origin: onGround(SIMD2(Double(spot.origin.x), Double(spot.origin.z)), ground, height: 0), right: spot.right, forward: spot.forward).turned(turn)
    }

    private func mainQuay(_ yard: RaceDockyard) {
        yard.ship(RaceFrame(origin: [-78, -1.3, -195.5], yaw: -.pi / 2), length: 252, beam: 40, bays: 15, tiers: 4...6, seed: 11, houseAt: 0.16, funnelAt: -0.30, name: [209, 238, 4.3, 10.8], teal: true)
        for (index, (x, trolley, load)) in [(Float(-138), Float(0.72), Int?(8)), (-112, 0.40, 7), (18, 0.62, 3)].enumerated() {
            yard.shoreCrane(RaceFrame(origin: [x, -0.3, -147.7], yaw: .pi), gauge: 39.6, trolley: trolley, load: load, number: [1, 2, 4][index])
        }
        yard.shoreCrane(RaceFrame(origin: [-15, -0.3, -147.7], yaw: .pi), gauge: 39.6, back: 16, load: nil, paint: .blue, boomUp: true, legs: 8, number: 3)
        yard.searchlight(yard.frame(-66, -169.6), phase: 0.1)
        yard.searchlight(yard.frame(37, -169.6), phase: 0.62)
        yard.tractor(onLane(139, -14.2), livery: 5)
        for (index, x) in [Float(-146), -142.4, -138.8, -131.6].enumerated() { yard.tractor(yard.frame(x, -108, yaw: index == 2 ? .pi : 0), livery: [6, nil, 1, 3][index], paint: [.white, .orange, .white, .blue][index], lights: false) }
        yard.stack(yard.frame(-172, -112, yaw: .pi / 2), rows: 3, bays: 1, tiers: 1...3, seed: 73)
        yard.pipes(yard.frame(-160, -119, yaw: 1.5), across: 5, paint: .yellow)
        yard.stack(yard.frame(4, -104, yaw: .pi / 2), rows: 5, bays: 5, tiers: 3...5, seed: 21)
        yard.mast(-20, -112, height: 32)
        yard.mast(38, -118, height: 32)
    }

    private func sunsetQuay(_ yard: RaceDockyard) {
        yard.pipeRack(along: 216, from: -11.8, to: 14.5)
        for (index, (x, z, r, h)) in [(Float(84), Float(-124), Float(8.5), Float(12)), (108, -130, 10, 14), (133, -129, 10, 14), (97, -101, 10, 15), (121, -104, 9, 11)].enumerated() { yard.tank(yard.frame(x, z, yaw: x), radius: r, height: h, number: index + 1, band: index.isMultiple(of: 2) ? .orange : .blue) }
        yard.tug(RaceFrame(origin: [92, -1.3, -199], yaw: .pi / 2 + 0.05), paint: .red)
        yard.tug(RaceFrame(origin: [121, -1.3, -199.5], yaw: .pi / 2 - 0.04), paint: .navy)
        yard.barge(RaceFrame(origin: [172, -1.3, -202], yaw: .pi / 2), length: 40, wide: 11, seed: 3)
        yard.jib(yard.frame(150, -181, yaw: 2.5), reachOut: 28, tilt: 0.75, paint: .yellow)
        yard.mole(from: [286, -250], to: [300, -96], wide: 5, seed: 6)
        yard.beaconTower(RaceFrame(origin: [300, 1.4, -92]))
        yard.stack(yard.frame(222, -166, yaw: 0.6), rows: 3, bays: 1, tiers: 1...2, seed: 71)
        yard.mast(214, -170, height: 28)
        for (index, along) in stride(from: 168.0, to: 280, by: 9).enumerated() where index % 4 != 1 { yard.reel(onLane(along, 13.5 + Double(index % 3) * 2.3, turn: Float(index) * 0.7), paint: [.dark, .orange, .blue][index % 3]) }
        yard.blocks(onLane(232, -12.4), count: 7)
        yard.blocks(onLane(178, -13.2), count: 5)
    }

    private func eastSheds(_ yard: RaceDockyard) {
        yard.shed(yard.frame(167.5, -92, yaw: .pi / 2), front: [.bayTruck, .bayRacks, .baySign, .baySpill, .bayRacks], depth: 30, seed: 4, open: [0: 0, 1: 1, 3: 2, 4: 3])
        for (along, lateral, kind) in [(330.0, -13.6, 0), (337, -14.6, 1), (352, -13.2, 2), (371, -14.4, 1), (386, -13.0, 3), (392, -14.2, 0)] {
            for step in 0..<3 { yard.pallet(onLane(along + Double(step) * 1.4, lateral - Double(step % 2) * 1.2, turn: Float(step) * 0.05), kind: kind + step) }
        }
        yard.forklift(onLane(345, -13.0, turn: 2.2))
        yard.forklift(onLane(378, -13.6, turn: -0.9), paint: .orange)
        yard.jib(yard.frame(222, -72, yaw: 1.2), reachOut: 27, tilt: 0.85)
        yard.barge(RaceFrame(origin: [243, -1.3, -98], yaw: 0), length: 44, wide: 12, seed: 8)
        yard.tug(RaceFrame(origin: [241, -1.3, -48], yaw: 0.05), paint: .green)
        yard.mast(214, -106, height: 28)
        yard.mast(213, -40, height: 28)
        yard.stack(yard.frame(217, -128, yaw: 0), rows: 2, bays: 1, tiers: 1...3, seed: 91)
        for index in 0..<5 { yard.reel(onLane(340 + Double(index) * 7, 13 + Double(index % 2) * 2, turn: Float(index)), paint: [.orange, .dark, .blue][index % 3]) }
        yard.stacker(onLane(396, 18, turn: 2.6), livery: 0)
    }

    private func wallOfBoxes(_ yard: RaceDockyard, from: Double, to: Double, lateral: Double, rows: Int, tiers: ClosedRange<Int>, seed: Int, skip: [ClosedRange<Double>] = []) {
        let side = lateral < 0 ? -1.0 : 1.0, wide = Double(rows) * 2.54, count = Int((to - from) / 12.9)
        for index in 0..<count {
            let along = from + (Double(index) + 0.5) * (to - from) / Double(count)
            if skip.contains(where: { $0.contains(along) }) { continue }
            let base = onLane(along, lateral + side * wide / 2)
            guard yard.clear(base, [Float(wide), 12.6], gap: 11.4), yard.bulk.isFree(base, [Float(wide), 12.0]) else { continue }
            yard.stack(base, rows: rows, bays: 1, tiers: tiers, seed: seed &* 97 &+ index)
            guard index % 2 == 0 else { continue }
            let wash = onLane(along, lateral - side * 1.1), cool = (index / 2 + seed).isMultiple(of: 2), up = SIMD3<Float>(0, 1, 0)
            yard.flood(wash.origin + up * 0.35, aim: wash.origin + up * 5 + wash.right * Float(side) * 2, size: 0.55, cool: cool)
            yard.lamp(wash.origin + up * 1.6 - wash.right * Float(side) * 1.0, reach: 13, power: 1.0, cool: cool)
            yard.beam(from: wash.origin + up * 0.4, to: wash.origin + up * 8 + wash.right * Float(side) * 0.7, radius: 2.6, strength: 0.34, cool: cool, top: 0.3)
        }
    }

    private func canyon(_ yard: RaceDockyard) {
        yard.yardCrane(onLane(482, 0), span: 25.6, height: 19, trolley: 0.22, load: 10, number: 5)
        wallOfBoxes(yard, from: 440, to: 512, lateral: -12.3, rows: 4, tiers: 3...5, seed: 5, skip: [473...491])
        wallOfBoxes(yard, from: 462, to: 510, lateral: 12.6, rows: 3, tiers: 1...4, seed: 6, skip: [473...491])
        wallOfBoxes(yard, from: 556, to: 640, lateral: -12.3, rows: 4, tiers: 3...5, seed: 7, skip: [578...592])
        yard.yardCrane(RaceFrame(origin: [20, -0.3, 4.75], yaw: .pi / 2), span: 60, height: 25, trolley: 0.62, load: 2, paint: .crane, rails: true, number: 6)
        for bay in 0..<7 {
            let x = -14 + Float(bay) * 12.8
            yard.stack(yard.frame(x, 4.75, yaw: .pi / 2), rows: 4, bays: 1, tiers: 2...5, seed: 300 + bay)
        }
        yard.mast(118, 0, height: 30)
        yard.stacker(onLane(446, 23, turn: 2.5), livery: 7)
    }

    private func hairpin(_ yard: RaceDockyard) {
        let wall = yard.frame(-68.5, 4.7)
        for bay in 0..<3 {
            for row in 0..<3 {
                for tier in 0..<3 where row == 2 || tier == 2 {
                    let livery = row == 2 ? [[5, 6, 13], [6, 13, 5], [13, 5, 6]][tier][bay] : 6
                    yard.crate(wall.moved((Float(row) - 1) * 2.54, Float(tier) * 2.605, (Float(bay) - 1) * 12.64), livery: livery, long: true, blank: true)
                }
            }
        }
        yard.block(wall, [7.7, 7.8, 38])
        let board = yard.frame(-66.2, 9.5, yaw: .pi / 2, rise: 12.1), wide: Float = 22, tall = wide / RaceDockSign.board.shape
        yard.post(.board, on: board.moved(0, 0, 0.30), width: wide, glow: 2.1)
        yard.paint(.dark, at: board.origin) { mesh in
            mesh.box(board, size: [wide + 0.7, tall + 0.7, 0.5], bevel: 0.08, base: true)
            for x in stride(from: -wide / 2 + 1, through: wide / 2 - 1, by: (wide - 2) / 5) {
                mesh.bar(board.point(x, -tall / 2 - 0.9, -0.6), board.point(x, tall / 2, -0.6), 0.24, 0.24)
                mesh.bar(board.point(x, -tall / 2 - 0.7, -4.4), board.point(x, tall * 0.35, -0.7), 0.18, 0.18)
            }
            mesh.box(board.moved(0, -tall / 2 - 0.62, 0.75), size: [wide + 0.6, 0.08, 1.1], base: true)
        }
        yard.paint(.ladder, at: board.origin, reach: .distant) { mesh in
            for y: Float in [0.45, 0.95] { mesh.tube(board.point(-wide / 2 - 0.3, -tall / 2 - 0.6 + y, 1.25), board.point(wide / 2 + 0.3, -tall / 2 - 0.6 + y, 1.25), radius: 0.03, sides: 4) }
            for x in stride(from: -wide / 2 - 0.3, through: wide / 2 + 0.3, by: 1.9) { mesh.tube(board.point(x, -tall / 2 - 0.6, 1.25), board.point(x, -tall / 2 + 0.35, 1.25), radius: 0.03, sides: 4) }
        }
        yard.paint(.orange, at: board.origin) { mesh in
            for y in [-tall / 2 - 0.36, tall / 2 + 0.36] { mesh.box(board.moved(0, y, 0.12), size: [wide + 0.8, 0.12, 0.5], base: true) }
            for x in [-wide / 2 - 0.36, wide / 2 + 0.36] { mesh.box(board.moved(x, 0, 0.12), size: [0.12, tall + 0.8, 0.5], base: true) }
        }
        for x: Float in [-9, -3, 3, 9] {
            yard.flood(board.point(x, tall / 2 + 1.0, 1.6), aim: board.point(x, 0, 0.3), size: 0.6, cool: x.magnitude > 5)
            yard.paint(.dark, at: board.origin, reach: .distant) { $0.bar(board.point(x, tall / 2 + 0.2, 0), board.point(x, tall / 2 + 1.0, 1.5), 0.08, 0.08) }
        }
        for x: Float in [-15, -5, 5, 15] {
            yard.lamp(board.point(x, -7, 6.5), reach: 16, power: 1.0, cool: true)
            yard.lamp(board.point(x, 2, 9), reach: 19, power: 0.5, cool: true)
        }
        for (along, lateral) in [(655.0, -2.0), (672, 2), (688, -2)] { shade.glow(lane.frame(at: along).plan(lateral), radius: 12, strength: 0.45) }
        yard.searchlight(wall.moved(-1, 7.8, -15), phase: 0.36)
        yard.searchlight(wall.moved(-1, 7.8, 16.4), phase: 0.85)
        yard.mast(-61, -20, height: 30, cool: true)
        yard.mast(-61, 30, height: 30, cool: false)
    }

    private func stands(_ yard: RaceDockyard) {
        var dice = RaceDice(97)
        for block in 0..<3 {
            let road = lane.frame(at: 12 + Double(block) * 19.5), spot = road.plan(ground.outsideSign * 15.5)
            guard lane.locate(spot).distance > 14, lane.locate(road.plan(ground.outsideSign * 27)).distance > 12 else { continue }
            let frame = RaceFrame(origin: flat(spot, height: Float(road.height) - 0.1), yaw: facing(from: spot, toward: road.position))
            for index in 0..<4 {
                let x = (Float(index) - 1.5) * 4.6, head = frame.point(x, 8.1, 2.1)
                yard.flood(head, aim: frame.point(x, 2, -3), size: 0.7, cool: index % 2 == 0)
                yard.beam(from: head, to: frame.point(x, 2.2, -4.2), radius: 3.0, strength: 0.72, cool: index % 2 == 0, top: 0.35)
            }
            yard.paint(.flash, at: frame.origin) { mesh in
                for _ in 0..<26 {
                    let row = Float(dice.pick(9)), x = dice.float(-8.8, 8.8)
                    mesh.box(frame.moved(x, 2.75 + row * 0.44, -row * 0.88 + 0.34), size: [0.15, 0.10, 0.04])
                }
            }
        }
    }

    private func bay(_ yard: RaceDockyard) {
        yard.ferry(RaceFrame(origin: [-352, -1.3, -34], yaw: 0.24))
        yard.ferry(RaceFrame(origin: [30, -1.3, 344], yaw: 1.35))
        let marks: [(Float, Float)] = [(-266, -118), (-284, -52), (-262, 24), (-292, 92), (-270, 168), (-196, 236), (-108, 252), (-20, 240), (76, 256), (164, 262), (292, 36), (310, -20), (246, -248), (150, -268)]
        for (index, mark) in marks.enumerated() { yard.buoy(mark.0, mark.1, green: index.isMultiple(of: 2)) }
    }

    private func brickRow(_ yard: RaceDockyard) {
        yard.shed(yard.frame(24, 49, yaw: .pi), front: Array(repeating: .brick, count: 6), depth: 21, back: Array(repeating: .brick, count: 6), sides: .brick, roof: .dark, seed: 9, open: [1: 1, 4: 2])
        for (index, along) in [706.0, 727, 751, 778, 792].enumerated() {
            for step in 0..<2 { yard.pallet(onLane(along + Double(step) * 1.35, -12.6 - Double(step) * 0.5, turn: Float(index) * 0.2), kind: index + step) }
        }
        yard.forklift(onLane(738, -12.7, turn: 1.9))
        yard.tractor(onLane(768, -13.6), livery: 1)
    }

    private func shipBerth(_ yard: RaceDockyard) {
        yard.ship(RaceFrame(origin: [160, -1.3, 113], yaw: .pi), length: 184, beam: 34, freeboard: 12, bays: 10, tiers: 3...6, seed: 23, skin: .hullRed, name: [153, 174, 4.2, 8.9])
        for (z, trolley, load) in [(Float(60), Float(0.66), Int?(4)), (100, 0.36, 9)] {
            yard.shoreCrane(RaceFrame(origin: [112.9, -0.3, z], yaw: .pi / 2), gauge: 39.6, outreach: 46, trolley: trolley, load: load, paint: .blue, number: z < 80 ? 7 : 8)
        }
        wallOfBoxes(yard, from: 846, to: 920, lateral: -14.6, rows: 3, tiers: 2...4, seed: 12)
        yard.tractor(onLane(880, 15, turn: 0), livery: 6)
        yard.tractor(onLane(905, 19, turn: .pi), livery: nil)
        yard.stacker(onLane(938, 19, turn: 0.4), livery: 1)
        yard.mast(118, 150, height: 30)
        for index in 0..<3 { yard.blocks(onLane(940 + Double(index) * 9, 24), count: 4) }
    }

    private func southQuay(_ yard: RaceDockyard) {
        yard.shed(yard.frame(18, 104.5, yaw: 0), front: [.bayClosed, .bayRacks, .baySpill, .baySign, .bayTruck, .bayRacks, .bayClosed], depth: 30, seed: 6, open: [1: 3, 2: 1, 4: 0, 5: 2])
        for (index, along) in [968.0, 981, 1_003, 1_018, 1_037, 1_052].enumerated() {
            for step in 0..<3 { yard.pallet(onLane(along + Double(step) * 1.38, -13.0 - Double(step % 2) * 1.3, turn: Float(index)), kind: index + step) }
        }
        yard.forklift(onLane(976, -13, turn: 0.6))
        yard.forklift(onLane(1_028, -13.4, turn: 2.6), paint: .red)
        yard.tractor(onLane(1_010, 14.4, turn: .pi), livery: 3)
        yard.barge(RaceFrame(origin: [40, -1.3, 178], yaw: .pi / 2), length: 48, wide: 12, seed: 15)
        yard.tug(RaceFrame(origin: [-12, -1.3, 175.5], yaw: -.pi / 2), paint: .orange)
        yard.jib(yard.frame(10, 158, yaw: 0.4), reachOut: 27, tilt: 0.8, paint: .green)
        yard.jib(yard.frame(66, 158, yaw: -0.5), reachOut: 27, tilt: 0.95, paint: .green)
        yard.mast(-24, 156, height: 28)
        for index in 0..<6 { yard.reel(onLane(972 + Double(index) * 14, 13.2 + Double(index % 3) * 1.8, turn: Float(index) * 1.3), paint: [.dark, .orange, .blue][index % 3]) }
        yard.stack(yard.frame(-52, 160, yaw: 1.2), rows: 3, bays: 1, tiers: 1...2, seed: 44)
    }

    private func silosAndLoader(_ yard: RaceDockyard) {
        yard.silos(yard.frame(-128, 126, yaw: 0), count: 5)
        yard.gallery(from: [-96, 30, 126], to: [-96, 13, 189])
        yard.trestle(yard.frame(-96, 141, yaw: 0), height: 25.5)
        yard.trestle(yard.frame(-96, 173, yaw: 0), height: 17)
        yard.trestle(RaceFrame(origin: [-96, -1, 189], yaw: 0), height: 13.8, wide: 4)
        yard.barge(RaceFrame(origin: [-112, -1.3, 201], yaw: .pi / 2), length: 54, wide: 14, seed: 19)
        yard.tower(yard.frame(-199, 174, yaw: 0.5))
        yard.blade(yard.frame(-141, 180, yaw: .pi / 2), length: 46, lift: 1.9)
        yard.blade(yard.frame(-141, 185, yaw: .pi / 2), length: 46, lift: 1.9)
        yard.blade(yard.frame(-141, 182.4, yaw: .pi / 2), length: 46, lift: 4.6)
        yard.coils(onLane(1_147, 12.8), rows: 3, count: 6)
        yard.pipes(onLane(1_160, 13.6), across: 7, paint: .green)
        yard.pipes(onLane(1_174, 13.4), across: 6, radius: 0.5, paint: .galvanised)
        yard.coils(onLane(1_188, 12.8), rows: 3, count: 5)
        yard.pipes(onLane(1_178, -13.2), across: 6, radius: 0.5, paint: .blue)
        yard.coils(onLane(1_160, -14.6), rows: 2, count: 6)
        yard.pipes(yard.frame(-206, 150, yaw: 0.35), across: 6, radius: 0.55, length: 14, paint: .red)
        yard.gatehouse(onLane(1_126, 17, turn: .pi / 2))
        yard.mast(-168, 178, height: 28)
        yard.stack(yard.frame(-150, 105, yaw: 0), rows: 4, bays: 1, tiers: 2...4, seed: 52)
    }

    private func westYard(_ yard: RaceDockyard) {
        wallOfBoxes(yard, from: 1_240, to: 1_306, lateral: -12.4, rows: 4, tiers: 2...4, seed: 14)
        for x: Float in [-186, -180.6, -175.2] { yard.track(from: [x, -118], to: [x, 32], bed: x < -185) }
        yard.locomotive(RaceFrame(origin: [-186, 0.04, 14.6]))
        for index in 0..<6 { yard.wagon(RaceFrame(origin: [-186, 0.04, -2.2 - Float(index) * 14.8], yaw: 0), seed: 60 + index) }
        for (index, z) in [Float(22), -10, -38, -66, -94].enumerated() { yard.yardLight(-189.9, z, toward: .pi / 2, cool: index == 2) }
        for index in 0..<7 { yard.wagon(RaceFrame(origin: [-175.2, -0.28, -81 + Float(index) * 14.8], yaw: 0), seed: 80 + index) }
        yard.yardCrane(RaceFrame(origin: [-171.4, -0.3, -22], yaw: 0), span: 34, height: 21, trolley: 0.3, load: 12, rails: true, number: 8)
        for (z, height) in [(Float(110), Float(28)), (40, 28), (-30, 30), (-96, 30)] { yard.mast(z > 60 ? -204 : -219, z, height: height) }
        yard.tug(RaceFrame(origin: [-240, -1.3, -62], yaw: .pi), paint: .red)
        yard.barge(RaceFrame(origin: [-242, -1.3, 8], yaw: 0), length: 48, wide: 13, seed: 26)
        yard.stack(yard.frame(-218, 72, yaw: 0), rows: 3, bays: 1, tiers: 1...2, seed: 27)
        yard.stacker(onLane(1_374, 17, turn: 2.9), livery: 4)
        yard.tractor(onLane(1_424, 14.6, turn: 0), livery: 0)
        for index in 0..<6 { yard.reel(onLane(1_386 + Double(index) * 13, 13.4 + Double(index % 2) * 2.4, turn: Float(index)), paint: [.blue, .orange, .dark][index % 3]) }
        yard.stack(yard.frame(-160, -96, yaw: 0), rows: 6, bays: 2, tiers: 3...5, seed: 28)
        yard.mast(-160, -109, height: 32)
    }

    private func streetLamps(_ yard: RaceDockyard) {
        let pitch = 38.0
        for index in 0..<Int(track.length / pitch) {
            let along = 20 + Double(index) * pitch
            guard along > 84, along < track.length - 88, !(585...690).contains(along) else { continue }
            for side in index % 3 == 0 ? [1.0, -1.0] : (index % 3 == 1 ? [1.0] : [-1.0]) {
                let spot = lane.frame(at: along).plan(side * 10.7)
                guard lane.locate(spot).distance > 10.4, yard.claim(RaceFrame(origin: flat(spot)), [0.7, 0.7]) else { continue }
                lamp(at: along, side: side, offset: 10.7, height: 9, arm: 3, pool: 11, lit: true)
                let head = lane.frame(at: along).point(side * 7.7, 9)
                yard.lamp(head, reach: 17, power: 0.85)
            }
        }
    }

    private func apron(_ yard: RaceDockyard) {
        yard.stains()
        yard.slabs()
        yard.edgeLines()
        yard.parking(yard.frame(178, -152, yaw: 0.2), bays: 6)
        yard.parking(yard.frame(66, -119, yaw: 0), bays: 5)
        yard.parking(yard.frame(-137, -108, yaw: 0), bays: 6)
        yard.parking(yard.frame(80, 100, yaw: .pi / 2), bays: 7)
        yard.parking(yard.frame(-60, 126, yaw: 0), bays: 8, length: 13)
        yard.parking(yard.frame(-154, 138, yaw: 0), bays: 5, length: 13)
        let notices: [(Double, Double, RaceDockSign)] = [(160, -10.4, .speed), (262, -10.6, .hook), (404, -10.6, .truck), (448, 10.6, .helmet), (570, -10.6, .speed), (724, -10.4, .stop), (806, -10.6, .gate),
                                                         (956, -10.6, .speed), (1_066, -10.6, .truck), (1_136, 10.6, .helmet), (1_232, -10.6, .speed), (1_398, 10.6, .stop), (1_452, 10.6, .gate)]
        for (along, lateral, design) in notices { yard.signpost(onLane(along, lateral, turn: .pi), design) }
        for x: Float in [-191.5, -171] { yard.stripe([x, -112], [x, 30], wide: 0.18) }
        for (along, lateral) in [(334.0, -15.0), (366, -15), (398, -14.6), (964, -14.6), (1_022, -14.6), (1_076, -15), (724, -13.6), (762, -13.6)] {
            groundPrint(.slashes, on: onLane(along, lateral).moved(0, 0.02, 0), width: 5.6)
        }
    }

    private func fillYard(_ yard: RaceDockyard) {
        var seed = 500
        for x in stride(from: Float(-150), through: 190, by: 34) {
            for z in stride(from: Float(-112), through: 118, by: 25) {
                seed += 1
                let base = yard.frame(x, z, yaw: .pi / 2)
                guard yard.clear(base, [16, 27], gap: 27), ground.contains(SIMD2(Double(x), Double(z))), yard.bulk.isFree(base, [22, 32]) else { continue }
                yard.stack(base, rows: 6, bays: 2, tiers: seed % 3 == 0 ? 2...4 : 3...5, seed: seed)
            }
        }
        for (x, z) in [(Float(-110), Float(-60)), (-40, -78), (44, -72), (-104, 58), (-60, 76), (140, -66), (72, 78)] {
            let base = yard.frame(x, z)
            guard yard.clear(base, [2, 2], gap: 14), yard.bulk.isFree(base, [3, 3]) else { continue }
            yard.mast(x, z, height: 34)
        }
        yard.yardCrane(RaceFrame(origin: [-82, -0.3, -36], yaw: 0), span: 28, height: 22, trolley: 0.5, load: 6)
        yard.yardCrane(RaceFrame(origin: [-14, -0.3, -62], yaw: .pi / 2), span: 30, height: 22, trolley: 0.3, load: 0)
        yard.yardCrane(RaceFrame(origin: [-48, -0.3, 88], yaw: 0), span: 28, height: 22, trolley: 0.6, load: 3)
    }
}
