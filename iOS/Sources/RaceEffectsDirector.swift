import Combine
import RealityKit
import UIKit
import simd

@MainActor final class RaceEffects {
    let root = Entity()
    var reduceMotion = false

    private struct CarState {
        var smokeDebt = SIMD2<Float>(repeating: 0)
        var dustDebt: Float = 0
        var vaporDebt: Float = 0
        var splashDebt: Float = 0
        var scrapeDebt: Float = 0
        var contacts: [SIMD3<Float>]?
        var sliding = false
        var boost: Float = 0
        var surge: Float = 0
        var boosting = false
        var hard = false
        var pops = 0
        var popTimer: Float = 0
        var cooldown = 0.0
        var speed = 0.0
        var contactCount = 0
        var beam: SIMD3<Float>?
    }

    private let camera: PerspectiveCamera
    private var cars: [CarState]
    private var dice = RaceEffectDice()
    private var clock = 0.0
    private var heartbeat: (any Cancellable)?
    private var smoke: RacePuffField?
    private var dust: RacePuffField?
    private var skids: RaceSkidRibbons?
    private var glow: RaceGlowField?
    private var detail: RaceDetailField?
    private var wind = SIMD3<Float>(0.9, 0, 0.5)
    private var night = false
    private var wet: Float = 0
    private var dusty: Float = 0
    private var streakDebt: Float = 0
    private var headlight: SpotLight?
    private var screen = RaceSmokeScreen()
    private var shells = [RaceVehicleModel.Shell]()
    private(set) var beamLight: Float = 0
    private var warmUp = 8

    var activeSmoke: Int { smoke?.liveCount ?? 0 }
    var smokePuffs: [RacePuff] { smoke?.puffs.filter(\.alive) ?? [] }
    var dustPuffs: [RacePuff] { dust?.puffs.filter(\.alive) ?? [] }
    var glowSprites: Int { glow?.batch.quadCount ?? 0 }
    var liveSparks: Int { glow?.sparks.filter { $0.age < $0.life }.count ?? 0 }
    func skidNodes(car: Int, side: Int) -> [RaceSkidRibbons.Node] { skids?.nodes(ribbon: car * 2 + side) ?? [] }

    init(camera: PerspectiveCamera, space: Entity, carCount: Int) {
        self.camera = camera
        root.name = "effects"
        cars = Array(repeating: CarState(), count: carCount)
    }

    func reset() {
        for index in cars.indices { cars[index] = CarState() }
        smoke?.clear()
        dust?.clear()
        glow?.clear()
        skids?.clear()
        detail?.clear()
    }

    static func surfaceLift(lateral: Double, halfWidth: Double) -> Float { abs(lateral) > halfWidth - 0.06 ? 0.060 : 0.037 }

    private func prepare(_ track: RaceTrack, vehicles: [RaceVehicleModel]) {
        guard smoke == nil else { return }
        let atmosphere = RaceAtmosphere.make(for: track)
        night = atmosphere.night
        wet = max(atmosphere.wetness, RaceRoadStyle.make(for: track).wetness)
        dusty = track.theme == .desert && track.id != RaceTrack.arena.id ? 1 : 0
        smoke = try? RacePuffField(name: "tire.smoke", capacity: 280, tint: Self.smokeTint(atmosphere), order: 4)
        dust = try? RacePuffField(name: "road.dust", capacity: 240, tint: wet > 0.2 ? Self.mistTint(atmosphere) : Self.dustTint(track, atmosphere), order: 3)
        skids = try? RaceSkidRibbons(cars: cars.count)
        glow = try? RaceGlowField(camera: camera, night: night)
        detail = try? RaceDetailField(tint: Self.smokeTint(atmosphere))
        if night {
            let lamp = SpotLight()
            lamp.light.color = UIColor(red: 0.86, green: 0.93, blue: 1, alpha: 1)
            lamp.light.intensity = 70_000
            lamp.light.innerAngleInDegrees = 16
            lamp.light.outerAngleInDegrees = 40
            lamp.light.attenuationRadius = 46
            root.addChild(lamp)
            headlight = lamp
        }
        vehicles.dropFirst().forEach { $0.warmVeil() }
        if let lamp = RaceRenderLights.reflections(for: atmosphere) {
            root.addChild(lamp)
            vehicles.forEach { RaceRenderLights.reflect(lamp, on: $0.entity) }
        }
        for entity in [glow?.beams?.entity, skids?.batch.entity, detail?.batch.entity, dust?.batch.entity, smoke?.batch.entity, glow?.batch.entity] {
            if let entity { root.addChild(entity) }
        }
    }

    private static func linear(_ color: UIColor) -> SIMD3<Float> {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return SIMD3(Float(red), Float(green), Float(blue))
    }

    private static func tint(_ value: SIMD3<Float>) -> UIColor {
        let clamped = simd_clamp(value, SIMD3(repeating: 0), SIMD3(repeating: 1))
        return UIColor(red: CGFloat(clamped.x), green: CGFloat(clamped.y), blue: CGFloat(clamped.z), alpha: 1)
    }

    static func smokeTint(_ atmosphere: RaceAtmosphere) -> UIColor {
        if atmosphere.night { return nightTint(atmosphere, level: 0.52) }
        let sun = linear(atmosphere.sunColor)
        let haze = simd_mix(atmosphere.fog.color, SIMD3(repeating: 0.78), SIMD3(repeating: 0.5))
        let light = sun * 0.50 + haze * 0.55
        let grey = SIMD3<Float>(repeating: simd_dot(light, [0.30, 0.59, 0.11]))
        return tint(simd_mix(grey, light, SIMD3(repeating: 0.45)))
    }

