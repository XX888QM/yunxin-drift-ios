import simd

extension RaceRoadStyle {
    static var alpine: RaceRoadStyle {
        var style = RaceRoadStyle()
        style.ground.texture = "alpine_turf_diff.jpg"
        style.ground.relief = "alpine_turf_norm.jpg"
        style.ground.tint = [1.24, 1.56, 0.84]
        style.dryTint = [1.58, 1.12, 0.80]
        style.verge.tint = [0.66, 0.62, 0.54]
        style.rock = Layer(texture: "alpine_rock_diff.jpg", scale: 0.125)
        style.rock.tint = [1.12, 1.10, 1.08]
        style.rockSlope = [0.38, 0.52]
        style.vergeReach = 9.8
        style.accent = Layer(texture: "alpine_snow_diff.jpg", tint: [0.58, 0.63, 0.73], scale: 0.1667)
        style.relief = Relief(ripple: 0.4)
        style.relief.shape = AlpineLand.shape
        style.dust = [0.22, 0.21, 0.18]
        style.asphalt = [0.92, 0.95, 1.0]
        style.shade = [0.26, 0.29, 0.37]
        style.lamp = [3.4, 2.5, 1.45]
        style.sign = (face: [0.02, 0.02, 0.02], mark: [0.95, 0.66, 0.02])
        return style
    }
}

extension RaceStage {
    static let alpineHomes: [(Double, Double, Double, AlpineHouse)] = [
        (-150, -222, 0.25, AlpineHouse(wide: 10, deep: 11, floors: 1, shutter: 0)), (-122, -228, -0.15, AlpineHouse(wide: 12, deep: 13, floors: 2, shutter: 1)),
        (-94, -221, 0.1, AlpineHouse(wide: 10.5, deep: 11, floors: 1, shutter: 2)), (-70, -236, 0.3, AlpineHouse(wide: 11, deep: 12, floors: 2, shutter: 3)),
        (24, -223, -0.12, AlpineHouse(wide: 12, deep: 13, floors: 2, shutter: 0)), (48, -229, 0.18, AlpineHouse(wide: 10, deep: 11, floors: 1, shutter: 1)),
        (73, -221, -0.05, AlpineHouse(wide: 11.5, deep: 12, floors: 2, shutter: 2)), (99, -227, 0.35, AlpineHouse(wide: 10.5, deep: 12, floors: 1, shutter: 0)),
        (-48, -258, 0.0, AlpineHouse(wide: 11, deep: 12, floors: 1, shutter: 1)), (-8, -262, 0.2, AlpineHouse(wide: 13, deep: 14, floors: 2, shutter: 2)),
        (36, -258, -0.2, AlpineHouse(wide: 10, deep: 11, floors: 1, shutter: 3)), (124, -238, 9, AlpineHouse(wide: 11, deep: 12, floors: 2, shutter: 1)),
        (170, -178, 9, AlpineHouse(wide: 12, deep: 13, floors: 2, shutter: 0)), (178, -148, 9, AlpineHouse(wide: 10, deep: 11, floors: 1, shutter: 2)),
        (214, -168, 9, AlpineHouse(wide: 11, deep: 12, floors: 1, shutter: 3))]

    static let alpineViews: [(Double, Double)] = [(700, 32), (792, 36), (926, 34), (1_034, 30), (1_362, 34), (1_474, 30)]
    static let alpineStops: [(SIMD2<Double>, Float)] = [(SIMD2(70, -262), 17), (SIMD2(47, -150), 30), (SIMD2(20, -14), 36), (SIMD2(-8, 122), 40), (SIMD2(-34, 262), 26), (SIMD2(-58, 372), 18)]

    func layAlpine() throws {
        alpineForest()
        alpineMeadow()
        alpineRock()
        alpineGallery()
        alpineVillage()
        alpinePaddock()
        alpineSnow()
        alpineTrail()
        alpineEvents()
        alpineCableway(Self.alpineStops)
    }

    static let alpineFanSpots: [(Double, Double, Double, Float)] = [(414, 1, 13.2, 9), (440, 1, 13.0, 8), (590, 1, 11.2, 7), (618, 1, 11.2, 6), (878, 1, 12.4, 7), (1_546, 1, 12.8, 8), (1_662, 1, 12.6, 9), (182, 1, 12.6, 9), (330, -1, 12.0, 7), (1_050, -1, 11.0, 5)]

