import RealityKit
import UIKit
import simd

extension RaceAtmosphere {
    static var coast: RaceAtmosphere {
        var value = RaceAtmosphere(environment: "coast_sky", sky: UIColor(red: 0.80, green: 0.62, blue: 0.48, alpha: 1), sunIntensity: 6_000,
                                   sunColor: UIColor(red: 1, green: 0.76, blue: 0.51, alpha: 1))
        value.sunDirection = [0.766, 0.1673, -0.643]
        value.lightingExponent = 0.36
        value.fog.color = [0.52, 0.385, 0.42]
        value.fog.sunColor = [1.30, 0.70, 0.33]
        value.fog.density = 0.0013
        value.fog.heightFalloff = 0.010
        value.fog.sunSharpness = 6
        value.fog.sky = 0.10
        value.fog.maximum = 0.74
        value.look.shadowTint = [0.95, 0.97, 1.08]
        value.look.highlightTint = [1.05, 1.0, 0.93]
        value.look.exposure = 1.22
        value.look.contrast = 1.12
        value.look.vignette = 0.17
        value.look.sunGlow = 0.38
        value.look.fringe = 0.22
        value.look.bloomStrength = 0.36
        return value
    }
}

extension RaceStage {
    func makeCoast(_ track: RaceTrack, ground: RaceTerrain) throws {
        let rocks = RaceCoastRocks(self)
        pitFront()
        buildOldTown()
        buildSeafront()
        buildBeach()
        buildNorthShore(rocks)
        buildCliff(rocks)
        rockArch(at: 988, rocks)
        buildCliffTop()
        buildChapelPoint(rocks)
        buildFishingCove(rocks)
        buildOffshore(rocks)
        try buildHeadlands(rocks)
        try rocks.pour()
        landmarks.formUnion(["coast.sand", "coast.seawall", "coast.backdrop", "coast.marina", "coast.arch", "coast.town"])
    }

    func dressCoast() throws {
        for child in root.children where child.name == "terrain" {
            child.components.set(DynamicLightShadowComponent(castsShadow: false))
        }
        try buildCoastSea()
        try buildCoastSky()
    }

    private func buildOldTown() {
        var front = row(from: 60, to: 140, side: -1, offset: 17.6, lift: 0.18, floors: 1...2, shops: true, near: true, gaps: 0.2, gap: 4.4, seed: 3)
        front += row(from: 1_340, to: 1_432, side: -1, offset: 17.4, lift: 0.18, floors: 1...3, shops: true, near: true, gaps: 0.2, gap: 4.4, seed: 7)
        front += row(from: 1_440, to: 1_534, side: -1, offset: 18.4, lift: 0.18, floors: 1...2, shops: true, near: true, gaps: 0.24, gap: 5.0, seed: 12)
        for index in front.indices where index % 6 == 2 { front[index].blooms = true }
        build(front, reach: .distant)
        hillsideTown()
    }

    private func seafrontPalms(from: Double, to: Double, offset: Double, base: Float, seed: Int) {
        var dice = RaceDice(seed), along = from, index = 0
        while along < to {
            for _ in 0..<(2 + dice.pick(3)) where along < to {
                let spot = lane.frame(at: along).plan(offset + dice.roll(-0.3, 0.3)), height = dice.float(7.4, 11.2)
                palm(at: spot, height: height, seed: seed * 10 + index, base: Float(lane.frame(at: along).height) + base, casts: false)
                shade.contact(spot, radius: 1.3, strength: 0.55)
                frondShade(at: spot, height: height, seed: index, paved: true)
                along += dice.roll(4.5, 8.5)
                index += 1
            }
            along += dice.roll(11, 20)
        }
    }

