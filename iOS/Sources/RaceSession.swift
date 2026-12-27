import Foundation
import simd

final class RaceSimulation {
    static let checkpointCount = 6
    static let lapCount = 2
    static let driftDuration = 90.0
    static let precisionBonus = 3
    static let chainWindow = 2.5
    static let retraceAllowance = 4.0
    static let strayRadius = 120.0
    static let strayAllowance = 0.15
    static let strayFade = 0.32
    static let impactLockout = 0.6
    static let impactKeep = 0.25
    static let resetPenalty = 5.0
    static let wallHintHold = 2.0
    static let nitroBurn = 0.19
    static let nitroDrift = 0.13
    static let nitroIdle = 0.018
    static let launchWindow = 0.32
    static let launchSpoil = 1.0
    static let launchDuration = 1.1
    static let wheelspinDuration = 1.0
    static let finishAllowance = 90.0
    static let cooldownPace = 15.0
    static let passMargin = 0.6

    let track: RaceTrack
    let mode: RaceMode
    let upgrades: UpgradeState
    let checkpointGates: [CheckpointGate]
    let elite: Bool
    let missionStep: Int
    let mission: RaceMission?
    let id = UUID()
    private(set) var phase = RacePhase.countdown
    private(set) var countdown = 3.0
    private(set) var penalty = 0.0
    private(set) var shelter = 0.0
    private(set) var player: RaceCar
    private(set) var opponents: [RaceCar]
    private(set) var driftScore = 0.0
    private(set) var combo = 1
    private(set) var chainScore = 0.0
    private(set) var lastChainScore = 0.0
    private(set) var chainCut = false
    private(set) var chainRemaining = 0.0
    private(set) var driftActive = false
    private(set) var cornersLinked = 0
    private(set) var skillCounts = [RaceSkill: Int]()
    private(set) var launch = RaceLaunch.waiting
    private(set) var finishDeadline: Double?
    private(set) var result: RaceResult?
    private(set) var collisionCount = 0
    private(set) var playerContactCount = 0
    private(set) var wallHintRemaining = 0.0
    private(set) var needsRescue = false
    private(set) var hasRecovered = false
    private(set) var checkpointsPassed = 0
    private(set) var precisionGates = 0
    private(set) var checkpointTimeRemaining: Double
    private(set) var timeFeedback: Double?

    private let handling: RaceHandling
    private var order: [Int]
    private var drivers = [RaceDriver]()
    private var chauffeur: RaceDriver?
    private var skills: RaceSkillTracker
    private var previousPhase = RacePhase.countdown
    private var clock = 0.0
    private var slowTime = 0.0
    private var wrongWayTime = 0.0
    private var driftChain = 0.0
    private var chainSkillScore = 0.0
    private var driftGrace = 0.0
    private var farthest = -Double.infinity
    private var straySlide = 0.0
    private var steeringReversals = 0.0
    private var heldSteering = 0.0
    private var uncorrectedSlide = 0.0
    private var brakingTime = 0.0
    private var brakeCredit = 0.0
    private var steeringSide = 0.0
    private var chainCorners = Set<Int>()
    private var timeFeedbackRemaining = 0.0
    private var contactSoundCooldown = 0.0
    private var impactLockout = 0.0
    private var nitroHeld = false
    private var launchSpoiled = false
    private var events = [GameEvent]()

    var bankedDriftScore: Int { result?.driftScore ?? Int(max(0, driftScore - chainScore)) }
    var slipstream: Double { player.draft }
    var touchingWall: Bool { player.touchingWall }
    var lap: Int { min(Self.lapCount, Int(max(0, player.progress - RaceTrack.startLine) / track.length) + 1) }
    var elapsed: Double { clock + penalty }
    var remaining: Double { max(0, Self.driftDuration - elapsed) }
    var recoverCost: Int { upgrades.revive == 0 ? 50 : Int(UpgradeKind.revive.levels[upgrades.revive - 1].value) }
    private var finishDistance: Double { track.line(afterLaps: Self.lapCount) }

