import Foundation
import RealityKit
import UIKit
import simd

enum DesertArchive {
    static func open(_ name: String) -> Data? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "bin"), let raw = try? Data(contentsOf: url),
              raw.count > 8, raw.prefix(4) == Data("DZRT".utf8) else { return nil }
        return (try? (raw.dropFirst(8) as NSData).decompressed(using: .zlib)) as Data?
    }
}

struct DesertGround: Sendable {
    struct Tile: Sendable {
        let spot: SIMD2<Double>
        let cover: [Float]
    }

    let low: SIMD2<Double>
    let step: Double
    let columns: Int
    let rows: Int
    let span: Double
    let tiles: [Tile]
    private let heights: [Int16]
    private let rocks: [UInt8]
    private let sands: [UInt8]

    static let shared = DesertGround()

    init?() {
        guard let data = DesertArchive.open("desert_ground") else { return nil }
        var cursor = 0
        func take<T>(_ type: T.Type, _ count: Int) -> [T] {
            let size = count * MemoryLayout<T>.stride
            defer { cursor += size }
            return data.withUnsafeBytes { source in
                [T](unsafeUninitializedCapacity: count) { target, filled in
                    UnsafeMutableRawBufferPointer(target).copyMemory(from: UnsafeRawBufferPointer(rebasing: source[cursor..<(cursor + size)]))
                    filled = count
                }
            }
        }
        let head = take(Float.self, 3), size = take(UInt32.self, 2)
        low = SIMD2(Double(head[0]), Double(head[1]))
        step = Double(head[2])
        columns = Int(size[0])
        rows = Int(size[1])
        heights = take(Int16.self, columns * rows)
        rocks = take(UInt8.self, columns * rows)
        sands = take(UInt8.self, columns * rows)
        let plan = take(UInt32.self, 2)
        span = Double(take(Float.self, 1)[0])
        let cells = Int(plan[1] * plan[1])
        tiles = (0..<Int(plan[0])).map { _ in
            let spot = take(Float.self, 2)
            return Tile(spot: SIMD2(Double(spot[0]), Double(spot[1])), cover: take(UInt8.self, cells).map { Float($0) / 255 })
        }
    }

    private func blend(_ spot: SIMD2<Double>, _ value: (Int) -> Double) -> Double? {
        let place = (spot - low) / step
        guard place.x >= 0, place.y >= 0, place.x < Double(columns - 1), place.y < Double(rows - 1) else { return nil }
        let column = Int(place.x), row = Int(place.y), tx = place.x - Double(column), ty = place.y - Double(row)
        let start = row * columns + column
        let near = value(start) * (1 - tx) + value(start + 1) * tx
        let far = value(start + columns) * (1 - tx) + value(start + columns + 1) * tx
        return near + (far - near) * ty
    }

    func height(at spot: SIMD2<Double>) -> Double? { blend(spot) { Double(heights[$0]) / 100 } }
    func rock(at spot: SIMD2<Double>) -> Double { blend(spot) { Double(rocks[$0]) / 8 } ?? 0 }
    func sand(at spot: SIMD2<Double>) -> Double { blend(spot) { Double(sands[$0]) / 255 } ?? 0 }
}

struct DesertChunk {
    let centre: SIMD3<Float>
    let scale: Float
    let distant: Bool
    let vertices: Int
    let faces: Int
    let data: Data
    static let stride = 14

