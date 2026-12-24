import RealityKit
import UIKit
import simd

@MainActor final class RaceChaseCamera {
    enum Shot: Equatable { case chase, intro(progress: Double), outro(time: Double), survey(share: Double) }

    struct Pose {
        var eye = SIMD3<Float>(repeating: 0)
        var target = SIMD3<Float>(0, 0, 1)
        var fieldOfView = RaceFeel.restFieldOfView
        var roll: Float = 0

        func mixed(with other: Pose, _ t: Float) -> Pose {
            Pose(eye: eye + (other.eye - eye) * t, target: target + (other.target - target) * t,
                 fieldOfView: fieldOfView + (other.fieldOfView - fieldOfView) * t, roll: roll + (other.roll - roll) * t)
        }

        func moved(by offset: SIMD3<Float>) -> Pose {
            Pose(eye: eye + offset, target: target + offset, fieldOfView: fieldOfView, roll: roll)
        }
    }

    private struct Follow {
        var value = 0.0
        var rate = 0.0

        mutating func chase(_ target: Double, pace: Double, damping: Double = 1, dt: Double, angular: Bool = false) {
            var left = dt
            while left > 0 {
                let step = min(1.0 / 120, left)
                left -= step
                let error = angular ? raceAngle(target - value) : target - value
                rate += (error * pace * pace - rate * 2 * damping * pace) * step
                value += rate * step
            }
        }
    }

    var shot = Shot.chase
    let camera: PerspectiveCamera
    var reduceMotion = false
    private(set) var pose = Pose()
    private var clock = 0.0
    private var heading: Follow?
    private var aim = Follow()
    private var sway = Follow()
    private var push = Follow()
    private var clearance = Follow()
    private var anchor = SIMD3<Float>(repeating: 0)
    private var speed = 0.0
    private var lastSpeed = 0.0
    private var inertia: Float = 0
    private var rise = SIMD2<Float>(repeating: 0)
    private var fieldOfView = RaceFeel.restFieldOfView
    private var trauma: Float = 0
    private var lunge = Follow()
    private var hits = 0
    private var bumps = 0
    private var previousShot = Shot.chase
    private var departure: Pose?
    private var departed = 0.0

    init(camera: PerspectiveCamera) { self.camera = camera }

    func reset() {
        heading = nil
        aim = Follow()
        sway = Follow()
        push = Follow()
        clearance = Follow()
        speed = 0
        lastSpeed = 0
        inertia = 0
        trauma = 0
        lunge = Follow()
        departure = nil
        previousShot = shot
    }

    func update(_ race: RaceSimulation, terrain: RaceTerrain?, dt: Double) {
        clock += dt
        guard dt > 0 || heading == nil else { return }
        let snap = heading == nil
        let oldAnchor = anchor
        let chase = follow(race, dt: min(dt, 0.1), snap: snap)
        if snap { departure = nil }
        else if !Self.sameScene(shot, previousShot) {
            departure = pose.moved(by: -oldAnchor)
            departed = 0
        }
        previousShot = shot
        var next: Pose
        switch shot {
        case .chase: next = chase
        case .intro(let progress): next = reduceMotion ? chase : opening(race, chase: chase, progress: progress)
        case .outro(let time): next = closing(race, chase: chase, time: time)
        case .survey(let share): next = survey(race.track, share: share)
        }
        if let start = departure {
            departed += dt / (Self.sameScene(shot, .outro(time: 0)) ? 1.8 : 0.9)
            if departed >= 1 || reduceMotion { departure = nil }
            else {
                let t = Float(departed)
                next = start.moved(by: anchor).mixed(with: next, t * t * (3 - 2 * t))
            }
        }
        next.eye = kept(next.eye, race: race, terrain: terrain)
        pose = next
        camera.look(at: next.target, from: next.eye, relativeTo: nil)
        if next.roll != 0 { camera.orientation *= simd_quatf(angle: next.roll, axis: [0, 0, 1]) }
        camera.camera.fieldOfViewInDegrees = next.fieldOfView
    }

