import XCTest
import UIKit
@testable import YunxinDrift

@MainActor final class RacingInterfaceTests: XCTestCase {
    private func find<V: UIView>(_ id: String, in view: UIView) -> V? {
        if view.accessibilityIdentifier == id, let match = view as? V { return match }
        for child in view.subviews { if let match: V = find(id, in: child) { return match } }
        return nil
    }

    func testSlidingScoreKeepsLiveAngleAndAccessibleTextInCompactHUD() throws {
        let race = RaceSimulation(trackID: 0, mode: .free, vehicleID: 0, upgrades: UpgradeState())
        let hud = RaceHUD(frame: CGRect(x: 0, y: 0, width: 640, height: 320), onPause: {}, onRescue: {})
        hud.install(race, names: [])
        let readout: RaceDriftReadout = try XCTUnwrap(find("race.chain", in: hud))
        XCTAssertEqual(readout.state, .idle)
        XCTAssertNil(readout.accessibilityLabel)
        for _ in 0..<336 { race.step(1 / 60, input: RaceInput(throttle: 1)) }
        for _ in 0..<45 { race.step(1 / 60, input: RaceInput(steering: -0.74, throttle: 1, drift: true)) }
        XCTAssertTrue(race.driftActive)
        hud.update(race)
        hud.layoutIfNeeded()
        XCTAssertEqual(readout.state, .chain)
        let first = try XCTUnwrap(readout.accessibilityLabel)
        XCTAssertTrue(first.contains("\(Int((abs(race.player.slip) * 180 / .pi).rounded()))°"))
        for _ in 0..<8 { race.step(1 / 60, input: RaceInput(steering: -0.74, throttle: 1, drift: true)) }
        hud.update(race)
        hud.layoutIfNeeded()
        XCTAssertNotEqual(readout.accessibilityLabel, first)
        let speed: RaceReadout = try XCTUnwrap(find("race.speed", in: hud))
        let clock: RaceReadout = try XCTUnwrap(find("race.clock", in: hud))
        XCTAssertEqual(speed.accessibilityLabel, String(Int(race.player.speed * 3.6)))
        XCTAssertEqual(clock.accessibilityLabel, RaceUI.time(race.elapsed))
        for label in [speed, clock] {
            label.layoutIfNeeded()
            let parts = try XCTUnwrap(label.layer.sublayers?.filter { !$0.isHidden && $0.contents != nil })
            XCTAssertEqual(parts.count, label.text.count)
            let room = label.bounds.insetBy(dx: -RaceReadout.bleed - 1, dy: -RaceReadout.bleed - 1)
            for part in parts { XCTAssertTrue(room.contains(part.frame)) }
        }
    }

    func testBankedChainIsAnnouncedOnceAndThenClears() throws {
        let race = RaceSimulation(trackID: 0, mode: .free, vehicleID: 0, upgrades: UpgradeState())
        let hud = RaceHUD(frame: CGRect(x: 0, y: 0, width: 792, height: 406), onPause: {}, onRescue: {})
        hud.install(race, names: [])
        let readout: RaceDriftReadout = try XCTUnwrap(find("race.chain", in: hud))
        for _ in 0..<336 { race.step(1 / 60, input: RaceInput(throttle: 1)) }
        for _ in 0..<60 { race.step(1 / 60, input: RaceInput(steering: -0.74, throttle: 1, drift: true)) }
        for _ in 0..<300 where race.chainScore > 0 {
            race.step(1 / 60, input: RaceInput(throttle: 1))
            hud.update(race)
        }
        XCTAssertEqual(race.chainScore, 0)
        hud.update(race)
        XCTAssertEqual(readout.state, .banked)
        XCTAssertEqual(readout.accessibilityLabel, L10n.text("BANKED +%ld", Int(race.lastChainScore)))
        for _ in 0..<120 { race.step(1 / 60, input: RaceInput(throttle: 0.2)) }
        hud.update(race)
        XCTAssertEqual(readout.state, .idle)
    }

    func testTimeFormattingRejectsOutOfRangeValues() {
        XCTAssertEqual(RaceUI.time(85.25), "01:25.25")
        XCTAssertEqual(RaceUI.time(7.0.nextDown), "00:07.00")
        XCTAssertEqual(RaceUI.time(6.984), "00:06.98")
        XCTAssertEqual(RaceUI.time(59.999), "01:00.00")
        for value in [Double.nan, .infinity, -1, 1e300, Double(Int.max) / 100] {
            XCTAssertEqual(RaceUI.time(value), "--:--.--")
        }
    }
    func testHeldControlsAreReleasedOnCancel() {
        let controls = RaceControls()
        controls.automaticThrottle = false
        controls.set(.left, pressed: true)
        controls.set(.gas, pressed: true)
        controls.set(.drift, pressed: true)
        XCTAssertEqual(controls.input.steering, 1)
        XCTAssertEqual(controls.input.throttle, 1)
        XCTAssertTrue(controls.input.drift)
        XCTAssertTrue(controls.input.sanitized.steeringButton)
        controls.releaseAll()
        XCTAssertFalse(controls.input.steeringButton)
        XCTAssertEqual(controls.input.steering, 0)
        XCTAssertEqual(controls.input.throttle, 0)
        XCTAssertFalse(controls.input.drift)
        XCTAssertFalse(controls.consumeInput().drift)
    }

    func testLessonLightsFollowTheDriverWithoutMovingThePads() throws {
        for leftHanded in [false, true] {
            let controls = RaceControls(frame: CGRect(x: 0, y: 0, width: 540, height: 312))
            controls.setup.leftHanded = leftHanded
            controls.refreshReduceMotion(leftHanded)
            controls.layoutIfNeeded()
            let left: RacePad = try XCTUnwrap(find("drive.left", in: controls))
            let right: RacePad = try XCTUnwrap(find("drive.right", in: controls))
            let brake: RacePad = try XCTUnwrap(find("drive.brake", in: controls))
            let drift: RacePad = try XCTUnwrap(find("drive.drift", in: controls))
            let keys = [left, right, brake, drift]
            let frames = keys.map(\.frame)
            let traits = keys.map(\.accessibilityTraits)
            XCTAssertTrue(keys.allSatisfy { $0.isAccessibilityElement && $0.accessibilityTraits.contains(.button) })
            XCTAssertTrue(controls.hitTest(brake.center, with: nil) === brake)
            controls.showLessonInput(RaceInput(steering: -0.72, brake: 1))
            XCTAssertEqual(keys.map(\.isSelected), [false, true, true, false])
            XCTAssertEqual(keys.map(\.frame), frames)
            XCTAssertEqual(brake.accessibilityLabel, L10n.text("Brake"))
            XCTAssertTrue(brake.accessibilityTraits.contains([.staticText, .selected]))
            XCTAssertFalse(brake.accessibilityTraits.contains(.button))
            controls.showLessonInput(RaceInput(steering: -0.7, throttle: 1, drift: true))
            XCTAssertEqual(keys.map(\.isSelected), [false, true, false, true])
            XCTAssertFalse(brake.accessibilityTraits.contains(.selected))
            XCTAssertTrue(drift.accessibilityTraits.contains(.selected))
            controls.showLessonInput(RaceInput(steering: 0.7, throttle: 1))
            XCTAssertEqual(keys.map(\.isSelected), [true, false, false, false])
            XCTAssertEqual(keys.map(\.frame), frames)
            XCTAssertFalse(controls.isLessonLit(.gas))
            XCTAssertFalse(controls.isLessonLit(.nitro))
            controls.showLessonInput(RaceInput())
            XCTAssertFalse(keys.contains(where: \.isSelected))
            controls.showLessonInput(nil)
            XCTAssertTrue(brake.accessibilityTraits.contains(.button))
            XCTAssertEqual(keys.map(\.accessibilityTraits), traits)
            XCTAssertTrue(controls.hitTest(brake.center, with: nil) === brake)
        }
    }

