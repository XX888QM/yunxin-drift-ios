import RealityKit
import UIKit
import simd

struct RaceMesh {
    var positions = [SIMD3<Float>]()
    var normals = [SIMD3<Float>]()
    var indices = [UInt32]()

    mutating func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>) {
        let start = UInt32(positions.count)
        let cross = simd_cross(b - a, c - a)
        let normal = simd_length_squared(cross) > 0.000001 ? simd_normalize(cross) : SIMD3<Float>(0, 1, 0)
        positions += [a, b, c, d]
        normals += Array(repeating: normal, count: 4)
        indices += [start, start + 1, start + 2, start, start + 2, start + 3]
    }

    mutating func box(center: SIMD3<Float>, size: SIMD3<Float>) {
        let a = center - size / 2
        let b = center + size / 2
        quad([a.x, a.y, a.z], [a.x, a.y, b.z], [a.x, b.y, b.z], [a.x, b.y, a.z])
        quad([b.x, a.y, b.z], [b.x, a.y, a.z], [b.x, b.y, a.z], [b.x, b.y, b.z])
        quad([a.x, b.y, a.z], [a.x, b.y, b.z], [b.x, b.y, b.z], [b.x, b.y, a.z])
        quad([a.x, a.y, b.z], [a.x, a.y, a.z], [b.x, a.y, a.z], [b.x, a.y, b.z])
        quad([a.x, a.y, b.z], [b.x, a.y, b.z], [b.x, b.y, b.z], [a.x, b.y, b.z])
        quad([b.x, a.y, a.z], [a.x, a.y, a.z], [a.x, b.y, a.z], [b.x, b.y, a.z])
    }

    mutating func orientedBox(center: SIMD3<Float>, size: SIMD3<Float>, right: SIMD3<Float>, forward: SIMD3<Float>) {
        let up = SIMD3<Float>(0, 1, 0)
        let hx = right * (size.x * 0.5)
        let hy = up * (size.y * 0.5)
        let hz = forward * (size.z * 0.5)
        let p000 = center - hx - hy - hz
        let p001 = center - hx - hy + hz
        let p010 = center - hx + hy - hz
        let p011 = center - hx + hy + hz
        let p100 = center + hx - hy - hz
        let p101 = center + hx - hy + hz
        let p110 = center + hx + hy - hz
        let p111 = center + hx + hy + hz
        quad(p000, p001, p011, p010)
        quad(p101, p100, p110, p111)
        quad(p010, p011, p111, p110)
        quad(p001, p000, p100, p101)
        quad(p001, p101, p111, p011)
        quad(p100, p000, p010, p110)
    }

    @MainActor func resource(name: String) throws -> MeshResource {
        var descriptor = MeshDescriptor(name: name)
        descriptor.positions = MeshBuffer(positions)
        descriptor.normals = MeshBuffer(normals)
        descriptor.textureCoordinates = MeshBuffer(positions.map { SIMD2<Float>($0.x / 8, $0.z / 8) })
        descriptor.primitives = .triangles(indices)
        return try MeshResource.generate(from: [descriptor])
    }

    static func ring(inner: Float, outer: Float, height: Float, segments: Int = 144) -> RaceMesh {
        var mesh = RaceMesh()
        for index in 0..<segments {
            let from = Float(index) / Float(segments) * 2 * .pi, to = Float(index + 1) / Float(segments) * 2 * .pi
            func p(_ radius: Float, _ angle: Float) -> SIMD3<Float> { [radius * cos(angle), height, radius * sin(angle)] }
            mesh.quad(p(inner, from), p(inner, to), p(outer, to), p(outer, from))
        }
        return mesh
    }
}

