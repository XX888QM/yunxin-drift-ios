import AVFoundation
import CoreHaptics
import XCTest
@testable import YunxinDrift

@MainActor
final class RaceSoundTests: XCTestCase {
    func testSoundtrackRoutingAndBundledStereoLoops() throws {
        typealias Music = FeedbackController.Music
        for track in RaceTrack.catalog {
            let event: Music = track.theme == .city ? .raceB : .raceA
            XCTAssertEqual(Music.race(theme: track.theme, mode: .circuit), event)
            XCTAssertEqual(Music.race(theme: track.theme, mode: .checkpoint), event)
            XCTAssertEqual(Music.race(theme: track.theme, mode: .drift), .raceB)
        }
        XCTAssertEqual(Music.race(theme: RaceTrack.arena.theme, mode: .free), .raceB)
        for track in Music.allCases {
            let url = try XCTUnwrap(Bundle.main.url(forResource: track.rawValue, withExtension: "m4a"))
            let player = try AVAudioPlayer(contentsOf: url)
            XCTAssertEqual(player.numberOfChannels, 2)
            XCTAssertGreaterThan(player.duration, 60)
            let file = try AVAudioFile(forReading: url)
            XCTAssertEqual(file.processingFormat.sampleRate, 44_100)
            let pcm = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096))
            for position in [0, file.length - 4096] {
                file.framePosition = position
                try file.read(into: pcm)
                XCTAssertGreaterThan(pcm.frameLength, 0)
                let channel = try XCTUnwrap(pcm.floatChannelData)[0]
                let samples = UnsafeBufferPointer(start: channel, count: Int(pcm.frameLength))
                XCTAssertTrue(samples.contains { abs($0) > 0.015 }, "Silent loop edge in \(track.rawValue)")
            }
        }
    }

    func testEveryCueStartsAndEndsInSilenceWithoutClipping() throws {
        for cue in FeedbackController.Cue.allCases {
            let samples = try bundled(cue.rawValue)
            let peak = samples.map(abs).max() ?? 0
            XCTAssertGreaterThan(peak, 0.3, cue.rawValue)
            XCTAssertLessThan(peak, 0.95, cue.rawValue)
            XCTAssertLessThan(abs(samples[0]), 0.01, cue.rawValue)
            XCTAssertLessThan(samples.suffix(32).map(abs).max() ?? 1, 0.01, cue.rawValue)
            XCTAssertLessThan(abs(samples.reduce(0, +) / Float(samples.count)), 0.004, cue.rawValue)
        }
    }

    func testEveryLoopClosesWithoutASeam() throws {
        for loop in RaceLoop.allCases {
            guard let name = loop.sample else { continue }
            assertSeamless(try bundled(name)[...], name)
        }
        for voice in RaceEngineVoice.allCases {
            let samples = try bundled(voice.rawValue)
            XCTAssertEqual(samples.count, RaceEngineBank.totalFrames, voice.rawValue)
            for layer in 0..<RaceEngineBank.layers {
                for loaded in [true, false] {
                    let start = RaceEngineBank.offset(layer, loaded: loaded)
                    assertSeamless(samples[start..<start + RaceEngineBank.frames(layer)], "\(voice.rawValue) \(layer) \(loaded)")
                }
            }
        }
    }

    func testPreloadingDoesNotStartPlaybackAndEffectsSwitchStopsTheCar() {
        let controller = FeedbackController()
        controller.prepareRaceAudio(vehicleID: 8)
        controller.clearUnusedBuffers()
        controller.prepareRaceAudio()
        XCTAssertFalse(controller.isDriving)
        controller.effectsEnabled = false
        drive(controller, movingCar())
        XCTAssertFalse(controller.isDriving)
        controller.effectsEnabled = true
        drive(controller, movingCar())
        XCTAssertTrue(controller.isDriving)
        controller.effectsEnabled = false
        XCTAssertFalse(controller.isDriving)
        controller.setActive(false)
    }

    func testAudioWaitsForUserActionWhenSystemDoesNotAllowResume() async throws {
        let controller = FeedbackController()
        let car = movingCar()
        drive(controller, car)
        XCTAssertTrue(controller.isDriving)
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertFalse(controller.isDriving)
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.ended.rawValue, AVAudioSessionInterruptionOptionKey: UInt(0)])
        try await Task.sleep(for: .milliseconds(30))
        drive(controller, car)
        XCTAssertFalse(controller.isDriving)
        controller.playClick()
        drive(controller, car)
        XCTAssertTrue(controller.isDriving)
        controller.setActive(false)
    }

    func testRemovingHeadphonesKeepsTheSoundGoingInARaceAndInMenus() async throws {
        let controller = FeedbackController()
        controller.setMusic(.menu)
        for reason in [AVAudioSession.RouteChangeReason.oldDeviceUnavailable, .newDeviceAvailable, .oldDeviceUnavailable] {
            NotificationCenter.default.post(name: AVAudioSession.routeChangeNotification, object: nil, userInfo: [AVAudioSessionRouteChangeReasonKey: reason.rawValue])
            try await Task.sleep(for: .milliseconds(30))
            XCTAssertTrue(controller.isAudible)
        }
        drive(controller, movingCar())
        XCTAssertTrue(controller.isDriving)
        NotificationCenter.default.post(name: AVAudioSession.routeChangeNotification, object: nil, userInfo: [AVAudioSessionRouteChangeReasonKey: AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue])
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertTrue(controller.isDriving)
        controller.setActive(false)
    }

    func testAnyMenuTapOrSoundSwitchEndsTheSilenceAfterACall() async throws {
        let controller = FeedbackController()
        controller.setMusic(.menu)
        for wake in [{ controller.playClick() }, { controller.setActive(true) }, { controller.resumeAudioIfSuspended() }] {
            for (type, options) in [(AVAudioSession.InterruptionType.began, UInt(0)), (.ended, 0)] {
                NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [AVAudioSessionInterruptionTypeKey: type.rawValue, AVAudioSessionInterruptionOptionKey: options])
                try await Task.sleep(for: .milliseconds(30))
            }
            XCTAssertFalse(controller.isAudible)
            wake()
            XCTAssertTrue(controller.isAudible)
        }
        controller.setActive(false)
    }

    func testEveryEventAndCueCanBePlayedInOneFrame() {
        let controller = FeedbackController()
        XCTAssertNil(FeedbackController.Cue(rawValue: "coin"))
        controller.play([.gate, .crash, .record, .revive, .perfect(combo: 2), .perfect(combo: 5)] + RaceSkill.allCases.map(GameEvent.skill))
        XCTAssertNotNil(controller.lastPlayed[.gate])
        XCTAssertEqual(FeedbackController.haptic(for: .gate), .gate)
        XCTAssertEqual(FeedbackController.haptic(for: .purchase), .reward)
        XCTAssertEqual(FeedbackController.haptic(for: .unlock), .reward)
        for cue in FeedbackController.Cue.allCases { controller.play(cue) }
        drive(controller, movingCar())
        XCTAssertTrue(controller.isDriving)
        controller.stopRaceAudio()
        XCTAssertFalse(controller.isDriving)
        controller.setActive(false)
    }

    func testDrivingLoopStopsOutsideActivePlay() {
        let controller = FeedbackController()
        let car = movingCar()
        controller.updateRacing(car: car, input: RaceInput(throttle: 1), driving: true, active: false, dt: 1.0 / 60)
        XCTAssertFalse(controller.isDriving, "Sound switched off")
        drive(controller, car)
        XCTAssertTrue(controller.isDriving)
        controller.updateRacing(car: car, input: RaceInput(throttle: 1), driving: false, active: true, dt: 1.0 / 60)
        XCTAssertFalse(controller.isDriving, "Race paused or over")
        controller.setActive(false)
        XCTAssertFalse(controller.isDriving)
    }

    func testEngineRevsOnTheGridBeforeTheLights() {
        let controller = FeedbackController()
        let race = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        XCTAssertEqual(race.phase, .countdown)
        controller.updateRacing(car: race.player, input: RaceInput(throttle: 1), driving: false, active: true, dt: 1.0 / 60, race: race)
        XCTAssertTrue(controller.isDriving)
        race.pause()
        controller.updateRacing(car: race.player, input: RaceInput(throttle: 1), driving: false, active: true, dt: 1.0 / 60, race: race)
        XCTAssertFalse(controller.isDriving)
        controller.setActive(false)
    }

    func testGuidedStopsDoNotRepeatTheSameCountdownWarning() throws {
        let feedback = FeedbackController()
        defer { feedback.setActive(false) }
        for _ in 0..<2 {
            let race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
            for _ in 0..<885 { race.step(0.1, input: RaceInput()) }
            let previous = feedback.lastPlayed[.countdownBeep]
            func update() {
                feedback.updateRacing(car: race.player, input: RaceInput(), driving: true, active: true, dt: 1.0 / 60, race: race)
            }
            update()
            let first = try XCTUnwrap(feedback.lastPlayed[.countdownBeep])
            XCTAssertNotEqual(first, previous)
            feedback.stopRaceAudio()
            update()
            XCTAssertEqual(feedback.lastPlayed[.countdownBeep], first)
        }
    }

    func testFullThrottleRunClimbsThroughEveryGearWithARevDropAtEachShift() {
        var engine = RaceEngineModel()
        var gears = [Int](), drops = [Double](), peak = 0.0
        var speed = 0.0, beforeShift = 0.0
        for frame in 0..<1_200 {
            speed = min(53, speed + (speed < 44 ? 9.0 : 3.0) / 60)
            engine.step(voice: .four, speed: speed, topSpeed: 44, throttle: 1, braking: false, boosting: speed > 44, slide: 0, launch: nil, dt: 1.0 / 60)
            if engine.shifted != 0 {
                XCTAssertEqual(engine.shifted, 1, "No hunting while the car only speeds up, frame \(frame)")
                gears.append(engine.gear)
                beforeShift = engine.rpm
                peak = 0
            } else if beforeShift > 0 {
                peak = max(peak, beforeShift - engine.rpm)
                if peak > 700 { drops.append(peak); beforeShift = 0 }
            }
            XCTAssertLessThanOrEqual(engine.rpm, RaceEngineVoice.four.redline * 1.02)
        }
        XCTAssertEqual(gears, [1, 2, 3, 4, 5])
        XCTAssertEqual(drops.count, 5)
    }

    func testGearHoldsSteadyAroundAShiftPoint() {
        var gear = RaceEngineModel.gear(speed: 44 * 0.39, topSpeed: 44, from: 1)
        XCTAssertEqual(gear, 2)
        for speed in [0.385, 0.37, 0.36, 0.38, 0.35] {
            gear = RaceEngineModel.gear(speed: 44 * speed, topSpeed: 44, from: gear)
            XCTAssertEqual(gear, 2)
        }
        XCTAssertEqual(RaceEngineModel.gear(speed: 44 * 0.28, topSpeed: 44, from: gear), 1)
        XCTAssertEqual(RaceEngineModel.gear(speed: .nan, topSpeed: 44, from: 9), 0)
    }

    func testAPoweredSlideHoldsTheGearAndScreams() {
        var gripping = RaceEngineModel(), sliding = RaceEngineModel()
        for _ in 0..<90 {
            gripping.step(voice: .six, speed: 24, topSpeed: 48, throttle: 1, braking: false, boosting: false, slide: 0, launch: nil, dt: 1.0 / 60)
            sliding.step(voice: .six, speed: 24, topSpeed: 48, throttle: 1, braking: false, boosting: false, slide: 1, launch: nil, dt: 1.0 / 60)
        }
        XCTAssertGreaterThan(sliding.rpm, gripping.rpm + 400)
        XCTAssertEqual(sliding.gear, gripping.gear)
    }

    func testTyresWarnQuietlyAtTheGripLimitAndSquealInASlide() {
        var car = movingCar()
        XCTAssertEqual(RaceSoundModel.tireSqueal(for: car), 0, "Driving straight is silent")
        car.cornerLoad = 1
        let atLimit = RaceSoundModel.tireSqueal(for: car)
        XCTAssertGreaterThan(atLimit, 0.1)
        XCTAssertLessThan(atLimit, 0.3, "The limit is a warning, quieter than a slide")
        car.slip = 0.4
        XCTAssertGreaterThan(RaceSoundModel.tireSqueal(for: car), 0.6)
        car.velocity = .zero
        car.slip = 0
        XCTAssertEqual(RaceSoundModel.tireSqueal(for: car), 0, "A stationary car makes no tyre noise")
    }

    func testAnEmptyNitroTankDoesNotMachineGunTheIgnition() {
        var model = RaceSoundModel()
        var car = movingCar(speed: 40)
        car.nitro = 0.4
        var starts = 0
        for frame in 0..<240 {
            car.boosting = frame < 60 || frame % 4 == 0
            if frame >= 60 { car.nitro = 0.011 }
            starts += model.step(RaceSoundScene(car: car, input: RaceInput(throttle: 1, nitro: true)), dt: 1.0 / 60).filter { $0 == .nitroStart }.count
        }
        XCTAssertEqual(starts, 1)
        XCTAssertEqual(model.targets[.nitro].gain, 0)
    }

    func testTheCarIsHeardRollingOutAfterTheFinishAndFallsSilentWhenItStops() {
        let controller = FeedbackController()
        let race = RaceSimulation(trackID: 0, mode: .checkpoint, vehicleID: 0, upgrades: UpgradeState())
        RaceAutopilot.drive(race)
        XCTAssertEqual(race.phase, .finished)
        controller.updateRacing(car: race.player, input: RaceInput(), driving: false, active: true, dt: 1.0 / 60, race: race)
        XCTAssertTrue(controller.isDriving)
        for _ in 0..<720 { race.step(1.0 / 60, input: RaceInput(brake: 0.35)) }
        controller.updateRacing(car: race.player, input: RaceInput(), driving: false, active: true, dt: 1.0 / 60, race: race)
        XCTAssertFalse(controller.isDriving)
        controller.setActive(false)
    }

    func testTheFinalLapIsCalledOncePerRaceEvenStraightAfterTheLastOne() {
        let controller = FeedbackController()
        func drive(until progress: Double) -> RaceSimulation {
            let race = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 6, upgrades: UpgradeState())
            var pilot = RaceAutopilot(race)
            while race.phase != .finished, race.player.progress < progress {
                race.step(1.0 / 60, input: pilot.input(race))
                if race.player.progress > race.track.length - 60 || race.player.progress < 60 {
                    controller.updateRacing(car: race.player, input: RaceInput(throttle: 1), driving: race.phase == .racing, active: true, dt: 1.0 / 60, race: race)
                }
            }
            return race
        }
        let length = RaceTrack.with(id: 0).length
        _ = drive(until: length - 30)
        XCTAssertNil(controller.lastPlayed[.finalLap])
        let first = drive(until: .infinity)
        let call = controller.lastPlayed[.finalLap]
        XCTAssertNotNil(call)
        controller.updateRacing(car: first.player, input: RaceInput(), driving: false, active: true, dt: 1.0 / 60, race: first)
        XCTAssertTrue(controller.isDriving, "Still rolling when the next race loads")
        Thread.sleep(forTimeInterval: 3)
        _ = drive(until: length + 30)
        XCTAssertGreaterThan(controller.lastPlayed[.finalLap] ?? 0, call ?? .infinity)
        controller.setActive(false)
    }

    func testReturningToTheAppBringsTheSoundBackAfterACall() async throws {
        let controller = FeedbackController()
        drive(controller, movingCar())
        for (type, options) in [(AVAudioSession.InterruptionType.began, UInt(0)), (.ended, 0)] {
            NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [AVAudioSessionInterruptionTypeKey: type.rawValue, AVAudioSessionInterruptionOptionKey: options])
            try await Task.sleep(for: .milliseconds(30))
        }
        drive(controller, movingCar())
        XCTAssertFalse(controller.isDriving)
        controller.setActive(false)
        controller.setActive(true)
        drive(controller, movingCar())
        XCTAssertTrue(controller.isDriving)
        controller.setActive(false)
    }

    func testAHeldSlideEndsWithOneKick() {
        var model = RaceSoundModel()
        var car = movingCar(speed: 26)
        var kicks = 0
        for frame in 0..<120 {
            car.exitBoost = frame < 60 ? 0 : max(0, 0.5 - Double(frame - 60) / 60)
            kicks += model.step(RaceSoundScene(car: car, input: RaceInput(throttle: 1)), dt: 1.0 / 60).filter { $0 == .driftEnd }.count
        }
        XCTAssertEqual(kicks, 1)
    }

    func testRailContactScrapesAndARivalIsHeardGoingBy() {
        var model = RaceSoundModel()
        let car = movingCar(speed: 34)
        _ = model.step(RaceSoundScene(car: car, input: RaceInput(throttle: 1), halfWidth: 7.5, touchingWall: true), dt: 1.0 / 60)
        XCTAssertGreaterThan(model.targets[.scrape].gain, 0.4)
        var passes = [Float]()
        for frame in 0..<120 {
            var rival = movingCar(speed: 24)
            rival.position = [3, 10 - Double(frame) / 6]
            for case .pass(let pan, _) in model.step(RaceSoundScene(car: car, input: RaceInput(throttle: 1), halfWidth: 7.5, rivals: [rival]), dt: 1.0 / 60) { passes.append(pan) }
            if frame == 60 {
                XCTAssertGreaterThan(model.targets[.rival].gain, 0.15)
                XCTAssertGreaterThan(model.targets.rivalPan, 0.3)
            }
        }
        XCTAssertEqual(passes.count, 1)
        XCTAssertGreaterThan(passes.first ?? 0, 0.5, "The rival went by on the right")
        XCTAssertEqual(model.targets[.scrape].gain, 0)
    }

    func testMixerStaysSmoothWhileEveryValueJumps() throws {
        let mixer = RaceSoundMixer(cueCount: 1)
        let bank = try clip(frames: RaceEngineBank.totalFrames) { index in
            var place = index % (RaceEngineBank.totalFrames / 2)
            for layer in 0..<RaceEngineBank.layers {
                if place < RaceEngineBank.frames(layer) {
                    return Float(sin(Double(place) / Double(RaceEngineBank.framesPerCycle(layer)) * 2 * .pi)) * 0.4
                }
                place -= RaceEngineBank.frames(layer)
            }
            return 0
        }
        mixer.setClip(bank, at: mixer.bankIndex)
        let tone = try clip(frames: 4_410) { Float(sin(Double($0) / 441 * 2 * .pi)) * 0.4 }
        for loop in RaceLoop.allCases where loop != .rival { mixer.setClip(tone, at: mixer.loopBase + loop.rawValue) }
        var generator = SystemRandomNumberGenerator()
        var output = [Float]()
        for _ in 0..<240 {
            var targets = RaceSoundTargets()
            targets.rpm = .random(in: 900...8_000, using: &generator)
            targets.load = .random(in: 0...1, using: &generator)
            targets.engine = .random(in: 0.2...0.6, using: &generator)
            for loop in RaceLoop.allCases where loop != .rival { targets[loop] = (.random(in: 0...0.12, using: &generator), .random(in: 0.6...1.4, using: &generator)) }
            mixer.drive(targets)
            output += render(mixer, 735).left
        }
        mixer.endDrive(release: 0.05)
        output += render(mixer, 44_100).left
        XCTAssertGreaterThan(output.map(abs).max() ?? 0, 0.1)
        var roughest: Float = 0
        for index in 2..<output.count { roughest = max(roughest, abs(output[index] - 2 * output[index - 1] + output[index - 2])) }
        XCTAssertLessThan(roughest, 0.004, "A step in the signal is an audible click")
        XCTAssertEqual(output.last ?? 1, 0)
    }

    func testTheSourceNodeFeedsAnEngineAtTheHardwareRate() throws {
        let mixer = RaceSoundMixer(cueCount: 0)
        mixer.setClip(try clip(frames: 4_410) { Float(sin(Double($0) / 100.227 * 2 * .pi)) * 0.8 }, at: mixer.loopBase + RaceLoop.wind.rawValue)
        let engine = AVAudioEngine()
        let hardware = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let node = RaceSoundOutput.source(mixer, format: try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: RaceSoundMixer.sampleRate, channels: 2)))
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: node.outputFormat(forBus: 0))
        try engine.enableManualRenderingMode(.offline, format: hardware, maximumFrameCount: 1_024)
        try engine.start()
        defer { engine.stop() }
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: hardware, frameCapacity: 1_024))
        var targets = RaceSoundTargets()
        targets[.wind] = (0.5, 1)
        var crossings = 0, peak: Float = 0
        for block in 0..<60 {
            mixer.drive(targets)
            XCTAssertEqual(try engine.renderOffline(1_024, to: buffer), .success)
            let samples = UnsafeBufferPointer(start: try XCTUnwrap(buffer.floatChannelData)[0], count: Int(buffer.frameLength))
            peak = max(peak, samples.map(abs).max() ?? 0)
            if block >= 20 { crossings += zip(samples, samples.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count }
        }
        XCTAssertGreaterThan(peak, 0.2)
        XCTAssertEqual(Double(crossings) / (40.0 * 1_024 / 48_000), 440, accuracy: 6, "Pitch must survive the rate conversion")
    }

    func testARealRaceSoundsCleanFromLightsToLap() throws {
        let mixer = RaceSoundMixer(cueCount: 0)
        for loop in RaceLoop.allCases { if let name = loop.sample { mixer.setClip(RaceClip(contentsOf: try url(name)), at: mixer.loopBase + loop.rawValue) } }
        mixer.setClip(RaceClip(contentsOf: try url(RaceEngineVoice.forVehicle(0).rawValue)), at: mixer.bankIndex)
        let race = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        let car = race.player
        var driver = RaceDriver(rival: RaceRival(vehicleID: 0, topSpeed: car.maximumSpeed, acceleration: 1, grip: car.lateralGrip, pace: 0.9),
                                gridIndex: 0, track: race.track, startLateral: car.lateral)
        var model = RaceSoundModel()
        var peak: Float = 0
        for frame in 0..<1_080 {
            let input = driver.input(for: race.player, player: nil, others: race.opponents, selfIndex: nil, track: race.track, elapsed: race.elapsed, dt: 1.0 / 60)
            race.step(1.0 / 60, input: input)
            _ = model.step(RaceSoundScene(car: race.player, input: input, halfWidth: race.track.halfWidth, touchingWall: race.touchingWall,
                                          rivals: race.opponents, launch: race.phase == .countdown ? 1 - race.countdown / 3 : nil), dt: 1.0 / 60)
            mixer.drive(model.targets)
            let block = render(mixer, 735)
            let loudest = max(block.left.map(abs).max() ?? 0, block.right.map(abs).max() ?? 0)
            XCTAssertTrue(loudest.isFinite)
            if frame > 30 { XCTAssertGreaterThan(loudest, 0.02, "The car went silent at frame \(frame)") }
            peak = max(peak, loudest)
        }
        XCTAssertLessThan(peak, 0.9)
        XCTAssertGreaterThan(peak, 0.2)
    }

    func testMixerLimitsAPileUpAndSharesItsVoices() throws {
        let mixer = RaceSoundMixer(cueCount: 1)
        mixer.setClip(try clip(frames: 22_050) { Float(sin(Double($0) / 100 * 2 * .pi)) * min(1, Float($0) / 200) * min(1, Float(22_049 - $0) / 200) }, at: 0)
        for _ in 0..<28 { mixer.play(.init(clip: 0, gain: 0.9)) }
        let loud = render(mixer, 44_100)
        XCTAssertLessThan(loud.left.map(abs).max() ?? 9, 0.98)
        XCTAssertGreaterThan(loud.left.map(abs).max() ?? 0, 0.5)
        XCTAssertEqual(loud.left.last ?? 1, 0)
        mixer.play(.init(clip: 0, gain: 0.5, pan: 1))
        let panned = render(mixer, 4_410)
        XCTAssertLessThan(panned.left.map(abs).max() ?? 9, 0.001)
        XCTAssertGreaterThan(panned.right.map(abs).max() ?? 0, 0.4)
        mixer.silenceCues()
        _ = render(mixer, 4_410)
        XCTAssertEqual(render(mixer, 441).right.map(abs).max() ?? 1, 0)
    }

    func testAForgottenCarFallsSilent() throws {
        let mixer = RaceSoundMixer(cueCount: 0)
        mixer.setClip(try clip(frames: 4_410) { Float(sin(Double($0) / 441 * 2 * .pi)) }, at: mixer.loopBase + RaceLoop.wind.rawValue)
        var targets = RaceSoundTargets()
        targets[.wind] = (0.5, 1)
        mixer.drive(targets)
        XCTAssertGreaterThan(render(mixer, 13_230).left.map(abs).max() ?? 0, 0.1)
        _ = render(mixer, 44_100)
        XCTAssertEqual(render(mixer, 441).left.map(abs).max() ?? 1, 0, "No update for a while means nobody is driving")
    }

    func testTheEngineNeverMasksTheTyresInASlide() throws {
        for voice in RaceEngineVoice.allCases {
            let vehicle = try XCTUnwrap(VehicleSkin.catalog.first { RaceEngineVoice.forVehicle($0.id) == voice }).id
            var car = RaceCar(vehicleID: vehicle, position: .zero, heading: 0.45, progress: 0, lastAlong: 0)
            car.velocity = [0, 30]
            car.slip = 0.45
            var model = RaceSoundModel()
            for _ in 0..<90 { _ = model.step(RaceSoundScene(car: car, input: RaceInput(throttle: 1, drift: true)), dt: 1.0 / 60) }
            func level(_ keep: (inout RaceSoundTargets) -> Void) throws -> Float {
                let mixer = RaceSoundMixer(cueCount: 0)
                mixer.setClip(try XCTUnwrap(RaceClip(contentsOf: try url(voice.rawValue))), at: mixer.bankIndex)
                for loop in [RaceLoop.scrub, .squeal] { mixer.setClip(RaceClip(contentsOf: try url(try XCTUnwrap(loop.sample))), at: mixer.loopBase + loop.rawValue) }
                var targets = model.targets
                keep(&targets)
                var sum: Float = 0
                for _ in 0..<60 {
                    mixer.drive(targets)
                    sum += render(mixer, 735).left.reduce(0) { $0 + $1 * $1 }
                }
                return 10 * log10(sum / 44_100)
            }
            let engine = try level { $0.gains = SIMD8() }
            let tyres = try level { $0.engine = 0 }
            XCTAssertGreaterThan(tyres, engine - 2, voice.rawValue)
            XCTAssertLessThan(tyres, engine + 9, voice.rawValue)
        }
    }

    func testCallOutsShareOneRisingScale() {
        let pitches = (0...12).map { FeedbackController.pitch(degree: $0) }
        XCTAssertEqual(pitches, pitches.sorted())
        XCTAssertEqual(Set(pitches).count, pitches.count)
        XCTAssertEqual(pitches[0], 1)
        XCTAssertEqual(pitches[5], 2, accuracy: 0.0001)
        for skill in RaceSkill.allCases {
            let motif = FeedbackController.motif(for: skill)
            XCTAssertFalse(motif.isEmpty)
            XCTAssertEqual(motif.map(\.degree), motif.map(\.degree).sorted())
            XCTAssertLessThan(motif.last?.delay ?? 9, 0.25, "A call-out never drags behind the action")
        }
    }

    func testHapticsAreShortAndNeverBuzz() {
        let moments: [RaceHaptics.Moment] = [.tap, .gate, .skill(step: 9), .impact(strength: 0.1), .impact(strength: 1), .nitro, .drift,
                                             .countdown, .go, .reward, .win, .lose]
        for moment in moments {
            let events = RaceHaptics.events(for: moment)
            XCTAssertFalse(events.isEmpty)
            for event in events {
                XCTAssertLessThanOrEqual(event.duration, 0.35)
                XCTAssertLessThan(event.relativeTime, 1)
                for parameter in event.eventParameters where parameter.parameterID == .hapticIntensity {
                    XCTAssertTrue((0.05...1).contains(parameter.value), "\(moment)")
                }
            }
        }
        for cue in FeedbackController.Cue.allCases { XCTAssertFalse(RaceHaptics.events(for: FeedbackController.haptic(for: cue)).isEmpty) }
    }

    private func url(_ name: String) throws -> URL {
        try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "wav"), name)
    }

    private func bundled(_ name: String) throws -> [Float] {
        let clip = try XCTUnwrap(RaceClip(contentsOf: try url(name)), name)
        return Array(UnsafeBufferPointer(start: clip.samples, count: clip.frames))
    }

    private func assertSeamless(_ samples: ArraySlice<Float>, _ name: String) {
        let values = Array(samples)
        let steps = zip(values.dropFirst(), values).map { abs($0 - $1) }.sorted()
        XCTAssertLessThanOrEqual(abs(values[0] - values[values.count - 1]), steps[steps.count * 999 / 1000], name)
        XCTAssertLessThan(values.map(abs).max() ?? 1, 0.95, name)
        XCTAssertGreaterThan(values.map(abs).max() ?? 0, 0.15, name)
        XCTAssertLessThan(abs(values.reduce(0, +) / Float(values.count)), 0.006, name)
    }

    private func clip(frames: Int, _ value: (Int) -> Float) throws -> RaceClip {
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: RaceSoundMixer.sampleRate, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)))
        buffer.frameLength = AVAudioFrameCount(frames)
        let samples = try XCTUnwrap(buffer.floatChannelData)[0]
        for index in 0..<frames { samples[index] = value(index) }
        return try XCTUnwrap(RaceClip(buffer: buffer))
    }

    private func render(_ mixer: RaceSoundMixer, _ frames: Int) -> (left: [Float], right: [Float]) {
        var left = [Float](repeating: 0, count: frames), right = left
        left.withUnsafeMutableBufferPointer { first in
            right.withUnsafeMutableBufferPointer { second in
                _ = mixer.render(frames: frames, left: first.baseAddress!, right: second.baseAddress!)
            }
        }
        return (left, right)
    }

    private func movingCar(speed: Double = 30) -> RaceCar {
        var car = RaceCar(vehicleID: 0, position: .zero, heading: 0, progress: 0, lastAlong: 0)
        car.velocity = [0, speed]
        return car
    }

    private func drive(_ controller: FeedbackController, _ car: RaceCar) {
        controller.updateRacing(car: car, input: RaceInput(throttle: 1), driving: true, active: true, dt: 1.0 / 60)
    }
}
