import Foundation
import simd

enum RaceEngineVoice: String, CaseIterable {
    case four = "engine-four", six = "engine-six", eight = "engine-eight", ten = "engine-ten"

    static func forVehicle(_ id: Int) -> Self {
        switch id {
        case 1, 2, 4, 9, 12: .six
        case 5, 6, 8, 14: .eight
        case 3, 10, 11: .ten
        default: .four
        }
    }

    var idle: Double {
        switch self {
        case .four: 1_050
        case .six: 1_000
        case .eight: 950
        case .ten: 1_250
        }
    }

    var redline: Double {
        switch self {
        case .four: 7_300
        case .six: 7_500
        case .eight: 6_500
        case .ten: 8_700
        }
    }
}

struct RaceEngineModel {
    static let gearReach = [0.23, 0.39, 0.56, 0.76, 1.0, 1.27]
    static let upshift = 0.965
    static let downshift = 0.80

    private(set) var gear = 0
    private(set) var rpm = 0.0
    private(set) var load = 0.0
    private(set) var limiter = 0.0
    private(set) var shifted = 0
    private var shiftRemaining = 0.0
    private var blip = 0.0

    static func roadRPM(speed: Double, topSpeed: Double, gear: Int, redline: Double) -> Double {
        redline * speed / (max(1, topSpeed) * gearReach[min(gearReach.count - 1, max(0, gear))])
    }

    static func gear(speed: Double, topSpeed: Double, from current: Int, braking: Bool = false) -> Int {
        let pace = max(0, speed.isFinite ? speed : 0) / max(1, topSpeed)
        var gear = min(gearReach.count - 1, max(0, current))
        while gear < gearReach.count - 1, pace >= gearReach[gear] * upshift { gear += 1 }
        while gear > 0, pace < gearReach[gear - 1] * (braking ? downshift + 0.06 : downshift) { gear -= 1 }
        return gear
    }

    mutating func step(voice: RaceEngineVoice, speed: Double, topSpeed: Double, throttle: Double, braking: Bool,
                       boosting: Bool, slide: Double, launch: Double?, dt: Double) {
        let frame = min(0.1, max(0, dt.isFinite ? dt : 0))
        let throttle = min(1, max(0, throttle.isFinite ? throttle : 0))
        let speed = max(0, speed.isFinite ? speed : 0)
        let slide = min(1, max(0, slide.isFinite ? slide : 0))
        let redline = voice.redline
        shifted = 0
        shiftRemaining = max(0, shiftRemaining - frame)
        blip = max(0, blip - frame)

        if rpm == 0 {
            gear = Self.gear(speed: speed, topSpeed: topSpeed, from: 0)
            rpm = max(voice.idle, min(redline, Self.roadRPM(speed: speed, topSpeed: topSpeed, gear: gear, redline: redline)))
        }
        let next = Self.gear(speed: speed, topSpeed: topSpeed, from: gear, braking: braking)
        let holdsGear = slide > 0.35 && next > gear && Self.roadRPM(speed: speed, topSpeed: topSpeed, gear: gear, redline: redline) < redline * 1.02
        if launch == nil, next != gear, shiftRemaining == 0, !holdsGear {
            shifted = next > gear ? 1 : -1
            gear += shifted
            shiftRemaining = shifted > 0 ? 0.17 : 0.13
            blip = shifted < 0 ? 0.13 : 0
        }

        var target: Double
        if let launch {
            target = voice.idle + throttle * (redline * 0.60 - voice.idle) * min(1, max(0, launch) * 1.15)
        } else {
            let road = Self.roadRPM(speed: speed, topSpeed: topSpeed, gear: gear, redline: redline)
            let clutch = gear == 0 ? voice.idle + throttle * (redline * 0.56 - voice.idle) : voice.idle
            target = max(clutch, road)
            target += (redline * 1.01 - target) * slide * throttle * 0.62
            if boosting { target += redline * 0.035 }
            if blip > 0 { target += redline * 0.07 }
        }
        target = min(redline * 1.01, max(voice.idle, target))
        let reach = target > rpm ? (launch == nil ? 16.0 : 5.0) : (launch == nil ? 15.0 : 4.0)
        rpm += (target - rpm) * min(1, frame * reach)

        let wantedLoad = shiftRemaining > 0.05 ? (blip > 0 ? 0.6 : 0.04) : braking ? throttle * 0.15 : boosting ? 1 : throttle * 0.94
        load += (wantedLoad - load) * min(1, frame * (wantedLoad > load ? 22 : 16))
        let onLimit = throttle > 0.4 && rpm > redline * 0.985 && shiftRemaining == 0
        limiter += ((onLimit ? 1 : 0) - limiter) * min(1, frame * 14)
    }
}

