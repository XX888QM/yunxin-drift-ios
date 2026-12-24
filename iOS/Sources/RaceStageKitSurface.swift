import RealityKit
import UIKit
import simd

@MainActor enum RaceTextures {
    private static var stored = [String: TextureResource]()

    static func load(_ file: String, raw: Bool = false) -> TextureResource? {
        let key = file + (raw ? ".raw" : "")
        if let texture = stored[key] { return texture }
        let texture = try? TextureResource.load(named: file, options: .init(semantic: raw ? .raw : .color))
        stored[key] = texture
        return texture
    }

    static func draw(_ name: String, width: Int, height: Int, opaque: Bool = true, raw: Bool = false, _ body: (CGContext, CGRect) -> Void) -> TextureResource? {
        if let texture = stored[name] { return texture }
        guard let image = image(width: width, height: height, opaque: opaque, body),
              let texture = try? TextureResource.generate(from: image, withName: name, options: .init(semantic: raw ? .raw : .color)) else { return nil }
        stored[name] = texture
        return texture
    }

    static func image(width: Int, height: Int, opaque: Bool = true, _ body: (CGContext, CGRect) -> Void) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = opaque
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        return UIGraphicsImageRenderer(bounds: bounds, format: format).image { body($0.cgContext, bounds) }.cgImage
    }

    nonisolated static func write(_ text: String, in rect: CGRect, size: CGFloat, color: UIColor, weight: UIFont.Weight = .black, slant: CGFloat = 0.2, spacing: CGFloat = 0, on cg: CGContext) {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        let attributes: [NSAttributedString.Key: Any] = [.font: base, .foregroundColor: color, .kern: spacing]
        let line = text as NSString
        let extent = line.size(withAttributes: attributes)
        let fit = min(1, rect.width / max(1, extent.width + extent.height * slant))
        cg.saveGState()
        cg.translateBy(x: rect.midX, y: rect.midY)
        cg.concatenate(CGAffineTransform(a: fit, b: 0, c: -slant * fit, d: fit, tx: 0, ty: 0))
        line.draw(at: CGPoint(x: -extent.width / 2, y: -extent.height / 2), withAttributes: attributes)
        cg.restoreGState()
    }
}

@MainActor enum RaceGraphs {
    private static let shared = "SurfaceGraphs"
    private static var libraries = [String: Entity]()
    private static var pending = [String: Task<Void, Never>]()

    static func library(_ name: String) -> Entity? {
        if let known = libraries[name] { return known }
        guard let url = Bundle.main.url(forResource: name, withExtension: "usda"), let library = try? Entity.load(contentsOf: url) else { return nil }
        libraries[name] = library
        return library
    }

    static func names(for track: RaceTrack) -> [String] {
        guard track.id != RaceTrack.arena.id else { return [shared] }
        let own = switch track.theme {
        case .coast: "coast_graphs"
        case .alpine: "AlpineGraphs"
        case .city: "city_graphs"
        case .desert: "desert_surfaces"
        case .harbor: "harbor_surfaces"
        }
        return [shared, own]
    }

    static func warm(_ names: [String]) async {
        let waiting = names.filter { libraries[$0] == nil }.map { name in
            if let running = pending[name] { return running }
            let task = Task {
                if let url = Bundle.main.url(forResource: name, withExtension: "usda"), let library = try? await Entity(contentsOf: url), libraries[name] == nil {
                    libraries[name] = library
                }
                pending[name] = nil
            }
            pending[name] = task
            return task
        }
        for task in waiting { await task.value }
    }
}

@MainActor enum RaceSurfaces {
    private static var graphs: [String: any RealityKit.Material]?

    static func graph(_ name: String) -> (any RealityKit.Material)? {
        if let graphs { return graphs[name] }
        var found = [String: any RealityKit.Material]()
        if let library = RaceGraphs.library("SurfaceGraphs") {
            for name in ["Tarmac", "Ground", "Card", "Flow", "Ink", "Veil"] {
                if let material = library.findEntity(named: "Swatch_\(name)")?.components[ModelComponent.self]?.materials.first as? ShaderGraphMaterial {
                    found[name] = material
                }
            }
        }
        graphs = found
        return found[name]
    }

    static func set(_ material: inout ShaderGraphMaterial, _ values: [String: MaterialParameters.Value]) {
        for (name, value) in values { try? material.setParameter(name: name, value: value) }
    }

    static func color(_ value: SIMD3<Float>) -> MaterialParameters.Value {
        .color(CGColor(colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!, components: [CGFloat(value.x), CGFloat(value.y), CGFloat(value.z), 1])!)
    }

    static func ui(_ value: SIMD3<Float>) -> UIColor {
        UIColor(cgColor: CGColor(colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!, components: [CGFloat(value.x), CGFloat(value.y), CGFloat(value.z), 1])!)
    }

    static let tiling: MaterialParameters.Texture.Sampler = {
        var sampler = MaterialParameters.Texture.Sampler()
        sampler.modify {
            $0.sAddressMode = .repeat
            $0.tAddressMode = .repeat
            $0.maxAnisotropy = 4
            $0.mipFilter = .linear
        }
        return sampler
    }()

