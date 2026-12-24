import Foundation

struct UpgradeState: Codable, Equatable {
    var steer: Int
    var magnet: Int
    var revive: Int

    init(steer: Int = 0, magnet: Int = 0, revive: Int = 0) {
        self.steer = steer
        self.magnet = magnet
        self.revive = revive
    }
}

enum UpgradeKind: CaseIterable {
    case steer, magnet, revive

    var levels: [UpgradeLevel] {
        switch self {
        case .steer: return [UpgradeLevel(price: 150, value: 6.6), UpgradeLevel(price: 400, value: 7.2), UpgradeLevel(price: 900, value: 7.8)]
        case .magnet: return [UpgradeLevel(price: 100, value: 30), UpgradeLevel(price: 300, value: 38), UpgradeLevel(price: 700, value: 46)]
        case .revive: return [UpgradeLevel(price: 200, value: 40), UpgradeLevel(price: 500, value: 30), UpgradeLevel(price: 1000, value: 20)]
        }
    }
}

struct UpgradeLevel: Equatable {
    let price: Int
    let value: Double
}

struct SaveData: Codable, Equatable {
    var version: Int
    var best: Int
    var bestDistance: Double
    var coins: Int
    var skin: Int
    var unlocked: [Int]
    var upgrades: UpgradeState

    init(version: Int = 1, best: Int = 0, bestDistance: Double = 0, coins: Int = 0, skin: Int = 0, unlocked: [Int] = [0], upgrades: UpgradeState = UpgradeState()) {
        self.version = version
        self.best = best
        self.bestDistance = bestDistance
        self.coins = coins
        self.skin = skin
        self.unlocked = unlocked
        self.upgrades = upgrades
    }

    static let `default` = SaveData()
}

struct SaveStore {
    static let defaultKey = "com.yunxin.drift.save.v1"

    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults = .standard, key: String = SaveStore.defaultKey) {
        self.defaults = defaults
        self.key = key
    }

    func load() -> SaveData {
        guard let data = defaults.data(forKey: key), let save = try? JSONDecoder().decode(SaveData.self, from: data), isValid(save) else {
            Self.preserveInvalidValue(in: defaults, forKey: key)
            return .default
        }
        return save
    }

    func save(_ save: SaveData) {
        guard isValid(save), let data = try? JSONEncoder().encode(save) else { return }
        defaults.set(data, forKey: key)
    }

    func remove() {
        defaults.removeObject(forKey: key)
    }

    static func preserveInvalidValue(in defaults: UserDefaults, forKey key: String) {
        guard let damaged = defaults.object(forKey: key) else { return }
        let backupKey = key + ".corrupt-backup"
        if let previous = defaults.object(forKey: backupKey) as? NSObject {
            guard !previous.isEqual(damaged) else { return }
            defaults.set(previous, forKey: backupKey + "." + UUID().uuidString)
        }
        defaults.set(damaged, forKey: backupKey)
    }

    private func isValid(_ save: SaveData) -> Bool {
        save.version == 1 && save.best >= 0 && save.bestDistance.isFinite && save.bestDistance >= 0 && save.coins >= 0 &&
        VehicleSkin.catalog.indices.contains(save.skin) && save.unlocked.contains(save.skin) && !save.unlocked.isEmpty &&
        Set(save.unlocked).count == save.unlocked.count &&
        save.unlocked.allSatisfy(VehicleSkin.catalog.indices.contains) && save.unlocked.contains(0) &&
        [save.upgrades.steer, save.upgrades.magnet, save.upgrades.revive].allSatisfy { (0...3).contains($0) }
    }
}

struct VehicleSkin: Equatable {
    let id: Int
    let title: String
    let price: Int
    let raceTopSpeed: Double
    let raceCategory: String
    let raceAccelerationMultiplier: Double
    let raceSteeringMultiplier: Double
    let raceGrip: Double
    let raceDurability: Double

