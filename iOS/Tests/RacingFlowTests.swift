import XCTest
import RealityKit
import UIKit
@testable import YunxinDrift

@MainActor final class RacingFlowTests: XCTestCase {
    func testMenuToRaceResultPaysOnceThenReplayAndGarageWork() async throws {
        let suite = "RacingFlowTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SaveStore(defaults: defaults)
        store.save(SaveData(best: 951, coins: 64))
        let controller = RacingGameViewController(career: RaceCareer(store: store, defaults: defaults), preferences: defaults)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        controller.view.layoutIfNeeded()
        try button("menu.race", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .events)
        try button("event.start", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .guide)
        try button("guide.continue", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .loading)
        await settleOnMain()
        XCTAssertEqual(controller.screen, .race)
        skipIntro(controller)
        let race = try XCTUnwrap(controller.race)
        RaceAutopilot.drive(race)
        XCTAssertEqual(race.phase, .finished)
        playOutro(controller)
        XCTAssertEqual(controller.screen, .result)
        XCTAssertTrue(controller.didSetRecord)
        XCTAssertGreaterThan(controller.career.save.coins, 64)
        let coins = controller.career.save.coins
        controller.rebuildMenu()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(controller.career.save.coins, coins)
        XCTAssertEqual(controller.career.save.best, 951)
        try button("result.retry", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .loading)
        await settleOnMain()
        XCTAssertEqual(controller.screen, .race)
        XCTAssertFalse(controller.didSetRecord)
        skipIntro(controller)
        controller.controls.set(.left, pressed: true)
        controller.pauseRace()
        XCTAssertEqual(controller.screen, .pause)
        XCTAssertEqual(controller.controls.input.steering, 0)
        let elapsed = try XCTUnwrap(controller.race?.elapsed)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(controller.race?.elapsed, elapsed)
        try button("pause.resume", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .race)
        controller.leaveRace()
        XCTAssertEqual(controller.screen, .home)
        XCTAssertEqual(controller.career.save.coins, coins)
        XCTAssertNotNil(try button("menu.garage", in: controller.view))
    }

    #if DEBUG
    func testHomeTitleBonusRequiresFiveTapsWithinTwoSeconds() throws {
        let suite = "RacingFlowTests.Bonus.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SaveStore(defaults: defaults)
        store.save(SaveData(coins: 20, skin: 0, unlocked: [0]))
        let controller = RacingGameViewController(career: RaceCareer(store: store, defaults: defaults))
        for tap in 0..<4 { controller.recordTitleTap(at: Double(tap) * 0.2) }
        XCTAssertEqual(controller.career.save.coins, 20)
        controller.recordTitleTap(at: 0.8)
        XCTAssertEqual(controller.career.save.coins, 5_020)
        XCTAssertEqual(controller.career.save.unlocked, Array(VehicleSkin.catalog.indices))
        for tap in 0..<4 { controller.recordTitleTap(at: 3 + Double(tap) * 0.6) }
        XCTAssertEqual(controller.career.save.coins, 5_020)
    }
    #endif

    func testSceneResignActivePausesAndReleasesControls() throws {
        let suite = "RacingFlowTests.ScenePause.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "race.guideSeen")
        let controller = RacingGameViewController(career: RaceCareer(store: SaveStore(defaults: defaults), defaults: defaults), preferences: defaults)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        controller.view.layoutIfNeeded()
        try button("menu.race", in: controller.view).sendActions(for: .touchUpInside)
        try button("event.start", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .loading)
        waitForRaceLoad()
        XCTAssertEqual(controller.screen, .race)
        guard case .intro = controller.flow else { return XCTFail("The race must open on the intro shot") }
        XCTAssertEqual(controller.race?.countdown, 3)
        controller.controls.set(.left, pressed: true)
        controller.sceneWillResignActive()
        XCTAssertEqual(controller.screen, .pause)
        XCTAssertEqual(controller.controls.input.steering, 0)
        XCTAssertEqual(controller.race?.phase, .paused)
    }