    private func buildSeafront() {
        promenade(from: 60, to: 152, width: 5.0, wall: false)
        balustrade(from: 62, to: 150, offset: 16.2)
        promenade(from: 1_330, to: 1_520, width: 5.0, wall: false, start: 4)
        balustrade(from: 1_332, to: 1_518, offset: 16.2)
        pavement(from: 58, to: 150, side: -1, inner: 11.4, outer: 17.9)
        pavement(from: 1_336, to: 1_538, side: -1, inner: 11.4, outer: 18.9)
        marina(from: 152, to: 306)
        seafrontPalms(from: 72, to: 148, offset: 13.9, base: 0.05, seed: 101)
        seafrontPalms(from: 160, to: 292, offset: 13.4, base: 0.05, seed: 122)
        seafrontPalms(from: 1_354, to: 1_432, offset: 13.9, base: 0.05, seed: 146)
        seafrontPalms(from: 1_485, to: 1_518, offset: 13.9, base: 0.05, seed: 149)
        for index in 0..<9 { palm(at: lane.frame(at: -6 + Double(index) * 8.6).plan(31 + Double(index % 2) * 3), height: 12.5 + Float(index % 3), seed: 170 + index, base: 1.2) }

        let track = lane.frame(at: 226), spot = track.plan(-58), yaw = facing(from: spot, toward: lane.frame(at: 206).plan(30))
        grandHotel(at: RaceFrame(origin: flat(spot, height: Float(track.height) + 1.0), yaw: yaw))
        let court = RaceFrame(origin: flat(track.plan(-32), height: Float(track.height) + 0.5), yaw: yaw)
        trim(at: track.plan(-32), reach: .distant) { mesh in
            mesh.clad(.pavers, metres: [3, 3]) { mesh in
                for x in -5..<5 { for z in -2..<3 { mesh.quad(court.point(Float(x) * 3, 0, Float(z) * 3 + 3), court.point(Float(x) * 3 + 3, 0, Float(z) * 3 + 3), court.point(Float(x) * 3 + 3, 0, Float(z) * 3), court.point(Float(x) * 3, 0, Float(z) * 3), tile: RaceTile(low: .zero, high: [3, 3])) } }
            }
            mesh.coat(.stone) { $0.box(court.moved(0, -0.7, 0), size: [30.4, 1.36, 15.4]) }
            mesh.clad(.pool, metres: [16, 6]) { $0.quad(court.point(-8, 0.03, 4), court.point(8, 0.03, 4), court.point(8, 0.03, -2), court.point(-8, 0.03, -2), tile: RaceTile(low: .zero, high: [16, 6])) }
            mesh.coat(.bone) { mesh in
                for (x, z, wide, deep) in [(Float(0), Float(4.2), Float(16.8), Float(0.4)), (0, -2.2, 16.8, 0.4), (-8.2, 1, 0.4, 6), (8.2, 1, 0.4, 6)] { mesh.box(court.moved(x, 0.05, z), size: [wide, 0.14, deep]) }
            }
        }
        for index in 0..<8 { parasol(at: court.moved(-12 + Float(index) * 3.4, 0, index.isMultiple(of: 2) ? -4.6 : -5.2), color: index.isMultiple(of: 2) ? .linen : .teal) }
        for index in 0..<6 { palm(at: track.plan(-20) + track.forward * (Double(index) * 9 - 24), height: 7.4 + Float(index % 3) * 1.1, seed: 190 + index) }
        gardenWall(from: 158, to: 300, side: -1, offset: 13.6, height: 0.85, cell: .rubble)
        for (index, along) in [168.0, 199, 206, 246, 284].enumerated() {
            let frame = lane.frame(at: along).local(-14.0, 0.0)
            climber(on: RaceFrame(origin: frame.origin + [0, 0.25, 0], right: frame.forward, forward: frame.right), width: [5.5, 3.0, 4.0, 6.0, 3.4][index], height: [1.15, 1.6, 1.0, 1.3, 1.5][index], kind: index % 3 == 2 ? .oleander : .bougainvillea, seed: 60 + index)
        }
        parkingRow(from: 309, to: 327, side: -1, offset: 13.2, pitch: 3.4, seed: 9, lift: -0.02)
        for (from, to) in [(74.0, 148.0), (1_338, 1_424), (1_440, 1_516)] {
            bystanders(from: from, to: to, side: 1, offset: 12.3, seed: Int(from))
            bystanders(from: from, to: to, side: -1, offset: 11.9, seed: Int(from) + 40)
        }
        bystanders(from: 168, to: 292, side: 1, offset: 12.2, gap: 14...28, seed: 211)
        for (index, along) in [72.0, 81, 96, 104, 118, 131, 1_346, 1_358, 1_372, 1_390, 1_402, 1_452, 1_468, 1_486, 1_502].enumerated() {
            let track = lane.frame(at: along)
            if index % 4 == 3 { scooters(at: along, side: -1, offset: 14.4, count: 4, seed: index) } else {
                cafe(at: track.local(-15.2, 0.16), seed: index)
                cafe(at: lane.frame(at: along + 3.4).local(-14.6, 0.16), seed: index + 50)
                folk([[8, 9], [9], [8], [9, 8]][index % 4], at: lane.frame(at: along + 1.6).local(-14.3, 0.16).turned(-.pi / 2), seed: 330 + index)
            }
        }
        for (index, along) in [92.0, 1_352, 1_384, 1_470].enumerated() { bunting(at: along, reach: 13.2, seed: index) }
        billboard(.boardOrange, at: lane.frame(at: 318).plan(-19), yaw: facing(from: lane.frame(at: 318).plan(-19), toward: lane.frame(at: 268).position), width: 8, height: 4, legs: 3.6, lit: false)
    }