@MainActor enum RaceMaterials {
    static func paint(_ color: UIColor, metallic: Float = 0, roughness: Float = 0.6,
                      faceCulling: PhysicallyBasedMaterial.FaceCulling = .none) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: color)
        material.metallic = .init(floatLiteral: metallic)
        material.roughness = .init(floatLiteral: roughness)
        material.clearcoat = .init(floatLiteral: metallic > 0.2 ? 0.85 : 0)
        material.clearcoatRoughness = .init(floatLiteral: 0.12)
        material.faceCulling = faceCulling
        return material
    }

    static func bodywork(_ finish: RacePaint) -> PhysicallyBasedMaterial {
        var material = paint(pigment(finish.color), metallic: 0.66, roughness: 0.17, faceCulling: .back)
        material.specular = .init(floatLiteral: 0.12)
        material.clearcoat = .init(floatLiteral: 1)
        material.clearcoatRoughness = .init(floatLiteral: 0.035)
        var flakes: Float = 0
        switch finish.finish {
        case .solid:
            material.metallic = .init(floatLiteral: 0.06)
            material.roughness = .init(floatLiteral: 0.22)
        case .metallic:
            flakes = 0.14
        case .pearl:
            material.metallic = .init(floatLiteral: 0.52)
            material.roughness = .init(floatLiteral: 0.15)
            flakes = 0.08
        case .satin:
            material.metallic = .init(floatLiteral: 0.48)
            material.roughness = .init(floatLiteral: 0.46)
            material.clearcoat = .init(floatLiteral: 0.45)
            material.clearcoatRoughness = .init(floatLiteral: 0.42)
            flakes = 0.10
        }
        if flakes > 0, let grain = RaceSprites.flakes(flakes) { material.normal = .init(texture: .init(grain)) }
        return material
    }

    static func pigment(_ color: UIColor) -> UIColor {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: nil)
        let share = min(1, 0.80 / max(0.001, max(red, green, blue)))
        return UIColor(red: red * share, green: green * share, blue: blue * share, alpha: 1)
    }

    static func automotiveGlass() -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: UIColor(red: 0.022, green: 0.036, blue: 0.048, alpha: 1))
        material.metallic = .init(floatLiteral: 0.12)
        material.roughness = .init(floatLiteral: 0.06)
        material.clearcoat = .init(floatLiteral: 1.0)
        material.clearcoatRoughness = .init(floatLiteral: 0.02)
        material.blending = .transparent(opacity: .init(floatLiteral: 0.82))
        material.faceCulling = .back
        return material
    }

    static func trim(for name: String) -> PhysicallyBasedMaterial? {
        if name.hasSuffix("_tyre") { return rubber }
        if name.hasSuffix("_disc") { return brakeSteel }
        switch name {
        case "Cabin_glass": return automotiveGlass()
        case "Trim_tail_lens": return lens(UIColor(red: 0.39, green: 0.012, blue: 0.018, alpha: 1))
        case "Trim_optics": return lens(UIColor(red: 0.055, green: 0.08, blue: 0.11, alpha: 1))
        default: return nil
        }
    }

    private static func lens(_ tint: UIColor) -> PhysicallyBasedMaterial {
        var material = paint(tint, metallic: 0.32, roughness: 0.11)
        material.clearcoat = .init(floatLiteral: 1)
        material.clearcoatRoughness = .init(floatLiteral: 0.02)
        return material
    }

    private static let rubber: PhysicallyBasedMaterial = {
        var material = paint(UIColor(red: 0.030, green: 0.031, blue: 0.034, alpha: 1), roughness: 0.78)
        material.specular = .init(floatLiteral: 0.22)
        return material
    }()
    private static let brakeSteel = paint(UIColor(red: 0.50, green: 0.50, blue: 0.52, alpha: 1), metallic: 0.95, roughness: 0.30)

    static func mapFlakes(on node: Entity) {
        for child in node.children { mapFlakes(on: child) }
        guard var model = node.components[ModelComponent.self] else { return }
        var contents = model.mesh.contents
        contents.models = MeshModelCollection(contents.models.map { source in
            MeshResource.Model(id: source.id, parts: source.parts.map(flaked))
        })
        guard let mesh = try? MeshResource.generate(from: contents) else { return }
        model.mesh = mesh
        node.components.set(model)
    }

    private static func flaked(_ part: MeshResource.Part) -> MeshResource.Part {
        guard part.textureCoordinates == nil, let normals = part.normals?.elements, let triangles = part.triangleIndices?.elements else { return part }
        let positions = part.positions.elements
        guard normals.count == positions.count else { return part }
        var slots = [Int: UInt32](minimumCapacity: positions.count * 2)
        var points = [SIMD3<Float>](), facing = [SIMD3<Float>](), sheet = [SIMD2<Float>](), order = [UInt32]()
        order.reserveCapacity(triangles.count)
        for start in stride(from: 0, to: triangles.count - 2, by: 3) {
            let corners = [Int(triangles[start]), Int(triangles[start + 1]), Int(triangles[start + 2])]
            let normal = simd_abs(normals[corners[0]] + normals[corners[1]] + normals[corners[2]])
            let axis = normal.x > normal.y && normal.x > normal.z ? 0 : normal.y > normal.z ? 1 : 2
            for corner in corners {
                let key = corner * 3 + axis
                if let slot = slots[key] { order.append(slot); continue }
                let slot = UInt32(points.count), point = positions[corner]
                slots[key] = slot
                points.append(point)
                facing.append(normals[corner])
                sheet.append((axis == 0 ? SIMD2(point.z, point.y) : axis == 1 ? SIMD2(point.x, point.z) : SIMD2(point.x, point.y)) * 4.5)
                order.append(slot)
            }
        }
        var mapped = MeshResource.Part(id: part.id, materialIndex: part.materialIndex)
        mapped.positions = MeshBuffer(points)
        mapped.normals = MeshBuffer(facing)
        mapped.textureCoordinates = MeshBuffer(sheet)
        mapped.triangleIndices = MeshBuffer(order)
        return mapped
    }

    static func glow(_ color: UIColor, intensity: Float = 1) -> PhysicallyBasedMaterial {
        var material = paint(color, roughness: 0.25)
        material.emissiveColor = .init(color: color)
        material.emissiveIntensity = intensity
        return material
    }
}