    static func dustTint(_ track: RaceTrack, _ atmosphere: RaceAtmosphere) -> UIColor {
        let sunlight = simd_mix(SIMD3(repeating: 1), linear(atmosphere.sunColor), SIMD3(repeating: 0.6))
        let earth = track.theme == .desert ? SIMD3<Float>(0.60, 0.42, 0.27) : RaceRoadStyle.make(for: track).dust * 2.1
        return RaceSurfaces.ui(simd_min(earth * sunlight, SIMD3(repeating: 0.8)))
    }

    static func mistTint(_ atmosphere: RaceAtmosphere) -> UIColor {
        atmosphere.night ? nightTint(atmosphere, level: 0.74) : tint([0.78, 0.81, 0.85])
    }

    private static func nightTint(_ atmosphere: RaceAtmosphere, level: Float) -> UIColor {
        let glow = atmosphere.fog.color + atmosphere.fog.sunColor
        let hue = glow / max(0.001, simd_dot(glow, [0.30, 0.59, 0.11]))
        return tint(simd_mix(SIMD3(repeating: 1), hue, SIMD3(repeating: 0.22)) * level)
    }

    func update(_ race: RaceSimulation, field: [RaceCar], vehicles: [RaceVehicleModel], dt: Double) {
        prepare(race.track, vehicles: vehicles)
        guard let smoke, let dust, let skids, let glow, let detail else {
            for index in race.opponents.indices where index + 1 < vehicles.count {
                vehicles[index + 1].show(race.rivalVisibility(at: index))
            }
            return
        }
        clock += dt
        if dt > 0, warmUp > 0 { warmUp -= 1 }
        if heartbeat == nil, let scene = root.scene {
            let batches = [glow.beams, skids.batch, detail.batch, dust.batch, smoke.batch, glow.batch].compactMap { $0 }
            batches.forEach { $0.followsScene = true }
            heartbeat = scene.subscribe(to: SceneEvents.Update.self) { _ in batches.forEach { $0.upload() } }
            vehicles.forEach { $0.tailLampsOn = night }
        }
        let step = Float(min(dt, 0.05))
        let view = RaceEffectView(camera: camera)
        let live = race.phase == .racing && dt > 0
        glow.begin(view)
        beamLight = 0
        detail.begin(view)
        smoke.step(step, wind: wind)
        dust.step(step, wind: wind)
        for (index, car) in field.enumerated() where index < vehicles.count && index < cars.count {
            if index > 0, index <= race.opponents.count {
                let visibility = race.rivalVisibility(at: index - 1)
                if visibility < 1 {
                    vehicles[index].show(visibility)
                    if cars[index].sliding {
                        for wheel in 0..<2 { skids.lift(index * 2 + wheel, clock: clock) }
                        cars[index].sliding = false
                    }
                    cars[index].contacts = nil
                    continue
                }
            }
            drive(index, car: car, vehicle: vehicles[index], race: race, view: view, live: live, step: step)
        }
        glow.stepSparks(step)
        detail.step(step)
        if let car = field.first {
            let fraction = Float(car.speed / max(1, car.maximumSpeed))
            let strength = live && !reduceMotion ? min(1, max(0, (fraction - 0.62) * 0.8) + cars[0].boost * 0.30) * (night ? 0.20 : 0.34) : 0
            streakDebt += step * (14 + 40 * cars[0].boost)
            let spawn = streakDebt > 1
            if spawn { streakDebt = 0 }
            glow.stepStreaks(step, travel: flat(car.velocity), strength: strength, dice: &dice, spawn: spawn)
        }
        skids.update(clock: clock)
        detail.finish()
        screen.begin()
        shells.removeAll(keepingCapacity: true)
        for (index, vehicle) in vehicles.enumerated() where index < cars.count && vehicle.entity.isEnabled { shelter(vehicle, view: view) }
        smoke.draw(view, screen: &screen)
        dust.draw(view, screen: &screen, shells: shells)
        glow.finish()
    }

    private func shelter(_ vehicle: RaceVehicleModel, view: RaceEffectView) {
        let body = vehicle.bodyMatrix(), size = vehicle.size
        let distance = simd_length(simd_make_float3(body.columns.3) - view.eye)
        guard distance < 30 else { return }
        shells.append(vehicle.shell)
        for z: Float in [-0.40, 0, 0.36] {
            for (x, y): (Float, Float) in [(-0.36, 0.34), (0.36, 0.34), (0, 0.55), (-0.22, 0.86), (0.22, 0.86)] {
                screen.cover(simd_make_float3(body * SIMD4<Float>(size.x * x, size.y * (abs(z) > 0.1 ? min(y, 0.62) : y), size.z * z, 1)), in: view)
            }
        }
    }