struct RaceSoundScene {
    var car: RaceCar
    var input: RaceInput
    var halfWidth: Double?
    var touchingWall = false
    var rivals = [RaceCar]()
    var launch: Double?
}

struct RaceSoundModel {
    enum Moment: Equatable {
        case shift(up: Bool), pop, nitroStart, nitroEnd, pass(pan: Float, speed: Double), driftStart, driftEnd
    }

    private(set) var engine = RaceEngineModel()
    private(set) var targets = RaceSoundTargets()
    private(set) var voice = RaceEngineVoice.four
    private var wasBoosting = false
    private var wasSliding = false
    private var kick = 0.0
    private var boostTime = 0.0
    private var boostRest = 0.0
    private var overrun = 0.0
    private var contact = 0.0
    private var clock = 0.0
    private var seed: UInt64 = 0x9E37_79B9
    private var rivalGaps = SIMD4<Double>(repeating: .nan)
    private var rivalGears = SIMD4<Int>()
    private var passQuiet = 0.0

    mutating func reset() { self = RaceSoundModel() }

    mutating func step(_ scene: RaceSoundScene, dt: Double) -> [Moment] {
        let frame = min(0.1, max(0, dt.isFinite ? dt : 0))
        let car = scene.car
        let input = scene.input.sanitized
        let speed = car.speed.isFinite ? car.speed : 0
        let pace = min(1.3, speed / 48)
        let slide = Self.slide(for: car)
        let squeal = Self.tireSqueal(for: car)
        let boosting = car.boosting && scene.launch == nil && car.nitro > (wasBoosting ? 0.012 : 0.04)
        let loadBefore = engine.load
        var moments = [Moment]()
        clock += frame
        voice = .forVehicle(car.vehicleID)
        engine.step(voice: voice, speed: speed, topSpeed: car.maximumSpeed, throttle: input.throttle, braking: input.brake > 0.1,
                    boosting: boosting, slide: slide, launch: scene.launch, dt: frame)
        if engine.shifted != 0 { moments.append(.shift(up: engine.shifted > 0)) }

        if input.throttle < 0.2, loadBefore > 0.55, engine.rpm > voice.redline * 0.55 { overrun = 0.75 }
        if input.throttle > 0.3 { overrun = 0 }
        if overrun > 0 {
            overrun -= frame
            if random() < frame * 9 { moments.append(.pop) }
        }

        boostRest = boosting ? 0 : boostRest + frame
        if boosting {
            if boostTime == 0 { moments.append(.nitroStart) }
            boostTime += frame
        } else if boostTime > 0, boostRest > 0.3 {
            if boostTime > 0.25 { moments.append(.nitroEnd) }
            boostTime = 0
        }
        wasBoosting = boosting
        let sliding = slide > (wasSliding ? 0.18 : 0.42)
        if sliding && !wasSliding { moments.append(.driftStart) }
        wasSliding = sliding
        if car.exitBoost > kick { moments.append(.driftEnd) }
        kick = car.exitBoost

        contact = scene.touchingWall && speed > 2 ? 0.10 : max(0, contact - frame)
        let scrape = contact > 0 ? min(1, 0.45 + speed / 34) : 0
        let braking = input.brake > 0.5 ? min(1, speed / 26) * input.brake : 0
        let overKerb: Double = abs(car.lateral) + 1.0 - (scene.halfWidth ?? .infinity)
        let kerb: Double = min(1, max(0, overKerb / 0.35)) * min(1, speed / 14)
        let rolling: Double = min(1, speed / 9)
        let wobble: Double = 1 + 0.018 * sin(clock * 7.3) + 0.012 * sin(clock * 11.9)

        let share: Double = engine.rpm / voice.redline
        let power: Double = 0.25 + 0.15 * engine.load + 0.13 * share
        targets.rpm = Float(engine.rpm)
        targets.load = Float(engine.load)
        targets.limiter = Float(engine.limiter)
        targets.engine = Float(power * (1 - 0.28 * squeal))
        set(.road, rolling * (0.05 + 0.24 * pace), 0.62 + 0.55 * pace)
        set(.kerb, kerb * 0.62, min(1.8, max(0.35, speed / 26)))
        set(.scrub, max(squeal * 0.44, braking * 0.36, slide * 0.52) * rolling, 0.74 + 0.30 * pace + 0.12 * slide)
        set(.squeal, pow(squeal, 0.85) * 0.56, (0.80 + 0.17 * pace + 0.13 * slide) * wobble)
        set(.wind, min(1.25, pow(pace, 2.1)) * 0.44 * (boosting ? 1.25 : 1), 0.66 + 0.62 * pace)
        set(.nitro, boostTime > 0 && boostRest < 0.12 ? 0.60 : 0, 0.92 + 0.16 * pace + 0.05 * min(1, boostTime))
        set(.scrape, scrape * 0.60, 0.72 + 0.50 * min(1, pace))
        hear(scene.rivals, from: car, dt: frame, moments: &moments)
        return moments
    }