@MainActor enum RaceSprites {
    private static var stored = [String: TextureResource]()

    static func flakes(_ strength: Float) -> TextureResource? {
        let name = "paint.flakes.\(Int(strength * 100))"
        if let stored = stored[name] { return stored }
        let side = 512
        var dice = RaceEffectDice()
        var pixels = [UInt8](repeating: 255, count: side * side * 4)
        func dab(_ x: Int, _ y: Int, _ tilt: SIMD2<Float>) {
            let slot = ((y & (side - 1)) * side + (x & (side - 1))) * 4
            let normal = simd_normalize(SIMD3(tilt.x, tilt.y, 1)) * 127.5 + 127.5
            pixels[slot] = UInt8(normal.x)
            pixels[slot + 1] = UInt8(normal.y)
            pixels[slot + 2] = UInt8(normal.z)
        }
        for y in 0..<side { for x in 0..<side { dab(x, y, .zero) } }
        for _ in 0..<52_000 {
            let x = Int(dice.unit() * Float(side)), y = Int(dice.unit() * Float(side))
            let tilt = SIMD2(dice.signed(), dice.signed()) * strength
            dab(x, y, tilt)
            if dice.unit() > 0.4 { dab(x + 1, y, tilt) }
            if dice.unit() > 0.4 { dab(x, y + 1, tilt) }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
              let texture = try? TextureResource.generate(from: image, withName: name, options: .init(semantic: .normal)) else { return nil }
        stored[name] = texture
        return texture
    }

    static func shadow() -> TextureResource? {
        let name = "vehicle.undertray"
        if let texture = stored[name] { return texture }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 256, height: 512), format: format).image { context in
            let cg = context.cgContext
            for (inset, blur, opacity) in [(42.0, 34.0, 0.87), (50, 13, 0.79)] {
                cg.setShadow(offset: CGSize(width: 320, height: 0), blur: blur, color: UIColor(white: 0, alpha: opacity).cgColor)
                let rect = CGRect(x: -320, y: 0, width: 256, height: 512).insetBy(dx: inset, dy: 1.4 * inset)
                UIColor.black.setFill()
                UIBezierPath(roundedRect: rect, cornerRadius: 43).fill()
            }
        }
        guard let pixels = image.cgImage,
              let texture = try? TextureResource.generate(from: pixels, withName: name, options: .init(semantic: .color)) else { return nil }
        stored[name] = texture
        return texture
    }
}

@MainActor final class RaceVehicleModel {
    enum RimMetal: Int {
        case graphite, silver, bronze, cream

        static func of(_ color: SIMD3<Float>) -> RimMetal {
            let warmth = (color.x - color.z) / max(0.01, color.x)
            if warmth > 0.4 { return .bronze }
            if warmth > 0.1 { return .cream }
            return color.y < 0.22 ? .graphite : .silver
        }
    }

    struct WheelFace {
        let center: SIMD3<Float>
        let axle: SIMD3<Float>
        let discRadius: Float
        let discFace: Float
        let rimRadius: Float
        let rimFace: Float
        let metal: RimMetal
    }

    struct Lamp {
        let center: SIMD3<Float>
        let facing: SIMD3<Float>
        let half: SIMD2<Float>
    }

    private struct WheelFitting {
        var side: Float = 1
        var discRadius: Float = 0.21
        var discFace: Float = 0
        var rimRadius: Float = 0.27
        var rimFace: Float = 0
        var metal = RimMetal.graphite
    }

    private struct Spring {
        var value: Float = 0
        var rate: Float = 0

        mutating func follow(_ target: Float, stiffness: Float, damping: Float, dt: Float) {
            var left = min(0.12, dt)
            while left > 0 {
                let step = min(1 / 120, left)
                left -= step
                rate += ((target - value) * stiffness * stiffness - rate * 2 * damping * stiffness) * step
                value += rate * step
            }
        }
    }

    private static var templates = [String: Entity]()
    private static var sizes = [String: SIMD3<Float>]()
    static let usualSize = SIMD3<Float>(2.2, 1.35, 4.7)

