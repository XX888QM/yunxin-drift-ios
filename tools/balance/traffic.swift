import Foundation
import simd


print("== 1. Player parked on the grid for 120 s: rivals must get past without contact and keep lapping ==")
for track in RaceTrack.catalog.indices {
    let race = play(track: track, mode: .circuit, limit: 123) { _, _, _ in RaceInput() }.race
    print("track \(track): rival laps \(race.opponents.map { f($0.progress / race.track.length) }), rival damage \(race.opponents.map { f(1 - $0.integrity) }), contact steps \(race.playerContactCount)")
}

print("== 2. Player holds the lane of the car ahead at full throttle and never steers around it ==")
for track in RaceTrack.catalog.indices {
    var firstContact: Double?
    var slowest = Double.greatestFiniteMagnitude
    let race = play(track: track, mode: .circuit, vehicle: 6, limit: 40) { race, _, _ in
        if firstContact == nil, race.playerContactCount > 0 { firstContact = race.elapsed }
        if let firstContact, race.elapsed > firstContact + 1, race.elapsed < firstContact + 6 { slowest = min(slowest, race.player.speed) }
        let target = race.opponents.min { abs($0.progress - race.player.progress) < abs($1.progress - race.player.progress) }!
        let aim = race.track.sample(at: race.player.lastAlong + 14)
        let delta = aim.position + aim.right * target.lateral - race.player.position
        return RaceInput(steering: max(-1, min(1, raceAngle(atan2(delta.x, delta.y) - race.player.heading) * 2.6)), throttle: 1)
    }.race
    print("track \(track): first contact \(firstContact.map(f) ?? "never") s, slowest in the next five seconds \(f(slowest * 3.6)) km/h, contact steps \(race.playerContactCount)")
}

print("== 3. Rivals with the player crawling at the back: two-lap times and damage ==")
for track in RaceTrack.catalog.indices {
    let race = RaceSimulation(trackID: track, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
    var time = 0.0
    while time < 300, race.opponents.contains(where: { $0.finishTime == nil }) {
        race.step(1.0 / 60, input: RaceInput(steering: centreLine(race), throttle: race.player.speed < 6 ? 1 : 0))
        time += 1.0 / 60
    }
    print("track \(track): finish times \(race.opponents.map { $0.finishTime.map(f) ?? "DNF" }), damage \(race.opponents.map { f(1 - $0.integrity) }), contacts with player \(race.playerContactCount)")
}
