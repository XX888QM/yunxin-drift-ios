import RealityKit
import XCTest
import simd
@testable import YunxinDrift

@MainActor final class RaceStageDesertTests: XCTestCase {
    private let track = RaceTrack.with(id: 3)

    func testCanyonRockLeavesTheRoadClear() {
        let chunks = DesertChunk.load(), lane = RaceLane(track: track)
        XCTAssertGreaterThan(chunks.count, 20)
        XCTAssertTrue(chunks.contains { $0.distant })
        var closest = 100.0, overhead = 100.0
        for chunk in chunks {
            for index in 0..<chunk.vertices {
                let point = chunk.point(index), hit = lane.locate(SIMD2(Double(point.x), Double(point.z))), rise = Double(point.y) - hit.height
                if hit.distance < 9.6, rise > -0.1 { overhead = min(overhead, rise) } else if rise > -0.1, rise < 6 { closest = min(closest, hit.distance) }
            }
        }
        XCTAssertGreaterThan(overhead, 6, "the arch has to clear the cars and the camera")
        XCTAssertGreaterThanOrEqual(closest, 9.6)
    }

    func testParkedCarsAreInTheSharedModel() throws {
        let cars = try Entity.load(named: "city_cars.usdz")
        for name in ["parkedPickup", "parkedSedan", "parkedWagon", "parkedSUV"] { XCTAssertNotNil(cars.findEntity(named: name), name) }
    }

    func testCanyonGroundMeetsTheRoadShoulder() throws {
        let ground = try XCTUnwrap(DesertGround.shared), terrain = RaceTerrain(track: track)
        XCTAssertGreaterThan(ground.tiles.count, 20)
        XCTAssertNil(ground.height(at: SIMD2(9_000, 0)))
        for along in stride(from: 0.0, to: track.length, by: 7) {
            let frame = terrain.lane.frame(at: along)
            for side in [-1.0, 1.0] {
                XCTAssertEqual(terrain.height(at: frame.plan(side * 11)), frame.height, accuracy: 0.6, "at \(along)")
                XCTAssertLessThan(abs(terrain.height(at: frame.plan(side * 30)) - frame.height), 14, "at \(along)")
            }
        }
    }

    func testFoliageKeepsItsDetailInTheDistance() throws {
        let atlas = try XCTUnwrap(DesertFoliage.atlas)
        XCTAssertEqual(atlas.width, 2_048)
        XCTAssertGreaterThan(atlas.mipmapLevelCount, 6)
    }

    func testDrivingRoadStaysClearOfOldHighwayAndTumbleweeds() throws {
        let stage = try RaceStage(track: track)
        XCTAssertTrue(stage.landmarks.isSuperset(of: ["desert.trestle", "desert.fuel", "desert.motel"]))
        var rolling = 0
        func visit(_ node: Entity) {
            if node.name.hasPrefix("desert.weed"), let mesh = node.components[ModelComponent.self]?.mesh {
                rolling += 1
                for step in 0...12 {
                    let spot = mesh.bounds.min + mesh.bounds.extents * (Float(step) / 12)
                    XCTAssertGreaterThan(stage.lane.locate(SIMD2(Double(spot.x), Double(spot.z))).distance, 9.6, node.name)
                }
            }
            node.children.forEach(visit)
        }
        visit(stage.root)
        XCTAssertGreaterThan(rolling, 2)
    }
}