    static func solid(_ color: UIColor, metallic: Float = 0, roughness: Float = 0.6, clearcoat: Float = 0) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.metallic = .init(floatLiteral: metallic)
        material.roughness = .init(floatLiteral: roughness)
        if clearcoat > 0 {
            material.clearcoat = .init(floatLiteral: clearcoat)
            material.clearcoatRoughness = .init(floatLiteral: 0.15)
        }
        material.faceCulling = .back
        return material
    }

    static func textured(_ file: String, relief: String? = nil, tint: UIColor = .white, scale: Float = 1, metallic: Float = 0, roughness: Float = 0.85) -> PhysicallyBasedMaterial {
        var material = solid(tint, metallic: metallic, roughness: roughness)
        if let texture = RaceTextures.load(file) { material.baseColor = .init(tint: tint, texture: .init(texture, sampler: tiling)) }
        if let relief, let texture = RaceTextures.load(relief, raw: true) { material.normal = .init(texture: .init(texture, sampler: tiling)) }
        material.textureCoordinateTransform = .init(scale: [scale, scale])
        return material
    }

    static func printed(_ texture: TextureResource?, glow: Float = 0, roughness: Float = 0.62, twoSided: Bool = false) -> PhysicallyBasedMaterial {
        var material = solid(.white, roughness: roughness)
        if let texture {
            material.baseColor = .init(tint: .white, texture: .init(texture, sampler: tiling))
            if glow > 0 {
                material.emissiveColor = .init(texture: .init(texture, sampler: tiling))
                material.emissiveIntensity = glow
            }
        }
        if twoSided { material.faceCulling = .none }
        return material
    }

    static func light(_ color: UIColor, intensity: Float) -> PhysicallyBasedMaterial {
        var material = solid(color, roughness: 0.4)
        material.emissiveColor = .init(color: color)
        material.emissiveIntensity = intensity
        return material
    }

    static func isPlain(_ material: PhysicallyBasedMaterial) -> Bool {
        guard case .opaque = material.blending, material.faceCulling == .back, material.opacityThreshold == nil, material.clearcoat.scale == 0 else { return false }
        return material.baseColor.texture == nil && material.normal.texture == nil && material.roughness.texture == nil && material.metallic.texture == nil
            && material.emissiveColor.texture == nil && linear(material.baseColor.tint).max() <= 1
    }

    static func palette(_ solids: [PhysicallyBasedMaterial], name: String) -> PhysicallyBasedMaterial {
        let glow = max(0.001, solids.map(\.emissiveIntensity).max() ?? 0)
        func sheet(_ kind: String, raw: Bool = false, _ color: (PhysicallyBasedMaterial) -> UIColor) -> MaterialParameters.Texture? {
            RaceTextures.draw("\(name).\(kind)", width: solids.count * 8, height: 8, raw: raw) { cg, _ in
                for (index, solid) in solids.enumerated() {
                    color(solid).setFill()
                    cg.fill(CGRect(x: index * 8, y: 0, width: 8, height: 8))
                }
            }.map { .init($0) }
        }
        var material = solid(.white)
        material.baseColor = .init(tint: .white, texture: sheet("base") { $0.baseColor.tint })
        material.roughness = .init(scale: 1, texture: sheet("rough", raw: true) { UIColor(white: CGFloat($0.roughness.scale), alpha: 1) })
        material.metallic = .init(scale: 1, texture: sheet("metal", raw: true) { UIColor(white: CGFloat($0.metallic.scale), alpha: 1) })
        material.emissiveColor = .init(texture: sheet("glow") { ui(linear($0.emissiveColor.color) * $0.emissiveIntensity / glow) })
        material.emissiveIntensity = glow
        return material
    }

    static func linear(_ color: UIColor) -> SIMD3<Float> {
        guard let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB), let parts = color.cgColor.converted(to: space, intent: .defaultIntent, options: nil)?.components, parts.count > 2 else { return .one }
        return SIMD3(Float(parts[0]), Float(parts[1]), Float(parts[2]))
    }

    static func cards(_ atlas: TextureResource?, tint: SIMD3<Float> = [1, 1, 1], through: SIMD3<Float> = .zero, sun: SIMD3<Float> = [0.4, 0.7, 0.3],
                      cut: Float = 0.42, sway: Float = 0, bob: Float = 0, pace: Float = 1.6) -> any RealityKit.Material {
        if var material = graph("Card") as? ShaderGraphMaterial, let atlas {
            set(&material, ["Atlas": .textureResource(atlas), "Tint": color(tint), "Through": color(through), "Sun": .simd3Float(simd_normalize(sun)),
                            "Cut": .float(cut), "Sway": .float(sway), "Bob": .float(bob), "Pace": .float(pace)])
            material.faceCulling = .back
            return material
        }
        var material = solid(ui(tint), roughness: 0.9)
        if let atlas { material.baseColor = .init(tint: ui(tint), texture: .init(atlas)) }
        material.opacityThreshold = cut
        material.specular = .init(floatLiteral: 0.1)
        return material
    }

    static func decal(_ texture: TextureResource?, tint: UIColor = .white, opacity: Float = 1) -> UnlitMaterial {
        var material = UnlitMaterial()
        if let texture { material.color = .init(tint: tint, texture: .init(texture)) } else { material.color = .init(tint: tint) }
        material.blending = .transparent(opacity: .init(floatLiteral: opacity))
        material.writesDepth = false
        return material
    }
}
