import RealityKit
import UIKit
import simd

enum RaceCoastSwatch: Int {
    case plaster, satin, enamel, white, silver, steel, dark, rubber, chrome, glass, tinted, lantern, teak, walnut, red, navy
    case yellow, green, terracotta, stone, sand, skin, teal, linen, tail, amber, pool, concrete, chalk, graphite, slate, bone

    var spot: SIMD2<Float> { [(Float(rawValue % 16) + 0.5) / 16, (4.5 - Float(rawValue / 16) * 1.5 + 0.75) / 24] }
}

enum RaceCoastTone: Int, CaseIterable {
    case lime, cream, ochre, apricot, coral, rose, sky, sand, crimson, navy, sun, lagoon, silver, snow, ink, mint

    var value: Float { (Float(rawValue) + 0.5) / 16 }

    var color: UIColor {
        switch self {
        case .lime: return UIColor(red: 0.915, green: 0.890, blue: 0.845, alpha: 1)
        case .cream: return UIColor(red: 0.915, green: 0.840, blue: 0.710, alpha: 1)
        case .ochre: return UIColor(red: 0.880, green: 0.700, blue: 0.450, alpha: 1)
        case .apricot: return UIColor(red: 0.950, green: 0.700, blue: 0.525, alpha: 1)
        case .coral: return UIColor(red: 0.870, green: 0.520, blue: 0.415, alpha: 1)
        case .rose: return UIColor(red: 0.920, green: 0.705, blue: 0.665, alpha: 1)
        case .sky: return UIColor(red: 0.700, green: 0.800, blue: 0.855, alpha: 1)
        case .sand: return UIColor(red: 0.850, green: 0.765, blue: 0.635, alpha: 1)
        case .crimson: return UIColor(red: 0.720, green: 0.090, blue: 0.075, alpha: 1)
        case .navy: return UIColor(red: 0.095, green: 0.170, blue: 0.330, alpha: 1)
        case .sun: return UIColor(red: 0.930, green: 0.660, blue: 0.140, alpha: 1)
        case .lagoon: return UIColor(red: 0.170, green: 0.500, blue: 0.540, alpha: 1)
        case .silver: return UIColor(red: 0.660, green: 0.680, blue: 0.700, alpha: 1)
        case .snow: return UIColor(red: 0.990, green: 0.990, blue: 0.985, alpha: 1)
        case .ink: return UIColor(red: 0.130, green: 0.140, blue: 0.160, alpha: 1)
        case .mint: return UIColor(red: 0.660, green: 0.830, blue: 0.740, alpha: 1)
        }
    }

    static let walls: [RaceCoastTone] = [.lime, .lime, .cream, .lime, .ochre, .cream, .apricot, .rose, .lime, .coral, .cream, .sky]
    static let town: [RaceCoastTone] = [.lime, .lime, .snow, .lime, .cream, .lime, .snow, .cream, .lime, .apricot, .lime, .ochre, .snow, .rose]
    static let cars: [RaceCoastTone] = [.snow, .silver, .ink, .crimson, .navy, .snow, .lagoon, .sun, .silver, .cream]
}

enum RaceCoastCell {
    case shuttersGreen, shuttersBlue, shuttersShut, stoneWindow, balcony, smallWindows, plasterUnit, plaster
    case door, archDoor, shopLeft, shopRight, arcade, garage, grille, plinth
    case roof, rubble, ashlar, hotel, hotelLit, decking, whiteBoards, thatch, redStripe, blueStripe, yellowStripe, canvas
    case palmBark, pineBark, belfry, tealBoards, teakBoards, glazing, quay
    case navyStripe, pavers, pool, nets, straw, garageWall

