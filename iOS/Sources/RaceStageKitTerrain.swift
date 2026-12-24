import Foundation
import RealityKit
import simd

struct RaceTerrain: Sendable {
    static let verge = 0.3

    let base: Double
    let falloff: ClosedRange<Double>
    let interiorFalls: Bool
    let outsideSign: Double
    let minimum: SIMD2<Double>
    let maximum: SIMD2<Double>
    let lane: RaceLane
    let relief: RaceRoadStyle.Relief
    private let points: [SIMD2<Double>]
    private let corner: SIMD2<Double>
    private let spacing = 6.0
    private let columns: Int
    private let rows: Int
    private var field: [Float]

    init(track: RaceTrack) {
        let lane = RaceLane(track: track)
        self.lane = lane
        relief = RaceRoadStyle.make(for: track).relief
        let count = max(8, Int(track.length / 5))
        let samples = (0..<count).map { track.sample(at: Double($0) / Double(count) * track.length) }
        points = samples.map(\.position)
        minimum = points.reduce(SIMD2(repeating: .infinity)) { simd_min($0, $1) }
        maximum = points.reduce(SIMD2(repeating: -.infinity)) { simd_max($0, $1) }
        let plan = points
        let area = plan.indices.reduce(0.0) { total, index in
            let a = plan[index], b = plan[(index + 1) % plan.count]
            return total + a.x * b.y - b.x * a.y
        }
        outsideSign = area >= 0 ? 1 : -1
        let lowest = samples.map(\.height).min() ?? 0
        switch track.theme {
        case .coast:
            base = -3
            falloff = 24...80
            interiorFalls = false
        case .harbor:
            base = -3.5
            falloff = 26...40
            interiorFalls = false
        default:
            base = lowest - Self.verge
            falloff = 70...260
            interiorFalls = true
        }
        let margin = falloff.upperBound + 20
        corner = minimum - margin
        columns = Int(((maximum.x - minimum.x + margin * 2) / spacing).rounded(.up)) + 1
        rows = Int(((maximum.y - minimum.y + margin * 2) / spacing).rounded(.up)) + 1
        field = Array(repeating: Float(base), count: columns * rows)
        let flat = track.heights.allSatisfy { abs($0 - track.heights[0]) < 0.01 }
        let px = samples.map { Float($0.position.x) }, py = samples.map { Float($0.position.y) }, ph = samples.map { Float($0.height) }
        var next = field
        for row in 0..<rows {
            for column in 0..<columns {
                let spot = corner + SIMD2(Double(column), Double(row)) * spacing
                let outsideBox = simd_max(minimum - spot, spot - maximum)
                guard max(outsideBox.x, outsideBox.y) <= falloff.upperBound else { continue }
                var level = ph[0]
                if !flat {
                    var weighted: Float = 0, weights: Float = 0
                    let x = Float(spot.x), y = Float(spot.y)
                    px.withUnsafeBufferPointer { px in
                        py.withUnsafeBufferPointer { py in
                            ph.withUnsafeBufferPointer { ph in
                                for index in 0..<px.count {
                                    let dx = px[index] - x, dy = py[index] - y
                                    let near = 1 / (dx * dx + dy * dy + 9)
                                    let weight = near * near * near * 1e6
                                    weighted += weight * ph[index]
                                    weights += weight
                                }
                            }
                        }
                    }
                    level = weighted / weights
                }
                let hit = lane.locate(spot)
                var height = Double(level) - Self.verge
                if relief.hills > 0 {
                    let wave = RaceNoise.layered(spot.x / relief.hillScale, spot.y / relief.hillScale, octaves: 3, seed: track.id + 5)
                    height += max(0, wave + relief.hillBias) * 2 * relief.hills * Self.smoothstep(relief.hillStart, relief.hillFull, hit.distance)
                }
                if hit.distance > falloff.lowerBound, interiorFalls || !contains(spot) {
                    height += (base - height) * Self.smoothstep(falloff.lowerBound, falloff.upperBound, hit.distance)
                }
                next[row * columns + column] = Float(height)
            }
        }
        field = next
    }

    var reach: Double { falloff.upperBound + 20 }