    private func survey(_ track: RaceTrack, share: Double) -> Pose {
        let along = share * track.length, near = track.sample(at: along), far = track.sample(at: along + 16)
        return Pose(eye: flat(near.position, height: Float(near.height) + 2.4), target: flat(far.position, height: Float(far.height) + 1.4),
                    fieldOfView: RaceFeel.restFieldOfView, roll: 0)
    }

    private static func sameScene(_ a: Shot, _ b: Shot) -> Bool {
        switch (a, b) {
        case (.chase, .chase), (.intro, .intro), (.outro, .outro), (.survey, _): true
        default: false
        }
    }

    private func follow(_ race: RaceSimulation, dt: Double, snap: Bool) -> Pose {
        let car = race.player, track = race.track
        let position = flat(car.position, height: Float(track.height(at: car.lastAlong)))
        let live = (race.phase == .racing || race.phase == .finished) && dt > 0
        let calm = reduceMotion
        let drift = car.tailLoose ? min(1, car.driftAmount) : 0
        let travel = car.speed > 2 && simd_dot(car.velocity, car.forward) >= 0 ? atan2(car.velocity.x, car.velocity.y) : car.heading

        var bend = 0.0
        if track.id != RaceTrack.arena.id {
            let ahead = track.sample(at: car.lastAlong + 8 + car.speed * 0.62)
            let spot = ahead.position + ahead.right * car.lateral * 0.4 - car.position
            bend = max(-0.55, min(0.55, raceAngle(atan2(spot.x, spot.y) - travel))) * min(1, car.speed / 11)
        }
        let wanted = travel + bend * (calm ? 0.30 : 0.22) + (calm ? 0 : car.slip * 0.10 * drift)
        var turning = heading ?? Follow(value: wanted)
        if snap { anchor = position; speed = car.speed; lastSpeed = car.speed }
        else {
            turning.chase(wanted, pace: calm ? 11 : 7.4 - 1.5 * drift, dt: dt, angular: true)
            let blend = 1 - exp(-dt * 9)
            let predicted = live ? anchor + flat(car.velocity) * Float(dt) : anchor
            anchor = predicted + (position - predicted) * Float(blend)
            speed += (car.speed - speed) * blend
        }
        heading = turning
        let view = turning.value

        let aimed = calm ? 0 : max(-0.12, min(0.12, bend * (0.26 + 0.10 * drift)))
        let swung = calm ? 0 : max(-1, min(1, car.slip * 1.5)) * drift
        let boosting = live && car.boosting && !calm
        if snap { aim = Follow(value: aimed); sway = Follow(value: swung) }
        else {
            aim.chase(aimed, pace: 4.2, dt: dt)
            sway.chase(swung, pace: 4.6, dt: dt)
            push.chase(boosting ? 1 : 0, pace: boosting ? 8.5 : 5.2, damping: boosting ? 0.62 : 1, dt: dt)
            let change = Float((car.speed - lastSpeed) / dt)
            lastSpeed = car.speed
            inertia += ((calm ? 0 : max(-1, min(1, change / 18))) - inertia) * Float(1 - exp(-dt * 5))
            jolt(race, lost: Float(max(0, -change * Float(dt))), dt: Float(dt))
        }

        let fraction = Float(min(1.2, max(0, speed / max(car.maximumSpeed, 1))))
        let slide = Float(abs(sway.value))
        let nitro = Float(push.value)
        let countdown = race.elapsed == 0 ? race.countdown : 0
        let phaseIn = calm ? 0 : Float(min(1, max(0, (countdown - 0.75) / 2.25)))
        let grid = phaseIn * phaseIn * (3 - 2 * phaseIn)
        let direction = SIMD3<Float>(Float(sin(view)), 0, Float(cos(view)))
        let side = SIMD3<Float>(direction.z, 0, -direction.x)

        let obstructed = blocking(race, direction: direction, side: side)
        if snap { clearance = Follow(value: obstructed) } else { clearance.chase(obstructed, pace: 5, dt: dt) }
        let over = Float(max(0, clearance.value))

        let widened = tan(RaceFeel.restFieldOfView * .pi / 360) / tan(fieldOfView * .pi / 360)
        let shape = RaceVehicleModel.size(of: car.vehicleID) - RaceVehicleModel.usualSize
        let taller = max(-0.25, min(0.60, shape.y)), longer = max(-0.7, min(0.5, shape.z))
        let back = (6.05 + longer * 0.42 + max(0, taller) * 0.55) * pow(widened, 0.52) + nitro * 0.40 + inertia * 0.30 - grid * 1.25 + slide * 0.12 - over * 0.30 + Float(max(-1.05, lunge.value))
        let height = 1.98 + taller * 0.62 - fraction * 0.16 - nitro * 0.10 - grid * 1.02 + slide * 0.06 + over * 0.95
        let behind = Float(track.height(at: car.lastAlong - Double(back))) - position.y
        let front = Float(track.height(at: car.lastAlong + 11)) - position.y
        let slope = SIMD2(behind, front)
        rise = snap ? slope : rise + (slope - rise) * Float(1 - exp(-dt * 6))

        var eye = anchor - direction * back + side * (Float(sway.value) * 0.46 + grid * 2.25)
        eye.y = anchor.y + rise.x * 0.85 + height
        let gaze = Float(aim.value) * (1 - grid)
        let look = SIMD3<Float>(Float(sin(view + Double(gaze))), 0, Float(cos(view + Double(gaze))))
        var target = eye + look * (back + 6.4 - grid * 5.2) - side * grid * 2.25
        target.y = anchor.y + rise.y * 0.55 + 0.14 + max(0, taller) * 0.42 + fraction * 0.08 + grid * 0.52 - over * 0.62
        var roll = calm ? 0 : Float(max(-0.026, min(0.026, turning.rate * -0.020)))

        if live, !calm {
            let time = Float(clock)
            let rumble = RaceFeel.shakeAmplitude(speed: car.speed, topSpeed: car.maximumSpeed, reduceMotion: false) * (1 + nitro * 0.8)
            let kerb: Float = abs(car.lateral) > track.halfWidth - 0.9 && car.speed > 8 ? 0.014 : 0
            let level = rumble + kerb
            eye.y += level * (sin(time * 37) * 0.6 + sin(time * 61 + 1.1) * 0.4)
            eye += side * level * 0.5 * sin(time * 43 + 0.4)
            let shock = trauma * trauma
            eye += side * shock * 0.20 * sin(time * 53) + SIMD3(0, shock * 0.17 * sin(time * 67 + 0.9), 0)
            target += side * shock * 0.55 * sin(time * 47 + 2) + SIMD3(0, shock * 0.46 * sin(time * 59), 0)
            roll += shock * 0.055 * sin(time * 41 + 0.3)
        }

        let opened = RaceFeel.targetFieldOfView(speed: speed, topSpeed: car.maximumSpeed, boosting: boosting) - slide * 1.5
        fieldOfView = snap ? opened : fieldOfView + (opened - fieldOfView) * Float(1 - exp(-dt * (boosting ? 7 : 4)))
        return Pose(eye: eye, target: target, fieldOfView: fieldOfView, roll: roll)
    }

