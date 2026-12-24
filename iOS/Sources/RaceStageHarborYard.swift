import RealityKit
import UIKit
import simd

enum RaceDockPaint: Int, CaseIterable, Sendable {
    case crane, white, yellow, grey, dark, galvanised, rubber, concrete, red, blue, green, orange, wood, rope, glass, warmLens, coolLens, beacon, goLight, rust
    case boot, navy, cream, tarp, roof, rail, ladder, black, sodiumLens, amber, cabinGlow, ballast, flash

    var look: (color: SIMD3<Float>, roughness: Float, metal: Float, shine: Float, age: Float) {
        switch self {
        case .crane: ([0.62, 0.105, 0.016], 0.44, 0.10, 0, 0.62)
        case .white: ([0.62, 0.62, 0.58], 0.48, 0.05, 0, 0.45)
        case .yellow: ([0.70, 0.36, 0.012], 0.46, 0.05, 0, 0.50)
        case .grey: ([0.20, 0.215, 0.225], 0.55, 0.20, 0, 0.35)
        case .dark: ([0.022, 0.026, 0.032], 0.50, 0.30, 0, 0.20)
        case .galvanised: ([0.36, 0.38, 0.39], 0.40, 0.80, 0, 0.30)
        case .rubber: ([0.012, 0.012, 0.013], 0.82, 0, 0, 0)
        case .concrete: ([0.215, 0.21, 0.20], 0.86, 0, 0, 0.15)
        case .red: ([0.42, 0.030, 0.020], 0.45, 0.05, 0, 0.35)
        case .blue: ([0.020, 0.095, 0.22], 0.44, 0.05, 0, 0.42)
        case .green: ([0.030, 0.135, 0.075], 0.50, 0.05, 0, 0.40)
        case .orange: ([0.80, 0.19, 0.015], 0.55, 0, 0, 0.10)
        case .wood: ([0.20, 0.125, 0.065], 0.86, 0, 0, 0)
        case .rope: ([0.30, 0.25, 0.17], 0.90, 0, 0, 0)
        case .glass: ([0.012, 0.022, 0.028], 0.06, 0.40, 0, 0)
        case .warmLens: ([1.0, 0.72, 0.42], 0.40, 0, 0.62, 0)
        case .coolLens: ([0.72, 0.92, 1.0], 0.40, 0, 0.62, 0)
        case .beacon: ([1.0, 0.040, 0.020], 0.40, 0, 0.78, 1)
        case .goLight: ([0.05, 1.0, 0.35], 0.40, 0, 0.55, 0)
        case .rust: ([0.150, 0.056, 0.020], 0.85, 0, 0, 0.60)
        case .boot: ([0.19, 0.028, 0.018], 0.58, 0, 0, 0.55)
        case .navy: ([0.018, 0.036, 0.062], 0.45, 0.10, 0, 0.45)
        case .cream: ([0.52, 0.47, 0.36], 0.55, 0, 0, 0.40)
        case .tarp: ([0.035, 0.105, 0.115], 0.62, 0, 0, 0.10)
        case .roof: ([0.080, 0.105, 0.112], 0.50, 0.35, 0, 0.40)
        case .rail: ([0.30, 0.29, 0.28], 0.28, 0.90, 0, 0.35)
        case .ladder: ([0.46, 0.46, 0.44], 0.50, 0.30, 0, 0.30)
        case .black: ([0.006, 0.006, 0.007], 0.60, 0, 0, 0)
        case .sodiumLens: ([1.0, 0.52, 0.16], 0.40, 0, 0.72, 0)
        case .amber: ([1.0, 0.34, 0.02], 0.40, 0, 0.60, 1)
        case .cabinGlow: ([1.0, 0.60, 0.28], 0.30, 0, 0.155, 0)
        case .flash: ([0.86, 0.94, 1.0], 0.40, 0, 0.92, 1)
        case .ballast: ([0.085, 0.080, 0.075], 0.92, 0, 0, 0.35)
        }
    }
}

enum RaceDockCell {
    case bayRacks, bayClosed, bayWindows, bayTruck, baySpill, baySign
    case bridge, offices, hull, hullRed, brick, tank, silo
    case house, cab, hazard, cladding

