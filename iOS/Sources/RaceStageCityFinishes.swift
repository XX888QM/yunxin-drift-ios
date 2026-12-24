import RealityKit
import UIKit
import simd

extension RaceReach {
    static let sidewalk = RaceReach(near: 0, far: 210)
    static let street = RaceReach(near: 0, far: 390)
    static let skyline = RaceReach(near: 0, far: 470)
    static let shower = RaceReach(near: 0, far: 72)
}

extension RaceKitMesh {
    mutating func pane(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ tile: RaceTile, _ extra: SIMD2<Float>) {
        quad(a, b, c, d, tile: tile)
        for index in (extras.count - 4)..<extras.count { extras[index] = extra }
    }

    mutating func sheet(_ frame: RaceFrame, _ width: Float, _ height: Float, _ tile: RaceTile, _ extra: SIMD2<Float>) {
        let w = width / 2, h = height / 2
        pane(frame.point(-w, -h, 0), frame.point(w, -h, 0), frame.point(w, h, 0), frame.point(-w, h, 0), tile, extra)
    }

    mutating func floor(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ tile: RaceTile, _ extra: SIMD2<Float> = .zero) {
        if simd_cross(b - a, d - a).y >= 0 { pane(a, b, c, d, tile, extra) } else { pane(b, a, d, c, tile.mirrored, extra) }
    }

    mutating func slab(_ frame: RaceFrame, _ size: SIMD3<Float>, _ tile: RaceTile, _ extra: SIMD2<Float> = .zero, base: Bool = true, spread: Float = 2.56) {
        let h = size / 2, span = tile.high - tile.low
        func cut(_ u: Float, _ v: Float) -> RaceTile { RaceTile(low: tile.low, high: tile.low + span * SIMD2(min(1, u / spread), min(1, v / spread))) }
        func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { frame.point(x * h.x, y * h.y, z * h.z) }
        pane(p(-1, -1, 1), p(1, -1, 1), p(1, 1, 1), p(-1, 1, 1), cut(size.x, size.y), extra)
        pane(p(1, -1, -1), p(-1, -1, -1), p(-1, 1, -1), p(1, 1, -1), cut(size.x, size.y), extra)
        pane(p(1, -1, 1), p(1, -1, -1), p(1, 1, -1), p(1, 1, 1), cut(size.z, size.y), extra)
        pane(p(-1, -1, -1), p(-1, -1, 1), p(-1, 1, 1), p(-1, 1, -1), cut(size.z, size.y), extra)
        pane(p(-1, 1, 1), p(1, 1, 1), p(1, 1, -1), p(-1, 1, -1), cut(size.x, size.z), extra)
        if base { pane(p(-1, -1, -1), p(1, -1, -1), p(1, -1, 1), p(-1, -1, 1), cut(size.x, size.z), extra) }
    }

    mutating func pole(_ from: SIMD3<Float>, _ to: SIMD3<Float>, _ radius: Float, _ tile: RaceTile, _ extra: SIMD2<Float> = .zero, sides: Int = 6, tip: Float? = nil) {
        let first = positions.count
        tube(from, to, radius: radius, tip: tip, sides: sides)
        recast(from: first, tile, extra)
    }

    mutating func recast(from first: Int, _ tile: RaceTile, _ extra: SIMD2<Float>) {
        guard first < positions.count else { return }
        var low = SIMD2<Float>(repeating: .infinity), high = SIMD2<Float>(repeating: -.infinity)
        for index in first..<uvs.count {
            low = simd_min(low, uvs[index])
            high = simd_max(high, uvs[index])
        }
        let size = simd_max(high - low, [0.0001, 0.0001])
        for index in first..<uvs.count {
            uvs[index] = tile.low + (uvs[index] - low) / size * (tile.high - tile.low)
            extras[index] = extra
        }
    }
}

enum RaceCityTile {
    static func wall(_ style: Int, _ column: Int) -> RaceTile { RaceTile(column: column, row: style, columns: 8, rows: 8, inset: 0.0006) }
    static func shop(_ index: Int) -> RaceTile { RaceTile(column: index % 4, row: index / 4, columns: 4, rows: 4, inset: 0.0006) }

