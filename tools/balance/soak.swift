import Foundation
import simd

struct Dice {
    var state: UInt64
    mutating func roll() -> Double {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Double(state >> 11) / 9_007_199_254_740_992
    }
    mutating func pick<T>(_ values: [T]) -> T { values[min(values.count - 1, Int(roll() * Double(values.count)))] }
}

enum Pilot: String, CaseIterable {
    case sane, brave, slider, handsOff, flat, lockLeft, lockRight, wallHugger, flipper, masher, brakeAndGas, reverser, nitroSpam, nitroHold, pauser, quitter, parked, idle, wrongWay
    var tidy: Bool { self == .sane || self == .brave || self == .slider || self == .nitroHold }
    var follows: Bool { tidy && self != .slider }
    var presses: Bool { ![.reverser, .parked, .idle, .masher, .brakeAndGas, .pauser, .quitter, .wrongWay].contains(self) }
}

struct Case {
    let track: Int
    let mode: RaceMode
    let vehicle: Int
    let pilot: Pilot
    let fps: Double
    let index: Int
    var label: String {
        "\(mode == .free ? "Drift pad" : RaceTrack.catalog[track].name) \(mode) car \(vehicle) \(pilot.rawValue) \(fps == 0 ? "uneven" : fps < 0 ? "coarse" : "\(Int(fps))") fps #\(index)"
    }
}

struct Report {
    var faults = [String]()
    var hits = 0
    var skills = [RaceSkill: Int]()
    var seconds = 0.0
    var rivalHits = 0
    var overtakes = 0
    var ended = false
    var scrape = 0.0
}

let rounds = CommandLine.arguments.dropFirst().first.flatMap(Int.init) ?? 2
let only = Set(CommandLine.arguments.dropFirst(2).compactMap(Int.init))

let cases: [Case] = {
    var list = [Case]()
    let rates = [60.0, 30, 120, 20, 0, -1]
    for mode in RaceMode.allCases {
        for track in mode == .free ? [0] : Array(RaceTrack.catalog.indices) {
            for (order, pilot) in Pilot.allCases.enumerated() {
                for round in 0..<rounds {
                    let index = list.count
                    list.append(Case(track: track, mode: mode, vehicle: (order + round * 7 + track * 4 + mode.rawValue * 5) % VehicleSkin.catalog.count, pilot: pilot,
                                     fps: rates[(order + round + track + mode.rawValue) % rates.count], index: index))
                }
            }
        }
    }
    return only.isEmpty ? list : list.filter { only.contains($0.index) }
}()

func radius(_ car: RaceCar, _ axis: SIMD2<Double>) -> Double {
    2.5 * abs(simd_dot(car.forward, axis)) + 1.3 * abs(simd_dot(SIMD2(car.forward.y, -car.forward.x), axis))
}

func overlap(_ first: RaceCar, _ second: RaceCar) -> Double {
    let delta = first.position - second.position
    guard simd_length_squared(delta) < 36 else { return 0 }
    let axes = [first.forward, SIMD2(first.forward.y, -first.forward.x), second.forward, SIMD2(second.forward.y, -second.forward.x)]
    return axes.map { radius(first, $0) + radius(second, $0) - abs(simd_dot(delta, $0)) }.min()!
}

func visibleOverlap(_ race: RaceSimulation, _ first: Int, _ second: Int, _ depth: Double) -> Bool {
    guard depth > 0.5 else { return false }
    if first > 0, race.opponents[first - 1].finishTime == nil, race.opponents[second - 1].finishTime == nil { return true }
    if first > 0 && race.rivalVisibility(at: first - 1) == 0 { return false }
    return race.rivalVisibility(at: second - 1) > 0
}