    var metres: SIMD4<Float> {
        switch self {
        case .bayRacks: [0, 0, 12, 9]
        case .bayClosed: [12, 0, 12, 9]
        case .bayWindows: [24, 0, 12, 9]
        case .bayTruck: [0, 9, 12, 9]
        case .baySpill: [12, 9, 12, 9]
        case .baySign: [24, 9, 12, 9]
        case .bridge: [0, 18, 12, 9]
        case .offices: [12, 18, 12, 9]
        case .hull: [24, 18, 6, 9]
        case .hullRed: [30, 18, 6, 9]
        case .brick: [0, 27, 12, 9]
        case .tank: [12.05, 27, 5.8, 9]
        case .silo: [18.15, 27, 5.8, 9]
        case .house: [24.05, 31.65, 5.8, 4.3]
        case .cab: [30.12, 31.65, 2.86, 4.3]
        case .hazard: [33.24, 33.85, 2.72, 2.05]
        case .cladding: [25.4, 15.0, 9.4, 1.9]
        }
    }

    var tile: RaceTile { part(0, 0, 1, 1) }

    func part(_ x0: Float, _ y0: Float, _ x1: Float, _ y1: Float) -> RaceTile {
        let m = metres, edge: Float = 0.028
        func u(_ t: Float) -> Float { (m.x + min(m.z - edge, max(edge, m.z * t))) / 36 }
        func v(_ t: Float) -> Float { 1 - (m.y + min(m.w - edge, max(edge, m.w * (1 - t)))) / 36 }
        return RaceTile(low: [u(x0), v(y0)], high: [u(x1), v(y1)])
    }
}

extension RaceKitMesh {
    mutating func bar(_ from: SIMD3<Float>, _ to: SIMD3<Float>, _ wide: Float, _ deep: Float, toward hint: SIMD3<Float> = [0, 1, 0], pieces: Int = 1, capped: Bool = false) {
        let axis = to - from, length = simd_length(axis)
        guard length > 0.001 else { return }
        let along = axis / length
        let guide: SIMD3<Float> = abs(simd_dot(hint, along)) > 0.95 ? (abs(along.y) > 0.9 ? [0, 0, 1] : [0, 1, 0]) : hint
        let u = simd_normalize(simd_cross(guide, along)), v = simd_cross(along, u)
        let corners = [u * wide / -2 - v * deep / 2, u * wide / 2 - v * deep / 2, u * wide / 2 + v * deep / 2, u * wide / -2 + v * deep / 2]
        let sizes = [wide, deep, wide, deep]
        for piece in 0..<pieces {
            let a = from + axis * Float(piece) / Float(pieces), b = from + axis * Float(piece + 1) / Float(pieces)
            let start = length * Float(piece) / Float(pieces), end = length * Float(piece + 1) / Float(pieces)
            for side in 0..<4 {
                let p = corners[side], q = corners[(side + 1) % 4]
                quad(a + p, a + q, b + q, b + p, tile: RaceTile(low: [0, start], high: [sizes[side], end]))
            }
        }
        if capped {
            quad(to + corners[0], to + corners[1], to + corners[2], to + corners[3], tile: RaceTile(low: .zero, high: [wide, deep]))
            quad(from + corners[1], from + corners[0], from + corners[3], from + corners[2], tile: RaceTile(low: .zero, high: [wide, deep]))
        }
    }

