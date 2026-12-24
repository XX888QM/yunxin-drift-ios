import Foundation
import simd

struct RaceContact {
    var touching = false
    var counted = false
}

struct RaceHandling {
    static let slopeEffect = 0.55
    static let driftAngle = 0.86
    static let driftSwing = 4.0
    static let boostThrust = 8.0
    static let boostHeadroom = 9.0
    static let nitroMinimum = 0.05
    static let nitroRefill = 0.15
    static let draftThrust = 2.6
    static let draftHeadroom = 3.0
    static let launchThrust = 8.0
    static let exitThrust = 7.0
    static let exitCharge = 0.5
    static let exitShare = 0.4
    static let hitThreshold = 2.0
    static let railFriction = 0.86
    static let railScrape = 0.42
    private static let wheelbase = 2.45

    let track: RaceTrack
    let wallDamage: Double
    let openPad: Bool

    init(track: RaceTrack, mode: RaceMode) {
        self.track = track
        wallDamage = mode == .drift ? 0.5 : mode == .free ? 0 : 1
        openPad = mode == .free
    }

    func advance(_ car: inout RaceCar, input: RaceInput, canReverse: Bool, dt: Double) -> RaceContact {
        car.collisionCooldown = max(0, car.collisionCooldown - dt)
        car.impact = max(0, car.impact - dt * 2.5)
        car.launchBoost = max(0, car.launchBoost - dt)
        car.exitBoost = max(0, car.exitBoost - dt)
        car.wheelspin = max(0, car.wheelspin - dt)
        car.shaken = max(0, car.shaken - dt)
        let steerRate = car.skin.raceSteeringMultiplier * car.tuning.response
        let returning = input.steering * car.steering < 0 || abs(input.steering) < abs(car.steering)
        let loose = car.tailLoose || (input.drift && car.speed > 8)
        car.steering += (input.steering - car.steering) * eased(dt, (loose || returning ? 19 : 15) * steerRate)

        let forwardSpeed = simd_dot(car.velocity, car.forward)
        if input.brake > 0.5 && input.throttle == 0 && forwardSpeed < 0.8 {
            car.reverseHold += dt
        } else {
            car.reverseHold = 0
        }
        let backingUp = canReverse && car.reverseHold >= 0.45 && (abs(input.steering) > 0.05 || car.touchingWall || forwardSpeed < -0.1)
        if backingUp {
            reverse(&car, forwardSpeed: forwardSpeed, dt: dt)
        } else if car.wallGuide > 0 {
            rebound(&car, input: input, dt: dt)
        } else if forwardSpeed < -0.05 {
            rollBack(&car, input: input, speed: -forwardSpeed, dt: dt)
        } else {
            drive(&car, input: input, dt: dt)
        }
        car.position += car.velocity * dt
        let contact = meetRail(&car, input: input, backingUp: backingUp, dt: dt)
        refreshSlip(&car, dt: dt)
        return contact
    }

    private func eased(_ dt: Double, _ rate: Double) -> Double { 1 - exp(-dt * rate) }

    private func refreshSlip(_ car: inout RaceCar, dt: Double) {
        let rolling = car.speed > 3 && simd_dot(car.velocity, car.forward) >= 0
        car.slip = rolling ? raceAngle(car.heading - atan2(car.velocity.x, car.velocity.y)) : 0
        car.driftAmount += (min(1, abs(car.slip) / 0.62) - car.driftAmount) * eased(dt, 9)
    }

    private func reverse(_ car: inout RaceCar, forwardSpeed: Double, dt: Double) {
        let pace = min(6.5, max(0, -forwardSpeed + 8.5 * dt))
        car.heading = raceAngle(car.heading - car.steering * 1.15 * (pace / 6.5) * car.skin.raceSteeringMultiplier * dt)
        car.velocity = -car.forward * pace
        car.boosting = false
        car.braking = true
        car.cornerLoad = 0
        car.wallGuide = 0
        car.clearRotation()
    }