    func alpineRock() {
        alpineStoneWall(from: 236, to: 384, side: 1) { 2.5 + 0.8 * RaceNoise.value($0 / 26, 1, seed: 5) }
        alpineStoneWall(from: 470, to: 572, side: -1) { 2.6 + 0.8 * RaceNoise.value($0 / 24, 2, seed: 5) }
        alpineRockFace(from: 646, to: 766, side: 1, tapers: (28, 24), seed: 21, netted: 676...742) { 10.4 + 3.4 * RaceNoise.value($0 / 23, 3, seed: 6) }
        alpineRockFace(from: 794, to: 914, side: 1, tapers: (24, 30), seed: 34) { 10.6 + 3.8 * RaceNoise.value($0 / 21, 4, seed: 6) }
        alpineRockFace(from: 1_006, to: 1_131.6, side: 1, tapers: (48, 0.6), seed: 47) { 9.5 + 2.5 * RaceTerrain.smoothstep(1_020, 1_110, $0) + 1.6 * RaceNoise.value($0 / 17, 6, seed: 6) }
        alpineRockFace(from: 1_262.4, to: 1_322, side: 1, tapers: (0.6, 40), seed: 53) { _ in 10 }
        alpineScarp(from: 566, to: 640, side: 1, seed: 67)
        for (middle, long) in Self.alpineViews where middle < 1_460 {
            alpineStoneWall(from: middle - long * 0.62, to: middle + long * 0.62, side: -1, offset: 9.85, taper: 1.5, filled: false) { _ in 0.72 }
        }
        alpineStoneWall(from: 948, to: 978, side: 1, offset: 9.75, taper: 1.5, filled: false) { _ in 0.95 }
        alpineStoneWall(from: 1_418, to: 1_500, side: 1) { 1.6 + 0.6 * RaceNoise.value($0 / 20, 5, seed: 5) }
        let fall = alpineCliff(from: 100, to: 204, search: 84...118, notch: 150, seed: 61)
        if let lip = fall.min(by: { abs($0.0.x - 150) < abs($1.0.x - 150) }) { alpineWaterfall(lip.0, lip.1) }
        alpineCliff(from: -40, to: 122, search: 203...210, turned: true, seed: 73)
        scatter(150, seed: 9, offset: 11.6...70, spacing: 5, clearance: 11.4, where: { AlpineLand.slope($0.position) > 0.16 && AlpineLand.height($0.position) > -1.5 }) { spot, dice in
            let size = dice.float(0.7, spot.distance > 20 ? 3.4 : 1.7)
            alpineBoulder(at: spot.position, size: [size * dice.float(0.9, 1.5), size * dice.float(0.6, 1.0), size * dice.float(0.8, 1.2)], seed: spot.index)
            shade.soil(spot.position, radius: Double(size) * 1.1, strength: 0.7, verge: true)
        }
        for (x, y, size) in [(262.0, -52.0, 7.0), (276, -30, 9), (258, -14, 6), (288, -66, 8), (268, -86, 6), (296, -12, 10), (252, 34, 6), (282, 60, 9)] {
            for part in 0..<5 {
                let spot = SIMD2(x + size * 0.5 * cos(Double(part) * 1.7), y + size * 0.7 * sin(Double(part) * 2.3)), wide = Float(size) * (part == 0 ? 0.8 : 0.45)
                guard lane.locate(spot).distance > 16 + size else { continue }
                alpineBoulder(at: spot, size: [wide * 1.2, wide * 0.8, wide], seed: Int(x) + part, sink: 0.42)
                shade.soil(spot, radius: Double(wide) * 0.9, strength: 0.8, verge: true)
            }
        }
    }

