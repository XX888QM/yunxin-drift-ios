import UIKit
import simd

struct RaceTemper: Equatable {
    let attack: Double
    let defend: Double
    let flair: Double
    let nerve: Double
    let reaction: Double

    static let machine = RaceTemper(attack: 0.5, defend: 0, flair: 0.5, nerve: 1, reaction: 0)
    static let cool = RaceTemper(attack: 0.4, defend: 0.5, flair: 0.3, nerve: 0.85, reaction: 0.12)
    static let hunter = RaceTemper(attack: 1, defend: 0.2, flair: 0.5, nerve: 0.5, reaction: 0.05)
    static let guardian = RaceTemper(attack: 0.3, defend: 1, flair: 0.2, nerve: 0.7, reaction: 0.2)
    static let showman = RaceTemper(attack: 0.7, defend: 0.3, flair: 1, nerve: 0.35, reaction: 0.16)
    static let ace = RaceTemper(attack: 0.85, defend: 0.7, flair: 0.7, nerve: 0.95, reaction: 0.03)
}

struct RaceRival {
    static let paintbox = [9, 10, 2, 0, 1, 4, 12]

    let name: String
    let temper: RaceTemper
    let vehicleID: Int
    let paint: Int
    let topSpeed: Double
    let acceleration: Double
    let grip: Double
    let pace: Double
    let elite: Bool

    init(name: String = "", temper: RaceTemper = .machine, vehicleID: Int, paint: Int = 2, topSpeed: Double, acceleration: Double, grip: Double, pace: Double, elite: Bool = false) {
        self.name = name
        self.temper = temper
        self.vehicleID = vehicleID
        self.paint = paint
        self.topSpeed = topSpeed
        self.acceleration = acceleration
        self.grip = grip
        self.pace = pace
        self.elite = elite
    }

    var tuning: RaceCarTuning {
        let skin = VehicleSkin.catalog[vehicleID]
        return RaceCarTuning(response: 1.08, grip: grip / skin.raceGrip,
                             power: acceleration / skin.raceAccelerationMultiplier,
                             topSpeed: topSpeed / skin.raceTopSpeed, damage: 1)
    }
}

extension RacePaint {
    static func alike(_ first: Int, _ second: Int) -> Bool {
        func tone(_ index: Int) -> (hue: CGFloat, depth: CGFloat, light: CGFloat) {
            var tone = (hue: CGFloat(0), depth: CGFloat(0), light: CGFloat(0))
            catalog[index].color.getHue(&tone.hue, saturation: &tone.depth, brightness: &tone.light, alpha: nil)
            return tone
        }
        let one = tone(first), other = tone(second)
        guard one.depth > 0.35, other.depth > 0.35 else { return max(one.depth, other.depth) < 0.35 && abs(one.light - other.light) < 0.35 }
        let turn = abs(one.hue - other.hue)
        return min(turn, 1 - turn) < 0.055
    }
}

extension RaceRival {
    static func forRace(on track: RaceTrack, elite: Bool, seed: UInt64) -> [RaceRival] {
        guard elite, !track.rivals.isEmpty else { return track.rivals }
        let favorite = Int(seed % UInt64(track.rivals.count))
        let pace: Double
        switch track.theme {
        case .alpine, .desert: pace = 0.86
        case .harbor: pace = 0.825
        default: pace = 0.85
        }
        return track.rivals.enumerated().map { index, rival in
            let defending = rival.temper == .guardian
            if index == favorite, !defending || track.theme == .harbor {
                return RaceRival(name: rival.name, temper: rival.temper, vehicleID: rival.vehicleID, paint: rival.paint,
                                 topSpeed: 54.3, acceleration: 1.36, grip: 22.15,
                                 pace: defending || track.theme == .desert ? 0.96 : 1.09, elite: true)
            }
            let form = Double(index) + (index == favorite ? 1 : 0)
            return RaceRival(name: rival.name, temper: rival.temper, vehicleID: rival.vehicleID, paint: rival.paint,
                             topSpeed: 51 + form, acceleration: 1.25 + form * 0.03,
                             grip: 20.4 + form * 0.45, pace: pace + form * 0.015, elite: true)
        }
    }

