import RealityKit
import UIKit
import simd

struct RaceEffectDice {
    private var state: UInt64 = 0x9E37_79B9_7F4A_7C15

    mutating func unit() -> Float {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Float(state & 0xFF_FFFF) / Float(0x100_0000)
    }

    mutating func signed() -> Float { unit() * 2 - 1 }
    mutating func range(_ low: Float, _ high: Float) -> Float { low + (high - low) * unit() }
}

struct RaceEffectView {
    let eye: SIMD3<Float>
    let right: SIMD3<Float>
    let up: SIMD3<Float>
    let forward: SIMD3<Float>

    @MainActor init(camera: PerspectiveCamera) {
        let matrix = camera.transformMatrix(relativeTo: nil)
        right = simd_make_float3(matrix.columns.0)
        up = simd_make_float3(matrix.columns.1)
        forward = -simd_make_float3(matrix.columns.2)
        eye = simd_make_float3(matrix.columns.3)
    }
}

struct RacePuff {
    var position = SIMD3<Float>(repeating: 0)
    var velocity = SIMD3<Float>(repeating: 0)
    var ground: Float = 0
    var age: Float = 0
    var life: Float = 0
    var size: Float = 0
    var growth: Float = 0
    var density: Float = 0
    var turn: Float = 0
    var spin: Float = 0
    var lift: Float = 0
    var shape = 0
    var mirrored = false
    var depth: Float = 0

    var alive: Bool { age < life }

    var radius: Float {
        let t = min(1, age / max(life, 0.001))
        return size * 0.5 + growth * (1 - (1 - t) * (1 - t))
    }

    var strength: Float {
        let t = min(1, age / max(life, 0.001))
        let rise = min(1, age / 0.07)
        let fall = 1 - t
        return density * rise * fall * (0.45 + 0.55 * fall)
    }
}

struct RaceSmokeScreen {
    static let share: Float = 0.33
    static let thickness: Float = 1.85
    private static let limit = -log(1 - share)
    private var spots = [SIMD3<Float>]()
    private var load = [Float]()

    mutating func begin() {
        spots.removeAll(keepingCapacity: true)
        load.removeAll(keepingCapacity: true)
    }

    mutating func cover(_ point: SIMD3<Float>, in view: RaceEffectView) {
        let away = point - view.eye
        let depth = simd_dot(away, view.forward)
        guard depth > 1 else { return }
        spots.append([simd_dot(away, view.right), simd_dot(away, view.up), depth])
        load.append(0)
    }

    static func profile(_ spread: Float) -> Float {
        let open = max(0, 1 - spread)
        return open * open
    }

    private func overlap(_ spot: SIMD3<Float>, _ puff: SIMD3<Float>, _ radius: Float) -> Float {
        guard puff.z < spot.z + 0.4 else { return 0 }
        let scale = puff.z / spot.z
        let x = spot.x * scale - puff.x, y = spot.y * scale - puff.y
        return Self.profile((x * x + y * y) / (radius * radius))
    }

    mutating func add(_ puff: SIMD3<Float>, radius: Float, strength: Float) {
        for index in spots.indices { load[index] += overlap(spots[index], puff, radius) * strength * Self.thickness }
    }

    func clearance(_ puff: SIMD3<Float>, radius: Float) -> Float {
        var open: Float = 1
        for index in spots.indices where load[index] > 0.02 {
            let shared = min(1, overlap(spots[index], puff, radius) * 40)
            guard shared > 0 else { continue }
            let allowed = Self.limit * (1 - exp(-load[index] / Self.limit)) / load[index]
            open = min(open, 1 - shared * (1 - allowed))
        }
        return open
    }
}

@MainActor final class RacePuffField {
    let batch: RaceQuadBatch
    private(set) var puffs: [RacePuff]
    private var next = 0
    private var order = [Int]()
    private static let shapes = 4
    private static let dense = 8
    private static let faint = 32
    private let cells: [RaceSpriteCell]
    private(set) var liveCount = 0
    private var drawn = [(place: SIMD3<Float>, view: SIMD3<Float>, radius: Float, strength: Float)]()