    private func rollBack(_ car: inout RaceCar, input: RaceInput, speed: Double, dt: Double) {
        let thrust = input.throttle * 10 * car.skin.raceAccelerationMultiplier * car.tuning.power
        let pace = max(0, speed - (thrust + input.brake * 22 + 2.5) * dt)
        let across = car.velocity + car.forward * speed
        car.velocity = -car.forward * pace + across * exp(-dt * 9)
        car.boosting = false
        car.braking = input.brake > 0.1
        car.cornerLoad = 0
        car.clearRotation()
    }

    private func rebound(_ car: inout RaceCar, input: RaceInput, dt: Double) {
        let road = track.sample(at: car.lastAlong).forward
        let facing = simd_dot(car.forward, road)
        let way: Double = openPad ? (facing < 0 ? -1 : 1) : facing < -0.6 ? -1 : 1
        let side: Double = car.lateral < 0 ? -1 : 1
        let away = max(0, -input.steering * side * way)
        let target = atan2(road.x * way, road.y * way) - side * way * (0.05 + away * 0.22)
        let rate = min(4.4, max(-4.4, raceAngle(target - car.heading) * 12))
        car.yawRate += (rate - car.yawRate) * eased(dt, 26)
        car.heading = raceAngle(car.heading + car.yawRate * dt)
        car.wallGuide = max(0, car.wallGuide - dt)
        car.cornerLoad = 0
        car.swingRate = 0
        car.tailLoose = false
        burn(&car, input: input, dt: dt)
        car.braking = input.brake > 0.1
        let thrust = input.throttle * (10 + (car.boosting ? Self.boostThrust : 0)) * car.skin.raceAccelerationMultiplier * car.tuning.power
        var velocity = car.velocity * exp(-dt * 0.4)
        let ahead = simd_dot(velocity, car.forward)
        if ahead < car.maximumSpeed { velocity += car.forward * (thrust * 0.55 * dt) }
        let speed = simd_length(velocity)
        if input.brake > 0, speed > 0 { velocity *= max(0, speed - input.brake * 18 * dt) / speed }
        if ahead > 0.5 {
            let travel = atan2(velocity.x, velocity.y)
            let grip = pow(max(0, 1 - car.wallGuide / 0.3), 2) * 17
            let turned = travel + raceAngle(car.heading - travel) * eased(dt, grip)
            velocity = SIMD2(sin(turned), cos(turned)) * simd_length(velocity)
        }
        car.velocity = velocity
    }

    private func burn(_ car: inout RaceCar, input: RaceInput, dt: Double) {
        if !input.nitro || car.nitro >= Self.nitroRefill {
            car.nitroSpent = false
        } else if !car.boosting, car.nitro <= Self.nitroMinimum {
            car.nitroSpent = true
        }
        let fuelled = car.boosting ? car.nitro > 0 : !car.nitroSpent && car.nitro > Self.nitroMinimum
        car.boosting = input.nitro && input.throttle > 0 && fuelled && car.speed > 4
        if car.boosting { car.nitro = max(0, car.nitro - dt * RaceSimulation.nitroBurn) }
    }

