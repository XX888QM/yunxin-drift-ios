import RealityKit
import XCTest
import simd
@testable import YunxinDrift

@MainActor final class RaceStageCityTests: XCTestCase {
    func testMidnightDistrictKeepsItsSceneryOffTheRoad() throws {
        let stage = try RaceStage(track: RaceTrack.with(id: 2))
        var checked = 0
        var worst = [String: Double]()
        func visit(_ node: Entity) {
            if node.name.hasPrefix("city."), !["city.trees", "city.rain", "city.beam"].contains(node.name), let mesh = node.components[ModelComponent.self]?.mesh.lowLevelMesh {
                mesh.withUnsafeBytes(bufferIndex: 0) { raw in
                    let values = raw.bindMemory(to: Float.self), stride = mesh.descriptor.vertexLayouts[0].bufferStride / 4
                    for vertex in 0..<mesh.descriptor.vertexCapacity {
                        let hit = stage.lane.locate(SIMD2(Double(values[vertex * stride]), Double(values[vertex * stride + 2])))
                        let rise = Double(values[vertex * stride + 1]) - hit.height
                        if hit.distance < 8.9, rise > 0.12, rise < 4.1 { worst[node.name] = min(worst[node.name] ?? 100, hit.distance) }
                        checked += 1
                    }
                }
            }
            node.children.forEach(visit)
        }
        visit(stage.root)
        XCTAssertGreaterThan(checked, 100_000)
        XCTAssertTrue(worst.isEmpty, "\(worst)")
    }

    func testMidnightDistrictLoadsEveryFinishAndLandmark() throws {
        let stage = try RaceStage(track: RaceTrack.with(id: 2))
        for name in ["city.facades", "city.shops", "city.street", "city.neon", "city.screens", "city.skyline", "city.river", "city.trees", "city.sky", "city.signs", "city.people", "city.sheen", "city.rain", "city.beam"] {
            XCTAssertNotNil(stage.root.findEntity(named: name), name)
        }
        XCTAssertTrue(stage.landmarks.isSuperset(of: ["city.neon-gates", "city.railway", "city.expressway", "city.riverside", "city.old-gate", "city.cinema", "city.car-park", "city.soda-corner", "city.pagoda", "city.neon-ring", "city.rain"]))
        XCTAssertFalse(RaceCityBuilder.models.isEmpty)
        XCTAssertEqual(RaceCityBuilder.farModels.count, RaceCityBuilder.models.count)
        for name in ["Facade", "Block", "Mover", "Neon", "Screen", "Tower", "Canopy", "Steam", "Water", "Sheen", "Rain", "People", "Beam"] { XCTAssertNotNil(RaceCityFinish.graph(name), name) }
    }

    func testNoShopOrBladeSignRepeatsWithinSixtyMetres() throws {
        let stage = try RaceStage(track: RaceTrack.with(id: 2)), city = RaceCityBuilder(stage: stage)
        city.lay()
        XCTAssertGreaterThan(city.hung.count, 60)
        for (sign, places) in city.hung {
            for (index, one) in places.enumerated() {
                for two in places.dropFirst(index + 1) {
                    let gap = abs(one - two)
                    XCTAssertGreaterThanOrEqual(min(gap, stage.track.length - gap), 60, sign)
                }
            }
        }
    }

    func testEverySignHasAColourAndEveryShopARoom() {
        XCTAssertEqual(RaceCityBuilder.shops.count, 48)
        XCTAssertEqual(RaceCityTile.fasciaLight.count, 48)
        XCTAssertEqual(RaceCityTile.bladeLight.count, 48)
        XCTAssertEqual(RaceCityTile.roomLight.count, 16)
        XCTAssertTrue(RaceCityBuilder.shops.allSatisfy { $0.front < 16 && $0.room < 16 })
    }

    func testRiverbedNeverLowersTheGroundBesideTheRoad() {
        let track = RaceTrack.with(id: 2), ground = RaceTerrain(track: track)
        for along in stride(from: 0.0, to: track.length, by: 4) {
            let frame = ground.lane.frame(at: along)
            for lateral in [-14.0, -11, 11, 14] { XCTAssertGreaterThan(ground.height(at: frame.plan(lateral)), frame.height - 0.8, "\(along), \(lateral)") }
        }
        XCTAssertLessThan(ground.height(at: SIMD2(-250, 105)), -3)
    }
}