    var ranking: Int { 1 + (order.firstIndex(of: 0) ?? 0) }

    var standings: [RaceStanding] {
        order.enumerated().map { place, index in
            let car = car(index)
            let gap: Double
            if let mine = player.finishTime, let theirs = car.finishTime { gap = theirs - mine }
            else { gap = (player.progress - car.progress) / max(14, max(player.progress, car.progress) / max(1, clock)) }
            return RaceStanding(name: index == 0 ? nil : track.rivals[index - 1].name, vehicleID: car.vehicleID, place: place + 1, gap: gap, finishTime: car.finishTime)
        }
    }

    private static func leads(_ first: RaceCar, _ second: RaceCar) -> Bool {
        switch (first.finishTime, second.finishTime) {
        case let (mine?, theirs?): mine < theirs - 0.0001
        case (.some, nil): true
        case (nil, .some): false
        case (nil, nil): first.progress > second.progress + passMargin
        }
    }

    private func car(_ index: Int) -> RaceCar { index == 0 ? player : opponents[index - 1] }

    func rivalVisibility(at index: Int) -> Float {
        let rival = opponents[index]
        if rival.finishTime == nil && player.finishTime == nil && shelter == 0 { return 1 }
        var gap = simd_distance(rival.position, player.position)
        var share = 1.0
        if rival.finishTime != nil {
            share = min(1, (finishDistance + 45 - rival.progress) / 20)
            for other in opponents.indices where other != index && opponents[other].finishTime == nil {
                gap = min(gap, simd_distance(rival.position, opponents[other].position))
            }
        }
        return Float(max(0, min(share, (gap - 5.7) / 4)))
    }

    private func rank() {
        for _ in 1..<max(2, order.count) {
            for place in order.indices.dropLast() where Self.leads(car(order[place + 1]), car(order[place])) {
                order.swapAt(place, place + 1)
            }
        }
    }

    static func checkpointStartTime(trackID: Int) -> Double { RaceTrack.with(id: trackID).checkpointStartTime }
    static func gateBonus(trackID: Int) -> Int { RaceTrack.with(id: trackID).gateBonus }

    init(trackID: Int, mode: RaceMode, vehicleID: Int, upgrades: UpgradeState, seed: UInt64 = 0, elite: Bool = false, missionStep: Int = 0) {
        let track = mode == .free ? RaceTrack.arena : RaceTrack.with(id: trackID)
        self.track = track
        self.mode = mode
        self.upgrades = upgrades
        handling = RaceHandling(track: track, mode: mode)
        self.elite = mode == .circuit && elite
        self.missionStep = missionStep
        mission = RaceMission.goal(trackID: track.id, mode: mode, step: missionStep, elite: self.elite)
        checkpointGates = mode == .checkpoint
            ? zip([0.12, 0.29, 0.46, 0.63, 0.80, 0.97], [3.2, -3.2, 3.2, -3.2, 3.2, -3.2])
                .map { CheckpointGate(distance: $0.0 * track.length, bonusLateral: $0.1) }
            : []
        checkpointTimeRemaining = mode == .checkpoint ? track.checkpointStartTime : 0
        func gridCar(vehicleID: Int, slot: Int, tuning: RaceCarTuning) -> RaceCar {
            let (distance, lateral) = RaceTrack.gridSlot(slot)
            let sample = track.sample(at: distance)
            return RaceCar(vehicleID: vehicleID, position: sample.position + sample.right * lateral,
                           heading: atan2(sample.forward.x, sample.forward.y), progress: distance,
                           lastAlong: track.nearest(to: sample.position).along, lateral: lateral, tuning: tuning)
        }
        let playerVehicle = min(VehicleSkin.catalog.count - 1, max(0, vehicleID))
        let rivals = mode == .circuit ? RaceRival.forRace(on: track, elite: self.elite, seed: seed) : []
        let player = gridCar(vehicleID: playerVehicle, slot: rivals.count, tuning: RaceCarTuning(upgrades: upgrades))
        let opponents = rivals.enumerated().map { gridCar(vehicleID: $0.element.vehicleID, slot: $0.offset, tuning: $0.element.tuning) }
        self.player = player
        self.opponents = opponents
        order = Array(1..<(opponents.count + 1)) + [0]
        skills = RaceSkillTracker(player: player, opponents: opponents, track: track)
        drivers = rivals.enumerated().map {
            RaceDriver(rival: $0.element, gridIndex: $0.offset, track: track, startLateral: opponents[$0.offset].lateral, seed: seed)
        }
    }

