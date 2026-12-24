import RealityKit
import UIKit
import simd

@MainActor final class RaceCoastRocks {
    private let stage: RaceStage
    private var chunks = [Int: RaceKitMesh]()
    init(_ stage: RaceStage) { self.stage = stage }

    func add(_ chunk: Int, _ body: (inout RaceKitMesh) -> Void) { body(&chunks[chunk, default: RaceKitMesh()]) }

    func add(at spot: SIMD2<Double>, _ body: (inout RaceKitMesh) -> Void) { add(Int(stage.lane.locate(spot).along / 132), body) }

    func boulder(at foot: SIMD3<Float>, size: SIMD3<Float>, seed: Int, sink: Float = 0.24, far: Bool = false) {
        let frame = RaceFrame(origin: foot + [0, size.y * (0.5 - sink), 0], yaw: Float(seed % 11) * 0.57)
        let body: (inout RaceKitMesh) -> Void = { $0.crag(frame, size: size, seed: seed, detail: far ? 6 : (max(size.x, size.y) > 4 ? 9 : (size.x > 1.2 ? 7 : 5))) }
        if far { add(900 + Int(atan2(foot.z, foot.x) * 2), body) } else { add(at: SIMD2(Double(foot.x), Double(foot.z)), body) }
    }

    func pour() throws {
        let finish = Self.finish(stage)
        for key in chunks.keys.sorted() {
            guard let mesh = chunks[key], !mesh.isEmpty else { continue }
            let entity = ModelEntity(mesh: try mesh.carved(name: "coast.rock"), materials: [finish])
            entity.name = "coast.rock"
            stage.root.addChild(entity)
        }
        chunks.removeAll()
    }

    private static func finish(_ stage: RaceStage) -> any RealityKit.Material {
        if var material = RaceCoastSurfaces.graph("Rock") as? ShaderGraphMaterial, let diff = RaceTextures.load("coast_rock.jpg"),
           let relief = RaceTextures.load("coast_rock_norm.jpg", raw: true), let macro = RaceTextures.load("road_macro.jpg", raw: true) {
            RaceSurfaces.set(&material, ["Diff": .textureResource(diff), "Relief": .textureResource(relief), "Macro": .textureResource(macro), "Tide": .float(Float(RaceCoastLand.level))])
            return material
        }
        return RaceSurfaces.textured("coast_rock.jpg", relief: "coast_rock_norm.jpg", roughness: 0.94)
    }
}

extension RaceKitMesh {
    mutating func chip(_ corners: [SIMD3<Float>], soft: [SIMD3<Float>], centre: SIMD3<Float>, vary: Float, open: [Float], blend: Float = 0.35) {
        let cross = simd_cross(corners[1] - corners[0], corners[2] - corners[0])
        guard simd_length_squared(cross) > 1e-9 else { return }
        let face = simd_normalize(cross), grain = Float(0.145), level = SIMD3<Float>(face.z, 0, -face.x)
        let first = UInt32(positions.count)
        for index in 0..<3 {
            let p = corners[index] - centre
            let uv: SIMD2<Float> = abs(face.y) > 0.78 ? [p.x, -p.z] : [simd_dot(p, simd_normalize(level)), p.y]
            vertex(corners[index], simd_normalize(face * (1 - blend) + soft[index] * blend), uv * grain + vary * 7, [vary, open[index]])
        }
        triangle(first, first + 1, first + 2)
    }