    static func load() -> [DesertChunk] {
        guard let data = DesertArchive.open("desert_canyon") else { return [] }
        var cursor = 4
        func number(_ at: Int) -> UInt32 { data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: at, as: UInt32.self) } }
        return (0..<Int(number(0))).map { _ in
            let head = (0..<7).map { number(cursor + $0 * 4) }
            let size = Int(head[4]) * stride + Int(head[5]) * 6
            defer { cursor += 28 + size }
            return DesertChunk(centre: SIMD3(Float(bitPattern: head[0]), Float(bitPattern: head[1]), Float(bitPattern: head[2])), scale: Float(bitPattern: head[3]),
                               distant: head[6] == 1, vertices: Int(head[4]), faces: Int(head[5]), data: data.subdata(in: (cursor + 28)..<(cursor + 28 + size)))
        }
    }

    func point(_ index: Int) -> SIMD3<Float> {
        data.withUnsafeBytes { bytes in
            let at = index * Self.stride
            return SIMD3(Float(bytes.loadUnaligned(fromByteOffset: at, as: Int16.self)), Float(bytes.loadUnaligned(fromByteOffset: at + 2, as: Int16.self)),
                         Float(bytes.loadUnaligned(fromByteOffset: at + 4, as: Int16.self))) * scale + centre
        }
    }

    @MainActor func mesh() throws -> MeshResource {
        let size = 64
        let mesh = try LowLevelMesh(descriptor: LowLevelMesh.Descriptor(
            vertexCapacity: vertices,
            vertexAttributes: [.init(semantic: .position, format: .float3, offset: 0), .init(semantic: .normal, format: .float3, offset: 12),
                               .init(semantic: .tangent, format: .float3, offset: 24), .init(semantic: .bitangent, format: .float3, offset: 36),
                               .init(semantic: .uv0, format: .float2, offset: 48), .init(semantic: .uv1, format: .float2, offset: 56)],
            vertexLayouts: [.init(bufferIndex: 0, bufferStride: size)], indexCapacity: faces * 3, indexType: .uint16))
        var low = SIMD3<Float>(repeating: .infinity), high = SIMD3<Float>(repeating: -.infinity)
        data.withUnsafeBytes { source in
            guard let base = source.baseAddress else { return }
            mesh.withUnsafeMutableBytes(bufferIndex: 0) { buffer in
                guard let start = buffer.baseAddress?.assumingMemoryBound(to: Float.self) else { return }
                for index in 0..<vertices {
                    let from = base + index * Self.stride, slot = start + index * (size / 4)
                    let p = SIMD3(Float(from.loadUnaligned(as: Int16.self)), Float(from.loadUnaligned(fromByteOffset: 2, as: Int16.self)),
                                  Float(from.loadUnaligned(fromByteOffset: 4, as: Int16.self))) * scale + centre
                    let n = simd_normalize(SIMD3(Float(from.load(fromByteOffset: 6, as: Int8.self)), Float(from.load(fromByteOffset: 7, as: Int8.self)),
                                                 Float(from.load(fromByteOffset: 8, as: Int8.self))) + SIMD3(0.01, 0, 0))
                    let across = simd_normalize(SIMD3(n.z, 0, -n.x)), up = simd_cross(n, across)
                    low = simd_min(low, p)
                    high = simd_max(high, p)
                    slot[0] = p.x; slot[1] = p.y; slot[2] = p.z
                    slot[3] = n.x; slot[4] = n.y; slot[5] = n.z
                    slot[6] = across.x; slot[7] = across.y; slot[8] = across.z
                    slot[9] = up.x; slot[10] = up.y; slot[11] = up.z
                    slot[12] = Float(from.load(fromByteOffset: 9, as: UInt8.self)) / 255
                    slot[13] = Float(from.load(fromByteOffset: 10, as: UInt8.self)) / 255
                    slot[14] = Float(from.load(fromByteOffset: 11, as: UInt8.self)) / 255
                    slot[15] = p.y + Float(from.loadUnaligned(fromByteOffset: 12, as: Int16.self)) / 100
                }
            }
            mesh.withUnsafeMutableIndices { $0.copyMemory(from: UnsafeRawBufferPointer(start: base + vertices * Self.stride, count: faces * 6)) }
        }
        mesh.parts.replaceAll([.init(indexCount: faces * 3, bounds: BoundingBox(min: low, max: high))])
        return try MeshResource(from: mesh)
    }

    func plain() -> RaceKitMesh {
        var mesh = RaceKitMesh()
        data.withUnsafeBytes { source in
            guard let base = source.baseAddress else { return }
            for index in 0..<vertices {
                let from = base + index * Self.stride, p = point(index)
                let n = simd_normalize(SIMD3(Float(from.load(fromByteOffset: 6, as: Int8.self)), Float(from.load(fromByteOffset: 7, as: Int8.self)),
                                             Float(from.load(fromByteOffset: 8, as: Int8.self))) + SIMD3(0.01, 0, 0))
                mesh.vertex(p, n, [abs(n.x) > abs(n.z) ? p.z : p.x, -p.y])
            }
            for index in 0..<(faces * 3) { mesh.indices.append(UInt32((base + vertices * Self.stride).loadUnaligned(fromByteOffset: index * 2, as: UInt16.self))) }
        }
        return mesh
    }
}