    func testLessonIgnoresLiveDriversAndRestoresInputWithoutHeldKeys() throws {
        let controls = RaceControls(frame: CGRect(x: 0, y: 0, width: 792, height: 406))
        controls.layoutIfNeeded()
        let gesture = try XCTUnwrap(controls.gestureRecognizers?.compactMap { $0 as? RacePadGestureRecognizer }.first)
        let brake: RacePad = try XCTUnwrap(find("drive.brake", in: controls))
        controls.set(.drift, pressed: true)
        controls.set(.left, pressed: true, keyboard: true)
        controls.showLessonInput(RaceInput(steering: -1, brake: 1))
        XCTAssertTrue(controls.isLessonLit(.right))
        XCTAssertTrue(controls.isLessonLit(.brake))
        XCTAssertFalse(controls.isLessonLit(.left))
        XCTAssertFalse(controls.isLessonLit(.drift))
        XCTAssertNil(controls.hitTest(brake.center, with: nil))
        XCTAssertFalse(gesture.begin(ObjectIdentifier(brake), at: brake.center))
        controls.set(.left, pressed: true)
        controls.set(.drift, pressed: true, keyboard: true)
        XCTAssertEqual(controls.input.throttle, 0)
        XCTAssertEqual(controls.input.steering, 0)
        XCTAssertEqual(controls.input.brake, 0)
        XCTAssertFalse(controls.consumeInput().drift)
        controls.releaseAll()
        XCTAssertFalse(controls.isLessonLit(.right))
        XCTAssertFalse(brake.isSelected)
        controls.showLessonInput(RaceInput(steering: 1, drift: true))
        controls.showLessonInput(nil)
        XCTAssertTrue(controls.hitTest(brake.center, with: nil) === brake)
        XCTAssertEqual(controls.input.steering, 0)
        XCTAssertEqual(controls.input.throttle, 1)
        XCTAssertFalse(controls.consumeInput().drift)
        XCTAssertTrue(gesture.begin(ObjectIdentifier(brake), at: brake.center))
        XCTAssertEqual(controls.input.brake, 1)
        XCTAssertTrue(brake.isSelected)
        XCTAssertFalse(controls.isLessonLit(.brake))
    }

    func testGuidedLessonRequiresFreshSimultaneousTouchesAndKeepsTargetsLit() throws {
        for leftHanded in [false, true] {
            let controls = RaceControls(frame: CGRect(x: 0, y: 0, width: 540, height: 312))
            controls.setup.leftHanded = leftHanded
            controls.layoutIfNeeded()
            let gesture = try XCTUnwrap(controls.gestureRecognizers?.compactMap { $0 as? RacePadGestureRecognizer }.first)
            let right: RacePad = try XCTUnwrap(find("drive.right", in: controls))
            let drift: RacePad = try XCTUnwrap(find("drive.drift", in: controls))
            let first = ObjectIdentifier(right), second = ObjectIdentifier(drift)
            let target = RaceInput(steering: -0.7, drift: true)
            var matches = 0
            controls.onLessonMatch = { matches += 1 }
            controls.showLessonInput(target)
            controls.set(.right, pressed: true)
            controls.showLessonInput(target, waiting: true)
            XCTAssertTrue(controls.hitTest(right.center, with: nil) === right)
            XCTAssertTrue(right.accessibilityTraits.contains([.button, .selected]))
            XCTAssertTrue(gesture.begin(first, at: drift.center))
            gesture.move(first, to: right.center)
            gesture.finish(first, cancelled: false)
            XCTAssertTrue(gesture.begin(first, at: right.center))
            gesture.finish(first, cancelled: true)
            XCTAssertTrue(gesture.begin(second, at: drift.center))
            XCTAssertEqual(matches, 0)
            XCTAssertTrue(controls.isLessonLit(.right))
            XCTAssertTrue(controls.isLessonLit(.drift))
            controls.set(.nitro, pressed: true, keyboard: true)
            XCTAssertTrue(gesture.begin(first, at: right.center))
            controls.releaseKeyboard()
            XCTAssertEqual(matches, 0)
            gesture.finish(first, cancelled: false)
            controls.showLessonInput(target, waiting: true)
            XCTAssertTrue(gesture.begin(first, at: right.center))
            XCTAssertEqual(matches, 1)
            XCTAssertEqual(controls.input.steering, 0)
            XCTAssertFalse(controls.consumeInput().drift)
            gesture.finish(first, cancelled: false)
            controls.showLessonInput(target, waiting: true)
            XCTAssertTrue(gesture.begin(first, at: right.center))
            XCTAssertEqual(matches, 1)
            controls.releaseAll()
            controls.showLessonInput(target, waiting: true)
            gesture.move(first, to: right.center)
            controls.set(.drift, pressed: true)
            XCTAssertEqual(matches, 1)
            controls.set(.right, pressed: true)
            XCTAssertEqual(matches, 2)
            controls.showLessonInput(RaceInput())
            XCTAssertFalse(right.accessibilityActivate())
            let left: RacePad = try XCTUnwrap(find("drive.left", in: controls))
            let nitro: RacePad = try XCTUnwrap(find("drive.nitro", in: controls))
            controls.showLessonInput(RaceInput(steering: -1), waiting: true)
            XCTAssertFalse(left.accessibilityActivate())
            XCTAssertEqual(matches, 2)
            XCTAssertTrue(right.accessibilityActivate())
            XCTAssertEqual(matches, 3)
            controls.showLessonInput(target, waiting: true)
            XCTAssertFalse(nitro.accessibilityActivate())
            XCTAssertTrue(right.accessibilityActivate())
            XCTAssertFalse(left.accessibilityActivate())
            XCTAssertEqual(matches, 3)
            XCTAssertTrue(drift.accessibilityActivate())
            XCTAssertEqual(matches, 4)
            controls.showLessonInput(nil)
            XCTAssertFalse(controls.consumeInput().drift)
            XCTAssertEqual(controls.input.steering, 0)
            XCTAssertTrue(right.accessibilityTraits.contains(.button))
            XCTAssertFalse(right.isSelected)
        }
    }

