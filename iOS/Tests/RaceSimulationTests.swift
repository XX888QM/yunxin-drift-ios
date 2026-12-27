import XCTest
import simd
@testable import YunxinDrift

final class RaceSimulationTests: XCTestCase {
    func testTracksAreClosedSmoothAndDistinct() {
        XCTAssertEqual(RaceTrack.catalog.count, 5)
        for track in RaceTrack.catalog {
            XCTAssertGreaterThan(track.length, 600)
            XCTAssertLessThan(simd_distance(track.sample(at: 0).position, track.sample(at: track.length).position), 0.001)
            for i in 0..<100 {
                let sample = track.sample(at: Double(i) * track.length / 100)
                XCTAssertEqual(simd_length(sample.forward), 1, accuracy: 0.0001)
                XCTAssertLessThan(track.nearest(to: sample.position).distance, 0.01)
            }
        }
        XCTAssertNotEqual(RaceTrack.catalog[0].length, RaceTrack.catalog[1].length)
    }

    func testTerrainCarriesTheRoadAndSettlesToItsBase() {
        for track in RaceTrack.catalog {
            let terrain = RaceTerrain(track: track)
            for i in 0..<200 {
                let sample = track.sample(at: Double(i) * track.length / 200)
                XCTAssertEqual(terrain.height(at: sample.position), sample.height - RaceTerrain.verge, accuracy: 0.6,
                               "track \(track.id) at \(i)")
            }
            let far = terrain.maximum + SIMD2(repeating: terrain.reach)
            XCTAssertEqual(terrain.height(at: far), terrain.base, accuracy: 0.001)
            XCTAssertLessThanOrEqual(terrain.base, (track.heights.min() ?? 0) - RaceTerrain.verge + 0.001,
                                     "track \(track.id): the plain never rises above the road")
        }
    }

    func testCountdownPauseAndInvalidDeltaDoNotMoveCar() {
        let race = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        let start = race.player.position
        race.step(0.1, input: RaceInput(throttle: 1))
        XCTAssertEqual(race.player.position, start)
        race.pause()
        let remaining = race.countdown
        for _ in 0..<100 { race.step(0.1, input: RaceInput(throttle: 1)) }
        XCTAssertEqual(race.countdown, remaining)
        race.resume()
        race.step(.infinity, input: RaceInput(steering: .nan, throttle: .infinity))
        XCTAssertEqual(race.player.position, start)
        XCTAssertTrue(race.player.heading.isFinite)
    }

