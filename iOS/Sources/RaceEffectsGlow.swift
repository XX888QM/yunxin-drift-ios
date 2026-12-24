import RealityKit
import UIKit
import simd

@MainActor final class RaceGlowField {
    enum Sprite: Int {
        case blue, core, lickA, lickB, amber, shock, spark, warm, red, white, wind, disc, flash, ignition
    }

    struct Spark {
        var position = SIMD3<Float>(repeating: 0)
        var velocity = SIMD3<Float>(repeating: 0)
        var ground: Float = 0
        var age: Float = 0
        var life: Float = 0
        var width: Float = 0
        var heat: Float = 0
        var sprite = Sprite.spark
    }

    struct Streak {
        var position = SIMD3<Float>(repeating: 0)
        var direction = SIMD3<Float>(0, 0, 1)
        var length: Float = 0
        var weight: Float = 0
        var alive = false
    }

    struct Burst {
        var position = SIMD3<Float>(repeating: 0)
        var velocity = SIMD3<Float>(repeating: 0)
        var age: Float = 0
        var life: Float = 0
        var size: Float = 0
        var power: Float = 0
        var turn: Float = 0
        var lift: Float = 0
        var sprite = Sprite.flash
    }

    static let levels = 16
    let batch: RaceQuadBatch
    let beams: RaceQuadBatch?
    private(set) var sparks = Array(repeating: Spark(), count: 180)
    private(set) var streaks = Array(repeating: Streak(), count: 30)
    private(set) var bursts = Array(repeating: Burst(), count: 24)
    private var nextSpark = 0
    private var nextBurst = 0
    private let cells: [RaceSpriteCell]
    private var view: RaceEffectView

    init(camera: PerspectiveCamera, night: Bool) throws {
        batch = try RaceQuadBatch(name: "effects.glow", capacity: 760, material: RaceEffectMaterials.sprite("fx_glow.png", tint: .white), order: 6)
        cells = (0..<14 * Self.levels).map { RaceSpriteCell(column: $0 % Self.levels, row: $0 / Self.levels, columns: 16, rows: 16, inset: 0.02) }
        beams = night ? try RaceQuadBatch(name: "headlight.beams", capacity: 64, material: RaceEffectMaterials.sprite("fx_glow.png", tint: .white), order: -1) : nil
        view = RaceEffectView(camera: camera)
        Task { [weak batch, weak beams] in
            let material = await RaceEffectMaterials.light("fx_glow.png")
            batch?.entity.model?.materials = [material]
            beams?.entity.model?.materials = [material]
        }
    }

    func clear() {
        for index in sparks.indices { sparks[index].life = 0; sparks[index].age = 0 }
        for index in bursts.indices { bursts[index].life = 0; bursts[index].age = 0 }
        for index in streaks.indices { streaks[index].alive = false }
    }

    func begin(_ view: RaceEffectView) {
        self.view = view
        batch.begin(at: view.eye + view.forward)
        beams?.begin(at: view.eye + view.forward * 4)
    }

    func finish() {
        batch.commit()
        beams?.commit()
    }

    func cell(_ sprite: Sprite, _ power: Float) -> RaceSpriteCell? {
        let level = Int((pow(min(1, max(0, power)), 0.625) * Float(Self.levels)).rounded()) - 1
        guard level >= 0 else { return nil }
        return cells[sprite.rawValue * Self.levels + min(Self.levels - 1, level)]
    }

    func halo(_ sprite: Sprite, at point: SIMD3<Float>, size: Float, power: Float, turn: Float = 0, lift: Float = 0) {
        guard let cell = cell(sprite, power) else { return }
        let away = point - view.eye
        let pull = max(0.4, 1 - lift / max(0.5, simd_length(away)))
        let c = cos(turn) * size * pull * 0.5, s = sin(turn) * size * pull * 0.5
        batch.sprite(view.eye + away * pull, view.right * c + view.up * s, view.up * c - view.right * s, cell)
    }

