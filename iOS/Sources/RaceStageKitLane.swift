import Foundation
import simd

struct RaceLane: Sendable {
    struct Frame: Sendable {
        var position: SIMD2<Double>
        var right: SIMD2<Double>
        var forward: SIMD2<Double>
        var height: Double
        var along: Double
        var grade: Double
        var curvature: Double

        func plan(_ offset: Double) -> SIMD2<Double> { position + right * offset }

        func point(_ offset: Double, _ rise: Float = 0) -> SIMD3<Float> {
            let spot = plan(offset)
            return [Float(spot.x), Float(height) + rise, Float(spot.y)]
        }

        func local(_ offset: Double = 0, _ rise: Float = 0) -> RaceFrame {
            RaceFrame(origin: point(offset, rise), right: [Float(right.x), 0, Float(right.y)], forward: [Float(forward.x), 0, Float(forward.y)])
        }
    }

    struct Hit: Sendable {
        var along: Double
        var lateral: Double
        var distance: Double
        var height: Double
    }

    let length: Double
    let step: Double
    let frames: [Frame]
    let line: [Double]
    let low: SIMD2<Double>
    let high: SIMD2<Double>
    private let cell = 24.0
    private let columns: Int
    private let rows: Int
    private let buckets: [[Int32]]

    init(track: RaceTrack) {
        length = track.length
        let count = max(24, Int(track.length.rounded()))
        step = track.length / Double(count)
        let spacing = step
        frames = (0..<count).map { index in
            let along = Double(index) * spacing
            let sample = track.sample(at: along)
            let ahead = track.sample(at: along + 2), behind = track.sample(at: along - 2)
            let forward = simd_normalize(ahead.position - behind.position)
            return Frame(position: sample.position, right: SIMD2(forward.y, -forward.x), forward: forward, height: sample.height,
                         along: along, grade: sample.grade, curvature: track.curvature(at: along))
        }
        var low = SIMD2<Double>(repeating: .infinity), high = SIMD2<Double>(repeating: -.infinity)
        for frame in frames {
            low = simd_min(low, frame.position)
            high = simd_max(high, frame.position)
        }
        self.low = low
        self.high = high
        columns = Int((high.x - low.x) / cell) + 1
        rows = Int((high.y - low.y) / cell) + 1
        var buckets = [[Int32]](repeating: [], count: columns * rows)
        for (index, frame) in frames.enumerated() {
            let c = min(columns - 1, Int((frame.position.x - low.x) / cell)), r = min(rows - 1, Int((frame.position.y - low.y) / cell))
            buckets[r * columns + c].append(Int32(index))
        }
        self.buckets = buckets
        line = Self.racingLine(frames: frames, limit: 5.2)
    }

    subscript(index: Int) -> Frame { frames[((index % frames.count) + frames.count) % frames.count] }

    func frame(at along: Double) -> Frame {
        let wrapped = (along.truncatingRemainder(dividingBy: length) + length).truncatingRemainder(dividingBy: length)
        let place = wrapped / step, base = Int(place), t = place - Double(base)
        let a = self[base], b = self[base + 1]
        let forward = simd_normalize(a.forward + (b.forward - a.forward) * t)
        return Frame(position: a.position + (b.position - a.position) * t, right: SIMD2(forward.y, -forward.x), forward: forward,
                     height: a.height + (b.height - a.height) * t, along: wrapped, grade: a.grade + (b.grade - a.grade) * t,
                     curvature: a.curvature + (b.curvature - a.curvature) * t)
    }

    func racing(at along: Double) -> Double {
        let wrapped = (along.truncatingRemainder(dividingBy: length) + length).truncatingRemainder(dividingBy: length)
        let place = wrapped / step, base = Int(place), t = place - Double(base)
        return line[base % line.count] * (1 - t) + line[(base + 1) % line.count] * t
    }

