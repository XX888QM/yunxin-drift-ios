import Foundation

struct Season {
    var lines = [String]()
    var firstCar: Int?
    var opened = [Int: Int]()
    var drought = 0
    var longestDrought = 0
    var aimless = 0
    var finished: Int?
}

func season(skill: Double, name: String) -> Season {
    let suite = "yunxin.balance.\(name).\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let career = RaceCareer(store: SaveStore(defaults: defaults), defaults: defaults)
    var log = Season()
    var tries = [String: Int]()
    for event in 1...60 {
        let open = RaceTrack.catalog.indices.filter { career.totalStars >= RaceTrack.catalog[$0].unlockStars }
        let options = open.flatMap { track in RaceMode.events.map { (track, $0) } }.filter { career.stars(trackID: $0.0, mode: $0.1) < 3 }
        guard let pick = options.min(by: { first, second in
            func weight(_ item: (Int, RaceMode)) -> Int { career.stars(trackID: item.0, mode: item.1) + tries["\(item)", default: 0] * 2 }
            return weight(first) < weight(second)
        }) else { log.finished = event - 1; break }
        tries["\(pick)", default: 0] += 1
        let save = career.save
        let step = career.missionStep(trackID: pick.0, mode: pick.1)
        let outcome: Outcome
        if pick.1 == .drift {
            outcome = skill > 0.8
                ? playArtist(track: pick.0, vehicle: save.skin, upgrades: save.upgrades, missionStep: step)
                : playSlide(track: pick.0, vehicle: save.skin, upgrades: save.upgrades, missionStep: step)
        } else {
            outcome = playHuman(track: pick.0, mode: pick.1, vehicle: save.skin, upgrades: save.upgrades, skill: skill, missionStep: step)
        }
        let paid = outcome.race.result.map { career.settle($0) } ?? 0
        precondition(outcome.race.missionStep == step)
        if let result = outcome.race.result {
            precondition(result.reward > 0 || paid == 0)
            precondition(career.settle(result) == 0)
        }
        let stars = outcome.race.result.map(RaceObjectives.stars) ?? 0
        var bought = [String]()
        if let car = career.affordableCar, RaceCareer.rating(of: VehicleSkin.catalog[car]) > RaceCareer.rating(of: VehicleSkin.catalog[career.save.skin]) + 0.02 {
            career.chooseCar(car)
            bought.append("car \(car)")
            if log.firstCar == nil { log.firstCar = event }
        }
        while let upgrade = career.nextUpgrade, upgrade.isReady, case .upgrade(let kind) = upgrade.kind, career.save.coins > upgrade.target + 60 {
            career.upgrade(kind)
            bought.append("\(kind) for \(upgrade.target)")
        }
        for track in RaceTrack.catalog where log.opened[track.id] == nil && career.totalStars >= track.unlockStars { log.opened[track.id] = event }
        log.drought = bought.isEmpty ? log.drought + 1 : 0
        if log.opened.count < RaceTrack.catalog.count { log.longestDrought = max(log.longestDrought, log.drought) }
        if career.nextGoal.kind == .complete, career.totalStars < RaceCareer.maximumStars { log.aimless += 1 }
        if event <= 24 {
            log.lines.append("\(event). \(RaceTrack.catalog[pick.0].name) \(pick.1) \(stars)★ +\(paid) → \(career.save.coins) coins, \(career.totalStars)★ \(bought.joined(separator: ", ")) | next: \(career.nextGoal.kind) \(career.nextGoal.current)/\(career.nextGoal.target)")
        }
    }
    return log
}

var failures = [String]()
let players = [("newcomer", 0.7), ("regular", 0.8), ("expert", 0.88)]
let seasons = inParallel(players.count) { season(skill: players[$0].1, name: players[$0].0) }
for (player, log) in zip(players, seasons) {
    print("== \(player.0) (\(player.1))")
    log.lines.forEach { print($0) }
    print("first new car after \(log.firstCar.map(String.init) ?? "never"), circuits open after \(log.opened.sorted { $0.key < $1.key }.map { "\($0.value)" }.joined(separator: ", ")), longest wait for a purchase on the way there \(log.longestDrought), every star after \(log.finished.map(String.init) ?? "more than 60") events")
    if log.firstCar ?? 99 > 4 { failures.append("\(player.0): first new car only after \(log.firstCar ?? 99) events") }
    if log.opened.count < RaceTrack.catalog.count { failures.append("\(player.0): some circuits never open") }
    if log.aimless > 0 { failures.append("\(player.0): \(log.aimless) events without a goal") }
    if log.longestDrought > 4 { failures.append("\(player.0): \(log.longestDrought) events in a row buy nothing") }
}
print(failures.isEmpty ? "all career checks pass" : "FAILED\n" + failures.joined(separator: "\n"))
exit(failures.isEmpty ? 0 : 1)