    static func size(of id: Int) -> SIMD3<Float> { assets.indices.contains(id) ? sizes[assets[id]] ?? usualSize : usualSize }
    let entity = Entity()
    let assetName: String
    private(set) var paintedPartCount = 0
    private(set) var litHeadlightLensCount = 0
    private(set) var wheels = [Entity]()
    private(set) var frontPivots = [Entity]()
    private(set) var exhausts = [SIMD3<Float>]()
    private(set) var tailLamps = [Lamp]()
    private(set) var stopLamps = [Lamp]()
    private(set) var headLamps = [Lamp]()
    private(set) var reverseLamps = [Lamp]()
    var tailLampsOn = true { didSet { if tailLampsOn != oldValue { lastBraking = nil } } }
    private(set) var tyreContacts = [SIMD3<Float>]()
    private(set) var tyreWidth: Float = 0.27
    var size: SIMD3<Float> { Self.sizes[assetName] ?? Self.usualSize }
    private(set) var brakeHeat: Float = 0
    private(set) var stopping = false
    private(set) var reversing = false
    private(set) var wheelSpinAxes = [SIMD3<Float>]()
    private var brakeLights = [ModelEntity]()
    private var centerStop: Entity?
    private var reverseLamp: Entity?
    private var wheelBases = [simd_quatf]()
    private var pivotBases = [simd_quatf]()
    private var fittings = [WheelFitting]()
    private let body = Entity()
    private var spin: Float = 0
    private var rearSpin: Float = 0
    private var wheelCenters = [SIMD3<Float>]()
    private var suspensionArms = SIMD2<Float>.zero
    private var rollingRadius: Float = 0.35
    private var visualYaw: Float = 0
    private var roll = Spring()
    private var pitch = Spring()
    private var heave = Spring()
    private var lastSpeed: Double?
    private var thrust: Float = 0
    private var clock: Float = 0
    private var lastBraking: Bool?
    private var stopHold: Float = 0
    static let stopLinger: Float = 0.28
    private(set) var shown: Float = 1