    private func drive(_ index: Int, car: RaceCar, vehicle: RaceVehicleModel, race: RaceSimulation, view: RaceEffectView, live: Bool, step: Float) {
        guard let smoke, let dust, let skids, let glow, let detail else { return }
        let rival = index > 0
        let road = race.track.sample(at: car.lastAlong)
        let place = vehicle.entity.transformMatrix(relativeTo: nil)
        let origin = simd_make_float3(place.columns.3)
        let distance = simd_length(origin - view.eye)
        let ahead = simd_dot(origin - view.eye, view.forward)
        let up = simd_normalize(simd_make_float3(place.columns.1))
        let nose = simd_normalize(simd_make_float3(place.columns.2))
        let side = simd_normalize(simd_make_float3(place.columns.0))
        let speed = Float(car.speed)
        let velocity = flat(car.velocity, height: Float(simd_dot(car.velocity, road.forward) * road.grade))
        let lift = Self.surfaceLift(lateral: car.lateral, halfWidth: race.track.halfWidth)
        func ground(_ point: SIMD3<Float>) -> Float {
            let along = simd_dot(SIMD2(Double(point.x), Double(point.z)) - car.position, road.forward)
            return Float(road.height + along * road.grade)
        }
        let contacts = vehicle.tyreContacts.map { local -> SIMD3<Float> in
            let world = place * SIMD4<Float>(local, 1)
            return [world.x, ground(simd_make_float3(world)) + lift, world.z]
        }
        guard contacts.count == 4 else { return }

        let fromSlip = min(1, max(0, (abs(car.slip) - 0.09) * 3.0)) * min(1, car.speed / 12)
        let launch = live && car.speed < 9 && car.speed > 0.6 && car.velocity.x * car.forward.x + car.velocity.y * car.forward.y > 0 && race.elapsed < 1.1 ? 0.26 : 0
        let strength = Float(max(car.tireSlipIntensity, fromSlip, launch))
        let sliding = live && strength > 0.07
        for wheel in 0..<2 {
            let ribbon = index * 2 + wheel
            if sliding {
                let contact = contacts[2 + wheel]
                skids.mark(ribbon, at: contact, up: up, width: vehicle.tyreWidth * (0.86 + 0.5 * Float(abs(sin(car.slip)))),
                           strength: min(1, 0.22 + strength * 0.66), clock: clock)
            } else if cars[index].sliding { skids.lift(ribbon, clock: clock) }
        }
        if live, distance < (rival ? 70 : 40), ahead > -4 {
            let previous = cars[index].contacts ?? contacts
            if sliding, wet > 0.2 {
                splash(index, strength: strength, speed: speed, previous: previous, contacts: contacts, velocity: velocity, nose: nose, side: side, dust: dust, glow: glow, step: step)
            }
            if sliding {
                let rush = min(1, speed / 38)
                let rate: Float = (rival ? 15 : (reduceMotion ? 26 : 42)) * (0.45 + 0.55 * strength) * (1 + 0.8 * rush) * (wet > 0.2 ? 0.30 : 1)
                for wheel in 0..<2 {
                    cars[index].smokeDebt[wheel] += rate * step
                    let births = Int(cars[index].smokeDebt[wheel])
                    guard births > 0 else { continue }
                    cars[index].smokeDebt[wheel] -= Float(births)
                    for birth in 0..<min(4, births) {
                        let share = (Float(birth) + dice.unit()) / Float(births)
                        let from = simd_mix(previous[2 + wheel], contacts[2 + wheel], SIMD3(repeating: share))
                        let away = side * (wheel == 0 ? 1 : -1) * (vehicle.tyreContacts[2].x < 0 ? -1 : 1)
                        var puff = RacePuff()
                        puff.position = from + SIMD3(dice.signed() * 0.10, 0.10 + dice.unit() * 0.08, dice.signed() * 0.10) - nose * 0.12
                        puff.ground = from.y
                        puff.velocity = velocity * (0.50 + 0.17 * rush + 0.29 * dice.unit()) - nose * (0.6 + 1.6 * strength) * dice.unit()
                            + away * (0.30 + 1.3 * strength) * dice.unit() + SIMD3(dice.signed() * 0.4, 0.55 + 1.05 * dice.unit(), dice.signed() * 0.4)
                        puff.life = (rival ? 1.25 : 1.80) * (0.70 + 0.6 * dice.unit()) * (0.7 + 0.3 * strength)
                        puff.size = 0.62 + 0.30 * dice.unit()
                        puff.growth = (0.95 + 0.95 * dice.unit()) * (0.70 + 0.60 * strength)
                        puff.density = (0.50 + 0.50 * strength) * (0.75 + 0.25 * dice.unit()) * (wet > 0.2 ? 0.45 : 1)
                        puff.turn = dice.signed() * 0.7
                        puff.spin = dice.signed() * 0.8
                        puff.lift = 0.22 + 0.25 * dice.unit()
                        puff.shape = Int(dice.unit() * 3.99)
                        puff.mirrored = dice.unit() > 0.5
                        smoke.emit(puff)
                    }
                }
            }
            kick(index, car: car, race: race, contacts: contacts, velocity: velocity, nose: nose, side: side, speed: speed, dust: dust, step: step)
            idle(index, car: car, vehicle: vehicle, nose: nose, smoke: smoke, velocity: velocity, speed: speed, step: step)
        } else if race.phase == .countdown, step > 0 {
            idle(index, car: car, vehicle: vehicle, nose: nose, smoke: smoke, velocity: velocity, speed: 0, step: step)
        }
        if rival, step > 0, warmUp == 0 {
            if race.phase == .finished {
                vehicle.makeRoom(for: view.eye, closing: simd_dot(velocity - flat(race.player.velocity), simd_normalize(view.eye - origin)), dt: step)
            } else if race.shelter > 0 {
                vehicle.makeRoom(for: flat(race.player.position, height: origin.y), closing: simd_length(velocity - flat(race.player.velocity)), dt: step)
            } else { vehicle.veil(from: live ? view.eye : [0, 1_000, 0]) }
        }
        cars[index].sliding = sliding
        cars[index].contacts = contacts

        nitro(index, car: car, vehicle: vehicle, view: view, glow: glow, smoke: smoke, live: live, velocity: velocity, ground: ground, step: step, distance: distance)
        if live { impacts(index, car: car, race: race, road: road, origin: origin, nose: nose, side: side, velocity: velocity, glow: glow, detail: detail, ground: ground, step: step) }
        let beam = cars[index].beam ?? nose
        cars[index].beam = rival ? beam + (nose - beam) * (1 - exp(-step * 6)) : nose
        if night { headlights(index, car: car, vehicle: vehicle, track: race.track, share: Self.beamShare(ahead: ahead, distance: distance), glow: glow) }
        guard ahead > -3, distance < 90 else { return }
        lamps(index, car: car, vehicle: vehicle, race: race, view: view, glow: glow, distance: distance, nose: nose)
        guard distance < 34 else { return }
        wheels(vehicle, speed: speed, view: view, glow: glow, detail: detail)
    }