    static let catalog = [
        VehicleSkin(id: 0, title: L10n.text("Gold Sedan"), price: 0, raceTopSpeed: 42, raceCategory: "SEDAN", raceAccelerationMultiplier: 1, raceSteeringMultiplier: 1, raceGrip: 16, raceDurability: 1),
        VehicleSkin(id: 1, title: L10n.text("Pearl White Sedan"), price: 100, raceTopSpeed: 43, raceCategory: "SEDAN", raceAccelerationMultiplier: 1.03, raceSteeringMultiplier: 1, raceGrip: 16.4, raceDurability: 0.9),
        VehicleSkin(id: 2, title: L10n.text("Red Sedan"), price: 200, raceTopSpeed: 44, raceCategory: "SPORTS CAR", raceAccelerationMultiplier: 1.05, raceSteeringMultiplier: 1.06, raceGrip: 17.5, raceDurability: 1),
        VehicleSkin(id: 3, title: L10n.text("Obsidian Sports"), price: 350, raceTopSpeed: 48.5, raceCategory: "SPORTS CAR", raceAccelerationMultiplier: 1.08, raceSteeringMultiplier: 1.04, raceGrip: 16.4, raceDurability: 1.1),
        VehicleSkin(id: 4, title: L10n.text("Star Blue Sports"), price: 500, raceTopSpeed: 47.5, raceCategory: "SPORTS CAR", raceAccelerationMultiplier: 1.14, raceSteeringMultiplier: 1.02, raceGrip: 17.2, raceDurability: 1.05),
        VehicleSkin(id: 5, title: L10n.text("Forest Green SUV"), price: 800, raceTopSpeed: 45, raceCategory: "SUV", raceAccelerationMultiplier: 1.17, raceSteeringMultiplier: 0.94, raceGrip: 17.4, raceDurability: 0.5),
        VehicleSkin(id: 6, title: L10n.text("Lava Orange SUV"), price: 1200, raceTopSpeed: 50, raceCategory: "SUV", raceAccelerationMultiplier: 1.20, raceSteeringMultiplier: 1, raceGrip: 19, raceDurability: 0.7),
        VehicleSkin(id: 7, title: L10n.text("Coastal Rally"), price: 450, raceTopSpeed: 44, raceCategory: "PERFORMANCE CAR", raceAccelerationMultiplier: 1.07, raceSteeringMultiplier: 1.13, raceGrip: 19, raceDurability: 0.85),
        VehicleSkin(id: 8, title: L10n.text("Ember Muscle"), price: 650, raceTopSpeed: 49, raceCategory: "PERFORMANCE CAR", raceAccelerationMultiplier: 1.18, raceSteeringMultiplier: 0.98, raceGrip: 15.6, raceDurability: 0.85),
        VehicleSkin(id: 9, title: L10n.text("Silver GT"), price: 700, raceTopSpeed: 48.5, raceCategory: "SPORTS CAR", raceAccelerationMultiplier: 1.13, raceSteeringMultiplier: 1.03, raceGrip: 17.8, raceDurability: 1),
        VehicleSkin(id: 10, title: L10n.text("Solar Wedge"), price: 1500, raceTopSpeed: 51.5, raceCategory: "SPORTS CAR", raceAccelerationMultiplier: 1.21, raceSteeringMultiplier: 1.05, raceGrip: 19.2, raceDurability: 1.1),
        VehicleSkin(id: 11, title: L10n.text("Lime Track"), price: 1800, raceTopSpeed: 52, raceCategory: "SPORTS CAR", raceAccelerationMultiplier: 1.22, raceSteeringMultiplier: 1.08, raceGrip: 19.8, raceDurability: 1.1),
        VehicleSkin(id: 12, title: L10n.text("Navy Wagon"), price: 550, raceTopSpeed: 46, raceCategory: "PERFORMANCE CAR", raceAccelerationMultiplier: 1.10, raceSteeringMultiplier: 1.02, raceGrip: 18, raceDurability: 0.8),
        VehicleSkin(id: 13, title: L10n.text("Violet Pocket"), price: 300, raceTopSpeed: 43.5, raceCategory: "PERFORMANCE CAR", raceAccelerationMultiplier: 1.06, raceSteeringMultiplier: 1.15, raceGrip: 18.6, raceDurability: 1),
        VehicleSkin(id: 14, title: L10n.text("Sand Pickup"), price: 900, raceTopSpeed: 47, raceCategory: "SUV", raceAccelerationMultiplier: 1.16, raceSteeringMultiplier: 0.95, raceGrip: 17, raceDurability: 0.55)
    ]
    static let bodyTypes = ["SEDAN", "SPORTS CAR", "SUV", "PERFORMANCE CAR"]
}
