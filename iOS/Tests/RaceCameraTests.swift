import XCTest
import RealityKit
import simd
@testable import YunxinDrift

@MainActor final class RaceCameraTests: XCTestCase {
    private let dt = 1.0 / 60

    private func rig(_ race: RaceSimulation) -> RaceChaseCamera {
        let chase = RaceChaseCamera(camera: PerspectiveCamera())
        chase.update(race, terrain: nil, dt: 0)
        return chase
    }

    func testOpeningSweepEndsExactlyAtTheChaseView() {
        for mode in [RaceMode.circuit, .drift] {
            for track in RaceTrack.catalog.indices {
                let race = RaceSimulation(trackID: track, mode: mode, vehicleID: 0, upgrades: UpgradeState())
                let expected = rig(race)
                let chase = RaceChaseCamera(camera: PerspectiveCamera())
                chase.shot = .intro(progress: 0)
                chase.update(race, terrain: nil, dt: dt)
                let first = chase.pose
                var last = first
                for frame in 1...240 {
                    chase.shot = .intro(progress: Double(frame) / 240)
                    chase.update(race, terrain: nil, dt: dt)
                    XCTAssertLessThan(simd_distance(last.eye, chase.pose.eye), 0.6, "track \(track), \(mode), frame \(frame)")
                    let near = race.track.nearest(to: SIMD2(Double(chase.pose.eye.x), Double(chase.pose.eye.z)))
                    XCTAssertLessThan(abs(near.lateral), 8.6)
                    last = chase.pose
                }
                XCTAssertGreaterThan(simd_distance(first.eye, chase.pose.eye), 5)
                XCTAssertLessThan(simd_distance(chase.pose.eye, expected.pose.eye), 0.001)
                XCTAssertLessThan(simd_distance(chase.pose.target, expected.pose.target), 0.001)
                XCTAssertEqual(chase.pose.fieldOfView, expected.pose.fieldOfView, accuracy: 0.01)
            }
        }
    }

    func testFinishOrbitEasesAwayFromTheChaseView() {
        let race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
        let chase = rig(race)
        let start = chase.pose
        var last = start
        for frame in 0..<480 {
            chase.shot = .outro(time: Double(frame) * dt)
            chase.update(race, terrain: nil, dt: dt)
            XCTAssertLessThan(simd_distance(last.eye, chase.pose.eye), 0.12)
            last = chase.pose
        }
        let car = SIMD3<Float>(Float(race.player.position.x), chase.pose.eye.y, Float(race.player.position.y))
        XCTAssertGreaterThan(simd_distance(start.eye, last.eye), 3)
        XCTAssertGreaterThan(simd_distance(last.eye, car), 3.5)
        XCTAssertLessThan(simd_distance(last.eye, car), 7)
        chase.reduceMotion = true
        for _ in 0..<90 { chase.shot = .outro(time: 9); chase.update(race, terrain: nil, dt: dt) }
        let still = chase.pose.eye
        for _ in 0..<60 { chase.shot = .outro(time: 14); chase.update(race, terrain: nil, dt: dt) }
        XCTAssertLessThan(simd_distance(still, chase.pose.eye), 0.001)
    }

    func testCameraStaysInsideTheRailsAndAboveTheRoadForAWholeLap() {
        for id in RaceTrack.catalog.indices {
            let race = RaceSimulation(trackID: id, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
            let terrain = RaceTerrain(track: race.track)
            let chase = RaceChaseCamera(camera: PerspectiveCamera())
            var pilot = RaceAutopilot(race, pace: 0.88)
            var last: RaceChaseCamera.Pose?
            for frame in 0..<4_200 where race.phase == .countdown || race.phase == .racing {
                race.step(dt, input: pilot.input(race))
                chase.update(race, terrain: terrain, dt: dt)
                let eye = SIMD2(Double(chase.pose.eye.x), Double(chase.pose.eye.z))
                let near = race.track.nearest(to: eye, nearAlong: race.player.lastAlong)
                XCTAssertLessThan(abs(near.lateral), 8.5, "track \(id), frame \(frame)")
                XCTAssertGreaterThan(Double(chase.pose.eye.y), race.track.height(at: near.along) + 0.4)
                if let last {
                    let travel = SIMD3<Float>(Float(race.player.velocity.x), 0, Float(race.player.velocity.y)) * Float(dt)
                    XCTAssertLessThan(simd_distance(last.eye + travel, chase.pose.eye), 0.55, "track \(id), frame \(frame): the view jumped")
                }
                last = chase.pose
                if chase.pose.fieldOfView > 80 { XCTFail("track \(id): field of view ran away"); break }
            }
        }
    }

    func testCarTurnsInFrameWhileItDrifts() {
        let race = RaceSimulation(trackID: 0, mode: .free, vehicleID: 0, upgrades: UpgradeState())
        let chase = rig(race)
        for _ in 0..<400 { race.step(dt, input: RaceInput(throttle: 1)); chase.update(race, terrain: nil, dt: dt) }
        func offset() -> Double {
            let view = chase.pose.target - chase.pose.eye
            return abs(raceAngle(race.player.heading - atan2(Double(view.x), Double(view.z))))
        }
        XCTAssertLessThan(offset(), 0.05)
        for _ in 0..<70 { race.step(dt, input: RaceInput(steering: 0.8, throttle: 1, drift: true)); chase.update(race, terrain: nil, dt: dt) }
        XCTAssertGreaterThan(offset(), 0.45, "a drift has to show the flank of the car")
    }
}