    func step(_ deltaTime: Double, input: RaceInput) {
        guard deltaTime.isFinite, deltaTime > 0, phase == .countdown || phase == .racing || phase == .finished else { return }
        var left = min(0.1, deltaTime)
        let input = input.sanitized
        while left > 0.000001 {
            let dt = min(1.0 / 120, left)
            left -= dt
            if phase == .finished {
                coast(input: input, dt: dt)
                continue
            }
            watchLaunch(nitro: input.nitro, accelerating: input.throttle > 0 && input.brake == 0, dt: dt)
            if phase == .countdown {
                countdown = max(0, countdown - dt)
                if countdown <= 0.00001 {
                    phase = .racing
                    events.append(.revive)
                }
                continue
            }
            guard phase == .racing else { break }
            advanceRace(input: input, dt: mode == .drift ? min(dt, remaining) : dt)
        }
    }

    private func watchLaunch(nitro: Bool, accelerating: Bool, dt: Double) {
        let pressed = nitro && !nitroHeld
        nitroHeld = nitro
        guard launch == .waiting else { return }
        if elapsed == 0, phase == .countdown {
            if pressed, countdown > Self.launchWindow, countdown <= Self.launchSpoil { launchSpoiled = true }
            if nitro, !pressed, countdown > Self.launchWindow, countdown - dt <= Self.launchWindow { launchSpoiled = true }
            return
        }
        guard mode != .free else { launch = .clean; return }
        if nitro, accelerating, launchSpoiled {
            launch = .wheelspin
            player.wheelspin = Self.wheelspinDuration
        } else if nitro, accelerating, elapsed <= Self.launchWindow {
            launch = .perfect
            player.launchBoost = Self.launchDuration
            award(.perfectStart)
        } else if elapsed > Self.launchWindow || launchSpoiled {
            launch = .clean
        }
    }

    private func advanceRace(input: RaceInput, dt: Double) {
        clock += dt
        contactSoundCooldown = max(0, contactSoundCooldown - dt)
        timeFeedbackRemaining = max(0, timeFeedbackRemaining - dt)
        if timeFeedbackRemaining == 0 { timeFeedback = nil }
        if mode == .checkpoint { checkpointTimeRemaining = max(0, checkpointTimeRemaining - dt) }
        let progressBefore = player.progress
        let positionBefore = player.position
        let hit = handling.advance(&player, input: input, canReverse: true, playerControlled: true, dt: dt)
        if hit.touching {
            player.driftCharge = 0
            player.exitBoost = 0
        }
        wallHintRemaining = max(0, wallHintRemaining - dt)
        if hit.counted {
            collisionCount += 1
            wallHintRemaining = Self.wallHintHold
            events.append(.crash)
        }
        if hit.counted {
            chainCut = chainScore > 0
            driftScore -= chainScore * (1 - Self.impactKeep)
            chainScore *= Self.impactKeep
        }
        if shelter > 0 { shelter = max(opponents.contains { $0.finishTime == nil && simd_distance($0.position, player.position) < 5.8 } ? 0.02 : 0, shelter - dt) }
        var touched = false
        if mode == .circuit {
            touched = driveRivals(dt: dt)
            player.draft = RaceSkillTracker.draft(for: player, behind: opponents, skipping: nil, dt: dt)
        }
        rank()
        updateDrift(dt: dt, collision: hit.counted || touched, input: input)
        for skill in skills.update(player: player, opponents: opponents, track: track, lap: lap, hitRail: hit.counted, dt: dt) where mode != .free {
            award(skill)
        }
        watchForTrouble(dt: dt)
        conclude(progressBefore: progressBefore, positionBefore: positionBefore, hit: hit.counted, dt: dt)
    }