    private func drive(_ car: inout RaceCar, input: RaceInput, dt: Double) {
        let speed = car.speed
        let travel = speed > 1 ? atan2(car.velocity.x, car.velocity.y) : car.heading
        let slip = speed > 3 ? raceAngle(car.heading - travel) : 0
        let handbrake = input.drift && speed > 8 && input.brake < 0.5
        updateTail(&car, input: input, handbrake: handbrake, slip: slip, speed: speed, dt: dt)

        burn(&car, input: input, dt: dt)
        car.braking = input.brake > 0.1
        let power = car.skin.raceAccelerationMultiplier * car.tuning.power
        let extra = (car.boosting ? Self.boostThrust : 0) + car.draft * Self.draftThrust + (car.launchBoost > 0 ? Self.launchThrust : 0)
            + (car.exitBoost > 0 ? Self.exitThrust : 0)
        let bite = car.wheelspin > 0 ? 0.38 : car.shaken > 0 ? 0.62 : 1
        let thrust = input.throttle * (10 * bite + extra) * power * (car.touchingWall ? 0.6 : 1)
        let slope = 9.81 * Self.slopeEffect * track.sample(at: car.lastAlong).grade
        let pull = speed < 1 && input.throttle == 0 ? max(0, slope) : slope
        let scrub = car.tailLoose
            ? (handbrake ? 2.2 : 0) + abs(sin(slip)) * (2 + 0.014 * speed * speed) + thrust * (1 - cos(slip))
            : (0.5 + 0.0022 * speed * speed) * car.cornerLoad * car.cornerLoad
        let acceleration = thrust - 0.07 * speed - 0.0032 * speed * speed - input.brake * 22 - scrub - pull
        let ceiling = car.maximumSpeed + (car.boosting ? Self.boostHeadroom : 0) + car.draft * Self.draftHeadroom
        var next = max(0, speed + acceleration * dt)
        if next > ceiling {
            let eased = speed - (2 + 0.9 * max(0, speed - ceiling)) * dt
            next = min(next, max(ceiling, eased))
        }

        let newTravel = alongRail(&car, input: input, travel: travel, dt: dt)
            ?? turn(&car, input: input, handbrake: handbrake, speed: speed, travel: travel, slip: slip, dt: dt)
        car.velocity = SIMD2(sin(newTravel), cos(newTravel)) * next
    }

    private func updateTail(_ car: inout RaceCar, input: RaceInput, handbrake: Bool, slip: Double, speed: Double, dt: Double) {
        let demand = input.steering
        car.flickTime = handbrake ? 0 : max(0, car.flickTime - dt)
        let flicked = !car.tailLoose && !handbrake && speed > 15 && input.throttle > 0 && input.brake < 0.1
            && abs(demand) > 0.6 && abs(car.flickLoad) > 0.72 && demand * car.flickLoad < 0
        if car.tailLoose || flicked {
            car.flickLoad = 0
        } else {
            car.flickLoad += (car.yawRate * speed / car.lateralGrip - car.flickLoad) * eased(dt, 6)
        }
        if handbrake { car.flicked = false } else if flicked { car.flicked = true }
        if handbrake {
            if !car.tailLoose, abs(demand) > 0.15 { car.swingRate = demand * 0.7 }
            car.tailLoose = true
            car.powerSlide = true
        } else if flicked {
            car.swingRate = demand * 2
            car.tailLoose = true
            car.powerSlide = true
            car.flickTime = 0.3
        } else if car.tailLoose {
            let held = car.powerSlide && (demand * slip > 0 || car.flickTime > 0) && abs(demand) > 0.3 && input.throttle > 0.3 && input.brake < 0.2 && speed > 11
            car.powerSlide = held
            car.tailLoose = speed > 7 && (held || abs(slip) > 0.09 || car.flickTime > 0)
        } else {
            car.powerSlide = false
        }
        if car.tailLoose {
            car.driftCharge = min(1.5, car.driftCharge + dt * min(1, max(0, (abs(slip) - 0.15) / 0.2)))
        } else if car.driftCharge > 0 {
            if car.driftCharge > Self.exitCharge, input.throttle > 0.5 { car.exitBoost = car.driftCharge * Self.exitShare }
            car.driftCharge = 0
        }
    }

    private func alongRail(_ car: inout RaceCar, input: RaceInput, travel: Double, dt: Double) -> Double? {
        guard car.railHold > 0 else { return nil }
        let road = track.sample(at: car.lastAlong).forward
        let way: Double = simd_dot(car.forward, road) < 0 ? -1 : 1
        let outward: Double = (car.lateral < 0 ? -1 : 1) * way
        let lean = input.steering * outward
        let rail = atan2(road.x * way, road.y * way)
        let nose = raceAngle(car.heading - rail) * outward
        guard nose > -0.03, lean > -0.05 || nose > 0.1 else { return nil }
        let gap = max(0, track.halfWidth + 0.15 - abs(car.lateral))
        let target = rail + outward * min(1, max(0, lean) * 2) * (0.012 + 0.16 * min(1, gap))
        car.tailLoose = false
        car.powerSlide = false
        car.swingRate = 0
        let wanted = min(3.4, max(-3.4, raceAngle(target - car.heading) * 9))
        car.yawRate += (wanted - car.yawRate) * eased(dt, 26)
        car.cornerLoad = min(0.6, abs(lean))
        car.heading = raceAngle(car.heading + car.yawRate * dt)
        return raceAngle(travel + raceAngle(rail + outward * min(0.03, nose) - travel) * eased(dt, 17))
    }