    private func buildBeach() {
        beach(from: 344, to: 372, seed: 1)
        beach(from: 398, to: 424, seed: 2)
        beach(from: 446, to: 500, seed: 3)
        parkingRow(from: 530, to: 542, side: 1, offset: 12.6, pitch: 3.2, seed: 4, lift: -0.02)
        beachBar(at: 384, lateral: 24)
        lifeguardTower(at: 474, lateral: 38)
        footbridge(at: 436)
        for (index, along) in [330.0, 336, 341, 359, 364.5, 402, 408, 413, 455, 461, 487, 492, 498.5, 519, 524].enumerated() {
            let spot = lane.frame(at: along).plan(13.4 + Double(index % 3) * 0.5), height = 8.2 + Float((index * 7) % 5) * 0.8
            palm(at: spot, height: height, seed: 210 + index, casts: false)
            shade.contact(spot, radius: 1.3, strength: 0.55)
            frondShade(at: spot, height: height, seed: index, paved: false)
        }
        volleyball(at: 442, lateral: 34)
        volleyball(at: 512, lateral: 29)
        for index in 0..<4 { catamaran(at: 428 + Double(index) * 5.5, lateral: 40 + Double(index % 2) * 1.5, seed: index) }
        for index in 0..<3 { moor(Self.coastSkiff[index], at: lane.frame(at: 512 + Double(index) * 4).plan(38 + Double(index) * 1.5), yaw: 1.2, lift: 0.35, roll: 0.14) }

        var villas = [RaceCoastHouse]()
        for (index, along) in [340.0, 366, 393, 420, 462, 490, 516].enumerated() {
            let track = lane.frame(at: along), away = 27.0 + Double(index % 3) * 4, spot = track.plan(-away)
            var villa = RaceCoastHouse(frame: RaceFrame(origin: flat(spot, height: Float(ground.height(at: track.plan(-away + 5))) + 0.25), yaw: atan2(Float(track.right.x), Float(track.right.y))),
                                       bays: 3 + index % 2, deep: 3, floors: 2 + (index + 1) % 2, tone: [.lime, .cream, .snow, .apricot, .lime, .ochre, .lime][index], roof: [.terrace, .hip, .flat, .gable, .terrace, .hip, .flat][index], seed: 400 + index, near: true)
            villa.blooms = index == 2 || index == 5
            villas.append(villa)
        }
        build(villas, reach: .distant)
        for (index, place) in [(318.0, -20.0), (323, -30), (334, -21), (352, -21), (356, -36), (378, -22), (381, -37), (406, -23), (438, -24), (444, -36), (476, -22), (478, -36), (503, -24), (528, -24), (532, -34)].enumerated() {
            switch index % 4 {
            case 0: palm(at: lane.frame(at: place.0).plan(place.1), height: 8 + Float(index % 3), seed: 700 + index)
            case 1: umbrellaPine(at: lane.frame(at: place.0).plan(place.1), height: 9.5, spread: 8.5, seed: 710 + index)
            case 2: cypress(at: lane.frame(at: place.0).plan(place.1), height: 9 + Float(index % 3), seed: 720 + index)
            default: crownTree(at: lane.frame(at: place.0).plan(place.1), height: 5, spread: 5.6, kind: .olive, seed: 730 + index)
            }
        }
        gardenWall(from: 328, to: 402, side: -1, offset: 14.2, height: 1.35, cell: .plaster, tone: .sand)
        gardenWall(from: 410, to: 468, side: -1, offset: 14.2, height: 1.0, cell: .rubble)
        gardenWall(from: 476, to: 524, side: -1, offset: 14.2, height: 1.45, cell: .plaster, tone: .cream)
        for index in 0..<13 {
            let along = 332 + Double(index) * 15, frame = lane.frame(at: along).local(-14.18, 0.0)
            if [0, 3, 4, 8, 11].contains(index) { climber(on: RaceFrame(origin: frame.origin + [0, 0.35, 0], right: frame.forward, forward: frame.right), width: 3.4 + Float(index % 4) * 0.9, height: 1.55, kind: [.bougainvillea, .oleander][index % 2], seed: 80 + index) }
            let spot = lane.frame(at: along + 6).plan(-17.5 - Double(index % 3) * 1.6)
            switch index % 5 {
            case 0, 3: palm(at: spot, height: 7.2 + Float(index % 4) * 0.9, seed: 230 + index)
            case 1: cypress(at: spot, height: 8.5 + Float(index % 3), seed: 240 + index)
            case 2: crownTree(at: spot, height: 4.8, spread: 5.0, kind: .olive, seed: 250 + index)
            default: cypress(at: spot, height: 7.2, seed: 260 + index)
            }
        }
    }

