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
    case gate, perfect(combo: Int), crash, record, revive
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
    var automaticThrottle = false
    var steeringButton = false

    var sanitized: RaceInput {
        RaceInput(steering: steering.isFinite ? min(1, max(-1, steering)) : 0,
                  throttle: throttle.isFinite ? min(1, max(0, throttle)) : 0,
                  brake: brake.isFinite ? min(1, max(0, brake)) : 0, drift: drift, nitro: nitro,
                  automaticThrottle: automaticThrottle, steeringButton: steeringButton)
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
    var steeringHold = 0.0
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
    var railTime = RaceHandling.railContactWindow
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
        steeringHold = 0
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
    let id: UUID
    let trackID: Int
    let mode: RaceMode
    let completed: Bool
    let time: Double
    let position: Int
    let driftScore: Int
    let cleanLaps: Int
    var checkpoint: CheckpointSummary? = nil
    var skills = [RaceSkill: Int]()

    var canShare: Bool { mode != .circuit || completed }

    var elite = false
    var missionStep = 0

    static func victoryBonus(elite: Bool) -> Int { elite ? 330 : 180 }

    var mission: RaceMission? {
        RaceMission.goal(trackID: trackID, mode: mode, step: missionStep, elite: elite)
    }

    var missionReward: Int {
        guard completed, let mission, mission.isMet(by: self) else { return 0 }
        return mission.bonus
    }

    var winReward: Int {
        completed && mode == .circuit && position == 1 ? Self.victoryBonus(elite: elite) : 0
    }

    var reward: Int { missionReward + winReward }
}

enum RaceMission: Equatable {
    case finish, podium, pass, corners, gates
    case score(Int), precision(Int)

    static func goal(trackID: Int, mode: RaceMode, step: Int, elite: Bool) -> Self? {
        guard RaceTrack.catalog.indices.contains(trackID), step >= 0 else { return nil }
        switch mode {
        case .circuit:
            return (elite ? [Self.podium, .corners, .pass] : [.finish, .podium, .corners, .pass])[step % (elite ? 3 : 4)]
        case .drift:
            let lines = RaceObjectives.driftThresholds(trackID: trackID)
            return .score([lines[0], lines[1], (lines[0] + lines[1]) / 2, (lines[1] + lines[2]) / 2][step % 4])
        case .checkpoint:
            return [Self.gates, .precision(2), .precision(1), .precision(4)][step % 4]
        case .free: return nil
        }
    }

    var title: String {
        switch self {
        case .finish: L10n.text("Finish the race")
        case .podium: L10n.text("Finish in the top three")
        case .pass: L10n.text("Overtake once and finish")
        case .corners: L10n.text("2 clean corners and finish")
        case .score(let target): L10n.text("Score %@ drift points", target.formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US"))))
        case .gates: L10n.text("Clear all %ld gates", RaceSimulation.checkpointCount)
        case .precision(let count): L10n.text("Finish with %ld blue gates", count)
        }
    }

    var bonus: Int {
        switch self {
        case .finish: 110
        case .podium, .pass: 170
        case .corners: 190
        case .score: 180
        case .gates: 150
        case .precision(let count): 150 + count * 25
        }
    }

    private func achieved(position: Int, score: Int, precision: Int, skills: [RaceSkill: Int]) -> Bool {
        switch self {
        case .finish, .gates: true
        case .podium: (1...3).contains(position)
        case .pass: skills[.overtake, default: 0] >= 1
        case .corners: skills[.cleanCorner, default: 0] >= 2
        case .score(let target): score >= target
        case .precision(let count): precision >= count
        }
    }

    func isMet(by result: RaceResult) -> Bool {
        guard result.completed, result.mode != .checkpoint || result.checkpoint?.passed == RaceSimulation.checkpointCount else { return false }
        return achieved(position: result.position, score: result.driftScore, precision: result.checkpoint?.precision ?? 0, skills: result.skills)
    }

    func isMet(in race: RaceSimulation) -> Bool {
        if let result = race.result { return isMet(by: result) }
        switch self {
        case .finish: return false
        case .gates: return race.checkpointsPassed == RaceSimulation.checkpointCount
        default: return achieved(position: race.ranking, score: race.bankedDriftScore, precision: race.precisionGates, skills: race.skillCounts)
        }
    }

    func progress(in race: RaceSimulation) -> String? {
        switch self {
        case .finish, .podium: return nil
        case .pass: return "\(min(1, race.skillCounts[.overtake, default: 0]))/1"
        case .corners: return "\(min(2, race.skillCounts[.cleanCorner, default: 0]))/2"
        case .score(let target): return "\(race.bankedDriftScore)/\(target)"
        case .gates: return "\(race.checkpointsPassed)/\(RaceSimulation.checkpointCount)"
        case .precision(let count): return "\(min(count, race.precisionGates))/\(count)"
        }
    }
}