    private mutating func set(_ loop: RaceLoop, _ gain: Double, _ rate: Double) { targets[loop] = (Float(gain), Float(rate)) }

    private mutating func hear(_ rivals: [RaceCar], from car: RaceCar, dt: Double, moments: inout [Moment]) {
        passQuiet = max(0, passQuiet - dt)
        let forward = car.forward
        let side = SIMD2(forward.y, -forward.x)
        var nearest = (gain: 0.0, pan: 0.0, rate: 1.0)
        for index in rivals.indices.prefix(4) {
            let rival = rivals[index]
            let offset = rival.position - car.position
            let distance = max(1, simd_length(offset))
            let ahead = simd_dot(offset, forward), across = simd_dot(offset, side)
            let relative = rival.velocity - car.velocity
            let before = rivalGaps[index]
            rivalGaps[index] = ahead
            let closing = abs(simd_dot(relative, forward))
            if before.isFinite, (before > 0) != (ahead > 0), abs(before - ahead) < 6, abs(across) < 7, closing > 2.5, car.speed > 10, passQuiet == 0 {
                moments.append(.pass(pan: Float(max(-0.85, min(0.85, across / 3))), speed: closing))
                passQuiet = 0.45
            }
            guard distance < 34 else { continue }
            let gain = pow(1 - distance / 34, 1.6)
            guard gain > nearest.gain else { continue }
            let voice = RaceEngineVoice.forVehicle(rival.vehicleID)
            let gear = RaceEngineModel.gear(speed: rival.speed, topSpeed: rival.maximumSpeed, from: rivalGears[index])
            rivalGears[index] = gear
            let rpm = max(2_400, RaceEngineModel.roadRPM(speed: rival.speed, topSpeed: rival.maximumSpeed, gear: gear, redline: voice.redline))
            let doppler = 1 - simd_dot(relative, offset / distance) / 340 * 2.4
            nearest = (gain, across / distance * 0.8, rpm / RaceEngineBank.rpm[RaceEngineBank.rivalLayer] * min(1.25, max(0.8, doppler)))
        }
        set(.rival, nearest.gain * 0.34, min(1.9, max(0.5, nearest.rate)))
        targets.rivalPan = Float(nearest.pan)
    }

    private mutating func random() -> Double {
        seed ^= seed << 13
        seed ^= seed >> 7
        seed ^= seed << 17
        return Double(seed % 100_000) / 100_000
    }

    static func slide(for car: RaceCar) -> Double {
        let depth = min(1, max(0, (abs(car.slip) - 0.10) / 0.42))
        return depth.isFinite ? depth * min(1, car.speed / 14) : 0
    }

    static func tireSqueal(for car: RaceCar) -> Double {
        let atLimit = min(1, max(0, (car.cornerLoad - 0.8) * 2.5)) * min(1, car.speed / 25) * 0.4
        let value = max(car.tireSlipIntensity, atLimit)
        return value.isFinite ? min(1, value) : 0
    }
}