    private func splash(_ index: Int, strength: Float, speed: Float, previous: [SIMD3<Float>], contacts: [SIMD3<Float>], velocity: SIMD3<Float>,
                        nose: SIMD3<Float>, side: SIMD3<Float>, dust: RacePuffField, glow: RaceGlowField, step: Float) {
        let rush = min(1, speed / 30)
        cars[index].splashDebt += step * (index > 0 ? 34 : reduceMotion ? 60 : 136) * (0.4 + 0.6 * strength) * (0.4 + 0.6 * rush)
        while cars[index].splashDebt > 1 {
            cars[index].splashDebt -= 1
            let wheel = 2 + Int(dice.unit() * 1.99)
            let outward = side * (simd_dot(contacts[wheel] - (contacts[2] + contacts[3]) * 0.5, side) < 0 ? -1 : 1)
            let from = simd_mix(previous[wheel], contacts[wheel], SIMD3(repeating: dice.unit()))
            var puff = RacePuff()
            puff.position = from + side * dice.signed() * 0.13 + SIMD3(0, 0.07, 0) - nose * 0.16
            puff.ground = from.y
            puff.velocity = velocity * dice.range(0.52, 0.86) - nose * dice.range(0.4, 2.6) * strength + outward * dice.range(-0.2, 2.6) * (0.4 + 0.6 * strength)
                + SIMD3(dice.signed() * 0.4, dice.range(0.5, 1.5 + 1.1 * rush), dice.signed() * 0.4)
            puff.life = dice.range(0.42, 0.95)
            puff.size = dice.range(0.30, 0.60)
            puff.growth = dice.range(0.60, 1.40)
            puff.density = dice.range(0.42, 0.80) * (0.55 + 0.45 * strength)
            puff.turn = dice.signed() * 3
            puff.spin = dice.signed() * 1.2
            puff.lift = -2.0
            puff.shape = Int(dice.unit() * 3.99)
            puff.mirrored = dice.unit() > 0.5
            dust.emit(puff)
            guard index == 0, dice.unit() > 0.55 else { continue }
            glow.emit(.init(position: from + SIMD3(0, 0.06, 0), velocity: velocity * dice.range(0.35, 0.8) + outward * dice.range(0.4, 3.4) + SIMD3(dice.signed(), dice.range(1.2, 3.6), dice.signed()),
                            ground: from.y, life: dice.range(0.20, 0.42), width: dice.range(0.012, 0.022), heat: 0.32, sprite: .wind))
        }
    }

    private func kick(_ index: Int, car: RaceCar, race: RaceSimulation, contacts: [SIMD3<Float>], velocity: SIMD3<Float>, nose: SIMD3<Float>,
                      side: SIMD3<Float>, speed: Float, dust: RacePuffField, step: Float) {
        guard speed > 6 else { return }
        let edge = race.track.halfWidth
        let rough = abs(car.lateral) > edge - 0.9
        let pace = min(1, speed / 34)
        let slide = Float(min(1, abs(car.slip) / 0.5))
        let amount: Float
        if wet > 0.2 { amount = wet * pace * 1.5 }
        else { amount = (rough ? 0.9 : 0) + dusty * (0.55 * pace * pace + 0.65 * slide) }
        guard amount > 0.05 else { return }
        let mist = wet > 0.2
        let verge = flat(race.track.sample(at: car.lastAlong).right) * (car.lateral < 0 ? -1 : 1)
        let outer = mist || dusty > 0 ? nil : simd_dot(contacts[2] - contacts[3], verge) > 0 ? 2 : 3
        cars[index].dustDebt += step * amount * (index > 0 ? (mist ? 16 : 26) : (mist ? 46 : 100))
        while cars[index].dustDebt > 1 {
            cars[index].dustDebt -= 1
            let wheel = outer ?? 2 + Int(dice.unit() * 1.99)
            let outward = side * (simd_dot(contacts[wheel] - (contacts[2] + contacts[3]) * 0.5, side) < 0 ? -1 : 1)
            var puff = RacePuff()
            puff.position = contacts[wheel] + outward * dice.range(0.10, 0.34) + SIMD3(0, 0.10, 0) - nose * dice.range(0, 0.3) - velocity * step * dice.unit()
            puff.ground = contacts[wheel].y
            puff.velocity = velocity * dice.range(0.62, 0.80) + outward * dice.range(0.5, 2.2) + SIMD3(dice.signed() * 0.4, dice.range(0.3, mist ? 1.9 : 1.1), dice.signed() * 0.4)
            puff.life = mist ? 0.40 + 0.35 * dice.unit() : 0.9 + 0.8 * dice.unit()
            puff.size = mist ? 0.32 + 0.2 * dice.unit() : 0.5 + 0.35 * dice.unit()
            puff.growth = mist ? 0.5 + 0.4 * dice.unit() : 1.0 + 1.2 * dice.unit()
            puff.density = (mist ? 0.32 : 0.36) * min(1, 0.45 + amount)
            puff.turn = dice.signed() * 2
            puff.spin = dice.signed()
            puff.lift = mist ? -1.4 : 0.05
            puff.shape = Int(dice.unit() * 3.99)
            puff.mirrored = dice.unit() > 0.5
            dust.emit(puff)
        }
    }

