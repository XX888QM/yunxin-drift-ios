import Foundation

struct RaceRecord: Codable {
    var bestTime: Double
    var bestScore: Int
    var completions: Int
    var wins: Int
    var stars: Int?
    var rules: Int?

    func isComparable(in mode: RaceMode) -> Bool { rules == RaceObjectives.rules || mode != .drift && (5..<RaceObjectives.rules).contains(rules ?? 0) }
}

enum RaceObjectives {
    static let rules = 7

    static func driftThresholds(trackID: Int) -> [Int] { RaceTrack.with(id: trackID).driftStars }

    static func driftThresholds(trackID: Int, rules: Int?) -> [Int]? {
        if rules == Self.rules { return driftThresholds(trackID: trackID) }
        if rules == 6 {
            let lines = [[2_000, 3_600, 8_000], [5_000, 8_500, 20_000], [3_500, 6_500, 13_000], [1_400, 2_400, 4_400], [5_000, 8_500, 22_000]]
            return lines.indices.contains(trackID) ? lines[trackID] : nil
        }
        if let rules, (3...5).contains(rules) {
            let lines = [[2_500, 3_600, 5_000], [10_000, 14_000, 19_000], [7_500, 15_000, 18_000], [2_400, 3_300, 4_400], [7_500, 12_000, 19_000]]
            return lines.indices.contains(trackID) ? lines[trackID] : nil
        }
        guard (0..<3).contains(trackID) else { return nil }
        if rules == 2 { return [[450, 900, 1_700], [12_000, 24_000, 38_000], [1_200, 2_400, 4_200]][trackID] }
        return [[1_000, 3_000, 6_000], [1_300, 3_800, 7_500], [1_600, 4_600, 9_000]][trackID]
    }

    static func stars(for result: RaceResult) -> Int {
        guard result.completed else { return 0 }
        if result.mode == .circuit {
            return result.position == 1 ? 3 : result.position <= 3 ? 2 : 1
        }
        if result.mode == .checkpoint {
            let precision = result.checkpoint?.precision ?? 0
            return precision >= 5 ? 3 : precision >= 3 ? 2 : 1
        }
        return driftThresholds(trackID: result.trackID).filter { result.driftScore >= $0 }.count
    }

    static func shortfall(for result: RaceResult) -> Int? {
        guard stars(for: result) == 0, result.mode != .circuit else { return nil }
        if result.mode == .drift {
            let line = driftThresholds(trackID: result.trackID).first ?? 0
            return max(0, line - result.driftScore)
        }
        return max(0, RaceSimulation.checkpointCount - (result.checkpoint?.passed ?? 0))
    }
}

final class RaceCareer {
    private struct Archive: Codable {
        var records: [String: RaceRecord] = [:]
        var paidRaces: [UUID] = []
    }

    private let store: SaveStore
    private let defaults: UserDefaults
    private let archiveKey = "com.yunxin.drift.career.v1"
    private var archive: Archive
    var save: SaveData { store.load() }

    init(store: SaveStore = SaveStore(), defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
        if let data = defaults.data(forKey: archiveKey), let decoded = try? JSONDecoder().decode(Archive.self, from: data),
           decoded.records.count <= RaceMode.events.count * RaceTrack.catalog.count, decoded.paidRaces.count <= 64,
           decoded.records.values.allSatisfy({ $0.bestTime.isFinite && $0.bestTime >= 0 &&
               Int(exactly: ($0.bestTime * 100).rounded(.towardZero)) != nil && $0.bestScore >= 0 &&
               (0...1_000_000).contains($0.completions) && (0...$0.completions).contains($0.wins) &&
               ($0.stars == nil || (0...3).contains($0.stars!)) }) {
            archive = decoded
        } else {
            SaveStore.preserveInvalidValue(in: defaults, forKey: archiveKey)
            archive = Archive()
        }
    }

    private static let paintKey = "com.yunxin.drift.paint.v1"

    func paint(for id: Int) -> Int {
        let stored = defaults.dictionary(forKey: Self.paintKey) as? [String: Int] ?? [:]
        guard let index = stored[String(id)], RacePaint.catalog.indices.contains(index) else { return RacePaint.factory(for: id) }
        return index
    }

    @discardableResult func setPaint(_ index: Int, for id: Int) -> Bool {
        guard RacePaint.catalog.indices.contains(index), save.unlocked.contains(id) else { return false }
        var stored = defaults.dictionary(forKey: Self.paintKey) as? [String: Int] ?? [:]
        stored[String(id)] = index
        defaults.set(stored, forKey: Self.paintKey)
        return true
    }

    @discardableResult func chooseCar(_ id: Int) -> Bool {
        guard VehicleSkin.catalog.indices.contains(id) else { return false }
        var save = store.load()
        if !save.unlocked.contains(id) {
            let price = VehicleSkin.catalog[id].price
            guard save.coins >= price else { return false }
            save.coins -= price
            save.unlocked.append(id)
        }
        save.skin = id
        store.save(save)
        return true
    }

    @discardableResult func upgrade(_ kind: UpgradeKind) -> Bool {
        let slot: WritableKeyPath<UpgradeState, Int>
        switch kind {
        case .steer: slot = \.steer
        case .magnet: slot = \.magnet
        case .revive: slot = \.revive
        }
        var save = store.load()
        let level = save.upgrades[keyPath: slot]
        guard level < 3 else { return false }
        let price = kind.levels[level].price
        guard save.coins >= price else { return false }
        save.coins -= price
        save.upgrades[keyPath: slot] = level + 1
        store.save(save)
        return true
    }