extension RaceStage {
    func hangSky() throws {
        guard let picture = RaceTextures.load("desert_sky.jpg"),
              var material = desertGraph("Dome", ["Picture": .textureResource(picture), "Gain": .float(1)]) else { return }
        material.faceCulling = .none
        material.writesDepth = false
        var mesh = RaceKitMesh()
        mesh.patch(columns: 72, rows: 18) { column, row in
            let azimuth = Float.pi - 2 * .pi * (Float(column) / 72 - 0.5), level = (-4 + 94 * Float(row) / 18) * .pi / 180
            return (SIMD3<Float>(sin(azimuth) * cos(level), sin(level), cos(azimuth) * cos(level)) * 1_600, [Float(column) / 72, Float(row) / 18])
        }
        let entity = ModelEntity(mesh: try mesh.layered(name: "desert.sky"), materials: [material])
        entity.name = "desert.sky"
        root.addChild(entity)
    }

    func cliffMaterial(scale: Float, depth: Float) -> any RealityKit.Material {
        if let material = desertGraph("Cliff", [
            "SandTint": RaceSurfaces.color(style.ground.tint * 0.96), "Shade": RaceSurfaces.color([0.80, 0.92, 1.22]), "Warm": RaceSurfaces.color([1.25, 0.62, 0.36]),
            "Fill": RaceSurfaces.color([0.13, 0.17, 0.29]), "Varnish": RaceSurfaces.color([0.54, 0.43, 0.43]), "Scale": .float(scale), "Depth": .float(depth), "Dust": .float(0.85),
            "Photo": desertImage("rock_diff.jpg"), "Relief": desertImage("ground_rock_norm.jpg", raw: true), "Strata": desertImage("desert_strata.jpg"),
            "Macro": desertImage("road_macro.jpg", raw: true), "Sand": desertImage(style.ground.texture)]) { return material }
        return RaceSurfaces.textured("rock_diff.jpg", relief: "ground_rock_norm.jpg", tint: UIColor(red: 1, green: 0.78, blue: 0.68, alpha: 1), scale: scale, roughness: 1)
    }

    func raiseCanyon() throws {
        let near = cliffMaterial(scale: 0.15, depth: 1), far = cliffMaterial(scale: 0.028, depth: 1.3)
        for chunk in DesertChunk.load() {
            let mesh: MeshResource
            if near is ShaderGraphMaterial { mesh = try chunk.mesh() } else { mesh = try chunk.plain().resource(name: "canyon") }
            let entity = ModelEntity(mesh: mesh, materials: [chunk.distant ? far : near])
            entity.name = chunk.distant ? "desert.mesa" : "desert.canyon"
            root.addChild(entity)
            featureCount += 1
        }
        landmarks.insert("desert.mesas")
        try hangSky()
        guard let ground = DesertGround.shared else { return }
        let height = ground.span / Double(shade.drop)
        for tile in ground.tiles { shade.cast(RaceSilhouette(cover: tile.cover), at: tile.spot, width: ground.span, height: height, strength: 1) }
    }
}
