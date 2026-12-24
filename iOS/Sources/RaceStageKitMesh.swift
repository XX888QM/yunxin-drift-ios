import Metal
import RealityKit
import UIKit
import simd

struct RaceFrame {
    var origin: SIMD3<Float>
    var right: SIMD3<Float>
    var up: SIMD3<Float>
    var forward: SIMD3<Float>

    init(origin: SIMD3<Float>, right: SIMD3<Float>, up: SIMD3<Float> = [0, 1, 0], forward: SIMD3<Float>) {
        self.origin = origin
        self.right = right
        self.up = up
        self.forward = forward
    }

    init(origin: SIMD3<Float> = .zero, yaw: Float = 0) {
        self.init(origin: origin, right: [cos(yaw), 0, -sin(yaw)], forward: [sin(yaw), 0, cos(yaw)])
    }

    func point(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { origin + right * x + up * y + forward * z }

    func moved(_ x: Float, _ y: Float, _ z: Float) -> RaceFrame {
        var next = self
        next.origin = point(x, y, z)
        return next
    }

    func turned(_ angle: Float) -> RaceFrame {
        var next = self
        next.right = right * cos(angle) - forward * sin(angle)
        next.forward = right * sin(angle) + forward * cos(angle)
        return next
    }

    func tipped(_ angle: Float) -> RaceFrame {
        var next = self
        next.up = up * cos(angle) + forward * sin(angle)
        next.forward = forward * cos(angle) - up * sin(angle)
        return next
    }

    var matrix: simd_float4x4 {
        simd_float4x4(SIMD4(right, 0), SIMD4(up, 0), SIMD4(forward, 0), SIMD4(origin, 1))
    }
}

struct RaceTile {
    var low: SIMD2<Float>
    var high: SIMD2<Float>
    static let unit = RaceTile(low: [0, 0], high: [1, 1])

    init(low: SIMD2<Float>, high: SIMD2<Float>) {
        self.low = low
        self.high = high
    }

    init(column: Int, row: Int, columns: Int, rows: Int, inset: Float = 0.002) {
        let size = SIMD2<Float>(1 / Float(columns), 1 / Float(rows))
        let corner = SIMD2<Float>(Float(column) * size.x, 1 - Float(row + 1) * size.y)
        self.init(low: corner + inset, high: corner + size - inset)
    }

    var mirrored: RaceTile { RaceTile(low: [high.x, low.y], high: [low.x, high.y]) }
}

struct RaceKitMesh {
    var positions = [SIMD3<Float>]()
    var normals = [SIMD3<Float>]()
    var uvs = [SIMD2<Float>]()
    var extras = [SIMD2<Float>]()
    var indices = [UInt32]()

    var isEmpty: Bool { indices.isEmpty }
    var triangleCount: Int { indices.count / 3 }

    @discardableResult mutating func vertex(_ position: SIMD3<Float>, _ normal: SIMD3<Float>, _ uv: SIMD2<Float>, _ extra: SIMD2<Float> = [0, 1]) -> UInt32 {
        positions.append(position)
        normals.append(normal)
        uvs.append(uv)
        extras.append(extra)
        return UInt32(positions.count - 1)
    }

    mutating func triangle(_ a: UInt32, _ b: UInt32, _ c: UInt32) {
        indices.append(a)
        indices.append(b)
        indices.append(c)
    }

    mutating func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, tile: RaceTile = .unit, normal: SIMD3<Float>? = nil) {
        let cross = simd_cross(b - a, d - a)
        let facing = normal ?? (simd_length_squared(cross) > 1e-10 ? simd_normalize(cross) : [0, 1, 0])
        let first = vertex(a, facing, tile.low)
        vertex(b, facing, [tile.high.x, tile.low.y])
        vertex(c, facing, tile.high)
        vertex(d, facing, [tile.low.x, tile.high.y])
        triangle(first, first + 1, first + 2)
        triangle(first, first + 2, first + 3)
    }

    mutating func panel(_ frame: RaceFrame, width: Float, height: Float, tile: RaceTile = .unit) {
        let w = width / 2, h = height / 2
        quad(frame.point(-w, -h, 0), frame.point(w, -h, 0), frame.point(w, h, 0), frame.point(-w, h, 0), tile: tile)
    }

