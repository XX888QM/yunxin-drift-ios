import Foundation

struct RaceCareerGoal: Equatable {
    enum Kind: Equatable {
        case car(Int)
        case upgrade(UpgradeKind)
        case circuit(Int)
        case event(trackID: Int, mode: RaceMode)
        case complete
    }

    let kind: Kind
    let current: Int
    let target: Int

    var missing: Int { max(0, target - current) }
    var isReady: Bool { missing == 0 }
    var progress: Double { target > 0 ? min(1, max(0, Double(current) / Double(target))) : 1 }
}

extension RaceCareer {
    static func rating(of skin: VehicleSkin) -> Double {
        skin.raceTopSpeed / 42 + skin.raceGrip / 16 + skin.raceAccelerationMultiplier
    }

    var nextCircuit: RaceCareerGoal? {
        let stars = totalStars
        guard let track = RaceTrack.catalog.first(where: { $0.unlockStars > stars }) else { return nil }
        return RaceCareerGoal(kind: .circuit(track.id), current: stars, target: track.unlockStars)
    }

    private var bestOwned: Double { save.unlocked.map { Self.rating(of: VehicleSkin.catalog[$0]) }.max() ?? 0 }

    var affordableCar: Int? {
        let save = save
        return VehicleSkin.catalog.filter { !save.unlocked.contains($0.id) && $0.price <= save.coins }
            .max { Self.rating(of: $0) < Self.rating(of: $1) }?.id
    }

    var nextCar: RaceCareerGoal? {
        let save = save
        let best = bestOwned
        let missing = VehicleSkin.catalog.filter { !save.unlocked.contains($0.id) }.sorted { $0.price < $1.price }
        guard let skin = missing.first(where: { Self.rating(of: $0) > best }) ?? missing.first else { return nil }
        return RaceCareerGoal(kind: .car(skin.id), current: save.coins, target: skin.price)
    }

    var nextUpgrade: RaceCareerGoal? {
        let save = save
        let open = [(UpgradeKind.steer, save.upgrades.steer), (.magnet, save.upgrades.magnet), (.revive, save.upgrades.revive)]
            .filter { $0.1 < 3 }.map { ($0.0, $0.0.levels[$0.1].price) }
        guard let cheapest = open.min(by: { $0.1 < $1.1 }) else { return nil }
        return RaceCareerGoal(kind: .upgrade(cheapest.0), current: save.coins, target: cheapest.1)
    }

    var nextEvent: RaceCareerGoal? {
        let open = RaceTrack.catalog.indices.filter { totalStars >= RaceTrack.catalog[$0].unlockStars }
        let events = open.flatMap { track in RaceMode.events.map { (track, $0, stars(trackID: track, mode: $0)) } }.filter { $0.2 < 3 }
        guard let pick = events.min(by: { $0.2 < $1.2 }) else { return nil }
        return RaceCareerGoal(kind: .event(trackID: pick.0, mode: pick.1), current: pick.2, target: 3)
    }

    var nextGoal: RaceCareerGoal {
        if let car = nextCar, car.isReady, case .car(let id) = car.kind, Self.rating(of: VehicleSkin.catalog[id]) > bestOwned { return car }
        if let circuit = nextCircuit, circuit.missing <= 3 { return circuit }
        if let upgrade = nextUpgrade, upgrade.isReady { return upgrade }
        return nextEvent ?? nextCar ?? nextUpgrade ?? RaceCareerGoal(kind: .complete, current: totalStars, target: Self.maximumStars)
    }
}
