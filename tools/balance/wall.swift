import Foundation


let dt = 1.0 / 60.0
print("ZERO STEER, 60s, starter car, circuit")
print(String(format: "%-16@ %8@ %10@ %6@ %6@ %6@", "track", "avg/top", "scrape", "hits", "dmg", "live"))
for trackID in RaceTrack.catalog.indices {
    let race = RaceSimulation(trackID: trackID, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
    var scrape = 0.0
    var worst = 0.0
    var sum = 0.0
    var samples = 0
    var time = 0.0
    while time < 60 {
        race.step(dt, input: RaceInput(throttle: 1))
        time += dt
        guard race.phase == .racing else { continue }
        sum += race.player.speed
        samples += 1
        if race.touchingWall && race.player.speed * 3.6 < 40 { scrape += dt }
        else { worst = max(worst, scrape); scrape = 0 }
    }
    worst = max(worst, scrape)
    let average = samples > 0 ? sum / Double(samples) : 0
    let share = average / max(race.player.maximumSpeed, 1)
    let ok = worst <= 1.5 && race.phase == .racing
    print(String(format: "%-16@ %7.0f%% %8.2fs %6d %5.0f%% %@ %@",
                 RaceTrack.catalog[trackID].name, share * 100, worst, race.collisionCount,
                 (1 - race.player.integrity) * 100, race.phase == .racing ? "yes" : "\(race.phase)", ok ? "OK" : "FAIL"))
}

print("")
print("FLAT OUT  starter, steers at the centre, never brakes")
for trackID in RaceTrack.catalog.indices {
    let outcome = play(track: trackID, mode: .circuit, limit: 200) { race, _, _ in flatOut(race) }
    print("  \(RaceTrack.catalog[trackID].name): \(brief(outcome))")
}

print("")
print("LAP TIME  zero steer vs a 0.80 driver, starter, two-lap circuit")
print(String(format: "%-16@ %16@ %16@ %16@ %@", "track", "zero", "0.80 nitro", "0.80 brake", "slower than nitro"))
for trackID in RaceTrack.catalog.indices {
    let zero = play(track: trackID, mode: .circuit, limit: 400) { _, _, _ in RaceInput(throttle: 1) }
    let nitro = playHuman(track: trackID, mode: .circuit, skill: 0.80)
    let brake = playHuman(track: trackID, mode: .circuit, skill: 0.80, nitro: false, drift: false)
    func text(_ outcome: Outcome) -> String {
        if outcome.race.phase == .wrecked { return "WRECK" }
        guard let time = outcome.race.result?.time else { return "DNF" }
        return String(format: "%.1fs P%d", time, outcome.race.result?.position ?? 0)
    }
    let slower: String
    if zero.race.phase == .wrecked || zero.race.result == nil { slower = "yes" }
    else if let zeroTime = zero.race.result?.time, let cleanTime = nitro.race.result?.time { slower = zeroTime > cleanTime ? "yes" : "NO" }
    else { slower = "DNF" }
    print(String(format: "%-16@ %16@ %16@ %16@ %@", RaceTrack.catalog[trackID].name, text(zero), text(nitro), text(brake), slower))
}

print("")
print("CORNERS  bouncing off the rail flat out against a driver who slows, 70 m before to 60 m after, tight corners only")
func corners(_ track: RaceTrack) -> [(start: Double, end: Double, sign: Double, radius: Double)] {
    var found = [(start: Double, end: Double, sign: Double, radius: Double)]()
    var distance = 0.0
    while distance < track.length {
        guard let corner = track.corner(at: distance) else { distance += 2; continue }
        let start = distance
        var tightest = 0.0
        while distance < track.length, track.corner(at: distance) == corner {
            if abs(track.curvature(at: distance)) > abs(tightest) { tightest = track.curvature(at: distance) }
            distance += 2
        }
        if abs(tightest) > 1.0 / 45 { found.append((start, distance, tightest > 0 ? 1 : -1, 1 / abs(tightest))) }
    }
    return found
}
func crossing(_ trackID: Int, _ corner: (start: Double, end: Double, sign: Double, radius: Double), lateral: Double,
              driver: (RaceSimulation) -> RaceInput) -> (time: Double, hits: Int) {
    let race = RaceSimulation(trackID: trackID, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
    for _ in 0..<181 { race.step(dt, input: RaceInput()) }
    race.place(along: corner.start - 70, lateral: lateral, speed: 36)
    let origin = race.player.progress
    var time = 0.0
    var hits = 0
    while race.player.progress - origin < corner.end - corner.start + 130, time < 30 {
        race.step(dt, input: driver(race))
        time += dt
        if race.player.progress - origin < corner.end - corner.start + 70 { hits = race.collisionCount }
    }
    return (time, hits)
}
var cheated = 0
for track in RaceTrack.catalog {
    for corner in corners(track) {
        let clean = [0.85, 0.95].map { skill -> Double in
            var pilot: HumanBot?
            return crossing(track.id, corner, lateral: -corner.sign * 4) { race in
                if pilot == nil { pilot = HumanBot(race: race, skill: skill, nitro: false) }
                return pilot!.input(race, dt: dt)
            }.time
        }.min()!
        let banged = [-5.0, -2, 1, 4].map { lateral in crossing(track.id, corner, lateral: lateral) { flatOut($0) } }.filter { $0.hits > 0 }
        let straightOn = [-5.0, -2, 1, 4].map { lateral in crossing(track.id, corner, lateral: lateral) { _ in RaceInput(throttle: 1) } }.filter { $0.hits > 0 }
        guard let best = (banged + straightOn).map(\.time).min() else { continue }
        let ok = best > clean * 0.95
        if !ok { cheated += 1 }
        print("  \(track.name) at \(Int(corner.start)) m, radius \(Int(corner.radius)) m: slows \(String(format: "%.2f", clean)) s, off the rail \(String(format: "%.2f", best)) s \(ok ? "OK" : "FASTER")")
    }
}
print(cheated == 0 ? "the rail never pays" : "FAILED: the rail pays in \(cheated) corners")
