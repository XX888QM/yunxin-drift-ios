import Foundation
import simd

struct RaceLine {
    static let spacing = 4.0
    static let margin = 2.9

    private static let catalog = RaceTrack.catalog.map { RaceLine(track: $0) }

    static func through(_ track: RaceTrack) -> RaceLine {
        catalog.indices.contains(track.id) ? catalog[track.id] : RaceLine(track: track, sweeps: 0)
    }

    private let length: Double
    private let step: Double
    private var offsets: [Double]
    private var bends: [Double]
    private var strides: [Double]

    init(track: RaceTrack, sweeps: Int = 70) {
        length = track.length
        let count = max(32, Int(track.length / Self.spacing / 8) * 8)
        step = track.length / Double(count)
        let samples = (0..<count).map { track.sample(at: Double($0) * track.length / Double(count)) }
        let normals = samples.map(\.right)
        let limit = track.halfWidth - Self.margin
        var offsets = [Double](repeating: 0, count: count)
        var points = samples.map(\.position)
        if sweeps > 0 {
            for skip in [8, 4, 2, 1] {
                for index in stride(from: 0, to: count, by: skip * 2) where skip < 8 {
                    let middle = (index + skip) % count
                    offsets[middle] = (offsets[index] + offsets[(index + skip * 2) % count]) / 2
                    points[middle] = samples[middle].position + normals[middle] * offsets[middle]
                }
                for _ in 0..<sweeps {
                    for index in stride(from: 0, to: count, by: skip) {
                        let near = points[(index + skip) % count] + points[(index + count - skip) % count]
                        let far = points[(index + skip * 2) % count] + points[(index + count - skip * 2) % count]
                        let pull = simd_dot(far - near * 4 + points[index] * 6, normals[index]) / 6
                        offsets[index] = min(limit, max(-limit, offsets[index] - pull))
                        points[index] = samples[index].position + normals[index] * offsets[index]
                    }
                }
            }
        }
        self.offsets = offsets
        var bends = [Double](repeating: 0, count: count)
        var strides = [Double](repeating: 0, count: count)
        for index in 0..<count {
            let incoming = points[index] - points[(index + count - 1) % count]
            let outgoing = points[(index + 1) % count] - points[index]
            let turned = raceAngle(atan2(outgoing.x, outgoing.y) - atan2(incoming.x, incoming.y))
            strides[index] = simd_length(outgoing)
            bends[index] = turned / max(0.5, (simd_length(incoming) + simd_length(outgoing)) / 2)
        }
        self.bends = (0..<count).map { index in
            (bends[(index + count - 1) % count] + bends[index] * 2 + bends[(index + 1) % count]) / 4
        }
        self.strides = strides
    }

    func offset(at distance: Double) -> Double { value(offsets, at: distance) }
    func bend(at distance: Double) -> Double { value(bends, at: distance) }

    func speeds(lateralGrip: Double, topSpeed: Double, braking: Double) -> [Double] {
        var speeds = bends.map { min(topSpeed, (lateralGrip / max(abs($0), 0.0001)).squareRoot()) }
        for _ in 0..<2 {
            for index in speeds.indices.reversed() {
                let next = speeds[(index + 1) % speeds.count]
                speeds[index] = min(speeds[index], (next * next + 2 * braking * strides[index]).squareRoot())
            }
        }
        return speeds
    }

    func value(_ values: [Double], at distance: Double) -> Double {
        let wrapped = (distance.truncatingRemainder(dividingBy: length) + length).truncatingRemainder(dividingBy: length) / step
        let low = min(values.count - 1, Int(wrapped))
        let share = wrapped - Double(low)
        return values[low] * (1 - share) + values[(low + 1) % values.count] * share
    }
}
