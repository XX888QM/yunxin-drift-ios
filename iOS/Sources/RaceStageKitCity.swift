import simd

extension RaceRoadStyle {
    static var city: RaceRoadStyle {
        var style = RaceRoadStyle()
        style.ground = Layer(texture: "ground_concrete_diff.jpg", relief: "ground_concrete_norm.jpg", tint: [0.42, 0.44, 0.52], scale: 0.22)
        style.dryTint = [0.62, 0.66, 0.76]
        style.verge = Layer(texture: "ground_concrete_diff.jpg", tint: [0.40, 0.42, 0.48], scale: 0.4)
        style.vergeReach = 11.6
        style.relief.shape = RaceCityRiver.bed
        style.asphalt = [0.40, 0.42, 0.50]
        style.dust = [0.07, 0.072, 0.085]
        style.kerb = (light: [0.70, 0.72, 0.75], strong: [0.01, 0.26, 0.40])
        style.sign = (face: [0.01, 0.06, 0.16], mark: [0.95, 0.42, 0.03])
        style.shade = [0.7, 0.72, 0.8]
        style.lamp = [3.6, 2.5, 1.5]
        style.wetness = 0.30
        style.barrier = .concrete
        return style
    }
}

extension RaceStage {
    func layCity() throws {}
}
