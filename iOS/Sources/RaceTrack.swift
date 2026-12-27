import Foundation
import simd

struct RaceTrack {
    static let startLine = 4.6
    static let gridHalfLength = 3.1
    static let gridHalfWidth = 1.55

    static func gridSlot(_ index: Int) -> (along: Double, lateral: Double) {
        (-Double(index) * 7, index.isMultiple(of: 2) ? 2.2 : -2.2)
    }

    func line(afterLaps laps: Int) -> Double {
        Self.startLine + length * Double(laps)
    }

    enum Theme { case coast, alpine, city, desert, harbor }

    struct Sample {
        let position: SIMD2<Double>
        let forward: SIMD2<Double>
        let height: Double
        let grade: Double
        let along: Double
        var right: SIMD2<Double> { SIMD2(forward.y, -forward.x) }
    }

    struct Nearest {
        let position: SIMD2<Double>
        let forward: SIMD2<Double>
        let distance: Double
        let along: Double
        let lateral: Double
        var tangent = SIMD2(0.0, 1.0)
    }

    let id: Int
    let name: String
    let subtitle: String
    let theme: Theme
    let unlockStars: Int
    let rivals: [RaceRival]
    let driftStars: [Int]
    let checkpointStartTime: Double
    let gateBonus: Int
    let points: [SIMD2<Double>]
    let heights: [Double]
    let distances: [Double]
    let length: Double
    let halfWidth: Double
    private(set) var curvature = [Double]()
    private var tangents = [SIMD2<Double>]()
    static let analysisStep = 2.0

    static func with(id: Int) -> RaceTrack { catalog[min(catalog.count - 1, max(0, id))] }

    init(id: Int, name: String, subtitle: String, theme: Theme, unlockStars: Int, rivals: [RaceRival], driftStars: [Int],
         checkpointStartTime: Double, gateBonus: Int, halfWidth: Double = 7.5, controls: [SIMD3<Double>]) {
        self.id = id
        self.halfWidth = halfWidth
        self.name = name
        self.subtitle = subtitle
        self.theme = theme
        self.unlockStars = unlockStars
        self.rivals = rivals
        self.driftStars = driftStars
        self.checkpointStartTime = checkpointStartTime
        self.gateBonus = gateBonus
        let count = controls.count
        func plan(_ vector: SIMD3<Double>) -> SIMD2<Double> { SIMD2(vector.x, vector.y) }
        let spans = controls.indices.map { simd_distance(plan(controls[$0]), plan(controls[($0 + 1) % count])) }
        let tangents = controls.indices.map { index -> SIMD3<Double> in
            let before = spans[(index + count - 1) % count]
            let after = spans[index]
            let incoming = (controls[index] - controls[(index + count - 1) % count]) / before
            let outgoing = (controls[(index + 1) % count] - controls[index]) / after
            return (incoming * after + outgoing * before) / (before + after)
        }
        var points = [SIMD2<Double>]()
        var heights = [Double]()
        for index in controls.indices {
            let next = (index + 1) % count
            let p1 = controls[index], p2 = controls[next]
            let m1 = tangents[index] * spans[index], m2 = tangents[next] * spans[index]
            let chord = atan2(p2.x - p1.x, p2.y - p1.y)
            let turn = abs(raceAngle(chord - atan2(m1.x, m1.y))) + abs(raceAngle(atan2(m2.x, m2.y) - chord))
            let steps = max(2, Int(max(spans[index] / 4, turn / 0.035).rounded(.up)))
            for step in 0..<steps {
                let t = Double(step) / Double(steps)
                let t2 = t * t, t3 = t2 * t
                let point = p1 * (2 * t3 - 3 * t2 + 1) + m1 * (t3 - 2 * t2 + t) + p2 * (3 * t2 - 2 * t3) + m2 * (t3 - t2)
                points.append(plan(point))
                heights.append(point.z)
            }
        }
        points.append(points[0])
        heights.append(heights[0])
        var distances = [0.0]
        for index in 1..<points.count {
            distances.append(distances.last! + simd_distance(points[index - 1], points[index]))
        }
        self.points = points
        self.heights = heights
        self.distances = distances
        self.length = distances.last!
        let pieces = points.count - 1
        let chords = (0..<pieces).map { simd_normalize(points[$0 + 1] - points[$0]) }
        self.tangents = (0...pieces).map { simd_normalize(chords[($0 + pieces - 1) % pieces] + chords[$0 % pieces]) }
        let analysisCount = Int((length / Self.analysisStep).rounded(.up))
        let raw = (0..<analysisCount).map { index -> Double in
            let distance = Double(index) * Self.analysisStep
            let before = sample(at: distance - 6).forward
            let after = sample(at: distance + 6).forward
            return raceAngle(atan2(after.x, after.y) - atan2(before.x, before.y)) / 12
        }
        curvature = raw.indices.map { index in
            (-2...2).reduce(0) { $0 + raw[(index + $1 + analysisCount) % analysisCount] } / 5
        }
    }