    var tile: RaceTile {
        func cell(_ column: Float, _ row: Float, _ width: Float = 1, _ height: Float = 1) -> RaceTile {
            RaceTile(low: SIMD2(column, 8 - row - height) / 8 + 0.0012, high: SIMD2(column + width, 8 - row) / 8 - 0.0012)
        }
        switch self {
        case .shuttersGreen: return cell(0, 0)
        case .shuttersBlue: return cell(1, 0)
        case .shuttersShut: return cell(2, 0)
        case .stoneWindow: return cell(3, 0)
        case .balcony: return cell(4, 0)
        case .smallWindows: return cell(5, 0)
        case .plasterUnit: return cell(6, 0)
        case .plaster: return cell(7, 0)
        case .door: return cell(0, 1)
        case .archDoor: return cell(1, 1)
        case .shopLeft: return cell(2, 1)
        case .shopRight: return cell(3, 1)
        case .arcade: return cell(4, 1)
        case .garage: return cell(5, 1)
        case .grille: return cell(6, 1)
        case .plinth: return cell(7, 1)
        case .roof: return cell(0, 2, 2)
        case .rubble: return cell(2, 2, 2)
        case .ashlar: return cell(4, 2, 2)
        case .hotel: return cell(6, 2)
        case .hotelLit: return cell(7, 2)
        case .decking: return cell(0, 3, 2)
        case .whiteBoards: return cell(2, 3)
        case .thatch: return cell(3, 3)
        case .redStripe: return cell(4, 3)
        case .blueStripe: return cell(5, 3)
        case .yellowStripe: return cell(6, 3)
        case .canvas: return cell(7, 3)
        case .palmBark: return cell(0, 4, 1, 2)
        case .pineBark: return cell(1, 4, 1, 2)
        case .belfry: return cell(2, 4, 2, 2)
        case .tealBoards: return cell(4, 4, 2)
        case .glazing: return cell(7, 4)
        case .teakBoards: return cell(4, 5, 2)
        case .quay: return cell(7, 5)
        case .navyStripe: return cell(3, 7)
        case .pavers: return cell(5, 7)
        case .pool: return cell(6, 7)
        case .nets: return cell(6, 4)
        case .straw: return cell(4, 7)
        case .garageWall: return cell(7, 7)
        }
    }

    func part(_ x0: Float, _ x1: Float, _ y0: Float = 0, _ y1: Float = 1) -> RaceTile {
        let whole = tile, size = whole.high - whole.low
        return RaceTile(low: whole.low + size * [x0, y0], high: whole.low + size * [x1, y1])
    }
}

extension RaceKitMesh {
    mutating func coat(_ swatch: RaceCoastSwatch, tone: RaceCoastTone = .lime, gloss: Bool = false, light: Float = 1, _ body: (inout RaceKitMesh) -> Void) {
        let first = positions.count
        body(&self)
        let mark = SIMD2<Float>(tone.value, light + (gloss ? 1.05 : 0))
        for index in first..<positions.count {
            uvs[index] = swatch.spot
            extras[index] = mark
        }
    }

    mutating func clad(_ cell: RaceCoastCell, metres: SIMD2<Float> = [3, 3], tone: RaceCoastTone = .lime, light: Float = 1, _ body: (inout RaceKitMesh) -> Void) {
        let first = positions.count
        body(&self)
        let tile = cell.tile, size = tile.high - tile.low
        for index in first..<positions.count {
            let share = simd_clamp(uvs[index] / metres, [0, 0], [1, 1])
            uvs[index] = tile.low + size * share
            extras[index] = [tone.value, light]
        }
    }

    mutating func sheet(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, tile: RaceTile, tone: RaceCoastTone = .lime,
                        light: SIMD4<Float> = [1, 1, 1, 1], normal: SIMD3<Float>? = nil) {
        let first = positions.count
        quad(a, b, c, d, tile: tile, normal: normal)
        for corner in 0..<4 { extras[first + corner] = [tone.value, light[corner]] }
    }

    mutating func cloth(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, tile: RaceTile, light: Float = 1) {
        sheet(a, b, c, d, tile: tile, light: SIMD4(repeating: light))
        sheet(b, a, d, c, tile: tile.mirrored, light: SIMD4(repeating: light * 0.72))
    }