    static func paints(for rivals: [RaceRival], avoiding player: Int) -> [Int] {
        var taken = [player] + rivals.map(\.paint)
        return rivals.map { rival in
            guard RacePaint.alike(rival.paint, player) else { return rival.paint }
            let pick = paintbox.first { option in !taken.contains { RacePaint.alike($0, option) } } ?? rival.paint
            taken.append(pick)
            return pick
        }
    }
}

struct RaceDriver {
    static let catchUpRange = 110.0
    static let catchUpShare = 0.06
    static let strainLimit = 1.4

    static func catchUpMultiplier(lead: Double) -> Double {
        let lead = lead.isFinite ? lead : 0
        return 1 - catchUpShare * max(-1, min(1, lead / catchUpRange))
    }

    private enum Slip { case late, wide, lift }

    private let line: RaceLine
    private let speedLimits: [Double]
    private let trackLength: Double
    private let nitroDelay: Double
    private let sprintDistance: Double
    private let temper: RaceTemper
    private var shift: Double
    private var usingNitro = false
    private var nitroRest = 0.0
    private var lane: Double?
    private var slideSide = 0.0
    private var slideRest = 0.0
    private var guardTime = 0.0
    private var guardRest = 0.0
    private var slip: Slip?
    private var slipTime = 0.0
    private var untilSlip: Double
    private var stuckTime = 0.0
    private var backOff = 0.0
    private var tempo = 0.0
    private var phase = 0.0
    private var dice: UInt64

    init(rival: RaceRival, gridIndex: Int, track: RaceTrack, startLateral: Double, seed: UInt64 = 0) {
        line = RaceLine.through(track)
        let braking = rival.elite && rival.pace > 1 ? 14.0 : 12.0
        speedLimits = line.speeds(lateralGrip: rival.grip * rival.pace * rival.pace,
                                  topSpeed: rival.topSpeed, braking: braking * rival.pace)
        trackLength = track.length
        temper = rival.temper
        nitroDelay = (rival.elite ? 1 : 4) + Double(gridIndex) * 2 + (1 - rival.temper.attack) * 3
        sprintDistance = rival.elite || track.id >= 2 ? 200 : 0
        shift = startLateral - line.offset(at: 0)
        dice = seed &* 0x9E37_79B9_7F4A_7C15 &+ UInt64(truncatingIfNeeded: gridIndex &* 7_919 &+ track.id &* 104_729) &+ 0x2545_F491_4F6C_DD1D
        untilSlip = 0
        untilSlip = nextSlip()
        tempo = 2 * .pi / (21 + 18 * roll())
        phase = 2 * .pi * roll()
    }

    init(guiding car: RaceCar, track: RaceTrack) {
        self.init(rival: RaceRival(vehicleID: car.vehicleID, topSpeed: car.maximumSpeed, acceleration: 1, grip: car.lateralGrip, pace: 0.8),
                  gridIndex: 0, track: track, startLateral: car.lateral)
        shift = car.lateral - line.offset(at: car.lastAlong)
        lane = (car.lateral < 0 ? -1 : 1) * min(4.4, max(3.2, abs(car.lateral)))
    }

    mutating func rollOut(_ car: RaceCar, others: [RaceCar], track: RaceTrack, elapsed: Double, dt: Double) -> RaceInput {
        slideSide = 0
        slideRest = 1
        stuckTime = 0
        let drive = input(for: car, player: nil, others: others, selfIndex: nil, track: track, elapsed: elapsed, dt: dt)
        return RaceInput(steering: drive.steering * min(1, car.speed / 5), brake: drive.brake)
    }

    private mutating func roll() -> Double {
        dice ^= dice << 13
        dice ^= dice >> 7
        dice ^= dice << 17
        return Double(dice >> 11) / 9_007_199_254_740_992
    }

    private mutating func nextSlip() -> Double {
        temper.nerve >= 1 ? .infinity : (9 + 20 * roll()) * (0.7 + temper.nerve)
    }

