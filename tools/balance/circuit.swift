import Foundation


let maxed = UpgradeState(steer: 3, magnet: 3, revive: 3)
let cars: [(String, Int, UpgradeState)] = [("starter", 0, UpgradeState()), ("car 2 (200)", 2, UpgradeState()), ("car 4 (500)", 4, UpgradeState()),
                                           ("car 6 (1200)", 6, UpgradeState()), ("car 6 maxed", 6, maxed)]
let rows: [(String, (Int) -> Outcome)] = [("never lifts, starter", { track in play(track: track, mode: .circuit) { race, _, _ in flatOut(race) } })]
    + cars.flatMap { car in
        [0.70, 0.75, 0.80, 0.85, 0.90].map { skill in
            ("\(skill) \(car.0)", { track in playHuman(track: track, mode: .circuit, vehicle: car.1, upgrades: car.2, skill: skill) })
        }
    }
let results = inParallel(rows.count * RaceTrack.catalog.count) { brief(rows[$0 / RaceTrack.catalog.count].1($0 % RaceTrack.catalog.count)) }
for (index, row) in rows.enumerated() {
    let count = RaceTrack.catalog.count
    print(row.0.padding(toLength: 21, withPad: " ", startingAt: 0) + " | " + results[(index * count)..<((index + 1) * count)].joined(separator: " | "))
}