    private func idle(_ index: Int, car: RaceCar, vehicle: RaceVehicleModel, nose: SIMD3<Float>, smoke: RacePuffField, velocity: SIMD3<Float>, speed: Float, step: Float) {
        guard speed < 5 else { return }
        cars[index].vaporDebt += step * (index > 0 ? 3 : 7)
        guard cars[index].vaporDebt > 1 else { return }
        cars[index].vaporDebt = 0
        let outlets = vehicle.exhaustPoints()
        guard !outlets.isEmpty else { return }
        let outlet = outlets[Int(dice.unit() * (Float(outlets.count) - 0.01))]
        var puff = RacePuff()
        puff.position = outlet
        puff.ground = outlet.y - 0.4
        puff.velocity = velocity * 0.4 - nose * (0.7 + 0.5 * dice.unit()) + SIMD3(dice.signed() * 0.1, 0.12, dice.signed() * 0.1)
        puff.life = 0.9 + 0.5 * dice.unit()
        puff.size = 0.14
        puff.growth = 0.26 + 0.16 * dice.unit()
        puff.density = 0.15
        puff.turn = dice.signed() * 3
        puff.spin = dice.signed()
        puff.lift = 0.35
        puff.shape = Int(dice.unit() * 3.99)
        smoke.emit(puff)
    }

