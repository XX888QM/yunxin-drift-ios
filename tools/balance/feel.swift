import Foundation
import simd

let step = 1.0 / 60

func warmed(_ speed: Double, mode: RaceMode = .free, vehicle: Int = 0) -> RaceSimulation {
    let race = RaceSimulation(trackID: 2, mode: mode, vehicleID: vehicle, upgrades: UpgradeState())
    for _ in 0..<181 { race.step(step, input: RaceInput()) }
    var guardrail = 0
    while race.player.speed < speed, guardrail < 1_200 {
        race.step(step, input: RaceInput(steering: mode == .free ? centreLine(race) : 0, throttle: 1))
        guardrail += 1
    }
    return race
}

func degrees(_ value: Double) -> String { String(format: "%5.1f", value * 180 / .pi) }
func number(_ value: Double) -> String { String(format: "%5.2f", value) }

print("GRIP  heading change per 0.1 s after a full button press, starter car")
for speed in [12.0, 20, 30, 38] {
    let race = warmed(speed, mode: .drift)
    let press = touchScale(race.player.speed)
    let before = race.player.heading
    var line = "\(Int(speed * 3.6)) km/h "
    var latency = 0.0
    var peak = 0.0
    var trace = [Double]()
    for frame in 1...48 {
        race.step(step, input: RaceInput(steering: press, throttle: 0.6))
        trace.append(race.player.yawRate)
        peak = max(peak, race.player.yawRate)
        if frame % 6 == 0 { line += degrees(raceAngle(race.player.heading - before)) }
    }
    latency = Double((trace.firstIndex { $0 > peak * 0.8 } ?? 0) + 1) * step
    print(line + "  80% yaw at \(number(latency)) s, load \(number(race.player.cornerLoad))")
}

print("GRIP  steady yaw rate by steering input at 108 km/h")
print([0.1, 0.2, 0.35, 0.5, 0.7, 1.0].map { input -> String in
    let race = warmed(30, mode: .drift)
    for _ in 0..<40 { race.step(step, input: RaceInput(steering: input, throttle: 0.6)) }
    return "\(input): \(number(race.player.yawRate))"
}.joined(separator: "   "))

print("DRIFT entry, hold, link and exit on the pad")
for speed in [16.0, 22, 30, 38] {
    let race = warmed(speed)
    let press = touchScale(race.player.speed)
    var line = "\(Int(speed * 3.6)) km/h entry°"
    var trace = [Double]()
    for _ in 0..<72 {
        race.step(step, input: RaceInput(steering: -press, throttle: 1, drift: true))
        trace.append(abs(race.player.slip))
    }
    for frame in [3, 6, 9, 12, 18, 30, 72] { line += degrees(trace[frame - 1]) }
    line += "  \(Int(race.player.speed * 3.6)) km/h"
    var cross = 0
    var settled = 0
    let held = race.player.slip
    for frame in 1...90 {
        race.step(step, input: RaceInput(steering: press, throttle: 1, drift: true))
        if cross == 0, race.player.slip * held < 0 { cross = frame }
        if settled == 0, race.player.slip * held < 0, abs(race.player.slip) > abs(held) * 0.8 { settled = frame }
    }
    line += "  link through zero \(number(Double(cross) * step)) s, other side \(number(Double(settled) * step)) s"
    let side = race.player.slip
    var straight = 0
    var overshoot = 0.0
    for frame in 1...60 {
        race.step(step, input: RaceInput(throttle: 1))
        if straight == 0, abs(race.player.slip) < 0.05 { straight = frame }
        if race.player.slip * side < 0 { overshoot = max(overshoot, abs(race.player.slip)) }
    }
    line += "  exit \(number(Double(straight) * step)) s overshoot\(degrees(overshoot))°"
    print(line)
}

print("DRIFT tap: 0.1 s of handbrake, steering and throttle held on")
for speed in [18.0, 26, 34] {
    let race = warmed(speed)
    let press = touchScale(race.player.speed)
    var line = "\(Int(speed * 3.6)) km/h "
    for frame in 1...60 {
        race.step(step, input: RaceInput(steering: -press, throttle: 1, drift: frame <= 6))
        if [6, 9, 12, 18, 30, 45, 60].contains(frame) { line += degrees(abs(race.player.slip)) }
    }
    print(line)
}