    func alpineVillage() {
        for (index, (x, y, turn, kind)) in Self.alpineHomes.enumerated() {
            let spot = SIMD2(x, y)
            guard lane.locate(spot).distance > 9.8 + Double(max(kind.wide, kind.deep)) * 0.72 else { continue }
            let hit = lane.locate(spot)
            alpineHouse(at: spot, yaw: turn == 9 ? facing(from: spot, toward: lane.frame(at: hit.along - 46).position) : Float(turn), kind, seed: index + 1)
        }
        alpineChurch(at: SIMD2(166, -212), yaw: -0.95)
        let barn = AlpineHouse(wide: 6.5, deep: 8, floors: 1, balcony: false, barn: true)
        for (index, (x, y, turn)) in [(108.0, -120.0, 1.2), (100, -72, 0.7), (-200, 20, 1.4), (-196, -70, 1.8), (-192, -118, 1.3), (-244, -110, -1.4), (60, 205, 3.0), (-262, -60, -1.6), (92, -165, 2.6)].enumerated() {
            let spot = SIMD2(x, y)
            guard lane.locate(spot).distance > 16 else { continue }
            alpineHouse(at: spot, yaw: Float(turn), barn, seed: 60 + index)
        }
        alpineTimberFence(from: 78, to: 150, side: 1, offset: 13.0, seed: 3)
        alpineTimberFence(from: 228, to: 378, side: -1, offset: 12.6, seed: 4)
        alpineTimberFence(from: 1_512, to: 1_640, side: -1, offset: 13.2, seed: 5)
        alpineTimberFence(from: 1_690, to: 1_790, side: 1, offset: 13.4, seed: 6)
        alpineTimberFence(from: 1_690, to: 1_786, side: -1, offset: 13.0, seed: 7)
        var dice = RaceDice(52)
        for (x, y) in [(104.0, -96.0), (108, -88), (98, -84), (110, -52), (-186, -92), (-190, -84), (-182, -100), (-178, -140), (-184, -148), (150, -222), (-168, -238), (-176, -230), (118, -176)] {
            guard lane.locate(SIMD2(x, y)).distance > 12.5 else { continue }
            alpineHayBale(at: SIMD2(x, y), yaw: dice.float(0, 3))
        }
        for (along, side) in [(1_428.0, -1.0), (1_438, -1), (1_622, 1), (262, -1)] {
            let frame = lane.frame(at: along), spot = frame.plan(side * 15.5)
            guard lane.locate(spot).distance > 13, AlpineLand.slope(spot) < 0.25 else { continue }
            alpineLogStack(at: spot, yaw: Float(atan2(frame.forward.x, frame.forward.y)), length: 7)
        }
    }

    func alpineSnow() {
        alpineSnowBank(from: 846, to: 906, side: -1, seed: 3)
        alpineSnowBank(from: 906, to: 1_000, side: 1, offset: 11.2, deep: 5.2, tall: 1.35, seed: 4)
        alpineSnowBank(from: 950, to: 1_012, side: -1, offset: 11.0, seed: 6)
        alpineSnowBank(from: 1_062, to: 1_128, side: -1, offset: 11.0, seed: 9)
        let step = 2.4
        for row in 0..<220 {
            for column in 0..<250 {
                let spot = SIMD2(-300 + (Double(column) + 0.5 * Double(row % 2)) * step, 60 + Double(row) * step), patch = AlpineLand.snow(spot)
                guard patch > 0.10, AlpineLand.outside(spot) < 120 else { continue }
                let steep = AlpineLand.slope(spot)
                let hit = lane.locate(spot)
                guard steep < 0.62, hit.distance > 12.6, hit.distance > 64 || !(1_074...1_300).contains(hit.along) else { continue }
                if patch > 0.21 { shade.soil(spot, radius: 2.7, strength: Float(min(1, (patch - 0.16) * 5) * min(1, (0.66 - steep) * 8))) }
                else if patch > 0.14 { shade.soil(spot, radius: 2.2, strength: 0.62, verge: true) }
            }
        }
        scatter(620, seed: 81, from: 820, to: 1_330, offset: 12.4...60, spacing: 1.3, clearance: 12, where: { (0.07...0.23).contains(AlpineLand.snow($0.position)) && AlpineLand.slope($0.position) < 0.6 }) { spot, dice in
            plant(.dryGrass, at: spot.position, width: dice.float(0.7, 1.5), height: dice.float(0.3, 0.6), yaw: dice.float(0, 3), finish: leafFinish(tint: [1.25, 0.98, 0.66], name: "alpine.reed"), reach: .close, contact: false)
        }
        alpineSnowPoles(from: 646, to: 1_346)
        for (x, y, long) in [(40.0, 232.0, 21.0), (70, 240, 18), (18, 246, 24), (52, 258, 21), (88, 256, 15), (30, 272, 18), (-20, 226, 18), (-34, 242, 15), (64, 224, 15), (96, 218, 15)] {
            let spot = SIMD2(x, y), dx = AlpineLand.height(spot + SIMD2(4, 0)) - AlpineLand.height(spot - SIMD2(4, 0)), dy = AlpineLand.height(spot + SIMD2(0, 4)) - AlpineLand.height(spot - SIMD2(0, 4))
            guard dx * dx + dy * dy > 0.2, lane.locate(spot).distance > 16 else { continue }
            alpineSnowBridge(at: spot, along: simd_normalize(SIMD2(-dy, dx)), length: long)
        }
    }