    mutating func extrude(_ frame: RaceFrame, outline: [SIMD2<Float>], width: Float, bevel: Float = 0.06) {
        let middle = outline.reduce(SIMD2<Float>.zero, +) / Float(outline.count), count = outline.count
        let inner = outline.map { point -> SIMD2<Float> in
            let away = point - middle
            return middle + away * max(0.2, 1 - bevel / max(0.05, simd_length(away)))
        }
        let half = width / 2, body = half - bevel
        for index in 0..<count {
            let a = outline[index], b = outline[(index + 1) % count], c = inner[index], d = inner[(index + 1) % count], long = simd_distance(a, b)
            quad(frame.point(-body, a.y, a.x), frame.point(body, a.y, a.x), frame.point(body, b.y, b.x), frame.point(-body, b.y, b.x), tile: RaceTile(low: .zero, high: [width, long]))
            quad(frame.point(body, a.y, a.x), frame.point(half, c.y, c.x), frame.point(half, d.y, d.x), frame.point(body, b.y, b.x), tile: RaceTile(low: .zero, high: [bevel, long]))
            quad(frame.point(-half, c.y, c.x), frame.point(-body, a.y, a.x), frame.point(-body, b.y, b.x), frame.point(-half, d.y, d.x), tile: RaceTile(low: .zero, high: [bevel, long]))
        }
        for side: Float in [-1, 1] {
            let centre = vertex(frame.point(side * half, middle.y, middle.x), frame.right * side, middle)
            for index in 0...count { vertex(frame.point(side * half, inner[index % count].y, inner[index % count].x), frame.right * side, inner[index % count]) }
            for index in 0..<UInt32(count) {
                if side > 0 { triangle(centre, centre + index + 2, centre + index + 1) } else { triangle(centre, centre + index + 1, centre + index + 2) }
            }
        }
    }

    mutating func wheel(_ centre: SIMD3<Float>, axis: SIMD3<Float>, radius: Float, width: Float, sides: Int = 14) {
        tube(centre - axis * width / 2, centre + axis * width / 2, radius: radius, sides: sides, capped: true)
        tube(centre + axis * width / 2, centre - axis * width / 2, radius: radius * 0.98, sides: sides, capped: true)
    }

    mutating func rope(_ from: SIMD3<Float>, _ to: SIMD3<Float>, sag: Float, radius: Float, pieces: Int = 8, sides: Int = 4) {
        var last = from
        for piece in 1...pieces {
            let t = Float(piece) / Float(pieces)
            let next = from + (to - from) * t - [0, sag * 4 * t * (1 - t), 0]
            tube(last, next, radius: radius, sides: sides)
            last = next
        }
    }
}

@MainActor final class RaceDockyard {
    enum Sheet: Int { case boxes, freight, walls, signs }

    struct Lamp {
        var spot: SIMD3<Float>
        var reach: Float
        var power: Float
        var cool = false
    }

    private struct Batch: Hashable {
        var section: Int
        var reach: RaceReach
    }

    private struct Page: Hashable {
        var sheet: Sheet
        var zone: Int
    }

    let stage: RaceStage
    private var steel = [Batch: RaceKitMesh]()
    private var pages = [Page: RaceKitMesh]()
    private var lamps = [Lamp]()
    private var taken = [SIMD3<Float>]()
    private(set) var bulk: RaceDockBulk
    var masts = 0
    private let sun: SIMD3<Float>

    init(stage: RaceStage) {
        self.stage = stage
        sun = simd_normalize(stage.atmosphere.sunDirection)
        bulk = RaceDockBulk(low: SIMD2(Float(stage.lane.low.x), Float(stage.lane.low.y)) - 170, high: SIMD2(Float(stage.lane.high.x), Float(stage.lane.high.y)) + 170)
    }

    func ground(_ x: Float, _ z: Float) -> Float { Float(stage.ground.height(at: SIMD2(Double(x), Double(z)))) }

    func frame(_ x: Float, _ z: Float, yaw: Float = 0, rise: Float = 0) -> RaceFrame { RaceFrame(origin: [x, ground(x, z) + rise, z], yaw: yaw) }

    func clear(_ spot: SIMD3<Float>, _ gap: Double) -> Bool { stage.lane.locate(SIMD2(Double(spot.x), Double(spot.z))).distance >= gap }

    func clear(_ frame: RaceFrame, _ size: SIMD2<Float>, gap: Double = 10.4) -> Bool {
        for x in [-size.x / 2, 0, size.x / 2] {
            for z in [-size.y / 2, 0, size.y / 2] where !clear(frame.point(x, 0, z), gap) { return false }
        }
        return true
    }

