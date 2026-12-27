import Foundation
import simd

func score(_ outcome: Outcome) -> String {
    let race = outcome.race
    return "\(Int(race.driftScore)) pts \(race.result.map(RaceObjectives.stars) ?? 0)★ hit\(race.collisionCount)\(race.phase == .wrecked ? " WRECK" : "")"
}

func sharpestBendAhead(_ race: RaceSimulation) -> Double {
    (0..<8).map { abs(race.track.curvature(at: race.player.lastAlong + Double($0) * 5 - 5)) }.max()!
}

func saw(period: Double, fps: Int = 60, touch: Bool = false) -> (Int) -> Outcome {
    { track in play(track: track, mode: .drift, fps: fps) { race, time, _ in
        let demand = centreLine(race)
        let press = touchScale(race.player.speed)
        let weave = Int(time / period) % 2 == 0 ? press : -press
        return RaceInput(steering: abs(demand) > 0.6 ? (demand > 0 ? press : -press) : weave, throttle: 1, drift: true,
                         automaticThrottle: touch, steeringButton: touch)
    } }
}

func everyBendInput(_ race: RaceSimulation) -> RaceInput {
    let car = race.player
    return RaceInput(steering: buttons(centreLine(race), speed: car.speed), throttle: 1,
                     drift: sharpestBendAhead(race) > 1.0 / 220 && car.speed > 15)
}

func everyBend(_ track: Int, fps: Int = 60, touch: Bool = false, interval: Int = 1) -> Outcome {
    var frame = 0
    var held = RaceInput()
    return play(track: track, mode: .drift, fps: fps) { race, _, _ in
        if frame % interval == 0 { held = everyBendInput(race) }
        frame += 1
        guard touch else { return held }
        let steer = buttons(held.steering, speed: race.player.speed)
        return RaceInput(steering: steer, throttle: 1, drift: held.drift, automaticThrottle: true, steeringButton: steer != 0)
    }
}

func everyBendSlowly(_ track: Int) -> Outcome {
    var held = RaceInput()
    var next = 0.0
    return play(track: track, mode: .drift) { race, time, _ in
        if time >= next { held = everyBendInput(race); next = time + 0.2 }
        return held
    }
}

func timedTouchDrifts(track: Int, fps: Int) -> Outcome {
    var pilot: DriftLessonDriver?
    return play(track: track, mode: .drift, fps: fps) { race, _, dt in
        if pilot == nil { pilot = DriftLessonDriver(race: race) }
        return pilot!.input(race, dt: dt)
    }
}

func stars(_ outcome: Outcome) -> Int { outcome.race.result.map(RaceObjectives.stars) ?? 0 }

let rows: [(String, (Int) -> Outcome)] = [
    ("racer 0.80, drifts only when a corner needs it", { track in playHuman(track: track, mode: .drift, skill: 0.80, nitro: false) }),
    ("racer 0.88, drifts only when a corner needs it", { track in playHuman(track: track, mode: .drift, skill: 0.88, nitro: false) }),
    ("drifts every bend, follows the road           ", { everyBend($0) }),
    ("drifts every bend, reacts every 0.2 s         ", everyBendSlowly),
    ("holds DRIFT all lap, follows the road         ", { track in play(track: track, mode: .drift) { race, _, _ in
        RaceInput(steering: buttons(centreLine(race), speed: race.player.speed), throttle: 1, drift: true)
    } }),
    ("starter maxed, holds DRIFT all lap            ", { track in play(track: track, mode: .drift, upgrades: UpgradeState(steer: 3, magnet: 3, revive: 3)) { race, _, _ in
        RaceInput(steering: buttons(centreLine(race), speed: race.player.speed), throttle: 1, drift: true)
    } }),
    ("car 6, holds DRIFT all lap                    ", { track in play(track: track, mode: .drift, vehicle: 6) { race, _, _ in
        RaceInput(steering: buttons(centreLine(race), speed: race.player.speed), throttle: 1, drift: true)
    } }),
    ("holds DRIFT and the arrow through every bend  ", { playHold(track: $0, gate: 0.012, lag: 0.1) }),
    ("SAWS the wheel every 0.35 s                   ", saw(period: 0.35)),
    ("SAWS the wheel every 0.6 s                    ", saw(period: 0.6)),
    ("SAWS the wheel every 1.1 s                    ", saw(period: 1.1)),
    ("does nothing                                  ", { track in play(track: track, mode: .drift) { _, _, _ in RaceInput() } }),
]
print("star lines: " + RaceTrack.catalog.indices.map { "\(RaceObjectives.driftThresholds(trackID: $0))" }.joined(separator: " | "))
for (name, run) in rows {
    print(name + " | " + RaceTrack.catalog.indices.map { score(run($0)) }.joined(separator: " | "))
}

