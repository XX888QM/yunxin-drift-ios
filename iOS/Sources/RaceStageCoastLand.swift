import Foundation
import simd

enum RaceCoastLand {
    static let level = -1.6
    static let bottom = -3.0
    static let terraceStart = 27.0
    static let terraceDepth = 10.6
    static let terraceRise = 4.6
    static let terraces = 5

    private static let shore: [(along: Double, reach: Double, cliff: Double)] = [
        (0, 30, 1), (70, 20, 1), (128, 20, 1), (306, 20.5, 1), (330, 36, 0.3), (348, 43, 0), (420, 46, 0), (508, 45, 0), (548, 50, 0.2), (606, 46, 0.5),
        (650, 32, 0.6), (712, 26, 0.8), (770, 32, 0.6), (822, 24, 0.9), (852, 19, 1), (1_110, 19, 1), (1_136, 40, 1), (1_170, 42, 1), (1_206, 26, 0.9),
        (1_234, 34, 1), (1_300, 34, 1), (1_322, 24, 1), (1_346, 20, 1), (1_520, 24, 1)]

    private static let cut: [(along: Double, rise: Double)] = [
        (0, 0), (596, 0), (650, 1.5), (700, 0.5), (800, 2), (836, 8), (872, 13), (930, 15), (1_010, 16), (1_066, 13), (1_104, 9), (1_140, 1), (1_170, 0), (1_520, 0)]

    private static let lap = 1_578.26

    private static func wrap(_ along: Double) -> Double { (along.truncatingRemainder(dividingBy: lap) + lap).truncatingRemainder(dividingBy: lap) }

    private static func blend(_ along: Double, count: Int, at: (Int) -> Double) -> (index: Int, next: Int, share: Double) {
        let spot = wrap(along)
        var index = count - 1
        while index > 0, at(index) > spot { index -= 1 }
        let next = (index + 1) % count, end = next == 0 ? at(0) + lap : at(next)
        return (index, next, RaceTerrain.smoothstep(at(index), end, spot))
    }

    static func shoreline(at along: Double) -> (reach: Double, cliff: Double) {
        let hit = blend(along, count: shore.count) { shore[$0].along }
        let a = shore[hit.index], b = shore[hit.next]
        return (a.reach + (b.reach - a.reach) * hit.share, a.cliff + (b.cliff - a.cliff) * hit.share)
    }

    static func cutting(at along: Double) -> Double {
        let hit = blend(along, count: cut.count) { cut[$0].along }
        return cut[hit.index].rise + (cut[hit.next].rise - cut[hit.index].rise) * hit.share
    }

    static func hill(_ spot: SIMD2<Double>) -> Double {
        func mound(_ x: Double, _ y: Double, _ wide: Double, _ deep: Double, _ height: Double) -> Double {
            let dx = (spot.x - x) / wide, dy = (spot.y - y) / deep
            return height * exp(-dx * dx - dy * dy)
        }
        let wave = RaceNoise.layered(spot.x / 62, spot.y / 62, octaves: 4, seed: 23)
        return mound(78, 18, 128, 92, 54) + mound(-70, 0, 92, 58, 32) + mound(-196, -58, 46, 40, 9) + max(-0.8, wave) * 9
    }

    private static let seafront: [SIMD2<Double>] = [[-233, -131], [-194, -138], [-156, -151.6], [-123, -174], [-87, -189.7], [-47, -194], [51, -194], [131, -193]]
    private static let seafrontLength = zip(seafront, seafront.dropFirst()).reduce(0) { $0 + simd_distance($1.0, $1.1) }

    static func town(_ spot: SIMD2<Double>, _ hit: RaceLane.Hit) -> (settled: Double, away: Double) {
        guard spot.x > -260, spot.x < 170, spot.y < -30 else { return (0, 0) }
        var best = Double.infinity, place = 0.0, gone = 0.0
        for index in 1..<seafront.count {
            let a = seafront[index - 1], way = seafront[index] - a, long = simd_length(way), t = max(0, min(1, simd_dot(spot - a, way) / (long * long)))
            let gap = simd_distance(spot, a + way * t)
            if gap < best {
                best = gap
                place = gone + long * t
            }
            gone += long
        }
        let ramp = RaceTerrain.smoothstep, along = wrap(hit.along)
        let ends = ramp(4, 32, place) * (1 - ramp(seafrontLength - 34, seafrontLength, place))
        return (ends * (along > 1_318 || along < 150 ? 1 : ramp(14, 50, hit.distance)), best)
    }

    static func terrace(_ away: Double) -> Double {
        let place = (away - terraceStart) / terraceDepth
        return (0..<terraces).reduce(0) { $0 + RaceTerrain.smoothstep(Double($1) + 0.10, Double($1) + 0.32, place) } * terraceRise
    }

    static func shape(_ spot: SIMD2<Double>, _ hit: RaceLane.Hit, _ height: Double) -> Double {
        let away = hit.distance
        guard away > 11 else { return height }
        let ramp = RaceTerrain.smoothstep
        guard hit.lateral > 0 else {
            let rise = cutting(at: hit.along)
            let wall = rise * ramp(14.5, 23, away)
            let slope = max(0, hill(spot)) * ramp(17, 104, away)
            let (settled, inland) = town(spot, hit)
            guard settled > 0 else { return height + wall + slope }
            let steps = terrace(inland) * (1 - ramp(92, 128, inland))
            return height + wall + slope + (max(steps, slope * ramp(84, 110, inland)) - slope) * settled
        }
        let (reach, cliff) = shoreline(at: hit.along)
        let wander = RaceNoise.layered(spot.x / 34, spot.y / 34, octaves: 3, seed: 31) * (3.0 - cliff * 1.9)
        let edge = max(17.5, reach + wander), road = hit.height - RaceTerrain.verge
        let dune = RaceNoise.layered(spot.x / 15, spot.y / 15, octaves: 3, seed: 47)
        let toe = level + 1.55, flat = min(1, max(0, (away - 23) / max(1, edge - 23)))
        let beach = away < 23 ? road + (toe - road) * ramp(12, 23, away) + dune * 0.45 * ramp(14, 20, away) : level + 1.55 * pow(1 - flat, 1.25) + dune * 0.45 * (1 - flat)
        let brink = edge - 6
        let crag = road + (level - 1.2 - road) * ramp(brink, edge + 0.5, away)
        var ground = beach + (crag - beach) * cliff
        if away > edge { ground = min(ground, level - (away - edge) * (0.042 + cliff * 0.10)) }
        ground = max(bottom, ground)
        return ground + (bottom - ground) * ramp(66, 79, away)
    }
}