    mutating func paved(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, cell: RaceCoastCell, metres: SIMD2<Float> = [3, 3], tone: RaceCoastTone = .lime, light: (Float, Float) = (1, 1)) {
        let wide = max(1, Int((simd_distance(a, b) / metres.x).rounded())), tall = max(1, Int((simd_distance(b, c) / metres.y).rounded()))
        func at(_ u: Float, _ v: Float) -> SIMD3<Float> {
            let low = a + (b - a) * u, high = d + (c - d) * u
            return low + (high - low) * v
        }
        for column in 0..<wide {
            for row in 0..<tall {
                let u0 = Float(column) / Float(wide), u1 = Float(column + 1) / Float(wide), v0 = Float(row) / Float(tall), v1 = Float(row + 1) / Float(tall)
                let low = light.0 + (light.1 - light.0) * v0, high = light.0 + (light.1 - light.0) * v1
                sheet(at(u0, v0), at(u1, v0), at(u1, v1), at(u0, v1), tile: cell.tile, tone: tone, light: [low, low, high, high])
            }
        }
    }
}

@MainActor enum RaceCoastSurfaces {
    private static var library: [String: any RealityKit.Material]?

    static func graph(_ name: String) -> (any RealityKit.Material)? {
        if let library { return library[name] }
        var found = [String: any RealityKit.Material]()
        if let scene = RaceGraphs.library("coast_graphs") {
            for name in ["Dome", "Sea", "Shore", "Rock", "Leaf", "Trim"] {
                if let material = scene.findEntity(named: "Swatch_\(name)")?.components[ModelComponent.self]?.materials.first as? ShaderGraphMaterial { found[name] = material }
            }
        }
        library = found
        return found[name]
    }

    static let palette: TextureResource? = RaceTextures.draw("coast.palette", width: 256, height: 4) { cg, _ in
        for tone in RaceCoastTone.allCases {
            tone.color.setFill()
            cg.fill(CGRect(x: tone.rawValue * 16, y: 0, width: 16, height: 4))
        }
    }

    static func leaf(_ file: String, tint: SIMD3<Float>, through: SIMD3<Float>, sun: SIMD3<Float>, cut: Float, sway: Float, pace: Float) -> any RealityKit.Material {
        let atlas = RaceTextures.load(file)
        if var material = graph("Leaf") as? ShaderGraphMaterial, let atlas {
            RaceSurfaces.set(&material, ["Atlas": .textureResource(atlas), "Tint": RaceSurfaces.color(tint), "Through": RaceSurfaces.color(through), "Sun": .simd3Float(simd_normalize(sun)),
                                         "Cut": .float(cut), "Sway": .float(sway), "Pace": .float(pace)])
            material.faceCulling = .back
            return material
        }
        return RaceSurfaces.cards(atlas, tint: tint, through: through, sun: sun, cut: cut, sway: sway, pace: pace)
    }

    static func trim() -> any RealityKit.Material {
        if var material = graph("Trim") as? ShaderGraphMaterial, let diff = RaceTextures.load("coast_trim_diff.jpg"),
           let mask = RaceTextures.load("coast_trim_mask.jpg", raw: true), let palette {
            RaceSurfaces.set(&material, ["Diff": .textureResource(diff), "Mask": .textureResource(mask), "Palette": .textureResource(palette)])
            return material
        }
        return RaceSurfaces.textured("coast_trim_diff.jpg", roughness: 0.85)
    }
}

extension RaceStage {
    func trimFinish() -> RaceFinish { finish("coast.trim", layered: true) { RaceCoastSurfaces.trim() } }

    func floraFinish() -> RaceFinish {
        finish("coast.flora", cards: true) {
            RaceCoastSurfaces.leaf("coast_flora.png", tint: [1.62, 1.52, 1.36], through: [0.30, 0.25, 0.09], sun: atmosphere.sunDirection, cut: 0.40, sway: 0.05, pace: 1.3)
        }
    }

    func trim(at spot: SIMD2<Double>, reach: RaceReach = .distant, _ body: (inout RaceKitMesh) -> Void) { draw(trimFinish(), at: spot, reach: reach, body) }
    func trim(along: Double, reach: RaceReach = .distant, _ body: (inout RaceKitMesh) -> Void) { draw(trimFinish(), along: along, reach: reach, body) }
}