    private func turn(_ car: inout RaceCar, input: RaceInput, handbrake: Bool, speed: Double, travel: Double, slip: Double, dt: Double) -> Double {
        let steer = car.steering
        let bite = steer < 0 ? -(1 - pow(1 + steer, 2.2)) : 1 - pow(1 - steer, 2.2)
        if car.tailLoose {
            let lateral = car.lateralGrip * (0.42 * bite + 0.72 * tanh(4.5 * slip))
            let turn = lateral / max(13, speed)
            car.cornerLoad = min(1.3, abs(turn) * speed / car.lateralGrip)
            let pace = min(1, max(0, (speed - 8) / 12))
            let full = Self.driftAngle * steer * (1.28 - 0.28 * abs(steer)) * (0.62 + 0.38 * pace)
            let target = handbrake ? full * (0.72 + 0.28 * input.throttle) : car.powerSlide ? full * (car.flicked ? 0.46 : 0.62) : 0
            let catching = max(0, -steer * slip) * 9
            let response = handbrake ? 4 + 6 * min(1, abs(steer) * 1.6) : car.powerSlide ? 6.5 : 7.5 + catching + input.brake * 4
            let rate = min(Self.driftSwing, max(-Self.driftSwing, (target - slip) * response))
            car.swingRate += (rate - car.swingRate) * eased(dt, 27)
            car.yawRate = turn + car.swingRate
            car.heading = raceAngle(car.heading + car.yawRate * dt)
            return raceAngle(travel + turn * dt)
        }

        let wheel = 0.55 * car.skin.raceSteeringMultiplier
        let braking = sqrt(1 - 0.36 * input.brake * input.brake)
        let geometric = speed / Self.wheelbase * tan(wheel)
        let gripped = car.lateralGrip * braking / max(4, speed)
        let available = geometric * gripped / pow(pow(geometric, 4) + pow(gripped, 4) + 1e-12, 0.25)
        let wanted = bite * available - (abs(slip) > 0.12 ? slip * 2 : 0)
        car.yawRate += (wanted - car.yawRate) * eased(dt, 26)
        car.cornerLoad = speed > 8 ? min(1, abs(car.yawRate) * speed / car.lateralGrip) : 0
        car.swingRate = 0
        car.heading = raceAngle(car.heading + car.yawRate * dt)
        let depth = min(1, max(0, (abs(slip) - 0.12) / 0.25))
        return raceAngle(travel + raceAngle(car.heading - travel) * eased(dt, 17 - 13 * depth))
    }