    mutating func hide(columns: Int, rows: Int, centre: SIMD3<Float>, vary: Float, wraps: Bool = false, blend: Float = 0.35, open: (Int, Int, SIMD3<Float>) -> Float, _ point: (Int, Int) -> SIMD3<Float>) {
        let wide = columns + 1
        var points = [SIMD3<Float>](), soft = [SIMD3<Float>](repeating: .zero, count: wide * (rows + 1))
        for row in 0...rows { for column in 0...columns { points.append(point(column, row)) } }
        func faces(_ body: (Int, Int, Int) -> Void) {
            for row in 0..<rows {
                for column in 0..<columns {
                    let a = row * wide + column, b = a + 1, c = b + wide, d = a + wide
                    if (row + column) % 2 == 0 { body(a, b, c); body(a, c, d) } else { body(a, b, d); body(b, c, d) }
                }
            }
        }
        faces { a, b, c in
            let n = simd_cross(points[b] - points[a], points[c] - points[a])
            for index in [a, b, c] { soft[index] += n }
        }
        if wraps {
            for row in 0...rows {
                let total = soft[row * wide] + soft[row * wide + columns]
                soft[row * wide] = total
                soft[row * wide + columns] = total
            }
        }
        for index in soft.indices { soft[index] = simd_length_squared(soft[index]) > 1e-12 ? simd_normalize(soft[index]) : [0, 1, 0] }
        let shade = points.indices.map { open($0 % wide, $0 / wide, points[$0]) }
        faces { a, b, c in chip([points[a], points[b], points[c]], soft: [soft[a], soft[b], soft[c]], centre: centre, vary: vary, open: [shade[a], shade[b], shade[c]], blend: blend) }
    }

    mutating func crag(_ frame: RaceFrame, size: SIMD3<Float>, seed: Int, detail: Int = 9, cuts: Int = 9, rough: Double = 0.06, keep: ClosedRange<Float> = 0.60...0.84) {
        var dice = RaceDice(seed &* 37 &+ 11)
        let half = size / 2
        var planes: [(way: SIMD3<Float>, away: Float)] = [([1, 0, 0], half.x), ([-1, 0, 0], half.x), ([0, 0, 1], half.z), ([0, 0, -1], half.z), ([0, 1, 0], half.y), ([0, -1, 0], half.y)]
        for _ in 0..<cuts {
            let way = simd_normalize(SIMD3(dice.float(-1, 1), dice.float(-0.25, 0.9), dice.float(-1, 1)))
            planes.append((way, simd_dot(abs(way), half) * dice.float(keep.lowerBound, keep.upperBound)))
        }
        let columns = detail * 2, rows = detail, salt = Double(seed % 97)
        hide(columns: columns, rows: rows, centre: frame.origin, vary: dice.float(0, 1), wraps: true, blend: 0.22, open: { _, _, p in
            let lift = (p.y - frame.origin.y) / max(0.1, size.y) + 0.5
            return 0.42 + 0.58 * min(1, max(0, lift * 1.5))
        }) { column, row in
            let around = -Float(column % columns) / Float(columns) * 2 * .pi, lift = (Float(row) / Float(rows) - 0.5) * .pi
            let way = simd_normalize(SIMD3(cos(lift) * cos(around) * size.x, sin(lift) * size.y, cos(lift) * sin(around) * size.z))
            var reach = Float.infinity
            for plane in planes {
                let facing = simd_dot(plane.way, way)
                if facing > 1e-4 { reach = min(reach, plane.away / facing) }
            }
            let bump = 1 + Float(rough * RaceNoise.layered(Double(way.x) * 2.6 + salt, Double(way.y) * 2.6 + Double(way.z) * 1.9, octaves: 3, seed: seed))
            let p = way * reach * bump
            return frame.point(p.x, p.y, p.z)
        }
    }

