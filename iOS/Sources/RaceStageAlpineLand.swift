import Foundation
import RealityKit
import UIKit
import simd

enum AlpineLand {
    static let side = 512
    static let cell = 2.0
    static let low = -16.0
    static let span = 256.0
    static let lakeLevel: Float = -2.55

    static let field: [Float] = {
        guard let url = Bundle.main.url(forResource: "alpine_land", withExtension: "bin"), let data = try? Data(contentsOf: url), data.count == side * side * 2 else { return [] }
        return data.withUnsafeBytes { raw in
            (0..<(side * side)).map { Float(low + Double(UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 2, as: UInt16.self))) / 65_535 * span) }
        }
    }()

    static func height(_ spot: SIMD2<Double>) -> Double {
        let place = (spot + Double(side) * cell / 2) / cell - 0.5
        let column = max(0, min(side - 2, Int(place.x))), row = max(0, min(side - 2, Int(place.y)))
        let tx = max(0, min(1, place.x - Double(column))), ty = max(0, min(1, place.y - Double(row)))
        let start = row * side + column
        let near = Double(field[start]) * (1 - tx) + Double(field[start + 1]) * tx
        let far = Double(field[start + side]) * (1 - tx) + Double(field[start + side + 1]) * tx
        return near + (far - near) * ty
    }

    static func snow(_ spot: SIMD2<Double>) -> Double {
        let level = height(spot)
        return level > 31 ? RaceNoise.layered(spot.x / 31, spot.y / 31, octaves: 3, seed: 23) + min(0.5, (level - 34) / 90) : 0
    }

    static func outside(_ spot: SIMD2<Double>) -> Double {
        max(max(-223.4 - spot.x, spot.x - 223.4), max(-199.5 - spot.y, spot.y - 199.5))
    }

    static let shape: @Sendable (SIMD2<Double>, RaceLane.Hit, Double) -> Double = { spot, hit, height in
        guard hit.distance >= 11, !field.isEmpty else { return height }
        let land = Self.height(spot)
        return land + (height - land) * RaceTerrain.smoothstep(222, 258, outside(spot))
    }

    static func slope(_ spot: SIMD2<Double>) -> Double {
        let dx = height(spot + SIMD2(2.5, 0)) - height(spot - SIMD2(2.5, 0)), dy = height(spot + SIMD2(0, 2.5)) - height(spot - SIMD2(0, 2.5))
        return (dx * dx + dy * dy).squareRoot() / 5
    }
}

extension RaceStage {
    static func alpineGraph(_ name: String) -> (any RealityKit.Material)? {
        if let known = alpineGraphs[name] { return known }
        guard let library = RaceGraphs.library("AlpineGraphs") else { return nil }
        for name in ["Leaf", "Tree", "Lake", "Mist", "Dome"] { alpineGraphs[name] = library.findEntity(named: "Swatch_\(name)")?.components[ModelComponent.self]?.materials.first as? ShaderGraphMaterial }
        return alpineGraphs[name]
    }

    private static var alpineGraphs = [String: any RealityKit.Material]()

    func alpineBackdrop() throws {
        for (layer, low, high, rows) in [("far", Float(-9), Float(32), 8), ("near", -8.8, 18, 6)] {
            let bottom: Float = layer == "far" ? -13 : -9
            for quarter in 0..<4 {
                let skin = finish("alpine.backdrop.\(layer).\(quarter)") {
                    var material = UnlitMaterial(color: .white)
                    if let texture = RaceTextures.load("alpine_\(layer)_\(quarter).heic") { material.color = .init(tint: .white, texture: .init(texture)) }
                    material.opacityThreshold = 0.5
                    return material
                }
                var mesh = RaceKitMesh()
                let wide = 48
                for row in 0...rows {
                    let tall = low + (high - low) * Float(row) / Float(rows), lift = tall * .pi / 180
                    for column in 0...wide {
                        let turn = (Float(quarter * wide + column) / Float(wide * 4) - 0.5) * 2 * .pi
                        let distance = layer == "far" ? Float(1_150) : Self.alpineRim(turn)
                        let way = SIMD3<Float>(cos(lift) * sin(turn), sin(lift), cos(lift) * cos(turn))
                        mesh.vertex([0, 26, -15] + way * (layer == "far" ? distance : distance / cos(lift)), [0, 1, 0], [(Float(column) * 2_046 / Float(wide) + 1) / 2_048, (tall - bottom) / (high - bottom)])
                    }
                }
                for row in 0..<UInt32(rows) {
                    for column in 0..<UInt32(wide) {
                        let a = row * UInt32(wide + 1) + column, b = a + UInt32(wide + 1)
                        mesh.triangle(a, b + 1, a + 1)
                        mesh.triangle(a, b, b + 1)
                    }
                }
                try fix(mesh, skin, name: layer == "far" ? "mountain.snow" : "alpine.hills")
            }
        }
        featureCount += 4
        landmarks.insert("alpine.peaks")
    }

