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
        try await waitForRaceLoad(controller)
        XCTAssertEqual(controller.screen, .race)
        skipIntro(controller)
        let race = try XCTUnwrap(controller.race)
        XCTAssertEqual(race.mission, .finish)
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
        try await waitForRaceLoad(controller)
        XCTAssertEqual(controller.screen, .race)
        XCTAssertFalse(controller.didSetRecord)
        XCTAssertEqual(controller.race?.mission, .podium)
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
        XCTAssertEqual(controller.selectedMission, .podium)
        XCTAssertEqual(controller.career.save.coins, coins)
        XCTAssertNotNil(try button("menu.garage", in: controller.view))
    }

    func testDriftLessonShowsTheThreeStarRunWithoutChangingCareer() async throws {
        let game = try makeController("DriftLesson", coins: 1_000)
        XCTAssertTrue(game.career.chooseCar(4))
        XCTAssertTrue(game.career.upgrade(.steer))
        let save = game.career.save
        let mission = game.career.missionStep(trackID: 0, mode: .drift)
        let hints = game.preferences.stringArray(forKey: "race.hints.v2")
        game.loadViewIfNeeded()
        game.view.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        game.view.layoutIfNeeded()
        try button("menu.driftLesson", in: game.view).sendActions(for: .touchUpInside)
        try await waitForRaceLoad(game)
        XCTAssertEqual(game.screen, .race)
        skipIntro(game)
        let race = try XCTUnwrap(game.race)
        XCTAssertEqual(race.track.id, 0)
        XCTAssertEqual(race.mode, .drift)
        XCTAssertEqual(race.player.vehicleID, 0)
        XCTAssertEqual(race.upgrades, UpgradeState())
        let controls = game.controls
        let cues = [740: "Brake before turning", 768: "Drift right", 778: "Countersteer left"]
        for frame in 0...844 {
            if frame == 765 { controls.set(.brake, pressed: true) }
            let input = game.advanceRace(race, dt: 1.0 / 60)
            if frame < 180 {
                XCTAssertFalse([RaceControls.Action.left, .right, .brake, .drift].contains(where: controls.isLessonLit))
            }
            if let cue = cues[frame] {
                XCTAssertEqual(label("lesson.cue", in: game.hud)?.text, L10n.text(cue))
                XCTAssertEqual(controls.isLessonLit(.brake), frame == 740)
                XCTAssertEqual(controls.isLessonLit(.drift), frame == 768)
                XCTAssertEqual(controls.isLessonLit(.right), frame == 768)
                XCTAssertEqual(controls.isLessonLit(.left), frame == 778)
                XCTAssertEqual(controls.isLessonLit(.brake), input.brake > 0)
                XCTAssertEqual(controls.isLessonLit(.drift), input.drift)
                XCTAssertEqual(controls.isLessonLit(.left), input.steering > 0)
                XCTAssertEqual(controls.isLessonLit(.right), input.steering < 0)
            }
            if frame == 768 {
                let time = race.elapsed
                game.sceneWillResignActive()
                XCTAssertEqual(game.screen, .pause)
                XCTAssertFalse(controls.isLessonLit(.right))
                XCTAssertFalse(controls.isLessonLit(.drift))
                game.advanceFrame(dt: 0.05, timestamp: CACurrentMediaTime())
                XCTAssertEqual(race.elapsed, time)
                try button("pause.resume", in: game.view).sendActions(for: .touchUpInside)
            }
        }
        XCTAssertEqual(Int(race.driftScore), 1_934)
        let speed = try button("lesson.speed", in: game.hud)
        XCTAssertEqual(speed.accessibilityValue, "1×")
        speed.sendActions(for: .touchUpInside)
        let before = race.elapsed
        for _ in 0..<20 { _ = game.advanceRace(race, dt: 0.05) }
        XCTAssertEqual(race.elapsed - before, 0.5, accuracy: 0.001)
        speed.sendActions(for: .touchUpInside)
        for _ in 0..<1_900 where game.flow == .live { _ = game.advanceRace(race, dt: 0.05) }
        let result = try XCTUnwrap(race.result)
        XCTAssertEqual(result.driftScore, 14_367)
        XCTAssertEqual(RaceObjectives.stars(for: result), 3)
        XCTAssertEqual(race.collisionCount, 0)
        playOutro(game)
        XCTAssertEqual(game.screen, .result)
        XCTAssertEqual(game.reward, 0)
        XCTAssertFalse(game.didSetRecord)
        XCTAssertEqual(game.career.save, save)
        XCTAssertNil(game.career.record(trackID: 0, mode: .drift))
        XCTAssertEqual(game.career.missionStep(trackID: 0, mode: .drift), mission)
        XCTAssertEqual(game.preferences.stringArray(forKey: "race.hints.v2"), hints)
        XCTAssertFalse(game.preferences.bool(forKey: "race.guideSeen"))
        try button("lesson.practice", in: game.view).sendActions(for: .touchUpInside)
        try await waitForRaceLoad(game)
        XCTAssertEqual(game.screen, .race)
        skipIntro(game)
        let practice = try XCTUnwrap(game.race)
        XCTAssertFalse(practice === race)
        XCTAssertEqual(practice.mode, .drift)
        XCTAssertEqual(practice.track.id, 0)
        XCTAssertEqual(practice.player.vehicleID, save.skin)
        XCTAssertEqual(practice.upgrades, save.upgrades)
        XCTAssertNil(label("lesson.cue", in: game.hud))
        controls.set(.left, pressed: true)
        XCTAssertGreaterThan(controls.input.steering, 0)
        game.leaveRace()
    }

    func testGuidedLessonWaitsForCorrectInputsAndFinishesWithoutRewards() async throws {
        let game = try makeController("GuidedLesson", coins: 800)
        let save = game.career.save
        let hints = game.preferences.stringArray(forKey: "race.hints.v2")
        game.loadViewIfNeeded()
        game.view.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        game.view.layoutIfNeeded()
        game.startDriftLesson()
        try await waitForRaceLoad(game)
        skipIntro(game)
        let race = try XCTUnwrap(game.race)
        let controls = game.controls
        let keys: [RaceControls.Action] = [.left, .right, .brake, .drift]
        let camera = try XCTUnwrap(game.world.root.children.compactMap { $0 as? PerspectiveCamera }.first)
        try button("lesson.follow", in: game.hud).sendActions(for: .touchUpInside)
        XCTAssertTrue(game.isGuidedLesson)
        var first = true, braked = false, drifted = false, countered = false
        let tick = 1.0 / 60
        for _ in 0..<6_000 where game.flow == .live {
            if !game.waitingForLessonInput {
                if first { game.advanceFrame(dt: 0.05, timestamp: CACurrentMediaTime()) }
                else { game.advanceRace(race, dt: 0.05) }
                continue
            }
            let target = keys.filter { controls.isLessonLit($0) }
            guard !target.isEmpty else { return XCTFail("Waiting without a highlighted button") }
            let prompt = try XCTUnwrap(label("lesson.wait", in: game.hud))
            XCTAssertFalse(prompt.isHidden)
            XCTAssertEqual(prompt.text, L10n.text(target.count == 2 ? "Paused · Press both together" : "Paused · Press the lit button"))
            let time = race.elapsed, player = race.player, score = race.driftScore
            let eye = camera.position, view = camera.orientation.vector
            func assertFrozen() {
                for _ in 0..<6 { game.advanceFrame(dt: 0.05, timestamp: CACurrentMediaTime()) }
                XCTAssertTrue(game.waitingForLessonInput)
                XCTAssertEqual(keys.filter { controls.isLessonLit($0) }, target)
                XCTAssertEqual(race.elapsed, time)
                XCTAssertEqual(race.player.position, player.position)
                XCTAssertEqual(race.player.velocity, player.velocity)
                XCTAssertEqual(race.driftScore, score)
                XCTAssertEqual(camera.position, eye)
                XCTAssertEqual(camera.orientation.vector, view)
            }
            if first {
                XCTAssertEqual(target, [.right])
                XCTAssertEqual(label("lesson.cue", in: game.hud)?.text, L10n.text("Press RIGHT"))
                XCTAssertGreaterThan(player.speed, 0)
                controls.set(.left, pressed: true)
                assertFrozen()
                controls.set(.left, pressed: false)
                first = false
            }
            if !drifted, target == [.right, .drift] {
                XCTAssertEqual(label("lesson.cue", in: game.hud)?.text, L10n.text("RIGHT + DRIFT"))
                controls.set(.right, pressed: true)
                assertFrozen()
                game.sceneWillResignActive()
                XCTAssertEqual(game.screen, .pause)
                try button("pause.resume", in: game.view).sendActions(for: .touchUpInside)
                controls.set(.drift, pressed: true)
                assertFrozen()
                controls.set(.drift, pressed: false)
                drifted = true
            }
            if target.contains(.brake) { braked = true }
            if target.contains(.left), player.slip < -0.05 { countered = true }
            for action in target { controls.set(action, pressed: true) }
            let input = game.advanceRace(race, dt: 0.05)
            for action in target { controls.set(action, pressed: false) }
            guard !game.waitingForLessonInput else { return XCTFail("Correct input did not release the lesson: \(target)") }
            XCTAssertEqual(race.elapsed - time, tick, accuracy: 0.0001)
            XCTAssertFalse(keys.contains(where: controls.isLessonLit))
            XCTAssertTrue(prompt.isHidden)
            XCTAssertEqual(input.steering > 0, target.contains(.left))
            XCTAssertEqual(input.steering < 0, target.contains(.right))
            XCTAssertEqual(input.brake > 0, target.contains(.brake))
            XCTAssertEqual(input.drift, target.contains(.drift))
        }
        XCTAssertFalse(first)
        XCTAssertTrue(braked)
        XCTAssertTrue(drifted)
        XCTAssertTrue(countered)
        let result = try XCTUnwrap(race.result)
        XCTAssertEqual(result.driftScore, 14_367)
        XCTAssertEqual(RaceObjectives.stars(for: result), 3)
        XCTAssertEqual(race.collisionCount, 0)
        playOutro(game)
        XCTAssertEqual(game.screen, .result)
        XCTAssertEqual(game.reward, 0)
        XCTAssertFalse(game.didSetRecord)
        XCTAssertEqual(game.career.save, save)
        XCTAssertNil(game.career.record(trackID: 0, mode: .drift))
        XCTAssertEqual(game.preferences.stringArray(forKey: "race.hints.v2"), hints)
    }

    func testGuidedLessonReplayAndSwitchToDemoRestoreDriving() async throws {
        let game = try makeController("GuidedReplay")
        game.loadViewIfNeeded()
        game.view.frame = CGRect(x: 0, y: 0, width: 667, height: 375)
        game.view.layoutIfNeeded()
        game.changeSteering {
            $0.method = .slider
            $0.leftHanded = true
        }
        game.setAutomaticThrottle(false)
        let setup = game.controls.setup
        game.startDriftLesson()
        try await waitForRaceLoad(game)
        skipIntro(game)
        try button("lesson.follow", in: game.hud).sendActions(for: .touchUpInside)
        for attempt in 0...1 {
            let race = try XCTUnwrap(game.race)
            XCTAssertTrue(game.isGuidedLesson)
            XCTAssertFalse(game.waitingForLessonInput)
            for _ in 0..<800 where !game.waitingForLessonInput { game.advanceRace(race, dt: 0.05) }
            XCTAssertTrue(game.waitingForLessonInput)
            let time = race.elapsed
            if attempt == 0 {
                try button("lesson.speed", in: game.hud).sendActions(for: .touchUpInside)
                game.advanceRace(race, dt: 0.05)
                XCTAssertEqual(race.elapsed, time)
                game.pauseRace()
                try button("lesson.replay", in: game.view).sendActions(for: .touchUpInside)
                try await waitForRaceLoad(game)
                skipIntro(game)
                XCTAssertFalse(game.race === race)
                XCTAssertEqual(try button("lesson.speed", in: game.hud).accessibilityValue, "0.5×")
            } else {
                try button("lesson.follow", in: game.hud).sendActions(for: .touchUpInside)
                XCTAssertFalse(game.isGuidedLesson)
                XCTAssertFalse(game.waitingForLessonInput)
                game.advanceRace(race, dt: 0.05)
                XCTAssertEqual(race.elapsed - time, 1.0 / 60, accuracy: 0.001)
                let resumed = race.elapsed
                for _ in 0..<20 { game.advanceRace(race, dt: 0.05) }
                XCTAssertEqual(race.elapsed - resumed, 0.5, accuracy: 0.001)
                try button("lesson.follow", in: game.hud).sendActions(for: .touchUpInside)
                for _ in 0..<800 where !game.waitingForLessonInput { game.advanceRace(race, dt: 0.05) }
                XCTAssertTrue(game.waitingForLessonInput)
            }
        }
        game.pauseRace()
        try button("lesson.exit", in: game.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(game.screen, .home)
        XCTAssertFalse(game.isGuidedLesson)
        XCTAssertFalse(game.waitingForLessonInput)
        XCTAssertEqual(game.controls.setup, setup)
        XCTAssertFalse(game.controls.automaticThrottle)
        game.controls.set(.gas, pressed: true)
        XCTAssertEqual(game.controls.input.throttle, 1)
    }

    func testHalfSpeedLessonKeepsTheCameraAtTheSameDistance() async throws {
        let game = try makeController("LessonCamera")
        game.loadViewIfNeeded()
        game.view.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        game.view.layoutIfNeeded()
        let camera = try XCTUnwrap(game.world.root.children.compactMap { $0 as? PerspectiveCamera }.first)
        var distances = [Double]()
        for rate in [1, 2] {
            game.startDriftLesson()
            try await waitForRaceLoad(game)
            skipIntro(game)
            let race = try XCTUnwrap(game.race)
            for _ in 0..<480 { game.advanceRace(race, dt: 1.0 / 60) }
            if rate == 2 { try button("lesson.speed", in: game.hud).sendActions(for: .touchUpInside) }
            game.world.resetChase()
            for frame in 1...(70 * rate) {
                game.advanceFrame(dt: 1.0 / 60, timestamp: Double(frame) / 60)
            }
            XCTAssertEqual(race.elapsed, 370.0 / 60, accuracy: 0.001)
            let offset = SIMD2(Double(camera.position.x), Double(camera.position.z)) - race.player.position
            distances.append(simd_length(offset))
            game.leaveRace()
        }
        XCTAssertGreaterThan(distances[0], 6)
        XCTAssertEqual(distances[0], distances[1], accuracy: 0.05)
    }

    func testLeavingDriftLessonRestoresControlsAndSelection() async throws {
        let game = try makeController("LessonExit")
        game.selectedMode = .checkpoint
        game.selectedTrack = 2
        game.loadViewIfNeeded()
        game.view.frame = CGRect(x: 0, y: 0, width: 667, height: 375)
        game.view.layoutIfNeeded()
        game.changeSteering {
            $0.method = .slider
            $0.leftHanded = true
            $0.feel = .sharp
        }
        game.setAutomaticThrottle(false)
        let setup = game.controls.setup
        try button("menu.driftLesson", in: game.view).sendActions(for: .touchUpInside)
        try await waitForRaceLoad(game)
        skipIntro(game)
        let first = try XCTUnwrap(game.race)
        XCTAssertEqual(game.controls.setup.method, .buttons)
        XCTAssertTrue(game.controls.automaticThrottle)
        XCTAssertTrue(game.controls.setup.leftHanded)
        XCTAssertEqual(RaceSteeringSetup(store: game.preferences), setup)
        XCTAssertFalse(game.preferences.bool(forKey: "race.autoThrottle"))
        game.advanceFrame(dt: 0.05, timestamp: CACurrentMediaTime())
        try button("lesson.speed", in: game.hud).sendActions(for: .touchUpInside)
        game.pauseRace()
        try button("lesson.replay", in: game.view).sendActions(for: .touchUpInside)
        try await waitForRaceLoad(game)
        skipIntro(game)
        let replay = try XCTUnwrap(game.race)
        XCTAssertFalse(replay === first)
        XCTAssertEqual(replay.countdown, 3)
        XCTAssertEqual(try button("lesson.speed", in: game.hud).accessibilityValue, "0.5×")
        game.pauseRace()
        try button("lesson.exit", in: game.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(game.screen, .home)
        XCTAssertNil(game.race)
        XCTAssertNil(label("lesson.cue", in: game.hud))
        XCTAssertEqual(game.selectedMode, .checkpoint)
        XCTAssertEqual(game.selectedTrack, 2)
        XCTAssertEqual(game.controls.setup, setup)
        XCTAssertFalse(game.controls.automaticThrottle)
        XCTAssertEqual(RaceSteeringSetup(store: game.preferences), setup)
        XCTAssertFalse(game.preferences.bool(forKey: "race.autoThrottle"))
        game.controls.set(.gas, pressed: true)
        XCTAssertEqual(game.controls.input.throttle, 1)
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
        controller.setAutomaticThrottle(false)
        controller.showDrivingGuide(startsRace: false)
        let nitro = try XCTUnwrap(label("guide.step.2", in: controller.view))
        XCTAssertEqual(nitro.text, L10n.text("Drift to refill. Hold GAS and NITRO together on straights."))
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
            XCTAssertEqual(result.reward, 0)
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
                                                cleanLaps: 1,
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
        XCTAssertEqual(controller.hud.rescueButton.accessibilityLabel, L10n.text("Reset car (%@s)", "−5"))
        let elapsed = race.elapsed
        controller.hud.rescueButton.sendActions(for: .touchUpInside)
        XCTAssertFalse(race.needsRescue)
        XCTAssertFalse(race.touchingWall)
        XCTAssertGreaterThanOrEqual(race.elapsed, elapsed + 5)
        controller.hud.update(race)
        XCTAssertTrue(controller.hud.rescueButton.isHidden)
    }

    func testDriftChainDoesNotAnnounceAStarOrCompletedMissionBeforeBanking() throws {
        let controller = try makeController("DriftBank")
        controller.loadViewIfNeeded()
        controller.selectedMode = .drift
        controller.startRace()
        skipIntro(controller)
        let race = try XCTUnwrap(controller.race)
        let target = RaceObjectives.driftThresholds(trackID: race.track.id)[0]
        XCTAssertEqual(race.mission, .score(target))
        for _ in 0..<5_600 {
            if Int(race.driftScore) >= target { break }
            let car = race.player
            let bend = (0..<8).contains { abs(race.track.curvature(at: car.lastAlong + Double($0) * 5 - 5)) > 1.0 / 220 }
            let demand = flatOutInput(race).steering
            let turn = abs(demand) > 0.2 ? (demand > 0 ? 1.0 : -1.0) * RaceControls.touchSteeringScale(for: car.speed) : 0
            race.step(1.0 / 60, input: RaceInput(steering: turn, throttle: 1, drift: bend && car.speed > 15))
        }
        let banked = Int(max(0, race.driftScore - race.chainScore))
        XCTAssertGreaterThanOrEqual(Int(race.driftScore), target)
        XCTAssertLessThan(banked, target)
        controller.hud.update(race)
        let score = try XCTUnwrap(controller.hud.subviews.first { $0.accessibilityIdentifier == "race.checkpoints" } as? RaceReadout)
        let status = try XCTUnwrap(controller.hud.subviews.first { $0.accessibilityIdentifier == "race.missionStatus" })
        XCTAssertEqual(score.text, RaceUI.grouped(banked))
        XCTAssertEqual(score.accessibilityLabel, L10n.text("DRIFT %ld / %ld", banked, target))
        XCTAssertEqual(status.accessibilityLabel, L10n.text("Bank your drift"))
        controller.pauseRace()
        let paused = try XCTUnwrap(label("pause.driftScore", in: controller.menu))
        XCTAssertEqual(paused.text, score.text)
        XCTAssertEqual(paused.accessibilityLabel, L10n.text("DRIFT %ld", banked))
    }

    func testCheckpointRescueWarnsAndWaitsForConfirmationFromBothButtons() throws {
        let controller = try makeController("CheckpointRescue")
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 667, height: 375)
        controller.view.layoutIfNeeded()
        controller.selectedMode = .checkpoint
        controller.startRace()
        skipIntro(controller)
        let race = try XCTUnwrap(controller.race)
        for _ in 0..<360 { race.step(1.0 / 60, input: RaceInput()) }
        controller.hud.update(race)
        let rescue = controller.hud.rescueButton
        XCTAssertFalse(rescue.isHidden)
        XCTAssertEqual(rescue.accessibilityLabel, L10n.text("Reset car (%@s)", "−5"))
        for _ in 0..<600 where race.checkpointTimeRemaining > 5 { race.step(0.1, input: RaceInput()) }
        controller.hud.update(race)
        let remaining = race.checkpointTimeRemaining
        XCTAssertGreaterThan(remaining, 0)
        XCTAssertLessThanOrEqual(remaining, 5)
        XCTAssertEqual(rescue.accessibilityLabel, L10n.text("Reset ends run"))
        rescue.sendActions(for: .touchUpInside)
        XCTAssertEqual(race.phase, .paused)
        try button("dialog.cancel", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.screen, .pause)
        XCTAssertEqual(race.checkpointTimeRemaining, remaining)
        let reset = try button("pause.reset", in: controller.view)
        XCTAssertEqual(reset.accessibilityLabel, rescue.accessibilityLabel)
        reset.sendActions(for: .touchUpInside)
        XCTAssertNil(race.result)
        try button("dialog.confirm", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(race.result?.completed, false)
        XCTAssertEqual(race.checkpointTimeRemaining, 0)
    }

    func testRescueCostMatchesPartialDriftPenaltyAndFinalSecondsAreFree() {
        let race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
        let hud = RaceHUD(frame: CGRect(x: 0, y: 0, width: 631, height: 363), onPause: {}, onRescue: {})
        for _ in 0..<853 { race.step(0.1, input: RaceInput()) }
        hud.update(race)
        XCTAssertFalse(hud.rescueButton.isHidden)
        XCTAssertEqual(hud.rescueButton.accessibilityLabel, L10n.text("Reset car (%@s)", "−" + 2.7.formatted(.number)))
        race.pause()
        XCTAssertEqual(RaceResetPrompt(race).title, hud.rescueButton.accessibilityLabel)
        race.resume()
        for _ in 0..<27 { race.step(0.1, input: RaceInput()) }
        hud.update(race)
        XCTAssertEqual(hud.rescueButton.accessibilityLabel, L10n.text("Back on track"))
        XCTAssertEqual(race.resetCost, 0)
    }

    func testLaunchLessonReturnsAfterAMissedStartButNotAfterAPerfectStart() throws {
        let starts: [(Bool, RaceInput, RaceLaunch)] = [
            (false, RaceInput(), .clean),
            (false, RaceInput(nitro: true), .clean),
            (false, RaceInput(throttle: 1, nitro: true), .perfect),
            (true, RaceInput(throttle: 1, nitro: true, automaticThrottle: true), .perfect)
        ]
        for (automatic, input, expected) in starts {
            let suite = "RacingFlowTests.Launch.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            for attempt in 0..<3 {
                var tutorial = RaceTutorial(store: defaults)
                tutorial.startRace()
                let race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
                for _ in 0..<30 {
                    race.step(0.1, input: RaceInput())
                    tutorial.update(race, input: RaceInput(), automaticThrottle: automatic, dt: 0.1)
                }
                XCTAssertEqual(tutorial.current == .launch, attempt == 0 || (attempt == 1 && expected != .perfect))
                for _ in 0..<5 {
                    race.step(0.1, input: input)
                    tutorial.update(race, input: input, automaticThrottle: automatic, dt: 0.1)
                }
                XCTAssertEqual(race.launch, expected)
                XCTAssertNotEqual(tutorial.current, .launch)
            }
        }
    }

    func testManualNitroHintRequiresGasAndUpdatesWithThrottleSetting() throws {
        let controller = try makeController("NitroHint")
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 667, height: 375)
        controller.view.layoutIfNeeded()
        controller.setAutomaticThrottle(false)
        controller.startRace()
        skipIntro(controller)
        let race = try XCTUnwrap(controller.race)
        let start = CACurrentMediaTime()
        for tick in 1...6 { controller.advanceFrame(dt: 1.0 / 30, timestamp: start + Double(tick) / 30) }
        XCTAssertEqual(race.phase, .countdown)
        XCTAssertEqual(controller.hud.hint.shown, L10n.text("Hold GAS, press NITRO on green"))
        XCTAssertFalse(controller.hud.hint.frame.intersects(controller.hud.lights.frame))
        controller.setAutomaticThrottle(true)
        controller.hud.update(race)
        XCTAssertEqual(controller.hud.hint.shown, L10n.text("Press NITRO as the lights go green"))
        controller.setAutomaticThrottle(false)
        for _ in 0..<181 { race.step(1.0 / 60, input: RaceInput()) }
        controller.hud.tutorial = .nitro
        controller.hud.update(race)
        XCTAssertEqual(controller.hud.hint.shown, L10n.text("Hold GAS and NITRO together"))
        controller.setAutomaticThrottle(true)
        controller.hud.update(race)
        XCTAssertEqual(controller.hud.hint.shown, L10n.text("Straight ahead: hold NITRO"))
    }

    func testCircuitRescuePenaltyAppearsOnceInsideTheTotalTime() throws {
        let controller = try makeController("CircuitPenalty")
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(x: 0, y: 0, width: 667, height: 375)
        controller.view.layoutIfNeeded()
        controller.startRace()
        skipIntro(controller)
        let race = try XCTUnwrap(controller.race)
        for _ in 0..<360 { race.step(1.0 / 60, input: RaceInput()) }
        controller.hud.update(race)
        XCTAssertEqual(controller.hud.rescueButton.accessibilityLabel, L10n.text("Reset car (%@s)", "+5"))
        controller.hud.rescueButton.sendActions(for: .touchUpInside)
        XCTAssertEqual(race.penalty, 5)
        RaceAutopilot.drive(race)
        let result = try XCTUnwrap(race.result)
        playOutro(controller)
        let penalty = try XCTUnwrap(label("result.penalty", in: controller.menu))
        let total = try XCTUnwrap(label("result.time", in: controller.menu))
        XCTAssertEqual(penalty.text, L10n.text("Time (incl. +%@s)", "5"))
        XCTAssertEqual(total.text, RaceUI.time(result.time))
        XCTAssertFalse(penalty.frame.intersects(total.frame))
        XCTAssertLessThanOrEqual(penalty.intrinsicContentSize.width * penalty.minimumScaleFactor, penalty.bounds.width)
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
        controller.rebuildMenu()
        try button("dialog.confirm", in: controller.view).sendActions(for: .touchUpInside)
        XCTAssertEqual(controller.career.save.coins, 50)
        XCTAssertEqual(controller.career.save.skin, 3)
        XCTAssertFalse(try button("garage.equip", in: controller.view).isEnabled)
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

    private func waitForRaceLoad(_ controller: RacingGameViewController) async throws {
        let deadline = ContinuousClock.now + .seconds(90)
        while controller.screen == .loading && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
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
