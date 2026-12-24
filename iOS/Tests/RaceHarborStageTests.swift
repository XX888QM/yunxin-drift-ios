import RealityKit
import XCTest
import simd
@testable import YunxinDrift

@MainActor final class RaceHarborStageTests: XCTestCase {
    func testDockSceneryStaysClearOfTheRoadAndInsideItsBudget() throws {
        let stage = try RaceStage(track: RaceTrack.with(id: 4))
        var worst = [String: Double](), triangles = 0, pieces = 0
        func visit(_ node: Entity) {
            if node.name.hasPrefix("dock."), node.name != "dock.sky", let model = node.components[ModelComponent.self] {
                pieces += 1
                if let mesh = model.mesh.lowLevelMesh {
                    triangles += mesh.parts.reduce(0) { $0 + $1.indexCount } / 3
                    let stride = mesh.descriptor.vertexLayouts[0].bufferStride
                    mesh.withUnsafeBytes(bufferIndex: 0) { bytes in
                        for start in Swift.stride(from: 0, to: bytes.count, by: stride) {
                            let x = bytes.loadUnaligned(fromByteOffset: start, as: Float.self), y = bytes.loadUnaligned(fromByteOffset: start + 4, as: Float.self)
                            let z = bytes.loadUnaligned(fromByteOffset: start + 8, as: Float.self)
                            let hit = stage.lane.locate(SIMD2(Double(x), Double(z))), rise = Double(y) - hit.height
                            if hit.distance < 9.6, rise > 0.12, rise < 4.1 { worst[node.name] = min(worst[node.name] ?? 100, hit.distance) }
                        }
                    }
                }
            }
            node.children.forEach(visit)
        }
        visit(stage.root)
        XCTAssertTrue(worst.isEmpty, "\(worst)")
        XCTAssertGreaterThan(triangles, 40_000)
        XCTAssertLessThan(triangles, 500_000)
        XCTAssertLessThan(pieces, 130)
        for name in ["dock.steel", "dock.boxes", "dock.walls", "dock.city", "dock.sky", "water"] { XCTAssertNotNil(stage.root.findEntity(named: name), name) }
    }
}