    func height(at position: SIMD2<Double>) -> Double {
        let outsideBox = simd_max(minimum - position, position - maximum)
        if max(outsideBox.x, outsideBox.y) > falloff.upperBound { return base }
        return height(at: position, hit: lane.locate(position))
    }

    func height(at position: SIMD2<Double>, hit: RaceLane.Hit) -> Double {
        let place = (position - corner) / spacing
        let column = max(0, min(columns - 2, Int(place.x))), row = max(0, min(rows - 2, Int(place.y)))
        let tx = max(0, min(1, place.x - Double(column))), ty = max(0, min(1, place.y - Double(row)))
        let start = row * columns + column
        let low = Double(field[start]) * (1 - tx) + Double(field[start + 1]) * tx
        let high = Double(field[start + columns]) * (1 - tx) + Double(field[start + columns + 1]) * tx
        var height = low + (high - low) * ty
        if relief.ripple > 0, hit.distance > 11.5 {
            let share = Self.smoothstep(11.5, 34, hit.distance) * (1 - Self.smoothstep(falloff.upperBound * 0.55, falloff.upperBound, hit.distance))
            let wave = RaceNoise.layered(position.x / 13, position.y / 13, octaves: 3, seed: 71)
            height += wave * relief.ripple * (0.12 + 0.88 * share) * min(1, (hit.distance - 11.5) / 3) * (share > 0 ? 1 : 0)
        }
        if let shape = relief.shape { height = shape(position, hit, height) }
        if hit.distance < 20 {
            let drop = Self.verge - (Self.verge - 0.13) * Self.smoothstep(9.5, 12.5, hit.distance)
            height += (hit.height - drop - height) * (1 - Self.smoothstep(11, 20, hit.distance))
        }
        return height
    }

    func contains(_ position: SIMD2<Double>) -> Bool {
        var winding = 0
        for index in points.indices {
            let a = points[index], b = points[(index + 1) % points.count]
            let side = (b.x - a.x) * (position.y - a.y) - (position.x - a.x) * (b.y - a.y)
            if a.y <= position.y {
                if b.y > position.y, side > 0 { winding += 1 }
            } else if b.y <= position.y, side < 0 {
                winding -= 1
            }
        }
        return winding != 0
    }

    static func smoothstep(_ low: Double, _ high: Double, _ value: Double) -> Double {
        let t = max(0, min(1, (value - low) / (high - low)))
        return t * t * (3 - 2 * t)
    }
}

