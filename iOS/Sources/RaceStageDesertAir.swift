import RealityKit
import UIKit
import simd

extension RaceStage {
    static let desertWind = simd_normalize(SIMD2<Double>(0.94, 0.34))

    private func airFinish(_ name: String, graph: String, _ values: [String: MaterialParameters.Value?]) -> RaceFinish? {
        let shared: [String: MaterialParameters.Value?] = ["Mark": desertImage("desert_dust.jpg", raw: true), "Sun": .simd3Float(simd_normalize(atmosphere.sunDirection))]
        guard var material = desertGraph(graph, shared.merging(values) { $1 }) else { return nil }
        material.faceCulling = .none
        material.writesDepth = false
        return finish(name, layered: true) { material }
    }

    func stirDesert() {
        blowDrift(from: 934, to: 1_150, right: -12.5, left: 27)
        blowDrift(from: 1_476, to: 1_650, right: -20, left: 13)
        blowDrift(from: 560, to: 700, right: -22, left: 10)
        smokeCrests()
        dustDevil(at: 1_300, lateral: -66, height: 30, turn: 0)
        dustDevil(at: 640, lateral: -96, height: 34, turn: 0.4)
        rollWeeds()
    }

    private func blowDrift(from: Double, to: Double, right: Double, left: Double) {
        guard let sand = airFinish("desert.drift", graph: "Drift", ["Color": RaceSurfaces.color([0.62, 0.42, 0.25]), "Glow": RaceSurfaces.color([0.62, 0.40, 0.20]),
                                                                    "Power": .float(0.62), "Pace": .float(7)]) else { return }
        let wind = Self.desertWind, across = SIMD2(-wind.y, wind.x)
        let offsets = [right, right * 0.55 - 4.3, -8.7, -4, 0, 4, 8.7, 11, 14] + stride(from: 17.0, to: left, by: 3.3) + [left]
        let laterals = offsets.filter { $0 >= right && $0 <= left }.sorted()
        let step = 4.0
        for start in stride(from: from, to: to, by: 32) {
            let end = min(to, start + 32), rows = Int(((end - start) / step).rounded(.up))
            draw(sand, along: (start + end) / 2, reach: RaceReach(near: 0, far: 240)) { mesh in
                mesh.patch(columns: laterals.count - 1, rows: rows) { column, row in
                    let along = start + (end - start) * Double(row) / Double(rows), lateral = laterals[laterals.count - 1 - column]
                    let frame = self.lane.frame(at: along), spot = frame.plan(lateral)
                    let rise = abs(lateral) < 9 ? frame.height + 0.07 : self.ground.height(at: spot) + 0.16
                    return (self.flat(spot, height: Float(rise)), [Float(simd_dot(spot, across)), Float(simd_dot(spot, wind))])
                }
                for index in (mesh.extras.count - laterals.count * (rows + 1))..<mesh.extras.count {
                    let hit = self.lane.locate(SIMD2(Double(mesh.positions[index].x), Double(mesh.positions[index].z)))
                    let ends = min(1, min(hit.along - from, to - hit.along) / 26), sides = min(1, min(hit.lateral - right, left - hit.lateral) / 6)
                    mesh.extras[index] = [0, Float(max(0, ends) * max(0, sides))]
                }
            }
        }
    }

    private func smokeCrests() {
        guard let plume = airFinish("desert.plume", graph: "Haze", ["Color": RaceSurfaces.color([0.92, 0.66, 0.43]), "Glow": RaceSurfaces.color([1.5, 1.0, 0.56]), "Power": .float(0.78),
                                                                    "Flow": .simd2Float([0.05, 0.42]), "Near": .float(5)]) else { return }
        let wind = Self.desertWind, across = SIMD2(-wind.y, wind.x)
        var made = [SIMD2<Double>]()
        func crest(_ spot: SIMD2<Double>) -> (spot: SIMD2<Double>, rise: Double)? {
            let line = stride(from: -5.0, through: 5, by: 1).map { step -> (SIMD2<Double>, Double) in (spot + wind * step, ground.height(at: spot + wind * step)) }
            guard let top = line.indices.max(by: { line[$0].1 < line[$1].1 }), top > 0, top < line.count - 1 else { return nil }
            let lee = ground.height(at: line[top].0 + wind * 4)
            return line[top].1 - lee > 0.5 ? line[top] : nil
        }
        for along in stride(from: 945.0, to: 1_140, by: 4) {
            for lateral in stride(from: 20.0, to: 72, by: 4) {
                let centre = lane.frame(at: along).plan(lateral)
                guard made.count < 16, let top = crest(centre), !made.contains(where: { simd_distance($0, top.spot) < 15 }) else { continue }
                let spine = (-3...3).compactMap { crest(top.spot + across * Double($0) * 2.6) }
                guard spine.count == 7 else { continue }
                made.append(top.spot)
                draw(plume, at: top.spot, reach: RaceReach(near: 0, far: 300)) { mesh in
                    mesh.patch(columns: 6, rows: 3) { column, row in
                        let point = spine[column], t = Double(row) / 3
                        return (self.flat(point.spot + wind * (t * 6.5 - 0.5), height: Float(point.rise - 0.15 + 3.4 * t - 1.3 * t * t)), [Float(column) * 0.18 + Float(made.count) * 0.31, Float(t) * 0.42])
                    }
                    for row in 0..<4 {
                        for column in 0..<7 {
                            let t = Float(row) / 3, edge = 1 - abs(Float(column) - 3) / 3
                            mesh.extras[mesh.extras.count - 28 + row * 7 + column] = [0, (1 - t) * (1 - t * 0.4) * min(1, edge * 1.8)]
                        }
                    }
                }
            }
        }
    }