    private func nitro(_ index: Int, car: RaceCar, vehicle: RaceVehicleModel, view: RaceEffectView, glow: RaceGlowField, smoke: RacePuffField,
                       live: Bool, velocity: SIMD3<Float>, ground: (SIMD3<Float>) -> Float, step: Float, distance: Float) {
        let boosting = live && car.boosting
        let ignited = boosting && !cars[index].boosting
        let released = live && cars[index].boosting && !car.boosting
        cars[index].boosting = car.boosting
        cars[index].boost += ((boosting ? 1 : 0) - cars[index].boost) * (1 - exp(-step * (boosting ? 16 : 11)))
        if ignited { cars[index].surge = 1 }
        cars[index].surge *= exp(-step * 4.6)
        let hard = live && car.speed > car.maximumSpeed * 0.55 && vehicle.stopping
        if released { cars[index].pops = 3; cars[index].popTimer = 0.04 }
        else if hard, !cars[index].hard, cars[index].pops == 0 { cars[index].pops = 2; cars[index].popTimer = 0.03 }
        cars[index].hard = hard
        guard distance < 90 else { cars[index].pops = 0; return }
        let power = cars[index].boost
        guard power > 0.03 || cars[index].pops > 0 || ignited else { return }
        let outlets = vehicle.exhaustPoints()
        guard !outlets.isEmpty else { return }
        let aim = vehicle.exhaustDirection()
        let lift = 0.6 * min(1, max(0, simd_dot(aim, simd_normalize(view.eye - outlets[0])) * 1.6))
        let scale: Float = index > 0 ? 0.82 : 1
        let crowd: Float = outlets.count > 2 ? 0.80 : 1
        if ignited {
            for outlet in outlets {
                glow.emit(.init(position: outlet + aim * 0.22, velocity: velocity, life: 0.22, size: 1.15 * scale, power: 0.8, turn: dice.signed() * 3, lift: lift, sprite: .ignition))
                for _ in 0..<(index > 0 ? 2 : 6) {
                    glow.emit(.init(position: outlet, velocity: velocity + aim * dice.range(4, 11) + SIMD3(dice.signed() * 2.2, dice.range(-0.4, 2.2), dice.signed() * 2.2),
                                    ground: ground(outlet), life: dice.range(0.16, 0.36), width: 0.030, heat: 0.9))
                }
            }
        }
        if cars[index].pops > 0 {
            cars[index].popTimer -= step
            if cars[index].popTimer <= 0 {
                cars[index].pops -= 1
                cars[index].popTimer = dice.range(0.06, 0.15)
                let outlet = outlets[Int(dice.unit() * (Float(outlets.count) - 0.01))]
                glow.emit(.init(position: outlet + aim * 0.20, velocity: velocity, life: 0.13, size: dice.range(0.7, 1.15) * scale, power: 1, turn: dice.signed() * 3, lift: lift, sprite: .flash))
                glow.emit(.init(position: outlet + aim * 0.05, velocity: velocity, life: 0.10, size: 0.5 * scale, power: 1, turn: 0, sprite: .core))
                for _ in 0..<4 {
                    glow.emit(.init(position: outlet, velocity: velocity + aim * dice.range(3, 8) + SIMD3(dice.signed() * 1.6, dice.range(0, 2), dice.signed() * 1.6),
                                    ground: ground(outlet), life: dice.range(0.14, 0.30), width: 0.026, heat: 0.8))
                }
                var puff = RacePuff()
                puff.position = outlet + aim * 0.3
                puff.ground = outlet.y - 0.3
                puff.velocity = velocity * 0.7
                puff.life = 0.55
                puff.size = 0.24
                puff.growth = 0.34
                puff.density = 0.30
                puff.shape = Int(dice.unit() * 3.99)
                puff.turn = dice.signed() * 3
                smoke.emit(puff)
            }
        }
        guard power > 0.03 else { return }
        let beat = reduceMotion ? 1 : 0.90 + 0.10 * Float(sin(clock * 53))
        let middle = outlets.reduce(SIMD3<Float>(repeating: 0), +) / Float(outlets.count)
        let base = middle + aim * 0.62
        let right = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), aim))
        let floor = SIMD3(base.x, ground(base) + 0.075, base.z)
        let level = SIMD3(aim.x, 0, aim.z)
        glow.plate(.blue, at: floor, right: right * 1.35, up: level * 1.60, power: (night ? 0.42 : 0.26) * power * beat)
        glow.plate(.warm, at: floor + level * 1.1, right: right * 1.0, up: level * 1.0, power: 0.10 * power * beat)
        for outlet in outlets { glow.halo(.warm, at: outlet - aim * 0.03 + SIMD3(0, 0.05, 0), size: 0.62 * scale, power: 0.24 * power * beat, lift: lift) }
        for (slot, outlet) in outlets.enumerated() {
            glow.jet(at: outlet, direction: aim, power: power, surge: cars[index].surge, clock: Float(clock.truncatingRemainder(dividingBy: 1000)),
                     phase: Float(slot) * 2.1 + Float(index) * 5, scale: scale * crowd, lift: lift, calm: reduceMotion)
        }
    }

    private func impacts(_ index: Int, car: RaceCar, race: RaceSimulation, road: RaceTrack.Sample, origin: SIMD3<Float>, nose: SIMD3<Float>, side: SIMD3<Float>,
                         velocity: SIMD3<Float>, glow: RaceGlowField, detail: RaceDetailField, ground: (SIMD3<Float>) -> Float, step: Float) {
        let fresh = car.collisionCooldown > cars[index].cooldown + 0.4
        let lost = Float(max(0, cars[index].speed - car.speed))
        cars[index].cooldown = car.collisionCooldown
        cars[index].speed = car.speed
        let across = flat(road.right) * (car.lateral < 0 ? -1 : 1)
        let flank = side * (simd_dot(side, across) < 0 ? -1 : 1)
        let front = nose * (simd_dot(nose, across) < 0 ? -1 : 1)
        let corner = origin + flank * 0.98 + front * 2.05 * (abs(simd_dot(nose, across)) > 0.06 ? 1 : 0.4)
        let scraping = index == 0 ? race.touchingWall && car.speed > 4 : car.collisionCooldown > 0.62 && car.speed > 4
        if fresh || (index == 0 && race.playerContactCount > cars[0].contactCount) {
            var spot = corner
            if !fresh {
                let rival = race.opponents.min { simd_distance_squared($0.position, car.position) < simd_distance_squared($1.position, car.position) }
                if let rival { spot = (origin + flat(rival.position, height: origin.y)) * 0.5 }
            }
            let force = min(1, 0.35 + lost / 18)
            burst(at: spot + SIMD3(0, 0.55, 0), away: fresh ? -across : .zero, velocity: velocity, count: Int(8 + 30 * force * force), force: force, ground: ground(spot),
                  glow: glow, detail: detail, chips: fresh ? Int(2 + 14 * force * force) : 2)
            glow.emit(.init(position: spot + SIMD3(dice.signed() * 0.2, 0.55 + dice.unit() * 0.3 * force, dice.signed() * 0.2), velocity: velocity * 0.8,
                            life: 0.06 + 0.05 * force, size: 0.45 + 0.75 * force, power: 0.55 + 0.35 * force, turn: dice.signed() * 3, sprite: .flash))
            if fresh { for _ in 0..<Int(3 + 9 * force) { cloud(at: spot, away: -across, velocity: velocity, force: force) } }
        }
        if index == 0 { cars[0].contactCount = race.playerContactCount }
        guard scraping else { cars[index].scrapeDebt = 0; return }
        cars[index].scrapeDebt += step * min(90, 24 + Float(car.speed) * 2.4) * (index > 0 ? 0.4 : 1)
        while cars[index].scrapeDebt > 1 {
            cars[index].scrapeDebt -= 1
            let spot = corner + SIMD3(0, dice.range(0.45, 0.78), 0) + nose * dice.range(-0.5, 0.2)
            glow.emit(.init(position: spot, velocity: velocity * dice.range(0.25, 0.85) - across * dice.range(0.4, 3.0) + SIMD3(dice.signed(), dice.range(0.2, 3.4), dice.signed()),
                            ground: ground(spot), life: dice.range(0.22, 0.62), width: dice.range(0.016, 0.030), heat: dice.range(0.6, 1)))
        }
    }

    private func burst(at spot: SIMD3<Float>, away: SIMD3<Float>, velocity: SIMD3<Float>, count: Int, force: Float, ground: Float,
                       glow: RaceGlowField, detail: RaceDetailField, chips: Int) {
        for _ in 0..<count {
            let spray = SIMD3(dice.signed(), dice.range(0.15, 1.25), dice.signed()) * (2.8 + 6.0 * force)
            glow.emit(.init(position: spot, velocity: velocity * dice.range(0.3, 0.9) + away * dice.range(1, 5) + spray, ground: ground,
                            life: dice.range(0.30, 0.75 + 0.55 * force), width: dice.range(0.018, 0.034 + 0.014 * force) * (night ? 1 : 1.8), heat: 1))
        }
        for _ in 0..<chips {
            detail.emit(.init(position: spot, velocity: velocity * dice.range(0.35, 0.8) + away * dice.range(0.5, 3) + SIMD3(dice.signed() * 2.6, dice.range(1.6, 3.4 + 3.6 * force), dice.signed() * 2.6),
                              ground: ground, life: dice.range(0.9, 1.7), size: dice.range(0.035, 0.10), turn: dice.signed() * 3, spin: dice.signed() * 16, shape: Int(dice.unit() * 3.99)))
        }
    }

    private func cloud(at spot: SIMD3<Float>, away: SIMD3<Float>, velocity: SIMD3<Float>, force: Float) {
        var puff = RacePuff()
        puff.position = spot + SIMD3(dice.signed() * 0.6, 0.35 + dice.unit() * 0.5, dice.signed() * 0.6)
        puff.ground = spot.y
        puff.velocity = velocity * 0.4 + away * dice.range(0.4, 2.2) + SIMD3(dice.signed() * 1.6, dice.range(0.8, 1.4 + 2.2 * force), dice.signed() * 1.6)
        puff.life = dice.range(0.7, 1.4)
        puff.size = dice.range(0.45, 0.8)
        puff.growth = dice.range(0.6, 0.9 + 0.7 * force)
        puff.density = 0.30 + 0.34 * force
        puff.turn = dice.signed() * 3
        puff.spin = dice.signed()
        puff.lift = 0.1
        puff.shape = Int(dice.unit() * 3.99)
        puff.mirrored = dice.unit() > 0.5
        smoke?.emit(puff)
    }

    private func lamps(_ index: Int, car: RaceCar, vehicle: RaceVehicleModel, race: RaceSimulation, view: RaceEffectView, glow: RaceGlowField, distance: Float, nose: SIMD3<Float>) {
        let body = vehicle.bodyMatrix()
        func world(_ point: SIMD3<Float>) -> SIMD3<Float> { simd_make_float3(body * SIMD4<Float>(point, 1)) }
        let fade = min(1, max(0, (90 - distance) / 40))
        let sideways = simd_normalize(simd_make_float3(body.columns.0)), upward = simd_normalize(simd_make_float3(body.columns.1))
        func shine(_ lamps: [RaceVehicleModel.Lamp], _ sprite: RaceGlowField.Sprite, size: Float, power: Float) {
            guard power > 0 else { return }
            let share = min(1, sqrt(4 / Float(max(1, lamps.count)))) * vehicle.shown
            for lamp in lamps {
                let place = world(lamp.center), aim = simd_normalize(simd_make_float3(body * SIMD4<Float>(lamp.facing, 0)))
                let sight = simd_normalize(view.eye - place)
                let seen = min(1, max(0, simd_dot(aim, sight) * 1.6))
                let half = lamp.half * 1.25 + SIMD2(repeating: size * 0.5)
                glow.plate(sprite, at: place + sight * min(0.18, size * 0.4), right: sideways * half.x, up: upward * half.y, power: power * share * seen * fade)
            }
        }
        if vehicle.stopping {
            shine(vehicle.tailLamps, .red, size: night ? 0.30 : 0.22, power: night ? 0.46 : 0.42)
            shine(vehicle.tailLamps, .warm, size: 0.09, power: night ? 0.40 : 0.55)
            shine(vehicle.stopLamps, .red, size: 0.18, power: night ? 0.40 : 0.50)
        } else if night { shine(vehicle.tailLamps, .red, size: 0.24, power: 0.24) }
        if vehicle.reversing { shine(vehicle.reverseLamps, .white, size: 0.34, power: 0.55) }
        if night {
            let far = min(1, distance / 36)
            shine(vehicle.headLamps, .white, size: 0.42 + 0.95 * far, power: 0.20 + 0.18 * far)
            shine(vehicle.headLamps, .white, size: 0.20 + 0.20 * far, power: 0.52)
        }
        guard night else { return }
        let level = simd_normalize(SIMD3(nose.x, 0, nose.z))
        let road = roadAhead(of: car, body: body, level: level, track: race.track)
        let middle = (road(-2.0) + road(-5.4)) * 0.5
        glow.plate(.red, at: middle, right: SIMD3(level.z, 0, -level.x) * 1.9, up: level * 1.9, power: (vehicle.stopping ? 0.36 : 0.12) * fade)
    }

    private func roadAhead(of car: RaceCar, body: simd_float4x4, level: SIMD3<Float>, track: RaceTrack) -> (Float) -> SIMD3<Float> {
        let start = simd_make_float3(body.columns.3)
        let along = simd_dot(level, flat(track.sample(at: car.lastAlong).forward))
        return { reach in
            var spot = start + level * reach
            spot.y = Float(track.height(at: car.lastAlong + Double(reach * along))) + 0.085
            return spot
        }
    }

    private static func smooth(_ low: Float, _ high: Float, _ value: Float) -> Float {
        let t = min(1, max(0, (value - low) / (high - low)))
        return t * t * (3 - 2 * t)
    }

    static func beamShare(ahead: Float, distance: Float) -> Float { smooth(-22, 4, ahead) * smooth(80, 40, distance) }

    private static let beamSections: [(reach: Float, light: Float)] = [0, 0.05, 0.12, 0.20, 0.30, 0.41, 0.54, 0.68, 0.84, 1].map { (t: Float) -> (reach: Float, light: Float) in
        let peak = (t - 0.30) / 0.36
        return (t, smooth(0, 0.12, t) * exp(-peak * peak) * smooth(1, 0.74, t))
    }

    private func headlights(_ index: Int, car: RaceCar, vehicle: RaceVehicleModel, track: RaceTrack, share: Float, glow: RaceGlowField) {
        guard let aim = cars[index].beam, simd_length(SIMD2(aim.x, aim.z)) > 0.05 else { return }
        let body = vehicle.bodyMatrix()
        let level = simd_normalize(SIMD3(aim.x, 0, aim.z))
        let across = SIMD3(level.z, 0, -level.x)
        if index == 0, let headlight {
            let eye = simd_make_float3(body * SIMD4<Float>(0, 0.66, 2.35, 1))
            headlight.look(at: eye + level * 14 - SIMD3(0, 1.0, 0), from: eye, relativeTo: nil)
        }
        let power: Float = (index == 0 ? 0.195 : 0.09) * share
        guard power > 0.0005 else { return }
        beamLight += power
        let length: Float = index == 0 ? 28.3 : 20.3
        let road = roadAhead(of: car, body: body, level: level, track: track)
        glow.beam(Self.beamSections.map { section in
            (road(1.7 + length * section.reach), across * (1.9 + 8.1 * section.reach), power * section.light)
        })
    }

    private func wheels(_ vehicle: RaceVehicleModel, speed: Float, view: RaceEffectView, glow: RaceGlowField, detail: RaceDetailField) {
        let blur = min(1, max(0, (speed - 9) / 17))
        let heat = vehicle.brakeHeat
        guard blur > 0.05 || heat > 0.06 else { return }
        for index in 0..<4 {
            let disc = vehicle.wheelFace(index)
            guard simd_dot(disc.axle, view.eye - disc.center) > 0.12 else { continue }
            let up = simd_normalize(SIMD3<Float>(0, 1, 0) - disc.axle * disc.axle.y)
            let right = simd_normalize(simd_cross(up, disc.axle))
            if heat > 0.06 {
                let radius = disc.discRadius
                glow.plate(.disc, at: disc.center + disc.axle * (disc.discFace + 0.012), right: right * radius, up: up * radius, power: heat * (index < 2 ? 1 : 0.55) * (night ? 0.75 : 0.5))
            }
            if blur > 0.05 {
                detail.wheel(at: disc.center + disc.axle * (disc.rimFace + 0.006), right: right * disc.rimRadius, up: up * disc.rimRadius, metal: disc.metal, blur: blur)
            }
        }
    }

    private func flat(_ vector: SIMD2<Double>, height: Float = 0) -> SIMD3<Float> { [Float(vector.x), height, Float(vector.y)] }
}