    func testGuideBackPreservesEventAndOnlyContinueMarksItSeen() throws {
        let suite = "RacingFlowTests.Guide.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = RacingGameViewController(career: RaceCareer(store: SaveStore(defaults: defaults), defaults: defaults), preferences: defaults)
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 667, height: 375)
        controller.view.layoutIfNeeded()
        controller.selectedTrack = 2
        controller.navigate(.events)
        try button("event.start", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .events)
        XCTAssertNil(controller.race)
        XCTAssertEqual(controller.selectedTrack, 0)

        controller.selectedMode = .drift
        controller.navigate(.events)
        try button("event.start", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .guide)
        XCTAssertNil(controller.race)
        try button("menu.back", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .events)
        XCTAssertEqual(controller.selectedTrack, 0)
        XCTAssertEqual(controller.selectedMode, .drift)
        XCTAssertFalse(defaults.bool(forKey: "race.guideSeen"))
        controller.showDrivingGuide(startsRace: false)
        try button("guide.continue", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertTrue(defaults.bool(forKey: "race.guideSeen"))
        XCTAssertEqual(controller.screen, .events)
        XCTAssertNil(controller.race)
    }

    func testResultNextEventAndGarageKeepEarnedCoins() throws {
        for destination in ["result.next", "result.home"] {
            let suite = "RacingFlowTests.ResultRoute.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let controller = RacingGameViewController(career: RaceCareer(store: SaveStore(defaults: defaults), defaults: defaults), preferences: defaults)
            controller.loadViewIfNeeded()
            controller.view.frame = CGRect(x: 0, y: 0, width: 667, height: 375)
            controller.view.layoutIfNeeded()
            controller.selectedTrack = 1
            controller.selectedMode = .drift
            controller.startRace()
            let race = try XCTUnwrap(controller.race)
            skipIntro(controller)
            for _ in 0..<940 { race.step(0.1, input: RaceInput()) }
            playOutro(controller)
            XCTAssertEqual(controller.screen, .result)
            let result = try XCTUnwrap(race.result)
            XCTAssertEqual(RaceObjectives.stars(for: result), 0)
            XCTAssertEqual(result.reward, result.coinsCollected)
            XCTAssertEqual(controller.reward, result.reward)
            let paidCoins = controller.career.save.coins
            XCTAssertEqual(paidCoins, result.reward)
            XCTAssertEqual(label("result.status", in: controller.menu)?.text, L10n.text("Below the standard"))
            XCTAssertEqual(label("result.shortfall", in: controller.menu)?.text, L10n.text("NEED %ld MORE POINTS FOR ONE STAR", RaceObjectives.shortfall(for: result) ?? -1))
            try button(destination, in: controller.view).sendActions(for: .touchUpInside)
            XCTAssertEqual(controller.screen, destination == "result.next" ? .events : .garage)
            XCTAssertNil(controller.race)
            XCTAssertEqual(controller.career.save.coins, paidCoins)
            if destination == "result.next" {
                XCTAssertEqual(controller.selectedTrack, 1)
                XCTAssertEqual(controller.selectedMode, RaceMode(rawValue: 2))
            }
        }
    }