    private func dustDevil(at along: Double, lateral: Double, height: Float, turn: Float) {
        guard let veil = airFinish("desert.devil", graph: "Haze", ["Color": RaceSurfaces.color([0.60, 0.40, 0.26]), "Glow": RaceSurfaces.color([0.70, 0.46, 0.26]), "Power": .float(0.55),
                                                                   "Flow": .simd2Float([0.33, 0.12]), "Near": .float(12), "Curl": .float(0.028)]) else { return }
        let spot = lane.frame(at: along).plan(lateral), base = onGround(spot, ground, height: -0.3)
        let shape: [(Float, Float)] = [(0, 0.30), (0.03, 0.17), (0.08, 0.085), (0.18, 0.058), (0.32, 0.066), (0.5, 0.092), (0.7, 0.135), (0.87, 0.19), (1, 0.25)]
        draw(veil, at: spot, reach: .distant) { mesh in
            for shell in 0..<3 {
                let wide = height * (0.62 + 0.36 * Float(shell)), sides = 18, first = UInt32(mesh.positions.count), ring = UInt32(sides + 1)
                for (level, radius) in shape {
                    let bend = SIMD3<Float>(sin(level * 3.4 + turn) * 0.05, 0, cos(level * 2.6 + turn) * 0.045) * height * level
                    for side in 0...sides {
                        let angle = Float(side) / Float(sides) * 2 * .pi, out = SIMD3<Float>(cos(angle), 0, sin(angle))
                        mesh.vertex(base + bend + out * radius * wide + [0, level * height, 0], out, [Float(side) / Float(sides) * 2 + level * 0.8, level * 1.6 + Float(shell) * 0.37],
                                    [1, min(1, (1 - level) * 1.7) * (level == 0 ? 0.35 : 1) * (0.95 - 0.25 * Float(shell))])
                    }
                }
                for row in 0..<UInt32(shape.count - 1) {
                    for side in 0..<UInt32(sides) {
                        let a = first + row * ring + side
                        mesh.triangle(a, a + ring, a + ring + 1)
                        mesh.triangle(a, a + ring + 1, a + 1)
                    }
                }
            }
        }
        landmarks.insert("desert.devil")
    }

    func bramble(at centre: SIMD3<Float>, radius: Float, turn: Float, on mesh: inout RaceKitMesh) {
        for index in 0..<5 {
            let yaw = turn + Float(index) * 1.257, tip = Float(index) * 0.7 - 1.2
            let right = SIMD3<Float>(cos(yaw), 0, sin(yaw)) * radius, up = simd_normalize(SIMD3<Float>(-sin(yaw) * tip, 1, cos(yaw) * tip)) * radius, tile = DesertPlant.tumbleweed.tile
            let first = UInt32(mesh.positions.count)
            for (x, y, u, v) in [(Float(-1), Float(-1), tile.low.x, tile.low.y), (1, -1, tile.high.x, tile.low.y), (1, 1, tile.high.x, tile.high.y), (-1, 1, tile.low.x, tile.high.y)] {
                mesh.vertex(centre + right * x + up * y, simd_normalize(right * x * 0.4 + up * (y * 0.5 + 0.6)), [u, v], [0, 0.55 + y * 0.35])
            }
            mesh.triangle(first, first + 1, first + 2)
            mesh.triangle(first, first + 2, first + 3)
        }
    }

    private func rollWeeds() {
        guard let atlas = DesertFoliage.atlas else { return }
        let wind = Self.desertWind
        var made = 0
        for (from, to, side) in [(560.0, 700.0, -1.0), (880, 940, 1), (1_140, 1_200, -1), (1_290, 1_330, 1), (1_480, 1_560, -1), (1_560, 1_650, 1), (1_760, 1_880, 1)] {
            var found = false
            scatter(16, seed: 90 + made, from: from, to: to, side: side, offset: 13...34, clearance: 12.5, where: { place in
                guard !found else { return false }
                let steps = (0...12).map { place.position + wind * Double($0) * 3.2 }, heights = steps.map { self.ground.height(at: $0) }
                return zip(steps, heights).enumerated().allSatisfy { index, item in
                    let level = heights[0] + (heights[12] - heights[0]) * Double(index) / 12
                    return self.lane.locate(item.0).distance > 11.5 && (DesertGround.shared?.rock(at: item.0) ?? 0) < 0.05 && abs(item.1 - level) < 0.5
                }
            }) { place, dice in
                found = true
                let radius = dice.float(0.36, 0.52), end = place.position + wind * 38.4
                let start = onGround(place.position, ground, height: radius * 0.9), stop = onGround(end, ground, height: radius * 0.9)
                guard let material = desertGraph("Weed", ["Atlas": .textureResource(atlas), "Tint": RaceSurfaces.color([1.05, 0.92, 0.78]), "Path": .simd3Float(stop - start), "Middle": .simd3Float(start),
                                                          "Radius": .float(radius), "Period": .float(dice.float(9, 14)), "Begin": .float(dice.float(0, 1))]) else { return }
                draw(finish("desert.weed.\(made)", cards: true) { material }, at: place.position, reach: .close) { mesh in
                    bramble(at: start, radius: radius, turn: dice.float(0, 3), on: &mesh)
                    let far = mesh.vertex(stop + [0, 1.5, 0], [0, 1, 0], .zero)
                    mesh.triangle(far, far, far)
                }
            }
            if found { made += 1 }
        }
    }
}