print("FLICK: 0.35 s one way, then the other, no handbrake")
for speed in [20.0, 28, 36] {
    let race = warmed(speed, mode: .drift)
    let press = touchScale(race.player.speed)
    var line = "\(Int(speed * 3.6)) km/h "
    for _ in 0..<21 { race.step(step, input: RaceInput(steering: press, throttle: 1)) }
    for frame in 1...60 {
        race.step(step, input: RaceInput(steering: -press, throttle: 1))
        if [6, 9, 12, 18, 30, 45, 60].contains(frame) { line += degrees(abs(race.player.slip)) }
    }
    print(line)
}

struct Bend { let track: Int; let start: Double; let end: Double; let radius: Double; let sign: Double }

func bends() -> [Bend] {
    RaceTrack.catalog.indices.flatMap { id -> [Bend] in
        let track = RaceTrack.catalog[id]
        var found = [Bend]()
        var distance = 0.0
        while distance < track.length {
            if let corner = track.corner(at: distance) {
                let start = distance
                var tightest = 0.0
                while distance < track.length, track.corner(at: distance) == corner {
                    let curvature = track.curvature(at: distance)
                    if abs(curvature) > abs(tightest) { tightest = curvature }
                    distance += 2
                }
                found.append(Bend(track: id, start: start, end: distance, radius: 1 / abs(tightest), sign: tightest > 0 ? 1 : -1))
            }
            distance += 2
        }
        return found
    }
}

func through(_ bend: Bend, entry: Double, drift: Bool, lead: Double, angle: Double) -> Double? {
    let race = RaceSimulation(trackID: bend.track, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
    for _ in 0..<181 { race.step(step, input: RaceInput()) }
    let from = bend.start - 70
    race.place(along: from, lateral: -bend.sign * 4.5, speed: 36)
    let finish = bend.end + 60
    var time = 0.0
    let origin = race.player.progress
    while race.player.progress - origin < finish - from {
        let car = race.player
        let along = from + race.player.progress - origin
        let turning = along > bend.start - lead && along < bend.end - 6
        let braking = along < bend.start - lead * 0.5 && car.speed > entry
        var input = RaceInput(throttle: braking ? 0 : 1, brake: braking ? 1 : 0)
        let inside = turning ? bend.sign * 3.4 : along < bend.start ? -bend.sign * 4.5 : 0
        let aim = race.track.sample(at: car.lastAlong + 8 + car.speed * 0.42)
        let delta = aim.position + aim.right * inside - car.position
        let toward = atan2(delta.x, delta.y)
        let error = raceAngle(toward - atan2(car.velocity.x, car.velocity.y)) * bend.sign
        if turning {
            input.steering = bend.sign * min(1, max(-1, angle + error * 2.4))
            input.drift = drift && !braking && error > -0.1
            if !drift, car.speed > entry * 1.03 { input.throttle = 0 }
        } else {
            input.steering = min(1, max(-1, raceAngle(toward - car.heading) * 2.6))
        }
        race.step(step, input: input)
        time += step
        if race.collisionCount > 0 || time > 40 { return nil }
    }
    return time
}

print("BENDS  best time through each corner, 70 m before to 60 m after, starter car")
let list = bends()
let tries = inParallel(list.count) { index -> (Double, Double) in
    let bend = list[index]
    var grip = Double.infinity
    var slide = Double.infinity
    for entry in stride(from: 14.0, through: 40, by: 1.0) {
        for lead in [0.0, 6, 12, 18, 26] {
            for angle in [0.0, 0.25, 0.5, 0.75] {
                if let time = through(bend, entry: entry, drift: false, lead: lead, angle: angle) { grip = min(grip, time) }
                if let time = through(bend, entry: entry, drift: true, lead: lead, angle: angle) { slide = min(slide, time) }
            }
        }
    }
    return (grip, slide)
}
for (bend, times) in zip(list, tries).sorted(by: { $0.0.radius < $1.0.radius }) {
    print("track \(bend.track) at \(Int(bend.start)) m, radius \(Int(bend.radius)) m, \(Int(bend.end - bend.start)) m long: grip \(number(times.0)) s, drift \(number(times.1)) s, drift gains \(number(times.0 - times.1)) s")
}