    enum Street: Int {
        case paver, tactile, granite, tar, zebra, concrete, enamel, zinc, redStripe, greenStripe, blueCloth, planks, roofing, sheeting, fruit, lantern
        case vendingRed, vendingBlue, posterWarm, posterCool, menu, magazines, hazard, grate, swatches, bark, lacquer, glazed, brick, train, trainFront, lit
        case barrier, barrierSticker, soffit, subway, pillarPaint, muralDrift, muralKoi, pasteups, chalkboard, sale, lightboxRun, lightboxJazz, cartons, blooms, bottleCrate, umbrella
        case vendingCream, vendingTeal, metro, booth, wetPaver, drain, heightSign, parkingSign, busStop, bus, clothes, cabinet, exit, cinema, ramp, taxi
    }

    static func street(_ kind: Street) -> RaceTile { RaceTile(column: kind.rawValue % 8, row: kind.rawValue / 8, columns: 8, rows: 8, inset: 0.0012) }

    enum Swatch: Int {
        case cream, black, iron, red, navy, ochre, bottle, silver, warmLight, coolLight, redLight, greenLight, amberLight, blueLight, pinkLight, violetLight
        case graphite, ink, sand, brown, brass, leaf, white, rust
    }

    static func swatch(_ kind: Swatch) -> RaceTile {
        let u = (Float(kind.rawValue % 8) + 0.5) / 64, v = 1 - (3 + (Float(kind.rawValue / 8) + 0.5) / 8) / 8
        return RaceTile(low: [u, v], high: [u, v])
    }

    static func blade(_ index: Int) -> RaceTile {
        let u = Float(index % 16) / 16, top = index < 32 ? 1 - Float(index / 16) / 4 : 1
        return RaceTile(low: [u + 0.0012, top - 0.25 + 0.0012], high: [u + 0.0625 - 0.0012, top - 0.0012])
    }

    static func fascia(_ index: Int) -> RaceTile {
        let u = Float(index % 4) / 4, top = index < 16 ? 0.5 - Float(index / 4) / 16 : 0.75 - Float(index / 4 - 4) / 16
        return RaceTile(low: [u + 0.0012, top - 0.0625 + 0.0012], high: [u + 0.25 - 0.0012, top - 0.0012])
    }

    static let beacon = RaceTile(low: [0.2588, 0.3047], high: [0.2588, 0.3047])
    static let hero = RaceTile(low: [0.002, 0.002], high: [0.498, 0.248])
    static let soda = RaceTile(low: [0.502, 0.002], high: [0.748, 0.248])
    static let line = RaceTile(low: [0.752, 0.002], high: [0.998, 0.248])