    #if DEBUG
    @discardableResult func unlockGarageBonus() -> Bool {
        var save = store.load()
        let (coins, overflow) = save.coins.addingReportingOverflow(5_000)
        guard !overflow else { return false }
        save.unlocked = Array(VehicleSkin.catalog.indices)
        save.coins = coins
        store.save(save)
        return true
    }
    #endif

    #if DEBUG
    func grantDebugGarage(coins: Int) {
        var save = store.load()
        save.unlocked = Array(VehicleSkin.catalog.indices)
        save.coins = max(0, coins)
        store.save(save)
    }
    #endif

    func record(trackID: Int, mode: RaceMode) -> RaceRecord? { archive.records["\(trackID).\(mode.rawValue)"] }

    func currentBest(trackID: Int, mode: RaceMode) -> RaceRecord? {
        record(trackID: trackID, mode: mode).flatMap { $0.isComparable(in: mode) ? $0 : nil }
    }

    func stars(trackID: Int, mode: RaceMode) -> Int {
        guard RaceTrack.catalog.indices.contains(trackID), let record = record(trackID: trackID, mode: mode) else { return 0 }
        if let stars = record.stars { return stars }
        if mode == .circuit { return record.wins > 0 ? 3 : record.completions > 0 ? 1 : 0 }
        if mode == .checkpoint {
            guard record.completions > 0 else { return 0 }
            return record.bestScore >= 5 ? 3 : record.bestScore >= 3 ? 2 : 1
        }
        let lines = RaceObjectives.driftThresholds(trackID: trackID, rules: record.rules) ?? []
        return lines.filter { record.bestScore >= $0 }.count
    }

    var totalStars: Int {
        RaceTrack.catalog.indices.reduce(0) { total, trackID in
            total + RaceMode.events.reduce(0) { $0 + stars(trackID: trackID, mode: $1) }
        }
    }

    static var maximumStars: Int { RaceMode.events.count * 3 * RaceTrack.catalog.count }

    func isUnlocked(trackID: Int) -> Bool {
        guard RaceTrack.catalog.indices.contains(trackID) else { return false }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-unlockAllTracks") { return true }
        #endif
        return totalStars >= RaceTrack.catalog[trackID].unlockStars
    }

    @discardableResult func settle(_ result: RaceResult) -> Int {
        if !result.completed { return payCollectedCoins(result) }
        guard result.completed, !archive.paidRaces.contains(result.id), RaceTrack.catalog.indices.contains(result.trackID),
              result.time.isFinite, result.time >= 0,
              Int(exactly: (result.time * 100).rounded(.towardZero)) != nil, (1...4).contains(result.position),
              result.driftScore >= 0, result.coinsCollected >= 0,
              result.mode != .checkpoint || result.checkpoint?.passed == RaceSimulation.checkpointCount &&
                  (0...RaceSimulation.checkpointCount).contains(result.checkpoint?.precision ?? -1)
        else { return 0 }
        let key = "\(result.trackID).\(result.mode.rawValue)"
        var record = archive.records[key] ?? RaceRecord(bestTime: result.time, bestScore: 0, completions: 0, wins: 0, stars: 0)
        let previousStars = stars(trackID: result.trackID, mode: result.mode)
        let earnedStars = max(previousStars, RaceObjectives.stars(for: result))
        let masteryBonus = (earnedStars - previousStars) * 75
        let (payout, payoutOverflow) = result.reward.addingReportingOverflow(masteryBonus)
        guard !payoutOverflow else { return 0 }
        var save = store.load()
        let (coins, overflow) = save.coins.addingReportingOverflow(payout)
        guard !overflow else { return 0 }
        let score = result.mode == .checkpoint ? result.checkpoint?.precision ?? 0 : result.driftScore
        let comparable = record.isComparable(in: result.mode)
        record.bestTime = comparable ? min(record.bestTime, result.time) : result.time
        record.bestScore = comparable ? max(record.bestScore, score) : score
        record.rules = RaceObjectives.rules
        record.completions = min(999_999, record.completions) + 1
        if result.position == 1 && result.mode == .circuit { record.wins = min(999_999, record.wins) + 1 }
        record.stars = earnedStars
        archive.records[key] = record
        archive.paidRaces.append(result.id)
        archive.paidRaces = Array(archive.paidRaces.suffix(64))
        save.coins = coins
        store.save(save)
        if let data = try? JSONEncoder().encode(archive) { defaults.set(data, forKey: archiveKey) }
        return payout
    }

    private func payCollectedCoins(_ result: RaceResult) -> Int {
        guard !archive.paidRaces.contains(result.id),
              RaceTrack.catalog.indices.contains(result.trackID),
              result.time.isFinite, result.time >= 0, result.coinsCollected >= 0, result.driftScore >= 0
        else { return 0 }
        let payout = max(0, min(300, result.coinsCollected))
        guard payout == result.reward, payout > 0 else { return 0 }
        var save = store.load()
        let (coins, overflow) = save.coins.addingReportingOverflow(payout)
        guard !overflow else { return 0 }
        archive.paidRaces.append(result.id)
        archive.paidRaces = Array(archive.paidRaces.suffix(64))
        save.coins = coins
        store.save(save)
        if let data = try? JSONEncoder().encode(archive) { defaults.set(data, forKey: archiveKey) }
        return payout
    }

    func recover(_ race: RaceSimulation) -> Bool {
        guard race.phase == .wrecked, !race.hasRecovered else { return false }
        var save = store.load()
        guard save.coins >= race.recoverCost, race.recover() else { return false }
        save.coins -= race.recoverCost
        store.save(save)
        return true
    }
}