    mutating func pillar(at foot: SIMD3<Float>, radius: Float, height: Float, seed: Int, squash: Float = 1, lean: SIMD2<Float> = .zero) {
        var dice = RaceDice(seed &* 53 &+ 7)
        let sides = 5 + dice.pick(3), start = dice.float(0, 6.28)
        let planes = (0..<sides).map { index -> (angle: Float, away: Float, tilt: Float) in
            (start + (Float(index) + dice.float(-0.24, 0.24)) / Float(sides) * 2 * .pi, radius * dice.float(0.80, 1.05), dice.float(0.02, 0.16))
        }
        let columns = 18, body = max(6, Int(height / 2.0)), rows = body + 4, salt = Double(seed % 89)
        let ledges = (0...body).map { _ in dice.roll() < 0.24 ? dice.float(-0.13, -0.05) : dice.float(-0.02, 0.045) }
        let tops = SIMD3<Float>(dice.float(-0.22, 0.22), 0, dice.float(-0.22, 0.22))
        hide(columns: columns, rows: rows, centre: foot, vary: dice.float(0, 1), wraps: true, blend: 0.20, open: { _, row, p in
            0.50 + 0.50 * min(1, max(0, (p.y - foot.y) / (height * 0.55)))
        }) { column, row in
            let part = column % columns, around = -(Float(part) + (row % 2 == 0 ? 0 : 0.35)) / Float(columns) * 2 * .pi, t = min(1, Float(row) / Float(body)), cap = max(0, Float(row - body) / 4)
            var reach = Float.infinity
            for plane in planes {
                let facing = cos(around - plane.angle)
                if facing > 0.12 { reach = min(reach, (plane.away - plane.tilt * height * t * 0.5) / facing) }
            }
            reach = min(reach, radius * 1.32) * (1 + ledges[min(body, row)])
            let under = 1 - 0.16 * max(0, 1 - abs(t * height - 3.0) / 2.2)
            let noise = Float(RaceNoise.layered(Double(cos(around)) * 1.9 + salt, Double(sin(around)) * 1.9 + Double(t * height) / 5, octaves: 3, seed: seed))
            reach *= under * (1 + noise * 0.16) * (1 - pow(cap, 1.4) * 0.985)
            let x = cos(around) * reach, z = sin(around) * reach * squash
            let y = height * t * (1 + noise * 0.05 * t) + (cap > 0 ? cap * radius * 0.16 : 0) + (t >= 1 ? tops.x * x + tops.z * z : 0)
            return foot + [x + lean.x * t * t, y, z + lean.y * t * t]
        }
    }

    @MainActor func carved(name: String) throws -> MeshResource {
        let frames = tangents(), stride = 64
        let mesh = try LowLevelMesh(descriptor: LowLevelMesh.Descriptor(
            vertexCapacity: positions.count,
            vertexAttributes: [.init(semantic: .position, format: .float3, offset: 0), .init(semantic: .normal, format: .float3, offset: 12), .init(semantic: .tangent, format: .float3, offset: 24),
                               .init(semantic: .bitangent, format: .float3, offset: 36), .init(semantic: .uv0, format: .float2, offset: 48), .init(semantic: .uv1, format: .float2, offset: 56)],
            vertexLayouts: [.init(bufferIndex: 0, bufferStride: stride)], indexCapacity: indices.count, indexType: .uint32))
        mesh.withUnsafeMutableBytes(bufferIndex: 0) { buffer in
            let slots = buffer.bindMemory(to: Float.self)
            for index in positions.indices {
                var slot = index * stride / 4
                for vector in [positions[index], normals[index], frames.along[index], frames.across[index]] {
                    for axis in 0..<3 { slots[slot + axis] = vector[axis] }
                    slot += 3
                }
                slots[slot] = uvs[index].x
                slots[slot + 1] = uvs[index].y
                slots[slot + 2] = extras[index].x
                slots[slot + 3] = extras[index].y
            }
        }
        mesh.withUnsafeMutableIndices { buffer in indices.withUnsafeBytes { buffer.copyMemory(from: $0) } }
        let low = positions.reduce(SIMD3<Float>(repeating: .infinity)) { simd_min($0, $1) }, high = positions.reduce(SIMD3<Float>(repeating: -.infinity)) { simd_max($0, $1) }
        mesh.parts.replaceAll([.init(indexCount: indices.count, bounds: BoundingBox(min: low, max: high))])
        return try MeshResource(from: mesh)
    }
}