    func testCheckpointEventFinishesPaysAndAdvancesFromTheResult() throws {
        let mode = try XCTUnwrap(RaceMode(rawValue: 2))
        let suite = "RacingFlowTests.Checkpoint.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "race.guideSeen")
        let controller = RacingGameViewController(career: RaceCareer(store: SaveStore(defaults: defaults), defaults: defaults), preferences: defaults)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        controller.view.layoutIfNeeded()
        try button("menu.race", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertThrowsError(try button("event.mode.4", in: controller.view))
        try button("event.mode.\(mode.rawValue)", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.selectedMode, mode)
        try button("event.start", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .loading)
        waitForRaceLoad()
        let race = try XCTUnwrap(controller.race)
        XCTAssertEqual(race.mode, mode)
        skipIntro(controller)
        RaceAutopilot.drive(race)
        playOutro(controller)
        XCTAssertEqual(controller.screen, .result)
        XCTAssertEqual(race.result?.completed, true)
        XCTAssertNil(controller.titleCard)
        XCTAssertTrue(controller.didSetRecord)
        XCTAssertGreaterThan(controller.reward, 0)
        XCTAssertNotNil(controller.career.record(trackID: 0, mode: mode))
        controller.view.layoutIfNeeded()
        let timeLabel = try XCTUnwrap(label("result.time", in: controller.menu))
        XCTAssertEqual(timeLabel.text, RaceUI.time(race.elapsed))
        let timeWidth = (timeLabel.text as NSString?)?.size(withAttributes: [.font: timeLabel.font as Any]).width ?? 0
        XCTAssertLessThanOrEqual(timeWidth * timeLabel.minimumScaleFactor, timeLabel.bounds.width)
        let screenshot = UIGraphicsImageRenderer(bounds: controller.view.bounds).image { _ in
            controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: screenshot)
        attachment.name = "checkpoint-completed"
        attachment.lifetime = .keepAlways
        add(attachment)
        try button("result.next", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .events)
        XCTAssertEqual(controller.selectedTrack, controller.career.isUnlocked(trackID: 1) ? 1 : 0)
        XCTAssertEqual(controller.selectedMode, .circuit)
    }

    func testEveryCoinRowOnTheResultAddsUpToWhatWasPaid() throws {
        for mode in RaceMode.events {
            for completed in [true, false] {
                for position in [1, 4] {
                    for score in [0, 90_000] {
                        let controller = try makeController("Earnings")
                        let result = RaceResult(id: UUID(), trackID: 0, mode: mode, completed: completed, time: 88, position: position, driftScore: score,
                                                coinsCollected: 99, cleanLaps: 1,
                                                checkpoint: CheckpointSummary(passed: completed ? RaceSimulation.checkpointCount : 2, precision: 1), skills: [.overtake: 2])
                        let paid = controller.career.settle(result)
                        let rows = RaceResultScreen.earnings(result, paid: paid)
                        XCTAssertEqual(rows.reduce(0) { $0 + $1.coins }, paid, "\(mode) completed \(completed) position \(position) score \(score)")
                        XCTAssertTrue(rows.allSatisfy { $0.coins > 0 })
                    }
                }
            }
        }
    }

    func testRescueButtonUsesTheExistingResetAndDriftScoreShowsTheNextStar() throws {
        let suite = "RacingFlowTests.Rescue.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = RacingGameViewController(career: RaceCareer(store: SaveStore(defaults: defaults), defaults: defaults), preferences: defaults)
        controller.loadViewIfNeeded()
        controller.selectedMode = .drift
        controller.startRace()
        let race = try XCTUnwrap(controller.race)
        skipIntro(controller)
        controller.hud.update(race)
        let score = controller.hud.subviews.first { $0.accessibilityIdentifier == "race.checkpoints" }
        let line = RaceObjectives.driftThresholds(trackID: 0)[0]
        XCTAssertEqual(score?.accessibilityLabel, L10n.text("DRIFT %ld / %ld", 0, line))
        for _ in 0..<181 { race.step(1.0 / 60, input: RaceInput()) }
        XCTAssertFalse(race.needsRescue)
        for _ in 0..<160 { race.step(1.0 / 60, input: RaceInput(brake: 1)) }
        XCTAssertTrue(race.needsRescue)
        controller.hud.update(race)
        XCTAssertFalse(controller.hud.rescueButton.isHidden)
        XCTAssertEqual(controller.hud.rescueButton.accessibilityIdentifier, "race.rescue")
        let elapsed = race.elapsed
        controller.hud.rescueButton.sendActions(for: .touchUpInside)
        XCTAssertFalse(race.needsRescue)
        XCTAssertFalse(race.touchingWall)
        XCTAssertGreaterThanOrEqual(race.elapsed, elapsed + 5)
        controller.hud.update(race)
        XCTAssertTrue(controller.hud.rescueButton.isHidden)
    }

    func testStartTappedTwiceBuildsOneRaceAndIntroCanBeSkipped() throws {
        let controller = try makeController("DoubleStart")
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        controller.view.layoutIfNeeded()
        controller.preferences.set(true, forKey: "race.guideSeen")
        controller.navigate(.events)
        let start = try button("event.start", in: controller.view)
        start.sendActions(for: .touchUpInside)
        start.sendActions(for: .touchUpInside)
        waitForRaceLoad()
        let race = try XCTUnwrap(controller.race)
        waitForRaceLoad()
        XCTAssertTrue(controller.race === race)
        for _ in 0..<10 { controller.advanceFrame(dt: 1.0 / 60, timestamp: CACurrentMediaTime()) }
        XCTAssertEqual(race.countdown, 3, "The intro must not run the simulation")
        XCTAssertNotNil(controller.titleCard)
        controller.titleCard?.sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.flow, .live)
        XCTAssertEqual(controller.world.shot, .chase)
        controller.advanceFrame(dt: 1.0 / 60, timestamp: CACurrentMediaTime())
        XCTAssertLessThan(race.countdown, 3)
    }