func coastHome(_ race: RaceSimulation, _ entry: Case, fault: (String) -> Void) {
    _ = race.consumeEvents()
    let result = race.result, score = race.driftScore, rank = race.ranking
    let hits = race.collisionCount, clock = race.elapsed
    var dice = Dice(state: UInt64(entry.index &+ 77))
    var lastYaw = 0.0
    var wobbles = 0
    var time = 0.0
    var last = [race.player] + race.opponents
    let rolling = simd_dot(race.player.velocity, race.track.sample(at: race.player.lastAlong).forward) > 20
    let origin = race.player.progress
    var struck = 0
    while time < 16 {
        let frame = entry.fps == 0 ? 1 / (20 + dice.roll() * 100) : entry.fps < 0 ? 1.0 / 120 + dice.roll() * 0.11 : 1 / entry.fps
        race.step(frame, input: RaceInput(brake: 0.35))
        time += frame
        let field = [race.player] + race.opponents
        for (order, one) in field.enumerated() {
            guard one.position.x.isFinite, one.velocity.x.isFinite, one.heading.isFinite else { return fault("coast not finite") }
            let near = race.track.nearest(to: one.position)
            let across = SIMD2(near.tangent.y, -near.tangent.x)
            if abs(near.lateral) + radius(one, across) > race.track.halfWidth + 1.5 { fault("coast car \(order) outside the rail") }
            if simd_distance(one.position, last[order].position) > max(one.speed, last[order].speed) * frame + 2.8 { fault("coast car \(order) teleported") }
            if entry.pilot.tidy, one.speed > last[order].speed + 34 * frame + 8 { fault("coast car \(order) shoved from \(f(last[order].speed)) to \(f(one.speed)) with gaps \(field.enumerated().filter { $0.offset != order }.map { "\(f(simd_distance($0.element.position, one.position))) at \(f(last[$0.offset].speed)) m/s" })") }
            for (other, rival) in field.enumerated() where other > order && visibleOverlap(race, order, other, overlap(one, rival)) { fault("coast cars \(order) and \(other) overlap") }
        }
        let yaw = raceAngle(race.player.heading - last[0].heading) / frame
        if yaw * lastYaw < 0, abs(yaw - lastYaw) > 0.8 { wobbles += 1 }
        lastYaw = yaw
        if race.player.wallGuide > 0, last[0].wallGuide == 0 { struck += 1 }
        last = field
    }
    if race.result != result || race.driftScore != score || race.ranking != rank || race.collisionCount != hits
        || race.elapsed != clock || race.phase != .finished { fault("coasting changed the result") }
    if !race.consumeEvents().isEmpty { fault("coasting raised events") }
    if race.player.speed > 0.5 { fault("still rolling at \(f(race.player.speed)) after 16 s") }
    if rolling, struck == 0, entry.pilot != .wrongWay, race.player.progress - origin < 8 { fault("stopped dead after \(f(race.player.progress - origin)) m") }
    if wobbles > 8 { fault("coasting car shakes \(wobbles)") }
    if struck > 1, entry.pilot.tidy { fault("coasting car struck the rail \(struck) times") }
}

