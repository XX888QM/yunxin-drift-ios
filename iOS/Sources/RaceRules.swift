import Foundation
import simd

enum RaceMode: Int, CaseIterable, Codable {
    case circuit, drift, checkpoint, free

    static let events: [RaceMode] = [.circuit, .drift, .checkpoint]

    var title: String {
        switch self {
        case .circuit: "Circuit race"
        case .drift: "Drift challenge"
        case .checkpoint: "Checkpoint rush"
        case .free: "Free drive"
        }
    }
    var usesFinishTime: Bool { self != .drift }
}

enum RacePhase { case countdown, racing, paused, wrecked, finished }

enum GameEvent: Equatable {
    case coin, gate, perfect(combo: Int), crash, record, revive
    case skill(RaceSkill)
}

enum RaceSkill: Int, CaseIterable, Codable {
    case perfectStart, slipstream, overtake, nearMiss, cleanCorner, driftBanked

    var title: String {
        switch self {
        case .perfectStart: "Perfect start"
        case .slipstream: "Slipstream"
        case .overtake: "Overtake"
        case .nearMiss: "Close call"
        case .cleanCorner: "Clean corner"
        case .driftBanked: "Drift banked"
        }
    }

    var coins: Int {
        switch self {
        case .perfectStart: 10
        case .slipstream: 3
        case .overtake: 6
        case .nearMiss: 4
        case .cleanCorner: 2
        case .driftBanked: 3
        }
    }

    var nitro: Double {
        switch self {
        case .perfectStart: 0.10
        case .slipstream: 0.10
        case .overtake: 0.15
        case .nearMiss: 0.08
        case .cleanCorner: 0.06
        case .driftBanked: 0.10
        }
    }
}

enum RaceLaunch: Equatable { case waiting, perfect, clean, wheelspin }

struct RaceInput {
    var steering: Double = 0
    var throttle: Double = 0
    var brake: Double = 0
    var drift = false
    var nitro = false

    var sanitized: RaceInput {
        RaceInput(steering: steering.isFinite ? min(1, max(-1, steering)) : 0,
                  throttle: throttle.isFinite ? min(1, max(0, throttle)) : 0,
                  brake: brake.isFinite ? min(1, max(0, brake)) : 0, drift: drift, nitro: nitro)
    }
}

struct RaceCarTuning: Equatable {
    var response = 1.0
    var grip = 1.0
    var power = 1.0
    var topSpeed = 1.0
    var damage = 1.0

    init(response: Double = 1, grip: Double = 1, power: Double = 1, topSpeed: Double = 1, damage: Double = 1) {
        self.response = response
        self.grip = grip
        self.power = power
        self.topSpeed = topSpeed
        self.damage = damage
    }

    init(upgrades: UpgradeState) {
        self.init(response: 1 + Double(upgrades.steer) * 0.09, grip: 1 + Double(upgrades.steer) * 0.04,
                  power: 1 + Double(upgrades.magnet) * 0.04, topSpeed: 1 + Double(upgrades.magnet) * 0.015,
                  damage: 1 - Double(upgrades.revive) * 0.12)
    }
}

struct RaceCar {
    let vehicleID: Int
    var position: SIMD2<Double>
    var velocity = SIMD2<Double>.zero
    var heading: Double
    var steering = 0.0
    var driftAmount = 0.0
    var slip = 0.0
    var yawRate = 0.0
    var swingRate = 0.0
    var tailLoose = false
    var powerSlide = false
    var flickLoad = 0.0
    var flickTime = 0.0
    var flicked = false

    var progress: Double
    var lastAlong: Double
    var lateral = 0.0
    var cornerLoad = 0.0
    var tuning = RaceCarTuning()
    var integrity = 1.0
    var nitro = 1.0
    var boosting = false
    var nitroSpent = false
    var braking = false
    var draft = 0.0
    var launchBoost = 0.0
    var driftCharge = 0.0
    var exitBoost = 0.0
    var wheelspin = 0.0
    var shaken = 0.0

    var collisionCooldown = 0.0
    var impact = 0.0
    var wallGuide = 0.0
    var touchingWall = false
    var railHold = 0.0
    var railTime = 1.0
    var reverseHold = 0.0
    var finishTime: Double?

    var speed: Double { simd_length(velocity) }
    var forward: SIMD2<Double> { SIMD2(sin(heading), cos(heading)) }
    var skin: VehicleSkin { VehicleSkin.catalog[vehicleID] }
    var maximumSpeed: Double { skin.raceTopSpeed * tuning.topSpeed }
    var lateralGrip: Double { skin.raceGrip * tuning.grip }
    var tireSlipIntensity: Double {
        let intensity = min(1, max(0, (abs(slip) - 0.07) * 2.3) * min(1, speed / 18))
        return intensity > 0.12 ? intensity : 0
    }

    mutating func clearRotation() {
        yawRate = 0
        swingRate = 0
        tailLoose = false
        powerSlide = false
        flickLoad = 0
        flickTime = 0
        driftCharge = 0
        exitBoost = 0
    }

    mutating func settle(at near: RaceTrack.Nearest, lapLength: Double) {
        var delta = near.along - lastAlong
        if delta > lapLength / 2 { delta -= lapLength }
        if delta < -lapLength / 2 { delta += lapLength }
        progress += delta
        lastAlong = near.along
        lateral = near.lateral
    }
}

struct RaceStanding: Equatable {
    let name: String?
    let vehicleID: Int
    let place: Int
    let gap: Double
    let finishTime: Double?
    var isPlayer: Bool { name == nil }
}

struct CheckpointSummary: Equatable, Codable {
    let passed: Int
    let precision: Int
}

struct CheckpointGate: Equatable {
    static let precisionHalfWidth = 2.2
    let distance: Double
    let bonusLateral: Double
}

struct RaceResult: Equatable, Codable {
    static let skillCoinLimit = 90

    let id: UUID
    let trackID: Int
    let mode: RaceMode
    let completed: Bool
    let time: Double
    let position: Int
    let driftScore: Int
    let coinsCollected: Int
    let cleanLaps: Int
    var checkpoint: CheckpointSummary? = nil
    var skills = [RaceSkill: Int]()

    var skillCoins: Int {
        guard completed, mode != .free, RaceObjectives.stars(for: self) > 0 else { return 0 }
        return min(Self.skillCoinLimit, skills.reduce(0) { $0 + $1.key.coins * max(0, min(100, $1.value)) })
    }

    var reward: Int {
        let pickedUp = max(0, min(300, coinsCollected))
        let stars = completed ? RaceObjectives.stars(for: self) : 0
        switch mode {
        case .circuit:
            guard completed else { return pickedUp }
            return [0, 180, 130, 95, 70][min(4, max(1, position))] + pickedUp + skillCoins
        case .drift:
            guard stars > 0 else { return pickedUp }
            return [0, 85, 130, 175][min(3, stars)] + pickedUp + skillCoins
        case .checkpoint:
            guard stars > 0 else { return pickedUp }
            return 100 + min(RaceSimulation.checkpointCount, max(0, checkpoint?.precision ?? 0)) * 10 + pickedUp + skillCoins
        case .free:
            return 0
        }
    }
}