    mutating func board(_ frame: RaceFrame, width: Float, height: Float, depth: Float, tile: RaceTile = .unit, back: RaceTile? = nil) {
        panel(frame.moved(0, 0, depth / 2), width: width, height: height, tile: tile)
        panel(frame.moved(0, 0, -depth / 2).turned(.pi), width: width, height: height, tile: back ?? tile)
    }

    mutating func box(_ frame: RaceFrame, size: SIMD3<Float>, bevel: Float = 0, base: Bool = false) {
        let h = size / 2, b = min(bevel, min(h.x, min(h.y, h.z)) * 0.9)
        func face(_ normal: SIMD3<Float>, _ u: SIMD3<Float>, _ v: SIMD3<Float>) {
            let depth = abs(simd_dot(normal, h)), wide = abs(simd_dot(u, h)) - b, tall = abs(simd_dot(v, h)) - b
            func at(_ x: Float, _ y: Float) -> SIMD3<Float> {
                let local = normal * depth + u * x + v * y
                return frame.point(local.x, local.y, local.z)
            }
            let world = frame.right * normal.x + frame.up * normal.y + frame.forward * normal.z
            quad(at(-wide, -tall), at(wide, -tall), at(wide, tall), at(-wide, tall),
                 tile: RaceTile(low: .zero, high: [wide * 2, tall * 2]), normal: world)
        }
        let x = SIMD3<Float>(1, 0, 0), y = SIMD3<Float>(0, 1, 0), z = SIMD3<Float>(0, 0, 1)
        face(x, -z, y)
        face(-x, z, y)
        face(y, x, -z)
        if base { face(-y, x, z) }
        face(z, x, y)
        face(-z, -x, y)
        guard b > 0 else { return }
        for (p, q, r) in [(x, y, z), (y, z, x), (z, x, y)] {
            for s: Float in [-1, 1] {
                for t: Float in [-1, 1] {
                    if !base, (p == y && s < 0) || (q == y && t < 0) { continue }
                    let reach = simd_dot(abs(r), h) - b
                    let one = p * s * simd_dot(abs(p), h) + q * t * (simd_dot(abs(q), h) - b)
                    let two = p * s * (simd_dot(abs(p), h) - b) + q * t * simd_dot(abs(q), h)
                    let e = r * reach * s * t
                    func at(_ local: SIMD3<Float>) -> SIMD3<Float> { frame.point(local.x, local.y, local.z) }
                    quad(at(one - e), at(two - e), at(two + e), at(one + e), tile: RaceTile(low: .zero, high: [b * 1.4, reach * 2]))
                }
            }
        }
    }

    mutating func tube(_ from: SIMD3<Float>, _ to: SIMD3<Float>, radius: Float, tip: Float? = nil, sides: Int = 6, capped: Bool = false) {
        let axis = to - from, length = simd_length(axis)
        guard length > 0.0001 else { return }
        let direction = axis / length
        let hint: SIMD3<Float> = abs(direction.y) > 0.9 ? [1, 0, 0] : [0, 1, 0]
        let u = simd_normalize(simd_cross(hint, direction)), v = simd_cross(direction, u)
        let first = UInt32(positions.count), end = tip ?? radius
        for side in 0...sides {
            let angle = Float(side) / Float(sides) * 2 * .pi
            let normal = u * cos(angle) + v * sin(angle)
            let around = Float(side) / Float(sides) * 2 * .pi * radius
            vertex(from + normal * radius, normal, [around, 0])
            vertex(to + normal * end, normal, [around, length])
        }
        for side in 0..<UInt32(sides) {
            let a = first + side * 2
            triangle(a, a + 2, a + 3)
            triangle(a, a + 3, a + 1)
        }
        if capped {
            let middle = vertex(to, direction, .zero)
            for side in 0...sides {
                let angle = Float(side) / Float(sides) * 2 * .pi
                vertex(to + (u * cos(angle) + v * sin(angle)) * end, direction, [cos(angle), sin(angle)] * end)
                if side > 0 { triangle(middle, middle + UInt32(side), middle + UInt32(side) + 1) }
            }
        }
    }