    func ribbon(_ sprite: Sprite, from start: SIMD3<Float>, to end: SIMD3<Float>, width: Float, power: Float, roll: Float = 0) {
        guard let cell = cell(sprite, power) else { return }
        let axis = end - start
        let middle = (start + end) * 0.5
        var side = simd_cross(axis, view.eye - middle)
        let length = simd_length(side)
        guard length > 0.0001 else { return }
        side /= length
        if roll != 0 { side = simd_quatf(angle: roll, axis: simd_normalize(axis)).act(side) }
        side *= width * 0.5
        batch.quad(end - side, end + side, start + side, start - side, cell)
    }

    func plate(_ sprite: Sprite, at point: SIMD3<Float>, right: SIMD3<Float>, up: SIMD3<Float>, power: Float) {
        guard let cell = cell(sprite, power) else { return }
        batch.sprite(point, right, up, cell)
    }

    static let beamRange: Float = 0.4

    func beam(_ sections: [(center: SIMD3<Float>, half: SIMD3<Float>, light: Float)]) {
        guard let beams else { return }
        func level(_ light: Float) -> Float { 1 - (1800 + 240 * min(1, max(0, light / Self.beamRange))) / 2048 }
        for (near, far) in zip(sections, sections.dropFirst()) where near.light > 0 || far.light > 0 {
            beams.quad(far.center - far.half, far.center + far.half, near.center + near.half, near.center - near.half,
                       RaceSpriteCell(u0: 6.0 / 2048, v0: level(far.light), u1: 506.0 / 2048, v1: level(near.light)))
        }
    }

    func emit(_ spark: Spark) {
        sparks[nextSpark] = spark
        nextSpark = (nextSpark + 1) % sparks.count
    }

    func emit(_ burst: Burst) {
        bursts[nextBurst] = burst
        nextBurst = (nextBurst + 1) % bursts.count
    }

    private func clearOfLens(_ point: SIMD3<Float>, _ room: Float) -> Float {
        min(1, max(0, (simd_dot(point - view.eye, view.forward) - 1.2) / room))
    }

    func stepSparks(_ dt: Float) {
        for index in sparks.indices where sparks[index].age < sparks[index].life {
            let moved = sparks[index].age > 0 ? dt : 0
            sparks[index].age += dt
            sparks[index].velocity.y -= 9.8 * moved
            sparks[index].velocity *= 1 - 0.9 * moved
            sparks[index].position += sparks[index].velocity * moved
            if sparks[index].position.y < sparks[index].ground + 0.02, sparks[index].velocity.y < 0 {
                sparks[index].position.y = sparks[index].ground + 0.02
                sparks[index].velocity.y *= -0.42
                sparks[index].velocity.x *= 0.72
                sparks[index].velocity.z *= 0.72
            }
            let fade = 1 - sparks[index].age / sparks[index].life
            let trail = sparks[index].velocity * 0.030
            ribbon(sparks[index].sprite, from: sparks[index].position - trail, to: sparks[index].position + trail * 0.2,
                   width: sparks[index].width, power: sparks[index].heat * fade * clearOfLens(sparks[index].position, 2.4))
        }
        for index in bursts.indices where bursts[index].age < bursts[index].life {
            if bursts[index].age > 0 { bursts[index].position += bursts[index].velocity * dt }
            bursts[index].age += dt
            let t = min(1, bursts[index].age / bursts[index].life)
            halo(bursts[index].sprite, at: bursts[index].position, size: bursts[index].size * (0.55 + 0.75 * sqrt(t)),
                 power: bursts[index].power * (1 - t) * (1 - t) * clearOfLens(bursts[index].position, 3.6), turn: bursts[index].turn, lift: bursts[index].lift)
        }
    }