    @discardableResult func claim(_ frame: RaceFrame, _ size: SIMD2<Float>) -> Bool {
        let radius = min(size.x, size.y) / 2, reach = max(size.x, size.y) / 2 - radius, count = max(1, Int((reach * 2 / max(0.4, radius)).rounded(.up)))
        let discs = (0...(reach > 0.1 ? count : 0)).map { step -> SIMD3<Float> in
            let along = reach > 0.1 ? -reach + 2 * reach * Float(step) / Float(count) : 0
            let spot = size.x > size.y ? frame.point(along, 0, 0) : frame.point(0, 0, along)
            return [spot.x, spot.z, radius]
        }
        for disc in discs {
            if bulk.top(disc.x, disc.y) > 0.4 { return false }
            for other in taken where simd_distance(SIMD2(other.x, other.y), SIMD2(disc.x, disc.y)) < other.z + disc.z - 0.05 { return false }
        }
        taken += discs
        return true
    }

    func zone(_ spot: SIMD3<Float>) -> Int { max(0, min(2, Int((spot.x + 262) / 175))) + 3 * max(0, min(2, Int((spot.z + 240) / 160))) }

    func anchor(_ section: Int) -> Double { (Double(section) + 0.5) / Double(stage.section(at: stage.track.length - 0.01) + 1) * stage.track.length }

    func paint(_ paint: RaceDockPaint, at spot: SIMD3<Float>, reach: RaceReach = .always, _ body: (inout RaceKitMesh) -> Void) {
        let wide = reach == .always || reach == .distant
        let section = wide ? zone(spot) : stage.section(at: stage.lane.locate(SIMD2(Double(spot.x), Double(spot.z))).along)
        let key = Batch(section: section, reach: wide ? .always : reach)
        var mesh = steel[key] ?? RaceKitMesh()
        steel[key] = nil
        let first = mesh.positions.count
        body(&mesh)
        let code = Float(paint.rawValue)
        for index in first..<mesh.positions.count { mesh.extras[index] = [code, paint.look.shine > 0 ? -1 : 0] }
        steel[key] = mesh
    }

    func sheet(_ sheet: Sheet, at spot: SIMD3<Float>, _ body: (inout RaceKitMesh) -> Void) {
        let key = Page(sheet: sheet, zone: zone(spot))
        var mesh = pages[key] ?? RaceKitMesh()
        pages[key] = nil
        let first = mesh.positions.count
        body(&mesh)
        if sheet != .signs { for index in first..<mesh.positions.count { mesh.extras[index] = [0, 0] } }
        pages[key] = mesh
    }

    func post(_ design: RaceDockSign, on frame: RaceFrame, width: Float, height: Float? = nil, glow: Float = 0) {
        let tile = design.tile, shape = design.shape
        sheet(.signs, at: frame.origin) { mesh in
            let first = mesh.positions.count
            mesh.panel(frame, width: width, height: height ?? width / shape, tile: tile)
            for index in first..<mesh.positions.count { mesh.extras[index] = [glow, 1] }
        }
    }

    func wall(_ cell: RaceTile, on frame: RaceFrame, width: Float, height: Float) {
        sheet(.walls, at: frame.origin) { $0.panel(frame.moved(0, height / 2, 0), width: width, height: height, tile: cell) }
    }

    func drum(_ cell: RaceDockCell, on frame: RaceFrame, radius: Float, height: Float, sides: Int, repeats: Int, rows: Int) {
        sheet(.walls, at: frame.origin) { mesh in
            for row in 0..<rows {
                let low = height * Float(row) / Float(rows), high = height * Float(row + 1) / Float(rows)
                for side in 0..<sides {
                    let a = Float(side) / Float(sides) * 2 * .pi, b = Float(side + 1) / Float(sides) * 2 * .pi
                    let per = Float(sides) / Float(repeats), step = Float(side).truncatingRemainder(dividingBy: per)
                    let p = frame.point(sin(a) * radius, 0, cos(a) * radius), q = frame.point(sin(b) * radius, 0, cos(b) * radius)
                    let tile = cell.part(step / per, 0, (step + 1) / per, 1), up = frame.up
                    let first = mesh.vertex(p + up * low, frame.right * sin(a) + frame.forward * cos(a), tile.low)
                    mesh.vertex(q + up * low, frame.right * sin(b) + frame.forward * cos(b), [tile.high.x, tile.low.y])
                    mesh.vertex(q + up * high, frame.right * sin(b) + frame.forward * cos(b), tile.high)
                    mesh.vertex(p + up * high, frame.right * sin(a) + frame.forward * cos(a), [tile.low.x, tile.high.y])
                    mesh.triangle(first, first + 1, first + 2)
                    mesh.triangle(first, first + 2, first + 3)
                }
            }
        }
    }