func soak(_ entry: Case) -> Report {
    var report = Report()
    var dice = Dice(state: UInt64(entry.index &* 7_919 &+ 12_345))
    let race = RaceSimulation(trackID: entry.track, mode: entry.mode, vehicleID: entry.vehicle, upgrades: entry.index % 3 == 0 ? UpgradeState(steer: 3, magnet: 3, revive: 3) : UpgradeState(),
                              seed: UInt64(entry.index))
    var bot: HumanBot?
    var held = RaceInput()
    var holdLeft = 0.0
    var time = 0.0
    var slowTime = 0.0
    var rivalSlow = [Double](repeating: 0, count: race.opponents.count)
    var rivalLost = rivalSlow
    var rivalCooldown = rivalSlow
    var anchor = (time: 0.0, position: race.player.position)
    var touches = [Double]()
    var toggles = [Double]()
    var wobbles = [Double]()
    var lastYaw = 0.0
    var wasTouching = false
    var lateralSwing = [Double]()
    var lastLateralStep = 0.0
    var paused = 0.0
    var wrecks = 0
    var flames = [[Double]](repeating: [], count: race.opponents.count + 1)
    var places = [Double]()
    var rivalJam = rivalSlow
    var lap = 1
    var lastThrottle = 0.0
    var rank = race.ranking
    var graze: (time: Double, speed: Double)?
    var abandoned = false
    var sinceContact = 10.0

    func fault(_ text: String) {
        guard report.faults.count < 3, !report.faults.contains(where: { $0.hasPrefix(String(text.prefix(18))) }) else { return }
        report.faults.append("\(text) | t \(f(time)) along \(Int(race.player.lastAlong)) lat \(f(race.player.lateral)) v \(f(race.player.speed)) | \(entry.label)")
    }

    let limit = entry.mode == .free ? 90.0 : 420
    while time < limit, race.phase != .finished {
        let frame = entry.fps == 0 ? 1 / (20 + dice.roll() * 100) : entry.fps < 0 ? 1.0 / 120 + dice.roll() * 0.11 : 1 / entry.fps
        if race.phase == .wrecked {
            wrecks += 1
            if !race.recover() { race.abandon(); abandoned = true; break }
            anchor = (time, race.player.position)
        }
        if bot == nil { bot = HumanBot(race: race, skill: entry.pilot == .brave ? 0.94 : 0.82, nitro: true, drift: true) }
        var input = bot!.input(race, dt: frame)
        holdLeft -= frame
        let press = touchScale(race.player.speed)
        switch entry.pilot {
        case .sane, .brave: break
        case .slider:
            let bend = race.track.curvature(at: race.player.lastAlong + 6)
            if abs(bend) > 0.012, race.player.speed > 14 { input = RaceInput(steering: buttons(centreLine(race), speed: race.player.speed), throttle: 1, drift: true) }
        case .handsOff: input = RaceInput(throttle: 1)
        case .flat: input = flatOut(race); input.nitro = race.player.nitro > 0.5
        case .lockLeft: input = RaceInput(steering: -1, throttle: 1, drift: Int(time / 3) % 3 == 0)
        case .lockRight: input = RaceInput(steering: 1, throttle: 1, drift: Int(time / 4) % 3 == 0)
        case .wallHugger: input = RaceInput(steering: (race.player.lateral < 0 ? -1 : 1) * press * 0.5, throttle: 1, nitro: Int(time) % 4 == 0)
        case .flipper: input = RaceInput(steering: Int(time / 0.15) % 2 == 0 ? press : -press, throttle: 1, drift: Int(time / 2) % 2 == 0, nitro: true)
        case .masher:
            if holdLeft <= 0 {
                holdLeft = 0.05 + dice.roll() * 0.9
                held = RaceInput(steering: dice.pick([-1, -0.7, 0, 0, 0.7, 1]), throttle: dice.pick([1, 1, 1, 0]), brake: dice.pick([0, 0, 0, 1]),
                                 drift: dice.roll() > 0.6, nitro: dice.roll() > 0.6)
            }
            input = held
        case .brakeAndGas:
            if holdLeft <= 0 { holdLeft = 0.3 + dice.roll(); held.brake = dice.pick([0, 0.4, 1]); held.drift = dice.roll() > 0.5 }
            input.brake = held.brake; input.throttle = 1; input.drift = held.drift
        case .reverser:
            if holdLeft <= 0 { holdLeft = 1 + dice.roll() * 3; held = dice.roll() > 0.5 ? RaceInput(steering: dice.pick([-1, 0, 1]), brake: 1) : input }
            input = held.brake > 0 ? held : input
        case .nitroSpam: input.nitro = Int(time / 0.12) % 2 == 0
        case .nitroHold: input.nitro = true; if input.brake == 0 { input.throttle = 1 }
        case .idle: input = RaceInput()
        case .pauser: break
        case .quitter: if holdLeft <= 0 { holdLeft = 6 + dice.roll() * 10; if time > 4 { race.resetCar(); anchor = (time, race.player.position); slowTime = 0 } }
        case .parked: input = RaceInput(brake: 1)
        case .wrongWay:
            let car = race.player
            let look = race.track.sample(at: car.lastAlong - 14)
            let delta = look.position - car.position
            input = RaceInput(steering: min(1, max(-1, raceAngle(atan2(delta.x, delta.y) - car.heading) * 2)), throttle: 1)
        }
        if entry.pilot == .pauser, dice.roll() < 0.01 {
            race.pause()
            let before = (race.elapsed, race.player.position, race.countdown, race.checkpointTimeRemaining)
            for _ in 0..<5 { race.step(frame, input: input) }
            if before != (race.elapsed, race.player.position, race.countdown, race.checkpointTimeRemaining) { fault("pause does not freeze the race") }
            race.resume()
            paused += 1
        }
        let old = race.player
        let oldRivals = race.opponents
        let oldElapsed = race.elapsed
        let hitsBefore = race.collisionCount
        let contactsBefore = race.playerContactCount
        race.step(frame, input: input)
        time += frame
        let car = race.player
        let events = race.consumeEvents()
        if events.count > 6 { fault("event burst of \(events.count)") }
        guard car.position.x.isFinite, car.position.y.isFinite, car.velocity.x.isFinite, car.heading.isFinite, car.slip.isFinite,
              car.nitro.isFinite, car.progress.isFinite, race.driftScore.isFinite, race.elapsed.isFinite else { fault("state not finite"); break }
        if race.elapsed < oldElapsed { fault("clock ran backwards") }
        if !(0...1).contains(car.nitro) || !(0...1).contains(car.integrity) || !(0...1).contains(race.slipstream) { fault("gauge out of range") }
        if race.remaining < 0 || race.checkpointTimeRemaining < 0 || race.checkpointTimeRemaining > 200 || race.countdown < 0 { fault("timer out of range") }

        let field = [car] + race.opponents
        for (order, one) in field.enumerated() {
            let near = race.track.nearest(to: one.position)
            let across = SIMD2(near.tangent.y, -near.tangent.x)
            if abs(near.lateral) + radius(one, across) > race.track.halfWidth + 1.5 { fault("car \(order) outside the rail by \(f(abs(near.lateral) + radius(one, across) - race.track.halfWidth - 1.45))") }
            let gap = (one.progress - one.lastAlong).truncatingRemainder(dividingBy: race.track.length)
            let sync = min(abs(gap), race.track.length - abs(gap))
            if sync > 0.5 { fault("progress of car \(order) off its place by \(f(sync))") }
            if one.speed > one.maximumSpeed + 13 { fault("car \(order) overspeed \(f(one.speed))") }
            let before = order == 0 ? old : oldRivals[order - 1]
            if simd_distance(one.position, before.position) > max(one.speed, before.speed) * frame + 2.8 { fault("car \(order) teleported") }
            if abs(one.progress - before.progress) > max(one.speed, before.speed) * frame * (entry.mode == .free ? 12 : 2.2) + 3 { fault("car \(order) progress jump") }
        }

        for (order, one) in field.enumerated() {
            for (other, rival) in field.enumerated() where other > order && visibleOverlap(race, order, other, overlap(one, rival)) { fault("cars \(order) and \(other) overlap by \(f(overlap(one, rival)))") }
            let before = order == 0 ? old : oldRivals[order - 1]
            if one.boosting != before.boosting, order > 0 || input.throttle > 0 && lastThrottle > 0 { flames[order].append(time) }
            flames[order].removeAll { time - $0 > 1 }
            if flames[order].count > 4, order > 0 || entry.pilot == .nitroHold { fault("boost of car \(order) flickers") }
        }
        lastThrottle = input.throttle

        let racing = race.phase == .racing
        guard racing else { continue }
        sinceContact = race.playerContactCount > contactsBefore ? 0 : sinceContact + frame
        let calm = race.collisionCount == hitsBefore && sinceContact > 0.4 && !car.touchingWall && !old.touchingWall
        if calm, old.wallGuide == 0, old.speed - car.speed > 42 * frame + 1.5 { fault("speed snapped from \(f(old.speed)) to \(f(car.speed))") }
        if race.playerContactCount == contactsBefore, car.speed - old.speed > 34 * frame + 0.4 { fault("speed gained \(f(old.speed)) to \(f(car.speed)) in a frame") }
        if car.touchingWall, !old.touchingWall, graze == nil, old.speed > 12, old.wallGuide == 0 {
            let near = race.track.nearest(to: old.position)
            let closing = simd_dot(old.velocity, SIMD2(near.tangent.y, -near.tangent.x)) * (near.lateral < 0 ? -1 : 1)
            if closing < 4 { graze = (time, old.speed) }
        }
        if input.brake > 0 || input.throttle < 0.5 || race.playerContactCount > contactsBefore { graze = nil }
        if let touch = graze, time - touch.time > 0.25 {
            if car.speed < touch.speed * 0.6 { fault("light touch of the rail cut \(f(touch.speed)) to \(f(car.speed))") }
            graze = nil
        }
        if car.touchingWall != wasTouching { toggles.append(time); wasTouching = car.touchingWall }
        toggles.removeAll { time - $0 > 1 }
        if toggles.count > 9 { fault("flickers on and off the rail") }
        if race.collisionCount > hitsBefore { touches.append(time) }
        touches.removeAll { time - $0 > 4 }
        if touches.count > (entry.pilot == .flipper ? 6 : 4) { fault("bounces off the rail \(touches.count) times in four seconds") }
        let nearRail = abs(car.lateral) > race.track.halfWidth - 1.6
        let steady = ![.masher, .flipper, .brakeAndGas, .reverser].contains(entry.pilot)
        let yaw = raceAngle(car.heading - old.heading) / frame
        if nearRail, steady, yaw * lastYaw < 0, abs(yaw - lastYaw) > 0.8 { wobbles.append(time) }
        lastYaw = yaw
        wobbles.removeAll { time - $0 > 1 }
        if wobbles.count > 6, !entry.pilot.tidy { fault("nose twitches against the rail") }
        let lateralStep = car.lateral - old.lateral
        if nearRail, steady, lateralStep * lastLateralStep < 0, abs(lateralStep - lastLateralStep) > max(0.06, pow(car.speed * frame, 2) / 24) { lateralSwing.append(time) }
        lastLateralStep = lateralStep
        lateralSwing.removeAll { time - $0 > 1 }
        if lateralSwing.count > 5 { fault("body shakes against the rail") }
        if car.touchingWall { report.scrape += frame }

        if entry.pilot.tidy {
            slowTime = car.speed < 3 && race.elapsed > 4 ? slowTime + frame : 0
            if slowTime > 3 { fault("tidy driver stuck") }
        }
        if entry.pilot.presses || entry.pilot == .wrongWay || entry.pilot == .pauser {
            if simd_distance(car.position, anchor.position) > 8 { anchor = (time, car.position) }
            if time - anchor.time > 9, race.elapsed > 9, car.speed < 4, touches.isEmpty, sinceContact > 9 { fault("throttle down yet stuck within 8 m for nine seconds"); anchor = (time, car.position) }
        } else {
            anchor = (time, car.position)
        }

        if entry.pilot.tidy, race.lap < lap { fault("lap counted backwards") }
        lap = race.lap
        if entry.mode == .circuit {
            if race.ranking != rank { places.append(time); rank = race.ranking }
            places.removeAll { time - $0 > 1 }
            if places.count > (entry.pilot == .quitter ? 4 : 3) { fault("place flutters \(places.count) times in a second") }
            let table = race.standings
            if table.map(\.place) != [1, 2, 3, 4] || table.filter(\.isPlayer).count != 1 { fault("standings malformed") }
            if let mine = table.first(where: \.isPlayer), abs(mine.place - race.ranking) > 0 { fault("ranking \(race.ranking) against table \(mine.place)") }
            for (index, rival) in race.opponents.enumerated() {
                let road = race.track.sample(at: rival.lastAlong).forward
                let blocked = field.enumerated().contains { $0.offset != index + 1 && simd_distance($0.element.position, rival.position) < 13 }
                rivalSlow[index] = rival.speed < 4 && race.elapsed > 4 && !blocked ? rivalSlow[index] + frame : 0
                rivalLost[index] = simd_dot(rival.forward, road) < 0 ? rivalLost[index] + frame : 0
                rivalJam[index] = rival.speed < 5 && race.elapsed > 4 ? rivalJam[index] + frame : 0
                if entry.pilot.tidy, rivalJam[index] > 6 { fault("rival \(index) jammed at \(Int(rival.lastAlong))") }
                if rivalSlow[index] > 2.5 { fault("rival \(index) stuck at \(Int(rival.lastAlong)) lat \(f(rival.lateral))") }
                if rivalLost[index] > 1 { fault("rival \(index) facing backwards") }
                if rival.collisionCooldown > rivalCooldown[index] + 0.3 { report.rivalHits += 1 }
                rivalCooldown[index] = rival.collisionCooldown
            }
        }
    }
    report.ended = race.phase == .finished || entry.mode == .free
    if !report.ended { fault("race never ended") }
    if let result = race.result {
        if result.reward < 0 || !(1...4).contains(result.position) || result.time < 0 { fault("result malformed") }
        if result.completed, entry.mode == .drift, abs(race.remaining) > 0.05 { fault("drift trial ended early") }
    }
    if entry.pilot.tidy, entry.mode == .circuit, race.result?.completed != true { fault("tidy driver did not finish") }
    report.hits = race.collisionCount
    report.skills = race.skillCounts
    report.seconds = time
    if race.phase == .finished, race.result != nil, !abandoned { coastHome(race, entry, fault: fault) }
    if race.skillCounts.values.reduce(0, +) > 60 { fault("skills farmed: \(race.skillCounts.map { "\($0.key) \($0.value)" })") }
    return report
}