    func stepStreaks(_ dt: Float, travel: SIMD3<Float>, strength: Float, dice: inout RaceEffectDice, spawn: Bool) {
        let speed = simd_length(travel)
        guard speed > 1 else {
            for index in streaks.indices { streaks[index].alive = false }
            return
        }
        let direction = travel / speed
        let side = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), direction))
        var budget = spawn ? 2 : 0
        for index in streaks.indices {
            if streaks[index].alive, simd_dot(streaks[index].position - view.eye, direction) < 1.5 { streaks[index].alive = false }
            if !streaks[index].alive, budget > 0, strength > 0.02 {
                budget -= 1
                let angle = dice.range(-0.35, .pi + 0.35)
                let ring = dice.range(3.4, 8.2)
                streaks[index].position = view.eye + direction * dice.range(16, 46) + side * cos(angle) * ring
                    + SIMD3<Float>(0, max(-0.9, sin(angle) * ring * 0.62 - 0.7), 0)
                streaks[index].direction = direction
                streaks[index].length = dice.range(1.6, 3.4)
                streaks[index].weight = dice.range(0.35, 1)
                streaks[index].alive = true
            }
            guard streaks[index].alive else { continue }
            let depth = simd_dot(streaks[index].position - view.eye, direction)
            let fade = min(1, max(0, (depth - 1.5) / 6)) * min(1, max(0, (48 - depth) / 26))
            let half = streaks[index].direction * streaks[index].length * 0.5
            ribbon(.wind, from: streaks[index].position - half, to: streaks[index].position + half, width: 0.030,
                   power: strength * streaks[index].weight * fade)
        }
    }

    func jet(at mouth: SIMD3<Float>, direction: SIMD3<Float>, power: Float, surge: Float, clock: Float, phase: Float, scale: Float, lift: Float, calm: Bool) {
        let flutter: Float = calm ? 0 : 1
        let quick = 1 + flutter * (0.07 * sin(clock * 61 + phase * 5) + 0.05 * sin(clock * 97 + phase * 11))
        let length = scale * (1.45 + 0.75 * surge) * (0.30 + 0.70 * power) * quick
        let sway = 0.5 + 0.5 * flutter * sin(clock * 38 + phase * 3)
        let root = mouth - direction * 0.05
        let tip = mouth + direction * length
        halo(.blue, at: mouth + direction * 0.10, size: 1.0 * scale * (1 + 0.6 * surge), power: 0.20 * power * quick, lift: lift)
        let beads = 9
        for index in 0..<beads {
            let t = Float(index) / Float(beads - 1)
            let wave = 1 + flutter * 0.14 * sin(clock * 74 - t * 9 + phase * 4)
            let girth = scale * (0.32 + 0.20 * sin(min(1, t * 1.6) * .pi * 0.5) - 0.18 * t * t) * wave
            halo(.blue, at: mouth + direction * length * 0.78 * t, size: girth, power: power * (0.46 - 0.40 * t))
        }
        ribbon(.lickA, from: root, to: tip, width: 0.56 * scale * (1 + 0.18 * surge), power: power * (0.25 + 0.55 * sway))
        ribbon(.lickB, from: root, to: mouth + direction * length * 0.95, width: 0.54 * scale * (1 + 0.18 * surge), power: power * (0.80 - 0.55 * sway))
        ribbon(.lickB, from: root, to: mouth + direction * length * 0.84, width: 0.42 * scale, power: 0.62 * power, roll: 1.35)
        ribbon(.shock, from: root, to: mouth + direction * length * 0.72, width: 0.19 * scale, power: power)
        ribbon(.shock, from: root, to: mouth + direction * length * 0.68, width: 0.17 * scale, power: 0.8 * power, roll: 1.4)
        halo(.core, at: mouth + direction * 0.04 * scale, size: 0.27 * scale * quick, power: power)
        halo(.core, at: mouth + direction * 0.17 * length, size: 0.17 * scale * quick, power: 0.7 * power)
    }
}