    mutating func lathe(_ frame: RaceFrame, profile: [SIMD2<Float>], sides: Int = 12, smooth: Bool = true) {
        let count = profile.count
        guard count > 1 else { return }
        func slope(_ index: Int) -> SIMD2<Float> {
            let a = profile[max(0, index - 1)], b = profile[min(count - 1, index + 1)]
            let d = b - a
            let n = SIMD2<Float>(d.y, -d.x)
            return simd_length_squared(n) > 1e-10 ? simd_normalize(n) : [1, 0]
        }
        var travelled: Float = 0
        let first = UInt32(positions.count), row = UInt32(sides + 1)
        for index in 0..<count {
            if index > 0 { travelled += simd_distance(profile[index], profile[index - 1]) }
            let normal = slope(index)
            for side in 0...sides {
                let angle = Float(side) / Float(sides) * 2 * .pi
                let radial = frame.right * cos(angle) + frame.forward * sin(angle)
                vertex(frame.origin + radial * profile[index].x + frame.up * profile[index].y,
                       radial * normal.x + frame.up * normal.y, [Float(side) / Float(sides), travelled])
            }
        }
        for index in 0..<UInt32(count - 1) {
            for side in 0..<UInt32(sides) {
                let a = first + index * row + side
                triangle(a, a + row, a + row + 1)
                triangle(a, a + row + 1, a + 1)
            }
        }
    }

