import Foundation
import simd


func run(track: Int, skill: Double, drift: Bool, aimsForBlue: Bool) -> String {
    var bot: HumanBot?
    var tightest = Double.greatestFiniteMagnitude
    let outcome = play(track: track, mode: .checkpoint) { race, _, dt in
        if bot == nil { bot = HumanBot(race: race, skill: skill, nitro: false, drift: drift) }
        if race.phase == .racing {
            tightest = min(tightest, race.checkpointTimeRemaining - Double(RaceSimulation.precisionBonus * race.precisionGates))
        }
        var input = bot!.input(race, dt: dt)
        if aimsForBlue, race.checkpointsPassed < race.checkpointGates.count {
            let gate = race.checkpointGates[race.checkpointsPassed]
            let toGate = gate.distance - race.player.progress
            if toGate > 0, toGate < 70 {
                let look = race.track.sample(at: race.player.lastAlong + 9 + race.player.speed * 0.5)
                let delta = look.position + look.right * gate.bonusLateral - race.player.position
                input.steering = buttons(raceAngle(atan2(delta.x, delta.y) - race.player.heading) * 2.6, speed: race.player.speed, deadZone: 0.22)
            }
        }
        return input
    }
    return describe(outcome, tightest: tightest)
}

func describe(_ outcome: Outcome, tightest: Double? = nil) -> String {
    let race = outcome.race
    let state = race.result?.completed == true ? "DONE" : "FAIL"
    return "\(state) \(f(race.elapsed))s gates \(race.checkpointsPassed) blue \(race.precisionGates) \(race.result.map(RaceObjectives.stars) ?? 0)★"
        + (tightest.map { " tightest \(f($0))s" } ?? "") + " hit\(race.collisionCount)"
}

let rows: [(String, (Int) -> String)] = [
    ("does nothing             ", { track in describe(play(track: track, mode: .checkpoint) { _, _, _ in RaceInput() }) }),
    ("never lifts              ", { track in describe(play(track: track, mode: .checkpoint) { race, _, _ in flatOut(race) }) }),
    ("0.70 brakes only         ", { track in run(track: track, skill: 0.70, drift: false, aimsForBlue: false) }),
    ("0.75 brakes only         ", { track in run(track: track, skill: 0.75, drift: false, aimsForBlue: false) }),
    ("0.80 drifts              ", { track in run(track: track, skill: 0.80, drift: true, aimsForBlue: false) }),
    ("0.80 drifts, aims blue   ", { track in run(track: track, skill: 0.80, drift: true, aimsForBlue: true) }),
    ("0.95 drifts              ", { track in run(track: track, skill: 0.95, drift: true, aimsForBlue: false) }),
]
print("start clock: " + RaceTrack.catalog.indices.map { f(RaceSimulation.checkpointStartTime(trackID: $0)) }.joined(separator: " | ")
      + "   gate bonus: " + RaceTrack.catalog.indices.map { "\(RaceSimulation.gateBonus(trackID: $0))" }.joined(separator: " | ")
      + "   blue lane: +\(RaceSimulation.precisionBonus)")
for (name, run) in rows {
    print(name + " | " + RaceTrack.catalog.indices.map(run).joined(separator: " | "))
}
