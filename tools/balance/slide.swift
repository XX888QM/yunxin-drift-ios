import Foundation
setvbuf(stdout, nil, _IONBF, 0)
import simd

struct SlideRun {
    let race: RaceSimulation
    var peakSlip = 0.0
    var peakOffset = 0.0
    var slidingTime = 0.0
    var entrySpeed = 0.0
    var exitSpeed = 0.0
}

func drive(fps: Int, practice: Bool) -> SlideRun {
    let race = RaceSimulation(trackID: 2, mode: practice ? .free : .drift, vehicleID: 0, upgrades: UpgradeState())
    var run = SlideRun(race: race)
    let dt = 1.0 / Double(fps)
    for _ in 0..<(3 * fps) { race.step(dt, input: RaceInput()) }
    let enter = practice ? 2.60 : 7.00
    let catchSlide = practice ? 4.25 : 9.10
    let release = practice ? 4.45 : 9.25
    let duration = practice ? 5.0 : 10.5
    for frame in 0..<Int(duration * Double(fps)) {
        let time = Double(frame) / Double(fps)
        let sliding = time >= enter && time < release
        let braking = !practice && time >= 6.60 && time < enter
        let steer = sliding ? touchScale(race.player.speed) * (time < catchSlide ? -1 : 1) : 0
        let input = RaceInput(steering: steer, throttle: braking ? 0 : 1, brake: braking ? 1 : 0, drift: sliding)
        if time >= enter, run.entrySpeed == 0 { run.entrySpeed = race.player.speed }
        if time >= catchSlide, run.exitSpeed == 0 { run.exitSpeed = race.player.speed }
        race.step(dt, input: input)
        let car = race.player
        let travel = atan2(car.velocity.x, car.velocity.y)
        if car.speed > 8 { run.peakSlip = max(run.peakSlip, abs(raceAngle(car.heading - travel))) }
        run.peakOffset = max(run.peakOffset, abs(car.lateral))
        if race.driftActive { run.slidingTime += dt }
    }
    return run
}

let freeDriveScores: [Int: Double] = [30: 1406.2761985203886, 60: 1383.9618955999865, 120: 1383.9526914851845]
for practice in [true, false] {
    print(practice ? "Practice pad" : "Midnight district · first corner")
    var scores: [Double] = []
    for fps in [30, 60, 120] {
        let run = drive(fps: fps, practice: practice)
        let race = run.race
        print("\(fps) fps · \(f(run.entrySpeed * 3.6)) → \(f(run.exitSpeed * 3.6)) km/h"
              + " · peak \(f(run.peakSlip * 180 / .pi))° · \(f(run.slidingTime)) s sliding"
              + " · offset \(f(run.peakOffset)) m · \(Int(race.driftScore)) pts · hits \(race.collisionCount)")
        precondition(race.collisionCount == 0 && run.peakSlip > 0.58 && abs(race.player.slip) < 0.04)
        precondition(run.exitSpeed < run.entrySpeed - 1)
        if !practice { precondition(run.peakOffset < 4 && run.slidingTime > 2 && race.driftScore > 2_000) }
        if practice {
            precondition(abs(race.driftScore - freeDriveScores[fps]!) < 1e-6, "Free drive scored \(race.driftScore), not \(freeDriveScores[fps]!)")
        }
        scores.append(race.driftScore)
    }
    precondition(scores.allSatisfy { abs($0 - scores[1]) <= scores[1] * 0.05 }, "Score drifts with frame rate: \(scores)")
}

print("90-second trials with held slides")
for trackID in RaceTrack.catalog.indices {
    let run = playArtist(track: trackID)
    let stars = run.race.result.map(RaceObjectives.stars) ?? 0
    print("\(run.race.track.name) · \(Int(run.race.driftScore)) pts · \(stars)★ · hits \(run.race.collisionCount)")
    precondition(stars == 3, "The starter car could not reach the top star line on this run")
}