    private func jolt(_ race: RaceSimulation, lost: Float, dt: Float) {
        trauma = max(0, trauma - dt * 1.9)
        lunge.chase(0, pace: 8, damping: 0.7, dt: Double(dt))
        if race.collisionCount > hits {
            trauma = min(1, max(trauma, 0.50 + lost / 26))
            lunge.rate -= Double(min(30, lost)) * 0.9
        }
        if race.playerContactCount > bumps { trauma = max(trauma, min(0.62, 0.30 + lost / 20)) }
        hits = race.collisionCount
        bumps = race.playerContactCount
    }

    private func blocking(_ race: RaceSimulation, direction: SIMD3<Float>, side: SIMD3<Float>) -> Double {
        guard race.mode == .circuit else { return 0 }
        var worst: Float = 0
        for rival in race.opponents {
            let offset = flat(rival.position - race.player.position)
            let along = -simd_dot(offset, direction), across = abs(simd_dot(offset, side))
            let lengthwise = min(1, max(0, (along - 3.2) / 1.4)) * min(1, max(0, (9.6 - along) / 1.8))
            worst = max(worst, lengthwise * min(1, max(0, (2.7 - across) / 1.1)))
        }
        return Double(worst)
    }

    private func kept(_ eye: SIMD3<Float>, race: RaceSimulation, terrain: RaceTerrain?) -> SIMD3<Float> {
        var eye = eye
        let track = race.track
        let near = track.nearest(to: SIMD2(Double(eye.x), Double(eye.z)), nearAlong: race.player.lastAlong)
        let limit = track.halfWidth + 0.95
        if abs(near.lateral) > limit {
            let right = SIMD2(near.forward.y, -near.forward.x)
            let inside = near.position + right * (near.lateral < 0 ? -limit : limit)
            eye.x = Float(inside.x)
            eye.z = Float(inside.y)
        }
        var floor = Float(track.height(at: near.along)) + 0.42
        if let terrain { floor = max(floor, Float(terrain.height(at: SIMD2(Double(eye.x), Double(eye.z)))) + 0.42) }
        eye.y = max(eye.y, floor)
        return eye
    }