    private func meetRail(_ car: inout RaceCar, input: RaceInput, backingUp: Bool, dt: Double) -> RaceContact {
        var near = track.nearest(to: car.position, nearAlong: car.lastAlong)
        if abs(near.lateral) > track.halfWidth - 0.4, car.railTime > 0.15 { car.velocity *= exp(-0.24 * dt) }
        car.railTime += dt
        let hugging = input.steering * car.lateral * (simd_dot(car.forward, near.tangent) < 0 ? -1 : 1) > 0.3
            && abs(car.lateral) > track.halfWidth - 1.1 && car.wallGuide == 0
        let road = atan2(near.tangent.x, near.tangent.y)
        let nose = sin(car.heading - road) * (car.lateral < 0 ? -1 : 1)
        if !hugging, nose < 0.1 || car.wallGuide > 0 { car.railHold = max(0, car.railHold - dt) }
        var contact = RaceContact()
        let limit = railLimit(heading: car.heading, road: near.tangent)
        if abs(near.lateral) > limit {
            car.railHold = 0.2
            car.railTime = 0
            let side: Double = near.lateral < 0 ? -1 : 1
            let outward = SIMD2(near.tangent.y, -near.tangent.x) * side
            let way: Double = simd_dot(car.forward, near.tangent) < 0 ? -1 : 1
            let leaning = input.steering * side * way > 0.2
            let closing = simd_dot(car.velocity, outward)
            if closing > 0 {
                let struck = closing > (leaning && car.railTime < 1.5 ? 6 : Self.hitThreshold)
                let counted = struck && !backingUp && car.collisionCooldown <= 0
                let bounce = struck ? (leaning ? 0.12 : 0.36 - min(0.14, closing * 0.007)) : 0
                let tangent = car.velocity - outward * closing
                let pace = simd_length(tangent)
                let friction = counted ? Self.railFriction : Self.railScrape
                let kept = pace > 0 ? 1 - min(1, friction * (1 + bounce) * closing / pace) : 0
                car.velocity = tangent * kept - outward * (closing * bounce)
                if struck, !backingUp {
                    car.clearRotation()
                    car.wallGuide = min(0.42, 0.22 + closing * 0.01)
                }
                if counted {
                    contact.counted = true
                    car.collisionCooldown = 0.8
                    car.impact = min(1, closing / 18)
                    car.shaken = min(1, max(0, closing - 6) * 0.05)
                    car.integrity = max(0, car.integrity - min(0.18, max(0.004, (closing - 3) * 0.0075)) * car.skin.raceDurability * car.tuning.damage * wallDamage * (0.6 + 0.4 * car.integrity))
                }
            }
            if near.distance > 0.01 {
                car.position = near.position + (car.position - near.position) * (limit / near.distance)
            }
            near = track.nearest(to: car.position, nearAlong: car.lastAlong)
        }
        contact.touching = car.railTime < 0.25
        car.touchingWall = contact.touching
        car.settle(at: near, lapLength: track.length)
        return contact
    }

    func railLimit(heading: Double, road: SIMD2<Double>) -> Double {
        let angle = heading - atan2(road.x, road.y)
        return track.halfWidth + 1.45 - 1.3 * abs(cos(angle)) - 2.5 * abs(sin(angle))
    }

    func collide(_ first: inout RaceCar, _ second: inout RaceCar) -> Double? {
        let delta = first.position - second.position
        guard simd_length_squared(delta) < 36 else { return nil }
        var smallest = Double.greatestFiniteMagnitude
        var normal = first.forward
        func separated(_ axis: SIMD2<Double>) -> Bool {
            let reach = simd_dot(delta, axis)
            let overlap = bodyRadius(first, onto: axis) + bodyRadius(second, onto: axis) - abs(reach)
            guard overlap > 0 else { return true }
            if overlap < smallest {
                smallest = overlap
                normal = reach >= 0 ? axis : -axis
            }
            return false
        }
        let ahead = first.forward, behind = second.forward
        if separated(ahead) || separated(SIMD2(ahead.y, -ahead.x)) || separated(behind) || separated(SIMD2(behind.y, -behind.x)) { return nil }
        let push = normal * ((smallest + 0.02) * 0.5)
        first.position += push
        second.position -= push
        let closing = -simd_dot(first.velocity - second.velocity, normal)
        if closing > 0 {
            let impulse = normal * (closing * 0.6)
            first.velocity += impulse
            second.velocity -= impulse
        }
        contain(&first)
        contain(&second)
        return max(0, closing)
    }

    private func bodyRadius(_ car: RaceCar, onto axis: SIMD2<Double>) -> Double {
        2.5 * abs(simd_dot(car.forward, axis)) + 1.3 * abs(simd_dot(SIMD2(car.forward.y, -car.forward.x), axis))
    }

    private func contain(_ car: inout RaceCar) {
        var near = track.nearest(to: car.position, nearAlong: car.lastAlong)
        let limit = railLimit(heading: car.heading, road: near.tangent)
        if abs(near.lateral) > limit, near.distance > 0.01 {
            car.position = near.position + (car.position - near.position) * (limit / near.distance)
            near = track.nearest(to: car.position, nearAlong: car.lastAlong)
        }
        car.settle(at: near, lapLength: track.length)
    }
}