    func lamp(_ spot: SIMD3<Float>, reach: Float, power: Float = 1, pool: Double = 0, strength: Float = 0.8, cool: Bool = false) {
        lamps.append(Lamp(spot: spot, reach: reach, power: power, cool: cool))
        if pool > 0 { stage.shade.glow(SIMD2(Double(spot.x), Double(spot.z)), radius: pool, strength: strength) }
    }

    func block(_ frame: RaceFrame, _ size: SIMD3<Float>, shadow: Bool = true) {
        bulk.fill(frame, SIMD2(size.x, size.z), top: frame.origin.y + size.y)
        guard shadow else { return }
        let yaw = atan2(frame.forward.x, frame.forward.z)
        stage.shade.prism(SIMD2(Double(frame.origin.x), Double(frame.origin.z)), size: SIMD2(Double(size.x), Double(size.z)), yaw: yaw, height: Double(size.y), strength: 0.88)
    }

    func finish() throws {
        let paints = stage.finish("dock.steel", layered: true) { Self.steelMaterial() }
        let field = bulk, lights = RaceDockLights(lamps), sun = sun
        for key in steel.keys.sorted(by: { ($0.section, $0.reach.far) < ($1.section, $1.reach.far) }) {
            guard var mesh = steel[key] else { continue }
            field.bake(&mesh, lights: lights, sun: sun)
            let along = anchor(key.section)
            if stage.finishIsGraph(paints) {
                stage.draw(paints, along: along, reach: key.reach) { $0.append(mesh) }
            } else {
                for index in mesh.uvs.indices { mesh.uvs[index] = [(mesh.extras[index].x.rounded(.down) + 0.5) / 64, 0.84] }
                stage.draw(paints, along: along, reach: key.reach) { $0.append(mesh) }
            }
        }
        steel.removeAll()
        let boxes = Self.sheetMaterial("harbor_boxes", relief: "harbor_boxes", glow: nil, lit: 0, vary: 0.30)
        let freight = Self.sheetMaterial("harbor_freight", relief: "harbor_boxes", glow: nil, lit: 0, vary: 0.30)
        let walls = Self.sheetMaterial("harbor_walls", relief: "harbor_walls", glow: "harbor_walls_glow.jpg", lit: 8, vary: 0.35)
        let skins: [Sheet: any RealityKit.Material] = [.boxes: boxes, .freight: freight, .walls: walls, .signs: RaceDockSign.material()]
        for key in pages.keys.sorted(by: { ($0.sheet.rawValue, $0.zone) < ($1.sheet.rawValue, $1.zone) }) {
            guard var mesh = pages[key], let skin = skins[key.sheet] else { continue }
            if key.sheet == .signs {
                let power = mesh.extras
                for index in mesh.extras.indices { mesh.extras[index] = [0, 0] }
                field.bake(&mesh, lights: lights, sun: sun)
                for index in mesh.extras.indices { mesh.extras[index].x = power[index].x + abs((mesh.extras[index].x - 0.02) * 2.1277 - 1) * 1.6 }
            } else {
                field.bake(&mesh, lights: lights, sun: sun)
            }
            let name = ["dock.boxes", "dock.freight", "dock.walls", "dock.signs"][key.sheet.rawValue]
            let entity = ModelEntity(mesh: try skin is PhysicallyBasedMaterial ? mesh.resource(name: name) : mesh.framed(name: name), materials: [skin])
            entity.name = name
            stage.root.addChild(entity)
        }
        pages.removeAll()
    }

    private static var graphs: [String: any RealityKit.Material]?

