import RealityKit
import UIKit
import simd

struct RaceLook {
    var bloomThreshold: Float = 0.82
    var bloomStrength: Float = 0.5
    var exposure: Float = 1
    var contrast: Float = 1.12
    var saturation: Float = 1.16
    var vignette: Float = 0.24
    var lift = SIMD3<Float>(0, 0, 0)
    var gain = SIMD3<Float>(1, 1, 1)
    var bloomKnee: Float = 0.18
    var shadowTint = SIMD3<Float>(1, 1, 1)
    var highlightTint = SIMD3<Float>(1, 1, 1)
    var grain: Float = 0.006
    var occlusion: Float = 0.9
    var occlusionRadius: Float = 0.9
    var motionBlur: Float = 1
    var fringe: Float = 0.6
    var sunGlow: Float = 1
    var sunShafts: Float = 1
    var flare: Float = 0.6
    var reflectionStrength: Float = 1
    var floorReflection: Float = 0
    var headlights: Float = 0
}

struct RaceFog {
    var color = SIMD3<Float>(0.6, 0.7, 0.8)
    var sunColor = SIMD3<Float>(1, 0.8, 0.6)
    var density: Float = 0
    var start: Float = 30
    var heightFalloff: Float = 0.02
    var maximum: Float = 0.85
    var baseHeight: Float = 0
    var sunSharpness: Float = 8
    var sky: Float = 0.6
}

struct RaceAtmosphere {
    var environment: String
    var showsSkybox = true
    var lightingExponent: Float = 0
    var carLight: Float = 0.35
    var sky: UIColor
    var sunDirection = SIMD3<Float>(40, 65, 25)
    var sunIntensity: Float
    var sunColor: UIColor
    var waterLevel = 0.0
    var night = false
    var wetness: Float = 0
    var fog = RaceFog()
    var look = RaceLook()

    init(environment: String, sky: UIColor, sunIntensity: Float, sunColor: UIColor) {
        self.environment = environment
        self.sky = sky
        self.sunIntensity = sunIntensity
        self.sunColor = sunColor
        fog.color = Self.linear(sky) * 0.85
        fog.sunColor = Self.linear(sunColor)
        fog.density = 0.0014
    }

    private static func linear(_ color: UIColor) -> SIMD3<Float> {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: nil)
        return SIMD3(Float(pow(max(0, red), 2.2)), Float(pow(max(0, green), 2.2)), Float(pow(max(0, blue), 2.2)))
    }

    @MainActor static func make(for track: RaceTrack) -> RaceAtmosphere {
        if track.id == RaceTrack.arena.id { return .pad }
        switch track.theme {
        case .coast: return .coast
        case .alpine: return .alpine
        case .city: return .city
        case .desert: return .desert
        case .harbor:
            var dusk = RaceAtmosphere.harbor
            dusk.carLight = 0.9
            return dusk
        }
    }

    static var showroom: RaceLook {
        var look = RaceLook()
        look.bloomThreshold = 0.9
        look.bloomStrength = 0.28
        look.vignette = 0.3
        look.floorReflection = 0.5
        look.contrast = 1.04
        look.saturation = 1.08
        look.exposure = 1.16
        return look
    }
}