    func alpineSky() throws {
        guard let shell = Self.alpineGraph("Dome") as? ShaderGraphMaterial else { return }
        for half in 0..<2 {
            guard let picture = RaceTextures.load("alpine_sky_\(half).heic") else { return }
            var material = shell
            RaceSurfaces.set(&material, ["Sky": .textureResource(picture)])
            material.faceCulling = .none
            material.writesDepth = false
            var mesh = RaceKitMesh()
            mesh.patch(columns: 40, rows: 18) { column, row in
                let share = Float(column) / 40, t = Float(row) / 18, tall = -4 + 94 * t * t
                let turn = ((Float(half) + share) / 2 - 0.5) * 2 * .pi, lift = tall * .pi / 180
                return (SIMD3(cos(lift) * sin(turn), sin(lift), cos(lift) * cos(turn)) * 1_640, [(share * 2_046 + 1) / 2_048, max(0.002, min(0.999, tall / 90))])
            }
            for reach: Float in [-1_640, 1_640] { mesh.triangle(mesh.vertex(SIMD3(repeating: reach), [0, 1, 0], .zero), 0, 0) }
            let entity = ModelEntity(mesh: try mesh.resource(name: "alpine.sky"), materials: [material])
            entity.name = "alpine.sky"
            root.addChild(entity)
        }
    }

    private static func alpineRim(_ turn: Float) -> Float {
        let x = abs(sin(turn)) / 524, y = abs(cos(turn)) / (cos(turn) > 0 ? 515 : 485)
        return 1 / pow(pow(x, 6) + pow(y, 6), 1 / 6)
    }

    func alpineLake() throws {
        let skin = finish("alpine.lake", layered: true) { () -> any RealityKit.Material in
            if var material = Self.alpineGraph("Lake") as? ShaderGraphMaterial, let ripple = RaceTextures.load("ground_sand_norm.jpg", raw: true), let mirror = RaceTextures.load("alpine_mirror.jpg") {
                RaceSurfaces.set(&material, ["Ripple": .textureResource(ripple), "Mirror": .textureResource(mirror), "Deep": RaceSurfaces.color([0.006, 0.046, 0.056]),
                                             "Shoal": RaceSurfaces.color([0.030, 0.175, 0.165]), "Bed": RaceSurfaces.color([0.22, 0.20, 0.155]), "Bright": .float(0.92), "Rough": .float(0.30)])
                return material
            }
            var material = RaceSurfaces.solid(UIColor(red: 0.05, green: 0.22, blue: 0.25, alpha: 1), metallic: 0, roughness: 0.07)
            material.specular = .init(floatLiteral: 0.8)
            return material
        }
        var mesh = RaceKitMesh()
        let low = SIMD2(-192.0, -186.0), step = 3.0, columns = 102, rows = 60
        for row in 0...rows {
            for column in 0...columns {
                let spot = low + SIMD2(Double(column), Double(row)) * step, depth = Double(AlpineLand.lakeLevel) - AlpineLand.height(spot)
                mesh.vertex(flat(spot, height: AlpineLand.lakeLevel), [0, 1, 0], [Float(spot.x), Float(spot.y)], [Float(max(0, min(1, 1 - depth / 2.4))), 1])
            }
        }
        for row in 0..<UInt32(rows) {
            for column in 0..<UInt32(columns) {
                let a = row * UInt32(columns + 1) + column, b = a + UInt32(columns + 1)
                guard [a, a + 1, b, b + 1].contains(where: { mesh.extras[Int($0)].x < 1 }) else { continue }
                mesh.triangle(a, b, b + 1)
                mesh.triangle(a, b + 1, a + 1)
            }
        }
        try fix(mesh, skin, name: "alpine.lake")
        featureCount += 1
        landmarks.insert("alpine.lake")
    }