    static func graph(_ name: String) -> (any RealityKit.Material)? {
        if let graphs { return graphs[name] }
        var found = [String: any RealityKit.Material]()
        if let library = RaceGraphs.library("harbor_surfaces") {
            for name in ["HarborSteel", "HarborSheet", "HarborSign", "HarborWater", "HarborBeam", "HarborGlint", "HarborSky"] {
                if let material = library.findEntity(named: "Swatch_\(name)")?.components[ModelComponent.self]?.materials.first as? ShaderGraphMaterial { found[name] = material }
            }
        }
        graphs = found
        return found[name]
    }

    static let sodium = SIMD3<Float>(1.0, 0.50, 0.17)
    static let teal = SIMD3<Float>(0.26, 0.74, 1.0)

    private static func palette() -> TextureResource? {
        RaceTextures.draw("dock.palette", width: 512, height: 24, opaque: true, raw: true) { cg, _ in
            for paint in RaceDockPaint.allCases {
                let look = paint.look, x = CGFloat(paint.rawValue) * 8
                func put(_ r: Float, _ g: Float, _ b: Float, _ y: CGFloat) {
                    cg.setFillColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: 1)
                    cg.fill(CGRect(x: x, y: y, width: 8, height: 8))
                }
                put(look.color.x.squareRoot(), look.color.y.squareRoot(), look.color.z.squareRoot(), 0)
                put(look.roughness, look.metal, look.shine, 8)
                put(look.shine > 0 ? 0 : look.age, look.shine > 0 ? look.age : 0, 0, 16)
            }
        }
    }

    private static func steelMaterial() -> any RealityKit.Material {
        if var material = graph("HarborSteel") as? ShaderGraphMaterial, let palette = palette(), let grime = RaceTextures.load("harbor_grime.jpg", raw: true) {
            RaceSurfaces.set(&material, ["Palette": .textureResource(palette), "Grime": .textureResource(grime), "Lamp": RaceSurfaces.color(sodium), "Cool": RaceSurfaces.color(teal), "Power": .float(3.4)])
            return material
        }
        var material = RaceSurfaces.solid(.white, metallic: 0.1, roughness: 0.55)
        if let palette = palette() { material.baseColor = .init(tint: UIColor(white: 0.8, alpha: 1), texture: .init(palette)) }
        return material
    }

    private static func sheetMaterial(_ file: String, relief: String, glow: String?, lit: Float, vary: Float) -> any RealityKit.Material {
        if var material = graph("HarborSheet") as? ShaderGraphMaterial, let face = RaceTextures.load(file + "_diff.jpg"),
           let bumps = RaceTextures.load(relief + "_norm.jpg", raw: true), let grime = RaceTextures.load("harbor_grime.jpg", raw: true) {
            RaceSurfaces.set(&material, ["Face": .textureResource(face), "Relief": .textureResource(bumps), "Light": .textureResource(glow.flatMap { RaceTextures.load($0) } ?? face),
                                         "Grime": .textureResource(grime), "Lamp": RaceSurfaces.color(sodium), "Cool": RaceSurfaces.color(teal), "Power": .float(3.4), "Lit": .float(lit), "Vary": .float(vary), "Depth": .float(glow == nil ? 0.80 : 0.85), "Gloss": .float(glow == nil ? 0.03 : 0.14), "Dull": .float(glow == nil ? 0.36 : 0.22)])
            return material
        }
        var material = RaceSurfaces.textured(file + "_diff.jpg", relief: relief + "_norm.jpg", roughness: 0.6)
        if let glow, let texture = RaceTextures.load(glow) {
            material.emissiveColor = .init(texture: .init(texture))
            material.emissiveIntensity = lit
        }
        return material
    }
}

extension RaceStage {
    func finishIsGraph(_ finish: RaceFinish) -> Bool {
        finish.material is ShaderGraphMaterial
    }
}