struct Saw { let period, startSign, correctionHold, steerBack: Double }
let periods = Array(stride(from: 0.15, through: 1.75, by: 0.1)) + [2.0, 2.2, 2.4, 2.6, 2.8, 3.0]
let reported = [Saw(period: 1.45, startSign: -1, correctionHold: 0, steerBack: 0.6),
                Saw(period: 0.15, startSign: 1, correctionHold: 0.1, steerBack: 0.6)]
let family = reported + periods.flatMap { period in [1.0, -1.0].flatMap { startSign in [0, 0.05, 0.1].flatMap { hold in
    [0.3, 0.45, 0.6, 0.9, 1.0].map { Saw(period: period, startSign: startSign, correctionHold: hold, steerBack: $0) } } } }
func describe(_ saw: Saw) -> String {
    "every \(String(format: "%.2f", saw.period)) s, first swing \(saw.startSign > 0 ? "+" : "-"), re-decides every \(saw.correctionHold) s, steer-back \(saw.steerBack)"
}

let slideMargin = 1.2
var failures: [String] = []
let tracks = Array(RaceTrack.catalog.indices)
for fps in [60, 30, 120] {
    let sawing = inParallel(tracks.count * family.count) { index in
        let saw = family[index % family.count]
        return playSaw(track: index / family.count, period: saw.period, startSign: saw.startSign,
                       correctionHold: saw.correctionHold, steerBack: saw.steerBack, fps: fps)
    }
    let slideRuns = inParallel(tracks.count) { playArtist(track: $0, fps: fps) }
    let tapRuns = inParallel(tracks.count) { playSlide(track: $0, fps: fps) }
    let bendRuns = inParallel(tracks.count) { everyBend($0, fps: fps) }
    print("\(fps) fps, \(family.count) sawing runs a circuit: best sawing | held slides (× best sawing) | timed handbrake taps | drifts every bend | default touch bends | timed touch drifts | best touch saw"
          + (fps == 60 ? " | best plain saw | reported leaks" : ""))
    for track in tracks {
        let name = "\(RaceTrack.catalog[track].name) at \(fps) fps"
        let twoStars = Double(RaceObjectives.driftThresholds(trackID: track)[1])
        let runs = sawing[(track * family.count)..<((track + 1) * family.count)]
        for (saw, run) in zip(family, runs) where stars(run) >= 3 {
            failures.append("\(name): sawing \(describe(saw)) reaches three stars: \(score(run))")
        }
        if let blind = zip(family, runs).filter({ $0.0.steerBack == 1 }).max(by: { $0.1.race.driftScore < $1.1.race.driftScore }),
           blind.1.race.driftScore >= twoStars {
            failures.append("\(name): blind sawing \(describe(blind.0)) reaches two-star points: \(score(blind.1))")
        }
        let best = zip(family, runs).max { $0.1.race.driftScore < $1.1.race.driftScore }!
        let slide = slideRuns[track], bends = bendRuns[track], taps = tapRuns[track]
        let touch = everyBend(track, fps: fps, touch: true)
        for delay in [0.1, 0.15, 0.2] {
            let interval = Int((delay * Double(fps)).rounded())
            let slower = everyBend(track, fps: fps, touch: true, interval: interval)
            if stars(slower) < 2 { failures.append("\(name): steering every \(interval) frames: \(score(slower))") }
        }
        let timed = timedTouchDrifts(track: track, fps: fps)
        let touchSaw = (periods + [0.6, 1.1]).map { saw(period: $0, fps: fps, touch: true)(track) }
            .max { $0.race.driftScore < $1.race.driftScore }!
        var line = "\(RaceTrack.catalog[track].name) | \(score(best.1)) (\(describe(best.0))) | \(score(slide))"
            + " (× \(String(format: "%.2f", slide.race.driftScore / max(1, best.1.race.driftScore)))) | \(score(taps)) | \(score(bends))"
            + " | \(score(touch)) | \(score(timed)) | \(score(touchSaw))"
        if stars(touch) < 2 { failures.append("\(name): default touch drifting every bend earns fewer than two stars: \(score(touch))") }
        if stars(timed) < 3 { failures.append("\(name): timed touch drifts miss three stars: \(score(timed))") }
        if touchSaw.race.driftScore >= twoStars {
            failures.append("\(name): touch sawing reaches the two-star score: \(score(touchSaw))")
        }
        if stars(slide) < 3 { failures.append("\(name): held slides miss three stars") }
        if stars(taps) < 2 { failures.append("\(name): the timed handbrake taps earn fewer than two stars") }
        if slide.race.collisionCount > 6 { failures.append("\(name): held slides hit the rail \(slide.race.collisionCount) times") }
        if slide.race.driftScore < bends.race.driftScore * 1.4 { failures.append("\(name): held slides barely beat a driver who bounces off the rail") }
        if stars(bends) < 2 { failures.append("\(name): drifting every bend earns fewer than two stars") }
        if fps == 60 {
            var frame = 0
            let blindBrake = play(track: track, mode: .drift) { race, _, _ in
                let brake = frame % 21 == 0
                let steer = (frame / 21 % 2 == 0 ? 1.0 : -1.0) * touchScale(race.player.speed)
                frame += 1
                return RaceInput(steering: steer, throttle: brake ? 0 : 1, brake: brake ? 1 : 0, drift: true,
                                 automaticThrottle: !brake, steeringButton: true)
            }
            if blindBrake.race.driftScore >= twoStars {
                failures.append("\(name): blind sawing with one-frame braking reaches two-star points: \(score(blindBrake))")
            }
            let plainSaw = [0.35, 0.6, 1.1].map { saw(period: $0)(track).race.driftScore }.max()!
            line += " | \(Int(plainSaw)) pts | " + runs.prefix(reported.count).map(score).joined(separator: ", ")
            if plainSaw >= bends.race.driftScore { failures.append("\(name): a plain saw scores \(Int(plainSaw)), not below drifting every bend") }
            if slide.race.driftScore < best.1.race.driftScore * slideMargin {
                failures.append("\(name): the slide is not \(slideMargin)× the best sawing")
            }
            if stars(everyBendSlowly(track)) < 1 { failures.append("\(name): drifting every bend, reacting every 0.2 s, earns no star") }
            if play(track: track, mode: .drift, driver: { _, _, _ in RaceInput() }).race.driftScore != 0 {
                failures.append("\(name): doing nothing scores")
            }
        }
        print(line)
    }
}
for (track, gate) in [(0, 0.016), (3, 0.013)] {
    for interval in [21, 30] {
        for (automatic, touch) in [(true, true), (false, true), (true, false), (false, false)] {
            var frame = 0
            let flick = play(track: track, mode: .drift) { race, _, _ in
                let car = race.player
                let bend = race.track.curvature(at: car.lastAlong + 5 + car.speed * 0.25)
                let drift = abs(bend) > gate
                var steer = drift ? (bend > 0 ? 1.0 : -1.0) * touchScale(car.speed) : buttons(centreLine(race), speed: car.speed)
                if drift, frame % interval == 0 { steer = -steer }
                frame += 1
                return RaceInput(steering: steer, throttle: 1, drift: drift, automaticThrottle: automatic, steeringButton: touch && steer != 0)
            }
            if stars(flick) >= 3 {
                failures.append("Track \(track): one-frame countersteer every \(interval) frames, auto \(automatic), touch \(touch): \(score(flick))")
            }
        }
    }
}
let holdGates = 8, holdLags = [0.0, 0.1, 0.2, 0.25, 0.3], holdLimit = 0.03
print("just holding DRIFT and the arrow, \(holdGates * holdLags.count) timings in all \(VehicleSkin.catalog.count) cars: three-star share | median | best")
for fps in [60, 30, 120] {
    for track in tracks {
        let name = "\(RaceTrack.catalog[track].name) at \(fps) fps", timings = holdGates * holdLags.count
        let runs = inParallel(timings * VehicleSkin.catalog.count) { index in
            playHold(track: track, vehicle: index / timings, gate: 0.010 + Double(index % holdGates) * 0.001,
                     lag: holdLags[index / holdGates % holdLags.count], fps: fps)
        }
        let scores = runs.map(\.race.driftScore).sorted()
        let share = Double(runs.filter { stars($0) >= 3 }.count) / Double(runs.count)
        print("\(name) | \(String(format: "%.1f", share * 100))% | \(Int(scores[scores.count / 2])) | \(Int(scores.last!))")
        if share > holdLimit { failures.append("\(name): just holding the button earns three stars in \(Int(share * 100))% of runs") }
        if fps == 60, let lucky = runs.prefix(timings).first(where: { stars($0) >= 3 }) { failures.append("\(name): the starter car earns three stars by holding the button: \(score(lucky))") }
    }
}
if !failures.isEmpty {
    print("FAILED\n" + failures.joined(separator: "\n"))
    exit(1)
}
print("all drift checks pass")
