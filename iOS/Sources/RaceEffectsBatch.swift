import RealityKit
import UIKit
import simd

struct RaceSpriteCell {
    let u0: Float
    let v0: Float
    let u1: Float
    let v1: Float

    init(column: Int, row: Int, columns: Int, rows: Int, span: Int = 1, inset: Float = 0.004) {
        let width = 1 / Float(columns), height = 1 / Float(rows)
        u0 = (Float(column) + inset) * width
        u1 = (Float(column + span) - inset) * width
        v1 = 1 - (Float(row) + inset) * height
        v0 = 1 - (Float(row + span) - inset) * height
    }

    init(u0: Float, v0: Float, u1: Float, v1: Float) {
        self.u0 = u0
        self.v0 = v0
        self.u1 = u1
        self.v1 = v1
    }

    var mirrored: RaceSpriteCell { RaceSpriteCell(u0: u1, v0: v0, u1: u0, v1: v1) }
}

struct RaceSpriteVertex {
    var x: Float = 0
    var y: Float = 0
    var z: Float = 0
    var u: Float = 0
    var v: Float = 0

    init() {}

    @inline(__always) init(_ point: SIMD3<Float>, _ u: Float, _ v: Float) {
        x = point.x
        y = point.y
        z = point.z
        self.u = u
        self.v = v
    }
}

@MainActor final class RaceQuadBatch {
    let entity: ModelEntity
    let capacity: Int
    private(set) var quadCount = 0
    private var origin = SIMD3<Float>(repeating: 0)
    private var vertices: [RaceSpriteVertex]
    private var ring = [(mesh: LowLevelMesh, resource: MeshResource)]()
    private var turn = 0
    private var drawn = -1
    private var place = SIMD3<Float>(repeating: 0)
    private var pending = false
    var followsScene = false

    init(name: String, capacity: Int, material: any Material, order: Int32, reach: Float = 400) throws {
        self.capacity = capacity
        vertices = Array(repeating: RaceSpriteVertex(), count: capacity * 4)
        entity = ModelEntity()
        entity.name = name
        for _ in 0..<Self.framesInFlight {
            let low = try Self.lowLevelMesh(capacity: capacity, reach: reach)
            ring.append((low, try MeshResource(from: low)))
        }
        entity.components.set(ModelComponent(mesh: ring[0].resource, materials: [material]))
        Self.layer(entity, order: order)
    }

    static func layer(_ entity: Entity, order: Int32) {
        entity.components.set(DynamicLightShadowComponent(castsShadow: false))
        entity.components.set(ModelSortGroupComponent(group: sortGroup, order: order))
    }

    static let framesInFlight = 4

    private static let sortGroup = ModelSortGroup(depthPass: nil)

    private static func lowLevelMesh(capacity: Int, reach: Float) throws -> LowLevelMesh {
        var descriptor = LowLevelMesh.Descriptor()
        descriptor.vertexCapacity = capacity * 4
        descriptor.indexCapacity = capacity * 6
        descriptor.indexType = .uint32
        descriptor.vertexAttributes = [.init(semantic: .position, format: .float3, offset: 0),
                                       .init(semantic: .uv0, format: .float2, offset: 12)]
        descriptor.vertexLayouts = [.init(bufferIndex: 0, bufferStride: MemoryLayout<RaceSpriteVertex>.stride)]
        let mesh = try LowLevelMesh(descriptor: descriptor)
        mesh.withUnsafeMutableIndices { raw in
            let indices = raw.bindMemory(to: UInt32.self)
            for quad in 0..<capacity { fill(indices, quad) }
        }
        mesh.replaceUnsafeMutableBytes(bufferIndex: 0) { raw in
            _ = raw.initializeMemory(as: UInt8.self, repeating: 0)
        }
        mesh.parts.replaceAll([.init(indexCount: 6, bounds: bounds(reach))])
        return mesh
    }

    private static func fill(_ indices: UnsafeMutableBufferPointer<UInt32>, _ quad: Int) {
        let base = UInt32(quad * 4), slot = quad * 6
        indices[slot] = base
        indices[slot + 1] = base + 1
        indices[slot + 2] = base + 2
        indices[slot + 3] = base
        indices[slot + 4] = base + 2
        indices[slot + 5] = base + 3
    }