    static let bladeLight: [SIMD3<Float>] = [
        [1.00, 0.39, 0.08], [0.29, 1.00, 0.38], [1.00, 0.68, 0.39], [1.00, 0.36, 0.07], [0.85, 0.63, 1.00], [0.29, 1.00, 0.41], [1.00, 0.75, 0.56], [0.35, 0.20, 1.00],
        [1.00, 0.30, 0.19], [0.21, 0.60, 1.00], [1.00, 0.71, 0.70], [1.00, 0.61, 0.27], [1.00, 0.36, 0.29], [1.00, 0.37, 0.07], [0.52, 1.00, 0.99], [0.33, 0.43, 1.00],
        [1.00, 0.44, 0.20], [0.62, 0.75, 1.00], [0.74, 0.07, 1.00], [1.00, 0.37, 0.29], [1.00, 0.88, 0.63], [1.00, 0.77, 0.30], [0.02, 0.66, 1.00], [0.30, 0.43, 1.00],
        [1.00, 0.87, 0.50], [0.85, 0.62, 1.00], [0.03, 0.34, 1.00], [0.75, 1.00, 0.17], [0.62, 0.75, 1.00], [1.00, 0.45, 0.63], [0.85, 0.89, 1.00], [0.97, 0.54, 1.00],
        [0.10, 0.75, 1.00], [0.12, 0.30, 1.00], [1.00, 0.10, 0.40], [1.00, 0.65, 0.25], [0.10, 1.00, 0.35], [1.00, 0.88, 0.70], [0.10, 0.55, 1.00], [1.00, 0.42, 0.08],
        [0.10, 1.00, 0.45], [1.00, 0.15, 0.08], [1.00, 0.12, 0.06], [0.10, 0.80, 1.00], [0.50, 0.15, 1.00], [1.00, 0.65, 0.25], [1.00, 0.42, 0.08], [1.00, 0.88, 0.70]]
    static let fasciaLight: [SIMD3<Float>] = [
        [0.74, 1.00, 0.51], [1.00, 0.39, 0.14], [0.12, 1.00, 0.30], [0.06, 0.92, 1.00], [1.00, 0.45, 0.02], [1.00, 0.08, 0.41], [1.00, 0.95, 0.79], [0.85, 1.00, 0.99],
        [1.00, 0.76, 0.70], [0.50, 0.11, 1.00], [0.67, 0.82, 1.00], [1.00, 0.97, 0.81], [1.00, 0.69, 0.24], [1.00, 0.28, 0.17], [1.00, 0.76, 0.48], [0.64, 0.63, 1.00],
        [1.00, 0.45, 0.10], [0.15, 0.45, 1.00], [1.00, 0.18, 0.12], [0.08, 0.80, 1.00], [0.85, 0.95, 1.00], [0.12, 1.00, 0.40], [1.00, 0.10, 0.42], [1.00, 0.65, 0.25],
        [1.00, 0.60, 0.22], [1.00, 0.12, 0.06], [0.70, 0.92, 1.00], [1.00, 0.65, 0.28], [1.00, 0.45, 0.10], [1.00, 0.86, 0.68], [1.00, 0.45, 0.14], [0.10, 0.70, 1.00],
        [0.12, 0.30, 1.00], [0.88, 0.92, 1.00], [1.00, 0.65, 0.25], [1.00, 0.12, 0.42], [1.00, 0.86, 0.68], [0.95, 0.90, 0.86], [1.00, 0.30, 0.45], [0.30, 0.70, 1.00],
        [0.50, 0.15, 1.00], [1.00, 0.45, 0.10], [0.45, 1.00, 0.30], [1.00, 0.15, 0.08], [0.72, 0.88, 1.00], [1.00, 0.65, 0.25], [1.00, 0.40, 0.30], [0.45, 0.65, 1.00]]
    static let roomLight: [SIMD3<Float>] = [
        [0.70, 0.95, 0.85], [1.0, 0.45, 0.18], [1.0, 0.60, 0.28], [0.85, 0.92, 1.0], [1.0, 0.22, 0.55], [1.0, 0.78, 0.55], [1.0, 0.72, 0.45], [0.55, 0.45, 1.0],
        [0.45, 0.85, 1.0], [0.60, 1.0, 0.85], [1.0, 0.55, 0.35], [1.0, 0.62, 0.30], [0.80, 0.90, 1.0], [0.35, 0.60, 1.0], [0.85, 1.0, 0.70], [0.55, 0.75, 1.0]]
    static func figure(_ index: Int) -> RaceTile { RaceTile(column: index % 8, row: index / 8, columns: 8, rows: 2, inset: 0.001) }
}

final class RaceCityGlow {
    static let side = 1_024
    static let ceiling: Float = 5
    let origin: SIMD2<Float>
    let texel: Float
    private var light: [SIMD4<Float>]

    init(lane: RaceLane) {
        let middle = (lane.low + lane.high) / 2, reach = max(lane.high.x - lane.low.x, lane.high.y - lane.low.y) / 2 + 130
        origin = SIMD2(Float(middle.x - reach), Float(middle.y - reach))
        texel = Float(reach * 2) / Float(Self.side)
        light = Array(repeating: .zero, count: Self.side * Self.side)
    }

    var span: SIMD2<Float> { SIMD2(repeating: 1 / (texel * Float(Self.side))) }

    func add(_ point: SIMD3<Float>, _ color: SIMD3<Float>, radius: Float, strength: Float) {
        let centre = SIMD2(point.x, point.z), side = Self.side
        let low = (centre - radius - origin) / texel, high = (centre + radius - origin) / texel
        let c0 = max(0, Int(low.x)), c1 = min(side - 1, Int(high.x) + 1), r0 = max(0, Int(low.y)), r1 = min(side - 1, Int(high.y) + 1)
        guard c0 <= c1, r0 <= r1 else { return }
        for row in r0...r1 {
            for column in c0...c1 {
                let spot = origin + SIMD2(Float(column) + 0.5, Float(row) + 0.5) * texel
                let fall = max(0, 1 - simd_distance_squared(spot, centre) / (radius * radius))
                guard fall > 0.001 else { continue }
                let weight = strength * fall * fall, lit = color * weight
                light[row * side + column] += SIMD4(lit, weight * max(0, min(40, point.y)))
            }
        }
    }

