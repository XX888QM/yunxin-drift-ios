import XCTest
import simd
@testable import YunxinDrift

final class RaceHandlingTests: XCTestCase {
    private let step = 1.0 / 60

    func testSteeringIsProgressiveAndQuick() {
        func yaw(_ steering: Double, frames: Int) -> Double {
            let race = straight(speed: 30)
            for _ in 0..<frames { race.step(step, input: RaceInput(steering: steering, throttle: 0.6)) }
            return race.player.yawRate
        }
        let quarter = yaw(0.25, frames: 40), half = yaw(0.5, frames: 40), full = yaw(1, frames: 40)
        XCTAssertGreaterThan(quarter, full * 0.3)
        XCTAssertLessThan(quarter, full * 0.65)
        XCTAssertGreaterThan(half, quarter * 1.25)
        XCTAssertGreaterThan(full, half * 1.1)
        XCTAssertGreaterThan(yaw(0.7, frames: 10), yaw(0.7, frames: 40) * 0.8)
    }

    @MainActor
    func testSteeringButtonKeepsTapsSmallAndTurnsTravelFurtherWhenHeld() {
        for fps in [30, 60, 120] {
            for side in [-1.0, 1.0] {
                let race = straight(speed: 120 / 3.6)
                let start = race.player.heading
                for frame in 1...(fps / 2) {
                    let steer = side * RaceControls.touchSteeringScale(for: race.player.speed)
                    race.step(1 / Double(fps), input: RaceInput(steering: steer, throttle: 1, automaticThrottle: true, steeringButton: true))
                    let travel = atan2(race.player.velocity.x, race.player.velocity.y)
                    let degrees = raceAngle(travel - start) * side * 180 / .pi
                    if frame == fps / 10 { XCTAssertEqual(degrees, 0.45, accuracy: 0.18) }
                    if frame == fps / 2 { XCTAssertGreaterThan(degrees, 12) }
                }
                XCTAssertFalse(race.player.tailLoose)
                XCTAssertEqual(race.collisionCount, 0)
                XCTAssertGreaterThan(abs(race.player.steeringHold), 0)
                race.step(step, input: RaceInput(throttle: 1, automaticThrottle: true))
                XCTAssertEqual(race.player.steeringHold, 0)
            }
        }
    }

    func testChangingSidesOrStartingADriftDropsThePreviousButtonHold() {
        let race = straight(speed: 120 / 3.6)
        let held = RaceInput(steering: 0.71, throttle: 1, automaticThrottle: true, steeringButton: true)
        for _ in 0..<24 { race.step(step, input: held) }
        XCTAssertGreaterThan(abs(race.player.steeringHold), step)
        let handling = RaceHandling(track: race.track, mode: .drift)
        var reversed = race.player
        var opposite = held
        opposite.steering.negate()
        _ = handling.advance(&reversed, input: opposite, canReverse: true, playerControlled: true, dt: step)
        XCTAssertLessThanOrEqual(abs(reversed.steeringHold), step)
        var gentle = race.player
        opposite.steering = -0.58
        _ = handling.advance(&gentle, input: opposite, canReverse: true, playerControlled: true, dt: step)
        XCTAssertFalse(gentle.tailLoose)
        XCTAssertEqual(gentle.steeringHold, -step, accuracy: 0.0001)
        func drift(button: Bool) -> RaceCar {
            var car = race.player
            if !button { car.steeringHold = 0 }
            let input = RaceInput(steering: held.steering, throttle: 1, drift: true, automaticThrottle: true, steeringButton: button)
            for _ in 0..<24 { _ = handling.advance(&car, input: input, canReverse: true, playerControlled: true, dt: step / 2) }
            return car
        }
        let slide = drift(button: true), reference = drift(button: false)
        XCTAssertEqual(slide.steeringHold, 0)
        XCTAssertGreaterThan(slide.slip, 0.3)
        XCTAssertEqual(simd_distance(slide.velocity, reference.velocity), 0, accuracy: 0.001)
        race.pause()
        XCTAssertEqual(race.player.steeringHold, 0)
        race.resume()
        race.step(step, input: held)
        XCTAssertLessThanOrEqual(abs(race.player.steeringHold), step)
        race.resetCar()
        XCTAssertEqual(race.player.steeringHold, 0)
    }

    @MainActor
    func testOnlyAutomaticThrottleLiftsWhenHoldingIntoACorner() {
        func press(_ steering: Steering, at distance: Double, manual: Bool = false, nitro: Bool = false, assist: Bool = true) -> RaceCar {
            let race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
            for _ in 0...180 { race.step(step, input: RaceInput()) }
            race.place(along: distance, lateral: 0, speed: 120 / 3.6)
            let side = race.track.curvature(at: 573) > 0 ? 1.0 : -1.0
            let controls = RaceControls()
            controls.automaticThrottle = !manual
            holdDirection(side, using: steering, on: controls)
            controls.set(.gas, pressed: manual)
            controls.set(.nitro, pressed: nitro)
            for _ in 0..<24 {
                controls.forwardSpeed = race.player.speed
                var input = controls.consumeInput()
                if !assist { input.steeringButton = false }
                race.step(step, input: input)
            }
            return race.player
        }
        for steering in Steering.allCases {
            let entry = press(steering, at: 543)
            XCTAssertLessThan(entry.speed, press(steering, at: 543, manual: true).speed - 0.5)
            XCTAssertFalse(entry.tailLoose)
            XCTAssertFalse(entry.braking)
            XCTAssertEqual(press(steering, at: 45).speed, press(steering, at: 45, manual: true).speed, accuracy: 0.0001)
            XCTAssertEqual(press(steering, at: 543, nitro: true).speed, press(steering, at: 543, manual: true, nitro: true).speed, accuracy: 0.0001)
            XCTAssertEqual(press(steering, at: 543, assist: false).speed, press(steering, at: 543, manual: true, assist: false).speed, accuracy: 0.0001)
        }
    }

