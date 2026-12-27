import Foundation
import simd

func touchScale(_ speed: Double) -> Double { 0.64 + 0.36 / (1 + min(60, max(0, speed)) * 0.125) }
func f(_ value: Double) -> String { String(format: "%.1f", value) }

func centreLine(_ race: RaceSimulation) -> Double {
    let car = race.player
    let look = race.track.sample(at: car.lastAlong + 10 + car.speed * 0.55)
    let delta = look.position - car.position
    return min(1, max(-1, raceAngle(atan2(delta.x, delta.y) - car.heading) * 2.6))
}

func buttons(_ demand: Double, speed: Double, deadZone: Double = 0.2) -> Double {
    abs(demand) > deadZone ? (demand > 0 ? 1 : -1) * touchScale(speed) : 0
}

final class HumanBot {
    private var driver: RaceDriver
    let digital: Bool
    let nitro: Bool
    let drift: Bool

    init(race: RaceSimulation, skill: Double, digital: Bool = true, nitro: Bool = true, drift: Bool = true) {
        let car = race.player
        let rival = RaceRival(vehicleID: car.vehicleID, topSpeed: car.maximumSpeed,
                              acceleration: car.skin.raceAccelerationMultiplier * car.tuning.power,
                              grip: car.lateralGrip, pace: skill)
        driver = RaceDriver(rival: rival, gridIndex: 0, track: race.track, startLateral: car.lateral)
        self.digital = digital
        self.nitro = nitro
        self.drift = drift
    }

    func input(_ race: RaceSimulation, dt: Double) -> RaceInput {
        var input = driver.input(for: race.player, player: nil, others: race.opponents, selfIndex: nil,
                                 track: race.track, elapsed: race.elapsed, dt: dt)
        if digital {
            input.steering = buttons(input.steering, speed: race.player.speed, deadZone: 0.22)
            input.throttle = input.throttle > 0.2 ? 1 : 0
            input.brake = input.brake > 0.15 ? 1 : 0
        }
        if !nitro { input.nitro = false }
        if !drift, input.drift { input.drift = false; input.throttle = 0; input.brake = 1 }
        return input
    }
}

struct Outcome {
    let race: RaceSimulation
    let peakSpeed: Double
}

func play(track: Int, mode: RaceMode, vehicle: Int = 0, upgrades: UpgradeState = UpgradeState(), limit: Double = 400,
          fps: Int = 60, missionStep: Int = 0, driver: (RaceSimulation, Double, Double) -> RaceInput) -> Outcome {
    let race = RaceSimulation(trackID: track, mode: mode, vehicleID: vehicle, upgrades: upgrades, missionStep: missionStep)
    var time = 0.0
    var peak = 0.0
    let dt = 1.0 / Double(fps)
    while race.phase != .finished && race.phase != .wrecked && time < limit {
        race.step(dt, input: driver(race, time, dt))
        peak = max(peak, race.player.speed)
        time += dt
    }
    return Outcome(race: race, peakSpeed: peak)
}

func playHuman(track: Int, mode: RaceMode, vehicle: Int = 0, upgrades: UpgradeState = UpgradeState(), skill: Double,
               digital: Bool = true, nitro: Bool = true, drift: Bool = true, limit: Double = 400, missionStep: Int = 0) -> Outcome {
    var bot: HumanBot?
    return play(track: track, mode: mode, vehicle: vehicle, upgrades: upgrades, limit: limit, missionStep: missionStep) { race, _, dt in
        if bot == nil { bot = HumanBot(race: race, skill: skill, digital: digital, nitro: nitro, drift: drift) }
        return bot!.input(race, dt: dt)
    }
}

func playSlide(track: Int, fps: Int = 60, vehicle: Int = 0, upgrades: UpgradeState = UpgradeState(), missionStep: Int = 0) -> Outcome {
    var pilot: HumanBot?
    var holdUntil = 0.0
    var held = RaceInput()
    return play(track: track, mode: .drift, vehicle: vehicle, upgrades: upgrades, fps: fps, missionStep: missionStep) { race, time, dt in
        if pilot == nil { pilot = HumanBot(race: race, skill: 0.82, nitro: false, drift: false) }
        let grip = pilot!.input(race, dt: dt)
        if time < holdUntil { return held }
        let car = race.player
        let bend = race.track.curvature(at: car.lastAlong + 3)
        let sign = bend > 0 ? 1.0 : -1.0
        guard abs(bend) > 0.009, car.speed > 12, car.lateral * sign < 4 else { return grip }
        let target = race.track.sample(at: car.lastAlong + 10 + car.speed * 0.45).position - car.position
        let error = raceAngle(atan2(target.x, target.y) - atan2(car.velocity.x, car.velocity.y))
        guard abs(error) < 0.78, error * sign > -0.1 else { return grip }
        holdUntil = time + 0.1
        held = RaceInput(steering: sign * touchScale(car.speed), throttle: 1, drift: true)
        return held
    }
}