    func testGuidedLessonRejectsExtraKeysAndRearmsOnlyAfterAChange() {
        let controls = RaceControls()
        var matches = 0
        let turn = RaceInput(steering: 0.8, brake: 1)
        controls.onLessonMatch = { [weak controls] in
            matches += 1
            controls?.showLessonInput(turn, waiting: true)
        }
        controls.showLessonInput(turn, waiting: true)
        controls.pressKeys([.left, .right, .brake])
        controls.set(.right, pressed: false, keyboard: true)
        controls.releaseKeyboard()
        controls.set(.left, pressed: true)
        controls.set(.left, pressed: false)
        controls.pressKeys([.brake, .nitro])
        controls.set(.left, pressed: true)
        controls.releaseKeyboard()
        XCTAssertEqual(matches, 0)
        controls.pressKeys([.brake])
        XCTAssertEqual(matches, 1)
        controls.releaseKeyboard()
        controls.pressKeys([.brake])
        XCTAssertEqual(matches, 1)
        controls.showLessonInput(RaceInput(brake: 1), waiting: true)
        XCTAssertEqual(matches, 1)
        controls.onLessonMatch = { matches += 1 }
        controls.set(.brake, pressed: true)
        controls.set(.brake, pressed: false)
        XCTAssertEqual(matches, 2)
        XCTAssertEqual(controls.input.brake, 0)
        controls.showLessonInput(RaceInput())
        controls.pressKeys([.left, .brake])
        controls.showLessonInput(turn, waiting: true)
        controls.pressKeys([.brake])
        XCTAssertEqual(matches, 2)
        controls.pressKeys([.left])
        XCTAssertEqual(matches, 3)
    }

    func testPedalFingerCanReturnAndChangePadsIndependentlyOfSteering() throws {
        for leftHanded in [false, true] {
            for method in RaceSteeringSetup.Method.allCases {
                let controls = RaceControls(frame: CGRect(x: 0, y: 0, width: 792, height: 406))
                controls.automaticThrottle = false
                controls.setup.leftHanded = leftHanded
                controls.setup.method = method
                controls.layoutIfNeeded()
                let gesture = try XCTUnwrap(controls.gestureRecognizers?.compactMap { $0 as? RacePadGestureRecognizer }.first)
                let steering = ObjectIdentifier(controls), pedal = ObjectIdentifier(gesture), extra = ObjectIdentifier(controls.subviews[0])
                func point(_ action: RaceControls.Action) -> CGPoint {
                    let rect = controls.frame(of: action)
                    return CGPoint(x: rect.midX, y: rect.midY)
                }
                let gap = CGPoint(x: controls.bounds.midX, y: controls.bounds.midY)
                XCTAssertTrue(gesture.begin(steering, at: point(.right)))
                gesture.move(steering, to: point(.left))
                let held = controls.input.steering
                XCTAssertGreaterThan(held, 0.8)
                XCTAssertTrue(gesture.begin(pedal, at: point(.gas)))
                XCTAssertEqual(controls.input.throttle, 1)
                gesture.move(pedal, to: gap)
                XCTAssertEqual(controls.input.throttle, 0)
                gesture.move(pedal, to: point(.right))
                XCTAssertEqual(controls.input.steering, held)
                gesture.move(pedal, to: point(.gas))
                XCTAssertEqual(controls.input.throttle, 1)
                gesture.move(pedal, to: point(.brake))
                XCTAssertEqual(controls.input.throttle, 0)
                XCTAssertEqual(controls.input.brake, 1)
                gesture.move(pedal, to: gap)
                XCTAssertEqual(controls.input.brake, 0)
                gesture.move(pedal, to: point(.drift))
                XCTAssertTrue(controls.input.drift)
                gesture.move(pedal, to: point(.nitro))
                XCTAssertTrue(controls.input.nitro)
                XCTAssertFalse(controls.consumeInput().drift)
                XCTAssertTrue(gesture.begin(extra, at: point(.gas)))
                gesture.move(pedal, to: point(.gas))
                gesture.finish(pedal, cancelled: true)
                XCTAssertFalse(controls.input.nitro)
                XCTAssertEqual(controls.input.throttle, 1)
                XCTAssertEqual(controls.input.steering, held)
                controls.releaseAll()
                gesture.move(extra, to: point(.gas))
                gesture.move(steering, to: point(.left))
                XCTAssertEqual(controls.input.throttle, 0)
                XCTAssertEqual(controls.input.steering, 0)
            }
        }
    }