    mutating func sweep(_ frames: [RaceFrame], profile: [SIMD2<Float>], along: [Float]? = nil, smooth: Bool = false, extra: SIMD2<Float> = [0, 1]) {
        guard frames.count > 1, profile.count > 1 else { return }
        var distance = [Float](repeating: 0, count: frames.count)
        for index in 1..<frames.count { distance[index] = distance[index - 1] + simd_distance(frames[index].origin, frames[index - 1].origin) }
        let run = along ?? distance
        var across: Float = 0
        func normal(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> SIMD2<Float> {
            let d = b - a
            let n = SIMD2<Float>(-d.y, d.x)
            return simd_length_squared(n) > 1e-12 ? simd_normalize(n) : [0, 1]
        }
        for index in 0..<(profile.count - 1) {
            let a = profile[index], b = profile[index + 1], width = simd_distance(a, b)
            let flat = normal(a, b)
            var na = flat, nb = flat
            if smooth {
                if index > 0 { na = simd_normalize(flat + normal(profile[index - 1], a)) }
                if index + 2 < profile.count { nb = simd_normalize(flat + normal(b, profile[index + 2])) }
            }
            let first = UInt32(positions.count)
            for (step, frame) in frames.enumerated() {
                vertex(frame.point(a.x, a.y, 0), frame.right * na.x + frame.up * na.y, [run[step], across], extra)
                vertex(frame.point(b.x, b.y, 0), frame.right * nb.x + frame.up * nb.y, [run[step], across + width], extra)
            }
            for step in 0..<UInt32(frames.count - 1) {
                let p = first + step * 2
                triangle(p, p + 2, p + 3)
                triangle(p, p + 3, p + 1)
            }
            across += width
        }
    }

    mutating func patch(columns: Int, rows: Int, _ point: (Int, Int) -> (SIMD3<Float>, SIMD2<Float>)) {
        let first = UInt32(positions.count), width = UInt32(columns + 1)
        for row in 0...rows {
            for column in 0...columns {
                let (position, uv) = point(column, row)
                vertex(position, .zero, uv)
            }
        }
        for row in 0..<UInt32(rows) {
            for column in 0..<UInt32(columns) {
                let a = first + row * width + column
                for (p, q, r) in [(a, a + 1, a + width + 1), (a, a + width + 1, a + width)] {
                    triangle(p, q, r)
                    let n = simd_cross(positions[Int(q)] - positions[Int(p)], positions[Int(r)] - positions[Int(p)])
                    normals[Int(p)] += n
                    normals[Int(q)] += n
                    normals[Int(r)] += n
                }
            }
        }
        for index in Int(first)..<normals.count {
            normals[index] = simd_length_squared(normals[index]) > 1e-12 ? simd_normalize(normals[index]) : [0, 1, 0]
        }
    }

    mutating func card(_ base: SIMD3<Float>, right: SIMD3<Float>, height: Float, tile: RaceTile = .unit, lean: SIMD3<Float> = .zero,
                       sway: Float = 1, depth: Float = 0, normal: SIMD3<Float>? = nil) {
        let up = SIMD3<Float>(0, height, 0) + lean
        let level = simd_length(right) > 0 ? simd_normalize(right) : SIMD3<Float>(1, 0, 0)
        let lit = normal ?? simd_normalize(SIMD3<Float>(0, 1, 0))
        let first = UInt32(positions.count)
        vertex(base - right / 2, simd_normalize(lit - level * 0.5), tile.low, [0, depth])
        vertex(base + right / 2, simd_normalize(lit + level * 0.5), [tile.high.x, tile.low.y], [0, depth])
        vertex(base + right / 2 + up, simd_normalize(lit + level * 0.35), tile.high, [sway, 1])
        vertex(base - right / 2 + up, simd_normalize(lit - level * 0.35), [tile.low.x, tile.high.y], [sway, 1])
        triangle(first, first + 1, first + 2)
        triangle(first, first + 2, first + 3)
    }

    mutating func append(_ other: RaceKitMesh, _ transform: simd_float4x4 = matrix_identity_float4x4) {
        let first = UInt32(positions.count)
        let turn = simd_float3x3(SIMD3(transform.columns.0.x, transform.columns.0.y, transform.columns.0.z),
                                 SIMD3(transform.columns.1.x, transform.columns.1.y, transform.columns.1.z),
                                 SIMD3(transform.columns.2.x, transform.columns.2.y, transform.columns.2.z))
        for index in other.positions.indices {
            let p = transform * SIMD4(other.positions[index], 1)
            positions.append(SIMD3(p.x, p.y, p.z))
            let n = turn * other.normals[index]
            normals.append(simd_length_squared(n) > 1e-12 ? simd_normalize(n) : [0, 1, 0])
        }
        uvs += other.uvs
        extras += other.extras
        for index in other.indices { indices.append(index + first) }
    }

    mutating func join(_ other: RaceKitMesh) {
        let first = UInt32(positions.count)
        positions += other.positions
        normals += other.normals
        uvs += other.uvs
        extras += other.extras
        indices += first == 0 ? other.indices : other.indices.map { $0 + first }
    }

    mutating func doubleSided() {
        let front = indices
        indices.reserveCapacity(front.count * 2)
        for face in stride(from: 0, to: front.count, by: 3) {
            indices.append(front[face])
            indices.append(front[face + 2])
            indices.append(front[face + 1])
        }
    }

    @MainActor static func parts(of entity: Entity) -> [(mesh: RaceKitMesh, material: any RealityKit.Material)] {
        var found = [(mesh: RaceKitMesh, material: any RealityKit.Material)]()
        func visit(_ node: Entity, _ parent: simd_float4x4) {
            let matrix = node === entity ? parent : parent * node.transform.matrix
            if let model = node.components[ModelComponent.self] {
                let contents = model.mesh.contents
                for instance in contents.instances {
                    guard let source = contents.models[instance.model] else { continue }
                    for part in source.parts {
                        guard let triangles = part.triangleIndices else { continue }
                        var mesh = RaceKitMesh()
                        mesh.positions = part.positions.elements
                        mesh.normals = part.normals?.elements ?? Array(repeating: [0, 1, 0], count: mesh.positions.count)
                        mesh.uvs = part.textureCoordinates?.elements ?? Array(repeating: .zero, count: mesh.positions.count)
                        mesh.extras = Array(repeating: [0, 1], count: mesh.positions.count)
                        mesh.indices = triangles.elements
                        var placed = RaceKitMesh()
                        placed.append(mesh, matrix * instance.transform)
                        let material = model.materials.indices.contains(part.materialIndex) ? model.materials[part.materialIndex] : model.materials.first
                        if let material { found.append((mesh: placed, material: material)) }
                    }
                }
            }
            for child in node.children { visit(child, matrix) }
        }
        visit(entity, matrix_identity_float4x4)
        return found
    }

    func tangents() -> (along: [SIMD3<Float>], across: [SIMD3<Float>]) {
        var u = [SIMD3<Float>](repeating: .zero, count: positions.count), v = u
        for face in stride(from: 0, to: indices.count, by: 3) {
            let a = Int(indices[face]), b = Int(indices[face + 1]), c = Int(indices[face + 2])
            let e1 = positions[b] - positions[a], e2 = positions[c] - positions[a], d1 = uvs[b] - uvs[a], d2 = uvs[c] - uvs[a]
            let area = d1.x * d2.y - d2.x * d1.y
            guard abs(area) > 1e-12 else { continue }
            let s = (e1 * d2.y - e2 * d1.y) / area, t = (e2 * d1.x - e1 * d2.x) / area
            for corner in [a, b, c] {
                u[corner] += s
                v[corner] += t
            }
        }
        for index in positions.indices {
            let n = normals[index], raw = u[index] - n * simd_dot(n, u[index])
            let hint: SIMD3<Float> = abs(n.y) < 0.9 ? [0, 1, 0] : [1, 0, 0]
            let along = simd_length_squared(raw) > 1e-14 ? simd_normalize(raw) : simd_normalize(simd_cross(hint, n))
            let cross = simd_cross(n, along)
            u[index] = along
            v[index] = simd_dot(cross, v[index]) < 0 ? -cross : cross
        }
        return (u, v)
    }

    @MainActor func resource(name: String) throws -> MeshResource {
        var descriptor = MeshDescriptor(name: name)
        descriptor.positions = MeshBuffer(positions)
        descriptor.normals = MeshBuffer(normals)
        descriptor.textureCoordinates = MeshBuffer(uvs)
        descriptor.primitives = .triangles(indices)
        return try MeshResource.generate(from: [descriptor])
    }

    @MainActor func layered(name: String) throws -> MeshResource {
        let stride = 64
        let description = LowLevelMesh.Descriptor(
            vertexCapacity: positions.count,
            vertexAttributes: [.init(semantic: .position, format: .float3, offset: 0),
                               .init(semantic: .normal, format: .float3, offset: 12),
                               .init(semantic: .tangent, format: .float3, offset: 24),
                               .init(semantic: .bitangent, format: .float3, offset: 36),
                               .init(semantic: .uv0, format: .float2, offset: 48),
                               .init(semantic: .uv1, format: .float2, offset: 56)],
            vertexLayouts: [.init(bufferIndex: 0, bufferStride: stride)], indexCapacity: indices.count, indexType: .uint32)
        let mesh = try LowLevelMesh(descriptor: description)
        mesh.withUnsafeMutableBytes(bufferIndex: 0) { buffer in
            guard let start = buffer.baseAddress?.assumingMemoryBound(to: Float.self) else { return }
            for index in positions.indices {
                let p = positions[index], n = normals[index]
                let t = simd_normalize(SIMD3<Float>(1, 0, 0) - n * n.x + SIMD3<Float>(0, 0.0001, 0))
                let b = simd_normalize(SIMD3<Float>(0, 0, 1) - n * n.z + SIMD3<Float>(0, 0.0001, 0))
                let slot = start + index * (stride / 4)
                slot[0] = p.x; slot[1] = p.y; slot[2] = p.z
                slot[3] = n.x; slot[4] = n.y; slot[5] = n.z
                slot[6] = t.x; slot[7] = t.y; slot[8] = t.z
                slot[9] = b.x; slot[10] = b.y; slot[11] = b.z
                slot[12] = uvs[index].x; slot[13] = uvs[index].y
                slot[14] = extras[index].x; slot[15] = extras[index].y
            }
        }
        mesh.withUnsafeMutableIndices { buffer in
            indices.withUnsafeBytes { buffer.copyMemory(from: $0) }
        }
        var low = SIMD3<Float>(repeating: .infinity), high = SIMD3<Float>(repeating: -.infinity)
        for p in positions {
            low = simd_min(low, p)
            high = simd_max(high, p)
        }
        mesh.parts.replaceAll([.init(indexCount: indices.count, bounds: BoundingBox(min: low, max: high))])
        return try MeshResource(from: mesh)
    }
}
