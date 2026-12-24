import RealityKit
import UIKit
import simd

enum DesertFoliage {
    @MainActor static let atlas: TextureResource? = {
        guard let data = DesertArchive.open("desert_foliage") else { return nil }
        func number(_ at: Int) -> Int { Int(data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: at, as: UInt32.self) }) }
        let width = number(0), height = number(4), count = number(8)
        var levels = [TextureResource.Contents.MipmapLevel](), cursor = 12
        for level in 0..<count {
            let row = max(1, width >> level) * 4, size = row * max(1, height >> level)
            levels.append(.mip(data: data.subdata(in: cursor..<(cursor + size)), bytesPerRow: row))
            cursor += size
        }
        return try? TextureResource(dimensions: .dimensions(width: width, height: height), format: .raw(pixelFormat: .rgba8Unorm_srgb), contents: .init(mipmapLevels: levels))
    }()
}

extension RaceStage {
    func desertGraph(_ name: String, _ values: [String: MaterialParameters.Value?] = [:]) -> ShaderGraphMaterial? {
        guard var material = RaceGraphs.library("desert_surfaces")?.findEntity(named: "Swatch_\(name)")?.components[ModelComponent.self]?.materials.first as? ShaderGraphMaterial else { return nil }
        RaceSurfaces.set(&material, values.compactMapValues { $0 })
        return material
    }

    func desertImage(_ file: String, raw: Bool = false) -> MaterialParameters.Value? { RaceTextures.load(file, raw: raw).map { .textureResource($0) } }

    func desertCards() -> RaceFinish {
        finish("desert.plants", cards: true) {
            let tint: SIMD3<Float> = [1.10, 1.02, 0.88]
            if let atlas = DesertFoliage.atlas,
               let material = desertGraph("Leaf", ["Atlas": .textureResource(atlas), "Tint": RaceSurfaces.color(tint), "Through": RaceSurfaces.color([0.95, 0.62, 0.20]),
                                                   "Sun": .simd3Float(simd_normalize(atmosphere.sunDirection)), "Cut": .float(0.40), "Sway": .float(0.03), "Pace": .float(1.9)]) { return material }
            return RaceSurfaces.cards(DesertFoliage.atlas, tint: tint, sun: atmosphere.sunDirection, cut: 0.40)
        }
    }

    func wireFinish() -> RaceFinish {
        finish("desert.wire", layered: true) {
            if var material = desertGraph("Wire") {
                material.faceCulling = .none
                material.writesDepth = false
                return material
            }
            return RaceSurfaces.solid(UIColor(white: 0.10, alpha: 1), metallic: 0.4, roughness: 0.6)
        }
    }

    func string(_ from: SIMD3<Float>, _ to: SIMD3<Float>, on mesh: inout RaceKitMesh) {
        let way = simd_normalize(to - from)
        let ends = [from, to].flatMap { end in [Float(-1), 1].map { mesh.vertex(end, way, [$0, 0]) } }
        mesh.triangle(ends[0], ends[1], ends[3])
        mesh.triangle(ends[0], ends[3], ends[2])
    }

    func surfaceDesert() {
        if let lap = shade.lapTexture(), let road = matteTarmac([
            "Lap": .textureResource(lap), "Tint": RaceSurfaces.color(style.asphalt), "Dust": RaceSurfaces.color(style.dust), "Shade": RaceSurfaces.color(style.shade), "Lamp": RaceSurfaces.color(.zero),
            "Paint": RaceSurfaces.color(style.edgePaint), "CentrePaint": RaceSurfaces.color(style.centrePaint), "Shine": .float(0.16),
            "Detail": desertImage("road_asphalt_diff.jpg"), "Relief": desertImage("road_asphalt_norm.jpg", raw: true), "Macro": desertImage("road_macro.jpg", raw: true)]) {
            _ = finish("road.asphalt", layered: true, worldTiled: 0.42) { road }
        }
        if let plan = shade.planTexture(), let land = desertGraph("Land", [
            "Plan": .textureResource(plan), "Origin": .simd2Float(SIMD2(Float(shade.origin.x), Float(shade.origin.y))), "Span": .simd2Float(shade.planScale),
            "SoilTint": RaceSurfaces.color(style.ground.tint), "DryTint": RaceSurfaces.color(style.dryTint * style.ground.tint), "GravelTint": RaceSurfaces.color(style.verge.tint),
            "DuneTint": RaceSurfaces.color(style.accent.tint), "DuneMean": RaceSurfaces.color([0.538, 0.306, 0.152]), "ChipTint": RaceSurfaces.color([0.44, 0.355, 0.28]), "Fill": RaceSurfaces.color([0.12, 0.10, 0.11]),
            "Shade": RaceSurfaces.color(style.shade), "Baked": .float(1), "Skylight": RaceSurfaces.color(skylight), "SoilScale": .float(style.ground.scale), "DuneScale": .float(style.accent.scale),
            "Soil": desertImage(style.ground.texture), "SoilRelief": desertImage(style.ground.relief ?? "ground_gravel_norm.jpg", raw: true), "Gravel": desertImage(style.verge.texture),
            "Dune": desertImage(style.accent.texture), "Macro": desertImage("road_macro.jpg", raw: true)]) {
            _ = finish("terrain", layered: true, worldTiled: style.ground.scale) { land }
        }
    }
}