extension RaceKitMesh {
    @MainActor func framed(name: String) throws -> MeshResource {
        let description = LowLevelMesh.Descriptor(
            vertexCapacity: positions.count,
            vertexAttributes: [.init(semantic: .position, format: .float3, offset: 0), .init(semantic: .normal, format: .float3, offset: 12),
                               .init(semantic: .tangent, format: .float3, offset: 24), .init(semantic: .bitangent, format: .float3, offset: 36),
                               .init(semantic: .uv0, format: .float2, offset: 48), .init(semantic: .uv1, format: .float2, offset: 56)],
            vertexLayouts: [.init(bufferIndex: 0, bufferStride: 64)], indexCapacity: indices.count, indexType: .uint32)
        let mesh = try LowLevelMesh(descriptor: description)
        let turn = tangents()
        var low = SIMD3<Float>(repeating: .infinity), high = SIMD3<Float>(repeating: -.infinity)
        mesh.withUnsafeMutableBytes(bufferIndex: 0) { buffer in
            guard let start = buffer.baseAddress?.assumingMemoryBound(to: Float.self) else { return }
            for index in positions.indices {
                let slot = start + index * 16
                var offset = 0
                for part in [positions[index], normals[index], turn.along[index], turn.across[index]] {
                    slot[offset] = part.x
                    slot[offset + 1] = part.y
                    slot[offset + 2] = part.z
                    offset += 3
                }
                slot[12] = uvs[index].x
                slot[13] = uvs[index].y
                slot[14] = extras[index].x
                slot[15] = extras[index].y
                low = simd_min(low, positions[index])
                high = simd_max(high, positions[index])
            }
        }
        mesh.withUnsafeMutableIndices { buffer in indices.withUnsafeBytes { buffer.copyMemory(from: $0) } }
        mesh.parts.replaceAll([.init(indexCount: indices.count, bounds: BoundingBox(min: low, max: high))])
        return try MeshResource(from: mesh)
    }
}

struct RaceDockLights: Sendable {
    private let cells: [Int32: [RaceDockyard.Lamp]]
    private static let size: Float = 32

    init(_ lamps: [RaceDockyard.Lamp]) {
        var cells = [Int32: [RaceDockyard.Lamp]]()
        for lamp in lamps {
            let low = Self.cell(lamp.spot.x - lamp.reach, lamp.spot.z - lamp.reach), high = Self.cell(lamp.spot.x + lamp.reach, lamp.spot.z + lamp.reach)
            for x in low.x...high.x { for z in low.y...high.y { cells[x &* 1_000 &+ z, default: []].append(lamp) } }
        }
        self.cells = cells
    }

    private static func cell(_ x: Float, _ z: Float) -> SIMD2<Int32> { SIMD2(Int32((x / size).rounded(.down)), Int32((z / size).rounded(.down))) }

    func glow(at spot: SIMD3<Float>, facing: SIMD3<Float>) -> Float {
        let place = Self.cell(spot.x, spot.z)
        guard let near = cells[place.x &* 1_000 &+ place.y] else { return 0 }
        var warm: Float = 0, cool: Float = 0
        for lamp in near {
            let gap = lamp.spot - spot, squared = simd_length_squared(gap), limit = lamp.reach * lamp.reach
            guard squared < limit else { continue }
            let share = 1 - squared / limit, lean = simd_dot(gap, facing) / max(0.4, squared.squareRoot())
            let part = lamp.power * share * share * max(0, lean * 0.82 + 0.18)
            if lamp.cool { cool += part } else { warm += part }
        }
        return warm >= cool ? min(1, warm - cool * 0.4) : -min(1, cool - warm * 0.4)
    }
}

struct RaceDockBulk: Sendable {
    private static let cell: Float = 2
    let low: SIMD2<Float>
    let columns: Int
    let rows: Int
    private var tops: [Float]

    init(low: SIMD2<Float>, high: SIMD2<Float>) {
        self.low = low
        columns = Int((high.x - low.x) / Self.cell) + 1
        rows = Int((high.y - low.y) / Self.cell) + 1
        tops = Array(repeating: -4, count: columns * rows)
    }

    func top(_ x: Float, _ z: Float) -> Float {
        let c = Int((x - low.x) / Self.cell), r = Int((z - low.y) / Self.cell)
        return c >= 0 && r >= 0 && c < columns && r < rows ? tops[r * columns + c] : -4
    }