    func testHandbrakeTapBreaksTheRearLooseAndSteeringHoldsTheSlide() {
        let race = straight(speed: 26, mode: .free)
        for _ in 0..<9 { race.step(step, input: RaceInput(steering: 0.72, throttle: 1, drift: true)) }
        XCTAssertGreaterThan(race.player.slip, 0.2)
        for _ in 0..<60 { race.step(step, input: RaceInput(steering: 0.72, throttle: 1)) }
        XCTAssertTrue(race.player.tailLoose)
        XCTAssertGreaterThan(race.player.slip, 0.3)
        XCTAssertLessThan(race.player.slip, 0.55)
        var overshoot = 0.0
        var straightened = 0
        for frame in 1...40 {
            race.step(step, input: RaceInput(throttle: 1))
            overshoot = min(overshoot, race.player.slip)
            if straightened == 0, race.player.slip < 0.05 { straightened = frame }
        }
        XCTAssertFalse(race.player.tailLoose)
        XCTAssertGreaterThan(overshoot, -0.04)
        XCTAssertTrue((1...20).contains(straightened), "\(straightened) frames to straighten")
    }

    @MainActor
    func testDriftTapBetweenFramesStartsOneSlideAndReleasesNormally() {
        for fps in [30, 60, 120] {
            let race = straight(speed: 26, mode: .free)
            let dt = 1 / Double(fps)
            let controls = RaceControls()
            controls.forwardSpeed = race.player.speed
            controls.set(.left, pressed: true)
            controls.set(.drift, pressed: true)
            controls.set(.drift, pressed: false)
            race.step(dt, input: controls.consumeInput())
            XCTAssertTrue(race.player.tailLoose)
            for _ in 0..<(fps / 3) {
                let input = controls.consumeInput()
                XCTAssertFalse(input.drift)
                race.step(dt, input: input)
            }
            XCTAssertGreaterThan(race.player.slip, 0.2)
            controls.set(.left, pressed: false)
            for _ in 0..<(fps / 2) { race.step(dt, input: controls.consumeInput()) }
            XCTAssertFalse(race.player.tailLoose)
            XCTAssertLessThan(abs(race.player.slip), 0.05)
        }
    }

    func testFlickOverALoadedCarStepsTheRearOutButATapDoesNot() {
        func peak(load: Int) -> Double {
            let race = RaceSimulation(trackID: 0, mode: .free, vehicleID: 0, upgrades: UpgradeState())
            for _ in 0..<181 { race.step(step, input: RaceInput()) }
            race.place(along: 0, lateral: 0, speed: 26)
            for _ in 0..<load { race.step(step, input: RaceInput(steering: 0.75, throttle: 1)) }
            var most = 0.0
            for _ in 0..<24 {
                race.step(step, input: RaceInput(steering: -0.75, throttle: 1))
                most = max(most, -race.player.slip)
            }
            return most
        }
        XCTAssertGreaterThan(peak(load: 30), 0.15)
        XCTAssertLessThan(peak(load: 8), 0.06)
    }

    func testLinkingFromSideToSideCrossesWithinHalfASecond() {
        let race = straight(speed: 26, mode: .free)
        for _ in 0..<45 { race.step(step, input: RaceInput(steering: 0.72, throttle: 1, drift: true)) }
        let held = race.player.slip
        XCTAssertGreaterThan(held, 0.5)
        for _ in 0..<27 { race.step(step, input: RaceInput(steering: -0.72, throttle: 1, drift: true)) }
        XCTAssertLessThan(race.player.slip, -held * 0.7)
    }