let begun = Date()
let reports = inParallel(cases.count) { soak(cases[$0]) }
let simulated = reports.reduce(0) { $0 + $1.seconds }
print("\(cases.count) runs, \(Int(simulated / 60)) race minutes in \(f(Date().timeIntervalSince(begun))) s")
print("pilot         runs  rail hits  rival rail hits  scrape s  skills per run")
for pilot in Pilot.allCases {
    let runs = zip(cases, reports).filter { $0.0.pilot == pilot }.map(\.1)
    let count = Double(runs.count)
    let skills = RaceSkill.allCases.map { skill in "\(skill) \(f(Double(runs.reduce(0) { $0 + ($1.skills[skill] ?? 0) }) / count))" }.joined(separator: ", ")
    print("\(pilot.rawValue.padding(toLength: 13, withPad: " ", startingAt: 0)) \(runs.count)   \(f(Double(runs.reduce(0) { $0 + $1.hits }) / count))   \(f(Double(runs.reduce(0) { $0 + $1.rivalHits }) / count))   \(f(runs.reduce(0) { $0 + $1.scrape } / count))   \(skills)")
}
let faults = reports.flatMap(\.faults)
if faults.isEmpty {
    print("all soak checks pass")
} else {
    print("FAILED \(faults.count)")
    var kinds = [String: [String]]()
    for fault in faults { kinds[String(fault.prefix(while: { $0 != "|" }).filter { !$0.isNumber && $0 != "." && $0 != "-" }), default: []].append(fault) }
    for (_, examples) in kinds.sorted(by: { $0.value.count > $1.value.count }) {
        print("\(examples.count)×")
        for example in examples.prefix(4) { print("   \(example)") }
    }
    exit(1)
}