    @MainActor func texture(_ shade: RaceShadeMap) -> TextureResource? {
        shade.composite(width: Self.side, height: Self.side) { index in
            let value = light[index], weight = max(0.0001, (value.x + value.y + value.z) / 2.1)
            func part(_ level: Float) -> UInt8 { UInt8(max(0, min(1, (level / (1 + level * 0.30) / Self.ceiling).squareRoot())) * 255) }
            return (part(value.x), part(value.y), part(value.z), UInt8(max(0, min(1, value.w / weight / 40)) * 255))
        }
    }
}

@MainActor enum RaceCityFinish {
    static func plain(_ name: String, cards: Bool = false) -> RaceFinish { RaceFinish(name: "city.\(name)", material: UnlitMaterial(), layered: true, cards: cards) }
    static let facade = plain("facades"), shop = plain("shops"), block = plain("street"), neon = plain("neon"), screen = plain("screens"), tower = plain("skyline"), water = plain("river")
    static let canopy = plain("trees", cards: true), steam = plain("steam", cards: true)
    static let signs = plain("signs"), people = plain("people", cards: true), sheen = plain("sheen"), rain = plain("rain"), beam = plain("beam", cards: true)

    private static var library: [String: any RealityKit.Material]?

    static func graph(_ name: String) -> ShaderGraphMaterial? {
        if library == nil {
            var found = [String: any RealityKit.Material]()
            if let source = RaceGraphs.library("city_graphs") {
                for name in ["Facade", "Block", "Mover", "Neon", "Screen", "Tower", "Canopy", "Steam", "Water", "Sheen", "Rain", "People", "Beam"] {
                    if let material = source.findEntity(named: "Swatch_\(name)")?.components[ModelComponent.self]?.materials.first { found[name] = material }
                }
            }
            library = found
        }
        return library?[name] as? ShaderGraphMaterial
    }
}