extension RaceStage {
    func makeTerrain(_ finish: RaceFinish) throws {
        struct Key: Hashable { let x: Int32, y: Int32 }
        let unit = 1.5
        let low = ground.minimum - ground.reach, high = ground.maximum + ground.reach
        let block = 32
        var leaves = [(x: Int, y: Int, size: Int)]()
        func split(_ x: Int, _ y: Int, _ size: Int) {
            let side = Double(size) * unit
            let centre = low + SIMD2(Double(x), Double(y)) * unit + side / 2
            let distance = lane.locate(centre).distance
            let half = side * 0.7072
            if distance + half < 10.2 { return }
            let near = distance - half
            let wanted: Int
            if near < 17 { wanted = 1 } else if near < 42 { wanted = 2 } else if near < 100 { wanted = 4 } else if near < 220 { wanted = 8 } else { wanted = 16 }
            if size > wanted {
                let next = size / 2
                split(x, y, next)
                split(x + next, y, next)
                split(x, y + next, next)
                split(x + next, y + next, next)
            } else {
                leaves.append((x, y, size))
            }
        }
        let across = Int(((high.x - low.x) / unit / Double(block)).rounded(.up)), down = Int(((high.y - low.y) / unit / Double(block)).rounded(.up))
        for row in 0..<down {
            for column in 0..<across { split(column * block, row * block, block) }
        }
        var corners = Set<Key>()
        for leaf in leaves {
            for (dx, dy) in [(0, 0), (1, 0), (0, 1), (1, 1)] { corners.insert(Key(x: Int32(leaf.x + dx * leaf.size), y: Int32(leaf.y + dy * leaf.size))) }
        }
        var slots = [Key: UInt32]()
        var mesh = RaceKitMesh()
        func slot(_ x: Int, _ y: Int, _ middle: Bool = false) -> UInt32 {
            let key = Key(x: Int32(x), y: Int32(y))
            if !middle, let known = slots[key] { return known }
            let spot = low + SIMD2(Double(x), Double(y)) * unit
            let index = mesh.vertex(flat(spot, height: Float(ground.height(at: spot))), .zero, [Float(spot.x), Float(spot.y)])
            if !middle { slots[key] = index }
            return index
        }
        var owners = [SIMD2<Int>](), faces = [SIMD2<Int>: Int]()
        for leaf in leaves {
            var rim = [UInt32]()
            let s = leaf.size
            for (sx, sy, dx, dy) in [(0, 0, 0, 1), (0, s, 1, 0), (s, s, 0, -1), (s, 0, -1, 0)] {
                rim.append(slot(leaf.x + sx, leaf.y + sy))
                guard s > 1 else { continue }
                for step in 1..<s {
                    let x = leaf.x + sx + dx * step, y = leaf.y + sy + dy * step
                    if corners.contains(Key(x: Int32(x), y: Int32(y))) { rim.append(slot(x, y)) }
                }
            }
            let tile = SIMD2(leaf.x / 96, leaf.y / 96)
            faces[tile, default: 0] += rim.count == 4 ? 2 : rim.count
            func face(_ a: UInt32, _ b: UInt32, _ c: UInt32) {
                mesh.triangle(a, b, c)
                owners.append(tile)
                let n = simd_cross(mesh.positions[Int(b)] - mesh.positions[Int(a)], mesh.positions[Int(c)] - mesh.positions[Int(a)])
                mesh.normals[Int(a)] += n
                mesh.normals[Int(b)] += n
                mesh.normals[Int(c)] += n
            }
            if rim.count == 4 {
                face(rim[0], rim[1], rim[2])
                face(rim[0], rim[2], rim[3])
            } else {
                let middle = slot(leaf.x + s / 2, leaf.y + s / 2, true)
                for index in rim.indices { face(middle, rim[index], rim[(index + 1) % rim.count]) }
            }
        }
        for index in mesh.normals.indices { mesh.normals[index] = simd_normalize(mesh.normals[index] + [0, 1e-6, 0]) }
        var homes = [SIMD2<Int>: Int](), count = 0
        func claim(_ x: Int, _ y: Int, _ size: Int) {
            let cells = (0..<size * size).map { SIMD2(x + $0 % size, y + $0 / size) }.filter { faces[$0] != nil }
            if size == 1 || cells.reduce(0, { $0 + (faces[$1] ?? 0) }) <= 13_000 {
                for cell in cells { homes[cell] = count }
                count += 1
            } else {
                for part in 0..<4 { claim(x + part % 2 * size / 2, y + part / 2 * size / 2, size / 2) }
            }
        }
        claim(0, 0, 16)
        var tiles = [Int: (mesh: RaceKitMesh, map: [UInt32: UInt32])]()
        for (face, cell) in owners.enumerated() {
            let tile = homes[cell] ?? 0
            for corner in 0..<3 {
                let source = mesh.indices[face * 3 + corner]
                if let known = tiles[tile]?.map[source] {
                    tiles[tile]?.mesh.indices.append(known)
                } else {
                    var entry = tiles[tile] ?? (RaceKitMesh(), [:])
                    tiles[tile] = nil
                    let index = entry.mesh.vertex(mesh.positions[Int(source)], mesh.normals[Int(source)], mesh.uvs[Int(source)])
                    entry.map[source] = index
                    entry.mesh.indices.append(index)
                    tiles[tile] = entry
                }
            }
        }
        for key in tiles.keys.sorted() {
            if let tile = tiles[key]?.mesh { try fix(tile, finish, name: "terrain") }
        }
        var plain = RaceKitMesh()
        let y = Float(ground.base) - 0.04, far: Float = 3_000
        let a = flat(low), b = flat(high)
        for (x0, z0, x1, z1) in [(-far, -far, far, a.z), (-far, b.z, far, far), (-far, a.z, a.x, b.z), (b.x, a.z, far, b.z)] {
            plain.quad([x0, y, z0], [x0, y, z1], [x1, y, z1], [x1, y, z0], tile: RaceTile(low: [x0, z0], high: [x1, z1]))
        }
        try fix(plain, finish, name: "terrain.plain")
    }
}