    init(name: String, capacity: Int, tint: UIColor, order: Int32) throws {
        batch = try RaceQuadBatch(name: name, capacity: capacity, material: RaceEffectMaterials.sprite("fx_smoke.png", tint: tint), order: order)
        puffs = Array(repeating: RacePuff(), count: capacity)
        self.order.reserveCapacity(capacity)
        drawn.reserveCapacity(capacity)
        cells = (0..<Self.shapes * (Self.dense + Self.faint)).map { index in
            let shape = index / (Self.dense + Self.faint), level = index % (Self.dense + Self.faint)
            guard level >= Self.dense else { return RaceSpriteCell(column: level, row: shape, columns: 8, rows: 8) }
            let spot = shape * Self.faint + level - Self.dense
            return RaceSpriteCell(column: spot % 16, row: 8 + spot / 16, columns: 16, rows: 16)
        }
    }

    static func level(_ strength: Float) -> Int? {
        let split = Float(dense) / 15
        guard strength < split else { return Int((15 * (1 - strength)).rounded()) }
        let step = Int((strength / split * Float(faint + 1)).rounded())
        return step > 0 ? dense + faint - step : nil
    }

    func emit(_ puff: RacePuff) {
        puffs[next] = puff
        next = (next + 1) % puffs.count
    }

    func clear() {
        for index in puffs.indices { puffs[index].life = 0; puffs[index].age = 0 }
        liveCount = 0
    }

    func step(_ dt: Float, wind: SIMD3<Float>) {
        guard dt > 0 else { return }
        let drag = exp(-dt * 2.6)
        for index in puffs.indices where puffs[index].age < puffs[index].life {
            puffs[index].age += dt
            puffs[index].velocity = (puffs[index].velocity - wind) * drag + wind
            puffs[index].velocity.y += puffs[index].lift * dt
            puffs[index].position += puffs[index].velocity * dt
            puffs[index].turn += puffs[index].spin * dt
            puffs[index].position.y = max(puffs[index].position.y, puffs[index].ground + puffs[index].radius * 0.52)
        }
    }

    func draw(_ view: RaceEffectView, screen: inout RaceSmokeScreen, shells: [RaceVehicleModel.Shell] = []) {
        batch.begin(at: view.eye + view.forward * 2)
        order.removeAll(keepingCapacity: true)
        drawn.removeAll(keepingCapacity: true)
        for index in puffs.indices where puffs[index].age < puffs[index].life {
            let depth = simd_dot(puffs[index].position - view.eye, view.forward)
            guard depth > 0.9 else { continue }
            puffs[index].depth = depth
            order.append(index)
        }
        liveCount = order.count
        order.sort { puffs[$0].depth > puffs[$1].depth }
        for index in order {
            let puff = puffs[index]
            let near = min(1, max(0, (puff.depth - 1.3) / 3.2))
            let outside = shells.reduce(Float(1)) { min($0, $1.gap(puff.position) / 0.3) }
            let strength = min(1, puff.strength * near * near * (3 - 2 * near)) * outside
            let away = puff.position - view.eye
            let distance = max(0.5, simd_length(away))
            let pull = max(0.62, 1 - (0.12 + puff.radius * 0.62) * outside / distance)
            let radius = puff.radius * pull
            let place = away * pull
            let seen = SIMD3(simd_dot(place, view.right), simd_dot(place, view.up), simd_dot(place, view.forward))
            drawn.append((view.eye + place, seen, radius, strength))
            screen.add(seen, radius: radius, strength: strength)
        }
        for (slot, index) in order.enumerated() {
            let puff = puffs[index], sprite = drawn[slot]
            guard let level = Self.level(sprite.strength * screen.clearance(sprite.view, radius: sprite.radius)) else { continue }
            let c = cos(puff.turn) * sprite.radius, s = sin(puff.turn) * sprite.radius
            let cell = cells[puff.shape * (Self.dense + Self.faint) + level]
            batch.sprite(sprite.place, view.right * c + view.up * s, view.up * c - view.right * s, puff.mirrored ? cell.mirrored : cell)
        }
        batch.commit()
    }
}