    private func boulders(_ rocks: RaceCoastRocks, _ count: Int, seed: Int, from: Double, to: Double, side: Double, offset: ClosedRange<Double>, size: ClosedRange<Float>, spacing: Double = 4) {
        scatter(count, seed: seed, from: from, to: to, side: side, offset: offset, spacing: spacing, clearance: 10.6 + Double(size.upperBound) * 0.8) { spot, dice in
            let big = size.lowerBound + (size.upperBound - size.lowerBound) * pow(Float(dice.roll()), 2.2), wide = big * dice.float(0.9, 1.4)
            rocks.boulder(at: SIMD3(spot.ground.x, max(spot.ground.y, Float(RaceCoastLand.level) - 0.6), spot.ground.z), size: [wide, big * dice.float(0.6, 1.0), big * dice.float(0.9, 1.4)], seed: spot.index + seed * 40)
            shade.contact(spot.position, radius: Double(wide) * 0.7, strength: 0.6)
        }
    }

    private func buildNorthShore(_ rocks: RaceCoastRocks) {
        watchtower(at: Self.coastIslets[1].spot, base: 9.2)
        for (index, place) in [(566.0, 24.0), (578, 31), (590, 22), (604, 27), (618, 20), (632, 25), (640, 17)].enumerated() {
            umbrellaPine(at: lane.frame(at: place.0).plan(place.1), height: 10 + Float(index % 3) * 1.4, spread: 9.4 + Float(index % 2) * 1.8, seed: 300 + index)
        }
        for (index, place) in [(548.0, -22.0), (566, -25), (590, -21), (612, -27), (634, -19), (652, -30), (668, -21)].enumerated() {
            if index % 3 == 1 { cypress(at: lane.frame(at: place.0).plan(place.1), height: 9.5, seed: 320 + index) } else { umbrellaPine(at: lane.frame(at: place.0).plan(place.1), height: 9.6 + Float(index % 2) * 2, spread: 9, seed: 330 + index) }
        }
        billboard(.boardDark, at: lane.frame(at: 556).plan(18.5), yaw: facing(from: lane.frame(at: 556).plan(18.5), toward: lane.frame(at: 500).position), width: 10, height: 5, legs: 3.4, lit: false)
        boulders(rocks, 34, seed: 5, from: 560, to: 830, side: 1, offset: 21...38, size: 1.0...4.6, spacing: 5)
        boulders(rocks, 30, seed: 8, from: 552, to: 840, side: 0, offset: 11.8...26, size: 0.4...1.5, spacing: 5)
        gardenWall(from: 668, to: 738, side: -1, offset: 14.0, height: 0.95)
        gardenWall(from: 752, to: 836, side: -1, offset: 14.0, height: 0.95)
        scatter(30, seed: 41, from: 662, to: 836, side: -1, offset: 18...74, spacing: 8.5, clearance: 14) { spot, dice in
            crownTree(at: spot.position, height: dice.float(4.2, 5.8), spread: dice.float(4.6, 6.2), kind: .olive, seed: spot.index + 500)
        }
        let farm = lane.frame(at: 748), yaw = atan2(Float(farm.right.x), Float(farm.right.y)) + 0.2
        var barn = RaceCoastHouse(frame: RaceFrame(origin: flat(farm.plan(-38), height: Float(ground.height(at: farm.plan(-33))) + 0.3), yaw: yaw), bays: 4, deep: 3, floors: 2, tone: .cream, roof: .gable, seed: 455, near: true)
        barn.blooms = true
        build([barn, RaceCoastHouse(frame: RaceFrame(origin: flat(farm.plan(-40) + farm.forward * 14, height: Float(ground.height(at: farm.plan(-36) + farm.forward * 14)) + 0.3), yaw: yaw), bays: 2, deep: 2, floors: 1, tone: .sand, roof: .gable, seed: 456, near: true)], reach: .distant)
        for index in 0..<5 { cypress(at: farm.plan(-27 - Double(index % 2)) + farm.forward * (Double(index) * 5.5 - 20), height: 9 + Float(index % 2) * 1.4, seed: 470 + index) }
        for (index, place) in [(706.0, 19.0), (722, 16.5), (790, 21), (806, 17), (820, 18.5)].enumerated() { umbrellaPine(at: lane.frame(at: place.0).plan(place.1), height: 9 + Float(index % 3) * 1.6, spread: 8.6, seed: 350 + index) }
    }