    func testNitroRunningOutEasesTheSpeedDownInsteadOfCuttingIt() {
        let race = RaceSimulation(trackID: 2, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
        for _ in 0..<181 { race.step(step, input: RaceInput()) }
        race.place(along: 20, lateral: 0, speed: 41)
        for _ in 0..<120 { race.step(step, input: RaceInput(throttle: 1, nitro: true)) }
        XCTAssertGreaterThan(race.player.speed, race.player.maximumSpeed + 5)
        for _ in 0..<60 {
            let before = race.player.speed
            race.step(step, input: RaceInput(throttle: 1))
            XCTAssertLessThan(before - race.player.speed, 0.35)
        }
        XCTAssertLessThan(race.player.speed, race.player.maximumSpeed + 5)
    }

    func testRailTakesSpeedInProportionToTheAngleAndHandsTheCarBack() {
        func hit(degrees: Double) -> (kept: Double, steerable: Double, race: RaceSimulation) {
            let race = straight(speed: 32)
            race.place(along: 60, lateral: 3, speed: 32, angle: degrees * .pi / 180)
            for _ in 0..<90 where race.collisionCount == 0 { race.step(step, input: RaceInput(throttle: 1)) }
            XCTAssertEqual(race.collisionCount, 1, "\(degrees)")
            let after = race.player.speed
            for _ in 0..<45 { race.step(step, input: RaceInput(steering: -0.7, throttle: 1)) }
            return (after / 32, race.player.lateral, race)
        }
        let results = [6.0, 12, 20, 32, 50].map(hit)
        for (shallow, steep) in zip(results, results.dropFirst()) { XCTAssertGreaterThan(shallow.kept, steep.kept + 0.05) }
        XCTAssertGreaterThan(results[0].kept, 0.82)
        XCTAssertGreaterThan(results[1].kept, 0.68)
        XCTAssertLessThan(results[4].kept, 0.3)
        for result in results {
            XCTAssertFalse(result.race.touchingWall)
            XCTAssertLessThan(result.steerable, 7)
            XCTAssertGreaterThan(result.race.player.speed, 6.5)
            XCTAssertEqual(result.race.collisionCount, 1)
        }
    }

    func testLeaningOnTheRailScrapesAlongSmoothlyWithoutRepeatedHits() {
        let race = straight(speed: 30)
        race.place(along: 40, lateral: 5.5, speed: 30, angle: 0.12)
        for _ in 0..<60 { race.step(step, input: RaceInput(steering: 0.72, throttle: 1)) }
        let hits = race.collisionCount
        var reversals = 0
        var last = 0.0
        var lateral = race.player.lateral
        for _ in 0..<120 {
            race.step(step, input: RaceInput(steering: 0.72, throttle: 1))
            let moved = race.player.lateral - lateral
            if moved * last < 0, abs(moved - last) > 0.03 { reversals += 1 }
            last = moved
            lateral = race.player.lateral
        }
        XCTAssertLessThanOrEqual(race.collisionCount, hits + 1)
        XCTAssertLessThanOrEqual(reversals, 2)
        XCTAssertGreaterThan(race.player.speed, 8)
        XCTAssertLessThan(race.player.speed, 24)
        XCTAssertGreaterThan(race.player.lateral, 7)
    }

    func testALightTouchInASlideKeepsMostOfTheSpeed() {
        for vehicle in [0, 5, 11] {
            for side in [1.0, -1.0] {
                for slip in [0.61, 0.70] {
                    for steer in [0.7, -0.7] {
                        let race = straight(speed: 33)
                        let handling = RaceHandling(track: race.track, mode: .drift)
                        let limit = handling.railLimit(heading: race.player.heading + slip, road: race.player.forward)
                        race.place(along: 30, lateral: side * (limit - 0.03), speed: 33, angle: side * 0.1)
                        var car = RaceSimulation(trackID: 2, mode: .drift, vehicleID: vehicle, upgrades: UpgradeState()).player
                        car.position = race.player.position
                        car.velocity = race.player.velocity
                        car.heading = raceAngle(race.player.heading + side * slip)
                        car.settle(at: race.track.nearest(to: car.position), lapLength: race.track.length)
                        car.tailLoose = true
                        car.powerSlide = true
                        car.steering = side * 0.7
                        var touched = false
                        for _ in 0..<30 {
                            touched = handling.advance(&car, input: RaceInput(steering: side * steer, throttle: 1, drift: steer > 0),
                                                       canReverse: true, dt: 1.0 / 120).touching || touched
                        }
                        XCTAssertTrue(touched)
                        XCTAssertGreaterThan(car.speed, 26, "car \(vehicle), side \(side), slip \(slip), steering \(steer)")
                    }
                }
            }
        }
    }

    func testPerfectStartEarlyPressAndNoPress() {
        func launched(press: ClosedRange<Double>?) -> RaceSimulation {
            let race = RaceSimulation(trackID: 2, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
            var time = 0.0
            while time < 5 {
                race.step(step, input: RaceInput(throttle: 1, nitro: press?.contains(time) ?? false))
                time += step
            }
            return race
        }
        let plain = launched(press: nil)
        let perfect = launched(press: 2.9...3.1)
        let late = launched(press: 3.15...3.3)
        let early = launched(press: 2.3...3.1)
        XCTAssertEqual(plain.launch, .clean)
        XCTAssertEqual(perfect.launch, .perfect)
        XCTAssertEqual(late.launch, .perfect)
        XCTAssertEqual(early.launch, .wheelspin)
        XCTAssertEqual(perfect.skillCounts[.perfectStart], 1)
        XCTAssertNil(early.skillCounts[.perfectStart])
        XCTAssertGreaterThan(perfect.player.progress, plain.player.progress + 3)
        XCTAssertLessThan(early.player.progress, plain.player.progress - 2)
    }

    func testMashingNitroBeforeTheLightsSpoilsTheLaunch() {
        let race = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        for frame in 0..<220 { race.step(step, input: RaceInput(throttle: 1, nitro: (frame / 6) % 2 == 0)) }
        XCTAssertEqual(race.launch, .wheelspin)
    }

    func testSlipstreamBuildsOnlyCloseBehindAnotherCar() {
        func draft(gap: Double, across: Double) -> Double {
            var car = RaceCar(vehicleID: 0, position: .zero, velocity: [0, 34], heading: 0, progress: 0, lastAlong: 0)
            let ahead = RaceCar(vehicleID: 1, position: [across, gap], velocity: [0, 34], heading: 0, progress: gap, lastAlong: gap)
            for _ in 0..<240 { car.draft = RaceSkillTracker.draft(for: car, behind: [ahead], skipping: nil, dt: 1.0 / 120) }
            return car.draft
        }
        XCTAssertEqual(draft(gap: 9, across: 0.4), 1, accuracy: 0.001)
        XCTAssertGreaterThan(draft(gap: 18, across: 0), 0.4)
        XCTAssertEqual(draft(gap: 30, across: 0), 0)
        XCTAssertEqual(draft(gap: 9, across: 3.4), 0)
        XCTAssertEqual(draft(gap: -9, across: 0), 0)
    }

    func testOvertakeCountsOncePerRivalPerLapAndNotAfterContact() {
        let track = RaceTrack.with(id: 2)
        func car(_ progress: Double, lateral: Double) -> RaceCar {
            let sample = track.sample(at: progress)
            return RaceCar(vehicleID: 0, position: sample.position + sample.right * lateral, velocity: sample.forward * 30,
                           heading: atan2(sample.forward.x, sample.forward.y), progress: progress, lastAlong: progress, lateral: lateral)
        }
        func pass(_ tracker: inout RaceSkillTracker, lap: Int, touching: Bool = false) -> [RaceSkill] {
            var earned = [RaceSkill]()
            for frame in 0..<120 {
                if touching, frame > 50 { tracker.touched(0) }
                earned += tracker.update(player: car(40 + Double(frame) * 0.5, lateral: -3.5), opponents: [car(60 + Double(frame) * 0.1, lateral: 3)],
                                         track: track, lap: lap, hitRail: false, dt: step)
            }
            return earned.filter { $0 == .overtake }
        }
        var tracker = RaceSkillTracker(player: car(0, lateral: 0), opponents: [car(7, lateral: 0)], track: track)
        XCTAssertEqual(pass(&tracker, lap: 1), [.overtake])
        XCTAssertEqual(pass(&tracker, lap: 1), [])
        XCTAssertEqual(pass(&tracker, lap: 2), [.overtake])
        var bumped = RaceSkillTracker(player: car(0, lateral: 0), opponents: [car(7, lateral: 0)], track: track)
        XCTAssertEqual(pass(&bumped, lap: 1, touching: true), [])
    }

    func testDrivingWellEarnsSkillsAndNitroWhileIdlingAndWeavingDoNot() {
        for trackID in RaceTrack.catalog.indices {
            let race = RaceSimulation(trackID: trackID, mode: .circuit, vehicleID: 4, upgrades: UpgradeState())
            RaceAutopilot.drive(race, pace: 0.9)
            XCTAssertGreaterThan(race.skillCounts[.cleanCorner] ?? 0, 1, "track \(trackID)")
            XCTAssertLessThan(race.skillCounts.values.reduce(0, +), 50, "track \(trackID)")
            XCTAssertEqual(race.result?.skills, race.skillCounts)
            let parked = RaceSimulation(trackID: trackID, mode: .circuit, vehicleID: 4, upgrades: UpgradeState())
            for _ in 0..<3_600 { parked.step(step, input: RaceInput()) }
            XCTAssertTrue(parked.skillCounts.isEmpty, "track \(trackID)")
            let weaving = RaceSimulation(trackID: trackID, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
            for frame in 0..<5_580 { weaving.step(step, input: RaceInput(steering: (frame / 24) % 2 == 0 ? 0.7 : -0.7, throttle: 1, drift: true)) }
            XCTAssertLessThan(weaving.skillCounts.values.reduce(0, +), 6, "track \(trackID)")
        }
    }

    func testEliteRacesKeepTheSameGridAndOnlyTuneTheRivals() {
        let upgrades = UpgradeState(steer: 3, magnet: 3, revive: 3)
        for track in RaceTrack.catalog {
            let standard = RaceSimulation(trackID: track.id, mode: .circuit, vehicleID: 11, upgrades: upgrades, seed: .max)
            let elite = RaceSimulation(trackID: track.id, mode: .circuit, vehicleID: 11, upgrades: upgrades, seed: .max, elite: true)
            let rivals = RaceRival.forRace(on: track, elite: true, seed: .max)
            XCTAssertEqual(rivals.map(\.name), track.rivals.map(\.name))
            XCTAssertEqual(rivals.map(\.paint), track.rivals.map(\.paint))
            XCTAssertEqual(rivals.map(\.temper), track.rivals.map(\.temper))
            XCTAssertEqual(elite.opponents.map(\.vehicleID), track.rivals.map(\.vehicleID))
            XCTAssertEqual(elite.player.tuning, standard.player.tuning)
            XCTAssertEqual(standard.opponents.map(\.tuning), track.rivals.map(\.tuning))
            XCTAssertEqual(elite.opponents.map(\.tuning), rivals.map(\.tuning))
            XCTAssertNotEqual(rivals.map(\.tuning), RaceRival.forRace(on: track, elite: true, seed: 1).map(\.tuning))
            for (before, after) in zip(standard.opponents, elite.opponents) {
                XCTAssertEqual(before.position, after.position)
                XCTAssertGreaterThan(after.maximumSpeed, before.maximumSpeed)
                XCTAssertLessThanOrEqual(after.maximumSpeed, elite.player.maximumSpeed)
            }
        }
    }

    func testRivalsAvoidTheParkedPlayerWhilePassingOneAnother() {
        for (trackID, seed, elite) in [(1, UInt64(2), false), (2, 11, true)] {
            let race = RaceSimulation(trackID: trackID, mode: .circuit, vehicleID: 0, upgrades: UpgradeState(), seed: seed, elite: elite)
            for _ in 0..<(163 * 60) { race.step(step, input: RaceInput()) }
            XCTAssertEqual(race.playerContactCount, 0, race.track.name)
            XCTAssertTrue(race.opponents.allSatisfy { $0.finishTime != nil && $0.integrity > 0.85 }, race.track.name)
        }
    }

    func testStandingsAgreeWithTheRankingAndNameEveryRival() {
        for track in RaceTrack.catalog {
            XCTAssertEqual(Set(track.rivals.map(\.name)).count, 3)
            XCTAssertFalse(track.rivals.contains { $0.name.isEmpty })
            XCTAssertGreaterThan(Set(track.rivals.map(\.temper.attack)).count, 1)
            let race = RaceSimulation(trackID: track.id, mode: .circuit, vehicleID: 2, upgrades: UpgradeState())
            var pilot = RaceAutopilot(race, pace: 0.82)
            var orders = Set<[String]>()
            while race.phase == .countdown || race.phase == .racing {
                race.step(step, input: pilot.input(race))
                let table = race.standings
                XCTAssertEqual(table.map(\.place), [1, 2, 3, 4])
                XCTAssertEqual(table.first(where: \.isPlayer)?.place, race.ranking)
                orders.insert(table.compactMap(\.name))
            }
            XCTAssertGreaterThan(orders.count, 1, "\(track.name): rivals swap places")
            XCTAssertTrue(race.opponents.contains { $0.nitro < 1 }, "\(track.name): rivals spend nitro")
        }
    }

    func testProgressStaysTiedToTheRoadThroughContactsAndTheRaceEndsWithoutThePlayer() {
        let race = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 6, upgrades: UpgradeState())
        for _ in 0..<181 { race.step(step, input: RaceInput()) }
        for _ in 0..<1_800 where race.phase == .racing {
            let target = race.opponents.min { abs($0.progress - race.player.progress) < abs($1.progress - race.player.progress) }!
            let aim = race.track.sample(at: race.player.lastAlong + 14)
            let delta = aim.position + aim.right * target.lateral - race.player.position
            race.step(step, input: RaceInput(steering: max(-1, min(1, raceAngle(atan2(delta.x, delta.y) - race.player.heading) * 2.6)), throttle: 1))
        }
        XCTAssertGreaterThan(race.playerContactCount, 0)
        for car in [race.player] + race.opponents {
            let gap = (car.progress - car.lastAlong).truncatingRemainder(dividingBy: race.track.length)
            XCTAssertLessThan(min(abs(gap), race.track.length - abs(gap)), 0.01)
        }
        let parked = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        for _ in 0..<(230 * 60) { parked.step(step, input: RaceInput()) }
        XCTAssertEqual(parked.phase, .finished)
        XCTAssertEqual(parked.result?.completed, false)
        XCTAssertEqual(parked.result?.reward, 0)
    }

    func testReturningToTheTrackNeverLandsOnARival() {
        let race = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        for _ in 0..<181 { race.step(step, input: RaceInput()) }
        for _ in 0..<40 {
            for _ in 0..<30 { race.step(step, input: RaceInput(throttle: 1)) }
            guard race.phase == .racing else { return }
            race.resetCar()
            for rival in race.opponents { XCTAssertGreaterThan(simd_distance(rival.position, race.player.position), 2.6) }
        }
    }

    func testHoldingNitroOnAnEmptyTankWaitsForARefillOrANewPress() {
        let race = RaceSimulation(trackID: 2, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
        for _ in 0..<181 { race.step(step, input: RaceInput()) }
        var pilot = RaceAutopilot(race, pace: 0.8)
        var starts = [Double]()
        var lowest = 1.0
        for _ in 0..<3_600 {
            let before = race.player
            var input = pilot.input(race)
            input = RaceInput(steering: input.steering, throttle: 1, nitro: true)
            race.step(step, input: input)
            lowest = min(lowest, race.player.nitro)
            guard race.player.boosting, !before.boosting else { continue }
            XCTAssertGreaterThan(before.nitro, RaceHandling.nitroMinimum)
            if before.nitro < 0.3 { starts.append(race.elapsed) }
        }
        XCTAssertLessThan(lowest, 0.01, "The tank must run dry for this to prove anything")
        for (first, next) in zip(starts, starts.dropFirst()) { XCTAssertGreaterThan(next - first, 0.5, "at \(next) s") }

        for _ in 0..<600 where race.player.boosting || race.player.nitro > 0.01 { race.step(step, input: RaceInput(throttle: 1, nitro: true)) }
        for _ in 0..<600 where race.player.nitro < 0.08 {
            race.step(step, input: RaceInput(throttle: 1, nitro: true))
            XCTAssertFalse(race.player.boosting, "The held button waits for a real refill")
        }
        race.step(step, input: RaceInput(throttle: 1))
        race.step(step, input: RaceInput(throttle: 1, nitro: true))
        XCTAssertTrue(race.player.boosting, "A new press uses what is left")
    }

    func testTheShortestTapStartsASlideAtEverySpeed() {
        for speed in [12.0, 20, 30, 40] {
            let race = straight(speed: speed)
            race.place(along: 20, lateral: -5, speed: speed)
            for frame in 0..<36 { race.step(step, input: RaceInput(steering: 0.72, throttle: 1, drift: frame == 0)) }
            XCTAssertGreaterThan(race.player.slip, 0.28, "\(speed)")
            XCTAssertTrue(race.player.tailLoose)
        }
    }

    @MainActor
    func testAutomaticThrottleDriftClearsBothTightCoastBendsAtTouchRates() {
        checkCoastBends(drifting: true)
    }

    @MainActor
    func testHoldingDirectionWithoutDriftingClearsBothTightCoastBends() {
        for steering in Steering.allCases { checkCoastBends(drifting: false, steering: steering) }
    }

    private enum Steering: CaseIterable { case button, slider, keyboard }

    @MainActor
    private func holdDirection(_ sign: Double, using steering: Steering, on controls: RaceControls) {
        if steering == .slider {
            controls.setup.method = .slider
            controls.steer(to: -CGFloat(sign) * controls.sliderReach)
        } else {
            controls.set(sign > 0 ? .left : .right, pressed: true, keyboard: steering == .keyboard)
        }
    }

    @MainActor
    private func checkCoastBends(drifting: Bool, steering: Steering = .button) {
        let controls = RaceControls(frame: CGRect(x: 0, y: 0, width: 792, height: 406))
        if steering == .slider { controls.setup.method = .slider }
        controls.layoutIfNeeded()
        for (start, end) in [(548.0, 598.0), (1_248.0, 1_302.0)] {
            for speed in [90.0, 120.0] {
                for fps in [30, 60, 120] {
                    let race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
                    let dt = 1 / Double(fps)
                    for _ in 0...3 * fps { race.step(dt, input: RaceInput()) }
                    race.place(along: start - 5, lateral: 0, speed: speed / 3.6)
                    let sign = race.track.curvature(at: (start + end) / 2) > 0 ? 1.0 : -1.0
                    let exit = race.track.sample(at: end + 3).forward
                    let target = atan2(exit.x, exit.y)
                    holdDirection(sign, using: steering, on: controls)
                    if drifting { controls.set(.drift, pressed: true) }
                    var turning = true
                    var peakSlip = 0.0
                    for _ in 0..<(8 * fps) {
                        let car = race.player
                        let travel = atan2(car.velocity.x, car.velocity.y)
                        if turning && (raceAngle(target - travel) * sign < 0.035 || car.lastAlong >= end - 1) {
                            turning = false
                            controls.releaseAll()
                        }
                        controls.forwardSpeed = car.speed
                        race.step(dt, input: controls.consumeInput())
                        peakSlip = max(peakSlip, race.player.slip * sign)
                        if race.player.touchingWall || race.collisionCount > 0 || race.player.lastAlong >= end + 12 { break }
                    }
                    controls.releaseAll()
                    let run = "\(steering), \(start) m, \(speed) km/h, \(fps) Hz"
                    if drifting { XCTAssertGreaterThan(peakSlip, 0.2, run) }
                    else { XCTAssertLessThan(peakSlip, 0.12, run) }
                    XCTAssertFalse(race.player.touchingWall, run)
                    XCTAssertEqual(race.collisionCount, 0, run)
                    XCTAssertGreaterThanOrEqual(race.player.lastAlong, end + 12, run)
                }
            }
        }
    }

    @MainActor
    func testDriftEasesOnlyAutomaticThrottleWhenTurningIntoATightBend() {
        let race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
        let handling = RaceHandling(track: race.track, mode: .drift)
        func slide(_ from: RaceCar, toward side: Double, automatic: Bool) -> RaceCar {
            var car = from
            for _ in 0..<36 {
                let steer = side * RaceControls.touchSteeringScale(for: car.speed)
                let input = RaceInput(steering: steer, throttle: 1, drift: true, automaticThrottle: automatic)
                _ = handling.advance(&car, input: input, canReverse: true, playerControlled: true, dt: 1.0 / 120)
            }
            return car
        }
        race.place(along: 543, lateral: 0, speed: 120 / 3.6)
        let side = race.track.curvature(at: 573) > 0 ? 1.0 : -1.0
        let entry = slide(race.player, toward: side, automatic: true)
        let travel = atan2(entry.velocity.x, entry.velocity.y)
        XCTAssertGreaterThan(raceAngle(travel - race.player.heading) * side, 9 * .pi / 180)
        XCTAssertGreaterThan(entry.slip * side, 0.3)
        XCTAssertLessThan(entry.speed, slide(race.player, toward: side, automatic: false).speed - 0.5)
        race.place(along: 45, lateral: 0, speed: 120 / 3.6)
        for (car, direction) in [(entry, -side), (race.player, side)] {
            XCTAssertEqual(slide(car, toward: direction, automatic: true).speed,
                           slide(car, toward: direction, automatic: false).speed, accuracy: 0.0001)
        }
    }

    func testCleanExitAddsThrustUntilBrakingOrDriftingAgain() {
        let race = straight(speed: 26, mode: .free)
        for _ in 0..<75 { race.step(step, input: RaceInput(steering: 0.72, throttle: 1, drift: true)) }
        for _ in 0..<30 where race.player.exitBoost == 0 { race.step(step, input: RaceInput(throttle: 1)) }
        XCTAssertGreaterThan(race.player.exitBoost, 0)
        let handling = RaceHandling(track: race.track, mode: .free)
        func next(_ input: RaceInput, from car: RaceCar) -> RaceCar {
            var result = car
            _ = handling.advance(&result, input: input, canReverse: true, playerControlled: true, dt: step)
            return result
        }
        var plain = race.player
        plain.exitBoost = 0
        let throttle = RaceInput(throttle: 1)
        let gain = next(throttle, from: race.player).speed - next(throttle, from: plain).speed
        XCTAssertGreaterThan(gain / step, 9)
        XCTAssertEqual(next(RaceInput(brake: 1), from: race.player).exitBoost, 0)
        XCTAssertEqual(next(RaceInput(steering: 0.72, throttle: 1, drift: true), from: race.player).exitBoost, 0)
        race.resetCar()
        XCTAssertEqual(race.player.exitBoost, 0)
        XCTAssertEqual(race.player.driftCharge, 0)
    }

    func testResetAndGrazingTheRailCancelABankedExit() {
        let drift = RaceInput(steering: 0.72, throttle: 1, drift: true)
        for reset in [true, false] {
            let race = straight(speed: 20)
            race.place(along: 20, lateral: -1, speed: 20, angle: -0.65)
            for _ in 0..<60 where race.player.driftCharge <= RaceHandling.exitCharge { race.step(step, input: drift) }
            XCTAssertGreaterThan(race.player.driftCharge, RaceHandling.exitCharge)
            if reset {
                race.resetCar()
            } else {
                for _ in 0..<30 where !race.player.touchingWall { race.step(step, input: drift) }
                XCTAssertTrue(race.player.touchingWall)
                XCTAssertEqual(race.collisionCount, 0)
            }
            XCTAssertEqual(race.player.driftCharge, 0)
            XCTAssertEqual(race.player.exitBoost, 0)
            for _ in 0..<36 {
                race.step(step, input: RaceInput(throttle: 1))
                XCTAssertEqual(race.player.exitBoost, 0)
            }
        }
    }

    func testAHeldSlideRewardsTheExitAndATapDoesNot() {
        func exit(slide: Int, throttle: Double = 1) -> (boost: Double, gained: Double) {
            let race = straight(speed: 26, mode: .free)
            for _ in 0..<slide { race.step(step, input: RaceInput(steering: 0.72, throttle: 1, drift: true)) }
            var most = 0.0
            for _ in 0..<30 {
                race.step(step, input: RaceInput(throttle: throttle))
                most = max(most, race.player.exitBoost)
            }
            let before = race.player.speed
            for _ in 0..<20 { race.step(step, input: RaceInput(throttle: throttle)) }
            return (most, race.player.speed - before)
        }
        let held = exit(slide: 75), tap = exit(slide: 12), lifted = exit(slide: 75, throttle: 0)
        XCTAssertGreaterThan(held.boost, 0.35)
        XCTAssertLessThanOrEqual(held.boost, 0.61)
        XCTAssertEqual(tap.boost, 0)
        XCTAssertEqual(lifted.boost, 0)
        XCTAssertGreaterThan(held.gained, tap.gained + 0.5)
        let hit = straight(speed: 26)
        hit.place(along: 40, lateral: 5, speed: 30, angle: 0.4)
        for _ in 0..<60 { hit.step(step, input: RaceInput(steering: -0.7, throttle: 1, drift: true)) }
        XCTAssertGreaterThan(hit.collisionCount, 0)
        XCTAssertEqual(hit.player.exitBoost, 0)
    }

    func testOneTowEarnsOneSlipstreamHoweverManyCarsAreAhead() {
        let track = RaceTrack.with(id: 2)
        func car(_ progress: Double, draft: Double = 0) -> RaceCar {
            let sample = track.sample(at: progress)
            var car = RaceCar(vehicleID: 0, position: sample.position, velocity: sample.forward * 30,
                              heading: atan2(sample.forward.x, sample.forward.y), progress: progress, lastAlong: progress)
            car.draft = draft
            return car
        }
        let field = [car(28), car(35), car(41)]
        var tracker = RaceSkillTracker(player: car(20), opponents: field, track: track)
        let earned = (0..<600).flatMap { _ in tracker.update(player: car(20, draft: 1), opponents: field, track: track, lap: 1, hitRail: false, dt: step) }
        XCTAssertEqual(earned.filter { $0 == .slipstream }.count, 1)
    }

    func testRivalsBurnNitroInCleanBursts() {
        for track in RaceTrack.catalog {
            let race = RaceSimulation(trackID: track.id, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
            var pilot = RaceAutopilot(race, pace: 0.8)
            var changes = [[Double]](repeating: [], count: 3)
            var bursts = 0
            while race.phase == .countdown || race.phase == .racing {
                let before = race.opponents.map(\.boosting)
                race.step(step, input: pilot.input(race))
                for index in 0..<3 where race.opponents[index].boosting != before[index] {
                    changes[index].append(race.elapsed)
                    bursts += 1
                }
            }
            XCTAssertGreaterThan(bursts, 3, track.name)
            for list in changes {
                for (first, later) in zip(list, list.dropFirst(4)) { XCTAssertGreaterThan(later - first, 1, "\(track.name) at \(later) s") }
            }
        }
    }

    func testCarsRollOutAfterTheFinishWithoutTouchingTheResult() {
        for track in RaceTrack.catalog {
            for mode in RaceMode.events {
                let race = RaceSimulation(trackID: track.id, mode: mode, vehicleID: 4, upgrades: UpgradeState())
                RaceAutopilot.drive(race, pace: 0.82)
                XCTAssertEqual(race.phase, .finished)
                _ = race.consumeEvents()
                let result = race.result, elapsed = race.elapsed, score = race.driftScore, place = race.ranking, hits = race.collisionCount
                let entry = race.player.speed, from = race.player.progress
                var last = race.player
                for _ in 0..<720 {
                    race.step(step, input: RaceInput(brake: 0.35))
                    for car in [race.player] + race.opponents {
                        let near = track.nearest(to: car.position)
                        XCTAssertLessThan(abs(near.lateral), track.halfWidth + 0.2)
                    }
                    XCTAssertLessThan(simd_distance(race.player.position, last.position), 1.4)
                    XCTAssertLessThan(last.speed - race.player.speed, 1.2, "\(track.name) \(mode)")
                    last = race.player
                }
                XCTAssertGreaterThan(race.player.progress - from, entry * 0.9, "\(track.name) \(mode)")
                XCTAssertLessThan(race.player.speed, 0.5)
                XCTAssertEqual(race.result, result)
                XCTAssertEqual(race.elapsed, elapsed)
                XCTAssertEqual(race.driftScore, score)
                XCTAssertEqual(race.ranking, place)
                XCTAssertEqual(race.collisionCount, hits)
                XCTAssertTrue(race.consumeEvents().isEmpty)
            }
        }
    }

    func testRivalsNeverTouchThePlayersCarParkedAfterTheFinish() {
        for (trackID, seed) in [(0, UInt64(1)), (4, 195), (4, 9), (2, 31)] {
            let race = RaceSimulation(trackID: trackID, mode: .circuit, vehicleID: 0, upgrades: UpgradeState(), seed: seed)
            var pilot = RaceAutopilot(race, pace: 0.78)
            for _ in 0..<(300 * 60) where race.phase != .finished { race.step(step, input: pilot.input(race)) }
            XCTAssertEqual(race.phase, .finished)
            for _ in 0..<(8 * 60) { race.step(step, input: RaceInput(brake: 0.35)) }
            let parked = race.player
            XCTAssertLessThan(parked.speed, 0.05)
            for _ in 0..<(120 * 60) {
                race.step(step, input: RaceInput(brake: 0.35))
                guard race.player.speed < 0.2 else { return XCTFail("track \(trackID) seed \(seed): pushed at \(race.player.speed) m/s") }
            }
            XCTAssertLessThan(simd_distance(race.player.position, parked.position), 0.05)
        }
    }

    func testRivalPaintIsVividUniqueAndNeverThePlayersColour() {
        for track in RaceTrack.catalog {
            XCTAssertEqual(Set(track.rivals.map(\.vehicleID)).count, 3, track.name)
            for own in RacePaint.catalog.indices {
                let paints = RaceRival.paints(for: track.rivals, avoiding: own)
                XCTAssertEqual(paints.count, 3)
                for (index, paint) in paints.enumerated() {
                    XCTAssertFalse(RacePaint.alike(paint, own), "\(track.name): \(RacePaint.catalog[paint].name) against \(RacePaint.catalog[own].name)")
                    for other in paints[(index + 1)...] { XCTAssertFalse(RacePaint.alike(paint, other), track.name) }
                    var brightness = CGFloat(0)
                    RacePaint.catalog[paint].color.getHue(nil, saturation: nil, brightness: &brightness, alpha: nil)
                    XCTAssertGreaterThan(brightness, 0.5, track.name)
                }
            }
        }
        XCTAssertEqual(Set(RaceTrack.catalog.flatMap(\.rivals).map(\.vehicleID)).count, 13)
        XCTAssertTrue(RacePaint.alike(0, 15))
        XCTAssertTrue(RacePaint.alike(4, 11))
        XCTAssertTrue(RacePaint.alike(0, 2))
        XCTAssertFalse(RacePaint.alike(0, 9))
        XCTAssertFalse(RacePaint.alike(4, 12))
    }

    func testLeaningIntoRailOnlyRaisesThresholdForRecentScrapes() {
        let track = RaceTrack.with(id: 2)
        let handling = RaceHandling(track: track, mode: .checkpoint)
        let sample = track.sample(at: 60)
        let heading = atan2(sample.forward.x, sample.forward.y) + asin(4.0 / 30)
        let edge = handling.railLimit(heading: heading, road: sample.forward) - 0.003
        for gap in [nil, 0.1, 3.0] {
            for turn in [0.0, 0.8] {
                var car = RaceCar(vehicleID: 0, position: sample.position + sample.right * edge,
                                  heading: heading, progress: 60, lastAlong: 60, lateral: edge)
                car.velocity = car.forward * 30
                if let gap { car.railTime = gap }
                let hit = handling.advance(&car, input: RaceInput(steering: turn, throttle: 1), canReverse: true, dt: step / 2)
                XCTAssertTrue(hit.touching)
                XCTAssertEqual(hit.counted, gap != 0.1 || turn == 0)
                XCTAssertEqual(car.integrity < 1, hit.counted)
            }
        }
    }

    func testContactClearsBrushSpeedSoTheNextSlowPassIsNotANearMiss() {
        let race = straight(speed: 30)
        let car = race.player
        let side = SIMD2(car.forward.y, -car.forward.x)
        var tracker = RaceSkillTracker(player: car, opponents: [car], track: race.track)
        func pass(_ lateral: Double, closing: Double) -> [RaceSkill] {
            var rival = car
            rival.position += side * lateral
            rival.velocity -= car.forward * closing
            return tracker.update(player: car, opponents: [rival], track: race.track, lap: 1, hitRail: false, dt: step)
        }
        _ = pass(3, closing: 8)
        tracker.touched(0)
        for _ in 0..<90 { _ = pass(7, closing: 2) }
        _ = pass(3, closing: 2)
        XCTAssertFalse(pass(7, closing: 2).contains(.nearMiss))
        _ = pass(3, closing: 8)
        XCTAssertTrue(pass(7, closing: 8).contains(.nearMiss))
    }

    func testShallowDriftScrapeDoesNotDependOnSteeringDirection() {
        let track = RaceTrack.with(id: 2)
        let handling = RaceHandling(track: track, mode: .drift)
        let sample = track.sample(at: 60)
        let heading = atan2(sample.forward.x, sample.forward.y) + 0.4
        let limit = handling.railLimit(heading: heading, road: sample.forward)
        for turn in [-0.8, 0.8] {
            for closing in [2.3, 4.0] {
                var car = RaceCar(vehicleID: 0, position: sample.position + sample.right * limit, velocity: sample.forward * 32 + sample.right * closing,
                                  heading: heading, slip: 0.32, progress: 60, lastAlong: 60, lateral: limit)
                car.railTime = 3
                let hit = handling.advance(&car, input: RaceInput(steering: turn, throttle: 1, drift: true), canReverse: true, dt: step / 2)
                XCTAssertTrue(hit.touching)
                XCTAssertEqual(hit.counted, closing == 4)
            }
        }
    }

    private func straight(speed: Double, mode: RaceMode = .drift) -> RaceSimulation {
        let race = RaceSimulation(trackID: 2, mode: mode, vehicleID: 0, upgrades: UpgradeState())
        for _ in 0..<181 { race.step(step, input: RaceInput()) }
        race.place(along: 20, lateral: 0, speed: speed)
        return race
    }
}