    func curvature(at distance: Double) -> Double {
        guard !curvature.isEmpty else { return 0 }
        return curvature[analysisIndex(at: distance)]
    }

    func corner(at distance: Double) -> Int? {
        guard !curvature.isEmpty else { return nil }
        let index = analysisIndex(at: distance)
        guard abs(curvature[index]) > 1 / Self.cornerRadius else { return nil }
        var start = index
        for _ in 0..<curvature.count {
            let previous = (start + curvature.count - 1) % curvature.count
            guard curvature[previous] * curvature[index] > 0, abs(curvature[previous]) > 1 / Self.cornerRadius else { break }
            start = previous
        }
        return start
    }

    static let cornerRadius = 90.0

    private func analysisIndex(at distance: Double) -> Int {
        min(curvature.count - 1, Int(wrapped(distance) / Self.analysisStep))
    }

    func speedProfile(lateralGrip: Double, topSpeed: Double, braking: Double) -> [Double] {
        var speeds = curvature.map { min(topSpeed, (lateralGrip / max(abs($0), 0.0001)).squareRoot()) }
        guard speeds.count > 1 else { return speeds }
        for _ in 0..<2 {
            for index in speeds.indices.reversed() {
                let next = speeds[(index + 1) % speeds.count]
                speeds[index] = min(speeds[index], (next * next + 2 * braking * Self.analysisStep).squareRoot())
            }
        }
        return speeds
    }

    func sample(at distance: Double) -> Sample {
        let (low, t) = segment(at: distance)
        let delta = points[low + 1] - points[low]
        let rise = heights[low + 1] - heights[low]
        return Sample(position: points[low] + delta * t, forward: tangent(low, t),
                      height: heights[low] + rise * t, grade: rise / (distances[low + 1] - distances[low]),
                      along: distances[low] + (distances[low + 1] - distances[low]) * t)
    }

    func height(at distance: Double) -> Double {
        let (low, t) = segment(at: distance)
        return heights[low] + (heights[low + 1] - heights[low]) * t
    }

    private func tangent(_ index: Int, _ t: Double) -> SIMD2<Double> {
        simd_normalize(tangents[index] * (1 - t) + tangents[index + 1] * t)
    }

    private func wrapped(_ distance: Double) -> Double {
        ((distance.isFinite ? distance : 0).truncatingRemainder(dividingBy: length) + length).truncatingRemainder(dividingBy: length)
    }

    private func segment(at distance: Double) -> (index: Int, t: Double) {
        let wrapped = wrapped(distance)
        var low = 0
        var high = distances.count - 1
        while low + 1 < high {
            let middle = (low + high) / 2
            if distances[middle] <= wrapped { low = middle } else { high = middle }
        }
        return (low, (wrapped - distances[low]) / (distances[low + 1] - distances[low]))
    }

    func nearest(to position: SIMD2<Double>, nearAlong: Double? = nil) -> Nearest {
        let segmentCount = points.count - 1
        guard segmentCount > 0 else {
            return Nearest(position: .zero, forward: SIMD2(0, 1), distance: 0, along: 0, lateral: 0)
        }
        var bestSquared = Double.infinity
        var best = (index: 0, t: 0.0)
        var result = Nearest(position: points[0], forward: sample(at: 0).forward, distance: 0, along: 0, lateral: 0)

        @inline(__always)
        func testSegment(_ index: Int) {
            let delta = points[index + 1] - points[index]
            let lengthSquared = simd_length_squared(delta)
            guard lengthSquared > 0 else { return }
            let t = min(1, max(0, simd_dot(position - points[index], delta) / lengthSquared))
            let projected = points[index] + delta * t
            let squared = simd_length_squared(position - projected)
            if squared < bestSquared {
                bestSquared = squared
                let segLength = sqrt(lengthSquared)
                let forward = delta / segLength
                let right = SIMD2(forward.y, -forward.x)
                let away = sqrt(squared)
                best = (index, t)
                result = Nearest(position: projected, forward: forward, distance: away,
                                 along: distances[index] + segLength * t,
                                 lateral: simd_dot(position - projected, right) < 0 ? -away : away)
            }
        }

        if let nearAlong, nearAlong.isFinite, segmentCount > 64 {
            let center = segment(at: nearAlong).index
            let window = 24
            for offset in -window...window {
                testSegment((center + offset + segmentCount) % segmentCount)
            }
            let acceptRadius = halfWidth + 8
            if bestSquared <= acceptRadius * acceptRadius {
                result.tangent = tangent(best.index, best.t)
                return result
            }
        }
        for index in 0..<segmentCount { testSegment(index) }
        result.tangent = tangent(best.index, best.t)
        return result
    }
}

func raceAngle(_ value: Double) -> Double {
    atan2(sin(value), cos(value))
}
