import RealityKit
import XCTest
import simd
@testable import YunxinDrift

@MainActor final class RaceStageAlpineTests: XCTestCase {
    func testLandFallsAwayBesideTheClimbButNeverUnderTheRoad() {
        XCTAssertEqual(AlpineLand.field.count, AlpineLand.side * AlpineLand.side)
        let track = RaceTrack.with(id: 1), ground = RaceTerrain(track: track), lane = ground.lane
        let terrace = lane.frame(at: 800)
        XCTAssertGreaterThan(terrace.height - ground.height(at: terrace.plan(-22)), 10)
        XCTAssertLessThan(ground.height(at: SIMD2(-38, -92)), Double(AlpineLand.lakeLevel))
        for along in [926.0, 1_034, 1_362] {
            let view = lane.frame(at: along)
            XCTAssertGreaterThan(view.height - ground.height(at: view.plan(-24)), 7, "\(along)")
        }
        for along in stride(from: 0.0, to: track.length, by: 6) {
            let frame = lane.frame(at: along)
            for lateral in [-10.5, 10.5] { XCTAssertEqual(ground.height(at: frame.plan(lateral)), frame.height - 0.2, accuracy: 0.5, "\(along), \(lateral)") }
        }
    }

    func testStageCarriesItsLandmarksAndStaysWithinBudget() throws {
        let stage = try RaceStage(track: RaceTrack.with(id: 1))
        for name in ["alpine.tunnel", "alpine.waterfall", "alpine.lake", "alpine.church", "alpine.cableway", "alpine.peaks"] { XCTAssertTrue(stage.landmarks.contains(name), name) }
        for name in ["mountain.snow", "alpine.hills", "alpine.leaf", "alpine.rock", "alpine.gallery.inside", "alpine.window"] { XCTAssertNotNil(stage.root.findEntity(named: name), name) }
        var draws = 0
        func visit(_ node: Entity) {
            guard node.isEnabled else { return }
            if node.name.hasPrefix("alpine") { draws += 1 }
            node.children.forEach(visit)
        }
        for along in stride(from: 0.0, to: stage.track.length, by: 230) {
            draws = 0
            stage.cull(from: stage.lane.frame(at: along).position)
            visit(stage.root)
            XCTAssertLessThan(draws, 220, "at \(along)")
        }
    }
}