    private func buildCliffTop() {
        gardenWall(from: 842, to: 884, side: 1, offset: 11.6, height: 0.7, cell: .rubble)
        gardenWall(from: 922, to: 966, side: 1, offset: 11.6, height: 0.7, cell: .rubble)
        gardenWall(from: 1_012, to: 1_050, side: 1, offset: 11.6, height: 0.7, cell: .rubble)
        gardenWall(from: 1_086, to: 1_118, side: 1, offset: 11.6, height: 0.7, cell: .rubble)
        viewpoint(at: 903)
        viewpoint(at: 1_068)
        for (index, place) in [(858.0, -25.0), (884, -28), (912, -26), (938, -30), (1_022, -28), (1_052, -26), (1_078, -29), (1_104, -24), (1_120, -27)].enumerated() {
            umbrellaPine(at: lane.frame(at: place.0).plan(place.1), height: 8.5 + Float(index % 3) * 1.5, spread: 8 + Float(index % 2) * 2, seed: 360 + index)
        }
    }

    private func buildChapelPoint(_ rocks: RaceCoastRocks) {
        let point = lane.frame(at: 1_152)
        chapel(at: point.plan(24), yaw: facing(from: point.plan(24), toward: point.position) + 0.35)
        for (index, place) in [(1_136.0, 21.0), (1_168, 26), (1_180, 20)].enumerated() { cypress(at: lane.frame(at: place.0).plan(place.1), height: 9 + Float(index), seed: 390 + index) }
        for index in 0..<8 {
            for side in [-19.0, -26] {
                let track = lane.frame(at: 1_146 + Double(index) * 11)
                cypress(at: track.plan(side), height: 9.4 + Float(index % 3) * 0.9, seed: 600 + index + Int(-side))
            }
        }
        let track = lane.frame(at: 1_204)
        build([RaceCoastHouse(frame: RaceFrame(origin: flat(track.plan(-44), height: Float(ground.height(at: track.plan(-38))) + 0.4), yaw: atan2(Float(track.right.x), Float(track.right.y))), bays: 5, deep: 3, floors: 3, tone: .apricot, roof: .hip, seed: 480, near: true)], reach: .distant)
        gardenWall(from: 1_140, to: 1_238, side: -1, offset: 14.4, height: 1.0)
        boulders(rocks, 26, seed: 6, from: 1_126, to: 1_226, side: 1, offset: 20...38, size: 1.4...5.0)
        for index in 0..<4 { umbrellaPine(at: lane.frame(at: 1_188 + Double(index) * 9).plan(17 + Double(index % 3) * 3), height: 9 + Float(index % 3), spread: 8.4, seed: 620 + index) }
        for index in 0..<4 { bush(.agave, at: lane.frame(at: 1_144 + Double(index) * 21).plan(13.2), width: 2.0, height: 1.6, seed: 640 + index) }
    }