    private func driveRivals(dt: Double) -> Bool {
        let before = opponents.map(\.progress)
        let racingPlayer = player.finishTime == nil ? player : nil
        for index in opponents.indices {
            if opponents[index].finishTime != nil {
                if racingPlayer != nil { coastRival(index, dt: dt) }
                continue
            }
            let input = drivers[index].input(for: opponents[index], player: racingPlayer, others: opponents, selfIndex: index,
                                             track: track, elapsed: clock, dt: dt)
            _ = handling.advance(&opponents[index], input: input, canReverse: true, dt: dt)
            opponents[index].draft = max(RaceSkillTracker.draft(for: opponents[index], behind: opponents, skipping: index, dt: dt),
                                         RaceSkillTracker.draft(for: opponents[index], behind: [player], skipping: nil, dt: dt))
            if !opponents[index].boosting {
                let gain = opponents[index].tailLoose ? Self.nitroDrift : Self.nitroIdle
                opponents[index].nitro = min(1, opponents[index].nitro + gain * dt)
            }
        }
        let touched = meetCars()
        for index in opponents.indices where opponents[index].finishTime == nil && opponents[index].progress >= finishDistance {
            opponents[index].finishTime = crossing(finishDistance, from: before[index], to: opponents[index].progress, dt: dt)
        }
        return touched
    }

    private func coast(input: RaceInput, dt: Double) {
        guard mode != .free else { return }
        let integrity = player.integrity
        var guide = chauffeur ?? RaceDriver(guiding: player, track: track)
        let line = guide.rollOut(player, others: opponents, track: track, elapsed: clock, dt: dt)
        chauffeur = guide
        _ = handling.advance(&player, input: RaceInput(steering: line.steering, brake: max(input.brake, line.brake)), canReverse: false, dt: dt)
        player.integrity = integrity
        for index in opponents.indices { coastRival(index, dt: dt) }
        _ = pushCars()
    }

    private func coastRival(_ index: Int, dt: Double) {
        let car = opponents[index]
        var drive = drivers[index].input(for: car, player: player, others: opponents, selfIndex: index, track: track, elapsed: clock, dt: dt)
        if car.progress > finishDistance {
            let over = car.speed - Self.cooldownPace
            let hurry = car.speed - clearPace(for: index)
            drive = RaceInput(steering: drive.steering, throttle: hurry > -0.5 ? 0 : min(drive.throttle, max(0, -over * 0.2)),
                              brake: max(over > 3 ? 0.25 : 0, drive.brake, min(1, hurry * 0.5)))
        }
        _ = handling.advance(&opponents[index], input: drive, canReverse: false, dt: dt)
    }

    private func clearPace(for index: Int) -> Double {
        let own = opponents[index]
        var pace = Double.infinity
        for place in 0...opponents.count where place != index + 1 {
            let other = car(place)
            let gap = (other.lastAlong - own.lastAlong + track.length).truncatingRemainder(dividingBy: track.length)
            let aside = abs(other.lateral - own.lateral)
            guard gap < 90, aside < 5 else { continue }
            let road = track.sample(at: other.lastAlong).forward
            let lean = abs(other.forward.x * road.y - other.forward.y * road.x)
            let stopping = (other.speed * other.speed + 28 * max(0, gap - 6.5)).squareRoot()
            pace = min(pace, max(stopping, (aside - 2.9 - 2.5 * lean) * 12))
        }
        return pace
    }