func playArtist(track: Int, fps: Int = 60, vehicle: Int = 0, margin: Double = 1.2, widest: Double = 60, base: Double = 0.35, upgrades: UpgradeState = UpgradeState(), missionStep: Int = 0) -> Outcome {
    let line = RaceLine.through(RaceTrack.catalog[track])
    var pilot: HumanBot?
    var side = 0.0
    return play(track: track, mode: .drift, vehicle: vehicle, upgrades: upgrades, fps: fps, missionStep: missionStep) { race, _, dt in
        if pilot == nil { pilot = HumanBot(race: race, skill: 0.85, digital: false, nitro: false, drift: false) }
        var input = pilot!.input(race, dt: dt)
        let car = race.player
        let limit = stride(from: 4.0, through: 46, by: 6).map { ahead -> Double in
            let corner = (car.lateralGrip * 1.05 * margin / max(0.001, abs(line.bend(at: car.lastAlong + ahead)))).squareRoot()
            return (corner * corner + 2 * 14 * max(0, ahead - 10)).squareRoot()
        }.min()!
        let ahead = race.track.curvature(at: car.lastAlong + 5 + car.speed * 0.3)
        if side == 0, abs(ahead) > 1.0 / widest, car.speed > 13, car.speed < limit + 2, abs(car.lateral) < 5.6 { side = ahead > 0 ? 1 : -1 }
        if side != 0, ahead * side < 1.0 / 95 || car.speed < 11 { side = 0 }
        guard side != 0 else {
            if input.brake == 0 { input.throttle = car.speed > limit ? 0 : 1; input.brake = car.speed > limit + 1.5 ? 1 : 0 }
            return input
        }
        let reach = 6 + car.speed * 0.4
        let aim = race.track.sample(at: car.lastAlong + reach)
        let delta = aim.position + aim.right * line.offset(at: car.lastAlong + reach) - car.position
        let error = raceAngle(atan2(delta.x, delta.y) - atan2(car.velocity.x, car.velocity.y)) * side
        return RaceInput(steering: side * max(-0.6, min(1, base + error * 3.2)), throttle: 1, drift: true)
    }
}

func playSaw(track: Int, period: Double, startSign: Double = 1, correctionHold: Double = 0, steerBack: Double = 0.6,
             fps: Int = 60) -> Outcome {
    var decidedAt = -Double.infinity
    var correction = 0.0
    return play(track: track, mode: .drift, fps: fps) { race, time, _ in
        if time - decidedAt >= correctionHold {
            let demand = centreLine(race)
            correction = abs(demand) > steerBack ? (demand > 0 ? 1 : -1) : 0
            decidedAt = time
        }
        let weave = Int(time / period) % 2 == 0 ? startSign : -startSign
        return RaceInput(steering: (correction != 0 ? correction : weave) * touchScale(race.player.speed), throttle: 1, drift: true)
    }
}

func playHold(track: Int, vehicle: Int = 0, gate: Double, lag: Double, fps: Int = 60) -> Outcome {
    var queue = [RaceInput]()
    return play(track: track, mode: .drift, vehicle: vehicle, fps: fps) { race, _, _ in
        let car = race.player
        let bend = race.track.curvature(at: car.lastAlong + 5 + car.speed * 0.25)
        queue.append(abs(bend) > gate
            ? RaceInput(steering: (bend > 0 ? 1 : -1) * touchScale(car.speed), throttle: 1, drift: true)
            : RaceInput(steering: buttons(centreLine(race), speed: car.speed), throttle: 1))
        let held = queue.count > Int(lag * Double(fps)) ? queue.removeFirst() : RaceInput()
        let direction = held.steering == 0 ? 0.0 : held.steering > 0 ? 1.0 : -1.0
        return RaceInput(steering: direction * touchScale(car.speed), throttle: 1, drift: held.drift,
                         automaticThrottle: true, steeringButton: direction != 0)
    }
}

func inParallel<T>(_ count: Int, _ body: (Int) -> T) -> [T] {
    var results = [T?](repeating: nil, count: count)
    let lock = NSLock()
    DispatchQueue.concurrentPerform(iterations: count) { index in
        let value = body(index)
        lock.lock()
        results[index] = value
        lock.unlock()
    }
    return results.map { $0! }
}

func flatOut(_ race: RaceSimulation) -> RaceInput {
    RaceInput(steering: buttons(centreLine(race), speed: race.player.speed), throttle: 1)
}

func brief(_ outcome: Outcome) -> String {
    let race = outcome.race
    let lead = race.opponents.map { $0.progress - race.player.progress }.max() ?? 0
    let state = race.phase == .wrecked ? "WRECK" : "P\(race.result?.position ?? race.ranking)"
    let gap: String
    if let time = race.result?.time, race.result?.position == 1, lead < 0 {
        let distance = race.track.line(afterLaps: RaceSimulation.lapCount) - RaceTrack.gridSlot(race.opponents.count).along
        let speed = max(1, distance / time)
        gap = String(format: " gap%.1fs", -lead / speed)
    } else { gap = "" }
    return "\(state) \(f(race.elapsed))s lead\(lead >= 0 ? "+" : "")\(Int(lead))m\(gap) hit\(race.collisionCount) dmg\(Int((1 - race.player.integrity) * 100))%"
}