    func alpineTrail() {
        alpineRoadSign(.bends, at: 338, side: -1)
        alpineRoadSign(.height, at: 1_096, side: -1, offset: 10.2)
        alpineRoadSign(.rockfall, at: 622, side: 1)
        alpineRoadSign(.snow, at: 836, side: -1, offset: 10.2)
        alpineRoadSign(.pass, at: 926, side: 1, offset: 11.4, width: 3.0, height: 1.5, lift: 2.5)
        alpineRoadSign(.trail, at: 420, side: 1, offset: 12.4, width: 1.5, height: 0.38, lift: 2.0)
        alpineRoadSign(.bends, at: 1_380, side: 1)
        alpineRoadSign(.rockfall, at: 1_060, side: 1, offset: 10.3)
    }

    func alpineEvents() {
        for (along, side, offset) in [(500.0, 1.0, 13.6), (1_520, -1, 13.4), (300, -1, 13.6)] {
            let frame = lane.frame(at: along), spot = frame.plan(side * offset)
            guard lane.locate(spot).distance > 11.5 else { continue }
            alpineShrine(at: spot, yaw: facing(from: spot, toward: lane.frame(at: along - 16).position))
        }
        for (along, side, offset, turn) in [(268.0, -1.0, 15.0, Float(0.3)), (1_578, 1, 15.6, -0.2), (1_712, -1, 16.4, 0.5), (1_452, -1, 15.4, 0.1)] {
            let frame = lane.frame(at: along), spot = frame.plan(side * offset)
            guard lane.locate(spot).distance > 13, AlpineLand.slope(spot) < 0.3 else { continue }
            alpineTrailer(at: spot, yaw: Float(atan2(frame.forward.x, frame.forward.y)) + turn)
        }
        for (middle, _) in Self.alpineViews { alpineLookout(at: middle + 4, side: -1) }
        for (index, (along, side, offset, wide)) in Self.alpineFanSpots.enumerated() {
            alpineFans(at: along, side: side, offset: offset, width: wide, seed: 500 + index)
        }
        alpineJetty(at: alpineLanding(from: SIMD2(-6, -176), toward: SIMD2(0, 1)), toward: SIMD2(0, 1))
        alpineJetty(at: alpineLanding(from: SIMD2(-176, -60), toward: SIMD2(1, -0.2)), toward: simd_normalize(SIMD2(1, -0.2)))
    }

    private func alpineLanding(from start: SIMD2<Double>, toward way: SIMD2<Double>) -> SIMD2<Double> {
        for step in 0..<120 {
            let spot = start + simd_normalize(way) * Double(step)
            if AlpineLand.height(spot) < Double(AlpineLand.lakeLevel) + 0.1 { return spot }
        }
        return start
    }