    private func crossing(_ line: Double, from before: Double, to after: Double, dt: Double) -> Double {
        let moved = after - before
        return clock - dt * (1 - (moved > 0 ? min(1, max(0, (line - before) / moved)) : 1))
    }

    private func pushCars() -> Double? {
        var hardest: Double?
        for _ in 0..<2 {
            for index in opponents.indices where shelter == 0 && player.finishTime == nil && opponents[index].finishTime == nil {
                if let impact = handling.collide(&player, &opponents[index]) {
                    skills.touched(index)
                    hardest = max(hardest ?? 0, impact)
                }
            }
            for first in opponents.indices {
                for second in opponents.indices where second > first {
                    guard (opponents[first].finishTime == nil) == (opponents[second].finishTime == nil) else { continue }
                    var one = opponents[first], other = opponents[second]
                    guard handling.collide(&one, &other) != nil else { continue }
                    opponents[first] = one
                    opponents[second] = other
                }
            }
        }
        return hardest
    }

    private func meetCars() -> Bool {
        guard let hardest = pushCars() else { return false }
        playerContactCount += 1
        if hardest > 5 {
            player.steeringHold = 0
            player.driftCharge = 0
            player.exitBoost = 0
        }
        if hardest > 5, contactSoundCooldown == 0 {
            player.impact = max(player.impact, min(1, hardest / 18))
            events.append(.crash)
            contactSoundCooldown = 0.6
        }
        return true
    }

    private func award(_ skill: RaceSkill) {
        skillCounts[skill, default: 0] += 1
        player.nitro = min(1, player.nitro + skill.nitro)
        events.append(.skill(skill))
    }

    private func watchForTrouble(dt: Double) {
        let along = simd_dot(player.velocity, track.sample(at: player.lastAlong).forward)
        slowTime = player.speed * 3.6 < 20 ? slowTime + dt : 0
        wrongWayTime = player.speed > 2 && along < -1.5 ? wrongWayTime + dt : 0
        needsRescue = mode == .free ? slowTime >= 2.5 && touchingWall : slowTime >= 2.5 || wrongWayTime >= 3
    }

    private func conclude(progressBefore: Double, positionBefore: SIMD2<Double>, hit: Bool, dt: Double) {
        if player.integrity <= 0 {
            if mode == .checkpoint { return finish(completed: false) }
            phase = .wrecked
            player.boosting = false
            return
        }
        switch mode {
        case .checkpoint:
            if hit {
                checkpointTimeRemaining = max(0, checkpointTimeRemaining - 2)
                showTimeFeedback(-2)
            }
            if checkpointTimeRemaining <= 0 { return finish(completed: false) }
            passGate(progressBefore: progressBefore, positionBefore: positionBefore)
            if checkpointsPassed == Self.checkpointCount { finish(completed: true) }
        case .circuit:
            if player.progress >= finishDistance {
                player.finishTime = crossing(finishDistance, from: progressBefore, to: player.progress, dt: dt) + penalty
                bringHomeRivals()
                return finish(completed: true)
            }
            guard opponents.allSatisfy({ $0.finishTime != nil }) else { return }
            let deadline = (finishDeadline ?? Self.finishAllowance) - dt
            finishDeadline = max(0, deadline)
            if deadline <= 0 { finish(completed: false) }
        case .drift:
            if remaining <= 0.000001 {
                clock = Self.driftDuration - penalty
                finish(completed: true)
            }
        case .free:
            break
        }
    }

    private func bringHomeRivals() {
        guard penalty > 0, let finish = player.finishTime else { return }
        let originalClock = clock
        let field = opponents
        let originalDrivers = drivers
        while clock < finish, opponents.contains(where: { $0.finishTime == nil }) {
            let dt = min(1.0 / 120, finish - clock)
            clock += dt
            _ = driveRivals(dt: dt)
        }
        clock = originalClock
        drivers = originalDrivers
        for index in opponents.indices {
            let time = opponents[index].finishTime
            opponents[index] = field[index]
            opponents[index].finishTime = time
        }
    }