    mutating func input(for car: RaceCar, player: RaceCar?, others: [RaceCar], selfIndex: Int?,
                        track: RaceTrack, elapsed: Double, dt: Double) -> RaceInput {
        let along = car.lastAlong
        let lap = trackLength
        let lead = player.map { car.progress - $0.progress } ?? 0
        let catchUp = Self.catchUpMultiplier(lead: lead)
        stumble(dt: dt)
        let bend = abs(track.curvature(at: along + 16))
        let tight = bend > 1.0 / (34 + 14 * temper.flair)
        let mood = 1 + (temper.nerve < 1 ? 0.028 * (1.4 - temper.nerve) * sin(elapsed * tempo + phase) : 0)
        let cornerSpeed = limit(at: along + 5 + car.speed * 0.22) * catchUp * mood * (slip == .late ? 1.05 : 1) * (1 - 0.022 * min(6, abs(shift)))
        var trafficSpeed = Double.infinity

        let edge = track.halfWidth - 2.4
        let ideal = line.offset(at: along + car.speed * 0.3)
        var wanted = lane ?? ideal
        if slip == .wide { wanted -= line.bend(at: along + car.speed * 0.4) > 0 ? 1.8 : -1.8 }
        let calm = bend < 1.0 / 120 && abs(track.curvature(at: along + 12 + car.speed * 0.5)) < 1.0 / 120

        func gap(to other: RaceCar) -> Double {
            var gap = other.lastAlong - along
            if gap > lap / 2 { gap -= lap }
            if gap < -lap / 2 { gap += lap }
            return gap
        }
        var beside = false
        func consider(_ other: RaceCar) {
            guard other.finishTime == nil else { return }
            let gap = gap(to: other)
            let closing = max(0, car.speed - other.speed)
            let across = abs(car.lateral - other.lateral)
            let road = track.sample(at: other.lastAlong).forward
            let spread = 1.7 * max(0, abs(other.forward.x * road.y - other.forward.y * road.x) - 0.5)
            if gap > 1.5, gap < 8 + closing * 0.8, across < 2.9 + spread {
                trafficSpeed = min(trafficSpeed, max(3, other.speed + (gap - 7) * 1.1))
            }
            if gap > 1.5, gap < 12 + closing * 1.8 {
                guard abs(other.lateral - wanted) < 3.9 + spread else { return }
                let left = other.lateral - 3.9 - spread
                let right = other.lateral + 3.9 + spread
                let tight = 0.8
                if left >= -edge - tight, right <= edge + tight {
                    wanted = abs(left - car.lateral) <= abs(right - car.lateral) ? left : right
                } else {
                    wanted = left >= -edge - tight ? left : right <= edge + tight ? right : other.lateral > 0 ? -edge : edge
                }
            } else if abs(gap) <= 6 {
                beside = beside || across < 4.4
                if abs(wanted - other.lateral) < 3.5 + spread {
                    wanted = other.lateral + (car.lateral >= other.lateral ? 3.5 + spread : -3.5 - spread)
                    if gap > -2, abs(max(-edge, min(edge, wanted)) - other.lateral) < 2.9 {
                        trafficSpeed = min(trafficSpeed, max(3, other.speed - 2.5))
                    }
                }
            }
        }
        protect(car: car, player: player, others: others, selfIndex: selfIndex, calm: calm, dt: dt, gap: gap, wanted: &wanted)
        let parked = elapsed > 3 && (player?.speed ?? .infinity) < 1
        if let player, !parked { consider(player) }
        for index in others.indices where index != selfIndex { consider(others[index]) }
        if let player, parked { consider(player) }
        shift += (max(-edge, min(edge, wanted)) - ideal - shift) * min(1, dt * (beside ? 6 : 2.4))

        let reach = 5.5 + car.speed * 0.3
        let aim = track.sample(at: along + reach)
        let delta = aim.position + aim.right * max(-edge, min(edge, line.offset(at: along + reach) + shift)) - car.position
        let toward = atan2(delta.x, delta.y)
        let strain = Self.strain(for: raceAngle(toward - car.heading), distance: simd_length(delta), car: car)
        let demand = 1 - pow(1 - min(1, abs(strain)), 0.4545)
        var steering = strain < 0 ? -demand : demand

        let far = 66 - 26 * temper.attack
        let open = car.maximumSpeed * 0.95
        let straightAhead = limit(at: along + 12) >= open && limit(at: along + far * 0.5) >= open && limit(at: along + far) >= open
        nitroRest = max(0, nitroRest - dt)
        if usingNitro {
            usingNitro = straightAhead && car.nitro > 0.05
            if !usingNitro { nitroRest = 1.5 }
        } else {
            let remaining = track.line(afterLaps: RaceSimulation.lapCount) - car.progress
            let sprint = selfIndex != nil && remaining > 0 && remaining < sprintDistance
            let reserve = sprint ? RaceHandling.nitroRefill : 0.62 - 0.25 * temper.attack
            usingNitro = straightAhead && nitroRest == 0 && elapsed > nitroDelay && (sprint || lead < 30) && car.nitro > reserve && car.speed > 20
        }

        let blocked = car.speed > trafficSpeed + 1.5
        let hot = tight ? 1.08 : 1.45
        let drift = slide(car: car, track: track, toward: toward, tight: tight, blocked: blocked, cornerSpeed: cornerSpeed, hot: hot, dt: dt, steering: &steering)
        var brake = blocked ? min(1, (car.speed - trafficSpeed) / 4) : car.speed > cornerSpeed * hot ? 1 : 0
        let free = catchUp >= 1 && limit(at: along + 5 + car.speed * 0.22) >= open
        let targetSpeed = min(free ? .infinity : cornerSpeed + (usingNitro ? 7 : 0), trafficSpeed)
        var throttle = brake > 0 ? 0 : slideSide != 0 || car.speed < targetSpeed - 0.5 ? 1 : car.speed < targetSpeed + 0.5 ? 0.45 : 0
        if slip == .lift { throttle = min(throttle, 0.2) }
        if slideSide == 0, !car.tailLoose, abs(strain) > Self.strainLimit, car.speed > 15 {
            throttle = 0
            brake = max(brake, min(0.6, abs(strain) - Self.strainLimit))
        }
        if elapsed < temper.reaction { throttle = 0 }
        if usingNitro, throttle == 0 {
            usingNitro = false
            nitroRest = 1.5
        }
        unstick(car: car, elapsed: elapsed, dt: dt, steering: &steering, throttle: &throttle, brake: &brake)
        return RaceInput(steering: steering, throttle: throttle, brake: brake, drift: drift, nitro: usingNitro && slideSide == 0)
    }