@MainActor final class RaceDetailField {
    struct Chip {
        var position = SIMD3<Float>(repeating: 0)
        var velocity = SIMD3<Float>(repeating: 0)
        var ground: Float = 0
        var age: Float = 0
        var life: Float = 0
        var size: Float = 0
        var turn: Float = 0
        var spin: Float = 0
        var shape = 0
    }

    let batch: RaceQuadBatch
    private var chips = Array(repeating: Chip(), count: 48)
    private var next = 0
    private let blurs = (0..<32).map { RaceSpriteCell(column: $0 % 8, row: $0 / 8, columns: 8, rows: 8) }
    private let shards = (0..<4).map { RaceSpriteCell(column: $0, row: 4, columns: 8, rows: 8) }
    private var view: RaceEffectView?

    init(tint: UIColor) throws {
        batch = try RaceQuadBatch(name: "wheel.blur", capacity: 72, material: RaceEffectMaterials.sprite("fx_detail.png", tint: tint), order: 2)
    }

    func clear() { for index in chips.indices { chips[index].life = 0 } }

    func begin(_ view: RaceEffectView) {
        self.view = view
        batch.begin(at: view.eye + view.forward * 3)
    }

    func emit(_ chip: Chip) {
        chips[next] = chip
        next = (next + 1) % chips.count
    }