    func pause() {
        guard phase == .racing || phase == .countdown else { return }
        previousPhase = phase
        phase = .paused
        player.steeringHold = 0
        player.boosting = false
    }

    func resume() { if phase == .paused { phase = previousPhase } }

    func resetCar() {
        guard phase != .finished else { return }
        if !hasRecovered, mode != .free, phase == .countdown || (phase == .paused && previousPhase == .countdown) { return }
        place(along: player.progress, lateral: freeLane(at: player.progress), speed: 0)
        clearDriftChain(banked: false)
        brakingTime = 0
        brakeCredit = 0
        shelter = 2.5
        timeFeedback = nil
        timeFeedbackRemaining = 0
        guard resetCost > 0 else { return }
        let cost = penalize()
        if finishDeadline == nil { showTimeFeedback(mode == .circuit ? cost : -cost) }
        if mode == .checkpoint {
            checkpointTimeRemaining = max(0, checkpointTimeRemaining - cost)
            if checkpointTimeRemaining == 0 { finish(completed: false) }
        }
    }

    var resetCost: Double {
        guard phase == .racing || phase == .paused && previousPhase == .racing else { return 0 }
        return penaltyCost
    }

    var penaltyCost: Double {
        switch mode {
        case .free: 0
        case .circuit: Self.resetPenalty
        case .checkpoint: min(Self.resetPenalty, checkpointTimeRemaining)
        case .drift: remaining > Self.resetPenalty + 0.000001 ? min(Self.resetPenalty, remaining - Self.resetPenalty) : 0
        }
    }

    @discardableResult private func penalize() -> Double {
        let cost = penaltyCost
        penalty += cost
        return cost
    }

    func place(along distance: Double, lateral: Double, speed: Double, angle: Double = 0) {
        let sample = track.sample(at: distance)
        player.position = sample.position + sample.right * lateral
        player.heading = raceAngle(atan2(sample.forward.x, sample.forward.y) + angle)
        player.velocity = player.forward * speed
        player.slip = 0
        player.clearRotation()
        player.steering = 0
        player.driftAmount = 0
        player.cornerLoad = 0
        player.boosting = false
        player.touchingWall = false
        player.railHold = 0
        player.railTime = RaceHandling.railContactWindow
        player.wallGuide = 0
        player.reverseHold = 0
        player.draft = 0
        player.impact = 0
        player.shaken = 0
        player.settle(at: track.nearest(to: player.position, nearAlong: sample.along), lapLength: track.length)
        driftActive = false
        wallHintRemaining = 0
        slowTime = 0
        wrongWayTime = 0
        needsRescue = false
    }

    private func freeLane(at distance: Double) -> Double {
        let sample = track.sample(at: distance)
        return [0, 3.6, -3.6].max { first, second in
            room(at: sample.position + sample.right * first) < room(at: sample.position + sample.right * second) - 0.01
        } ?? 0
    }

    private func room(at point: SIMD2<Double>) -> Double {
        opponents.reduce(6.0) { $1.finishTime == nil ? min($0, simd_distance($1.position, point)) : $0 }
    }

    func recover() -> Bool {
        guard mode != .checkpoint, phase == .wrecked, !hasRecovered else { return false }
        hasRecovered = true
        resetCar()
        player.integrity = 0.65
        penalize()
        phase = .countdown
        countdown = 3
        events.append(.revive)
        return true
    }

    func abandon() { if phase != .finished { finish(completed: false) } }

    func consumeEvents() -> [GameEvent] {
        defer { events.removeAll(keepingCapacity: true) }
        return events
    }