    private static func strain(for error: Double, distance: Double, car: RaceCar) -> Double {
        let speed = max(3, car.speed)
        let available = min(car.lateralGrip / speed, speed * 0.24)
        return 2 * sin(max(-1.5, min(1.5, error))) / max(4, distance) * speed / available
    }

    private mutating func stumble(dt: Double) {
        guard temper.nerve < 1 else { return }
        if slip != nil {
            slipTime -= dt
            if slipTime <= 0 { slip = nil; untilSlip = nextSlip() }
            return
        }
        untilSlip -= dt
        guard untilSlip <= 0 else { return }
        let pick = roll()
        slip = pick < 0.4 ? .late : pick < 0.75 ? .wide : .lift
        slipTime = slip == .lift ? 0.6 : 1.8
    }

    private mutating func protect(car: RaceCar, player: RaceCar?, others: [RaceCar], selfIndex: Int?, calm: Bool, dt: Double,
                                  gap: (RaceCar) -> Double, wanted: inout Double) {
        guardRest = max(0, guardRest - dt)
        guard temper.defend > 0, calm else { guardTime = 0; return }
        var chaser: RaceCar?
        var nearest = -16.0
        func weigh(_ other: RaceCar) {
            guard other.finishTime == nil else { return }
            let behind = gap(other)
            if behind < -6.5, behind > nearest, other.speed > car.speed + 0.3 { nearest = behind; chaser = other }
        }
        if let player { weigh(player) }
        for index in others.indices where index != selfIndex { weigh(others[index]) }
        guard let chaser else { guardTime = 0; return }
        if guardTime <= 0 {
            guard guardRest == 0 else { return }
            guardTime = 2.2
            guardRest = 7
        }
        guardTime -= dt
        wanted += (max(-3, min(3, chaser.lateral)) - wanted) * temper.defend * 0.7
    }