    private func cover(_ frame: RaceFrame, _ size: SIMD2<Float>, _ visit: (Int) -> Bool) {
        let radius = simd_length(size) / 2 + Self.cell
        let c0 = max(0, Int((frame.origin.x - radius - low.x) / Self.cell)), c1 = min(columns - 1, Int((frame.origin.x + radius - low.x) / Self.cell))
        let r0 = max(0, Int((frame.origin.z - radius - low.y) / Self.cell)), r1 = min(rows - 1, Int((frame.origin.z + radius - low.y) / Self.cell))
        guard c0 <= c1, r0 <= r1 else { return }
        for r in r0...r1 {
            for c in c0...c1 {
                let gap = SIMD3<Float>(low.x + (Float(c) + 0.5) * Self.cell - frame.origin.x, 0, low.y + (Float(r) + 0.5) * Self.cell - frame.origin.z)
                if abs(simd_dot(gap, frame.right)) <= size.x / 2, abs(simd_dot(gap, frame.forward)) <= size.y / 2, !visit(r * columns + c) { return }
            }
        }
    }

    mutating func fill(_ frame: RaceFrame, _ size: SIMD2<Float>, top: Float) {
        var slots = [Int]()
        cover(frame, size) { slots.append($0); return true }
        for slot in slots { tops[slot] = max(tops[slot], top) }
    }

    func isFree(_ frame: RaceFrame, _ size: SIMD2<Float>) -> Bool {
        var free = true
        cover(frame, size) { slot in
            if tops[slot] > 0.4 { free = false }
            return free
        }
        return free
    }

    func bake(_ mesh: inout RaceKitMesh, lights: RaceDockLights, sun: SIMD3<Float>) {
        let level = simd_length(SIMD2(sun.x, sun.z)), way = SIMD2(sun.x, sun.z) / max(0.001, level), climb = min(0.24, max(0.10, sun.y / max(0.001, level)))
        let ring: [SIMD2<Float>] = (0..<8).map { SIMD2(cos(Float($0) * .pi / 4), sin(Float($0) * .pi / 4)) }
        let strong: Float = 2.6
        let count = mesh.positions.count
        let positions = mesh.positions, normals = mesh.normals
        var extras = mesh.extras
        extras.withUnsafeMutableBufferPointer { out in
            nonisolated(unsafe) let target = out
            let chunk = 2_048
            DispatchQueue.concurrentPerform(iterations: (count + chunk - 1) / chunk) { part in
                for index in (part * chunk)..<min(count, (part + 1) * chunk) {
                    let code = target[index].x
                    guard target[index].y >= 0 else {
                        target[index] = [code + 0.49, 1]
                        continue
                    }
                    let n = normals[index], p = positions[index] + n * 1.1
                    var open: Float = 0, weight: Float = 0
                    for way in ring {
                        let face = max(0.05, 0.35 + 0.65 * (way.x * n.x + way.y * n.z))
                        var horizon: Float = 0
                        for reach: Float in [2.5, 6, 13] { horizon = max(horizon, (top(p.x + way.x * reach, p.z + way.y * reach) - p.y) / reach) }
                        open += face / (1 + horizon * horizon)
                        weight += face
                    }
                    var sky = open / weight
                    if n.y < -0.4 { sky *= 0.55 }
                    sky *= 0.70 + 0.30 * min(1, max(0, positions[index].y + 0.3) / 2.2)
                    let lean = max(0, simd_dot(n, sun)) * strong
                    var lit: Float = 1
                    if lean > 0.02 {
                        var reach: Float = 2.5
                        while reach < 90, lit > 0.01 {
                            let gap = p.y + reach * climb - top(p.x + way.x * reach, p.z + way.y * reach)
                            lit = min(lit, max(0, min(1, gap / (0.5 + reach * 0.05) + 0.4)))
                            reach += 2.5 + reach * 0.03
                        }
                    }
                    let share = (0.30 + 0.70 * sky + lean * lit) / (1 + lean)
                    let glow = lights.glow(at: positions[index], facing: n)
                    target[index] = [code + 0.49 + 0.47 * glow, max(0.12, min(1, share))]
                }
            }
        }
        mesh.extras = extras
    }
}
