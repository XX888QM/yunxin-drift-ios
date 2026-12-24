import RealityKit
import UIKit
import simd

extension RaceAtmosphere {
    static var alpine: RaceAtmosphere {
        var value = RaceAtmosphere(environment: "alpine_morning", sky: UIColor(red: 0.50, green: 0.64, blue: 0.84, alpha: 1),
                                   sunIntensity: 5_000, sunColor: UIColor(red: 1.0, green: 0.86, blue: 0.69, alpha: 1))
        value.sunDirection = [-0.85, 0.32, -0.53]
        value.lightingExponent = 0
        value.fog.color = [0.46, 0.58, 0.78]
        value.fog.sunColor = [1.10, 0.80, 0.54]
        value.fog.density = 0.0019
        value.fog.start = 45
        value.fog.baseHeight = 0
        value.fog.heightFalloff = 0.055
        value.fog.maximum = 0.40
        value.fog.sunSharpness = 5
        value.fog.sky = 0.30
        value.look.sunGlow = 0.8
        value.look.exposure = 1.42
        value.look.vignette = 0.14
        value.look.contrast = 1.10
        value.look.saturation = 1.08
        value.look.shadowTint = [0.94, 1.0, 1.09]
        value.look.highlightTint = [1.05, 1.0, 0.94]
        return value
    }
}

extension RaceStage {
    func makeAlpine(_ track: RaceTrack, ground: RaceTerrain) throws {
        try alpineSky()
        try alpineBackdrop()
        try alpineLake()
        alpineShore()
        try alpineMist()
    }
}