    func testShortDriftPressSurvivesOneSampleUnlessCancelledOrOverridden() throws {
        let controls = RaceControls(frame: CGRect(x: 0, y: 0, width: 792, height: 406))
        controls.automaticThrottle = false
        controls.layoutIfNeeded()
        let gesture = try XCTUnwrap(controls.gestureRecognizers?.compactMap { $0 as? RacePadGestureRecognizer }.first)
        let finger = ObjectIdentifier(gesture)
        func point(_ action: RaceControls.Action) -> CGPoint {
            let rect = controls.frame(of: action)
            return CGPoint(x: rect.midX, y: rect.midY)
        }
        func press(_ action: RaceControls.Action) {
            XCTAssertTrue(gesture.begin(finger, at: point(action)))
        }
        for start in [RaceControls.Action.drift, .gas] {
            press(start)
            gesture.move(finger, to: .zero)
            gesture.move(finger, to: point(.drift))
            gesture.finish(finger, cancelled: false)
            XCTAssertTrue(controls.consumeInput().drift)
            XCTAssertFalse(controls.consumeInput().drift)
        }
        press(.gas)
        gesture.move(finger, to: point(.drift))
        gesture.finish(finger, cancelled: true)
        XCTAssertFalse(controls.consumeInput().drift)
        for next in [CGPoint.zero, point(.nitro)] {
            press(.gas)
            gesture.move(finger, to: point(.drift))
            gesture.move(finger, to: next)
            gesture.finish(finger, cancelled: false)
            XCTAssertFalse(controls.consumeInput().drift)
        }
        press(.drift)
        gesture.finish(finger, cancelled: false)
        XCTAssertFalse(controls.input.drift)
        XCTAssertTrue(controls.consumeInput().drift)
        XCTAssertFalse(controls.consumeInput().drift)
        press(.drift)
        XCTAssertTrue(controls.consumeInput().drift)
        XCTAssertTrue(controls.consumeInput().drift)
        gesture.finish(finger, cancelled: false)
        XCTAssertFalse(controls.consumeInput().drift)
        press(.drift)
        gesture.finish(finger, cancelled: true)
        XCTAssertFalse(controls.consumeInput().drift)
        press(.drift)
        gesture.move(finger, to: .zero)
        gesture.finish(finger, cancelled: false)
        XCTAssertFalse(controls.consumeInput().drift)
        press(.drift)
        gesture.finish(finger, cancelled: false)
        for action in [RaceControls.Action.brake, .gas, .nitro] {
            press(action)
            gesture.finish(finger, cancelled: false)
        }
        let idle = controls.consumeInput()
        XCTAssertFalse(idle.drift)
        XCTAssertFalse(idle.nitro)
        XCTAssertEqual(idle.throttle, 0)
        XCTAssertEqual(idle.brake, 0)
        press(.drift)
        controls.set(.drift, pressed: true, keyboard: true)
        controls.set(.drift, pressed: false, keyboard: true)
        gesture.finish(finger, cancelled: true)
        XCTAssertTrue(controls.consumeInput().drift)
        XCTAssertFalse(controls.consumeInput().drift)
        controls.set(.drift, pressed: true, keyboard: true)
        controls.releaseKeyboard()
        XCTAssertFalse(controls.consumeInput().drift)
    }

    func testPedalsStayReachableAndClearTheHUDInBothThrottleModes() throws {
        for (width, height) in [(540, 312), (639, 367), (680, 350), (792, 406), (1326, 972)] {
            let controls = RaceControls(frame: CGRect(x: 0, y: 0, width: width, height: height))
            let hud = RaceHUD(frame: controls.frame, onPause: {}, onRescue: {})
            hud.layoutIfNeeded()
            let map = hud.map
            let buttons = controls.subviews.compactMap { $0 as? UIButton }
            func button(_ id: String) throws -> UIButton {
                try XCTUnwrap(buttons.first { $0.accessibilityIdentifier == id })
            }
            let gas = try button("drive.gas")
            let brake = try button("drive.brake")
            let drift = try button("drive.drift")
            let nitro = try button("drive.nitro")
            XCTAssertEqual(gas.accessibilityLabel, L10n.text("Gas"))
            XCTAssertEqual(brake.accessibilityLabel, L10n.text("Brake"))
            for automatic in [true, false, true] {
                controls.automaticThrottle = automatic
                controls.layoutIfNeeded()
                XCTAssertEqual(gas.isHidden, automatic)
                let visible = buttons.filter { !$0.isHidden }
                XCTAssertEqual(visible.count, automatic ? 5 : 6)
                for (index, key) in visible.enumerated() {
                    XCTAssertTrue(controls.bounds.contains(key.frame))
                    XCTAssertGreaterThanOrEqual(min(key.bounds.width, key.bounds.height), 44)
                    XCTAssertFalse(key.frame.intersects(map.frame))
                    XCTAssertFalse(key.frame.intersects(hud.rescueButton.frame))
                    XCTAssertTrue(visible.dropFirst(index + 1).allSatisfy { !$0.frame.intersects(key.frame) })
                    XCTAssertTrue(controls.hitTest(key.center, with: nil) === key)
                }
                XCTAssertGreaterThan(brake.bounds.width, brake.bounds.height)
                XCTAssertEqual(controls.action(at: brake.center), .brake)
                XCTAssertEqual(controls.action(at: drift.center), .drift)
                if automatic {
                    XCTAssertNotEqual(controls.action(at: gas.center), .gas)
                    continue
                }
                XCTAssertGreaterThan(gas.bounds.height, gas.bounds.width)
                XCTAssertGreaterThan(gas.frame.minX, brake.frame.maxX)
                XCTAssertEqual(controls.action(at: gas.center), .gas)
                for (target, action) in [(brake, RaceControls.Action.brake), (drift, .drift), (nitro, .nitro)] {
                    var reachedTarget = false
                    for step in 0...20 {
                        let t = CGFloat(step) / 20
                        let point = CGPoint(x: gas.center.x + t * (target.center.x - gas.center.x),
                                            y: gas.center.y + t * (target.center.y - gas.center.y))
                        let hit = controls.action(at: point)
                        if hit == action { reachedTarget = true }
                        XCTAssertEqual(hit, reachedTarget ? action : .gas)
                    }
                    XCTAssertTrue(reachedTarget)
                }
            }
        }
    }

    func testAutomaticThrottleYieldsToBrakeAndExplicitGas() {
        let controls = RaceControls()
        controls.set(.drift, pressed: true)
        XCTAssertTrue(controls.input.sanitized.automaticThrottle)
        XCTAssertEqual(controls.input.throttle, 1)
        controls.set(.brake, pressed: true)
        XCTAssertFalse(controls.input.automaticThrottle)
        XCTAssertEqual(controls.input.throttle, 0)
        controls.set(.brake, pressed: false)
        for keyboard in [false, true] {
            controls.set(.gas, pressed: true, keyboard: keyboard)
            XCTAssertFalse(controls.input.sanitized.automaticThrottle)
            XCTAssertEqual(controls.input.throttle, 1)
            controls.set(.gas, pressed: false, keyboard: keyboard)
            XCTAssertTrue(controls.input.automaticThrottle)
        }
        controls.automaticThrottle = false
        XCTAssertFalse(controls.input.automaticThrottle)
        XCTAssertEqual(controls.input.throttle, 0)
        controls.set(.gas, pressed: true)
        XCTAssertFalse(controls.input.automaticThrottle)
        XCTAssertEqual(controls.input.throttle, 1)
    }