    func alpineForest() {
        let step = 5.4, reach = 440.0, count = Int(reach * 2 / step)
        let crowds = Self.alpineFanSpots.map { self.lane.frame(at: $0.0).plan($0.1 * $0.2) }
        var dice = RaceDice(4_177)
        for row in 0..<count {
            for column in 0..<count {
                let spot = SIMD2(-reach + (Double(column) + dice.roll()) * step, -reach + (Double(row) + dice.roll()) * step), chance = dice.roll(), size = dice.float(0.60, 1.24), pick = dice.roll()
                guard AlpineLand.outside(spot) < 212 else { continue }
                let hit = lane.locate(spot)
                guard hit.distance > 13.2, chance < alpineForestChance(spot, hit), !crowds.contains(where: { simd_distance($0, spot) < 9 }) else { continue }
                guard !Self.alpineHomes.contains(where: { abs($0.0 - spot.x) < 12 && abs($0.1 - spot.y) < 12 }), abs(spot.x - 166) > 16 || abs(spot.y + 212) > 16, alpineLineGap(spot) > 9 else { continue }
                var tall = 15 * size
                if hit.lateral < 0, hit.along > 646, hit.along < 1_400 {
                    let gap = Float(hit.height - ground.height(at: spot, hit: hit))
                    guard gap > 8.5 else { continue }
                    tall = min(tall, gap - 2.5 - Float(max(0, 60 - hit.distance)) * 0.05)
                }
                guard tall > 5 else { continue }
                let kind: AlpinePlant = pick < 0.27 ? .spruce1 : pick < 0.50 ? .spruce2 : pick < 0.69 ? .spruce3 : pick < 0.81 ? .spruce4 : pick < 0.845 ? .snag : .larch
                alpineTree(at: spot, height: tall, kind: kind, seed: row * 977 + column, near: hit.distance < 34, casts: hit.distance < 56)
            }
        }
        for (index, (middle, long)) in Self.alpineViews.enumerated() {
            for (end, tall) in [(-1.0, Float(17)), (1.0, 14.5)] {
                let frame = lane.frame(at: middle + end * long), spot = frame.plan(-13.4)
                guard lane.locate(spot).distance > 13 else { continue }
                alpineTree(at: spot, height: tall, kind: end < 0 ? .spruce3 : .larch, seed: 9_000 + index * 2 + (end > 0 ? 1 : 0), near: true)
            }
        }
        scatter(900, seed: 91, offset: 13...44, spacing: 2.2, clearance: 12.6, where: { spot in
            self.alpineForestChance(spot.position, self.lane.locate(spot.position)) > 0.34 && AlpineLand.snow(spot.position) < 0.12
        }) { spot, dice in
            let roll = dice.roll()
            if roll < 0.55 {
                let wide = dice.float(0.9, 1.7)
                alpineCard(.fern, at: spot.position, width: wide, height: wide * 0.62, yaw: dice.float(0, 3), reach: .close)
            } else if roll < 0.86 {
                alpineSprig(at: onGround(spot.position, ground, height: -0.2), height: dice.float(1.2, 3.4), turn: dice.float(0, 3), along: spot.position)
                shade.contact(spot.position, radius: 1.0, strength: 0.4)
            } else {
                let base = onGround(spot.position, ground, height: -0.1), r = dice.float(0.20, 0.34), tall = dice.float(0.3, 0.75)
                alpinePaint(.log, at: spot.position, reach: .close) { $0.tube(base, base + [0, tall, 0], radius: r * 1.25, tip: r, sides: 8) }
                alpinePaint(.cut, at: spot.position, reach: .close) { $0.tube(base + [0, tall - 0.02, 0], base + [0, tall + 0.01, 0], radius: r * 0.94, sides: 8, capped: true) }
            }
        }
    }

    private func alpineLineGap(_ spot: SIMD2<Double>) -> Double {
        zip(Self.alpineStops, Self.alpineStops.dropFirst()).map { one, two in
            let way = two.0 - one.0, t = max(0, min(1, simd_dot(spot - one.0, way) / simd_length_squared(way)))
            return simd_distance(spot, one.0 + way * t)
        }.min() ?? .infinity
    }