    func alpineShore() {
        let step = 1.6
        var dice = RaceDice(947)
        for row in 0..<112 {
            for column in 0..<190 {
                let spot = SIMD2(-192 + (Double(column) + dice.roll()) * step, -186 + (Double(row) + dice.roll()) * step), rise = AlpineLand.height(spot) - Double(AlpineLand.lakeLevel), roll = dice.roll()
                guard rise > -1.0, rise < 0.7, lane.locate(spot).distance > 13 else { continue }
                if rise < 0.30 { shade.soil(spot, radius: 1.9, strength: rise < 0.14 ? 1 : 0.6, verge: true) }
                let thick = RaceNoise.layered(spot.x / 17, spot.y / 17, octaves: 2, seed: 61)
                if thick > 0.05, rise > -0.30, rise < 0.14, roll < 0.8 {
                    let wide = dice.float(0.8, 1.4)
                    alpineCard(.grass, at: spot, width: wide, height: dice.float(0.7, 1.25), yaw: dice.float(0, 3), reach: .distant)
                } else if thick < -0.12, roll < 0.05 {
                    let size = dice.float(0.4, 1.5)
                    alpineBoulder(at: spot, size: [size * 1.3, size * 0.8, size], seed: row * 191 + column)
                }
            }
        }
    }

    func alpineMist() throws {
        guard var material = Self.alpineGraph("Mist") as? ShaderGraphMaterial, let mark = RaceTextures.load("road_macro.jpg", raw: true) else { return }
        RaceSurfaces.set(&material, ["Mark": .textureResource(mark), "Cool": RaceSurfaces.color([0.52, 0.62, 0.80]), "Warm": RaceSurfaces.color([1.25, 0.98, 0.72]),
                                     "Sun": .simd3Float(simd_normalize(atmosphere.sunDirection)), "Power": .float(0.62)])
        material.faceCulling = .none
        material.writesDepth = false
        let banks: [(Double, Double, Float, Float, Float)] = [
            (-60, -96, 62, 5.0, 2), (10, -88, 54, 4.4, 1.5), (-112, -78, 58, 5.4, 2.5), (40, -40, 52, 6, 5), (-40, -40, 60, 6, 4), (-120, -20, 56, 7, 6),
            (-20, 30, 60, 8, 12), (-100, 50, 52, 8, 13), (60, 40, 48, 7, 13), (-330, -40, 90, 13, 9), (-310, -170, 86, 12, 8), (-300, 90, 80, 14, 16), (-120, -330, 100, 12, 10), (40, -345, 100, 13, 11), (230, -300, 90, 14, 10),
            (330, -150, 70, 12, 22), (120, 330, 90, 15, 92), (-60, 320, 90, 15, 84)]
        var mesh = RaceKitMesh()
        for (x, y, wide, tall, lift) in banks {
            let spot = SIMD2(x, y), centre = flat(spot, height: max(AlpineLand.lakeLevel, Float(AlpineLand.outside(spot) > 215 ? ground.base : AlpineLand.height(spot))) + min(lift, tall * 0.8))
            let first = UInt32(mesh.positions.count)
            for (u, v) in [(Float(0), Float(0)), (1, 0), (1, 1), (0, 1)] { mesh.vertex(centre, [0, 1, 0], [u, v], [wide, tall]) }
            mesh.triangle(first, first + 1, first + 2)
            mesh.triangle(first, first + 2, first + 3)
        }
        let low = mesh.positions.reduce(SIMD3<Float>(repeating: .infinity)) { simd_min($0, $1) } - [100, 20, 100], high = mesh.positions.reduce(SIMD3<Float>(repeating: -.infinity)) { simd_max($0, $1) } + [100, 20, 100]
        for corner in [low, high] { mesh.triangle(mesh.vertex(corner, [0, 1, 0], [0, 0], [0, 0]), 0, 0) }
        try fix(mesh, RaceFinish(name: "alpine.mist", material: material, layered: true))
    }
}
