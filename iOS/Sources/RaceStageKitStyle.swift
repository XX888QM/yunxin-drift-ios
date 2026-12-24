import Foundation
import simd

struct RaceRoadStyle: Sendable {
    struct Layer: Sendable {
        var texture: String
        var relief: String?
        var tint = SIMD3<Float>(1, 1, 1)
        var scale: Float = 0.33
    }

    struct Relief: Sendable {
        var ripple = 0.0
        var hills = 0.0
        var hillStart = 14.0
        var hillFull = 48.0
        var hillScale = 95.0
        var hillBias = 0.1
        var shape: (@Sendable (SIMD2<Double>, RaceLane.Hit, Double) -> Double)?
    }

    enum Barrier: Sendable { case rail, concrete, mixed }

    var ground = Layer(texture: "ground_turf_diff.jpg", relief: "ground_turf_norm.jpg")
    var dryTint = SIMD3<Float>(1, 1, 1)
    var verge = Layer(texture: "ground_gravel_diff.jpg", scale: 0.55)
    var vergeReach = 13.0
    var rock = Layer(texture: "rock_diff.jpg", scale: 0.12)
    var rockSlope = SIMD2<Float>(0.70, 0.84)
    var accent = Layer(texture: "ground_sand_diff.jpg", scale: 0.25)
    var relief = Relief()
    var asphalt = SIMD3<Float>(1, 1, 1)
    var dust = SIMD3<Float>(0.24, 0.21, 0.17)
    var edgePaint = SIMD3<Float>(0.72, 0.72, 0.70)
    var centrePaint = SIMD3<Float>(0.72, 0.72, 0.70)
    var kerb = (light: SIMD3<Float>(0.80, 0.80, 0.78), strong: SIMD3<Float>(0.52, 0.028, 0.022))
    var sign = (face: SIMD3<Float>(0.86, 0.86, 0.84), mark: SIMD3<Float>(0.60, 0.02, 0.015))
    var shade = SIMD3<Float>(0.24, 0.28, 0.38)
    var lamp = SIMD3<Float>(1, 0.72, 0.42)
    var wetness: Float = 0
    var barrier = Barrier.rail
    var rail = SIMD3<Float>(0.50, 0.51, 0.53)
    var crowd = SIMD3<Float>(1, 1, 1)
    var pits = true

    static func make(for track: RaceTrack) -> RaceRoadStyle {
        if track.id == RaceTrack.arena.id { return .pad }
        switch track.theme {
        case .coast: return .coast
        case .alpine: return .alpine
        case .city: return .city
        case .desert: return .desert
        case .harbor: return .harbor
        }
    }
}