extension RaceStage {
    func finishCity(_ glow: RaceCityGlow, ambient: SIMD3<Float>, movers: [RaceCityMover]) {
        func fallback(_ texture: String, _ power: Float) -> any RealityKit.Material { RaceSurfaces.printed(RaceTextures.load(texture), glow: power) }
        guard let map = glow.texture(shade) else {
            _ = finish(RaceCityFinish.facade.name) { fallback("city_walls.jpg", 0.12) }
            _ = finish(RaceCityFinish.shop.name) { fallback("city_shops.jpg", 0.35) }
            _ = finish(RaceCityFinish.block.name) { fallback("city_street.jpg", 0.12) }
            _ = finish(RaceCityFinish.neon.name) { fallback("city_signs.jpg", 1.6) }
            _ = finish(RaceCityFinish.signs.name) { fallback("city_signs2.jpg", 1.6) }
            _ = finish(RaceCityFinish.screen.name) { fallback("city_screens.jpg", 1.4) }
            _ = finish(RaceCityFinish.tower.name) { RaceSurfaces.solid(UIColor(red: 0.10, green: 0.11, blue: 0.16, alpha: 1), roughness: 0.6) }
            _ = finish(RaceCityFinish.water.name) { RaceSurfaces.solid(UIColor(red: 0.03, green: 0.04, blue: 0.08, alpha: 1), metallic: 0.4, roughness: 0.15) }
            _ = finish(RaceCityFinish.canopy.name, cards: true) { RaceSurfaces.cards(RaceTextures.load("kit_foliage.png"), sun: atmosphere.sunDirection) }
            _ = finish(RaceCityFinish.people.name, cards: true) { RaceSurfaces.cards(RaceTextures.load("city_people.png"), sun: atmosphere.sunDirection) }
            return
        }
        func image(_ file: String, raw: Bool = false) -> MaterialParameters.Value? { RaceTextures.load(file, raw: raw).map { .textureResource($0) } }
        let scene: [String: MaterialParameters.Value] = ["Glow": .textureResource(map), "Origin": .simd2Float(glow.origin), "Span": .simd2Float(glow.span), "Ambient": RaceSurfaces.color(ambient)]
        func make(_ finish: RaceFinish, _ graph: String, lit: Bool = true, _ values: [String: MaterialParameters.Value?]) {
            guard var material = RaceCityFinish.graph(graph) else { return }
            RaceSurfaces.set(&material, values.compactMapValues { $0 })
            if lit { RaceSurfaces.set(&material, scene) }
            material.faceCulling = .back
            if ["Steam", "Sheen", "Rain", "Beam"].contains(graph) { material.writesDepth = false }
            _ = self.finish(finish.name, layered: true, cards: finish.cards) { material }
        }
        let shared: [String: MaterialParameters.Value?] = ["Mirror": image("city_mirror.jpg"), "Palette": image("city_palette.png")]
        make(RaceCityFinish.facade, "Facade", shared.merging([
            "Walls": image("city_walls.jpg"), "Mask": image("city_walls_mask.jpg", raw: true), "Grid": .float(8), "Columns": .float(8), "Tile": .simd2Float([0.125, 0.5]),
            "Rooms": image("city_rooms.jpg"), "Top": .float(0), "Room": .simd3Float([3.2, 3.2, 5]), "Detail": .float(0.077), "Shine": .float(0.55), "Power": .float(1.4), "Sink": .float(0.25)]) { $1 })
        make(RaceCityFinish.shop, "Facade", shared.merging([
            "Walls": image("city_shops.jpg"), "Mask": image("city_shops_mask.jpg", raw: true), "Grid": .float(4), "Columns": .float(4), "Tile": .simd2Float([0.25, 0.25]),
            "Rooms": image("city_halls.jpg"), "Top": .float(0), "Room": .simd3Float([4.6, 4.6, 6.4]), "Detail": .float(0.107), "Shine": .float(0.45), "Power": .float(2.05), "Sink": .float(0.55)]) { $1 })
        let solid: [String: MaterialParameters.Value?] = ["Sheet": image("city_street.jpg"), "Mirror": image("city_mirror.jpg")]
        make(RaceCityFinish.block, "Block", solid)
        for mover in movers {
            make(RaceCityFinish.plain(mover.name), "Mover", solid.merging(["Path": .simd3Float(mover.path), "Period": .float(mover.period), "Begin": .float(mover.begin)]) { $1 })
        }
        make(RaceCityFinish.neon, "Neon", lit: false, ["Sheet": image("city_signs.jpg"), "Power": .float(1.9)])
        make(RaceCityFinish.signs, "Neon", lit: false, ["Sheet": image("city_signs2.jpg"), "Power": .float(1.9)])
        make(RaceCityFinish.people, "People", ["Atlas": image("city_people.png")])
        make(RaceCityFinish.rain, "Rain", [:])
        make(RaceCityFinish.beam, "Beam", lit: false, ["Color": RaceSurfaces.color([0.16, 0.17, 0.30])])
        make(RaceCityFinish.sheen, "Sheen", lit: false, [
            "Mirror": image("city_mirror.jpg"), "Noise": image("road_macro.jpg", raw: true), "Lamp": RaceSurfaces.color([2.5, 1.55, 0.80]),
            "Gap": .float(Float(RaceCityBuilder.lampGap(track.length))), "First": .float(Float(RaceCityBuilder.firstLamp)), "Power": .float(1.5)])
        make(RaceCityFinish.screen, "Screen", lit: false, ["Sheet": image("city_screens.jpg"), "Power": .float(1.6)])
        make(RaceCityFinish.tower, "Tower", lit: false, ["Lights": image("city_lights.png"), "Power": .float(2.0), "Ambient": RaceSurfaces.color(ambient)])
        make(RaceCityFinish.canopy, "Canopy", ["Atlas": image("kit_foliage.png"), "Tint": RaceSurfaces.color([1.0, 1.0, 0.9])])
        make(RaceCityFinish.water, "Water", ["Mirror": image("city_mirror.jpg"), "Noise": image("road_macro.jpg", raw: true), "Bank": .float(Float(RaceCityRiver.far))])
        make(RaceCityFinish.steam, "Steam", ["Noise": image("road_macro.jpg", raw: true)])
    }
}

struct RaceCityMover {
    let name: String
    let path: SIMD3<Float>
    let period: Float
    var begin: Float = 0
}