    private func passGate(progressBefore: Double, positionBefore: SIMD2<Double>) {
        guard checkpointsPassed < Self.checkpointCount else { return }
        let gate = checkpointGates[checkpointsPassed]
        guard progressBefore < gate.distance, player.progress >= gate.distance else { return }
        let moved = player.progress - progressBefore
        let portion = moved > 0 ? min(1, max(0, (gate.distance - progressBefore) / moved)) : 1
        let crossing = positionBefore + (player.position - positionBefore) * portion
        let sample = track.sample(at: gate.distance)
        let lateral = simd_dot(crossing - sample.position, sample.right)
        checkpointsPassed += 1
        let precision = abs(lateral - gate.bonusLateral) <= CheckpointGate.precisionHalfWidth
        if precision { precisionGates += 1 }
        let bonus = track.gateBonus + (precision ? Self.precisionBonus : 0)
        checkpointTimeRemaining += Double(bonus)
        showTimeFeedback(Double(bonus))
        events.append(.gate)
    }

    private func showTimeFeedback(_ value: Double) {
        timeFeedback = value
        timeFeedbackRemaining = 1.2
    }

    private func scoringCorner(slip: Double) -> (weight: Double, corner: Int)? {
        if mode == .free { return (1, 0) }
        var sharpest = 0.0
        var sharpestDistance = player.lastAlong
        for offset in stride(from: -6.0, through: 14.0, by: 4.0) {
            let curvature = track.curvature(at: player.lastAlong + offset)
            if abs(curvature) > abs(sharpest) { sharpest = curvature; sharpestDistance = player.lastAlong + offset }
        }
        guard sharpest * slip > 0, let corner = track.corner(at: sharpestDistance) else { return nil }
        let gentlest = 1 / RaceTrack.cornerRadius
        let weight = min(1, (abs(sharpest) - gentlest) / (1.0 / 50 - gentlest))
        guard weight > 0.35 else { return nil }
        return (weight, corner)
    }

    private func slidingOnAStraight() -> Bool {
        guard abs(track.curvature(at: player.lastAlong)) < 1 / Self.strayRadius else { return false }
        let side = player.slip > 0 ? 1.0 : -1.0
        for offset in stride(from: 4.0, through: player.speed * 0.45, by: 4.0)
        where track.curvature(at: player.lastAlong + offset) * side > 1 / Self.strayRadius { return false }
        return true
    }

    private func trialQuality(sliding: Bool, input: RaceInput, dt: Double) -> Double {
        let steering = input.steering
        guard mode == .drift else { return 1 }
        brakingTime = impactLockout == 0 && input.brake > 0.5 && input.throttle == 0 && player.speed > 12 ? brakingTime + dt : 0
        if impactLockout > 0 {
            brakeCredit = 0
        } else if brakingTime >= 0.1 {
            brakeCredit = min(2.25, brakeCredit + dt * 12)
        } else {
            brakeCredit = max(0, brakeCredit - dt * 0.2)
        }
        if player.driftCharge == 0 || brakeCredit > 0.5 {
            uncorrectedSlide = 0
            heldSteering = steering
        } else if abs(steering) < 0.2 || steering * player.slip < 0 {
            uncorrectedSlide = max(0, uncorrectedSlide - dt * 3)
        } else if abs(steering - heldSteering) > 0.07 {
            uncorrectedSlide = 0
            heldSteering = steering
        } else {
            uncorrectedSlide = min(0.95, uncorrectedSlide + dt)
        }
        if sliding, slidingOnAStraight() {
            straySlide = min(Self.strayAllowance + Self.strayFade, straySlide + dt * 1.75)
        } else if !input.drift && abs(player.slip) < 0.2 && impactLockout == 0 && !player.touchingWall {
            let recovery = abs(steering) > 0.2 ? 2.0 : 0.05
            straySlide = max(0, straySlide - dt * recovery)
        }
        let side = abs(steering) < 0.05 ? steeringSide : steering > 0 ? 1.0 : -1.0
        if side != steeringSide, steeringSide != 0 { steeringReversals = min(8, steeringReversals + 1) }
        steeringSide = side
        steeringReversals = max(0, steeringReversals - dt * (input.drift ? 0.8 : 5))
        return (1 - min(1, max(0, straySlide - Self.strayAllowance) / Self.strayFade))
            * (1 - min(1, max(0, steeringReversals - 4) / 4))
            * (1 - min(1, max(0, uncorrectedSlide - 0.32) * 2.5))
    }