    func testBuyingACarAsksFirstAndCancelKeepsTheCoins() throws {
        let controller = try makeController("Purchase", coins: 400)
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        controller.view.layoutIfNeeded()
        controller.openGarage()
        try button("garage.car.3", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.previewVehicle, 3)
        try button("garage.equip", in: controller.view).sendActions(for: .touchUpInside)
        try button("dialog.cancel", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.career.save.coins, 400)
        XCTAssertFalse(controller.career.save.unlocked.contains(3))
        try button("garage.equip", in: controller.view).sendActions(for: .touchUpInside)
        try button("dialog.confirm", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.career.save.coins, 50)
        XCTAssertEqual(controller.career.save.skin, 3)
        controller.navigate(.paint)
        try button("paint.9", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.career.paint(for: 3), 9)
        try button("paint.factory", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.career.paint(for: 3), RacePaint.factory(for: 3))
    }

    func testSettingsOpenedFromAPausedRaceReturnToIt() throws {
        let controller = try makeController("PausedSettings")
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        controller.view.layoutIfNeeded()
        controller.startRace()
        skipIntro(controller)
        controller.pauseRace()
        try button("pause.settings", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .settings)
        try button("settings.steering.1", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.controls.setup.method, .slider)
        try button("menu.back", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .pause)
        XCTAssertEqual(controller.race?.phase, .paused)
        try button("pause.leave", in: controller.view).sendActions(for: .touchUpInside)
        try button("dialog.confirm", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .home)
        XCTAssertNil(controller.race)
        controller.openSettings()
        try button("menu.back", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .home)
    }

    func testChangingTheControlsWhilePausedMovesTheGaugeAndTheHint() throws {
        let controller = try makeController("PausedLayout")
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        controller.view.layoutIfNeeded()
        controller.startRace()
        skipIntro(controller)
        let race = try XCTUnwrap(controller.race)
        for _ in 0..<300 where controller.hud.hint.shown != L10n.text("Hold a side to steer") {
            controller.advanceFrame(dt: 1.0 / 30, timestamp: CACurrentMediaTime() + race.elapsed)
        }
        XCTAssertEqual(controller.hud.hint.shown, L10n.text("Hold a side to steer"))
        for option in ["settings.autoThrottle", "settings.leftHanded", "settings.autoThrottle", "settings.leftHanded"] {
            controller.pauseRace()
            try button("pause.settings", in: controller.view).sendActions(for: .touchUpInside)
            let toggle = try XCTUnwrap(self.toggle(option, in: controller.menu))
            toggle.isOn.toggle()
            toggle.sendActions(for: .valueChanged)
            try button("menu.back", in: controller.view).sendActions(for: .touchUpInside)
            try button("pause.resume", in: controller.view).sendActions(for: .touchUpInside)
            XCTAssertEqual(controller.screen, .race)
            controller.view.layoutIfNeeded()
            controller.hud.update(race)
            let hud = controller.hud, panel = hud.panels[0]
            for action in [RaceControls.Action.left, .right, .gas, .brake, .drift, .nitro] {
                let pad = hud.anchor(action)
                XCTAssertFalse(pad.intersects(panel), "\(option) \(action) \(pad) \(panel)")
                if hud.hint.shown != nil { XCTAssertFalse(pad.intersects(hud.hint.frame), "\(option) \(action) \(pad) \(hud.hint.frame)") }
            }
            if hud.hint.shown != nil { XCTAssertFalse(panel.intersects(hud.hint.frame), option) }
            let steering = hud.anchor(.left).union(hud.anchor(.right))
            XCTAssertLessThan(steering.minY - panel.maxY, 24, option)
        }
    }