    private func buildFishingCove(_ rocks: RaceCoastRocks) {
        let tones: [RaceCoastTone] = [.lime, .coral, .cream, .sky, .lime, .ochre, .rose, .mint, .snow, .apricot]
        var houses = row(from: 1_226, to: 1_292, side: 1, offset: 17.6, lift: 0.16, floors: 2...4, bays: 2...3, shops: true, tones: tones, near: true, gaps: 0.18, gap: 2.4, seed: 818)
        for index in houses.indices {
            houses[index].blooms = index == 2 || index == 7
            houses[index].back = true
        }
        build(houses, reach: .distant)
        run(trimFinish(), from: 1_218, to: 1_330, step: 3, reach: .distant) { mesh, frames in
            for index in 0..<(frames.count - 1) {
                let a = frames[index], b = frames[index + 1], fade = a.along > 1_300 ? 26 - (a.along - 1_300) * 0.32 : 30.0, next = b.along > 1_300 ? 26 - (b.along - 1_300) * 0.32 : 30.0
                func out(_ share: Double, _ limit: Double) -> Double { 11.4 + (limit - 11.4) * share }
                for lane in 0..<5 {
                    let p = Double(lane) / 5, q = Double(lane + 1) / 5
                    mesh.sheet(a.point(out(p, fade), 0.16), b.point(out(p, next), 0.16), b.point(out(q, next), 0.16), a.point(out(q, fade), 0.16), tile: RaceCoastCell.pavers.tile, light: SIMD4(repeating: 0.86), normal: [0, 1, 0])
                }
                mesh.sheet(b.point(11.4, -0.5), a.point(11.4, -0.5), a.point(11.4, 0.16), b.point(11.4, 0.16), tile: RaceCoastCell.ashlar.part(0, 0.5, 0, 0.2))
                mesh.sheet(a.point(fade, -6), b.point(next, -6), b.point(next, 0.20), a.point(fade, 0.20), tile: RaceCoastCell.quay.tile, light: [0.42, 0.42, 1, 1])
                mesh.sheet(a.point(fade - 0.5, 0.20), b.point(next - 0.5, 0.20), b.point(next + 0.05, 0.20), a.point(fade + 0.05, 0.20), tile: RaceCoastCell.ashlar.part(0, 0.5, 0.35, 0.5), normal: [0, 1, 0])
            }
        }
        for (index, along) in [1_297.0, 1_304, 1_311, 1_319, 1_327].enumerated() {
            let track = lane.frame(at: along), spot = track.plan(26.5 + Double(index % 2) * 3.4), yaw = atan2(Float(track.forward.x), Float(track.forward.y)) + Float(index % 3) * 0.12
            moor(index % 2 == 0 ? Self.coastTrawler : Self.coastSkiff[index % 4], at: spot, yaw: yaw, roll: index % 2 == 0 ? 0.03 : -0.05)
        }
        for index in 0..<4 { moor(Self.coastSkiff[(index + 1) % 4], at: lane.frame(at: 1_301 + Double(index) * 6).plan(20.5), yaw: atan2(Float(lane.frame(at: 1_301).right.x), Float(lane.frame(at: 1_301).right.y)) + 0.5, lift: Float(lane.frame(at: 1_301).height - RaceCoastLand.level) + 0.42, roll: index % 2 == 0 ? 0.14 : -0.12) }
        for (index, place) in [(1_290.0, 66.0), (1_306, 78), (1_330, 58), (1_312, 48)].enumerated() { moor(index == 3 ? Self.coastSloops[1] : Self.coastTrawler, at: lane.frame(at: place.0).plan(place.1), yaw: Float(index) * 1.4 + 0.4) }
        let mole = lane.frame(at: 1_296)
        for part in 0..<9 {
            let spot = mole.plan(33 + Double(part) * 5) + mole.forward * Double(part * part) * 0.28
            trim(at: spot, reach: .distant) { $0.clad(.quay, metres: [6, 5]) { $0.box(RaceFrame(origin: flat(spot, height: Float(RaceCoastLand.level) + 0.4), yaw: atan2(Float(mole.right.x), Float(mole.right.y))), size: [4.6, 3.6, 5.6]) } }
            for side in [-1.0, 1] { rocks.boulder(at: flat(spot + mole.forward * side * 4, height: Float(RaceCoastLand.level)), size: [3.4, 2.2, 3.0], seed: 1_300 + part * 2 + Int(side)) }
        }
        let head = mole.plan(33 + 8 * 5) + mole.forward * 64 * 0.28, lantern = RaceFrame(origin: flat(head, height: Float(RaceCoastLand.level) + 2.2))
        trim(at: head, reach: .distant) { mesh in
            mesh.coat(.white) { $0.lathe(lantern, profile: [[1.5, 0], [1.0, 6.2], [1.6, 6.4], [1.6, 6.8]], sides: 14) }
            mesh.coat(.green) { $0.lathe(lantern, profile: [[1.28, 2.4], [1.16, 4.2]], sides: 14) }
            mesh.coat(.lantern) { $0.lathe(lantern, profile: [[0.7, 6.8], [0.7, 8.0]], sides: 10) }
            mesh.coat(.green) { $0.lathe(lantern, profile: [[1.0, 8.0], [0.05, 9.2]], sides: 10) }
        }
        quayClutter()
        scatter(16, seed: 44, from: 1_266, to: 1_330, side: -1, offset: 17...40, spacing: 7, clearance: 13) { spot, dice in
            if spot.index % 3 == 0 { palm(at: spot.position, height: dice.float(7, 10), seed: 660 + spot.index) } else { crownTree(at: spot.position, height: dice.float(4, 5.4), spread: dice.float(4.4, 5.6), kind: .olive, seed: 680 + spot.index) }
        }
        for along in stride(from: 1_292.0, through: 1_328, by: 9) { promenadeLamp(at: lane.frame(at: along).local(15.2, 0.16)) }
        bystanders(from: 1_228, to: 1_326, side: 1, offset: 13.6, gap: 8...17, seed: 77)
    }