    private static func bounds(_ reach: Float) -> BoundingBox {
        BoundingBox(min: SIMD3(repeating: -reach), max: SIMD3(repeating: reach))
    }

    func begin(at origin: SIMD3<Float>) {
        self.origin = origin
        quadCount = 0
    }

    @inline(__always) func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ cell: RaceSpriteCell) {
        guard quadCount < capacity else { return }
        let slot = quadCount * 4
        vertices[slot] = RaceSpriteVertex(a - origin, cell.u0, cell.v0)
        vertices[slot + 1] = RaceSpriteVertex(b - origin, cell.u1, cell.v0)
        vertices[slot + 2] = RaceSpriteVertex(c - origin, cell.u1, cell.v1)
        vertices[slot + 3] = RaceSpriteVertex(d - origin, cell.u0, cell.v1)
        quadCount += 1
    }

    @inline(__always) func sprite(_ center: SIMD3<Float>, _ right: SIMD3<Float>, _ up: SIMD3<Float>, _ cell: RaceSpriteCell) {
        quad(center - right - up, center + right - up, center + right + up, center - right + up, cell)
    }

    func set(_ index: Int, _ a: RaceSpriteVertex, _ b: RaceSpriteVertex, _ c: RaceSpriteVertex, _ d: RaceSpriteVertex) {
        let slot = index * 4
        vertices[slot] = a
        vertices[slot + 1] = b
        vertices[slot + 2] = c
        vertices[slot + 3] = d
        quadCount = max(quadCount, index + 1)
    }

    func clear(_ index: Int) {
        for corner in 0..<4 { vertices[index * 4 + corner] = RaceSpriteVertex() }
    }

    func commit() {
        guard quadCount > 0 || drawn != 0 else { return }
        if quadCount == 0 { clear(0) }
        drawn = quadCount
        place = origin
        pending = true
        if !followsScene { upload() }
    }

    func upload() {
        guard pending else { return }
        pending = false
        entity.position = place
        let count = max(1, drawn)
        turn = (turn + 1) % ring.count
        let low = ring[turn].mesh
        let bytes = count * 4 * MemoryLayout<RaceSpriteVertex>.stride
        vertices.withUnsafeBytes { source in
            low.replaceUnsafeMutableBytes(bufferIndex: 0) { target in
                target.copyMemory(from: UnsafeRawBufferPointer(rebasing: source[0..<bytes]))
            }
        }
        low.parts[0].indexCount = count * 6
        entity.model?.mesh = ring[turn].resource
    }
}

@MainActor enum RaceEffectMaterials {
    private static var textures = [String: TextureResource]()
    private static var additive: UnlitMaterial.Program?

    static func texture(_ name: String) -> TextureResource? {
        if let cached = textures[name] { return cached }
        let loaded = try? TextureResource.load(named: name, options: .init(semantic: .color, mipmapsMode: .allocateAndGenerateAll))
        textures[name] = loaded
        return loaded
    }

    static func sprite(_ name: String, tint: UIColor) -> UnlitMaterial {
        var material = UnlitMaterial()
        material.blending = .transparent(opacity: .init(floatLiteral: 1))
        if let image = texture(name) { material.color = .init(tint: tint, texture: .init(image)) }
        else { material.color = .init(tint: tint.withAlphaComponent(0)) }
        material.faceCulling = .none
        material.writesDepth = false
        return material
    }

    static func light(_ name: String) async -> UnlitMaterial {
        let program: UnlitMaterial.Program
        if let additive { program = additive }
        else {
            var descriptor = UnlitMaterial.Program.Descriptor()
            descriptor.blendMode = .add
            descriptor.applyPostProcessToneMap = false
            program = await UnlitMaterial.Program(descriptor: descriptor)
            additive = program
        }
        var material = UnlitMaterial(program: program)
        if let image = texture(name) { material.color = .init(tint: .white, texture: .init(image)) }
        material.blending = .transparent(opacity: .init(floatLiteral: 1))
        material.faceCulling = .none
        material.writesDepth = false
        return material
    }
}
