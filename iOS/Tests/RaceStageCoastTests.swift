import RealityKit
import XCTest
import simd
@testable import YunxinDrift

@MainActor final class RaceStageCoastTests: XCTestCase {
    func testLayeredCoastSceneryStaysOffTheLap() throws {
        let stage = try RaceStage(track: RaceTrack.with(id: 0))
        var checked = 0, closest = Double.infinity, lowest = Double.infinity
        func visit(_ node: Entity) {
            if ["coast.trim", "coast.flora", "coast.rock", "coast.people"].contains(node.name), let mesh = node.components[ModelComponent.self]?.mesh.lowLevelMesh {
                mesh.withUnsafeBytes(bufferIndex: 0) { raw in
                    let values = raw.bindMemory(to: Float.self)
                    for index in stride(from: 0, to: mesh.descriptor.vertexCapacity * 16, by: 16 * 3) {
                        let hit = stage.lane.locate(SIMD2(Double(values[index]), Double(values[index + 2]))), rise = Double(values[index + 1]) - hit.height
                        XCTAssertTrue(rise.isFinite)
                        checked += 1
                        if rise > 0.12, rise < 4.1 { closest = min(closest, hit.distance) }
                        if rise >= 4.1, hit.distance < 9 { lowest = min(lowest, rise) }
                    }
                }
            }
            node.children.forEach(visit)
        }
        visit(stage.root)
        XCTAssertGreaterThan(checked, 20_000)
        XCTAssertGreaterThan(closest, 9.6)
        XCTAssertGreaterThan(lowest, 5)
    }

    func testCoastLandKeepsTheShoulderAndMeetsTheSea() {
        let ground = RaceTerrain(track: RaceTrack.with(id: 0))
        for along in stride(from: 0.0, to: ground.lane.length, by: 9) {
            let frame = ground.lane.frame(at: along)
            for lateral in [-10.5, 10.5] {
                XCTAssertEqual(RaceCoastLand.shape(frame.plan(lateral), ground.lane.locate(frame.plan(lateral)), 5), 5, accuracy: 0.001)
            }
            XCTAssertGreaterThan(ground.height(at: frame.plan(12)), RaceCoastLand.level + 0.8, "shoulder at \(along)")
            XCTAssertLessThan(ground.height(at: frame.plan(RaceCoastLand.shoreline(at: along).reach + 14)), RaceCoastLand.level, "sea at \(along)")
        }
    }

    func testCliffKeepsItsStepsClearOfTheRoad() {
        let cliff = RaceStage.coastCliff
        for along in stride(from: cliff.from, through: cliff.to, by: 1) {
            for row in 0..<RaceCoastCliff.rows {
                let point = cliff.point(along, row)
                XCTAssertGreaterThan(point.lateral, 10.4, "row \(row) at \(along)")
                XCTAssertTrue(point.height.isFinite)
            }
        }
        XCTAssertGreaterThan(cliff.point(960, 17).height, 10)
    }

    func testTerracesRiseAwayFromTheSeafront() {
        var last = 0.0
        for away in stride(from: 11.0, through: 90, by: 0.5) {
            let rise = RaceCoastLand.terrace(away)
            XCTAssertGreaterThanOrEqual(rise, last)
            last = rise
        }
        XCTAssertEqual(last, Double(RaceCoastLand.terraces) * RaceCoastLand.terraceRise, accuracy: 0.001)
        XCTAssertEqual(RaceCoastLand.terrace(20), 0, accuracy: 0.001)
    }

    func testCoastMaterialsLoad() {
        for name in ["Dome", "Sea", "Shore", "Rock", "Leaf", "Trim"] { XCTAssertNotNil(RaceCoastSurfaces.graph(name), name) }
        for file in ["coast_flora.png", "coast_trim_diff.jpg", "coast_rock.jpg", "coast_rock_norm.jpg", "coast_sky.jpg", "coast_sky_near.jpg", "coast_people.png"] { XCTAssertNotNil(RaceTextures.load(file), file) }
        XCTAssertNoThrow(try EnvironmentResource.load(named: "coast_sky"))
        XCTAssertNoThrow(try Entity.load(named: "coast_parked.usdz"))
    }
}