    private func updateDrift(dt: Double, collision: Bool, input: RaceInput) {
        let steering = input.steering
        let handsOff = abs(steering) < 0.05
        let rebounding = player.wallGuide > 0
        impactLockout = collision ? Self.impactLockout : max(0, impactLockout - dt)
        let sliding = !handsOff && !rebounding && impactLockout == 0 && abs(player.slip) > 0.2 && player.speed > 10
        driftActive = sliding
        if !player.boosting {
            let gain = sliding ? Self.nitroDrift * min(1, abs(player.slip) / 0.35) : Self.nitroIdle
            player.nitro = min(1, player.nitro + dt * gain)
        }
        let quality = trialQuality(sliding: sliding, input: input, dt: dt)
        farthest = max(farthest, player.progress)
        let advancing = mode == .free || player.progress > farthest - Self.retraceAllowance
        guard sliding, advancing, quality > 0, let scoring = scoringCorner(slip: player.slip), scoring.weight > 0 else {
            driftGrace = max(0, driftGrace - dt)
            chainRemaining = driftGrace / Self.chainWindow
            let sawing = mode != .free && sliding && scoringCorner(slip: -player.slip) != nil
            if collision || sawing {
                clearDriftChain(banked: false)
            } else if driftGrace <= 0 {
                clearDriftChain(banked: true)
            }
            return
        }
        if chainCorners.insert(scoring.corner).inserted, chainCorners.count > 1 { cornersLinked = min(3, cornersLinked + 1) }
        chainCut = false
        driftChain += dt * scoring.weight * quality
        driftGrace = Self.chainWindow
        chainRemaining = 1
        let raised = min(5, 1 + Int(driftChain / 1.5) + cornersLinked)
        if raised > combo { events.append(.perfect(combo: raised)) }
        combo = raised
        let angle = min(abs(player.slip), 0.35)
        let baseBonus = mode == .drift ? 6.5 * max(0, 1 - driftScore / (2 * Double(track.driftStars[1]))) : 0
        let multiplier = Double(combo) * (1 + brakeCredit) + baseBonus
        let points = dt * player.speed * angle * 100 * (1 + Double(cornersLinked) * 0.15) * scoring.weight * quality
        chainSkillScore += points * Double(combo)
        let earned = points * multiplier
        chainScore += earned
        driftScore += earned
    }

    private func clearDriftChain(banked: Bool) {
        if chainScore > 0 {
            lastChainScore = chainScore
            if banked, chainSkillScore >= RaceSkillTracker.bankScore { award(.driftBanked) }
        }
        driftChain = 0
        driftGrace = 0
        chainScore = 0
        chainSkillScore = 0
        chainRemaining = 0
        chainCorners.removeAll(keepingCapacity: true)
        cornersLinked = 0
        combo = 1
    }

    private func finish(completed: Bool) {
        rank()
        result = RaceResult(id: id, trackID: track.id, mode: mode, completed: completed, time: player.finishTime ?? elapsed,
                            position: ranking, driftScore: Int(driftScore),
                            cleanLaps: collisionCount == 0 ? lap : 0,
                            checkpoint: mode == .checkpoint ? CheckpointSummary(passed: checkpointsPassed, precision: precisionGates) : nil,
                            skills: skillCounts, elite: elite, missionStep: missionStep)
        phase = .finished
        player.boosting = false
        driftActive = false
        if completed { events.append(.record) }
    }
}
