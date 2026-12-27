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

let seeds = 20
for elite in [false, true] {
    let samples = inParallel(RaceTrack.catalog.count * seeds) { index in
        let race = RaceSimulation(trackID: index / seeds, mode: .circuit, vehicleID: 11, upgrades: maxed,
                                  seed: UInt64(index % seeds + 1), elite: elite)
        let bot = HumanBot(race: race, skill: 0.88)
        let dt = 1.0 / 60
        for _ in 0..<(400 * 60) {
            guard race.phase == .countdown || race.phase == .racing else { break }
            race.step(dt, input: bot.input(race, dt: dt))
        }
        guard race.result?.completed == true, let rival = race.standings.first(where: { !$0.isPlayer }) else {
            preconditionFailure("\(race.track.name) seed \(index % seeds + 1)")
        }
        return (won: race.ranking == 1, gap: abs(rival.gap))
    }
    for track in RaceTrack.catalog {
        let field = samples[(track.id * seeds)..<((track.id + 1) * seeds)]
        let wins = field.filter(\.won).count
        let gap = field.map(\.gap).reduce(0, +) / Double(seeds)
        print("\(elite ? "elite" : "standard") 0.88 car 11 maxed | \(track.name) | \(wins)/\(seeds) wins | mean gap \(f(gap))s")
        if elite { precondition(wins > 0 && wins < seeds, track.name) }
    }
}

func touchWins(car: Int, tuned: Bool = false, elite: Bool = false, interval: Int = 9, delay: Int = 0) -> [Int] {
    precondition((0..<interval).contains(delay))
    let trials = inParallel(RaceTrack.catalog.count * seeds) { index in
        let race = RaceSimulation(trackID: index / seeds, mode: .circuit, vehicleID: car,
                                  upgrades: tuned ? maxed : UpgradeState(), seed: UInt64(index % seeds + 1), elite: elite)
        var pending = 0.0, held = 0.0
        for frame in 0..<(400 * 60) {
            guard race.phase == .countdown || race.phase == .racing else { break }
            if frame % interval == 0 { pending = centreLine(race) }
            if frame % interval == delay { held = pending }
            let steering = buttons(held, speed: race.player.speed)
            race.step(1.0 / 60, input: RaceInput(steering: steering, throttle: 1, automaticThrottle: true, steeringButton: steering != 0))
        }
        return race.result?.completed == true && race.ranking == 1
    }
    let wins = RaceTrack.catalog.indices.map { index in
        trials[(index * seeds)..<((index + 1) * seeds)].filter { $0 }.count
    }
    print("touch \(elite ? "elite" : "standard") car \(car) \(tuned ? "maxed" : "stock") | hold \(interval)f delay \(delay)f at 60Hz | wins per \(seeds) \(wins)")
    return wins
}

let starter = touchWins(car: 0)
let sport = touchWins(car: 4, delay: 6)
let stock = touchWins(car: 6, elite: true)
let tuned = touchWins(car: 6, tuned: true, elite: true)
let quick = touchWins(car: 11, tuned: true, elite: true, interval: 6)
let steady = touchWins(car: 11, tuned: true, elite: true)
let slow = touchWins(car: 11, tuned: true, elite: true, interval: 12)
let slightDelay = touchWins(car: 11, tuned: true, elite: true, delay: 3)
let delayed = touchWins(car: 11, tuned: true, elite: true, delay: 6)
precondition(starter.prefix(2).allSatisfy { $0 >= seeds / 2 })
guard let desert = RaceTrack.catalog.firstIndex(where: { $0.theme == .desert }),
      let harbor = RaceTrack.catalog.firstIndex(where: { $0.theme == .harbor }) else { preconditionFailure("missing circuit") }
precondition(starter[desert] > starter[harbor] && sport[desert] > sport[harbor])
precondition(tuned.reduce(0, +) > stock.reduce(0, +))
precondition(steady.allSatisfy { $0 > 0 && $0 < seeds })
precondition(quick.reduce(0, +) > slow.reduce(0, +))
precondition(steady.reduce(0, +) > slightDelay.reduce(0, +) && slightDelay.reduce(0, +) > delayed.reduce(0, +))