    func testManualBrakeTakesPriorityWithoutLosingHeldInputsOrMovingPedals() throws {
        let controls = RaceControls(frame: CGRect(x: 0, y: 0, width: 792, height: 406))
        controls.automaticThrottle = false
        controls.layoutIfNeeded()
        let buttons = controls.subviews.compactMap { $0 as? UIButton }
        let gas = try XCTUnwrap(buttons.first { $0.accessibilityIdentifier == "drive.gas" })
        let brake = try XCTUnwrap(buttons.first { $0.accessibilityIdentifier == "drive.brake" })
        let gasCenter = gas.center, brakeCenter = brake.center
        controls.set(.gas, pressed: true)
        controls.set(.left, pressed: true)
        controls.set(.drift, pressed: true)
        controls.set(.nitro, pressed: true, keyboard: true)
        controls.set(.brake, pressed: true, keyboard: true)
        XCTAssertTrue(gas.isSelected && brake.isSelected)
        XCTAssertEqual(controls.input.throttle, 0)
        XCTAssertEqual(controls.input.brake, 1)
        XCTAssertTrue(controls.input.nitro && controls.input.drift)
        XCTAssertEqual(controls.input.steering, 1)
        controls.releaseKeyboard()
        XCTAssertFalse(brake.isSelected)
        XCTAssertTrue(gas.isSelected)
        XCTAssertEqual(controls.input.throttle, 1)
        XCTAssertEqual(controls.input.brake, 0)
        XCTAssertFalse(controls.input.nitro)
        XCTAssertTrue(controls.input.drift)
        XCTAssertEqual(gas.center, gasCenter)
        XCTAssertEqual(brake.center, brakeCenter)
        controls.releaseAll()
        XCTAssertFalse(gas.isSelected)
        XCTAssertEqual(controls.input.throttle, 0)
    }

    func testReduceMotionStopsPadTravelWithoutReleasingInput() throws {
        let controls = RaceControls(frame: CGRect(x: 0, y: 0, width: 792, height: 406))
        controls.refreshReduceMotion(false)
        controls.layoutIfNeeded()
        let left: RacePad = try XCTUnwrap(find("drive.left", in: controls))
        let brake: RacePad = try XCTUnwrap(find("drive.brake", in: controls))
        controls.set(.brake, pressed: true)
        controls.set(.left, pressed: true)
        XCTAssertFalse(left.transform.isIdentity)
        controls.refreshReduceMotion(true)
        XCTAssertTrue(left.transform.isIdentity)
        XCTAssertTrue(brake.isSelected)
        XCTAssertEqual(controls.input.brake, 1)
        XCTAssertEqual(controls.input.steering, 1)
        controls.refreshReduceMotion(false)
        XCTAssertFalse(left.transform.isIdentity)
        controls.releaseAll()
        XCTAssertTrue(left.transform.isIdentity)
    }

    func testPedalsCarryNoIconOrText() throws {
        let controls = RaceControls(frame: CGRect(x: 0, y: 0, width: 792, height: 406))
        controls.automaticThrottle = false
        controls.layoutIfNeeded()
        for id in ["drive.gas", "drive.brake"] {
            let pad: RacePad = try XCTUnwrap(find(id, in: controls))
            XCTAssertTrue(pad.subviews.compactMap { $0 as? UIImageView }.allSatisfy { $0.image == nil }, id)
            XCTAssertTrue(pad.subviews.compactMap { $0 as? UILabel }.allSatisfy { ($0.text ?? "").isEmpty }, id)
        }
    }

    func testLeftHandedLayoutMirrorsPedalsAndKeepsSteeringOrder() throws {
        for automatic in [true, false] {
            let controls = RaceControls(frame: CGRect(x: 0, y: 0, width: 792, height: 406))
            controls.automaticThrottle = automatic
            var setup = RaceSteeringSetup()
            setup.leftHanded = true
            controls.setup = setup
            controls.layoutIfNeeded()
            let steering = controls.frame(of: .left).union(controls.frame(of: .right))
            XCTAssertLessThan(controls.frame(of: .left).maxX, controls.frame(of: .right).minX + 0.01)
            for action in [RaceControls.Action.brake, .drift, .nitro] {
                XCTAssertLessThan(controls.frame(of: action).maxX, steering.minX)
                XCTAssertTrue(controls.bounds.contains(controls.frame(of: action)))
            }
            XCTAssertTrue(controls.bounds.insetBy(dx: -0.01, dy: -0.01).contains(steering))
        }
    }

    func testSliderSteersProportionallyAndCentresOnRelease() throws {
        let controls = RaceControls(frame: CGRect(x: 0, y: 0, width: 792, height: 406))
        var setup = RaceSteeringSetup()
        setup.method = .slider
        controls.setup = setup
        controls.layoutIfNeeded()
        let left: RacePad = try XCTUnwrap(find("drive.left", in: controls))
        let slider: RaceSteeringSlider = try XCTUnwrap(find("drive.slider", in: controls))
        XCTAssertTrue(left.isHidden)
        XCTAssertFalse(slider.isHidden)
        slider.accessibilityIncrement()
        XCTAssertLessThan(controls.input.steering, 0)
        slider.accessibilityDecrement()
        XCTAssertEqual(controls.input.steering, 0, accuracy: 0.001)
        for _ in 0..<20 { slider.accessibilityDecrement() }
        XCTAssertEqual(controls.input.steering, 1, accuracy: 0.001)
        controls.releaseAll()
        XCTAssertEqual(controls.input.steering, 0)
        controls.steer(to: controls.sliderReach * 0.5)
        XCTAssertFalse(controls.input.steeringButton)
        let half = controls.input.steering
        XCTAssertLessThan(half, -0.2)
        controls.steer(to: controls.sliderReach * 3)
        XCTAssertEqual(controls.input.steering, -1, accuracy: 0.001)
        XCTAssertTrue(controls.input.sanitized.steeringButton)
        XCTAssertLessThan(controls.input.steering, half)
        controls.steer(to: -controls.sliderReach)
        XCTAssertEqual(controls.input.steering, 1, accuracy: 0.001)
        XCTAssertTrue(controls.input.sanitized.steeringButton)
        setup.feel = .sharp
        let reach = controls.sliderReach
        controls.setup = setup
        XCTAssertLessThan(controls.sliderReach, reach)
        XCTAssertEqual(controls.input.steering, 0)
    }

    func testSensitivityScalesButtonsAndSurvivesRelaunch() throws {
        let suite = "RacingInterfaceTests.\(UUID().uuidString)"
        let store = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        XCTAssertEqual(RaceSteeringSetup(store: store), RaceSteeringSetup())
        let controls = RaceControls()
        controls.forwardSpeed = 40
        var outputs = [Double]()
        for feel in RaceSteeringSetup.Feel.allCases {
            var setup = RaceSteeringSetup()
            setup.feel = feel
            setup.leftHanded = true
            setup.save(to: store)
            controls.setup = RaceSteeringSetup(store: store)
            XCTAssertEqual(controls.setup, setup)
            controls.set(.left, pressed: true)
            outputs.append(controls.input.steering)
        }
        XCTAssertLessThan(outputs[0], outputs[1])
        XCTAssertLessThan(outputs[1], outputs[2])
        XCTAssertEqual(outputs[1], RaceControls.touchSteeringScale(for: 40), accuracy: 0.001)
    }

