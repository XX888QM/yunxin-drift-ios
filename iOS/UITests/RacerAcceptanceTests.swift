import XCTest

@MainActor final class RacerAcceptanceTests: XCTestCase {
    private let app = XCUIApplication()

    private func launch(chinese: Bool = false, firstRun: Bool = false,
                        unlockTracks: Bool = false, autopilot: String? = nil, seedCoins: Bool = false) {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        var args = ["-AppleLanguages", chinese ? "(zh-Hans)" : "(en)",
                    "-AppleLocale", chinese ? "zh_CN" : "en_US",
                    "-raceUITestProfile", "952F576F-CE2C-4789-A208-EE69EF68ABAC"]
        if !firstRun { args += ["-race.guideSeen", "YES"] }
        if unlockTracks { args += ["-unlockAllTracks", "YES"] }
        if let autopilot { args += ["-raceAutopilot", autopilot] }
        app.launchArguments = args + ["-raceUITestFresh", "YES"]
        if seedCoins { app.launchArguments += ["-raceUITestCoins", "1100"] }
        relaunch()
        app.launchArguments = args
    }

    private func relaunch() {
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["race.uitest"].waitForExistence(timeout: 15),
                      "The app must use an isolated test profile before any interaction")
        XCTAssertTrue(app.buttons["menu.race"].waitForExistence(timeout: 10))
    }

    func testGuidedDriftStopsUntilTheLitControlsArePressed() {
        launch(chinese: true, firstRun: true, seedCoins: true)
        let balance = coins()
        tap("menu.driftLesson")
        let follow = app.buttons["lesson.follow"]
        XCTAssertTrue(follow.waitForExistence(timeout: 30))
        capture("zh-lesson-follow-entry")
        tap("lesson.follow")
        let cue = app.staticTexts["lesson.cue"]
        let wait = app.staticTexts["lesson.wait"]
        XCTAssertTrue(wait.waitForExistence(timeout: 25))
        XCTAssertEqual(cue.label, "按右转")
        XCTAssertTrue(app.buttons["drive.right"].isSelected)
        capture("zh-lesson-follow-turn")
        let speed = app.staticTexts["race.speed"].label
        tap("drive.left")
        XCTAssertEqual(cue.label, "按右转")
        XCTAssertEqual(app.staticTexts["race.speed"].label, speed)
        tap("drive.right")
        XCTAssertTrue(cue.wait(for: \.label, toEqual: "右转＋漂移", timeout: 15))
        XCTAssertTrue(app.buttons["drive.right"].isSelected)
        XCTAssertTrue(app.buttons["drive.drift"].isSelected)
        capture("zh-lesson-follow-pair")
        tap("drive.drift")
        tap("drive.right")
        XCTAssertEqual(cue.label, "右转＋漂移")
        tap("race.pause")
        XCTAssertTrue(app.buttons["lesson.replay"].waitForExistence(timeout: 5))
        capture("zh-lesson-follow-pause")
        tap("pause.resume")
        XCTAssertTrue(wait.waitForExistence(timeout: 5))
        XCTAssertEqual(cue.label, "右转＋漂移")
        tap("lesson.follow")
        XCTAssertTrue(wait.waitForNonExistence(timeout: 5))
        tap("race.pause")
        tap("lesson.exit")
        XCTAssertTrue(app.buttons["menu.driftLesson"].waitForExistence(timeout: 10))
        XCTAssertEqual(coins(), balance)
    }

    func testChineseDriftLessonPlaysAndReturnsHome() {
        launch(chinese: true, firstRun: true, seedCoins: true)
        let balance = coins()
        capture("zh-lesson-home")
        tap("menu.driftLesson")
        let speed = app.buttons["lesson.speed"]
        XCTAssertTrue(speed.waitForExistence(timeout: 25))
        XCTAssertEqual(speed.value as? String, "1×")
        XCTAssertTrue(app.staticTexts["lesson.cue"].waitForExistence(timeout: 5))
        capture("zh-lesson-driving")
        tap("lesson.speed")
        XCTAssertEqual(speed.value as? String, "0.5×")
        let drift = app.descendants(matching: .any)["drive.drift"]
        XCTAssertTrue(drift.waitForExistence(timeout: 5))
        let deadline = Date().addingTimeInterval(24)
        while Date() < deadline && !drift.isSelected {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        capture("zh-lesson-action")
        XCTAssertTrue(app.staticTexts["race.checkpoints"].wait(for: \.label, toEqual: "漂移 1,934 / 2,700", timeout: 45))
        capture("zh-lesson-banked")
        tap("race.pause")
        XCTAssertTrue(app.buttons["lesson.replay"].waitForExistence(timeout: 5))
        capture("zh-lesson-pause")
        tap("lesson.exit")
        XCTAssertTrue(app.buttons["menu.driftLesson"].waitForExistence(timeout: 10))
        XCTAssertEqual(coins(), balance)
    }

    func testCompleteDriftLessonThenDriveTheCoast() {
        launch(chinese: true, firstRun: true, seedCoins: true)
        let balance = coins()
        tap("menu.driftLesson")
        XCTAssertTrue(app.buttons["lesson.speed"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["lesson.practice"].waitForExistence(timeout: 240))
        XCTAssertEqual(app.staticTexts["lesson.score"].label, "漂移 14,367")
        XCTAssertFalse(app.buttons["result.share"].exists)
        capture("zh-lesson-finish")
        tap("lesson.practice")
        XCTAssertTrue(app.buttons["drive.drift"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["lesson.speed"].exists)
        app.buttons["drive.left"].press(forDuration: 4)
        capture("zh-lesson-practice")
        tap("race.pause")
        tap("pause.leave")
        tap("dialog.confirm")
        XCTAssertTrue(app.buttons["menu.driftLesson"].waitForExistence(timeout: 10))
        XCTAssertEqual(coins(), balance)
    }

    func testWinUnlocksEliteAndShowsTheNextMission() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-raceUITestProfile", "952F576F-CE2C-4789-A208-EE69EF68ABAC", "-raceUITestFresh", "YES",
                               "-race.guideSeen", "YES", "-raceScreen", "result", "-raceMode", "0",
                               "-raceVehicle", "11", "-racePace", "0.88", "-raceSkip", "240"]
        app.launch()
        XCTAssertTrue(app.buttons["result.next"].waitForExistence(timeout: 30))
        XCTAssertEqual(app.staticTexts["result.missionStatus"].label, "任务完成")
        XCTAssertEqual(app.staticTexts["result.shortfall"].label, "已解锁本赛道的精英重赛")
        XCTAssertTrue(app.staticTexts["result.coins"].wait(for: \.label, toEqual: "+515", timeout: 3))
        XCTAssertTrue(app.buttons["result.share"].exists)
        capture("mission-win")
        tap("result.next")
        tap("event.mode.0")
        let elite = app.buttons["event.elite"]
        XCTAssertTrue(elite.isEnabled)
        tap("event.elite")
        XCTAssertTrue(elite.isSelected)
        XCTAssertTrue(app.staticTexts["event.mission"].label.contains("190"))
        capture("elite-mission")
        tap("event.start")
        XCTAssertTrue(app.staticTexts["race.elite"].waitForExistence(timeout: 20))
        capture("elite-race")
        tap("race.pause")
        XCTAssertTrue(app.staticTexts["pause.mission"].exists)
        capture("elite-pause")
        tap("pause.leave")
        tap("dialog.confirm")
        tap("menu.race")
        tap("event.mode.1")
        XCTAssertFalse(elite.exists)
        capture("drift-mission")
        tap("event.mode.0")
        XCTAssertFalse(elite.isSelected)
        tap("menu.back")
    }

    func testDriftResetShowsOnlyTheTimeAtRisk() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-raceUITestProfile", "952F576F-CE2C-4789-A208-EE69EF68ABAC", "-raceUITestFresh", "YES",
                               "-race.guideSeen", "YES", "-raceScreen", "pause", "-raceMode", "1",
                               "-racePilot", "idle", "-raceSkip", "86"]
        app.launch()
        let reset = app.buttons["pause.reset"]
        XCTAssertTrue(reset.waitForExistence(timeout: 25))
        XCTAssertTrue(app.staticTexts["00:07.00"].exists)
        XCTAssertEqual(reset.label, "Reset car (−2s)")
        capture("drift-seven-seconds")
        tap("pause.reset")
        tap("race.pause")
        XCTAssertEqual(reset.label, "Back on track")
        tap("pause.leave")
        tap("dialog.confirm")
        XCTAssertTrue(app.buttons["menu.race"].waitForExistence(timeout: 10))
    }

    func testTimedOutCircuitReturnsToGarageWithoutFinishShare() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-raceUITestProfile", "952F576F-CE2C-4789-A208-EE69EF68ABAC", "-raceUITestFresh", "YES",
                               "-race.guideSeen", "YES", "-raceScreen", "result", "-raceMode", "0",
                               "-racePilot", "idle", "-raceSkip", "240"]
        app.launch()
        XCTAssertTrue(app.buttons["result.home"].waitForExistence(timeout: 25))
        XCTAssertEqual(app.staticTexts["result.status"].label, "时间耗尽")
        XCTAssertTrue(app.staticTexts["result.coins"].wait(for: \.label, toEqual: "+0", timeout: 3))
        capture("circuit-timeout")
        XCTAssertFalse(app.buttons["result.share"].exists)
        tap("result.home")
        XCTAssertTrue(app.buttons["garage.equip"].waitForExistence(timeout: 10))
        tap("menu.back")
        XCTAssertTrue(app.buttons["menu.race"].waitForExistence(timeout: 10))
    }

    func testFirstFreeDrivePreservesCircuitSelection() {
        launch(chinese: true, firstRun: true, unlockTracks: true)
        tap("menu.freedrive")
        XCTAssertEqual(app.buttons["guide.continue"].label, "开始驾驶")
        capture("zh-first-drive-guide")
        tap("guide.continue")
        XCTAssertTrue(app.buttons["drive.drift"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["race.condition"].exists)
        capture("zh-free-drive")
        tap("race.pause")
        XCTAssertEqual(app.buttons["pause.reset"].label, "回到赛道")
        tap("pause.leave")
        tap("menu.race")
        let circuit = app.buttons["event.mode.0"]
        XCTAssertEqual(circuit.label, "圈速竞赛")
        XCTAssertTrue(circuit.isSelected)
        XCTAssertEqual(app.buttons["event.track.0"].value as? String, "已选择")

        tap("event.track.1")
        tap("menu.back")
        tap("menu.freedrive")
        tap("race.pause")
        tap("pause.restart")
        tap("race.pause")
        XCTAssertEqual(app.buttons["pause.reset"].label, "回到赛道")
        tap("pause.leave")
        tap("menu.race")
        XCTAssertTrue(circuit.isSelected)
        XCTAssertEqual(app.buttons["event.track.1"].value as? String, "已选择")
        tap("menu.back")
    }

    func testShowroomPreviewsEveryCarWithoutBuying() {
        launch(chinese: true)
        XCTAssertEqual(coins(), 0)
        tap("menu.garage")
        let categories = [[0, 1], [2, 3, 4, 9, 10, 11], [5, 6, 14], [7, 8, 12, 13]]
        let tabs = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "garage.type."))
        XCTAssertEqual(tabs.count, categories.count + 1)
        for (index, cars) in categories.enumerated() {
            tabs.element(boundBy: index + 1).tap()
            for id in cars {
                let identifier = "garage.car.\(id)"
                tap(identifier)
                let title = app.buttons[identifier].label
                XCTAssertFalse(title.isEmpty)
                XCTAssertEqual(app.staticTexts["garage.name"].label, title, "Preview name for vehicle \(id)")
                XCTAssertEqual(app.buttons["garage.equip"].isEnabled, id != 0)
                capture("zh-showroom-\(id)")
            }
        }
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.76, dy: 0.43))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.47, dy: 0.43))
        start.press(forDuration: 0.1, thenDragTo: end)
        capture("zh-showroom-orbit")
        tap("garage.equip")
        XCTAssertTrue(app.staticTexts["金币不足"].waitForExistence(timeout: 3))
        XCTAssertEqual(coins(), 0)
        tap("menu.back")
        tap("menu.garage")
        XCTAssertFalse(app.buttons["garage.equip"].isEnabled)
        XCTAssertEqual(app.buttons["garage.car.0"].value as? String, "已装备")
        tap("menu.back")
    }

    func testInspectLockedCarAndReturnToPreview() {
        launch(chinese: true)
        tap("menu.garage")
        let balance = coins()
        XCTAssertEqual(balance, 0)
        tap("garage.car.3")
        let preview = app.buttons["garage.car.3"]
        let equipped = app.buttons["garage.car.0"]
        XCTAssertEqual(preview.value as? String, "350 金币")
        XCTAssertEqual(equipped.value as? String, "已装备")
        tap("garage.inspect")
        let reset = app.buttons["showcase.reset"]
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        XCTAssertEqual(reset.value as? String, "100%")
        XCTAssertFalse(app.buttons["garage.equip"].exists)
        capture("zh-inspect-3")

        let studio = app.descendants(matching: .any)["race.uitest"]
        let start = studio.coordinate(withNormalizedOffset: CGVector(dx: 0.73, dy: 0.48))
        let end = studio.coordinate(withNormalizedOffset: CGVector(dx: 0.40, dy: 0.55))
        start.press(forDuration: 0.1, thenDragTo: end)
        studio.pinch(withScale: 1.5, velocity: 1.0)
        let zoom = (reset.value as? String)?.filter(\.isNumber) ?? ""
        XCTAssertGreaterThan(Int(zoom) ?? 0, 100)
        capture("zh-inspect-3-detail")
        tap("showcase.reset")
        XCTAssertEqual(reset.value as? String, "100%")
        capture("zh-inspect-3-reset")
        tap("showcase.back")

        XCTAssertTrue(app.buttons["garage.inspect"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["garage.equip"].label, "解锁 · 350 金币")
        XCTAssertEqual(app.staticTexts["garage.name"].label, preview.label)
        XCTAssertEqual(preview.value as? String, "350 金币")
        XCTAssertEqual(equipped.value as? String, "已装备")
        XCTAssertEqual(coins(), balance)
        tap("menu.back")
        XCTAssertTrue(app.buttons["menu.race"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["home.car"].label, "云鑫 S7 轿车")
    }

    func testEnglishCompletePlayableFlow() {
        launch(unlockTracks: true, seedCoins: true)
        XCTAssertEqual(coins(), 1_100)
        tap("menu.garage")
        tap("garage.car.3")
        buyPreviewedCar(price: 350)
        capture("01-garage")
        tap("menu.back")
        tap("menu.upgrades")
        let upgrade = app.buttons["upgrade.0"]
        XCTAssertTrue(upgrade.isEnabled)
        let coinsBeforeUpgrade = coins()
        XCTAssertEqual(coinsBeforeUpgrade, 750)
        XCTAssertEqual(Int(upgrade.label.filter(\.isNumber)), 150)
        tap("upgrade.0")
        XCTAssertTrue(app.staticTexts["Upgrade installed"].waitForExistence(timeout: 3))
        XCTAssertEqual(coins(), coinsBeforeUpgrade - 150)
        capture("02-upgrades")
        tap("menu.back")
        tap("menu.settings")
        let auto = app.switches["settings.autoThrottle"]
        if auto.value as? String != "1" { auto.tap() }
        capture("03-settings")
        tap("menu.help")
        XCTAssertTrue(app.textViews["game.information"].waitForExistence(timeout: 5))
        capture("04-help")
        app.buttons["Done"].tap()
        tap("menu.privacy")
        XCTAssertTrue(app.textViews["game.information"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        tap("menu.back")
        tap("menu.race")
        capture("05-events")
        tap("event.start")
        app.buttons["drive.right"].press(forDuration: 4)
        app.buttons["drive.drift"].press(forDuration: 0.7)
        app.buttons["drive.nitro"].press(forDuration: 1)
        capture("06-coast-driving")
        app.buttons["drive.brake"].press(forDuration: 1.5)
        tap("race.pause")
        capture("07-pause")
        tap("pause.resume")
        XCUIApplication(bundleIdentifier: "com.apple.Preferences").activate()
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5))
        app.activate()
        XCTAssertTrue(app.buttons["pause.resume"].waitForExistence(timeout: 5))
        tap("pause.reset")
        tap("race.pause")
        tap("pause.restart")
        tap("race.pause")
        tap("pause.leave")
        tap("dialog.cancel")
        XCTAssertTrue(app.buttons["pause.resume"].exists)
        tap("pause.leave")
        tap("dialog.confirm")
        tap("menu.settings")
        if auto.value as? String != "0" { auto.tap() }
        tap("menu.back")
        tap("menu.race")
        tap("event.track.1")
        tap("event.mode.1")
        tap("event.start")
        XCTAssertTrue(app.buttons["drive.gas"].waitForExistence(timeout: 5))
        capture("08-alpine-manual")
        XCTAssertTrue(app.buttons["result.share"].waitForExistence(timeout: 150))
        capture("09-result")
        tap("result.share")
        let close = app.buttons.matching(NSPredicate(format: "label IN %@", ["Close", "关闭", "Cancel", "取消"])).firstMatch
        capture("10-share")
        if close.waitForExistence(timeout: 3) {
            close.tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.5)).tap()
        }
        XCTAssertTrue(app.buttons["result.retry"].waitForExistence(timeout: 5))
        tap("result.retry")
        tap("race.pause")
        tap("pause.leave")
        tap("dialog.confirm")
        tap("menu.race")
        tap("event.track.2")
        tap("event.start")
        capture("11-midnight")
        tap("race.pause")
        tap("pause.leave")
        tap("dialog.confirm")
        XCTAssertTrue(app.buttons["menu.race"].waitForExistence(timeout: 5))
        let balanceAfterEvents = coins()
        app.terminate()
        relaunch()
        XCTAssertEqual(coins(), balanceAfterEvents)
        tap("menu.upgrades")
        XCTAssertEqual(app.buttons["upgrade.0"].label, "Handling, Upgrade · 400")
        tap("menu.back")
        tap("menu.garage")
        XCTAssertEqual(app.buttons["garage.equip"].label, "Equipped")
        XCTAssertEqual(app.staticTexts["garage.name"].label, "Obsidian R")
        tap("menu.back")
        capture("12-home")
    }

    func testChineseMenusAndRace() {
        launch(chinese: true)
        capture("zh-home")
        tap("menu.garage")
        capture("zh-garage")
        tap("menu.back")
        tap("menu.upgrades")
        capture("zh-upgrades")
        tap("menu.back")
        tap("menu.race")
        capture("zh-events")
        XCTAssertFalse(app.buttons["event.elite"].isEnabled)
        XCTAssertEqual(app.buttons["event.track.1"].value as? String, "未解锁")
        tap("event.track.1")
        XCTAssertEqual(app.buttons["event.track.0"].value as? String, "已选择")
        tap("event.start")
        app.buttons["drive.brake"].press(forDuration: 4)
        capture("zh-race")
        tap("race.pause")
        capture("zh-pause")
        tap("pause.leave")
        tap("dialog.cancel")
        tap("pause.leave")
        tap("dialog.confirm")
        XCTAssertTrue(app.buttons["menu.race"].waitForExistence(timeout: 5))
    }

    func testHomeTitleBonusUnlocksGarage() {
        launch()
        let title = app.descendants(matching: .any)["menu.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), app.debugDescription)
        let before = coins()
        title.tap(withNumberOfTaps: 5, numberOfTouches: 1)
        XCTAssertTrue(app.staticTexts["🎉 All cars unlocked! +5000 coins"].waitForExistence(timeout: 3))
        XCTAssertEqual(coins(), before + 5000)
        tap("menu.garage")
        XCTAssertEqual(app.buttons["garage.car.6"].value as? String, "Owned")
    }

    func testSecondBodyInGarageAndRace() {
        launch()
        let title = app.descendants(matching: .any)["menu.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap(withNumberOfTaps: 5, numberOfTouches: 1)
        tap("menu.garage")
        tap("garage.car.3")
        Thread.sleep(forTimeInterval: 2)
        capture("second-body-garage")
        if app.buttons["garage.equip"].isEnabled { tap("garage.equip") }
        tap("menu.back")
        tap("menu.race")
        tap("event.start")
        app.buttons["drive.brake"].press(forDuration: 4)
        capture("second-body-race")
        tap("race.pause")
        tap("pause.leave")
        tap("dialog.confirm")
    }

    func testBackgroundingRaceShowsPauseMenu() {
        launch()
        tap("menu.race")
        tap("event.start")
        XCTAssertTrue(app.buttons["drive.drift"].waitForExistence(timeout: 5))
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.activate()
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5))
        app.activate()
        XCTAssertTrue(app.buttons["pause.resume"].waitForExistence(timeout: 5))
        tap("pause.resume")
        tap("race.pause")
        tap("pause.leave")
        tap("dialog.confirm")
        XCTAssertTrue(app.buttons["menu.race"].waitForExistence(timeout: 5))
    }

    func testSteeringButtonsFollowTheirScreenDirections() {
        launch()
        tap("menu.settings")
        let automaticThrottle = app.switches["settings.autoThrottle"]
        if automaticThrottle.value as? String != "1" { automaticThrottle.tap() }
        tap("menu.back")
        tap("menu.race")
        tap("event.start")
        app.buttons["drive.left"].press(forDuration: 4)
        capture("steer-left")
        tap("race.pause")
        tap("pause.reset")
        app.buttons["drive.right"].press(forDuration: 4)
        capture("steer-right")
        tap("race.pause")
        tap("pause.leave")
        tap("dialog.confirm")
    }
    func testCheckpointRushTimesOutAndCanRestartOrLeave() {
        launch()
        tap("menu.settings")
        let automatic = app.switches["settings.autoThrottle"]
        if automatic.value as? String != "0" { automatic.tap() }
        tap("menu.back")
        tap("menu.race")
        let checkpoint = app.buttons["event.mode.2"]
        XCTAssertTrue(checkpoint.waitForExistence(timeout: 4))
        checkpoint.tap()
        tap("event.track.0")
        XCTAssertTrue(app.staticTexts["event.objectives"].exists)
        capture("checkpoint-event-selection")
        tap("event.start")
        XCTAssertTrue(app.staticTexts["race.checkpoints"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["race.clock"].waitForExistence(timeout: 8))
        app.buttons["drive.gas"].press(forDuration: 4.4)
        capture("checkpoint-driving")
        tap("race.pause")
        tap("pause.resume")
        let result = app.buttons["result.retry"]
        XCTAssertTrue(result.waitForExistence(timeout: 46))
        XCTAssertEqual(app.staticTexts["result.status"].label, "Out of time")
        XCTAssertTrue(app.staticTexts["result.hero"].label.hasPrefix("GATES"))
        XCTAssertTrue(app.staticTexts["result.shortfall"].exists)
        capture("checkpoint-timeout")
        tap("result.retry")
        XCTAssertTrue(app.staticTexts["race.checkpoints"].waitForExistence(timeout: 5))
        tap("race.pause")
        tap("pause.leave")
        tap("dialog.cancel")
        XCTAssertTrue(app.buttons["pause.resume"].exists)
        tap("pause.leave")
        tap("dialog.confirm")
        XCTAssertTrue(app.buttons["menu.race"].waitForExistence(timeout: 5))
    }

    func testChineseCheckpointRushStartsAndReturns() {
        launch(chinese: true, unlockTracks: true)
        tap("menu.race")
        let checkpoint = app.buttons["event.mode.2"]
        XCTAssertTrue(checkpoint.waitForExistence(timeout: 5))
        checkpoint.tap()
        tap("event.track.2")
        capture("zh-checkpoint-selection")
        tap("event.start")
        XCTAssertTrue(app.staticTexts["race.checkpoints"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["race.clock"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["race.checkpoints"].label.hasPrefix("检查门"))
        capture("zh-checkpoint-driving")
        tap("race.pause")
        tap("pause.leave")
        tap("dialog.confirm")
        XCTAssertTrue(app.buttons["menu.race"].waitForExistence(timeout: 5))
    }

    func testNitroOnTrackRaisesSpeedAndCanReturnToMenu() {
        launch()
        tap("menu.settings")
        let automatic = app.switches["settings.autoThrottle"]
        if automatic.value as? String != "1" { automatic.tap() }
        tap("menu.back")
        tap("menu.race")
        tap("event.track.0")
        tap("event.mode.1")
        tap("event.start")
        let speed = app.staticTexts["race.speed"]
        let moving = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label MATCHES %@", "[2-9][0-9]|[1-9][0-9]{2,}"), object: speed)
        XCTAssertEqual(XCTWaiter.wait(for: [moving], timeout: 10), .completed)
        let before = Int(speed.label) ?? -1
        app.buttons["drive.nitro"].press(forDuration: 1.7)
        XCTAssertGreaterThan(Int(speed.label) ?? -1, before + 12)
        capture("nitro-released")
        tap("race.pause")
        tap("pause.leave")
        tap("dialog.confirm")
        XCTAssertTrue(app.buttons["menu.race"].waitForExistence(timeout: 5))
    }

    func testSteeringAwayFromWallRestoresDriving() throws {
        launch()
        tap("menu.settings")
        let automatic = app.switches["settings.autoThrottle"]
        if automatic.value as? String != "1" { automatic.tap() }
        tap("menu.back")
        tap("menu.garage")
        tap("garage.car.0")
        if app.buttons["garage.equip"].isEnabled { tap("garage.equip") }
        tap("menu.back")
        tap("menu.race")
        tap("event.track.0")
        tap("event.mode.1")
        tap("event.start")
        app.buttons["drive.left"].press(forDuration: 8)
        let condition = Int(app.staticTexts["race.condition"].label.filter(\.isNumber)) ?? 100
        let contactSpeed = try XCTUnwrap(Int(app.staticTexts["race.speed"].label))
        XCTAssertLessThan(condition, 100, "The test must hit the wall through real driving input")
        capture("wall-contact-before-countersteer")
        app.buttons["drive.right"].press(forDuration: 0.75)
        let speed = Int(app.staticTexts["race.speed"].label) ?? -1
        capture("wall-escaped-after-countersteer")
        XCTAssertGreaterThan(speed, max(20, contactSpeed), "Countersteering must restore forward acceleration")
        XCTAssertEqual(Int(app.staticTexts["race.condition"].label.filter(\.isNumber)), condition)
        tap("race.pause")
        tap("pause.leave")
        tap("dialog.confirm")
        XCTAssertTrue(app.buttons["menu.race"].waitForExistence(timeout: 5))
    }

    func testMasteryGuideAndEveryTrackScene() {
        launch(chinese: true, unlockTracks: true)
        XCTAssertTrue(app.staticTexts["career.progress"].waitForExistence(timeout: 10))
        tap("menu.race")
        XCTAssertTrue(app.staticTexts["event.objectives"].exists)
        tap("event.guide")
        capture("mastery-guide")
        tap("menu.back")
        XCTAssertTrue(app.buttons["event.start"].exists)
        tap("event.guide")
        tap("guide.continue")
        tap("event.mode.1")
        capture("mastery-event-objectives")
        for track in 0..<Self.trackCount {
            tap("event.track.\(track)")
            tap("event.start")
            app.buttons["drive.left"].press(forDuration: 4.5)
            capture("mastery-track-\(track)")
            tap("race.pause")
            tap("pause.leave")
            tap("dialog.confirm")
            tap("menu.race")
        }
        tap("menu.back")
        tap("menu.settings")
        tap("settings.guide")
        tap("menu.back")
        XCTAssertTrue(app.switches["settings.autoThrottle"].exists)
        tap("menu.back")
    }

    func testNewCoupeAndSUVInGarageAndRace() {
        launch()
        app.descendants(matching: .any)["menu.title"].tap(withNumberOfTaps: 5, numberOfTouches: 1)
        for id in [2, 5] {
            tap("menu.garage")
            tap("garage.car.\(id)")
            if app.buttons["garage.equip"].isEnabled { tap("garage.equip") }
            capture("new-car-\(id)-garage")
            tap("menu.back")
            tap("menu.race")
            tap("event.start")
            app.buttons["drive.brake"].press(forDuration: 4)
            capture("new-car-\(id)-race")
            tap("race.pause")
            tap("pause.leave")
            tap("dialog.confirm")
        }
    }

    func testRallyAndMuscleCanBeEquippedAndDriven() {
        launch(seedCoins: true)
        tap("menu.settings")
        let automatic = app.switches["settings.autoThrottle"]
        if automatic.value as? String != "1" { automatic.tap() }
        tap("menu.back")
        XCTAssertEqual(coins(), 1_100)
        for (id, name, price) in [(7, "Coastal Rally", 450), (8, "Ember Muscle", 650)] {
            tap("menu.garage")
            tap("garage.car.\(id)")
            XCTAssertEqual(app.staticTexts["garage.name"].label, name)
            buyPreviewedCar(price: price)
            capture("vehicle-\(id)-garage")
            tap("menu.back")
            tap("menu.race")
            tap("event.track.0")
            tap("event.mode.1")
            tap("event.start")
            let speed = app.staticTexts["race.speed"]
            let moving = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label MATCHES %@", "[2-9][0-9]|[1-9][0-9]{2,}"), object: speed)
            XCTAssertEqual(XCTWaiter.wait(for: [moving], timeout: 10), .completed)
            app.buttons["drive.left"].press(forDuration: 0.45)
            XCTAssertGreaterThan(Int(speed.label) ?? 0, 10)
            capture("vehicle-\(id)-race")
            tap("race.pause")
            tap("pause.leave")
            tap("dialog.confirm")
            XCTAssertTrue(app.buttons["menu.race"].waitForExistence(timeout: 5))
        }
        XCTAssertEqual(coins(), 0)
        app.terminate()
        relaunch()
        XCTAssertEqual(coins(), 0)
        tap("menu.garage")
        XCTAssertEqual(app.staticTexts["garage.name"].label, "Ember Muscle")
        XCTAssertEqual(app.buttons["garage.equip"].label, "Equipped")
        XCTAssertEqual(app.buttons["garage.car.7"].value as? String, "Owned")
        XCTAssertEqual(app.buttons["garage.car.8"].value as? String, "Equipped")
    }

    private func buyPreviewedCar(price: Int) {
        let purchase = app.buttons["garage.equip"]
        let before = coins()
        XCTAssertGreaterThanOrEqual(before, price)
        XCTAssertEqual(purchase.label, "Unlock · \(price) coins")
        XCTAssertTrue(purchase.isEnabled)
        tap("garage.equip")
        tap("dialog.cancel")
        XCTAssertEqual(coins(), before)
        tap("garage.equip")
        tap("dialog.confirm")
        XCTAssertEqual(purchase.label, "Equipped")
        XCTAssertEqual(coins(), before - price)
    }

    func testAutopilotRacesShowTheFieldAndReachAFinishingPosition() {
        launch(chinese: true, unlockTracks: true, autopilot: "0.88")
        for track in 0..<Self.trackCount {
            tap("menu.race")
            tap("event.track.\(track)")
            tap("event.mode.0")
            tap("event.start")
            XCTAssertTrue(app.buttons["drive.drift"].waitForExistence(timeout: 5))
            for second in [4, 9, 15, 22, 30, 40] {
                let shown = app.buttons["result.retry"].waitForExistence(timeout: Double(second == 4 ? 4 : 5))
                if shown { break }
                capture("autopilot-track\(track)-\(second)s")
            }
            XCTAssertTrue(app.buttons["result.retry"].waitForExistence(timeout: 120), "track \(track)")
            XCTAssertEqual(app.staticTexts["result.status"].exists, true)
            capture("autopilot-track\(track)-result")
            tap("result.home")
            tap("menu.back")
        }
    }

    func testAutopilotTourOfEveryCircuit() {
        launch(unlockTracks: true, autopilot: "0.9")
        tap("menu.race")
        for track in 0..<Self.trackCount {
            tap("event.track.\(track)")
            capture("tour-track\(track)-events")
            tap("event.mode.1")
            tap("event.start")
            XCTAssertTrue(app.buttons["drive.drift"].waitForExistence(timeout: 5))
            for second in [3, 10, 20, 32] {
                Thread.sleep(forTimeInterval: second == 3 ? 3 : 9)
                capture("tour-track\(track)-\(second)s")
            }
            tap("race.pause")
            tap("pause.leave")
            tap("dialog.confirm")
            tap("menu.race")
        }
    }

    private static let trackCount = 5

    private func tap(_ id: String) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: 15), id)
        if (id.hasPrefix("event.track.") || id.hasPrefix("garage.car.")), !button.isHittable {
            let strip = app.scrollViews[id.hasPrefix("event.track.") ? "event.tracks" : "garage.cars"]
            XCTAssertTrue(strip.exists, id)
            for _ in 0..<6 where !button.isHittable {
                if button.frame.minX > strip.frame.midX { strip.swipeLeft() } else { strip.swipeRight() }
                RunLoop.current.run(until: Date().addingTimeInterval(0.6))
            }
        }
        let deadline = Date().addingTimeInterval(10)
        while !(app.frame.width > app.frame.height && button.isHittable), Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTAssertGreaterThan(app.frame.width, app.frame.height, "The racing interface must remain in landscape")
        XCTAssertTrue(button.isHittable, id)
        button.tap()
        if id == "event.start" {
            XCTAssertTrue(app.buttons["race.pause"].waitForExistence(timeout: 15))
        }
    }

    private func coins() -> Int {
        let text = app.staticTexts["menu.coins"].label
        guard let amount = Int(text.filter(\.isNumber)) else {
            XCTFail("Unreadable balance: \(text)")
            return -1
        }
        return amount
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