    private func quayClutter() {
        for index in 0..<9 {
            let along = 1_230 + Double(index) * 7.2, track = lane.frame(at: along), frame = track.local(14.8, 0.17)
            trim(at: track.plan(14.8), reach: .close) { mesh in
                switch index % 4 {
                case 0:
                    for buoy in 0..<5 { mesh.coat([.amber, .white, .red, .amber, .teal][buoy]) { $0.lathe(frame.moved(0.2 + Float(buoy % 2) * 0.5, 0.0, 0.9 + Float(buoy / 2) * 0.55), profile: [[0.02, 0], [0.19, 0.10], [0.24, 0.26], [0.19, 0.42], [0.04, 0.52]], sides: 8) } }
                    for crate in 0..<5 { mesh.clad(.teakBoards, metres: [6, 3]) { $0.box(frame.moved(0.7, 0.2 + Float(crate / 3) * 0.4, -1.6 + Float(crate % 3) * 0.92 + Float(crate / 3) * 0.4), size: [0.6, 0.4, 0.8]) } }
                case 1, 3:
                    let long: Float = index % 4 == 1 ? 3.6 : 2.8
                    mesh.coat(.walnut) { mesh in
                        for z in [-long / 2, 0, long / 2] {
                            mesh.tube(frame.point(-0.5, 0, z), frame.point(0, 1.45, z), radius: 0.045, sides: 5)
                            mesh.tube(frame.point(0.5, 0, z), frame.point(0, 1.45, z), radius: 0.045, sides: 5)
                        }
                        mesh.tube(frame.point(0, 1.45, -long / 2 - 0.3), frame.point(0, 1.45, long / 2 + 0.3), radius: 0.05, sides: 5)
                    }
                    for part in 0..<2 {
                        let z0 = -long / 2 + long / 2 * Float(part), z1 = z0 + long / 2
                        mesh.cloth(frame.point(-0.62, 0.25, z1), frame.point(-0.62, 0.25, z0), frame.point(-0.02, 1.48, z0), frame.point(-0.02, 1.48, z1), tile: RaceCoastCell.nets.part(0, 1, 0, 0.7))
                    }
                default:
                    for pot in 0..<4 {
                        let place = frame.moved(Float(pot % 2) * 0.7, 0.24 + Float(pot / 3) * 0.48, -0.6 + Float(pot % 3) * 0.7)
                        mesh.clad(.nets, metres: [1, 1]) { $0.box(place, size: [0.6, 0.46, 0.62]) }
                        mesh.coat(.walnut) { mesh in for x: Float in [-0.3, 0.3] { mesh.box(place.moved(x, 0, 0), size: [0.04, 0.50, 0.66]) } }
                    }
                }
            }
        }
        for (index, along) in [1_243.0, 1_262, 1_281].enumerated() {
            cafe(at: lane.frame(at: along).local(14.4, 0.16), seed: 900 + index)
            cafe(at: lane.frame(at: along + 1.7).local(15.6, 0.16), seed: 910 + index)
        }
        scooters(at: 1_252, side: 1, offset: 13.2, count: 3, seed: 21)
        for (index, along) in [1_240.0, 1_274].enumerated() { bunting(at: along, height: 7.8, reach: 13.6, seed: index + 7) }
    }

    private func buildOffshore(_ rocks: RaceCoastRocks) {
        stacks(rocks)
        lighthouse(at: Self.coastIslets[0].spot, base: 5.4)
        for (index, place) in [(SIMD2(352.0, -330.0), Float(0.9)), (SIMD2(520, -150), 2.2), (SIMD2(610, -380), 1.2), (SIMD2(486, 60), 0.4), (SIMD2(420, 190), 2.6), (SIMD2(140, 330), 1.9), (SIMD2(-120, 300), 0.8), (SIMD2(-420, 60), 2.0), (SIMD2(250, -420), 1.6), (SIMD2(96, -372), 2.3)].enumerated() {
            sail(at: place.0, yaw: place.1, scale: 1.05 + Float(index % 3) * 0.12, tone: index % 4 == 1 ? .navy : .snow, heel: index.isMultiple(of: 2) ? 0.10 : -0.08)
        }
        for (index, along) in [40.0, 236, 372, 500, 730, 930, 1_160, 1_310, 1_460].enumerated() { gulls(at: lane.frame(at: along).plan(40 + Double(index % 3) * 12), height: 13 + Float(index % 4) * 3, count: 9, seed: 900 + index) }
    }
}
