import XCTest
@testable import YunxinDrift

final class RaceCareerTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite: String!
    private var store: SaveStore!

    override func setUp() {
        suite = "RaceCareerTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        store = SaveStore(defaults: defaults)
    }

    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    func testPreservesExistingSaveAndUsesExistingPurchasePrices() {
        let original = SaveData(best: 951, bestDistance: 5214, coins: 700, skin: 1, unlocked: [0, 1], upgrades: UpgradeState(magnet: 1))
        store.save(original)
        let career = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(career.save, original)
        XCTAssertTrue(career.chooseCar(2))
        XCTAssertEqual(career.save.coins, 500)
        XCTAssertTrue(career.upgrade(.steer))
        XCTAssertEqual(career.save.coins, 350)
        XCTAssertEqual(career.save.best, 951)
        XCTAssertEqual(career.save.bestDistance, 5214)
        XCTAssertEqual(career.save.upgrades.magnet, 1)
        XCTAssertFalse(career.chooseCar(99))
    }

    func testCarsAreBoughtOnceAtTheListedPriceThenOnlyEquipped() {
        XCTAssertFalse(RaceCareer(store: store, defaults: defaults).chooseCar(1), "A new player cannot afford a priced car")
        XCTAssertEqual(store.load(), .default)

        store.save(SaveData(coins: 1_200))
        let career = RaceCareer(store: store, defaults: defaults)
        XCTAssertTrue(career.chooseCar(1))
        XCTAssertEqual(career.save.coins, 1_100)
        XCTAssertTrue(career.chooseCar(0))
        XCTAssertTrue(career.chooseCar(1), "An owned car is equipped again without paying")
        XCTAssertEqual(career.save.coins, 1_100)
        XCTAssertTrue(career.chooseCar(7))
        XCTAssertTrue(career.chooseCar(8))
        XCTAssertFalse(career.chooseCar(2), "Nothing is left for another car")
        XCTAssertFalse(career.chooseCar(-1))
        XCTAssertEqual(RaceCareer(store: store, defaults: defaults).save, SaveData(coins: 0, skin: 8, unlocked: [0, 1, 7, 8]))
    }

    func testEachUpgradeHasThreeLevelsAtTheListedPrices() {
        XCTAssertEqual(UpgradeKind.allCases.count, 3)
        XCTAssertEqual(UpgradeKind.steer.levels, [UpgradeLevel(price: 150, value: 6.6), UpgradeLevel(price: 400, value: 7.2), UpgradeLevel(price: 900, value: 7.8)])
        XCTAssertEqual(UpgradeKind.magnet.levels, [UpgradeLevel(price: 100, value: 30), UpgradeLevel(price: 300, value: 38), UpgradeLevel(price: 700, value: 46)])
        XCTAssertEqual(UpgradeKind.revive.levels, [UpgradeLevel(price: 200, value: 40), UpgradeLevel(price: 500, value: 30), UpgradeLevel(price: 1000, value: 20)])

        store.save(SaveData(coins: 99))
        XCTAssertFalse(RaceCareer(store: store, defaults: defaults).upgrade(.magnet), "The first engine level costs 100")
        XCTAssertEqual(store.load(), SaveData(coins: 99))

        store.save(SaveData(coins: 4_250))
        let career = RaceCareer(store: store, defaults: defaults)
        var coins = 4_250
        for kind in UpgradeKind.allCases {
            for level in kind.levels {
                XCTAssertTrue(career.upgrade(kind))
                coins -= level.price
                XCTAssertEqual(career.save.coins, coins)
            }
            XCTAssertFalse(career.upgrade(kind), "Level three is the last")
        }
        XCTAssertEqual(RaceCareer(store: store, defaults: defaults).save,
                       SaveData(coins: 0, upgrades: UpgradeState(steer: 3, magnet: 3, revive: 3)))
    }

    func testCompletedRacePaysOnlyOnceAndRecordSurvivesReload() {
        store.save(SaveData(coins: 64))
        let career = RaceCareer(store: store, defaults: defaults)
        let result = RaceResult(id: UUID(), trackID: 0, mode: .circuit, completed: true, time: 85,
                                position: 1, driftScore: 600, cleanLaps: 2)
        XCTAssertEqual(career.settle(result), 515)
        XCTAssertEqual(career.settle(result), 0)
        XCTAssertEqual(career.save.coins, 579)
        let loaded = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(loaded.record(trackID: 0, mode: .circuit)?.bestTime, 85)
        XCTAssertEqual(loaded.record(trackID: 0, mode: .circuit)?.wins, 1)
        XCTAssertEqual(loaded.stars(trackID: 0, mode: .circuit), 3)
        XCTAssertEqual(loaded.settle(result), 0)
    }

    func testLaterCircuitsUnlockWithStarsAndStayUnlocked() {
        let career = RaceCareer(store: store, defaults: defaults)
        let thresholds = RaceTrack.catalog.map(\.unlockStars)
        XCTAssertEqual(thresholds.first, 0)
        XCTAssertEqual(thresholds, thresholds.sorted(), "Each circuit asks for at least as many stars as the one before")
        XCTAssertLessThanOrEqual(thresholds.last ?? 0, RaceCareer.maximumStars / 2, "The finale opens well before a full sweep")
        XCTAssertTrue(career.isUnlocked(trackID: 0))
        XCTAssertFalse(career.isUnlocked(trackID: 1))
        XCTAssertFalse(career.isUnlocked(trackID: RaceTrack.catalog.count))
        XCTAssertFalse(career.isUnlocked(trackID: -1))
        let win = RaceResult(id: UUID(), trackID: 0, mode: .circuit, completed: true, time: 85,
                             position: 1, driftScore: 0, cleanLaps: 2)
        career.settle(win)
        XCTAssertEqual(career.totalStars, 3)
        XCTAssertTrue(career.isUnlocked(trackID: 1))
        XCTAssertFalse(career.isUnlocked(trackID: 2))
        XCTAssertTrue(RaceCareer(store: store, defaults: defaults).isUnlocked(trackID: 1), "Unlocks come from saved stars")
    }

    func testAbandonedRacesAndInvalidResultsPayNothing() {
        let career = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(career.settle(RaceResult(id: UUID(), trackID: 0, mode: .circuit, completed: false,
                                              time: 15, position: 1, driftScore: 900, cleanLaps: 0)), 0)
        XCTAssertEqual(career.settle(RaceResult(id: UUID(), trackID: 0, mode: .circuit, completed: true,
                                              time: .nan, position: 1, driftScore: 900, cleanLaps: 2)), 0)
        XCTAssertEqual(career.save.coins, 0)
        XCTAssertNil(career.record(trackID: 0, mode: .circuit))
    }

    func testDriftMasteryAwardsOnlyNewStarsAndSurvivesReload() {
        let career = RaceCareer(store: store, defaults: defaults)
        let lines = RaceObjectives.driftThresholds(trackID: 1)
        XCTAssertEqual(lines, lines.sorted())
        let first = RaceResult(id: UUID(), trackID: 1, mode: .drift, completed: true, time: 90,
                               position: 1, driftScore: lines[1] + 1, cleanLaps: 0)
        XCTAssertEqual(RaceObjectives.stars(for: first), 2)
        XCTAssertEqual(first.reward, 180)
        XCTAssertEqual(career.settle(first), first.reward + 150)
        XCTAssertEqual(career.stars(trackID: 1, mode: .drift), 2)
        let third = RaceResult(id: UUID(), trackID: 1, mode: .drift, completed: true, time: 90,
                               position: 1, driftScore: lines[2], cleanLaps: 0)
        XCTAssertEqual(third.reward, 180)
        XCTAssertEqual(career.settle(third), third.reward + 75)
        XCTAssertEqual(career.stars(trackID: 1, mode: .drift), 3)
        XCTAssertEqual(RaceCareer(store: store, defaults: defaults).totalStars, 3)
    }

    func testCheckpointRecordsKeepExistingCareerAndAwardPrecisionMastery() {
        let career = RaceCareer(store: store, defaults: defaults)
        for trackID in RaceTrack.catalog.indices {
            for mode in [RaceMode.circuit, .drift] {
                let result = RaceResult(id: UUID(), trackID: trackID, mode: mode, completed: true, time: 80,
                                        position: 1, driftScore: RaceObjectives.driftThresholds(trackID: trackID)[2],
                                        cleanLaps: 2)
                XCTAssertGreaterThan(career.settle(result), 0)
            }
        }

        let first = RaceResult(id: UUID(), trackID: 1, mode: .checkpoint, completed: true, time: 53,
                               position: 1, driftScore: 0, cleanLaps: 0,
                               checkpoint: .init(passed: RaceSimulation.checkpointCount, precision: 3))
        XCTAssertEqual(RaceObjectives.stars(for: first), 2)
        XCTAssertEqual(career.settle(first), first.reward + 150)
        XCTAssertEqual(career.settle(first), 0)

        let perfect = RaceResult(id: UUID(), trackID: 1, mode: .checkpoint, completed: true, time: 56,
                                 position: 1, driftScore: 0, cleanLaps: 0,
                                 checkpoint: .init(passed: RaceSimulation.checkpointCount, precision: 5))
        XCTAssertEqual(career.settle(perfect), perfect.reward + 75)

        for trackID in RaceTrack.catalog.indices where trackID != 1 {
            let checkpoint = RaceResult(id: UUID(), trackID: trackID, mode: .checkpoint, completed: true,
                                        time: 54 + Double(trackID), position: 1, driftScore: 0,
                                        cleanLaps: 0,
                                        checkpoint: .init(passed: RaceSimulation.checkpointCount, precision: 5))
            XCTAssertGreaterThan(career.settle(checkpoint), 0)
        }

        let loaded = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(loaded.record(trackID: 1, mode: .checkpoint)?.bestTime, 53)
        XCTAssertEqual(loaded.record(trackID: 1, mode: .checkpoint)?.bestScore, 5)
        XCTAssertEqual(loaded.stars(trackID: 1, mode: .checkpoint), 3)
        for trackID in RaceTrack.catalog.indices {
            XCTAssertNotNil(loaded.record(trackID: trackID, mode: .circuit))
            XCTAssertNotNil(loaded.record(trackID: trackID, mode: .drift))
            XCTAssertNotNil(loaded.record(trackID: trackID, mode: .checkpoint))
            XCTAssertEqual(loaded.stars(trackID: trackID, mode: .checkpoint), 3)
        }
        XCTAssertEqual(loaded.totalStars, RaceCareer.maximumStars)
    }

    func testCheckpointResultMustContainAllValidGates() {
        let career = RaceCareer(store: store, defaults: defaults)
        let incomplete = RaceResult(id: UUID(), trackID: 0, mode: .checkpoint, completed: true, time: 60,
                                    position: 1, driftScore: 0, cleanLaps: 0,
                                    checkpoint: .init(passed: RaceSimulation.checkpointCount - 1, precision: 4))
        XCTAssertEqual(career.settle(incomplete), 0)
        XCTAssertNil(career.record(trackID: 0, mode: .checkpoint))
    }

    func testGateMissionsRotatePerTrackAndPayOnlyAtTheRequiredPrecision() {
        let career = RaceCareer(store: store, defaults: defaults)
        for (index, attempt) in [(0, 225), (1, 0), (1, 175), (4, 325), (0, 150)].enumerated() {
            let step = career.missionStep(trackID: 0, mode: .checkpoint)
            XCTAssertEqual(step, index)
            let result = RaceResult(id: UUID(), trackID: 0, mode: .checkpoint, completed: true, time: 60,
                                    position: 1, driftScore: 0, cleanLaps: 0,
                                    checkpoint: .init(passed: RaceSimulation.checkpointCount, precision: attempt.0),
                                    missionStep: step)
            XCTAssertEqual(career.settle(result), attempt.1)
            XCTAssertEqual(career.settle(result), 0)
        }
        let loaded = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(loaded.save.coins, 875)
        XCTAssertEqual(loaded.missionStep(trackID: 0, mode: .checkpoint), 5)
        XCTAssertEqual(loaded.missionStep(trackID: 1, mode: .checkpoint), 0)
        XCTAssertEqual(loaded.missionStep(trackID: 0, mode: .circuit), 0)
    }

    func testOldRecordDerivesMasteryWithoutChangingLegacySave() throws {
        store.save(SaveData(coins: 64))
        let oldArchive: [String: Any] = ["records": ["0.0": ["bestTime": 85, "bestScore": 0,
                                                            "completions": 3, "wins": 1],
                                                       "2.1": ["bestTime": 90, "bestScore": 9_001,
                                                            "completions": 2, "wins": 0]], "paidRaces": []]
        defaults.set(try JSONSerialization.data(withJSONObject: oldArchive), forKey: "com.yunxin.drift.career.v1")
        let career = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(career.stars(trackID: 0, mode: .circuit), 3)
        XCTAssertEqual(career.stars(trackID: 2, mode: .drift), 3)
        XCTAssertEqual(career.totalStars, 6)
        XCTAssertEqual(career.save.coins, 64)
    }

    func testSeeingOutADriftChallengeWithoutAStarPaysNothing() {
        let career = RaceCareer(store: store, defaults: defaults)
        let idle = RaceResult(id: UUID(), trackID: 0, mode: .drift, completed: true, time: 90,
                              position: 1, driftScore: 0, cleanLaps: 0)
        XCTAssertEqual(RaceObjectives.stars(for: idle), 0)
        XCTAssertEqual(idle.reward, 0)
        XCTAssertEqual(career.settle(idle), 0)
        XCTAssertEqual(career.stars(trackID: 0, mode: .drift), 0)
        XCTAssertEqual(RaceObjectives.shortfall(for: idle), RaceObjectives.driftThresholds(trackID: 0)[0])
        XCTAssertEqual(career.save.coins, 0)
        XCTAssertEqual(career.settle(idle), 0)
    }

    func testBestsFromOlderDrivingRulesAreReplacedWhileStarsAreKept() throws {
        let oldArchive: [String: Any] = ["records": ["0.0": ["bestTime": 41.5, "bestScore": 0, "completions": 4, "wins": 2, "stars": 3],
                                                       "1.1": ["bestTime": 90, "bestScore": 61_000, "completions": 3, "wins": 0, "stars": 3],
                                                       "2.1": ["bestTime": 90, "bestScore": 4_700, "completions": 1, "wins": 0]],
                                         "paidRaces": []]
        defaults.set(try JSONSerialization.data(withJSONObject: oldArchive), forKey: "com.yunxin.drift.career.v1")
        let career = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(career.record(trackID: 0, mode: .circuit)?.bestTime, 41.5)
        XCTAssertNil(career.currentBest(trackID: 0, mode: .circuit), "An old best is kept on file but is not today's target")
        XCTAssertEqual(career.stars(trackID: 0, mode: .circuit), 3)
        XCTAssertEqual(career.stars(trackID: 1, mode: .drift), 3)
        XCTAssertEqual(career.stars(trackID: 2, mode: .drift), 2, "A pre-mastery score keeps the stars it was worth when it was set")

        let slower = RaceResult(id: UUID(), trackID: 0, mode: .circuit, completed: true, time: 58,
                                position: 3, driftScore: 0, cleanLaps: 2)
        XCTAssertEqual(career.settle(slower), slower.reward, "No star is lost or re-awarded")
        XCTAssertEqual(career.currentBest(trackID: 0, mode: .circuit)?.bestTime, 58)
        XCTAssertEqual(career.stars(trackID: 0, mode: .circuit), 3)
        XCTAssertEqual(career.record(trackID: 0, mode: .circuit)?.completions, 5)

        let drift = RaceResult(id: UUID(), trackID: 1, mode: .drift, completed: true, time: 90,
                               position: 1, driftScore: 12_000, cleanLaps: 0)
        XCTAssertGreaterThan(career.settle(drift), 0)
        let reloaded = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(reloaded.currentBest(trackID: 1, mode: .drift)?.bestScore, 12_000)
        XCTAssertEqual(reloaded.stars(trackID: 1, mode: .drift), 3)
        let better = RaceResult(id: UUID(), trackID: 0, mode: .circuit, completed: true, time: 55,
                                position: 2, driftScore: 0, cleanLaps: 2)
        XCTAssertGreaterThan(reloaded.settle(better), 0)
        XCTAssertEqual(reloaded.currentBest(trackID: 0, mode: .circuit)?.bestTime, 55)
    }

    func testRulesFourKeepAllTracksStarsWithoutComparingOldHandling() throws {
        var records = [String: [String: Any]]()
        for track in RaceTrack.catalog {
            records["\(track.id).1"] = ["bestTime": 90, "bestScore": try XCTUnwrap(RaceObjectives.driftThresholds(trackID: track.id, rules: 4))[2],
                                         "completions": 1, "wins": 0, "rules": 4]
        }
        let data = try JSONSerialization.data(withJSONObject: ["records": records, "paidRaces": []] as [String: Any])
        defaults.set(data, forKey: "com.yunxin.drift.career.v1")
        let career = RaceCareer(store: store, defaults: defaults)
        for track in RaceTrack.catalog {
            XCTAssertEqual(career.stars(trackID: track.id, mode: .drift), 3)
            XCTAssertNil(career.currentBest(trackID: track.id, mode: .drift))
        }
        let result = RaceResult(id: UUID(), trackID: 4, mode: .drift, completed: true, time: 90,
                                position: 1, driftScore: RaceTrack.with(id: 4).driftStars[0],
                                cleanLaps: 0)
        XCTAssertEqual(career.settle(result), result.reward)
        let restored = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(restored.totalStars, 15)
        XCTAssertEqual(restored.currentBest(trackID: 4, mode: .drift)?.bestScore, result.driftScore)
    }

    func testRetunedDriftLinesKeepSavedStarsUnlocksAndOtherEventRecords() throws {
        var records = [String: [String: Any]]()
        for track in RaceTrack.catalog {
            records["\(track.id).0"] = ["bestTime": 70, "bestScore": 0, "completions": 2, "wins": 1, "stars": 3, "rules": 4]
            records["\(track.id).1"] = ["bestTime": 90, "bestScore": 1, "completions": 2, "wins": 0, "stars": 3, "rules": 4]
            records["\(track.id).2"] = ["bestTime": 50, "bestScore": 5, "completions": 2, "wins": 0, "stars": 3, "rules": 4]
        }
        let data = try JSONSerialization.data(withJSONObject: ["records": records, "paidRaces": []] as [String: Any])
        defaults.set(data, forKey: "com.yunxin.drift.career.v1")
        store.save(SaveData(coins: 64))
        let career = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(career.totalStars, RaceCareer.maximumStars)
        for track in RaceTrack.catalog {
            XCTAssertTrue(career.isUnlocked(trackID: track.id))
            XCTAssertEqual(career.stars(trackID: track.id, mode: .drift), 3)
        }

        for track in RaceTrack.catalog {
            let weak = RaceResult(id: UUID(), trackID: track.id, mode: .drift, completed: true, time: 90, position: 1,
                                  driftScore: RaceObjectives.driftThresholds(trackID: track.id)[0], cleanLaps: 0)
            XCTAssertEqual(career.settle(weak), weak.reward, "A one-star run on new lines pays no mastery bonus and costs no star")
        }
        let reloaded = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(reloaded.totalStars, RaceCareer.maximumStars)
        XCTAssertEqual(reloaded.save.coins, 64 + RaceTrack.catalog.count * 180)
        for track in RaceTrack.catalog {
            XCTAssertEqual(reloaded.stars(trackID: track.id, mode: .drift), 3)
            XCTAssertEqual(reloaded.record(trackID: track.id, mode: .drift)?.completions, 3)
            XCTAssertEqual(reloaded.record(trackID: track.id, mode: .circuit)?.bestTime, 70)
            XCTAssertEqual(reloaded.record(trackID: track.id, mode: .circuit)?.wins, 1)
            XCTAssertEqual(reloaded.record(trackID: track.id, mode: .checkpoint)?.bestScore, 5)
            XCTAssertEqual(reloaded.stars(trackID: track.id, mode: .checkpoint), 3)
        }
    }

    func testEachCircuitJudgesDriftOnItsOwnLines() {
        XCTAssertEqual(Set(RaceTrack.catalog.map(\.driftStars)).count, RaceTrack.catalog.count, "Lines come from each circuit's own runs")
        for track in RaceTrack.catalog {
            let lines = RaceObjectives.driftThresholds(trackID: track.id)
            XCTAssertEqual(lines, track.driftStars)
            XCTAssertEqual(lines.count, 3)
            XCTAssertGreaterThan(lines[0], 0)
            XCTAssertLessThan(lines[0], lines[1])
            XCTAssertLessThan(lines[1], lines[2])
            for (index, line) in lines.enumerated() {
                for (score, expected) in [(line - 1, index), (line, index + 1)] {
                    let result = RaceResult(id: UUID(), trackID: track.id, mode: .drift, completed: true, time: 90,
                                            position: 1, driftScore: score, cleanLaps: 0)
                    XCTAssertEqual(RaceObjectives.stars(for: result), expected, "\(track.name) at \(score)")
                }
            }
            let idle = RaceResult(id: UUID(), trackID: track.id, mode: .drift, completed: true, time: 90,
                                  position: 1, driftScore: 0, cleanLaps: 0)
            XCTAssertEqual(RaceObjectives.shortfall(for: idle), lines[0])
        }
    }

    func testRulesThreeToFiveDriftScoresWithoutStarsKeepTheirOriginalLines() throws {
        let original = [[2_500, 3_600, 5_000], [10_000, 14_000, 19_000], [7_500, 15_000, 18_000], [2_400, 3_300, 4_400], [7_500, 12_000, 19_000]]
        XCTAssertEqual(original.count, RaceTrack.catalog.count)
        for rules in 3...5 {
            for (line, nudge, expected) in [(0, -1, 0), (0, 0, 1), (1, -1, 1), (1, 0, 2), (2, -1, 2), (2, 0, 3)] {
                var records = [String: [String: Any]]()
                for track in RaceTrack.catalog {
                    records["\(track.id).1"] = ["bestTime": 90, "bestScore": original[track.id][line] + nudge,
                                                 "completions": 1, "wins": 0, "rules": rules]
                }
                let data = try JSONSerialization.data(withJSONObject: ["records": records, "paidRaces": []] as [String: Any])
                defaults.set(data, forKey: "com.yunxin.drift.career.v1")
                let career = RaceCareer(store: store, defaults: defaults)
                for track in RaceTrack.catalog {
                    XCTAssertEqual(career.stars(trackID: track.id, mode: .drift), expected, "rules \(rules), \(track.name)")
                }
            }
        }
        for track in RaceTrack.catalog {
            XCTAssertEqual(RaceObjectives.driftThresholds(trackID: track.id, rules: RaceObjectives.rules), track.driftStars)
            XCTAssertEqual(RaceObjectives.driftThresholds(trackID: track.id, rules: 8), track.driftStars)
        }
    }

    func testRulesFiveCircuitAndCheckpointBestsStillCountWhileDriftBestsAreReplaced() throws {
        let oldArchive: [String: Any] = ["records": [
            "0.0": ["bestTime": 70, "bestScore": 0, "completions": 2, "wins": 1, "stars": 3, "rules": 5],
            "0.1": ["bestTime": 90, "bestScore": 23_689, "completions": 2, "wins": 0, "stars": 3, "rules": 5],
            "0.2": ["bestTime": 50, "bestScore": 4, "completions": 2, "wins": 0, "stars": 2, "rules": 5],
            "1.0": ["bestTime": 80, "bestScore": 0, "completions": 1, "wins": 0, "stars": 2, "rules": 4]], "paidRaces": []]
        defaults.set(try JSONSerialization.data(withJSONObject: oldArchive), forKey: "com.yunxin.drift.career.v1")
        let career = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(career.currentBest(trackID: 0, mode: .circuit)?.bestTime, 70)
        XCTAssertEqual(career.currentBest(trackID: 0, mode: .checkpoint)?.bestTime, 50)
        XCTAssertEqual(career.currentBest(trackID: 0, mode: .checkpoint)?.bestScore, 4)
        XCTAssertNil(career.currentBest(trackID: 0, mode: .drift), "Points from before the drift rescoring are not today's target")
        XCTAssertNil(career.currentBest(trackID: 1, mode: .circuit), "Rules 4 handling stays out of comparison")
        XCTAssertEqual(career.totalStars, 10)

        let slowerLap = RaceResult(id: UUID(), trackID: 0, mode: .circuit, completed: true, time: 75,
                                   position: 3, driftScore: 0, cleanLaps: 2)
        XCTAssertEqual(career.settle(slowerLap), slowerLap.reward)
        let sloppyRush = RaceResult(id: UUID(), trackID: 0, mode: .checkpoint, completed: true, time: 58,
                                    position: 1, driftScore: 0, cleanLaps: 0,
                                    checkpoint: .init(passed: RaceSimulation.checkpointCount, precision: 3))
        XCTAssertEqual(career.settle(sloppyRush), sloppyRush.reward)
        let drift = RaceResult(id: UUID(), trackID: 0, mode: .drift, completed: true, time: 90, position: 1,
                               driftScore: RaceObjectives.driftThresholds(trackID: 0)[0], cleanLaps: 0)
        XCTAssertEqual(career.settle(drift), drift.reward)

        let reloaded = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(reloaded.currentBest(trackID: 0, mode: .circuit)?.bestTime, 70, "A slower lap does not overwrite a rules 5 best")
        XCTAssertEqual(reloaded.currentBest(trackID: 0, mode: .checkpoint)?.bestTime, 50)
        XCTAssertEqual(reloaded.currentBest(trackID: 0, mode: .checkpoint)?.bestScore, 4)
        XCTAssertEqual(reloaded.currentBest(trackID: 0, mode: .drift)?.bestScore, drift.driftScore)
        XCTAssertEqual(reloaded.record(trackID: 0, mode: .circuit)?.wins, 1)
        XCTAssertEqual(reloaded.totalStars, 10)
    }

    func testOverflowCannotEraseOrWrapExistingCoins() {
        store.save(SaveData(coins: Int.max - 5))
        let career = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(career.settle(RaceResult(id: UUID(), trackID: 0, mode: .circuit, completed: true,
                                              time: 80, position: 1, driftScore: 0, cleanLaps: 2)), 0)
        XCTAssertEqual(career.save.coins, Int.max - 5)
    }

    #if DEBUG
    func testGarageBonusUnlocksCarsWithoutChangingSelectionOrUpgrades() {
        store.save(SaveData(coins: 37, skin: 1, unlocked: [0, 1], upgrades: UpgradeState(magnet: 2)))
        let career = RaceCareer(store: store, defaults: defaults)
        XCTAssertTrue(career.unlockGarageBonus())
        XCTAssertEqual(career.save.coins, 5_037)
        XCTAssertEqual(career.save.unlocked, Array(VehicleSkin.catalog.indices))
        XCTAssertEqual(career.save.skin, 1)
        XCTAssertEqual(career.save.upgrades.magnet, 2)
    }

    func testGarageBonusDoesNotWrapCoins() {
        store.save(SaveData(coins: Int.max - 4_999))
        XCTAssertFalse(RaceCareer(store: store, defaults: defaults).unlockGarageBonus())
        XCTAssertEqual(store.load().coins, Int.max - 4_999)
    }
    #endif

    func testCrashRecoveryChargesOnceAndKeepsProgress() {
        store.save(SaveData(coins: 1_000))
        let career = RaceCareer(store: store, defaults: defaults)
        let race = RaceSimulation(trackID: 1, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        for _ in 0..<40 {
            for frame in 0..<300 {
                if race.phase == .wrecked { break }
                race.step(1.0 / 60, input: RaceInput(steering: frame < 150 ? 0 : -1, throttle: 1, nitro: true))
            }
            if race.phase == .wrecked { break }
            race.resetCar()
        }
        XCTAssertEqual(race.phase, .wrecked)
        let progress = race.player.progress
        XCTAssertTrue(career.recover(race))
        XCTAssertEqual(career.save.coins, 950)
        XCTAssertEqual(race.player.progress, progress, accuracy: 0.0001)
        XCTAssertEqual(race.phase, .countdown)
        XCTAssertFalse(career.recover(race))
        XCTAssertEqual(career.save.coins, 950)
    }

    func testCorruptRecordIsRejectedWithoutChangingLegacySave() throws {
        store.save(SaveData(coins: 64))
        let corrupt: [String: Any] = ["records": ["0.0": ["bestTime": 1e300, "bestScore": 0,
                                                         "completions": Int.max, "wins": Int.max]], "paidRaces": []]
        defaults.set(try JSONSerialization.data(withJSONObject: corrupt), forKey: "com.yunxin.drift.career.v1")
        let career = RaceCareer(store: store, defaults: defaults)
        XCTAssertNil(career.record(trackID: 0, mode: .circuit))
        XCTAssertEqual(career.save.coins, 64)
        let backup = defaults.data(forKey: "com.yunxin.drift.career.v1.corrupt-backup")
        XCTAssertEqual(backup, defaults.data(forKey: "com.yunxin.drift.career.v1"))
        let result = RaceResult(id: UUID(), trackID: 0, mode: .circuit, completed: true, time: 85,
                                position: 1, driftScore: 0, cleanLaps: 2)
        XCTAssertGreaterThan(career.settle(result), 0)
        XCTAssertEqual(defaults.data(forKey: "com.yunxin.drift.career.v1.corrupt-backup"), backup)
    }

    func testInvalidMasteryValueIsRejected() throws {
        let corrupt: [String: Any] = ["records": ["0.0": ["bestTime": 85, "bestScore": 0,
                                                         "completions": 1, "wins": 0, "stars": 4]], "paidRaces": []]
        defaults.set(try JSONSerialization.data(withJSONObject: corrupt), forKey: "com.yunxin.drift.career.v1")
        XCTAssertNil(RaceCareer(store: store, defaults: defaults).record(trackID: 0, mode: .circuit))
        XCTAssertNotNil(defaults.data(forKey: "com.yunxin.drift.career.v1.corrupt-backup"))
    }

    func testNextGoalAlwaysPointsSomewhereUsefulFromFirstLaunchToFullSweep() {
        let career = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(career.nextCircuit, RaceCareerGoal(kind: .circuit(1), current: 0, target: 3))
        XCTAssertEqual(career.nextGoal.kind, .circuit(1))
        XCTAssertEqual(career.nextCar?.kind, .car(1))
        XCTAssertEqual(career.nextCar?.missing, 100)
        XCTAssertNil(career.affordableCar)

        store.save(SaveData(coins: 230))
        XCTAssertEqual(career.affordableCar, 2)
        XCTAssertEqual(career.nextGoal, RaceCareerGoal(kind: .car(1), current: 230, target: 100))
        XCTAssertTrue(career.nextGoal.isReady)
        XCTAssertEqual(career.nextUpgrade?.kind, .upgrade(.magnet))

        for track in RaceTrack.catalog {
            for mode in RaceMode.events {
                let result = RaceResult(id: UUID(), trackID: track.id, mode: mode, completed: true, time: 80, position: 1,
                                        driftScore: track.driftStars[2], cleanLaps: 2,
                                        checkpoint: mode == .checkpoint ? .init(passed: RaceSimulation.checkpointCount, precision: 6) : nil)
                XCTAssertGreaterThan(career.settle(result), 0)
            }
        }
        store.save(SaveData(coins: 0, unlocked: Array(VehicleSkin.catalog.indices), upgrades: UpgradeState(steer: 3, magnet: 3, revive: 3)))
        XCTAssertNil(career.nextCircuit)
        XCTAssertNil(career.nextCar)
        XCTAssertNil(career.nextUpgrade)
        XCTAssertNil(career.nextEvent)
        XCTAssertEqual(career.nextGoal.kind, .complete)
        XCTAssertEqual(career.nextGoal.progress, 1)
    }

    func testOnlyCompletedTasksWinsAndNewStarsPayOnce() {
        let career = RaceCareer(store: store, defaults: defaults)
        func finish(_ place: Int, elite: Bool = false, skills: [RaceSkill: Int] = [:]) -> RaceResult {
            RaceResult(id: UUID(), trackID: 0, mode: .circuit, completed: true, time: 90,
                       position: place, driftScore: 0, cleanLaps: 0, skills: skills, elite: elite,
                       missionStep: career.missionStep(trackID: 0, mode: .circuit))
        }
        XCTAssertEqual(career.settle(finish(1, elite: true)), 0)
        XCTAssertFalse(career.canRaceElite(trackID: 0))
        let first = finish(4)
        XCTAssertEqual(first.mission, .finish)
        XCTAssertEqual(career.settle(first), 110 + 75)
        let miss = finish(4, skills: [.nearMiss: 5_000, .overtake: 5_000])
        XCTAssertEqual(miss.mission, .podium)
        XCTAssertEqual(career.settle(miss), 0)
        let victory = finish(1)
        XCTAssertEqual(victory.mission, .corners)
        XCTAssertEqual(victory.missionReward, 0)
        XCTAssertEqual(career.settle(victory), 180 + 150)
        XCTAssertTrue(career.canRaceElite(trackID: 0))
        let rematch = finish(1, elite: true)
        XCTAssertEqual(rematch.winReward, 330)
        XCTAssertEqual(career.settle(rematch), 330 + rematch.missionReward)
        XCTAssertEqual(career.settle(rematch), 0)
        let loaded = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(loaded.eliteWins(trackID: 0), 1)
        XCTAssertEqual(loaded.totalStars, 3)
        XCTAssertEqual(loaded.settle(rematch), 0)
        XCTAssertEqual(loaded.eliteWins(trackID: 0), 1)
        XCTAssertFalse(loaded.canRaceElite(trackID: 1))
    }

    func testNewStarWithoutMissionOrWinSavesProgressButPaysNothing() {
        let career = RaceCareer(store: store, defaults: defaults)
        let idle = RaceResult(id: UUID(), trackID: 0, mode: .drift, completed: true, time: 90, position: 1,
                              driftScore: 0, cleanLaps: 0)
        XCTAssertEqual(career.settle(idle), 0)
        let lines = RaceObjectives.driftThresholds(trackID: 0)
        let miss = RaceResult(id: UUID(), trackID: 0, mode: .drift, completed: true, time: 90, position: 1,
                              driftScore: lines[0], cleanLaps: 0, missionStep: career.missionStep(trackID: 0, mode: .drift))
        XCTAssertEqual(miss.mission, .score(lines[1]))
        XCTAssertEqual(career.settle(miss), 0)
        XCTAssertEqual(career.save.coins, 0)
        XCTAssertEqual(RaceCareer(store: store, defaults: defaults).totalStars, 1)
    }

    func testNoRewardsForUnfinishedEventsAndPractice() {
        let career = RaceCareer(store: store, defaults: defaults)
        for mode in RaceMode.allCases {
            let failed = RaceResult(id: UUID(), trackID: 0, mode: mode, completed: mode == .free, time: 40,
                                    position: 1, driftScore: 99_000, cleanLaps: 1, skills: [.cleanCorner: 6])
            XCTAssertEqual(failed.reward, 0)
            XCTAssertEqual(career.settle(failed), 0)
            XCTAssertNil(career.record(trackID: 0, mode: mode))
        }
        XCTAssertEqual(career.save.coins, 0)
        XCTAssertEqual(career.totalStars, 0)
    }

    func testUpdatedHandlingKeepsRulesSevenDriftBestsAndUnlocksAfterReplay() throws {
        var records = [String: [String: Any]]()
        for track in RaceTrack.catalog {
            records["\(track.id).1"] = ["bestTime": 90, "bestScore": track.driftStars[2], "completions": 1, "wins": 0, "rules": 7]
        }
        defaults.set(try JSONSerialization.data(withJSONObject: ["records": records, "paidRaces": []]), forKey: "com.yunxin.drift.career.v1")
        let career = RaceCareer(store: store, defaults: defaults)
        for track in RaceTrack.catalog {
            XCTAssertEqual(career.stars(trackID: track.id, mode: .drift), 3)
            XCTAssertEqual(career.currentBest(trackID: track.id, mode: .drift)?.bestScore, track.driftStars[2])
        }
        let replay = RaceResult(id: UUID(), trackID: 0, mode: .drift, completed: true, time: 90,
                                position: 1, driftScore: 0, cleanLaps: 0, missionStep: 1)
        XCTAssertEqual(career.settle(replay), 0)
        let loaded = RaceCareer(store: store, defaults: defaults)
        XCTAssertEqual(loaded.totalStars, RaceTrack.catalog.count * 3)
        XCTAssertTrue(loaded.isUnlocked(trackID: 3))
        XCTAssertEqual(loaded.currentBest(trackID: 0, mode: .drift)?.bestScore, RaceTrack.catalog[0].driftStars[2])
    }

    func testRulesSixDriftScoresWithoutStarsKeepTheirLinesAndLapTimesStillCount() throws {
        let lines = [[2_000, 3_600, 8_000], [5_000, 8_500, 20_000], [3_500, 6_500, 13_000], [1_400, 2_400, 4_400], [5_000, 8_500, 22_000]]
        var records = [String: [String: Any]]()
        for track in RaceTrack.catalog {
            records["\(track.id).1"] = ["bestTime": 90, "bestScore": lines[track.id][2], "completions": 1, "wins": 0, "rules": 6]
            records["\(track.id).0"] = ["bestTime": 101, "bestScore": 0, "completions": 1, "wins": 1, "stars": 3, "rules": 6]
        }
        let data = try JSONSerialization.data(withJSONObject: ["records": records, "paidRaces": []] as [String: Any])
        defaults.set(data, forKey: "com.yunxin.drift.career.v1")
        let career = RaceCareer(store: store, defaults: defaults)
        for track in RaceTrack.catalog {
            XCTAssertEqual(career.stars(trackID: track.id, mode: .drift), 3)
            XCTAssertNil(career.currentBest(trackID: track.id, mode: .drift))
            XCTAssertEqual(career.currentBest(trackID: track.id, mode: .circuit)?.bestTime, 101)
        }
    }
}
