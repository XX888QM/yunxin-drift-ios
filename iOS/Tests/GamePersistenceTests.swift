import XCTest
@testable import YunxinDrift

final class GamePersistenceTests: XCTestCase {
    private var defaults: UserDefaults!
    private var store: SaveStore!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "GamePersistenceTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        store = SaveStore(defaults: defaults)
    }

    override func tearDown() {
        store.remove()
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        store = nil
        super.tearDown()
    }

    func testLoadDefaultsAndKeepsSuitesIsolated() {
        XCTAssertEqual(store.load(), .default)
        store.save(SaveData(coins: 99))
        let otherSuite = "GamePersistenceTests.\(UUID().uuidString)"
        let otherDefaults = UserDefaults(suiteName: otherSuite)!
        let other = SaveStore(defaults: otherDefaults)
        XCTAssertEqual(other.load(), .default)
        otherDefaults.removePersistentDomain(forName: otherSuite)
    }

    func testRoundTripAndInvalidDataFallsBackToDefault() throws {
        let valid = SaveData(best: 10, bestDistance: 80, coins: 300, skin: 2, unlocked: [0, 2], upgrades: UpgradeState(steer: 1, magnet: 2, revive: 3))
        store.save(valid)
        XCTAssertEqual(store.load(), valid)

        defaults.set(Data("not json".utf8), forKey: SaveStore.defaultKey)
        XCTAssertEqual(store.load(), .default)

        for invalid in [
            SaveData(version: 2), SaveData(best: -1), SaveData(bestDistance: -1), SaveData(coins: -1),
            SaveData(skin: VehicleSkin.catalog.count), SaveData(unlocked: []), SaveData(unlocked: [0, 0]), SaveData(unlocked: [1]),
            SaveData(unlocked: [0, VehicleSkin.catalog.count]), SaveData(upgrades: UpgradeState(steer: 4, magnet: 0, revive: 0)),
            SaveData(upgrades: UpgradeState(steer: 0, magnet: -1, revive: 0)), SaveData(upgrades: UpgradeState(steer: 0, magnet: 0, revive: 4))
        ] {
            defaults.set(try JSONEncoder().encode(invalid), forKey: SaveStore.defaultKey)
            XCTAssertEqual(store.load(), .default, "\(invalid)")
        }
    }

    func testNewVehicleIDsRoundTripWithExistingSaveFormat() {
        let upgraded = SaveData(coins: 1_000, skin: 8, unlocked: [0, 7, 8])
        store.save(upgraded)
        XCTAssertEqual(store.load(), upgraded)
        XCTAssertEqual(VehicleSkin.catalog[7].title, L10n.text("Coastal Rally"))
        XCTAssertEqual(VehicleSkin.catalog[8].price, 650)
    }

    func testCarIDsAndPricesMatchWhatExistingSavesWereBoughtWith() {
        XCTAssertEqual(VehicleSkin.catalog.map(\.id), Array(0...14))
        XCTAssertEqual(VehicleSkin.catalog.map(\.price), [0, 100, 200, 350, 500, 800, 1_200, 450, 650, 700, 1_500, 1_800, 550, 300, 900])
        XCTAssertTrue(VehicleSkin.catalog.allSatisfy { VehicleSkin.bodyTypes.contains($0.raceCategory) })
    }

    func testSaveWrittenByEarlierVersionsLoadsAndIsWrittenBackWithTheSameKeys() throws {
        let stored = #"{"version":1,"best":951,"bestDistance":5214.5,"coins":700,"skin":4,"unlocked":[0,4,8],"upgrades":{"steer":1,"magnet":2,"revive":3}}"#
        defaults.set(Data(stored.utf8), forKey: "com.yunxin.drift.save.v1")
        let save = store.load()
        XCTAssertEqual(save, SaveData(best: 951, bestDistance: 5214.5, coins: 700, skin: 4, unlocked: [0, 4, 8],
                                      upgrades: UpgradeState(steer: 1, magnet: 2, revive: 3)))
        store.save(save)
        let written = try XCTUnwrap(defaults.data(forKey: "com.yunxin.drift.save.v1"))
        XCTAssertEqual(try JSONSerialization.jsonObject(with: written) as? NSDictionary,
                       try JSONSerialization.jsonObject(with: Data(stored.utf8)) as? NSDictionary)
    }

    func testDamagedSaveIsRetainedBeforeNewProgressIsWritten() {
        let damaged = Data("not json".utf8)
        defaults.set(damaged, forKey: SaveStore.defaultKey)
        XCTAssertEqual(store.load(), .default)
        store.save(SaveData(coins: 65))
        XCTAssertEqual(defaults.data(forKey: SaveStore.defaultKey + ".corrupt-backup"), damaged)
        XCTAssertEqual(store.load().coins, 65)
        let second = Data("another damaged save".utf8)
        defaults.set(second, forKey: SaveStore.defaultKey)
        _ = store.load()
        _ = store.load()
        store.save(SaveData(coins: 66))
        let backups = defaults.dictionaryRepresentation().filter { $0.key.hasPrefix(SaveStore.defaultKey + ".corrupt-backup") }.values.compactMap { $0 as? Data }
        XCTAssertEqual(backups.count, 2)
        XCTAssertTrue(backups.contains(damaged))
        XCTAssertTrue(backups.contains(second))
    }

}