    static let assets = ["Sedan", "Fastback", "Sport", "Hyper", "Concept", "Offroad", "SUV", "Hatch", "Coupe",
                         "GT", "Wedge", "Track", "Wagon", "Mini", "Pickup"].map { "Smooth\($0).usdz" }
    init(id: Int, paint: Int? = nil) throws {
        let id = min(VehicleSkin.catalog.count - 1, max(0, id))
        assetName = Self.assets[id]
        if Self.templates[assetName] == nil { Self.templates[assetName] = try Self.prepared(Entity.load(named: assetName)) }
        if Self.sizes[assetName] == nil { Self.sizes[assetName] = Self.templates[assetName]?.visualBounds(relativeTo: nil).extents }
        guard let template = Self.templates[assetName] else {
            throw NSError(domain: "RaceAssets", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing vehicle model"])
        }
        entity.name = "vehicle.\(id)"
        body.name = "body"
        entity.addChild(body)
        let asset = template.clone(recursive: true)
        asset.name = "race.car"
        body.addChild(asset)
        applyPaint(paint ?? RacePaint.factory(for: id))
        configureLights(in: asset)
        installContactShadow(matching: asset)
        for name in ["WheelFrontL", "WheelFrontR", "WheelRearL", "WheelRearR"] {
            guard let wheel = asset.findEntity(named: name), let parent = wheel.parent else {
                throw NSError(domain: "RaceAssets", code: 2, userInfo: [NSLocalizedDescriptionKey: "Missing wheel: \(name)"])
            }
            let pivot = Entity()
            pivot.transform = wheel.transform
            parent.addChild(pivot)
            wheel.setParent(pivot, preservingWorldTransform: true)
            func fixCalipers(to node: Entity) {
                for child in Array(node.children) {
                    let name = child.name.lowercased()
                    if name.contains("brakepad") || name.contains("caliper") {
                        child.setParent(pivot, preservingWorldTransform: true)
                    } else {
                        fixCalipers(to: child)
                    }
                }
            }
            fixCalipers(to: wheel)
            pivotBases.append(pivot.orientation(relativeTo: body))
            if name.contains("Front") { frontPivots.append(pivot) }
            let center = pivot.position(relativeTo: body)
            wheelCenters.append(center)
            tyreContacts.append([center.x, 0, center.z])
            fittings.append(fitting(of: wheel, center: center))
            suspensionArms = simd_max(suspensionArms, SIMD2(abs(center.x), abs(center.z)))
            wheels.append(wheel)
            wheelBases.append(wheel.orientation(relativeTo: pivot))
            wheelSpinAxes.append(simd_normalize(pivot.orientation(relativeTo: body).inverse.act([1, 0, 0])))
        }
        rollingRadius = max(0.1, wheelCenters[0].y)
        exhausts = outlets(in: asset)
    }

    func applyPaint(_ index: Int) {
        guard RacePaint.catalog.indices.contains(index) else { return }
        let lacquer = RaceMaterials.bodywork(RacePaint.catalog[index])
        paintedPartCount = 0
        if let panel = entity.findEntity(named: "Body_paint") { paintedPartCount = Self.setMaterial(on: panel, material: lacquer) }
    }

    struct Shell {
        let inverse: simd_float4x4
        let half: SIMD3<Float>

        func gap(_ point: SIMD3<Float>) -> Float {
            let near = simd_make_float3(inverse * SIMD4<Float>(point, 1))
            return simd_length(simd_max(simd_abs(near - [0, half.y, 0]) - half, SIMD3(repeating: 0)))
        }
    }

    var shell: Shell { Shell(inverse: bodyMatrix().inverse, half: size * 0.5) }

    func veil(from eye: SIMD3<Float>) { show(min(1, max(0, (shell.gap(eye) - 0.5) / 1.5))) }

    func makeRoom(for eye: SIMD3<Float>, closing: Float, dt: Float) {
        let hidden = shell.gap(eye) < 3.5 + max(0, closing) * 0.28
        show(min(1, max(0, shown + (hidden ? -dt : dt) / 0.15)))
    }

    func warmVeil() { show(0.996) }

    func show(_ share: Float) {
        guard abs(share - shown) > 0.0039 || (share == 1 || share == 0) && shown != share else { return }
        shown = share
        entity.isEnabled = share > 0
        if share < 1 { entity.components.set(OpacityComponent(opacity: share)) } else { entity.components.remove(OpacityComponent.self) }
    }

    func bodyMatrix() -> simd_float4x4 { body.transformMatrix(relativeTo: nil) }

    func exhaustPoints() -> [SIMD3<Float>] {
        let matrix = bodyMatrix()
        return exhausts.map { simd_make_float3(matrix * SIMD4<Float>($0, 1)) }
    }

    func exhaustDirection() -> SIMD3<Float> {
        simd_normalize(simd_make_float3(bodyMatrix() * SIMD4<Float>(0, -0.06, -1, 0)))
    }

    func wheelFace(_ index: Int) -> WheelFace {
        let fit = fittings[index]
        let matrix = (wheels[index].parent ?? body).transformMatrix(relativeTo: nil)
        let axle = simd_normalize(simd_make_float3(matrix * SIMD4<Float>(wheelSpinAxes[index], 0))) * fit.side
        return WheelFace(center: simd_make_float3(matrix.columns.3), axle: axle, discRadius: fit.discRadius,
                         discFace: fit.discFace, rimRadius: fit.rimRadius, rimFace: fit.rimFace, metal: fit.metal)
    }

    func animate(speed: Double, steering: Double, slip: Double, braking: Bool, boost: Bool, dt: Double,
                 reduceMotion: Bool = false, restrained: Bool = false, rollingSpeed: Double? = nil, cornerLoad: Double = 0) {
        let travel = Float((rollingSpeed ?? speed) * max(0, dt)) / rollingRadius
        spin = (spin + max(-0.30, min(0.30, travel))).truncatingRemainder(dividingBy: 2 * .pi)
        let slide = min(1, max(0, (abs(slip) - 0.10) / 0.40))
        let countersteer = min(1, max(-1, steering * (0.70 - 0.40 * slide) - slip * (0.15 + slide)))
        rearSpin = (rearSpin + max(-0.30, min(0.30, travel * (1 + 0.5 * Float(slide))))).truncatingRemainder(dividingBy: 2 * .pi)
        let step = Float(max(0, min(dt, 0.12)))
        clock += step
        let load = Float(min(1, max(0, speed) / 24))
        visualYaw += (Float(slip * 0.095) - visualYaw) * (1 - exp(-step * 9))
        if step > 0 {
            let change = lastSpeed.map { Float((speed - $0) / dt) } ?? 0
            lastSpeed = speed
            thrust += (max(-26, min(20, change)) - thrust) * (1 - exp(-step * 10))
        }
        let lateral = Float(steering * cornerLoad * (1 - slide) * 0.046 + slip * 0.125)
        roll.follow(min(0.050, max(-0.050, lateral)) * load, stiffness: 10.5, damping: 0.62, dt: step)
        let squat: Float = (braking ? 0.015 : (boost ? -0.015 : 0)) * load - max(-0.012, min(0.010, thrust * 0.0008))
        pitch.follow(min(0.023, max(-0.023, squat)), stiffness: 11.5, damping: 0.55, dt: step)
        let ripple = load * (reduceMotion ? 0.4 : 1)
        heave.follow(ripple * (sin(clock * 23.7) * 0.0035 + sin(clock * 41.3 + 1.3) * 0.0024 + sin(clock * 9.1) * 0.0048), stiffness: 16, damping: 0.6, dt: step)
        let wanted = SIMD2(roll.value - ripple * sin(clock * 31.1 + 0.7) * 0.0013, pitch.value + ripple * sin(clock * 27.3) * 0.0016)
        let lean = wanted * Self.leanShare(reach: simd_dot(suspensionArms, simd_abs(wanted)))
        let yawTurn = simd_quatf(angle: visualYaw, axis: SIMD3<Float>(0, 1, 0))
        let pitchTurn = simd_quatf(angle: lean.y, axis: SIMD3<Float>(1, 0, 0))
        let rollTurn = simd_quatf(angle: lean.x, axis: SIMD3<Float>(0, 0, 1))
        body.orientation = yawTurn * pitchTurn * rollTurn
        let compression = simd_dot(suspensionArms, simd_abs(lean))
        body.position.y = max(heave.value, compression - 0.024)
        let upright = body.orientation.inverse * yawTurn
        for (index, wheel) in wheels.enumerated() {
            guard let pivot = wheel.parent else { continue }
            let hub = yawTurn.act(wheelCenters[index])
            tyreContacts[index] = [hub.x, 0, hub.z]
            let steer = simd_quatf(angle: index < frontPivots.count ? Float(countersteer) * 0.55 : 0, axis: SIMD3<Float>(0, 1, 0))
            pivot.setOrientation(upright * steer * pivotBases[index], relativeTo: body)
            pivot.setPosition(body.orientation.inverse.act(hub - body.position), relativeTo: body)
            wheel.setOrientation(simd_quatf(angle: index < frontPivots.count ? spin : rearSpin, axis: wheelSpinAxes[index]) * wheelBases[index], relativeTo: pivot)
        }
        reversing = (rollingSpeed ?? speed) < -0.25
        stopHold = braking ? Self.stopLinger : max(0, stopHold - step)
        stopping = stopHold > 0 && !reversing
        if step > 0 {
            if braking, stopping, speed > 7 { brakeHeat = min(1, brakeHeat + step * Float(speed) * 0.034) }
            else { brakeHeat *= exp(-step * 0.75) }
        }
        reverseLamp?.isEnabled = reversing
        if lastBraking != stopping {
            centerStop?.isEnabled = stopping
            let material = stopping ? Self.stopLamp : tailLampsOn ? Self.tailLamp : Self.idleLamp
            brakeLights.forEach { $0.model?.materials = Array(repeating: material, count: max(1, $0.model?.materials.count ?? 1)) }
            lastBraking = stopping
        }
    }

    static let longestStroke: Float = 0.048

    static func leanShare(reach: Float) -> Float {
        let knee = longestStroke * 0.6
        guard reach > knee else { return 1 }
        let room = longestStroke - knee
        return (knee + room * (1 - exp((knee - reach) / room))) / reach
    }

    private func outlets(in asset: Entity) -> [SIMD3<Float>] {
        var found = [SIMD3<Float>]()
        func collectOutlets(from node: Entity) {
            let name = node.name.lowercased()
            if name.contains("exhaust") && name.contains("bore") {
                found += Self.islands(of: node, relativeTo: body).map { [($0.min.x + $0.max.x) / 2, ($0.min.y + $0.max.y) / 2, $0.min.z] }
                return
            }
            node.children.forEach(collectOutlets)
        }
        collectOutlets(from: asset)
        return found.isEmpty ? [SIMD3<Float>(-0.62, 0.32, -2.3), SIMD3<Float>(0.62, 0.32, -2.3)] : found
    }

    static func triangles(of node: Entity, relativeTo space: Entity) -> [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] {
        var found = node.children.flatMap { triangles(of: $0, relativeTo: space) }
        guard let contents = node.components[ModelComponent.self]?.mesh.contents else { return found }
        let place = node.transformMatrix(relativeTo: space)
        for instance in contents.instances {
            guard let model = contents.models[instance.model] else { continue }
            let matrix = place * instance.transform
            for part in model.parts {
                guard let order = part.triangleIndices?.elements else { continue }
                let points = part.positions.elements.map { simd_make_float3(matrix * SIMD4<Float>($0, 1)) }
                for start in stride(from: 0, to: order.count - 2, by: 3) {
                    found.append((points[Int(order[start])], points[Int(order[start + 1])], points[Int(order[start + 2])]))
                }
            }
        }
        return found
    }

    static func islands(of node: Entity, relativeTo space: Entity) -> [BoundingBox] {
        let boxes = triangles(of: node, relativeTo: space).map { BoundingBox(min: simd_min($0, simd_min($1, $2)), max: simd_max($0, simd_max($1, $2))) }
        return boxes.sorted { $0.min.x < $1.min.x }.reduce(into: []) { found, box in
            if let last = found.last, box.min.x < last.max.x + 0.005 { found[found.count - 1] = last.union(box) } else { found.append(box) }
        }
    }

    private func fitting(of wheel: Entity, center: SIMD3<Float>) -> WheelFitting {
        var fit = WheelFitting(side: center.x < 0 ? -1 : 1, discRadius: center.y * 0.56, rimRadius: center.y * 0.73)
        var rims: Float = 0
        var shades = SIMD3<Float>(repeating: 0), covered: Float = 0
        func measure(_ node: Entity) {
            let name = node.name.lowercased()
            if ["_spokes", "_machined", "_rim"].contains(where: name.hasSuffix), let shade = Self.shade(of: node) {
                let area = Self.triangles(of: node, relativeTo: body).reduce(Float(0)) { $0 + max(0, simd_cross($1.1 - $1.0, $1.2 - $1.0).x * fit.side) }
                shades += shade * area
                covered += area
            }
            let part = name.hasSuffix("_disc") ? 0 : ["_machined", "_rim"].contains(where: name.hasSuffix) ? 1 : name.hasSuffix("_tyre") ? 2 : -1
            if part >= 0 {
                let bounds = node.visualBounds(relativeTo: body)
                let face = fit.side < 0 ? center.x - bounds.min.x : bounds.max.x - center.x
                if part == 0 { fit.discRadius = bounds.extents.y * 0.5; fit.discFace = face }
                if part == 1 {
                    rims = max(rims, bounds.extents.y * 0.5)
                    fit.rimRadius = rims
                    fit.rimFace = max(fit.rimFace, face)
                }
                if part == 2 { tyreWidth = bounds.extents.x * 0.92 }
            }
            node.children.forEach(measure)
        }
        measure(wheel)
        if covered > 0 { fit.metal = .of(shades / covered) }
        return fit
    }

    private static func shade(of node: Entity) -> SIMD3<Float>? {
        guard let material = node.components[ModelComponent.self]?.materials.first as? PhysicallyBasedMaterial else {
            return node.children.lazy.compactMap { shade(of: $0) }.first
        }
        guard let linear = CGColorSpace(name: CGColorSpace.linearSRGB),
              let parts = material.baseColor.tint.cgColor.converted(to: linear, intent: .defaultIntent, options: nil)?.components, parts.count >= 3 else { return nil }
        return SIMD3(Float(parts[0]), Float(parts[1]), Float(parts[2]))
    }

    private func installContactShadow(matching asset: Entity) {
        let bounds = asset.visualBounds(relativeTo: entity)
        let width = max(2.1, bounds.extents.x * 1.50)
        let length = max(4.3, bounds.extents.z * 1.35)
        var material = UnlitMaterial()
        material.blending = .transparent(opacity: .init(floatLiteral: 0.98))
        if let texture = RaceSprites.shadow() {
            material.color = .init(tint: .white, texture: .init(texture))
        } else {
            material.color = .init(tint: UIColor(white: 0, alpha: 0.45))
        }
        material.writesDepth = false
        let shadow = ModelEntity(mesh: .generatePlane(width: width, depth: length), materials: [material])
        shadow.name = "contact.shadow"
        shadow.position = [bounds.center.x, 0.052, bounds.center.z]
        RaceQuadBatch.layer(shadow, order: 0)
        entity.addChild(shadow)
    }

    private func configureLights(in asset: Entity) {
        if let taillights = asset.findEntity(named: "BodyTaillights") {
            collectBrakeLights(in: taillights)
            Self.setMaterial(on: taillights, material: Self.tailLamp)
            tailLamps = lamps(in: taillights, rear: true)
            lastBraking = false
        }
        if let stop = asset.findEntity(named: "BodyCenterStop") {
            Self.setMaterial(on: stop, material: Self.stopLamp)
            stop.isEnabled = false
            stopLamps = lamps(in: stop, rear: true)
            centerStop = stop
        }
        if let reverse = asset.findEntity(named: "BodyReverse") {
            Self.setMaterial(on: reverse, material: Self.reverseGlow)
            reverse.isEnabled = false
            reverseLamps = lamps(in: reverse, rear: true)
            reverseLamp = reverse
        } else {
            installReverseLenses()
        }
        if let headlights = asset.findEntity(named: "BodyHeadlights") {
            litHeadlightLensCount = Self.setMaterial(on: headlights, material: Self.headLamp)
            headLamps = lamps(in: headlights, rear: false)
        }
    }

    private func lamps(in node: Entity, rear: Bool) -> [Lamp] {
        let key = assetName + "/" + node.name
        if let known = Self.knownLamps[key] { return known }
        struct Patch { var center = SIMD3<Float>(repeating: 0), facing = SIMD3<Float>(repeating: 0), area: Float = 0
            var low = SIMD3<Float>(repeating: 9), high = SIMD3<Float>(repeating: -9)
        }
        var patches = [SIMD3<Int32>: Patch]()
        let way: Float = rear ? -1 : 1
        for (a, b, c) in Self.triangles(of: node, relativeTo: body) {
            let across = simd_cross(b - a, c - a) * 0.5
            let area = simd_length(across)
            guard area > 0, across.z * way > area * 0.25 else { continue }
            let middle = (a + b + c) / 3
            let slot = SIMD3<Int32>(middle.x < 0 ? -1 : 1, Int32(abs(middle.x) / 0.28), Int32(middle.y / 0.24))
            patches[slot, default: Patch()].center += middle * area
            patches[slot, default: Patch()].facing += across
            patches[slot, default: Patch()].area += area
            patches[slot, default: Patch()].low = simd_min(patches[slot, default: Patch()].low, simd_min(a, simd_min(b, c)))
            patches[slot, default: Patch()].high = simd_max(patches[slot, default: Patch()].high, simd_max(a, simd_max(b, c)))
        }
        let floor = (patches.values.map(\.area).max() ?? 0) * 0.12
        let found = patches.values.filter { $0.area > floor }.sorted { $0.center.x / $0.area < $1.center.x / $1.area }.map {
            Lamp(center: $0.center / $0.area, facing: simd_normalize($0.facing), half: SIMD2($0.high.x - $0.low.x, $0.high.y - $0.low.y) * 0.5)
        }
        Self.knownLamps[key] = found
        return found
    }

    private static var knownLamps = [String: [Lamp]]()
    private static let headLamp = RaceMaterials.glow(UIColor(red: 0.7, green: 0.87, blue: 1, alpha: 1), intensity: 2)
    private static let reverseGlow = RaceMaterials.glow(UIColor(red: 0.95, green: 0.97, blue: 1, alpha: 1), intensity: 3)
    private static let tailLamp = RaceMaterials.glow(UIColor(red: 0.8, green: 0.012, blue: 0.025, alpha: 1), intensity: 1.2)
    private static let idleLamp = RaceMaterials.glow(UIColor(red: 0.42, green: 0.008, blue: 0.014, alpha: 1), intensity: 0.35)
    private static let stopLamp = RaceMaterials.glow(UIColor(red: 1, green: 0.20, blue: 0.09, alpha: 1), intensity: 16)

    private static let reverseLensMesh = MeshResource.generateBox(width: 0.09, height: 0.04, depth: 0.016)

    private func installReverseLenses() {
        guard let lamp = tailLamps.min(by: { abs(abs($0.center.x) - 0.6) < abs(abs($1.center.x) - 0.6) }) else { return }
        let offset = max(0.1, abs(lamp.center.x))
        let holder = Entity()
        holder.name = "BodyReverse"
        reverseLamps = [-offset, offset].map { x in
            let center = SIMD3(x, lamp.center.y, lamp.center.z - 0.03)
            let lens = ModelEntity(mesh: Self.reverseLensMesh, materials: [Self.reverseGlow])
            lens.position = center
            holder.addChild(lens)
            return Lamp(center: center, facing: SIMD3(0, 0, -1), half: SIMD2(0.045, 0.02))
        }
        holder.isEnabled = false
        body.addChild(holder)
        reverseLamp = holder
    }

    private func collectBrakeLights(in node: Entity) {
        if let model = node as? ModelEntity { brakeLights.append(model) }
        for child in node.children { collectBrakeLights(in: child) }
    }

    private static func prepared(_ asset: Entity) -> Entity {
        if let panel = asset.findEntity(named: "Body_paint") { RaceMaterials.mapFlakes(on: panel) }
        func dress(_ node: Entity) {
            if let material = RaceMaterials.trim(for: node.name) { setMaterial(on: node, material: material) }
            else { node.children.forEach(dress) }
        }
        dress(asset)
        return asset
    }

    @discardableResult private static func setMaterial(on node: Entity, material: PhysicallyBasedMaterial) -> Int {
        var count = 0
        if let model = node as? ModelEntity, let component = model.model {
            model.model?.materials = Array(repeating: material, count: max(1, component.materials.count))
            count = 1
        }
        for child in node.children { count += setMaterial(on: child, material: material) }
        return count
    }
}
