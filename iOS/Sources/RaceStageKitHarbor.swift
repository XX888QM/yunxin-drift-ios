import simd

extension RaceRoadStyle {
    static var harbor: RaceRoadStyle {
        var style = RaceRoadStyle()
        style.ground = Layer(texture: "ground_concrete_diff.jpg", relief: "ground_concrete_norm.jpg", tint: [0.33, 0.35, 0.38], scale: 0.17)
        style.dryTint = [1.30, 1.24, 1.16]
        style.verge = Layer(texture: "ground_concrete_diff.jpg", tint: [0.42, 0.43, 0.45], scale: 0.3)
        style.vergeReach = 11.4
        style.rock = Layer(texture: "ground_concrete_diff.jpg", tint: [0.34, 0.35, 0.36], scale: 0.12)
        style.accent = Layer(texture: "road_asphalt_diff.jpg", tint: [0.55, 0.55, 0.58], scale: 0.3)
        style.asphalt = [0.74, 0.76, 0.80]
        style.dust = [0.10, 0.10, 0.105]
        style.edgePaint = [0.70, 0.70, 0.66]
        style.centrePaint = [0.74, 0.44, 0.05]
        style.kerb = (light: [0.035, 0.036, 0.04], strong: [0.80, 0.42, 0.012])
        style.sign = (face: [0.92, 0.56, 0.02], mark: [0.015, 0.015, 0.02])
        style.shade = [0.34, 0.40, 0.50]
        style.lamp = [3.1, 1.55, 0.52]
        style.wetness = 0.40
        style.barrier = .mixed
        style.relief.shape = { _, hit, height in
            guard height < -0.31, hit.distance < 40 else { return height }
            if hit.distance < 31 { return -0.3 }
            return -0.3 - 3.2 * min(1, (hit.distance - 31) / 1.2)
        }
        return style
    }
}

extension RaceStage {
    func layHarbor() throws {}
}