    func alpineForestChance(_ spot: SIMD2<Double>, _ hit: RaceLane.Hit) -> Double {
        let steep = AlpineLand.slope(spot), level = AlpineLand.height(spot)
        guard steep < 1.15, level > Double(AlpineLand.lakeLevel) + 1.1 else { return 0 }
        let patch = RaceNoise.layered(spot.x / 74, spot.y / 74, octaves: 3, seed: 12)
        var chance = max(0, min(0.62, (patch + 0.16) * 1.9))
        let outside = hit.lateral > 0, along = hit.along, away = hit.distance
        if !outside, away < 150, Self.alpineViews.contains(where: { abs($0.0 - along) < $0.1 + away * 0.18 }) { return away > 95 ? chance * 0.25 : 0 }
        if spot.y < -205, spot.y > -330, spot.x > -170, spot.x < 235 { chance *= spot.y > -262 ? 0.05 : 0.45 }
        if away < 42, along < 72 || along > 1_780 { return 0 }
        if !outside, along < 390 || along > 1_600 { chance *= away < 60 ? 0.10 : 0.35 }
        if outside, along > 118, along < 236, away < 62 { chance *= 0.10 }
        if outside, along > 640, along < 1_300, away > 24 { chance = max(chance, 0.34) }
        if along > 1_395, along < 1_500, away < 70, outside { chance = max(chance, 0.55) }
        if !outside, along > 640, along < 1_400 { chance = away < 40 ? 0 : max(chance * 0.8, 0.30) }
        if outside, along > 380, along < 660, away < 34 { chance *= 0.25 }
        if spot.x > 96, spot.x < 208, spot.y > 50, spot.y < 124 { chance *= abs(spot.x - 148) < 24 ? 0 : 0.20 }
        if along > 840, along < 1_110, away < 26 { chance *= 0.15 }
        return chance
    }

    private func alpineTrack(_ spot: SIMD2<Double>) -> Double {
        guard AlpineLand.slope(spot) > 0.30, AlpineLand.slope(spot) < 0.85 else { return 0 }
        let step = AlpineLand.height(spot) / 2.3 + 0.35 * RaceNoise.value(spot.x / 19, spot.y / 19, seed: 87)
        return step - step.rounded(.down) < 0.16 ? 1 : 0
    }

    func alpineMeadow() {
        for row in 0..<170 {
            for column in 0..<80 {
                let spot = SIMD2(236 + Double(column) * 1.3, -124 + Double(row) * 1.3)
                guard alpineTrack(spot) > 0.5, lane.locate(spot).distance > 15 else { continue }
                shade.soil(spot, radius: 1.15, strength: 0.52, verge: true)
            }
        }
        scatter(6_400, seed: 5, offset: 10.3...15.5, spacing: 0.62, clearance: 10.2) { spot, dice in alpineTuft(spot, &dice) }
        scatter(2_600, seed: 6, offset: 14...46, spacing: 1.6, clearance: 12) { spot, dice in alpineTuft(spot, &dice) }
        scatter(64, seed: 8, offset: 12.5...60, spacing: 5, clearance: 12.4, where: { AlpineLand.height($0.position) > 8 && AlpineLand.slope($0.position) < 0.55 && AlpineLand.snow($0.position) < 0.3 }) { spot, dice in
            let size = dice.float(1.7, 3.1)
            alpineCard(.mugo, at: spot.position, width: size, height: size * dice.float(0.62, 0.85), cards: 3, yaw: dice.float(0, 3), reach: .distant, sink: 0.12, contact: true)
        }
    }

    private func alpineTuft(_ spot: RaceSpot, _ dice: inout RaceDice) {
        guard AlpineLand.slope(spot.position) < 0.8, AlpineLand.height(spot.position) > -2.2, AlpineLand.snow(spot.position) < 0.10 else { return }
        guard alpineTrack(spot.position) < 0.5 else { return }
        let flowers = RaceNoise.layered(spot.position.x / 26, spot.position.y / 26, octaves: 2, seed: 44), roll = dice.roll()
        let kind: AlpinePlant = flowers > 0.06 && roll < 0.6 ? .meadow : roll > 0.95 ? .rose : roll > 0.90 ? .fern : .grass
        let width = kind == .rose ? dice.float(0.9, 1.7) : kind == .fern ? dice.float(1.0, 1.5) : dice.float(0.55, 1.15)
        alpineCard(kind, at: spot.position, width: width, height: width * dice.float(0.62, 0.95), yaw: dice.float(0, 3), reach: .detail, contact: kind == .rose)
    }
}