    func testEveryVisibleMenuButtonReceivesItsTaps() throws {
        for size in [CGSize(width: 667, height: 375), CGSize(width: 874, height: 402), CGSize(width: 1366, height: 1024)] {
            let controller = try makeController("Hittable", coins: 5_000)
            controller.loadViewIfNeeded()
            controller.view.frame = CGRect(origin: .zero, size: size)
            controller.view.layoutIfNeeded()
            for screen in [RacingGameViewController.Screen.home, .garage, .showcase, .paint, .upgrades, .events, .settings, .guide] {
                controller.navigate(screen)
                controller.view.layoutIfNeeded()
                let page = try XCTUnwrap(controller.page)
                func visit(_ view: UIView, inScroller: Bool) {
                    guard !view.isHidden, view.alpha > 0 else { return }
                    if let button = view as? UIButton, button.isEnabled, button.isUserInteractionEnabled {
                        let center = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: controller.view)
                        let name = "\(screen) \(button.accessibilityIdentifier ?? "?") at \(size)"
                        guard controller.view.bounds.contains(center) || !inScroller else { return }
                        XCTAssertTrue(controller.view.bounds.contains(button.convert(button.bounds, to: controller.view)) || inScroller, name)
                        XCTAssertTrue(controller.view.hitTest(center, with: nil) === button, name)
                        for (dx, dy) in [(0.0, -21.0), (0, 21), (-21, 0), (21, 0)] {
                            let edge = CGPoint(x: center.x + dx, y: center.y + dy)
                            guard controller.view.bounds.contains(edge) else { continue }
                            XCTAssertTrue(controller.view.hitTest(edge, with: nil) === button, "\(name) needs a 44 pt target")
                        }
                    }
                    view.subviews.forEach { visit($0, inScroller: inScroller || view is UIScrollView) }
                }
                visit(page, inScroller: false)
            }
        }
    }

    func testOpeningHoldsTheMenuBackUntilTheShowroomIsReady() throws {
        let suite = "RacingFlowTests.Opening.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = RacingGameViewController(career: RaceCareer(store: SaveStore(defaults: defaults), defaults: defaults), preferences: defaults, opens: true)
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        controller.view.layoutIfNeeded()
        XCTAssertNil(controller.page, "The menu must not show before the car")
        XCTAssertNil(controller.world.root.findEntity(named: "showroom.bay"))
        XCTAssertTrue(controller.view.subviews.last is RaceLaunchCover)
        for _ in 0..<4 {
            controller.advanceFrame(dt: 1.0 / 60, timestamp: CACurrentMediaTime())
            XCTAssertNil(controller.page)
        }
        XCTAssertNotNil(controller.world.root.findEntity(named: "showroom.bay"))
        controller.advanceFrame(dt: 1.0 / 60, timestamp: CACurrentMediaTime())
        XCTAssertTrue(controller.page is RaceHomeScreen)
        XCTAssertNoThrow(try button("menu.race", in: controller.view))
    }

    func testBlankPictureIsNotMistakenForARenderedScene() throws {
        func picture(_ color: UIColor, spot: UIColor? = nil) throws -> CGImage {
            try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 96, height: 44)).image { context in
                color.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 96, height: 44))
                spot?.setFill()
                if spot != nil { context.fill(CGRect(x: 40, y: 16, width: 24, height: 12)) }
            }.cgImage)
        }
        XCTAssertFalse(RacePicture.isDrawn(try picture(.black)))
        XCTAssertFalse(RacePicture.isDrawn(try picture(RaceUI.background)))
        XCTAssertTrue(RacePicture.isDrawn(try picture(.black, spot: .orange)))
    }

    func testEveryRaceAsksForANewSeedAndOpensAheadOfTheGrid() throws {
        let suite = "RacingFlowTests.Seed.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var asked = 0
        let controller = RacingGameViewController(career: RaceCareer(store: SaveStore(defaults: defaults), defaults: defaults), preferences: defaults,
                                                  raceSeed: { asked += 1; return UInt64(asked) })
        controller.loadViewIfNeeded()
        controller.world.reduceMotion = false
        for round in 1...2 {
            controller.startRace()
            XCTAssertEqual(asked, round)
            controller.advanceFrame(dt: 1.0 / 60, timestamp: CACurrentMediaTime())
            let race = try XCTUnwrap(controller.race)
            let camera = try XCTUnwrap(controller.world.root.children.compactMap { $0 as? PerspectiveCamera }.first)
            let away = SIMD2(Double(camera.position.x), Double(camera.position.z)) - race.player.position
            XCTAssertGreaterThan(simd_dot(away, race.player.forward), 15, "The intro must not fly through the cars from behind the grid")
        }
    }

    func testContinueStartsTheNextUnfinishedEvent() throws {
        let controller = try makeController("Continue")
        controller.preferences.set(true, forKey: "race.guideSeen")
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        controller.view.layoutIfNeeded()
        let goal = try XCTUnwrap(RaceMilestone.next(for: controller.career))
        XCTAssertEqual(goal, RaceMilestone(trackID: 0, mode: .circuit, stars: 0))
        controller.selectedMode = .checkpoint
        try button("menu.continue", in: controller.view).sendActions(for: .touchUpInside)
        waitForRaceLoad()
        XCTAssertEqual(controller.race?.mode, goal.mode)
        XCTAssertEqual(controller.race?.track.id, goal.trackID)
    }

    private func makeController(_ name: String, coins: Int = 0) throws -> RacingGameViewController {
        let suite = "RacingFlowTests.\(name).\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let store = SaveStore(defaults: defaults)
        store.save(SaveData(coins: coins))
        return RacingGameViewController(career: RaceCareer(store: store, defaults: defaults), preferences: defaults)
    }

    private func skipIntro(_ controller: RacingGameViewController) {
        controller.beginCountdown()
        XCTAssertEqual(controller.flow, .live)
    }

    private func playOutro(_ controller: RacingGameViewController) {
        let coins = controller.career.save.coins
        controller.advanceFrame(dt: 0, timestamp: CACurrentMediaTime())
        guard case .outro = controller.flow else { return XCTFail("The finish must play the outro") }
        XCTAssertEqual(controller.screen, .race)
        XCTAssertEqual(controller.career.save.coins, coins + controller.reward, "The reward is banked before the outro plays")
        for _ in 0..<80 where controller.screen == .race { controller.advanceFrame(dt: 0.05, timestamp: CACurrentMediaTime()) }
    }

    private func label(_ id: String, in view: UIView) -> UILabel? {
        if let label = view as? UILabel, label.accessibilityIdentifier == id { return label }
        for child in view.subviews { if let found = label(id, in: child) { return found } }
        return nil
    }

    private func toggle(_ id: String, in view: UIView) -> UISwitch? {
        if let match = view as? UISwitch, match.accessibilityIdentifier == id { return match }
        for child in view.subviews { if let found = toggle(id, in: child) { return found } }
        return nil
    }

    private func settleOnMain() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async { continuation.resume() }
        }
    }

    private func waitForRaceLoad() {
        let loaded = expectation(description: "race loaded")
        DispatchQueue.main.async { loaded.fulfill() }
        wait(for: [loaded], timeout: 90)
    }

    private func button(_ id: String, in view: UIView) throws -> UIButton {
        if view.accessibilityElementsHidden, view is RaceScreenView || view is RaceDialog { throw NSError(domain: "HiddenScreen", code: 2) }
        if let button = view as? UIButton, button.accessibilityIdentifier == id { return button }
        for child in view.subviews { if let found = try? button(id, in: child) { return found } }
        throw NSError(domain: "MissingButton", code: 1, userInfo: [NSLocalizedDescriptionKey: id])
    }
}