    private func opening(_ race: RaceSimulation, chase: Pose, progress: Double) -> Pose {
        guard progress < 1 else { return chase }
        let track = race.track, start = race.player.lastAlong, lane = race.player.lateral
        func spot(_ ahead: Double, _ lateral: Double, _ height: Double) -> SIMD3<Float> {
            let sample = track.sample(at: start + ahead)
            return flat(sample.position + sample.right * lateral, height: Float(sample.height + height))
        }
        let keys: [Pose]
        if race.mode == .circuit {
            keys = [Pose(eye: spot(34, 4.4, 0.66), target: spot(20, 0.9, 0.62), fieldOfView: 32),
                    Pose(eye: spot(20, 6.5, 0.85), target: spot(10.5, 0.4, 0.70), fieldOfView: 36),
                    Pose(eye: spot(8, 5.6, 0.80), target: spot(1.2, lane * 0.9, 0.62), fieldOfView: 38),
                    Pose(eye: spot(0.6, lane + 5.0, 1.10), target: spot(0.2, lane, 0.66), fieldOfView: 42), chase]
        } else {
            keys = [Pose(eye: spot(8.6, lane + 3.0, 0.60), target: spot(0.6, lane, 0.62), fieldOfView: 30),
                    Pose(eye: spot(5.6, lane + 4.6, 0.78), target: spot(0.4, lane, 0.62), fieldOfView: 36),
                    Pose(eye: spot(0.2, lane + 5.0, 1.10), target: spot(0.2, lane, 0.66), fieldOfView: 42), chase]
        }
        let eased = 1 - pow(1 - min(1, max(0, progress)), 1.9)
        let place = eased * Double(keys.count - 1)
        let index = min(keys.count - 2, Int(place)), t = Float(place - Double(index))
        let a = keys[max(0, index - 1)], b = keys[index], c = keys[index + 1], d = keys[min(keys.count - 1, index + 2)]
        func curve(_ p: SIMD3<Float>, _ q: SIMD3<Float>, _ r: SIMD3<Float>, _ s: SIMD3<Float>) -> SIMD3<Float> {
            let first = 2 * q + (r - p) * t
            let second = (2 * p - 5 * q + 4 * r - s) * t * t
            return 0.5 * (first + second + (3 * q - p - 3 * r + s) * t * t * t)
        }
        var pose = b.mixed(with: c, t)
        pose.eye = curve(a.eye, b.eye, c.eye, d.eye)
        pose.target = curve(a.target, b.target, c.target, d.target)
        return pose
    }

    private func closing(_ race: RaceSimulation, chase: Pose, time: Double) -> Pose {
        let turn = reduceMotion ? 0.62 : 0.17 * time + 0.40 * (1 - exp(-time * 0.45))
        let settle = Float(reduceMotion ? 1 : min(1, max(0, time / 5)))
        let ease = settle * settle * (3 - 2 * settle)
        let angle = race.player.heading + .pi + turn
        let radius = 5.9 - 0.5 * ease
        let eye = anchor + SIMD3(Float(sin(angle)) * radius, 1.55 - 0.65 * ease, Float(cos(angle)) * radius)
        return Pose(eye: eye, target: anchor + [0, 0.62, 0], fieldOfView: 44)
    }

    private func flat(_ vector: SIMD2<Double>, height: Float = 0) -> SIMD3<Float> { [Float(vector.x), height, Float(vector.y)] }
}