    private mutating func slide(car: RaceCar, track: RaceTrack, toward: Double, tight: Bool, blocked: Bool, cornerSpeed: Double,
                                hot: Double, dt: Double, steering: inout Double) -> Bool {
        slideRest = max(0, slideRest - dt)
        let travel = car.speed > 5 ? atan2(car.velocity.x, car.velocity.y) : car.heading
        if slideSide != 0 {
            let error = raceAngle(toward - travel) * slideSide
            let ahead = track.curvature(at: car.lastAlong + 4 + car.speed * 0.3) * slideSide
            if ahead < 1.0 / 80 || error < -0.2 || blocked || car.speed < 13 || car.wallGuide > 0
                || car.lateral * slideSide > track.halfWidth - 1.9 {
                slideSide = 0
                slideRest = 0.8
            } else {
                steering = slideSide * max(-0.5, min(0.72, 0.5 + error * 3))
                return error > -0.08
            }
        }
        let room = abs(car.lateral) < track.halfWidth - 2.6
        guard slideRest == 0, !blocked, !usingNitro, tight, room, abs(steering) > 0.42, car.speed > 17,
              car.speed > cornerSpeed * (1 - 0.14 * temper.flair), car.speed <= cornerSpeed * hot,
              track.curvature(at: car.lastAlong + 4 + car.speed * 0.3) * steering > 0 else { return false }
        slideSide = steering > 0 ? 1 : -1
        return true
    }

    private mutating func unstick(car: RaceCar, elapsed: Double, dt: Double, steering: inout Double, throttle: inout Double, brake: inout Double) {
        if backOff > 0 {
            backOff -= dt
            steering = shift > 0 ? -0.8 : 0.8
            throttle = 0
            brake = 1
            return
        }
        stuckTime = elapsed > 3 && car.speed < 2 && throttle > 0 ? stuckTime + dt : max(0, stuckTime - dt * 2)
        if stuckTime > 1.1 {
            stuckTime = 0
            backOff = 1.7
            shift = car.lateral > 0 ? -3.6 : 3.6
        }
    }

    private func limit(at distance: Double) -> Double { line.value(speedLimits, at: distance) }
}

extension RaceInput {
    static func touchSteeringScale(for speed: Double) -> Double {
        let speed = speed.isFinite ? min(60, max(0, speed)) : 0
        return 0.64 + 0.36 / (1 + speed * 0.125)
    }
}

struct DriftLessonDriver {
    private var pilot: RaceDriver
    private var time = 0.0
    private var direction = 0.0
    private var holdUntil = 0.0
    private var brakeUntil = 0.0

    init(race: RaceSimulation) {
        let car = race.player
        let rival = RaceRival(vehicleID: car.vehicleID, topSpeed: car.maximumSpeed,
                              acceleration: car.skin.raceAccelerationMultiplier * car.tuning.power,
                              grip: car.lateralGrip, pace: 0.82)
        pilot = RaceDriver(rival: rival, gridIndex: 0, track: race.track, startLateral: car.lateral)
    }

    mutating func input(_ race: RaceSimulation, dt: Double = 1.0 / 60) -> RaceInput {
        guard race.phase == .countdown || race.phase == .racing else { return RaceInput() }
        defer { time += dt }
        let car = race.player
        let grip = pilot.input(for: car, player: nil, others: race.opponents, selfIndex: nil,
                               track: race.track, elapsed: race.elapsed, dt: dt)
        if time >= holdUntil && time >= brakeUntil {
            let bend = race.track.curvature(at: car.lastAlong + 3)
            let sign = bend > 0 ? 1.0 : -1.0
            let target = race.track.sample(at: car.lastAlong + 10 + car.speed * 0.45).position - car.position
            let error = raceAngle(atan2(target.x, target.y) - atan2(car.velocity.x, car.velocity.y))
            if abs(bend) > 0.009, car.speed > 12, car.lateral * sign < 4, abs(error) < 0.78, error * sign > -0.1 {
                holdUntil = time + 0.1
                direction = sign
            } else if grip.drift || grip.brake > 0.15 || grip.throttle <= 0.2 {
                brakeUntil = time + 0.18
            }
        }
        let drifting = time < holdUntil
        let brake = time < brakeUntil
        let turn = drifting ? direction : grip.steering
        let steer = abs(turn) > 0.22 ? (turn > 0 ? 1 : -1) * RaceInput.touchSteeringScale(for: car.speed) : 0
        return RaceInput(steering: steer, throttle: brake ? 0 : 1, brake: brake ? 1 : 0, drift: drifting,
                         automaticThrottle: !brake, steeringButton: steer != 0)
    }
}
