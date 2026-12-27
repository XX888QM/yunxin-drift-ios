import Foundation
import simd

struct RaceSkillTracker {
    static let draftNear = 4.5
    static let draftFar = 24.0
    static let bodyWidth = 2.6
    static let cornerPace = 0.87
    static let bankScore = 900.0

    private struct Rival {
        var ahead = 0.0
        var armed = false
        var creditedLap = 0
        var contact = 10.0
        var brush = false
        var brushSpeed = 0.0
        var missCooldown = 0.0
    }

    private struct Corner {
        let id: Int
        var clean = true
        var tightest = 0.0
        var pace = 0.0
    }

    private let line: RaceLine
    private var rivals: [Rival]
    private var draftHeld = 0.0
    private var draftCooldown = 0.0
    private var corner: Corner?
    private var creditedProgress = -Double.infinity
    private var wallClose = false
    private var wallTouched = false
    private var wallClosing = 0.0
    private var wallCooldown = 0.0
    private var wallProgress = -Double.infinity

    init(player: RaceCar, opponents: [RaceCar], track: RaceTrack) {
        line = RaceLine.through(track)
        rivals = opponents.map { Rival(ahead: $0.progress - player.progress, armed: $0.progress > player.progress) }
    }

    mutating func touched(_ index: Int) {
        guard rivals.indices.contains(index) else { return }
        rivals[index].contact = 0
        rivals[index].brush = false
        rivals[index].brushSpeed = 0
    }

    mutating func update(player: RaceCar, opponents: [RaceCar], track: RaceTrack, lap: Int, hitRail: Bool, dt: Double) -> [RaceSkill] {
        var earned = [RaceSkill]()
        for index in opponents.indices where index < rivals.count {
            rivals[index].contact = min(10, rivals[index].contact + dt)
            guard opponents[index].finishTime == nil else { continue }
            follow(&rivals[index], player: player, rival: opponents[index], lap: lap, dt: dt, earned: &earned)
        }
        draftCooldown = max(0, draftCooldown - dt)
        draftHeld = player.draft > 0.95 ? draftHeld + dt : 0
        if draftHeld > 0.9, draftCooldown == 0 {
            draftCooldown = 14
            draftHeld = 0
            earned.append(.slipstream)
        }
        if let skill = wallSkill(player: player, track: track, hitRail: hitRail, dt: dt) { earned.append(skill) }
        if let skill = cornerSkill(player: player, opponents: opponents, track: track, hitRail: hitRail) { earned.append(skill) }
        return earned
    }

    static func draft(for car: RaceCar, behind others: [RaceCar], skipping skipped: Int?, dt: Double) -> Double {
        var pull = 0.0
        if car.speed > 18 {
            let forward = car.forward
            for index in others.indices where index != skipped && others[index].finishTime == nil {
                let delta = others[index].position - car.position
                let gap = simd_dot(delta, forward)
                guard gap > draftNear, gap < draftFar, others[index].speed > 12 else { continue }
                let across = abs(simd_dot(delta, SIMD2(forward.y, -forward.x)))
                pull = max(pull, min(1, (draftFar - gap) / 10) * min(1, max(0, 2.6 - across)))
            }
        }
        let rate = pull > car.draft ? 1.6 : 2.6
        return car.draft + max(-rate * dt, min(rate * dt, pull - car.draft))
    }

    private func follow(_ state: inout Rival, player: RaceCar, rival: RaceCar, lap: Int, dt: Double, earned: inout [RaceSkill]) {
        state.ahead = rival.progress - player.progress
        state.missCooldown = max(0, state.missCooldown - dt)

        if state.ahead > 7 { state.armed = true }
        if state.armed, state.ahead < -4 {
            state.armed = false
            if state.contact > 1, state.creditedLap < lap, player.speed > 10, rival.speed > 5 {
                state.creditedLap = lap
                earned.append(.overtake)
            }
        }

        let delta = rival.position - player.position
        let along = abs(simd_dot(delta, player.forward))
        let across = abs(simd_dot(delta, SIMD2(player.forward.y, -player.forward.x)))
        let closing = simd_length(player.velocity - rival.velocity)
        if along < 4, across > Self.bodyWidth * 0.9, across < Self.bodyWidth + 0.95, player.speed > 22 {
            state.brush = true
            state.brushSpeed = max(state.brushSpeed, closing)
        } else if state.brush, along > 6 || across > 5 {
            if state.brushSpeed > 5, state.contact > 1.2, state.missCooldown == 0 {
                state.missCooldown = 12
                earned.append(.nearMiss)
            }
            state.brush = false
            state.brushSpeed = 0
        }
    }

    private mutating func wallSkill(player: RaceCar, track: RaceTrack, hitRail: Bool, dt: Double) -> RaceSkill? {
        wallCooldown = max(0, wallCooldown - dt)
        if player.touchingWall || hitRail { wallTouched = true; wallCooldown = max(wallCooldown, 2) }
        let road = track.sample(at: player.lastAlong)
        let angle = raceAngle(player.heading - atan2(road.forward.x, road.forward.y))
        let clearance = track.halfWidth + 1.45 - 1.3 * abs(cos(angle)) - 2.5 * abs(sin(angle)) - abs(player.lateral)
        let outward = simd_dot(player.velocity, road.right) * (player.lateral < 0 ? -1 : 1)
        if clearance < 0.55, player.speed > 24 {
            if !wallClose { wallClosing = outward }
            wallClose = true
        } else if clearance > 1.3 || player.speed < 20 {
            let saved = wallClose && !wallTouched && wallClosing > 1.4 && clearance > 1.3 && wallCooldown == 0
            wallClose = false
            wallTouched = false
            if saved, player.progress > wallProgress + 60 {
                wallCooldown = 10
                wallProgress = player.progress
                return .nearMiss
            }
        }
        return nil
    }

    private mutating func cornerSkill(player: RaceCar, opponents: [RaceCar], track: RaceTrack, hitRail: Bool) -> RaceSkill? {
        let here = track.corner(at: player.lastAlong)
        if let here {
            if corner?.id != here { corner = Corner(id: here) }
            let bend = abs(track.curvature(at: player.lastAlong))
            if bend > (corner?.tightest ?? 0) {
                corner?.tightest = bend
                corner?.pace = player.speed / (player.lateralGrip / max(abs(line.bend(at: player.lastAlong)), 0.0001)).squareRoot()
            }
            if hitRail || player.touchingWall || abs(player.lateral) > track.halfWidth + 0.1 || rivals.contains(where: { $0.contact < 0.3 }) {
                corner?.clean = false
            }
            return nil
        }
        defer { corner = nil }
        guard let done = corner, done.clean, done.tightest > 1.0 / 62, done.pace > Self.cornerPace,
              player.progress > creditedProgress + 25 else { return nil }
        creditedProgress = player.progress
        return .cleanCorner
    }
}