    func wheel(at center: SIMD3<Float>, right: SIMD3<Float>, up: SIMD3<Float>, metal: RaceVehicleModel.RimMetal, blur: Float) {
        let level = Int((blur * 8).rounded()) - 1
        guard level >= 0 else { return }
        batch.sprite(center, right, up, blurs[metal.rawValue * 8 + min(7, level)])
    }

    func step(_ dt: Float) {
        guard let view else { return }
        for index in chips.indices where chips[index].age < chips[index].life {
            let moved = chips[index].age > 0 ? dt : 0
            chips[index].age += dt
            chips[index].velocity.y -= 9.8 * moved
            chips[index].position += chips[index].velocity * moved
            chips[index].turn += chips[index].spin * moved
            if chips[index].position.y < chips[index].ground + 0.06 {
                chips[index].position.y = chips[index].ground + 0.06
                chips[index].velocity *= SIMD3(0.55, -0.32, 0.55)
                chips[index].spin *= 0.5
            }
            let left = chips[index].life - chips[index].age
            let depth = simd_dot(chips[index].position - view.eye, view.forward)
            let size = chips[index].size * min(1, left / 0.25) * min(1, max(0, (depth - 1.4) / 2.6))
            let c = cos(chips[index].turn) * size, s = sin(chips[index].turn) * size
            batch.sprite(chips[index].position, view.right * c + view.up * s, view.up * c - view.right * s, shards[chips[index].shape])
        }
    }

    func finish() { batch.commit() }
}
