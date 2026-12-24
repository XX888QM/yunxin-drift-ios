import simd

extension RaceRoadStyle {
    static var desert: RaceRoadStyle {
        var style = RaceRoadStyle()
        style.ground = Layer(texture: "desert_soil_diff.jpg", relief: "desert_soil_norm.jpg", tint: [1.12, 1.0, 0.92], scale: 0.24)
        style.dryTint = [1.22, 1.24, 1.22]
        style.verge.tint = [1.55, 1.02, 0.70]
        style.rock.tint = [1.25, 0.86, 0.72]
        style.rockSlope = [0.52, 0.70]
        style.accent = Layer(texture: "desert_dune_diff.jpg", tint: [1.24, 0.93, 0.74], scale: 0.125)
        style.relief = Relief()
        style.relief.shape = { spot, hit, height in
            guard hit.distance > 11, let wanted = DesertGround.shared?.height(at: spot) else { return height }
            return height + (wanted - height) * RaceTerrain.smoothstep(11, 17, hit.distance)
        }
        style.dust = [0.46, 0.30, 0.17]
        style.asphalt = [1.12, 1.04, 0.95]
        style.shade = [0.36, 0.37, 0.52]
        style.edgePaint = [0.62, 0.60, 0.55]
        style.centrePaint = [0.62, 0.60, 0.55]
        style.kerb = (light: [0.56, 0.52, 0.46], strong: [0.46, 0.020, 0.014])
        style.sign = (face: [0.95, 0.62, 0.02], mark: [0.02, 0.02, 0.02])
        style.crowd = [0.92, 0.84, 0.75]
        style.rail = [0.46, 0.43, 0.40]
        return style
    }
}

extension RaceStage {
    private func blowSand() {
        shade.layAccent(from: 938, to: 1_142, inner: 13, outer: 200, feather: 9)
        scatter(230, seed: 9, offset: 13...95, spacing: 9, clearance: 12) { spot, dice in
            for step in 0..<3 {
                let drift = Double(step) * dice.roll(2, 5)
                shade.soil(spot.position + SIMD2(drift * 0.9, drift * 0.4), radius: dice.roll(3, 8.5), strength: Float(dice.roll(0.55, 1)))
            }
        }
    }

    private func scree() {
        guard let land = DesertGround.shared else { return }
        for row in 1..<(land.rows - 1) {
            for column in 1..<(land.columns - 1) {
                let spot = land.low + SIMD2(Double(column), Double(row)) * land.step
                guard land.rock(at: spot) < 0.1, [SIMD2(1.0, 0), SIMD2(-1, 0), SIMD2(0, 1), SIMD2(0, -1)].contains(where: { land.rock(at: spot + $0 * land.step) > 0.4 }), lane.locate(spot).distance < 90 else { continue }
                let share = RaceNoise.value(spot.x / 7, spot.y / 7, seed: 12)
                shade.soil(spot, radius: 3.4 + share * 1.8, strength: Float(max(0.2, min(1, 0.62 + share * 0.5))), verge: true)
                shade.contact(spot, radius: 3.0, strength: 0.34)
            }
        }
    }

    func layDesert() throws {
        try raiseCanyon()
        blowSand()
        scree()
        plantDesert()
    }
}