    func testCornerAndStraightHintsLeaveWithTheirPlaceAndReturnOnlyOnce() throws {
        let suite = "RacingInterfaceTests.\(UUID().uuidString)"
        let store = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let race = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        for _ in 0..<960 { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
        XCTAssertGreaterThan(race.elapsed, 11)
        let track = race.track
        func bend(_ along: Double) -> Double { [0.0, 18, 30, 44, 60].map { abs(track.curvature(at: along + $0)) }.max() ?? 0 }
        let spots = Array(stride(from: 0.0, to: track.length, by: 4))
        let corner = try XCTUnwrap(spots.first { abs(track.curvature(at: $0 + 30)) > 1 / 60 })
        let straight = try XCTUnwrap(spots.first { bend($0) < 1 / 160 })
        for (step, place, away) in [(RaceTutorial.Step.drift, corner, straight), (.nitro, straight, corner)] {
            store.set(RaceTutorial.Step.allCases.filter { $0 != step }.map(\.rawValue), forKey: "race.hints.v2")
            var tutorial = RaceTutorial(store: store)
            func hold(_ along: Double, seconds: Double) {
                race.place(along: along, lateral: 0, speed: 20)
                for _ in 0..<Int(seconds * 60) { tutorial.update(race, input: RaceInput(throttle: 1), automaticThrottle: true, dt: 1.0 / 60) }
            }
            for _ in 0..<2 {
                hold(place, seconds: 1.6)
                XCTAssertEqual(tutorial.current, step)
                hold(away, seconds: 0.1)
                XCTAssertNil(tutorial.current, "\(step) must not stay once its place has passed")
                hold(away, seconds: 3)
                XCTAssertNil(tutorial.current)
            }
            hold(place, seconds: 4)
            XCTAssertNil(tutorial.current, "\(step) has been shown twice")
            XCTAssertTrue(RaceTutorial(store: store).finished)
        }
    }

    func testEachTutorialHintShowsAtMostTwiceAndNeverReturns() throws {
        let suite = "RacingInterfaceTests.\(UUID().uuidString)"
        let store = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        var tutorial = RaceTutorial(store: store)
        let race = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        var shown = [RaceTutorial.Step: Double]()
        var seen = [RaceTutorial.Step]()
        for _ in 0..<5400 {
            let last = tutorial.current
            let input = RaceInput(throttle: 0.6)
            race.step(1.0 / 60, input: input)
            tutorial.update(race, input: input, automaticThrottle: true, dt: 1.0 / 60)
            guard let step = tutorial.current else { continue }
            if step != last { seen.append(step) }
            shown[step, default: 0] += 1.0 / 60
        }
        XCTAssertEqual(Array(seen.prefix(2)), [.launch, .steer])
        XCTAssertEqual(seen.filter { $0 == .launch }.count, 1)
        for step in Set(seen) { XCTAssertLessThanOrEqual(seen.filter { $0 == step }.count, 2, "\(step)") }
        XCTAssertTrue(shown.values.allSatisfy { $0 <= RaceTutorial.hold * 2 + 0.2 })
        var again = RaceTutorial(store: store)
        again.startRace()
        let second = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        for _ in 0..<600 {
            second.step(1.0 / 60, input: RaceInput(throttle: 0.6))
            again.update(second, input: RaceInput(throttle: 0.6), automaticThrottle: true, dt: 1.0 / 60)
            XCTAssertFalse(again.current.map { step in seen.filter { $0 == step }.count == 2 } ?? false)
        }
    }

    func testOppositeSteeringAndBrakeOverrideAutomaticThrottle() {
        let controls = RaceControls()
        controls.set(.left, pressed: true)
        XCTAssertEqual(controls.input.steering, 1)
        controls.set(.left, pressed: false)
        controls.set(.right, pressed: true)
        XCTAssertEqual(controls.input.steering, -1)
        XCTAssertTrue(controls.input.steeringButton)
        controls.set(.left, pressed: true)
        XCTAssertEqual(controls.input.steering, 0)
        XCTAssertFalse(controls.input.steeringButton)
        controls.set(.brake, pressed: true)
        XCTAssertEqual(controls.input.throttle, 0)
        XCTAssertEqual(controls.input.brake, 1)
    }

    func testTouchSteeringScalesWithSpeedAndKeepsDriftCountersteer() {
        let controls = RaceControls()
        controls.set(.left, pressed: true)
        XCTAssertEqual(controls.input.steering, 1, accuracy: 0.001)
        controls.forwardSpeed = 40
        XCTAssertEqual(controls.input.steering, RaceControls.touchSteeringScale(for: 40), accuracy: 0.001)
        controls.forwardSpeed = 60
        controls.set(.drift, pressed: true)
        XCTAssertEqual(controls.input.steering, RaceControls.touchSteeringScale(for: 60), accuracy: 0.001)
        controls.forwardSpeed = .nan
        controls.set(.drift, pressed: false)
        XCTAssertEqual(controls.input.steering, 1, accuracy: 0.001)
    }

    func testTouchSteeringRemainsProgressiveAtRacingSpeed() {
        let scales = [0, 20, 30, 40, 60].map(RaceControls.touchSteeringScale)
        XCTAssertEqual(scales[0], 1, accuracy: 0.001)
        XCTAssertTrue(zip(scales, scales.dropFirst()).allSatisfy { $0 > $1 })
        XCTAssertGreaterThan(scales[3], 0.69)
        XCTAssertGreaterThan(scales[4], 0.68)
    }

    func testKeyboardSteeringStaysFullAndDoesNotReleaseTouchState() {
        let controls = RaceControls()
        controls.forwardSpeed = 60
        controls.set(.left, pressed: true)
        let touchSteering = controls.input.steering
        XCTAssertGreaterThan(touchSteering, 0)
        XCTAssertLessThan(touchSteering, 1)
        controls.set(.left, pressed: true, keyboard: true)
        XCTAssertFalse(controls.input.steeringButton)
        XCTAssertEqual(controls.input.steering, 1, accuracy: 0.001)
        controls.set(.right, pressed: true, keyboard: true)
        XCTAssertFalse(controls.input.steeringButton)
        controls.set(.right, pressed: false, keyboard: true)
        controls.set(.left, pressed: false, keyboard: true)
        XCTAssertTrue(controls.input.steeringButton)
        XCTAssertEqual(controls.input.steering, touchSteering, accuracy: 0.001)
        controls.set(.left, pressed: true, keyboard: true)
        controls.set(.left, pressed: false)
        XCTAssertTrue(controls.input.sanitized.steeringButton)
        XCTAssertEqual(controls.input.steering, 1, accuracy: 0.001)
        controls.set(.left, pressed: false, keyboard: true)
        XCTAssertEqual(controls.input.steering, 0, accuracy: 0.001)
    }

    func testTouchKeyboardUnionCancelsOppositeSteeringAndReleaseAllClearsBoth() {
        let controls = RaceControls()
        controls.automaticThrottle = false
        controls.set(.left, pressed: true)
        controls.set(.right, pressed: true, keyboard: true)
        controls.set(.gas, pressed: true)
        controls.set(.nitro, pressed: true, keyboard: true)
        XCTAssertEqual(controls.input.steering, 0, accuracy: 0.001)
        XCTAssertFalse(controls.input.steeringButton)
        XCTAssertEqual(controls.input.throttle, 1)
        XCTAssertTrue(controls.input.nitro)
        controls.releaseAll()
        XCTAssertEqual(controls.input.steering, 0, accuracy: 0.001)
        XCTAssertEqual(controls.input.throttle, 0)
        XCTAssertFalse(controls.input.nitro)
    }

    func testGameSupportsLandscapeAndNoCameraPermission() throws {
        let bundle = Bundle(for: AppDelegate.self)
        XCTAssertEqual(bundle.object(forInfoDictionaryKey: "UIRequiresFullScreen") as? Bool, true)
        let orientations = bundle.object(forInfoDictionaryKey: "UISupportedInterfaceOrientations") as? [String]
        XCTAssertTrue(orientations?.contains("UIInterfaceOrientationLandscapeLeft") == true)
        XCTAssertTrue(orientations?.contains("UIInterfaceOrientationLandscapeRight") == true)
        let rawData = try Data(contentsOf: XCTUnwrap(bundle.url(forResource: "Info", withExtension: "plist")))
        let rawPlist = try XCTUnwrap(PropertyListSerialization.propertyList(from: rawData, format: nil) as? [String: Any])
        let iPadOrientations = rawPlist["UISupportedInterfaceOrientations~ipad"] as? [String]
        XCTAssertTrue(iPadOrientations?.contains("UIInterfaceOrientationLandscapeLeft") == true)
        XCTAssertTrue(iPadOrientations?.contains("UIInterfaceOrientationLandscapeRight") == true)
        XCTAssertNil(bundle.object(forInfoDictionaryKey: "NSCameraUsageDescription"))
    }

    func testLayoutUsesSafeAreaOnPhonesAndTablets() {
        let duo = RaceLayout(bounds: CGRect(x: 0, y: 0, width: 736, height: 360), safeInsets: UIEdgeInsets(top: 0, left: 24, bottom: 0, right: 24))
        XCTAssertTrue(duo.isCompact)
        XCTAssertTrue(duo.safeBounds.contains(duo.stageRect))
        XCTAssertTrue(duo.safeBounds.contains(duo.hudBounds))
        XCTAssertGreaterThanOrEqual(duo.contentRect.minX, 24)

        let iPad = RaceLayout(bounds: CGRect(x: 0, y: 0, width: 1366, height: 1024), safeInsets: UIEdgeInsets(top: 24, left: 0, bottom: 20, right: 0))
        XCTAssertFalse(iPad.isCompact)
        XCTAssertTrue(iPad.safeBounds.contains(iPad.stageRect))
        XCTAssertLessThanOrEqual(iPad.stageRect.width, 1180)
        XCTAssertGreaterThan(iPad.scale, duo.scale)
    }

    func testNoHintBannerOrCalloutCoversAnInstrumentOrAControl() throws {
        for (width, height) in [(631, 363), (700, 378), (820, 428), (640, 320), (1144, 788), (1326, 972)] {
            for mode in [RaceMode.circuit, .drift, .checkpoint, .free] {
                for (automatic, leftHanded, slider) in [(true, false, false), (false, false, false), (true, true, false), (false, true, true)] {
                    let controls = RaceControls(frame: CGRect(x: 0, y: 0, width: width, height: height))
                    controls.automaticThrottle = automatic
                    var setup = RaceSteeringSetup()
                    setup.leftHanded = leftHanded
                    setup.method = slider ? .slider : .buttons
                    controls.setup = setup
                    controls.layoutIfNeeded()
                    let hud = RaceHUD(frame: controls.frame, onPause: {}, onRescue: {})
                    hud.anchor = { controls.frame(of: $0) }
                    hud.sliderSteering = slider
                    let race = RaceSimulation(trackID: 0, mode: mode, vehicleID: 0, upgrades: UpgradeState())
                    hud.install(race, names: ["You", "Alder", "Vesper", "Cinder"])
                    for _ in 0..<200 { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
                    XCTAssertEqual(race.phase, .racing)
                    let layout = "\(width)x\(height) \(mode) auto \(automatic) left \(leftHanded) slider \(slider)"
                    for step in RaceTutorial.Step.allCases where step != .launch && !(step == .gas && automatic) {
                        hud.tutorial = step
                        hud.hint.hide(reduceMotion: true)
                        hud.update(race)
                        XCTAssertNotNil(hud.hint.shown, "\(step) \(layout)")
                        XCTAssertTrue(hud.bounds.contains(hud.hint.frame), "\(step) \(layout)")
                        for fixture in hud.fixtures { XCTAssertFalse(fixture.intersects(hud.hint.frame), "\(step) \(layout) \(fixture) \(hud.hint.frame)") }
                    }
                    for damaged in [false, true] {
                        if damaged {
                            guard mode != .free else { continue }
                            for _ in 0..<900 where race.player.integrity > 0.99 { race.step(1.0 / 60, input: RaceInput(steering: 1, throttle: 1)) }
                            hud.update(race)
                            hud.layoutIfNeeded()
                            XCTAssertLessThan(race.player.integrity, 0.99, layout)
                        }
                        for message in [hud.banner.frame, hud.callouts.frame] {
                            for fixture in hud.fixtures.filter({ $0.minY > 20 }) { XCTAssertFalse(fixture.intersects(message), "\(layout) \(fixture) \(message)") }
                        }
                        for (index, panel) in hud.panels.enumerated() {
                            XCTAssertTrue(hud.bounds.insetBy(dx: -8, dy: 0).contains(panel), "\(layout) \(panel)")
                            for other in hud.panels.dropFirst(index + 1) { XCTAssertFalse(panel.intersects(other), "\(layout) damaged \(damaged) \(panel) \(other)") }
                            for fixture in hud.fixtures where !panel.insetBy(dx: -1, dy: -1).contains(fixture) && fixture != panel {
                                XCTAssertFalse(panel.intersects(fixture), "\(layout) damaged \(damaged) \(panel) \(fixture)")
                            }
                        }
                    }
                }
            }
        }
    }

    func testResetFeedbackKeepsTheSignAndFractionalSeconds() throws {
        let hud = RaceHUD(frame: CGRect(x: 0, y: 0, width: 631, height: 363), onPause: {}, onRescue: {})
        let feedback: RaceReadout = try XCTUnwrap(find("race.timeFeedback", in: hud))
        for mode in [RaceMode.circuit, .drift] {
            let race = RaceSimulation(trackID: 0, mode: mode, vehicleID: 0, upgrades: UpgradeState())
            hud.install(race, names: [])
            for _ in 0..<(mode == .circuit ? 34 : 853) { race.step(0.1, input: RaceInput()) }
            race.resetCar()
            hud.update(race)
            let expected = mode == .circuit ? "+5" : "−" + 2.7.formatted(.number)
            XCTAssertEqual(feedback.accessibilityLabel, expected)
            XCTAssertGreaterThan(feedback.alpha, 0)
        }
    }

    func testMissionProgressAndEliteLabelStayClearOfTheDrivingHUD() throws {
        for (width, height) in [(631, 363), (820, 428), (1144, 788)] {
            let hud = RaceHUD(frame: CGRect(x: 0, y: 0, width: width, height: height), onPause: {}, onRescue: {})
            let title: RaceTag = try XCTUnwrap(find("race.mission", in: hud))
            let status: RaceTag = try XCTUnwrap(find("race.missionStatus", in: hud))
            let elite: RaceTag = try XCTUnwrap(find("race.elite", in: hud))
            let chain: RaceDriftReadout = try XCTUnwrap(find("race.chain", in: hud))
            for mode in [RaceMode.circuit, .checkpoint, .drift, .free] {
                let race = RaceSimulation(trackID: 0, mode: mode, vehicleID: 0, upgrades: UpgradeState(), elite: true)
                hud.install(race, names: [])
                XCTAssertEqual(elite.isHidden, mode != .circuit)
                XCTAssertEqual(title.isHidden, mode == .free)
                XCTAssertEqual(status.isHidden, mode == .free)
                guard let mission = race.mission else { continue }
                XCTAssertEqual(title.accessibilityLabel, mission.title)
                XCTAssertEqual(status.text, mission.progress(in: race) ?? L10n.text("Finish to confirm"))
                for tag in [title, status, elite] where !tag.isHidden {
                    XCTAssertTrue(hud.bounds.contains(tag.frame))
                    XCTAssertFalse(tag.frame.intersects(chain.frame))
                    XCTAssertFalse(tag.frame.intersects(hud.lights.frame))
                    for other in hud.fixtures where other != tag.frame { XCTAssertFalse(tag.frame.intersects(other)) }
                }
                if mode == .circuit {
                    XCTAssertEqual(elite.text, L10n.text("Elite"))
                    for _ in 0..<34 { race.step(0.1, input: RaceInput()) }
                    race.place(along: 40, lateral: 0, speed: 20)
                    race.step(0.1, input: RaceInput())
                    hud.update(race)
                    XCTAssertEqual(status.text, L10n.text("Target met"))
                }
            }
        }
    }

    func testFinalLapDuelCallsOnlyOnceWhenTheLeaderIsClose() throws {
        let race = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        let length = race.track.length
        for _ in 0..<1500 {
            race.step(0.1, input: RaceInput())
            if race.opponents.contains(where: { $0.progress > length * 1.2 }) { break }
        }
        let leader = try XCTUnwrap(race.opponents.map(\.progress).max())
        XCTAssertGreaterThan(leader, length * 1.2)
        for distance in [length * 0.4, length * 0.8, leader - 50] {
            race.place(along: distance, lateral: 0, speed: 30)
        }
        let hud = RaceHUD(frame: CGRect(x: 0, y: 0, width: 631, height: 363), onPause: {}, onRescue: {})
        hud.reduceMotion = true
        hud.install(race, names: [])
        XCTAssertTrue(hud.callouts.idle)
        for gap in [-10.0, 10.0] {
            for _ in 0..<3 { race.step(0.1, input: RaceInput()) }
            let lead = try XCTUnwrap(race.opponents.map(\.progress).max())
            race.place(along: lead + gap, lateral: 0, speed: 30)
            race.step(1 / 60, input: RaceInput())
            hud.update(race)
            XCTAssertEqual(hud.callouts.idle, gap > 0)
            hud.callouts.clear()
        }
    }

    func testFinalLapBannerShowsTheRaceTimeOfTheFirstLapWhenTheHUDArrivesLate() throws {
        let race = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        for _ in 0..<200 { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
        for spot in [race.track.length * 0.4, race.track.length * 0.8, race.track.length - 30] { race.place(along: spot, lateral: 0, speed: 30) }
        for _ in 0..<20 { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
        let hud = RaceHUD(frame: CGRect(x: 0, y: 0, width: 820, height: 428), onPause: {}, onRescue: {})
        hud.install(race, names: ["", "", "", ""])
        XCTAssertEqual(race.lap, 1)
        for _ in 0..<200 where race.lap == 1 { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
        XCTAssertEqual(race.lap, 2)
        let crossed = race.elapsed
        for _ in 0..<3 { race.step(1.0 / 60, input: RaceInput(throttle: 1)) }
        hud.update(race)
        XCTAssertTrue(hud.banner.showing)
        let shown = [crossed - 0.02, crossed - 0.01, crossed, crossed + 0.01].map { L10n.text("Lap %ld  %@", 1, RaceUI.time($0)) }
        XCTAssertTrue(shown.contains(hud.banner.note), "\(hud.banner.note) for a crossing at \(crossed)")
    }

    func testWallHintKeepsSteerTowardCenterForTwoSeconds() {
        let hud = RaceHUD(onPause: {}, onRescue: {})
        let race = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        for _ in 0..<181 { race.step(1.0 / 60, input: RaceInput()) }
        for _ in 0..<900 where race.collisionCount == 0 {
            race.step(1.0 / 60, input: RaceInput(steering: 1, throttle: 1))
        }
        XCTAssertEqual(race.collisionCount, 1)
        hud.update(race)
        XCTAssertEqual(hud.hint.text, L10n.text("Steer toward the middle of the track."))
        XCTAssertFalse(hud.hint.isHidden)
        for _ in 0..<60 { race.step(1.0 / 60, input: RaceInput(steering: -1, throttle: 1)) }
        XCTAssertGreaterThan(race.wallHintRemaining, 0.8)
        hud.update(race)
        XCTAssertEqual(hud.hint.shown, L10n.text("Steer toward the middle of the track."))
        XCTAssertFalse(hud.hint.isHidden)
    }
}
