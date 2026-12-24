import Foundation
import simd
@testable import YunxinDrift

struct RaceAutopilot {
    private var driver: RaceDriver

    init(_ race: RaceSimulation, pace: Double = 0.85) {
        let car = race.player
        let rival = RaceRival(vehicleID: car.vehicleID, topSpeed: car.maximumSpeed,
                              acceleration: car.skin.raceAccelerationMultiplier * car.tuning.power,
                              grip: car.lateralGrip, pace: pace)
        driver = RaceDriver(rival: rival, gridIndex: 0, track: race.track, startLateral: car.lateral)
    }

    mutating func input(_ race: RaceSimulation, dt: Double = 1.0 / 60) -> RaceInput {
        driver.input(for: race.player, player: nil, others: race.opponents, selfIndex: nil,
                     track: race.track, elapsed: race.elapsed, dt: dt)
    }

    static func drive(_ race: RaceSimulation, pace: Double = 0.85, seconds: Double = 400) {
        var pilot = RaceAutopilot(race, pace: pace)
        for _ in 0..<Int(seconds * 60) {
            if race.phase == .finished || race.phase == .wrecked { return }
            race.step(1.0 / 60, input: pilot.input(race))
        }
    }
}

func flatOutInput(_ race: RaceSimulation) -> RaceInput {
    let car = race.player
    let look = race.track.sample(at: car.lastAlong + 10 + car.speed * 0.55)
    let delta = look.position - car.position
    return RaceInput(steering: min(1, max(-1, raceAngle(atan2(delta.x, delta.y) - car.heading) * 2.6)), throttle: 1)
}