    func locate(_ spot: SIMD2<Double>) -> Hit {
        let column = max(0, min(columns - 1, Int((spot.x - low.x) / cell))), row = max(0, min(rows - 1, Int((spot.y - low.y) / cell)))
        let inside = spot.x >= low.x && spot.y >= low.y && spot.x <= high.x && spot.y <= high.y
        var best = -1, bestSquared = Double.infinity, ring = 0
        let limit = max(columns, rows)
        while ring <= limit {
            var r = row - ring
            while r <= row + ring {
                if r >= 0, r < rows {
                    let stride = r == row - ring || r == row + ring ? 1 : max(1, ring * 2)
                    var c = column - ring
                    while c <= column + ring {
                        if c >= 0, c < columns {
                            for index in buckets[r * columns + c] {
                                let squared = simd_distance_squared(frames[Int(index)].position, spot)
                                if squared < bestSquared {
                                    bestSquared = squared
                                    best = Int(index)
                                }
                            }
                        }
                        c += stride
                    }
                }
                r += 1
            }
            let safe = Double(ring) * cell
            if best >= 0, ring > 0, !inside || bestSquared <= safe * safe { break }
            ring += 1
        }
        guard best >= 0 else { return Hit(along: 0, lateral: 0, distance: .infinity, height: 0) }
        if !inside {
            var index = 0
            while index < frames.count {
                let squared = simd_distance_squared(frames[index].position, spot)
                if squared < bestSquared {
                    bestSquared = squared
                    best = index
                }
                index += 4
            }
            let centre = best
            for index in (centre - 4)...(centre + 4) {
                let squared = simd_distance_squared(self[index].position, spot)
                if squared < bestSquared {
                    bestSquared = squared
                    best = ((index % frames.count) + frames.count) % frames.count
                }
            }
        }
        let at = frames[best]
        let travel = simd_dot(spot - at.position, at.forward)
        let other = self[travel >= 0 ? best + 1 : best - 1]
        let segment = other.position - at.position
        let t = max(0, min(1, simd_dot(spot - at.position, segment) / max(1e-9, simd_length_squared(segment))))
        let foot = at.position + segment * t
        let right = simd_normalize(at.right + (other.right - at.right) * t)
        let gap = spot - foot
        let distance = simd_length(gap)
        let lateral = simd_dot(gap, right)
        return Hit(along: at.along + (travel >= 0 ? t : -t) * step, lateral: lateral < 0 ? -distance : distance, distance: distance,
                   height: at.height + (other.height - at.height) * t)
    }

    private static func racingLine(frames: [Frame], limit: Double) -> [Double] {
        let stride = 6
        let count = frames.count / stride
        guard count > 12 else { return Array(repeating: 0, count: frames.count) }
        let nodes = (0..<count).map { frames[$0 * frames.count / count] }
        var offsets = [Double](repeating: 0, count: count)
        var points = nodes.map(\.position)
        for _ in 0..<900 {
            for index in 0..<count {
                let a = points[(index + count - 2) % count], b = points[(index + count - 1) % count]
                let c = points[(index + 1) % count], d = points[(index + 2) % count]
                let calm = (b * 4 + c * 4 - a - d) / 6 * 0.94 + (b + c) / 2 * 0.06
                let wanted = simd_dot(calm - nodes[index].position, nodes[index].right)
                let next = offsets[index] + (wanted - offsets[index]) * 1.3
                offsets[index] = max(-limit, min(limit, next))
                points[index] = nodes[index].plan(offsets[index])
            }
        }
        return frames.indices.map { index in
            let place = Double(index) * Double(count) / Double(frames.count)
            let base = Int(place) % count, t = place - Double(Int(place))
            let s = t * t * (3 - 2 * t)
            return offsets[base] * (1 - s) + offsets[(base + 1) % count] * s
        }
    }
}

struct RaceNoise: Sendable {
    static func value(_ x: Double, _ y: Double, seed: Int = 0) -> Double {
        let fx = x.rounded(.down), fy = y.rounded(.down)
        let ix = Int(fx), iy = Int(fy)
        let tx = x - fx, ty = y - fy
        let sx = tx * tx * tx * (tx * (tx * 6 - 15) + 10), sy = ty * ty * ty * (ty * (ty * 6 - 15) + 10)
        let a = hash(ix, iy, seed), b = hash(ix + 1, iy, seed), c = hash(ix, iy + 1, seed), d = hash(ix + 1, iy + 1, seed)
        let low = a + (b - a) * sx, high = c + (d - c) * sx
        return (low + (high - low) * sy) * 2 - 1
    }

    static func layered(_ x: Double, _ y: Double, octaves: Int = 3, seed: Int = 0) -> Double {
        var total = 0.0, weight = 0.5, frequency = 1.0
        for octave in 0..<octaves {
            total += value(x * frequency, y * frequency, seed: seed + octave * 17) * weight
            weight *= 0.5
            frequency *= 2.03
        }
        return total
    }

    private static func hash(_ x: Int, _ y: Int, _ seed: Int) -> Double {
        var value = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263 &+ seed &* 1_274_126_177)
        value = (value ^ (value >> 13)) &* 1_274_126_177
        return Double((value ^ (value >> 16)) & 0xFFFF) / 65_535
    }
}

struct RaceDice {
    private var state: UInt64
    init(_ seed: Int) { state = UInt64(bitPattern: Int64(seed)) &* 0x9E37_79B9_7F4A_7C15 &+ 0xD1B5_4A32_D192_ED03 }

    mutating func roll() -> Double {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Double(state >> 11) / Double(1 << 53)
    }

    mutating func roll(_ low: Double, _ high: Double) -> Double { low + (high - low) * roll() }
    mutating func float(_ low: Float, _ high: Float) -> Float { low + (high - low) * Float(roll()) }
    mutating func pick(_ count: Int) -> Int { min(count - 1, Int(roll() * Double(count))) }
}