    func testThrottleBrakesAndSteeringHavePhysicalEffects() {
        let race = makeStartedRace()
        for _ in 0..<90 { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
        let speed = race.player.speed
        XCTAssertGreaterThan(speed, 8)
        let heading = race.player.heading
        for _ in 0..<20 { race.step(1.0 / 60, input: RaceInput(steering: 0.5, throttle: 1, drift: true)) }
        XCTAssertNotEqual(race.player.heading, heading)
        XCTAssertGreaterThan(abs(race.player.slip), 0.01)
        for _ in 0..<90 { race.step(1.0 / 60, input: RaceInput(brake: 1)) }
        XCTAssertLessThan(race.player.speed, speed)
    }

    func testDriftBuildsAndReleasesProgressively() {
        let race = makeStartedRace()
        for _ in 0..<120 { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
        for _ in 0..<36 { race.step(1.0 / 60, input: RaceInput(steering: 0.6, throttle: 1, drift: true)) }
        XCTAssertGreaterThan(race.player.driftAmount, 0.5)
        XCTAssertGreaterThan(abs(race.player.slip), 0.05)
        let driftSlip = abs(race.player.slip)

        for _ in 0..<48 { race.step(1.0 / 60, input: RaceInput(steering: -0.6, throttle: 0.35)) }
        XCTAssertLessThan(abs(race.player.slip), driftSlip)
        XCTAssertLessThan(abs(race.player.steering), 0.61)

        for _ in 0..<90 { race.step(1.0 / 60, input: RaceInput()) }
        XCTAssertLessThan(race.player.driftAmount, 0.05)
        XCTAssertLessThan(abs(race.player.slip), 0.08)

        race.resetCar()
        XCTAssertEqual(race.player.driftAmount, 0)
    }

    func testDriftSwingsInAndFlicksOverInsteadOfSnapping() {
        let race = makeStartedRace()
        for _ in 0..<120 { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
        for _ in 0..<3 { race.step(1.0 / 60, input: RaceInput(steering: 1, throttle: 1, drift: true)) }
        XCTAssertLessThan(abs(race.player.slip), 0.2)
        for _ in 0..<15 { race.step(1.0 / 60, input: RaceInput(steering: 1, throttle: 1, drift: true)) }
        let held = race.player.slip
        XCTAssertGreaterThan(abs(held), 0.45)
        for _ in 0..<6 { race.step(1.0 / 60, input: RaceInput(steering: -1, throttle: 1, drift: true)) }
        XCTAssertGreaterThan(race.player.slip * held, 0)
        XCTAssertLessThan(abs(race.player.slip), abs(held))
    }

    func testPoweredDriftSeparatesVelocityFromHeadingAndCountersteersOut() {
        let race = makeStartedRace(mode: .free)
        let step = 1.0 / 60
        for _ in 0..<156 { race.step(step, input: RaceInput(throttle: 1)) }
        let entry = race.player
        let slide = RaceInput(steering: -0.72, throttle: 1, drift: true)
        for _ in 0..<3 { race.step(step, input: slide) }
        XCTAssertLessThan(abs(race.player.slip), 0.10, "The rear should initially resist rotation")
        for _ in 0..<96 { race.step(step, input: slide) }
        let sideways = race.player
        let travel = atan2(sideways.velocity.x, sideways.velocity.y)
        XCTAssertEqual(sideways.slip, raceAngle(sideways.heading - travel), accuracy: 0.0001)
        XCTAssertLessThan(sideways.slip, -0.58, "A held touch must sustain more than 33 degrees of slip")
        XCTAssertGreaterThan(abs(raceAngle(travel - entry.heading)), 1, "The actual path must curve")
        XCTAssertGreaterThan(sideways.cornerLoad, 0.65)
        XCTAssertLessThan(sideways.speed, entry.speed - 1)
        let angle = sideways.slip
        race.pause()
        race.step(step, input: RaceInput(brake: 1))
        XCTAssertEqual(race.player.swingRate, sideways.swingRate)
        XCTAssertEqual(race.player.slip, angle)
        race.resume()
        for _ in 0..<12 { race.step(step, input: RaceInput(steering: 0.72, throttle: 1, drift: true)) }
        XCTAssertGreaterThan(race.player.slip, angle + 0.3)
        XCTAssertLessThan(race.player.slip, 0, "Countersteer should catch the slide before crossing over")
        for _ in 0..<33 { race.step(step, input: RaceInput(throttle: 1)) }
        XCTAssertFalse(race.player.tailLoose)
        XCTAssertLessThan(abs(race.player.slip), 0.025)
        XCTAssertEqual(race.collisionCount, 0)
    }

    func testSlidingPowerAndLiftRespondDifferentlyAndResetClearsMomentum() {
        func entry() -> RaceSimulation {
            let race = makeStartedRace(mode: .free)
            for _ in 0..<156 { race.step(1 / 60, input: RaceInput(throttle: 1)) }
            for _ in 0..<33 { race.step(1 / 60, input: RaceInput(steering: -0.72, throttle: 1, drift: true)) }
            return race
        }
        let powered = entry(), lifted = entry()
        for _ in 0..<32 {
            powered.step(1 / 60, input: RaceInput(steering: -0.72, throttle: 1, drift: true))
            lifted.step(1 / 60, input: RaceInput(steering: -0.72, drift: true))
        }
        XCTAssertGreaterThan(abs(powered.player.slip), abs(lifted.player.slip) + 0.1)
        XCTAssertGreaterThan(powered.player.speed, lifted.player.speed + 2)
        XCTAssertTrue(powered.player.tailLoose)
        XCTAssertGreaterThan(abs(powered.player.yawRate), 0.2)
        powered.resetCar()
        XCTAssertFalse(powered.player.tailLoose)
        XCTAssertEqual(powered.player.yawRate, 0)
        XCTAssertEqual(powered.player.swingRate, 0)
        XCTAssertEqual(powered.player.slip, 0)
    }

    func testFreeDriveNeverEndsOrWrecksAndIsNotACareerEvent() {
        let race = makeStartedRace(mode: .free)
        XCTAssertTrue(race.opponents.isEmpty)
        for _ in 0..<(120 * 60) { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
        XCTAssertGreaterThan(race.collisionCount, 0)
        XCTAssertEqual(race.phase, .racing)
        XCTAssertNil(race.result)
        XCTAssertEqual(race.player.integrity, 1)
        XCTAssertFalse(RaceMode.events.contains(.free))
        XCTAssertEqual(RaceMode.events.count * 3 * RaceTrack.catalog.count, 45)
    }

    func testTireSlipIntensityMatchesVisibleDriftThreshold() {
        let race = makeStartedRace(mode: .free)
        for _ in 0..<120 { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
        XCTAssertEqual(race.player.tireSlipIntensity, 0, accuracy: 0.001)
        for _ in 0..<60 { race.step(1.0 / 60, input: RaceInput(steering: 0.7, throttle: 1, drift: true)) }
        XCTAssertGreaterThan(race.player.tireSlipIntensity, 0.12)
        XCTAssertEqual(race.player.tireSlipIntensity,
                       min(1, max(0, (abs(race.player.slip) - 0.07) * 2.3) * min(1, race.player.speed / 18)),
                       accuracy: 0.0001)
    }

    func testCountersteerWhileDriftingReducesSlipAgainstSameDirectionInput() {
        func preparedRace() -> (race: RaceSimulation, turn: Double) {
            let entry = raceAtCornerEntry()
            holdDrift(entry.race, turn: entry.turn, frames: 24)
            return entry
        }

        let sameDirection = preparedRace()
        let countersteer = preparedRace()
        for _ in 0..<12 {
            sameDirection.race.step(1.0 / 60, input: RaceInput(steering: 0.6 * sameDirection.turn, throttle: 0.35, drift: true))
            countersteer.race.step(1.0 / 60, input: RaceInput(steering: -0.6 * countersteer.turn, throttle: 0.35, drift: true))
        }
        XCTAssertGreaterThan(sameDirection.race.driftScore, 0)
        XCTAssertGreaterThan(countersteer.race.driftScore, 0)
        XCTAssertLessThan(abs(countersteer.race.player.slip), abs(sameDirection.race.player.slip))
    }

    func testCarryingAChainIntoTheNextCornerLinksItButOneCornerCannotLinkWithItself() {
        let (single, turn) = raceAtCornerEntry()
        holdDrift(single, turn: turn, frames: 24)
        XCTAssertGreaterThan(single.driftScore, 0)
        XCTAssertLessThanOrEqual(single.cornersLinked, 1)

        let race = makeStartedRace(trackID: 2, mode: .drift)
        var pilot = RaceAutopilot(race, pace: 0.8)
        var linked = false
        for frame in 0..<(70 * 60) {
            let comboBefore = race.combo
            let linksBefore = race.cornersLinked
            let bend = race.track.curvature(at: race.player.lastAlong + 10)
            if abs(bend) > 0.028, race.player.speed > 12 {
                let turn = bend > 0 ? 1.0 : -1.0
                race.step(1.0 / 60, input: RaceInput(steering: turn, throttle: 1, drift: true))
            } else {
                var input = pilot.input(race)
                input.drift = false
                race.step(1.0 / 60, input: input)
            }
            _ = frame
            if race.cornersLinked == linksBefore + 1 {
                XCTAssertGreaterThan(race.chainScore, 0)
                XCTAssertGreaterThanOrEqual(race.combo, min(5, comboBefore + 1), "Each link lifts the multiplier")
                linked = true
                break
            }
        }
        XCTAssertTrue(linked)
        XCTAssertLessThanOrEqual(race.collisionCount, 2)
    }

    func testWallImpactBanksAnActiveDriftChain() {
        let (race, turn) = raceAtCornerEntry()
        holdDrift(race, turn: turn, frames: 36)
        XCTAssertGreaterThan(race.driftScore + race.chainScore, 0)
        var liveChain = 0.0
        var total = 0.0
        for _ in 0..<600 where race.collisionCount == 0 {
            liveChain = race.chainScore
            total = race.driftScore
            race.step(1.0 / 60, input: RaceInput(steering: -turn, throttle: 1, nitro: true))
        }
        XCTAssertEqual(race.collisionCount, 1, "Steering away from the corner at full throttle must reach the outside wall")
        XCTAssertGreaterThan(race.driftScore, 0)
        XCTAssertGreaterThan(liveChain, 0)
        XCTAssertEqual(race.driftScore, total - liveChain * (1 - RaceSimulation.impactKeep), accuracy: 1)
        XCTAssertEqual(race.lastChainScore, liveChain * RaceSimulation.impactKeep, accuracy: 1)
        XCTAssertEqual(race.chainScore, 0)
    }

    func testWeavingDownAStraightScoresNothing() {
        let race = makeStartedRace(trackID: 2, mode: .drift)
        for _ in 0..<100 { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
        var slid = false
        for frame in 0..<110 {
            race.step(1.0 / 60, input: RaceInput(steering: ((frame + 11) / 22) % 2 == 0 ? -1 : 1, throttle: 1, drift: true))
            slid = slid || race.driftActive
        }
        XCTAssertTrue(slid, "The weave must really break traction for this to prove anything")
        XCTAssertLessThanOrEqual(race.collisionCount, 1)
        XCTAssertLessThan(race.driftScore, 80)
        XCTAssertEqual(race.combo, 1)
    }

    func testCirclingInsideOneBendDoesNotFarmPoints() {
        let track = RaceTrack.with(id: 2)
        let bend = stride(from: 0.0, to: track.length, by: 2).max { abs(track.curvature(at: $0)) < abs(track.curvature(at: $1)) } ?? 0
        let side = track.curvature(at: bend) > 0 ? 1.0 : -1.0
        var slid = 0.0
        for offset in [-8.0, 0, 8, 16] {
            let race = makeStartedRace(trackID: 2, mode: .drift)
            race.place(along: bend + offset, lateral: -side * 3, speed: 12)
            for _ in 0..<(90 * 60) where race.phase == .racing {
                race.step(1.0 / 60, input: RaceInput(steering: side, throttle: race.player.speed < 10.6 ? 1 : 0.35, drift: true))
                if race.driftActive { slid += 1.0 / 60 }
            }
            XCTAssertLessThan(race.driftScore, Double(track.driftStars[0]), "offset \(offset)")
        }
        XCTAssertGreaterThan(slid, 20, "The car must really circle for this to prove anything")
    }

    func testSlidingAgainstTheBendScoresNothing() {
        let (race, turn) = raceAtCornerEntry()
        var slid = false
        for _ in 0..<36 {
            race.step(1.0 / 60, input: RaceInput(steering: -turn, throttle: 1, drift: true))
            slid = slid || race.driftActive
        }
        XCTAssertTrue(slid, "The car must really slide for this to prove anything")
        XCTAssertEqual(race.driftScore, 0, accuracy: 0.001)
        XCTAssertEqual(race.chainScore, 0, accuracy: 0.001)
    }

    @MainActor
    func testSawingTheWheelNeverReachesThreeStarsOrATimedSlide() {
        for trackID in RaceTrack.catalog.indices {
            var best = 0.0
            for period in Array(stride(from: 0.4, through: 2.8, by: 0.4)) + [2.6] {
                for steerBack in [0.3, 0.45, 0.6, 1.0] {
                    let race = sawTheWheel(trackID: trackID, period: period, steerBack: steerBack)
                    XCTAssertLessThan(stars(race), 3, "track \(trackID) sawing every \(period) s, steer-back \(steerBack), "
                                      + "scored \(Int(race.driftScore))")
                    best = max(best, race.driftScore)
                }
            }
            let slide = heldSlides(trackID: trackID)
            XCTAssertEqual(stars(slide), 3, "track \(trackID) held slides scored \(Int(slide.driftScore))")
            XCTAssertGreaterThanOrEqual(slide.driftScore, best * 1.2, "track \(trackID) best sawing scored \(Int(best))")
        }
    }

    @MainActor
    func testSawingTheWheelNeverReachesThreeStarsOrOutscoresDriftingEveryBend() {
        for trackID in RaceTrack.catalog.indices {
            var saws = Self.reportedSaws
            for period in stride(from: 0.15, through: 1.75, by: 0.4) {
                for startSign in [1.0, -1.0] {
                    for correctionHold in [0, 0.1] { saws.append((period, startSign, correctionHold)) }
                }
            }
            var best = 0.0
            for saw in saws {
                let race = sawTheWheel(trackID: trackID, period: saw.period, startSign: saw.startSign, correctionHold: saw.correctionHold)
                XCTAssertLessThan(stars(race), 3, "track \(trackID) sawing every \(saw.period) s, first swing \(saw.startSign), "
                                  + "re-decides every \(saw.correctionHold) s, scored \(Int(race.driftScore))")
                best = max(best, race.driftScore)
            }
            let bends = driftEveryBend(trackID: trackID)
            for period in [0.35, 0.6, 1.1] {
                XCTAssertLessThan(sawTheWheel(trackID: trackID, period: period).driftScore, bends.driftScore,
                                  "track \(trackID) sawing every \(period) s")
            }
            let slide = heldSlides(trackID: trackID)
            XCTAssertEqual(stars(slide), 3, "track \(trackID) held slides scored \(Int(slide.driftScore))")
            XCTAssertGreaterThanOrEqual(slide.driftScore, best * 1.2, "track \(trackID) best sawing scored \(Int(best))")
        }
    }

    @MainActor
    func testFixedTouchInputWithLiveSpeedScalingCannotFarmThreeStars() {
        for track in 0...2 {
            for gate in [0.010, 0.012, 0.014, 0.016] {
                let race = runDriftTrial(trackID: track) { race, _ in
                    let car = race.player
                    let bend = race.track.curvature(at: car.lastAlong + 5 + car.speed * 0.25)
                    let drift = abs(bend) > gate
                    let demand = drift ? (bend > 0 ? 1.0 : -1.0) : flatOutInput(race).steering
                    let steer = touchButtons(demand, speed: car.speed)
                    return RaceInput(steering: steer, throttle: 1, drift: drift, automaticThrottle: true, steeringButton: steer != 0)
                }
                XCTAssertLessThan(stars(race), 3, "track \(track), gate \(gate)")
            }
        }
    }

    @MainActor
    func testJustHoldingTheButtonThroughEveryBendStaysBelowThreeStars() {
        for trackID in RaceTrack.catalog.indices {
            for (gate, reaction) in [(0.010, 0), (0.012, 6), (0.014, 0), (0.014, 12), (0.016, 15)] {
                let race = makeStartedRace(trackID: trackID, mode: .drift)
                var queue = [RaceInput]()
                for _ in 0..<(95 * 60) where race.phase == .racing {
                    let bend = race.track.curvature(at: race.player.lastAlong + 5 + race.player.speed * 0.25)
                    queue.append(abs(bend) > gate ? RaceInput(steering: bend > 0 ? 0.74 : -0.74, throttle: 1, drift: true) : flatOutInput(race))
                    race.step(1.0 / 60, input: queue.count > reaction ? queue.removeFirst() : RaceInput(throttle: 1))
                }
                XCTAssertLessThan(stars(race), 3, "track \(trackID), gate \(gate), reaction \(reaction): \(Int(race.driftScore)) with \(race.collisionCount) hits")
            }
        }
    }

    @MainActor
    func testDriftingEveryBendEarnsTwoStarsOnEveryCircuit() {
        for trackID in RaceTrack.catalog.indices {
            let race = driftEveryBend(trackID: trackID)
            XCTAssertGreaterThanOrEqual(stars(race), 2, "track \(trackID) scored \(Int(race.driftScore))")
        }
    }

    @MainActor
    func testDriftLessonReplaysTheThreeStarCoastRun() throws {
        let race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
        var driver = DriftLessonDriver(race: race)
        for frame in 0..<(93 * 60) {
            let input = driver.input(race)
            let scale = RaceControls.touchSteeringScale(for: race.player.speed)
            guard !input.nitro, input.automaticThrottle == (input.brake == 0),
                  input.throttle == (input.brake == 0 ? 1 : 0), input.steeringButton == (input.steering != 0),
                  input.steering == 0 || abs(input.steering) == scale, !input.drift || input.brake == 0 && input.steeringButton
            else { return XCTFail("Unexpected lesson input at frame \(frame)") }
            if (735...747).contains(frame) {
                XCTAssertEqual(input.brake, (736..<747).contains(frame) ? 1 : 0)
            }
            switch frame {
            case 762..<774, 783..<789, 826..<844:
                XCTAssertEqual(input.steering, -scale)
                XCTAssertTrue(input.drift)
            case 774..<783, 789..<797, 844:
                XCTAssertEqual(input.steering, scale)
                XCTAssertFalse(input.drift)
            default: break
            }
            if frame == 844 { XCTAssertEqual(Int(race.driftScore), 1_934) }
            race.step(1.0 / 60, input: input)
        }
        let result = try XCTUnwrap(race.result)
        XCTAssertTrue(result.completed)
        XCTAssertEqual(result.time, RaceSimulation.driftDuration)
        XCTAssertEqual(result.driftScore, 14_367)
        XCTAssertEqual(RaceObjectives.stars(for: result), 3)
        XCTAssertEqual(race.collisionCount, 0)
    }

    @MainActor
    func testDefaultTouchDriftingEarnsTwoStarsAndBeatsSawingAtEveryFrameRate() {
        var saws = Self.reportedSaws.map { (period: $0.period, sign: $0.startSign, hold: $0.correctionHold, steerBack: 0.6) }
        for period in [0.35, 0.6, 1.1] {
            saws.append((period, 1, 0, 0.6))
            saws.append((period, 1, 0, 1.0))
        }
        for sign in [-1.0, 1.0] {
            for period in [2.8, 3.0] { saws.append((period, sign, 0, 0.3)) }
        }
        for fps in [30, 60, 120] {
            for track in RaceTrack.catalog.indices {
                let normal = driftEveryBend(trackID: track, fps: fps, defaultTouch: true)
                let context = "track \(track) at \(fps) fps, normal \(Int(normal.driftScore))"
                XCTAssertGreaterThanOrEqual(stars(normal), 2, context)
                for saw in saws {
                    let race = sawTheWheel(trackID: track, period: saw.period, startSign: saw.sign, correctionHold: saw.hold,
                                           steerBack: saw.steerBack, fps: fps, defaultTouch: true)
                    XCTAssertLessThan(Int(race.driftScore), Int(normal.driftScore), "\(context), sawing \(saw)")
                    XCTAssertLessThan(stars(race), saw.steerBack == 1 ? 2 : 3, "\(context), sawing \(saw)")
                }
            }
        }
    }

    @MainActor
    func testBlindAlternatingDriftTapsStayBelowTwoStars() {
        for track in RaceTrack.catalog {
            for interval in [27, 45, 81] {
                var frame = 0
                let race = runDriftTrial(trackID: track.id) { race, _ in
                    let drift = frame % interval < interval / 3
                    let side = (frame / interval).isMultiple(of: 2) ? -1.0 : 1.0
                    frame += 1
                    return RaceInput(steering: drift ? touchButtons(side, speed: race.player.speed) : 0,
                                     throttle: 1, drift: drift, automaticThrottle: true, steeringButton: drift)
                }
                XCTAssertLessThan(Int(race.driftScore), track.driftStars[1], "\(track.name), interval \(interval)")
            }
        }
    }

    @MainActor
    func testPulsingTheBrakeCannotReplaceAControlledHarborSlide() {
        for interval in [10, 12] {
            var frame = 0
            let race = runDriftTrial(trackID: 4) { race, _ in
                let car = race.player
                let bend = race.track.curvature(at: car.lastAlong + 5 + car.speed * 0.25)
                let drift = abs(bend) > 0.010
                let steer = touchButtons(drift ? (bend > 0 ? 1 : -1) : flatOutInput(race).steering, speed: car.speed)
                let brake = frame % interval == 0
                frame += 1
                return RaceInput(steering: steer, throttle: brake ? 0 : 1, brake: brake ? 1 : 0, drift: drift,
                                 automaticThrottle: !brake, steeringButton: steer != 0)
            }
            XCTAssertTrue(race.result?.completed == true)
            XCTAssertLessThan(Int(race.driftScore), race.track.driftStars[2])
        }
    }

    @MainActor
    func testDriftStarVerdictsHoldAtThirtyAndOneHundredTwentyFps() {
        for fps in [30, 120] {
            for trackID in RaceTrack.catalog.indices {
                let context = "track \(trackID) at \(fps) fps"
                XCTAssertGreaterThanOrEqual(stars(driftEveryBend(trackID: trackID, fps: fps)), 2, "\(context) drifting every bend")
                XCTAssertEqual(stars(heldSlides(trackID: trackID, fps: fps)), 3, "\(context) held slides")
                XCTAssertGreaterThanOrEqual(stars(timedHandbrakeSlide(trackID: trackID, fps: fps)), 2, "\(context) timed handbrake taps")
                var saws = Self.reportedSaws.map { (period: $0.period, startSign: $0.startSign, correctionHold: $0.correctionHold, steerBack: 0.6) }
                for steerBack in [0.3, 0.45, 0.6] { saws.append((2.6, 1, 0, steerBack)) }
                for correctionHold in [0, 0.05] { saws.append((0.15, -1, correctionHold, 0.45)) }
                for saw in saws {
                    let race = sawTheWheel(trackID: trackID, period: saw.period, startSign: saw.startSign,
                                           correctionHold: saw.correctionHold, steerBack: saw.steerBack, fps: fps)
                    XCTAssertLessThan(stars(race), 3, "\(context) sawing \(saw), scored \(Int(race.driftScore))")
                }
            }
        }
    }

    @MainActor
    func testDriftScoreDoesNotDependOnFrameRateAndFreeDriveKeepsItsScoring() {
        let freeDrive = [30: 1406.2761985203886, 60: 1383.9618955999865, 120: 1383.9526914851845]
        for practice in [true, false] {
            let context = practice ? "practice pad" : "midnight first corner"
            let scores = [30, 60, 120].map { fps -> Double in
                let race = RaceSimulation(trackID: 2, mode: practice ? .free : .drift, vehicleID: 0, upgrades: UpgradeState())
                let dt = 1.0 / Double(fps)
                for _ in 0..<(3 * fps) { race.step(dt, input: RaceInput()) }
                let enter = practice ? 2.60 : 7.00
                let catchSlide = practice ? 4.25 : 9.10
                let release = practice ? 4.45 : 9.25
                for frame in 0..<Int((practice ? 5.0 : 10.5) * Double(fps)) {
                    let time = Double(frame) / Double(fps)
                    let sliding = time >= enter && time < release
                    let braking = !practice && time >= 6.60 && time < enter
                    let press = RaceControls.touchSteeringScale(for: race.player.speed)
                    race.step(dt, input: RaceInput(steering: sliding ? press * (time < catchSlide ? -1 : 1) : 0,
                                                   throttle: braking ? 0 : 1, brake: braking ? 1 : 0, drift: sliding))
                }
                XCTAssertEqual(race.collisionCount, 0, "\(context) at \(fps) fps")
                return race.driftScore
            }
            XCTAssertGreaterThan(scores[1], practice ? 0 : 2_000, context)
            for (fps, score) in zip([30, 60, 120], scores) {
                XCTAssertEqual(score, scores[1], accuracy: scores[1] * 0.05, "\(context) at \(fps) fps")
                if practice { XCTAssertEqual(score, freeDrive[fps] ?? 0, accuracy: 1e-6, "\(context) at \(fps) fps") }
            }
        }
    }

    func testDriftChainRequiresRealSlipAndBanksAfterTheLinkWindow() {
        let parked = makeStartedRace(mode: .drift)
        for _ in 0..<150 { parked.step(1.0 / 60, input: RaceInput(drift: true)) }
        XCTAssertEqual(parked.driftScore, 0, accuracy: 0.001)
        XCTAssertFalse(parked.driftActive)

        let (race, turn) = raceAtCornerEntry()
        holdDrift(race, turn: turn, frames: 28)
        XCTAssertTrue(race.driftActive)
        XCTAssertGreaterThan(race.driftScore, 0)
        let scored = race.driftScore
        for _ in 0..<220 { race.step(1.0 / 60, input: RaceInput(brake: 1)) }
        XCTAssertGreaterThanOrEqual(race.driftScore, scored)
        XCTAssertEqual(race.chainScore, 0, accuracy: 0.001)
    }

    func testDriftPointBonusDoesNotTriggerTheNitroRewardEarly() {
        let (race, turn) = raceAtCornerEntry()
        let awards = race.skillCounts[.driftBanked, default: 0]
        for _ in 0..<45 where race.chainScore < RaceSkillTracker.bankScore {
            holdDrift(race, turn: turn, frames: 1)
        }
        let points = race.chainScore
        XCTAssertGreaterThanOrEqual(points, RaceSkillTracker.bankScore)
        race.place(along: race.player.progress, lateral: 0, speed: 0)
        for _ in 0..<160 { race.step(1.0 / 60, input: RaceInput()) }
        XCTAssertEqual(race.lastChainScore, points, accuracy: 0.001)
        XCTAssertEqual(race.chainScore, 0)
        XCTAssertEqual(race.skillCounts[.driftBanked, default: 0], awards)
    }

    func testPauseAndResetPreserveThenClearDriftChain() {
        let (race, turn) = raceAtCornerEntry()
        holdDrift(race, turn: turn, frames: 36)
        XCTAssertGreaterThan(race.driftScore, 0)
        let chain = race.chainScore
        let total = race.driftScore
        race.pause()
        race.step(2, input: RaceInput(steering: -1, throttle: 1, drift: true))
        XCTAssertEqual(race.chainScore, chain, accuracy: 0.001)
        XCTAssertEqual(race.driftScore, total, accuracy: 0.001)
        race.resetCar()
        XCTAssertEqual(race.chainScore, 0, accuracy: 0.001)
        XCTAssertEqual(race.driftScore, total, accuracy: 0.001)
    }

    func testInvalidDeltaDoesNotAdvanceActiveRace() {
        let race = makeStartedRace()
        let elapsed = race.elapsed
        let position = race.player.position
        for delta in [Double.infinity, .nan, -0.1, 0] {
            race.step(delta, input: RaceInput(throttle: 1))
            XCTAssertEqual(race.elapsed, elapsed)
            XCTAssertEqual(race.player.position, position)
        }
    }

    func testBoostConsumesTankAndPauseClearsRaceClock() {
        let race = makeStartedRace()
        for _ in 0..<90 { race.step(1.0 / 60, input: RaceInput(throttle: 1, nitro: true)) }
        XCTAssertLessThan(race.player.nitro, 1)
        race.pause()
        let elapsed = race.elapsed
        let car = race.player.position
        race.step(10, input: RaceInput(throttle: 1))
        XCTAssertEqual(race.elapsed, elapsed)
        XCTAssertEqual(race.player.position, car)
    }

    func testEveryCircuitCanBeCompletedWithoutTeleporting() {
        for trackID in RaceTrack.catalog.indices {
            let race = makeStartedRace(trackID: trackID)
            RaceAutopilot.drive(race)
            XCTAssertEqual(race.phase, .finished, "track \(trackID), distance \(race.player.progress), speed \(race.player.speed)")
            XCTAssertTrue(race.result?.completed == true)
            XCTAssertGreaterThan(race.result?.time ?? 0, 30)
            XCTAssertTrue((1...4).contains(race.result?.position ?? 0))
            XCTAssertEqual(race.collisionCount, 0, "A driver who respects corner speeds stays off the walls on track \(trackID)")
            let result = race.result
            race.step(1, input: RaceInput(throttle: 1))
            XCTAssertEqual(race.result, result)
        }
    }

    @MainActor
    func testSteeringButtonsCanCompleteEveryCircuitWithoutDrifting() {
        for track in RaceTrack.catalog {
            let race = makeStartedRace(trackID: track.id, mode: .drift)
            for _ in 0..<(90 * 60) {
                if race.phase != .racing || race.player.progress >= track.length { break }
                let steer = touchButtons(flatOutInput(race).steering, speed: race.player.speed)
                race.step(1.0 / 60, input: RaceInput(steering: steer, throttle: 1, automaticThrottle: true, steeringButton: steer != 0))
            }
            XCTAssertGreaterThanOrEqual(race.player.progress, track.length, track.name)
            XCTAssertEqual(race.collisionCount, 0, track.name)
            XCTAssertEqual(race.driftScore, 0, track.name)
        }
    }

    func testCornersPunishADriverWhoNeverSlowsDown() {
        let careful = makeStartedRace(trackID: 1, mode: .drift)
        let careless = makeStartedRace(trackID: 1, mode: .drift)
        var pilot = RaceAutopilot(careful)
        for _ in 0..<(60 * 60) {
            careful.step(1.0 / 60, input: pilot.input(careful))
            if careless.phase == .racing { careless.step(1.0 / 60, input: flatOutInput(careless)) }
        }
        XCTAssertEqual(careful.collisionCount, 0)
        XCTAssertEqual(careful.player.integrity, 1)
        XCTAssertGreaterThan(careless.collisionCount, 2)
        XCTAssertLessThan(careless.player.integrity, 0.65)
        XCTAssertGreaterThan(careful.player.progress, careless.player.progress + 150)
    }

    func testDriftTurnsTighterThanGripAndShedsSpeed() {
        func turned(drift: Bool) -> (heading: Double, speed: Double) {
            let race = makeStartedRace(trackID: 2, mode: .drift)
            for _ in 0..<150 { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
            let heading = race.player.heading
            for _ in 0..<40 { race.step(1.0 / 60, input: RaceInput(steering: 1, throttle: 1, drift: drift)) }
            return (abs(raceAngle(race.player.heading - heading)), race.player.speed)
        }
        let gripping = turned(drift: false)
        let drifting = turned(drift: true)
        XCTAssertGreaterThan(drifting.heading, gripping.heading * 1.3)
        XCTAssertLessThan(drifting.speed, gripping.speed - 1)
    }

    func testContactWithAFinishingRivalDoesNotBlockLaterCleanCorners() {
        let race = makeStartedRace()
        var opponent = race.opponents[0]
        var tracker = RaceSkillTracker(player: race.player, opponents: [opponent], track: race.track)
        tracker.touched(0)
        opponent.finishTime = race.elapsed
        var earned = [RaceSkill]()
        for distance in 0..<Int(race.track.length) {
            race.place(along: Double(distance), lateral: 0, speed: 45)
            earned += tracker.update(player: race.player, opponents: [opponent], track: race.track, lap: 1, hitRail: false, dt: 1.0 / 45)
        }
        XCTAssertTrue(earned.contains(.cleanCorner))
        XCTAssertFalse(earned.contains(.overtake))
        XCTAssertFalse(earned.contains(.nearMiss))
    }

    func testOnlyProtectedOrFinishedCarsCanFadeOutOnContact() {
        let race = makeStartedRace()
        let rival = race.opponents[0]
        race.place(along: rival.lastAlong, lateral: rival.lateral, speed: 0)
        XCTAssertEqual(race.rivalVisibility(at: 0), 1)
        race.resetCar()
        race.place(along: rival.lastAlong, lateral: rival.lateral, speed: 0)
        XCTAssertEqual(race.rivalVisibility(at: 0), 0)
        race.place(along: rival.lastAlong - 12, lateral: rival.lateral, speed: 0)
        XCTAssertEqual(race.rivalVisibility(at: 0), 1)
    }

    func testFinishedOpponentDoesNotCollideOrProvideDraft() throws {
        let race = makeStartedRace()
        for _ in 0..<1_800 where race.opponents.contains(where: { $0.finishTime == nil }) {
            race.step(0.1, input: RaceInput())
        }
        let opponent = try XCTUnwrap(race.opponents.first)
        XCTAssertNotNil(opponent.finishTime)
        XCTAssertEqual(race.phase, .racing)
        let count = race.playerContactCount
        race.place(along: opponent.lastAlong, lateral: opponent.lateral, speed: 25)
        race.step(1.0 / 60, input: RaceInput(throttle: 1))
        XCTAssertEqual(race.playerContactCount, count)
        XCTAssertEqual(race.rivalVisibility(at: 0), 0)
        race.resetCar()
        XCTAssertEqual(race.player.lateral, 0, accuracy: 0.01)
        race.place(along: opponent.lastAlong, lateral: 0, speed: 25)
        var ghost = opponent
        ghost.position = race.player.position + race.player.forward * 9
        ghost.velocity = race.player.velocity
        XCTAssertEqual(RaceSkillTracker.draft(for: race.player, behind: [ghost], skipping: nil, dt: 0.1), 0)
        ghost.finishTime = nil
        XCTAssertGreaterThan(RaceSkillTracker.draft(for: race.player, behind: [ghost], skipping: nil, dt: 0.1), 0)
    }

    func testRivalsRunCleanRacesAndGoAroundAParkedPlayer() {
        for trackID in RaceTrack.catalog.indices {
            let race = makeStartedRace(trackID: trackID)
            for _ in 0..<(160 * 60) { race.step(1.0 / 60, input: RaceInput()) }
            XCTAssertEqual(race.playerContactCount, 0, "track \(trackID)")
            XCTAssertLessThan(abs(race.player.progress - Double(race.opponents.count) * -7), 0.5, "A parked player must not be shoved along")
            for rival in race.opponents {
                XCTAssertGreaterThan(rival.progress, race.track.length * 1.75, "track \(trackID): every rival keeps lapping")
                XCTAssertGreaterThan(rival.integrity, 0.85, "track \(trackID): rivals stay off the walls")
                XCTAssertNotNil(rival.finishTime)
            }
        }
    }

    func testRearEndingARivalDoesNotGlueTheCarsTogether() {
        let race = RaceSimulation(trackID: 2, mode: .circuit, vehicleID: 6, upgrades: UpgradeState(steer: 0, magnet: 3, revive: 0))
        for _ in 0..<181 { race.step(1.0 / 60, input: RaceInput()) }
        var contactTime: Double?
        var slowestAfterContact = Double.greatestFiniteMagnitude
        for _ in 0..<(12 * 60) {
            let target = race.opponents.min { abs($0.progress - race.player.progress) < abs($1.progress - race.player.progress) }!
            let aim = race.track.sample(at: race.player.lastAlong + 14)
            let delta = aim.position + aim.right * target.lateral - race.player.position
            let steering = min(1, max(-1, raceAngle(atan2(delta.x, delta.y) - race.player.heading) * 2.6))
            race.step(1.0 / 60, input: RaceInput(steering: steering, throttle: 1, nitro: true))
            if contactTime == nil, race.playerContactCount > 0 { contactTime = race.elapsed }
            if let contactTime, race.elapsed > contactTime + 1, race.elapsed < contactTime + 5 {
                slowestAfterContact = min(slowestAfterContact, race.player.speed)
            }
        }
        XCTAssertNotNil(contactTime, "The test must really run into the car ahead")
        XCTAssertGreaterThan(slowestAfterContact, 15, "A bump costs some speed; it must not pin both cars to a crawl")
    }

    func testCircuitDifficultyRewardsDrivingAndTheGarage() {
        func finish(trackID: Int, vehicleID: Int, pace: Double?, upgrades: UpgradeState = UpgradeState(), seed: UInt64 = 0) -> RaceSimulation {
            let race = RaceSimulation(trackID: trackID, mode: .circuit, vehicleID: vehicleID, upgrades: upgrades, seed: seed)
            if let pace {
                RaceAutopilot.drive(race, pace: pace)
            } else {
                for _ in 0..<(200 * 60) where race.phase == .countdown || race.phase == .racing {
                    race.step(1.0 / 60, input: flatOutInput(race))
                }
            }
            return race
        }
        let openings = (0..<15).filter { finish(trackID: 0, vehicleID: 0, pace: 0.88, seed: $0).result?.position == 1 }
        XCTAssertGreaterThanOrEqual(openings.count, 10, "\(openings)")
        XCTAssertGreaterThanOrEqual(finish(trackID: 2, vehicleID: 0, pace: 0.82).result?.position ?? 0, 3)
        let finale = RaceTrack.catalog.count - 1
        for trackID in RaceTrack.catalog.indices.dropLast() {
            XCTAssertEqual(finish(trackID: trackID, vehicleID: 6, pace: 0.82).result?.position, 1, "track \(trackID)")
        }
        XCTAssertGreaterThan(finish(trackID: finale, vehicleID: 6, pace: 0.82).result?.position ?? 0, 1)
        XCTAssertLessThanOrEqual(finish(trackID: finale, vehicleID: 6, pace: 0.82, upgrades: UpgradeState(steer: 3, magnet: 3, revive: 0)).result?.position ?? 4, 2)
        XCTAssertNotNil(finish(trackID: 0, vehicleID: 0, pace: nil).result)
        XCTAssertEqual(finish(trackID: 1, vehicleID: 0, pace: nil).phase, .wrecked)
        let careless = finish(trackID: 2, vehicleID: 0, pace: nil)
        XCTAssertTrue(careless.phase == .wrecked || careless.result?.position == 4)
    }

    func testStartingGridFitsBehindTheStripeOnEveryCircuit() {
        for track in RaceTrack.catalog {
            let lane = RaceLane(track: track)
            for mode in RaceMode.events {
                let race = RaceSimulation(trackID: track.id, mode: mode, vehicleID: 0, upgrades: UpgradeState())
                let field = race.opponents + [race.player]
                for (index, car) in field.enumerated() {
                    let slot = RaceTrack.gridSlot(index)
                    let frame = lane.frame(at: slot.along)
                    XCTAssertLessThan(simd_distance(car.position, frame.plan(slot.lateral)), 0.02, track.name)
                    XCTAssertGreaterThan(simd_dot(car.forward, frame.forward), 0.999, track.name)
                    XCTAssertLessThan(car.progress + RaceTrack.gridHalfLength + 0.15, RaceTrack.startLine - 1.05)
                    XCTAssertLessThan(abs(car.lateral) + RaceTrack.gridHalfWidth, track.halfWidth)
                }
                let parked = race.player
                race.resetCar()
                race.step(0.1, input: RaceInput(throttle: 1))
                race.pause()
                race.resetCar()
                race.resume()
                XCTAssertEqual(race.phase, .countdown)
                XCTAssertEqual(race.player.position, parked.position)
                XCTAssertEqual(race.player.heading, parked.heading)
                XCTAssertEqual(race.ranking, field.count)
                XCTAssertEqual(race.shelter, 0)
                XCTAssertEqual(race.penalty, 0)
                XCTAssertEqual(race.lap, 1)
            }
        }
    }

    func testCircuitLapsAndFinishWaitForThePaintedLine() {
        let race = makeStartedRace()
        for lap in 1...RaceSimulation.lapCount {
            let line = race.track.line(afterLaps: lap)
            for _ in 0..<4 where race.player.progress < line - 2 {
                race.place(along: min(race.player.progress + race.track.length * 0.35, line - 1), lateral: 0, speed: 20)
            }
            XCTAssertEqual(race.player.progress, line - 1, accuracy: 0.05)
            XCTAssertEqual(race.lap, lap)
            XCTAssertNil(race.result)
            race.step(0.08, input: RaceInput())
            XCTAssertGreaterThan(race.player.progress, line)
            XCTAssertEqual(race.lap, min(lap + 1, RaceSimulation.lapCount))
            XCTAssertEqual(race.result?.completed == true, lap == RaceSimulation.lapCount)
        }
    }

    func testStationaryCarAndRecoveryDoNotAwardLapProgress() {
        let race = makeStartedRace()
        for _ in 0..<600 { race.step(1.0 / 60, input: RaceInput(brake: 1)) }
        race.resetCar()
        XCTAssertLessThan(race.player.progress, 1)
        XCTAssertEqual(race.lap, 1)
        XCTAssertNil(race.result)
    }

    func testCarBodyCannotStraddleTheGuardrail() {
        for trackID in RaceTrack.catalog.indices {
            let race = makeStartedRace(trackID: trackID)
            var maximumEdge = 0.0
            for frame in 0..<900 {
                let steering = trackID == 1 ? -1 : sin(Double(frame) * 0.03)
                race.step(1.0 / 60, input: RaceInput(steering: steering, throttle: 1, drift: trackID != 1, nitro: true))
                for car in [race.player] + race.opponents {
                    let near = race.track.nearest(to: car.position)
                    let angle = car.heading - atan2(near.forward.x, near.forward.y)
                    let radius = 1.3 * abs(cos(angle)) + 2.5 * abs(sin(angle))
                    maximumEdge = max(maximumEdge, abs(near.lateral) + radius)
                }
            }
            XCTAssertLessThanOrEqual(maximumEdge, 9.05, "track \(trackID)")
        }
    }
    func testCanSteerAwayAfterHittingGuardrail() {
        continueAfterFailure = false
        for trackID in RaceTrack.catalog.indices {
            for side in [-1.0, 1.0] {
                for drifting in [false, true] {
                    let context = "track \(trackID), wall \(side), drift entry \(drifting)"
                    let race = makeStartedRace(trackID: trackID, mode: .drift)
                    let intoWall = RaceInput(steering: side, throttle: 1, drift: drifting)
                    for _ in 0..<600 {
                        race.step(1.0 / 60, input: intoWall)
                        if race.collisionCount > 0 { break }
                    }
                    XCTAssertGreaterThan(race.collisionCount, 0, context)
                    for _ in 0..<120 { race.step(1.0 / 60, input: intoWall) }
                    XCTAssertEqual(race.phase, .racing, context)
                    let impact = race.track.nearest(to: race.player.position)
                    let away = impact.lateral > 0 ? -1.0 : 1.0
                    let headingAtImpact = race.player.heading
                    var escaped = false
                    for frame in 0..<240 {
                        race.step(1.0 / 60, input: RaceInput(steering: away, throttle: 1))
                        let near = race.track.nearest(to: race.player.position)
                        let right = SIMD2(near.forward.y, -near.forward.x)
                        let edge = abs(near.lateral) + bodyRadius(race.player, onto: right)
                        XCTAssertLessThanOrEqual(edge, 9.05, context)
                        if abs(near.lateral) < abs(impact.lateral) - 1, edge < 8.4, race.player.speed > 3 { escaped = true }
                        if frame == 59 {
                            XCTAssertGreaterThan(away * raceAngle(race.player.heading - headingAtImpact), 0.25, context)
                            XCTAssertGreaterThan(abs(impact.lateral) - abs(near.lateral), 0.3, context)
                            XCTAssertGreaterThan(away * simd_dot(race.player.velocity, right), 0.8, context)
                        }
                        if escaped && frame >= 59 { break }
                    }
                    XCTAssertTrue(escaped, "Unable to steer away after a wall slide: \(context)")
                    XCTAssertEqual(race.phase, .racing, context)
                }
            }
        }
    }

    func testReleasingDriftAndCountersteeringAtImpactClearsEitherRailWithoutASecondHit() {
        for trackID in RaceTrack.catalog.indices {
            for side in [-1.0, 1.0] {
                let context = "track \(trackID), wall \(side)"
                let race = makeStartedRace(trackID: trackID, mode: .drift)
                let dt = 1.0 / 60
                for _ in 0..<144 { race.step(dt, input: RaceInput(throttle: 1)) }
                var peakSlip = 0.0
                var maximumEdge = 0.0
                func step(_ input: RaceInput) {
                    race.step(dt, input: input)
                    let near = race.track.nearest(to: race.player.position)
                    let right = SIMD2(near.forward.y, -near.forward.x)
                    maximumEdge = max(maximumEdge, abs(near.lateral) + bodyRadius(race.player, onto: right))
                }
                for _ in 0..<180 {
                    step(RaceInput(steering: side * 0.74, throttle: 1, drift: true))
                    if race.collisionCount > 0 { break }
                    if race.driftActive { peakSlip = max(peakSlip, side * race.player.slip) }
                }
                XCTAssertGreaterThan(peakSlip, 0.55, context)
                XCTAssertEqual(race.collisionCount, 1, context)
                let impact = race.player
                XCTAssertGreaterThan(side * impact.lateral, 5, context)
                XCTAssertLessThan(impact.integrity, 1, context)
                for frame in 1...84 {
                    step(RaceInput(steering: -side * 0.74, throttle: 1))
                    if frame == 60 {
                        let forward = race.track.nearest(to: race.player.position).forward
                        let inward = SIMD2(-forward.y, forward.x) * side
                        XCTAssertGreaterThan(simd_dot(race.player.velocity, inward), 0.8, context)
                        XCTAssertGreaterThan(-side * raceAngle(race.player.heading - impact.heading), 0.25, context)
                    }
                }
                XCTAssertEqual(race.phase, .racing, context)
                XCTAssertLessThanOrEqual(maximumEdge, 9.05, context)
                XCTAssertFalse(race.touchingWall, context)
                XCTAssertLessThan(abs(race.player.lateral), abs(impact.lateral) - 1, context)
                XCTAssertGreaterThan(race.player.speed, 3, context)
                XCTAssertEqual(race.collisionCount, 1, context)
                XCTAssertEqual(race.player.integrity, impact.integrity, context)
            }
        }
    }

    func testOpponentsCannotDriveThroughAStoppedPlayer() {
        let race = makeStartedRace()
        var maximumOverlap = 0.0
        for _ in 0..<360 {
            race.step(1.0 / 60, input: RaceInput(brake: 1))
            let cars = [race.player] + race.opponents
            for i in cars.indices {
                for j in cars.indices where j > i {
                    let a = cars[i], b = cars[j]
                    let axes = [a.forward, SIMD2(a.forward.y, -a.forward.x), b.forward, SIMD2(b.forward.y, -b.forward.x)]
                    var overlap = Double.greatestFiniteMagnitude
                    for axis in axes {
                        func radius(_ car: RaceCar) -> Double { bodyRadius(car, onto: axis) }
                        overlap = min(overlap, radius(a) + radius(b) - abs(simd_dot(a.position - b.position, axis)))
                    }
                    maximumOverlap = max(maximumOverlap, overlap)
                }
            }
        }
        XCTAssertLessThan(maximumOverlap, 0.05)
    }

    func testDriftFinishClampsTheLastPhysicsStepAtVariableFrameRates() {
        for reset in [false, true] {
            let race = makeStartedRace(mode: .drift)
            if reset { race.resetCar() }
            for frame in 0..<6_000 where race.phase == .racing {
                race.step(frame % 7 == 0 ? 0.027 : 1 / 59.94, input: RaceInput())
            }
            XCTAssertEqual(race.result?.time, RaceSimulation.driftDuration)
            XCTAssertEqual(race.elapsed, RaceSimulation.driftDuration)
            XCTAssertEqual(race.remaining, 0)
        }
    }

    func testPerfectLaunchRequiresGasWithoutBraking() {
        for input in [RaceInput(nitro: true), RaceInput(throttle: 1, brake: 1, nitro: true)] {
            let race = makeStartedRace()
            for _ in 0..<30 { race.step(1.0 / 60, input: input) }
            XCTAssertEqual(race.launch, .clean)
            XCTAssertNil(race.skillCounts[.perfectStart])
            XCTAssertEqual(race.player.launchBoost, 0)
        }
        let race = makeStartedRace()
        race.step(0.1, input: RaceInput(nitro: true))
        race.step(0.1, input: RaceInput(throttle: 1, nitro: true))
        XCTAssertEqual(race.launch, .perfect)
    }

    func testDriftTrialEndsAtNinetySecondsAndAbandonDoesNotFinish() {
        let race = makeStartedRace(mode: .drift)
        for _ in 0..<5_500 { race.step(1.0 / 60, input: RaceInput()) }
        XCTAssertEqual(race.phase, .finished)
        XCTAssertTrue(race.result?.completed == true)
        let abandoned = makeStartedRace()
        abandoned.abandon()
        XCTAssertFalse(abandoned.result?.completed ?? true)
    }

    func testResetPreviewAndFeedbackMatchActualTimeAtEndOfDrift() throws {
        for (left, expected) in [(7.0, 2.0), (6.5, 1.5), (5.5, 0.5), (5.0, 0.0), (3.0, 0.0)] {
            let race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
            for _ in 0..<Int((93 - left) * 60) { race.step(1.0 / 60, input: RaceInput()) }
            race.pause()
            XCTAssertEqual(race.resetCost, expected, accuracy: 0.001)
            race.resetCar()
            XCTAssertEqual(race.remaining, left - expected, accuracy: 0.001)
            if expected > 0 { XCTAssertEqual(try XCTUnwrap(race.timeFeedback), -expected, accuracy: 0.001) }
            else { XCTAssertNil(race.timeFeedback) }
            XCTAssertEqual(race.resetCost, 0)
            race.resetCar()
            XCTAssertNil(race.timeFeedback)
            XCTAssertEqual(race.remaining, left - expected, accuracy: 0.001)
            XCTAssertEqual(race.phase, .paused)
        }
    }

    func testResetPenaltiesCannotFinishDriftChallenge() {
        let race = makeStartedRace(mode: .drift)
        for _ in 0..<18 {
            race.pause()
            race.resetCar()
            race.resume()
            race.step(1.0 / 60, input: RaceInput())
        }
        XCTAssertEqual(race.phase, .racing)
        XCTAssertNil(race.result)
        XCTAssertGreaterThan(race.remaining, 4)
        XCTAssertLessThan(race.remaining, 5.1)
    }

    func testAResetTakesFiveSecondsOffTheDriftClockAndTheTrialStillReportsNinety() throws {
        let race = makeStartedRace(mode: .drift)
        for _ in 0..<600 { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
        let left = race.remaining
        race.resetCar()
        XCTAssertEqual(race.remaining, left - 5, accuracy: 0.001)
        for _ in 0..<(90 * 60) where race.phase != .finished { race.step(1.0 / 60, input: RaceInput()) }
        XCTAssertEqual(try XCTUnwrap(race.result).time, RaceSimulation.driftDuration, accuracy: 0.05)
        XCTAssertTrue(race.result?.completed == true)
    }

    func testAResetCostsThePlayerFiveSecondsAndNeverTheRivals() {
        func rivalTimes(resets: Int) -> [Double] {
            let race = RaceSimulation(trackID: 1, mode: .circuit, vehicleID: 0, upgrades: UpgradeState(), seed: 5)
            for frame in 0..<(200 * 60) where race.opponents.contains(where: { $0.finishTime == nil }) {
                race.step(1.0 / 60, input: RaceInput())
                if frame % 1_200 == 1_199, frame / 1_200 < resets {
                    let before = race.elapsed
                    race.resetCar()
                    XCTAssertEqual(race.elapsed, before + 5, accuracy: 0.001)
                }
            }
            return race.opponents.compactMap(\.finishTime)
        }
        let clean = rivalTimes(resets: 0)
        XCTAssertEqual(clean.count, 3)
        for (first, second) in zip(clean, rivalTimes(resets: 2)) { XCTAssertEqual(first, second, accuracy: 0.5) }
    }

    func testAPenaltyCanCostThePlaceTakenOnTheRoad() throws {
        func finish(penalties: Int) throws -> (RaceResult, RaceSimulation) {
            let race = makeStartedRace(trackID: 0)
            let line = race.track.line(afterLaps: RaceSimulation.lapCount)
            for _ in 0..<(200 * 60) where race.opponents.allSatisfy({ $0.progress < line - 60 }) {
                race.step(1.0 / 60, input: RaceInput())
            }
            for _ in 0..<penalties { race.resetCar() }
            while race.player.progress < line - 6 {
                race.place(along: min(race.player.progress + race.track.length * 0.4, line - 5), lateral: 0, speed: 40)
            }
            for _ in 0..<600 where race.phase != .finished { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
            return (try XCTUnwrap(race.result), race)
        }
        let (honest, clear) = try finish(penalties: 0)
        XCTAssertEqual(honest.position, 1)
        XCTAssertTrue(clear.opponents.allSatisfy { $0.finishTime == nil })
        let (punished, race) = try finish(penalties: 1)
        XCTAssertEqual(race.penalty, 5)
        XCTAssertEqual(race.elapsed, clear.elapsed + 5, accuracy: 0.0001)
        XCTAssertEqual(race.opponents.map(\.position), clear.opponents.map(\.position))
        let leader = try XCTUnwrap(race.opponents.first { $0.finishTime != nil })
        let estimate = (race.elapsed - race.penalty) * race.track.line(afterLaps: RaceSimulation.lapCount) / leader.progress
        XCTAssertNotEqual(try XCTUnwrap(leader.finishTime), estimate, accuracy: 0.01)
        XCTAssertGreaterThan(punished.position, 1)
        XCTAssertEqual(race.standings.map(\.place), [1, 2, 3, 4])
        XCTAssertTrue(race.standings.prefix(punished.position - 1).allSatisfy { ($0.finishTime ?? .infinity) < punished.time && $0.gap < 0 })
    }

    func testCheckpointRushFreezesOnPauseAndResetConsumesTime() {
        let race = makeStartedRace(mode: .checkpoint)
        let startingTime = race.checkpointTimeRemaining
        race.pause()
        for _ in 0..<120 { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
        XCTAssertEqual(race.checkpointTimeRemaining, startingTime, accuracy: 0.001)
        race.resetCar()
        XCTAssertEqual(race.checkpointTimeRemaining, startingTime - 5, accuracy: 0.001)
        XCTAssertEqual(race.checkpointsPassed, 0)
        XCTAssertEqual(race.timeFeedback, -5)
    }

    func testCheckpointRushIsCompletableByACarefulDriverAndNotByADawdler() {
        for trackID in RaceTrack.catalog.indices {
            let race = makeStartedRace(trackID: trackID, mode: .checkpoint)
            var pilot = RaceAutopilot(race, pace: 0.75)
            var tightest = Double.greatestFiniteMagnitude
            for _ in 0..<12_000 where race.phase == .racing {
                var input = pilot.input(race)
                if input.drift { input.drift = false; input.throttle = 0; input.brake = 1 }
                race.step(1.0 / 60, input: input)
                if race.phase == .racing {
                    tightest = min(tightest, race.checkpointTimeRemaining - Double(RaceSimulation.precisionBonus * race.precisionGates))
                }
            }
            XCTAssertEqual(race.result?.completed, true, "track \(trackID), gates \(race.checkpointsPassed), time \(race.checkpointTimeRemaining)")
            XCTAssertEqual(race.result?.checkpoint?.passed, RaceSimulation.checkpointCount)
            XCTAssertGreaterThan(tightest, 0.5, "track \(trackID): completion must not depend on the bonus lanes")
            XCTAssertLessThan(tightest, 5, "track \(trackID): the clock must stay close enough to matter")

            let dawdler = makeStartedRace(trackID: trackID, mode: .checkpoint)
            for _ in 0..<12_000 where dawdler.phase == .racing {
                var input = flatOutInput(dawdler)
                input.throttle = dawdler.player.speed < 18 ? 1 : 0
                dawdler.step(1.0 / 60, input: input)
            }
            XCTAssertEqual(dawdler.result?.completed, false, "track \(trackID): cruising at 65 km/h must run out of time")
        }
    }

    func testCheckpointRushRewardsTheBlueLaneAndDeductsWallImpact() {
        let race = makeStartedRace(mode: .checkpoint)
        let dt = 1.0 / 60
        var gainedTime = 0.0
        for _ in 0..<1_500 {
            if race.checkpointsPassed > 0 { break }
            var input = flatOutInput(race)
            input.throttle = race.player.speed < 26 ? 1 : 0.12
            let near = race.track.nearest(to: race.player.position)
            let aim = race.track.sample(at: near.along + 9 + race.player.speed * 0.55)
            let gate = race.checkpointGates[0]
            let approach = min(1, max(0, (62 - (gate.distance - race.player.progress)) / 30))
            let delta = aim.position + aim.right * gate.bonusLateral * approach - race.player.position
            input.steering = min(1, max(-1, raceAngle(atan2(delta.x, delta.y) - race.player.heading) * 2.6))
            let before = race.checkpointTimeRemaining
            race.step(dt, input: input)
            gainedTime = race.checkpointTimeRemaining - before
        }
        let bonus = RaceSimulation.gateBonus(trackID: 0) + RaceSimulation.precisionBonus
        XCTAssertEqual(race.checkpointsPassed, 1)
        XCTAssertEqual(race.precisionGates, 1)
        XCTAssertEqual(race.timeFeedback, Double(bonus))
        XCTAssertEqual(gainedTime, Double(bonus) - dt, accuracy: 0.001)

        let wallRace = makeStartedRace(mode: .checkpoint)
        for _ in 0..<900 {
            let before = wallRace.checkpointTimeRemaining
            wallRace.step(dt, input: RaceInput(steering: 1, throttle: 1))
            if wallRace.collisionCount == 1 {
                XCTAssertEqual(wallRace.timeFeedback, -2)
                XCTAssertEqual(before - wallRace.checkpointTimeRemaining, 2 + dt, accuracy: 0.001)
                break
            }
        }
        XCTAssertEqual(wallRace.collisionCount, 1)
    }

    func testCheckpointRushEndsWhenClockExpiresAndCannotRecover() {
        let race = makeStartedRace(mode: .checkpoint)
        for _ in 0..<4_000 {
            if race.phase == .finished { break }
            race.step(1.0 / 60, input: RaceInput(brake: 1))
        }
        XCTAssertEqual(race.phase, .finished)
        XCTAssertEqual(race.result?.completed, false)
        XCTAssertFalse(race.recover())
    }

    func testNewVehiclePerformanceProfilesChangeAccelerationAndSteering() {
        func started(_ vehicleID: Int) -> RaceSimulation {
            let race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: vehicleID, upgrades: UpgradeState())
            for _ in 0..<181 { race.step(1.0 / 60, input: RaceInput()) }
            return race
        }
        let standard = started(0)
        let rally = started(7)
        let muscle = started(8)
        for _ in 0..<120 {
            standard.step(1.0 / 60, input: RaceInput(throttle: 1))
            rally.step(1.0 / 60, input: RaceInput(throttle: 1))
            muscle.step(1.0 / 60, input: RaceInput(throttle: 1))
        }
        XCTAssertEqual(rally.player.maximumSpeed, 44)
        XCTAssertEqual(muscle.player.maximumSpeed, 49)
        XCTAssertGreaterThan(muscle.player.speed, standard.player.speed)

        for _ in 0..<90 {
            standard.step(1.0 / 60, input: RaceInput(brake: 1))
            rally.step(1.0 / 60, input: RaceInput(brake: 1))
        }
        let standardHeading = standard.player.heading
        let rallyHeading = rally.player.heading
        for _ in 0..<45 {
            standard.step(1.0 / 60, input: RaceInput(steering: 0.65, throttle: 1))
            rally.step(1.0 / 60, input: RaceInput(steering: 0.65, throttle: 1))
        }
        XCTAssertGreaterThan(abs(raceAngle(rally.player.heading - rallyHeading)),
                             abs(raceAngle(standard.player.heading - standardHeading)))
    }

    func testDearerCarsAreFasterAroundALap() {
        func lapDistance(_ vehicleID: Int) -> Double {
            let race = RaceSimulation(trackID: 1, mode: .drift, vehicleID: vehicleID, upgrades: UpgradeState())
            RaceAutopilot.drive(race, seconds: 63)
            XCTAssertEqual(race.collisionCount, 0, "car \(vehicleID)")
            return race.player.progress
        }
        let starter = lapDistance(0)
        let coupe = lapDistance(2)
        let flagship = lapDistance(6)
        XCTAssertGreaterThan(coupe, starter + 40, "The 200-coin coupe must be clearly quicker than the free car")
        XCTAssertGreaterThan(flagship, coupe + 60, "The flagship must be clearly quicker than a cheap car")
        let starterSkin = VehicleSkin.catalog[0]
        for skin in VehicleSkin.catalog.dropFirst() {
            XCTAssertTrue(skin.raceGrip != starterSkin.raceGrip || skin.raceTopSpeed != starterSkin.raceTopSpeed, skin.title)
            XCTAssertGreaterThanOrEqual(skin.raceTopSpeed, starterSkin.raceTopSpeed, "\(skin.title) must not be slower than the free car")
        }
    }

    func testEachUpgradeChangesTheDriving() {
        func race(_ upgrades: UpgradeState, trackID: Int = 1) -> RaceSimulation {
            let race = RaceSimulation(trackID: trackID, mode: .drift, vehicleID: 0, upgrades: upgrades)
            for _ in 0..<181 { race.step(1.0 / 60, input: RaceInput()) }
            return race
        }
        let stock = race(UpgradeState())
        let handling = race(UpgradeState(steer: 3))
        XCTAssertGreaterThan(handling.player.lateralGrip, stock.player.lateralGrip * 1.1)
        RaceAutopilot.drive(stock, seconds: 60)
        RaceAutopilot.drive(handling, seconds: 60)
        XCTAssertGreaterThan(handling.player.progress, stock.player.progress + 25)

        let slow = race(UpgradeState(), trackID: 2)
        let quick = race(UpgradeState(magnet: 3), trackID: 2)
        for _ in 0..<180 {
            slow.step(1.0 / 60, input: RaceInput(throttle: 1))
            quick.step(1.0 / 60, input: RaceInput(throttle: 1))
        }
        XCTAssertGreaterThan(quick.player.speed, slow.player.speed + 1)
        XCTAssertGreaterThan(quick.player.maximumSpeed, slow.player.maximumSpeed + 1.5)

        func damageFromFirstWall(_ upgrades: UpgradeState) -> Double {
            let crashing = race(upgrades, trackID: 0)
            for _ in 0..<900 where crashing.collisionCount == 0 {
                crashing.step(1.0 / 60, input: RaceInput(steering: 1, throttle: 1))
            }
            XCTAssertEqual(crashing.collisionCount, 1)
            return 1 - crashing.player.integrity
        }
        let bare = damageFromFirstWall(UpgradeState())
        let armored = damageFromFirstWall(UpgradeState(revive: 3))
        XCTAssertGreaterThan(bare, 0)
        XCTAssertEqual(armored, bare * 0.64, accuracy: 0.0001)
    }

    func testCatchUpStaysInsideItsLimitsAndNeverReversesTheField() {
        XCTAssertEqual(RaceDriver.catchUpMultiplier(lead: 0), 1, accuracy: 0.0001)
        XCTAssertEqual(RaceDriver.catchUpMultiplier(lead: .nan), 1, accuracy: 0.0001)
        let trailing = RaceDriver.catchUpMultiplier(lead: -10_000)
        let leading = RaceDriver.catchUpMultiplier(lead: 10_000)
        XCTAssertEqual(trailing, 1 + RaceDriver.catchUpShare, accuracy: 0.0001)
        XCTAssertEqual(leading, 1 - RaceDriver.catchUpShare, accuracy: 0.0001)
        XCTAssertGreaterThan(leading, 0)
        XCTAssertGreaterThan(trailing, leading)
        XCTAssertLessThanOrEqual(trailing, 1.06)
        XCTAssertGreaterThanOrEqual(leading, 0.94)
    }

    func testAHandsOffCarLeavesTheWallAndStillPaysForTheHit() {
        for trackID in RaceTrack.catalog.indices {
            let race = makeStartedRace(trackID: trackID, mode: .drift)
            let intact = race.player.integrity
            var scrape = 0.0
            var worst = 0.0
            for _ in 0..<(60 * 60) {
                guard race.phase == .racing else { break }
                race.step(1.0 / 60, input: RaceInput(throttle: 1))
                guard race.phase == .racing else { break }
                if race.touchingWall, race.player.speed * 3.6 < 40 { scrape += 1.0 / 60 }
                else { worst = max(worst, scrape); scrape = 0 }
            }
            worst = max(worst, scrape)
            XCTAssertEqual(race.phase, .racing, "track \(trackID) should still be racing after 60s of zero steer")
            XCTAssertLessThanOrEqual(race.player.integrity, intact, "track \(trackID)")
            XCTAssertLessThanOrEqual(worst, 1.5, "track \(trackID) stuck against the wall for \(worst)s")
            XCTAssertEqual(race.driftScore, 0, accuracy: 0.001, "track \(trackID) zero steer must not score a drift")
        }
        let dt = 1.0 / 60.0
        for trigger in [3.2, 4.4, 5.6] {
            let race = makeStartedRace(trackID: 3, mode: .circuit)
            var stage = 0
            var released = 0.0
            var time = 0.0
            var last = 0.0
            var hitAt: Double?
            var leftAt: Double?
            var speedAt: [Double: Double] = [:]
            while time < 16 {
                var input = RaceInput(throttle: 1)
                let lat = abs(race.player.lateral)
                let side = race.player.lateral >= 0 ? 1.0 : -1.0
                if race.phase == .racing {
                    if stage == 0, race.player.speed > 30 { stage = 1 }
                    if stage == 1 {
                        input.steering = 0.2 * side
                        if lat > trigger { stage = 2 }
                    } else if stage == 2 {
                        input.steering = -0.2 * side
                        if lat - last <= 0.0005 { stage = 3; released = time }
                    }
                }
                last = lat
                let hitsBefore = race.collisionCount
                race.step(dt, input: input)
                time += dt
                if race.collisionCount > hitsBefore, hitAt == nil { hitAt = time }
                if let hitAt, leftAt == nil, !race.touchingWall { leftAt = time }
                if stage == 3 {
                    let t = time - released
                    for mark in [0.5, 1.0, 3.0] where abs(t - mark) < dt {
                        speedAt[mark] = race.player.speed * 3.6
                    }
                    if t > 3.05 { break }
                }
            }
            if trigger == 3.2 {
                XCTAssertEqual(race.collisionCount, 0, "letting go at \(trigger) m must not hit the wall")
                XCTAssertGreaterThanOrEqual(speedAt[0.5] ?? 0, 125, "t+0.5s")
                XCTAssertGreaterThanOrEqual(speedAt[3.0] ?? 0, 145, "t+3.0s")
            } else {
                XCTAssertEqual(race.collisionCount, 1, "letting go at \(trigger) m")
                if let hitAt, let leftAt {
                    XCTAssertLessThanOrEqual(leftAt - hitAt, 1.0, "trigger \(trigger) left the rail")
                } else {
                    XCTFail("trigger \(trigger) never left the rail")
                }
                XCTAssertGreaterThanOrEqual(speedAt[3.0] ?? 0, 110, "trigger \(trigger) t+3.0s")
            }
        }
        let hitting = makeStartedRace(mode: .drift)
        let intact = hitting.player.integrity
        for _ in 0..<900 where hitting.collisionCount == 0 {
            hitting.step(1.0 / 60, input: RaceInput(steering: 1, throttle: 1))
        }
        XCTAssertGreaterThan(hitting.collisionCount, 0)
        XCTAssertLessThan(hitting.player.integrity, intact)
        XCTAssertLessThan(hitting.chainScore, 1)
    }

    func testWallHintStaysUpForTwoSecondsAfterEachHit() {
        let race = makeStartedRace()
        for _ in 0..<900 where race.collisionCount == 0 {
            race.step(1.0 / 60, input: RaceInput(steering: 1, throttle: 1))
        }
        XCTAssertEqual(race.collisionCount, 1)
        XCTAssertEqual(race.wallHintRemaining, RaceSimulation.wallHintHold, accuracy: 0.02)
        for _ in 0..<90 {
            race.step(1.0 / 60, input: RaceInput(steering: -1, throttle: 1))
        }
        XCTAssertGreaterThan(race.wallHintRemaining, 0.4)
        let hits = race.collisionCount
        for _ in 0..<150 { race.step(1.0 / 60, input: RaceInput(brake: 1)) }
        if race.collisionCount == hits {
            XCTAssertEqual(race.wallHintRemaining, 0, accuracy: 0.001)
        }
    }

    func testCrawlingArmsRescueAndTheCountdownDoesNot() {
        let waiting = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        for _ in 0..<170 { waiting.step(1.0 / 60, input: RaceInput(brake: 1)) }
        XCTAssertEqual(waiting.phase, .countdown)
        XCTAssertFalse(waiting.needsRescue)
        let race = makeStartedRace(mode: .drift)
        for _ in 0..<140 { race.step(1.0 / 60, input: RaceInput(brake: 1)) }
        XCTAssertFalse(race.needsRescue)
        for _ in 0..<20 { race.step(1.0 / 60, input: RaceInput(brake: 1)) }
        XCTAssertTrue(race.needsRescue)
        race.resetCar()
        XCTAssertFalse(race.needsRescue)
        XCTAssertFalse(race.touchingWall)
    }

    func testCountdownAndFreeDriveResetsHaveNoPenaltyAndCheckpointEmitsGateEvent() {
        let countdownRace = RaceSimulation(trackID: 0, mode: .checkpoint, vehicleID: 0, upgrades: UpgradeState())
        let startClock = countdownRace.checkpointTimeRemaining
        countdownRace.resetCar()
        XCTAssertEqual(countdownRace.checkpointTimeRemaining, startClock, accuracy: 0.001)
        XCTAssertEqual(countdownRace.elapsed, 0, accuracy: 0.001)

        let freeRace = makeStartedRace(mode: .free)
        let freeElapsed = freeRace.elapsed
        freeRace.resetCar()
        XCTAssertEqual(freeRace.elapsed, freeElapsed, accuracy: 0.001)

        let gateRace = makeStartedRace(mode: .checkpoint)
        _ = gateRace.consumeEvents()
        var pilot = RaceAutopilot(gateRace)
        var sawGate = false
        for _ in 0..<1_600 {
            gateRace.step(1.0 / 60, input: pilot.input(gateRace))
            if gateRace.consumeEvents().contains(.gate) { sawGate = true; break }
        }
        XCTAssertTrue(sawGate)
    }

    private func makeStartedRace(trackID: Int = 0, mode: RaceMode = .circuit) -> RaceSimulation {
        let race = RaceSimulation(trackID: trackID, mode: mode, vehicleID: 0, upgrades: UpgradeState())
        for _ in 0..<181 { race.step(1.0 / 60, input: RaceInput()) }
        return race
    }

    private func holdDrift(_ race: RaceSimulation, turn: Double, frames: Int) {
        for _ in 0..<frames {
            race.step(1.0 / 60, input: RaceInput(steering: turn, throttle: 1, drift: true))
        }
    }

    private func raceAtCornerEntry() -> (race: RaceSimulation, turn: Double) {
        let race = makeStartedRace(trackID: 1, mode: .drift)
        var pilot = RaceAutopilot(race, pace: 0.8)
        for _ in 0..<3_000 {
            let bend = race.track.curvature(at: race.player.lastAlong + 6)
            if abs(bend) > 1.0 / 50, race.player.speed > 18, !race.driftActive, race.chainScore == 0 {
                return (race, bend > 0 ? 1 : -1)
            }
            var input = pilot.input(race)
            if input.drift { input.drift = false; input.throttle = 0; input.brake = 1 }
            race.step(1.0 / 60, input: input)
        }
        XCTFail("The alpine circuit must have a tight corner to drift through")
        return (race, 1)
    }

    private func runDriftTrial(trackID: Int, fps: Int = 60, driver: (RaceSimulation, Double) -> RaceInput) -> RaceSimulation {
        let race = RaceSimulation(trackID: trackID, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
        let dt = 1.0 / Double(fps)
        var time = 0.0
        while race.phase != .finished, race.phase != .wrecked, time < 400 {
            race.step(dt, input: driver(race, time))
            time += dt
        }
        return race
    }

    private func stars(_ race: RaceSimulation) -> Int { race.result.map(RaceObjectives.stars) ?? 0 }

    private static let reportedSaws: [(period: Double, startSign: Double, correctionHold: Double)] = [(1.45, -1, 0), (0.15, 1, 0.1)]

    @MainActor
    private func touchButtons(_ demand: Double, speed: Double, deadZone: Double = 0.2) -> Double {
        abs(demand) > deadZone ? (demand > 0 ? 1 : -1) * RaceControls.touchSteeringScale(for: speed) : 0
    }

    @MainActor
    private func sawTheWheel(trackID: Int, period: Double, startSign: Double = 1, correctionHold: Double = 0,
                             steerBack: Double = 0.6, fps: Int = 60, defaultTouch: Bool = false) -> RaceSimulation {
        var decidedAt = -Double.infinity
        var correction = 0.0
        return runDriftTrial(trackID: trackID, fps: fps) { race, time in
            if time - decidedAt >= correctionHold {
                let demand = flatOutInput(race).steering
                correction = abs(demand) > steerBack ? (demand > 0 ? 1 : -1) : 0
                decidedAt = time
            }
            let weave = Int(time / period) % 2 == 0 ? startSign : -startSign
            return RaceInput(steering: (correction != 0 ? correction : weave) * RaceControls.touchSteeringScale(for: race.player.speed),
                             throttle: 1, drift: true, automaticThrottle: defaultTouch, steeringButton: defaultTouch)
        }
    }

    @MainActor
    private func driftEveryBend(trackID: Int, fps: Int = 60, defaultTouch: Bool = false) -> RaceSimulation {
        runDriftTrial(trackID: trackID, fps: fps) { race, _ in
            let car = race.player
            let bend = (0..<8).map { abs(race.track.curvature(at: car.lastAlong + Double($0) * 5 - 5)) }.max() ?? 0
            let steering = touchButtons(flatOutInput(race).steering, speed: car.speed)
            return RaceInput(steering: steering, throttle: 1, drift: bend > 1.0 / 220 && car.speed > 15,
                             automaticThrottle: defaultTouch, steeringButton: defaultTouch && steering != 0)
        }
    }

    @MainActor
    private func timedHandbrakeSlide(trackID: Int, fps: Int = 60) -> RaceSimulation {
        var pilot: RaceAutopilot?
        var holdUntil = 0.0
        var held = RaceInput()
        return runDriftTrial(trackID: trackID, fps: fps) { race, time in
            if pilot == nil { pilot = RaceAutopilot(race, pace: 0.82) }
            let line = pilot!.input(race, dt: 1.0 / Double(fps))
            let grip = RaceInput(steering: touchButtons(line.steering, speed: race.player.speed, deadZone: 0.22),
                                 throttle: !line.drift && line.throttle > 0.2 ? 1 : 0,
                                 brake: line.drift || line.brake > 0.15 ? 1 : 0)
            if time < holdUntil { return held }
            let car = race.player
            let bend = race.track.curvature(at: car.lastAlong + 3)
            let sign = bend > 0 ? 1.0 : -1.0
            guard abs(bend) > 0.009, car.speed > 12, car.lateral * sign < 4 else { return grip }
            let target = race.track.sample(at: car.lastAlong + 10 + car.speed * 0.45).position - car.position
            let error = raceAngle(atan2(target.x, target.y) - atan2(car.velocity.x, car.velocity.y))
            guard abs(error) < 0.78, error * sign > -0.1 else { return grip }
            holdUntil = time + 0.1
            held = RaceInput(steering: sign * RaceControls.touchSteeringScale(for: car.speed), throttle: 1, drift: true)
            return held
        }
    }

    @MainActor
    private func heldSlides(trackID: Int, fps: Int = 60) -> RaceSimulation {
        let line = RaceLine.through(RaceTrack.with(id: trackID))
        var pilot: RaceAutopilot?
        var side = 0.0
        return runDriftTrial(trackID: trackID, fps: fps) { race, _ in
            if pilot == nil { pilot = RaceAutopilot(race, pace: 0.85) }
            var input = pilot!.input(race, dt: 1.0 / Double(fps))
            if input.drift { input.drift = false; input.throttle = 0; input.brake = 1 }
            input.nitro = false
            let car = race.player
            let limit = stride(from: 4.0, through: 46, by: 6).map { ahead -> Double in
                let corner = (car.lateralGrip * 1.26 / max(0.001, abs(line.bend(at: car.lastAlong + ahead)))).squareRoot()
                return (corner * corner + 28 * max(0, ahead - 10)).squareRoot()
            }.min() ?? 40
            let ahead = race.track.curvature(at: car.lastAlong + 5 + car.speed * 0.3)
            if side == 0, abs(ahead) > 1.0 / 60, car.speed > 13, car.speed < limit + 2, abs(car.lateral) < 5.6 { side = ahead > 0 ? 1 : -1 }
            if side != 0, ahead * side < 1.0 / 95 || car.speed < 11 { side = 0 }
            guard side != 0 else {
                if input.brake == 0 { input.throttle = car.speed > limit ? 0 : 1; input.brake = car.speed > limit + 1.5 ? 1 : 0 }
                return input
            }
            let reach = 6 + car.speed * 0.4
            let aim = race.track.sample(at: car.lastAlong + reach)
            let delta = aim.position + aim.right * line.offset(at: car.lastAlong + reach) - car.position
            let error = raceAngle(atan2(delta.x, delta.y) - atan2(car.velocity.x, car.velocity.y)) * side
            return RaceInput(steering: side * max(-0.6, min(1, 0.35 + error * 3.2)), throttle: 1, drift: true)
        }
    }

    private func bodyRadius(_ car: RaceCar, onto axis: SIMD2<Double>) -> Double {
        2.5 * abs(simd_dot(car.forward, axis)) + 1.3 * abs(simd_dot(SIMD2(car.forward.y, -car.forward.x), axis))
    }
}
