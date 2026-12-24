import RealityKit
import UIKit
import simd

@MainActor final class RaceSkidRibbons {
    struct Node {
        var center = SIMD3<Float>(repeating: 0)
        var across = SIMD3<Float>(repeating: 0)
        var strength: Float = 0
        var born: Double = 0
        var joined = false
    }

    private struct Ribbon {
        let first: Int
        let count: Int
        var nodes: [Node]
        var head = 0
        var tip: Node?
        var direction = SIMD3<Float>(repeating: 0)
    }

    static let lifetime = 16.0
    static let spacing: Float = 0.42
    let batch: RaceQuadBatch
    private var ribbons = [Ribbon]()
    private var sweep = 0
    private var dirty = true

    init(cars: Int) throws {
        var first = 0
        for car in 0..<cars {
            let count = car == 0 ? 360 : 110
            for _ in 0..<2 {
                ribbons.append(Ribbon(first: first, count: count, nodes: Array(repeating: Node(), count: count)))
                first += count
            }
        }
        batch = try RaceQuadBatch(name: "tire.skids", capacity: max(1, first), material: RaceEffectMaterials.sprite("fx_skid.png", tint: .white), order: 1)
        for index in 0..<max(1, first) { batch.clear(index) }
        batch.set(max(1, first) - 1, .init(), .init(), .init(), .init())
    }

    func nodes(ribbon: Int) -> [Node] {
        guard ribbons.indices.contains(ribbon) else { return [] }
        let source = ribbons[ribbon]
        return (0..<source.count).map { source.nodes[(source.head + $0) % source.count] }.filter { $0.strength > 0 } + (source.tip.map { [$0] } ?? [])
    }

    func lift(_ ribbon: Int, clock: Double) {
        guard ribbons.indices.contains(ribbon), let tip = ribbons[ribbon].tip else { return }
        var last = tip
        last.strength = 0.001
        append(last, to: ribbon, clock: clock)
        ribbons[ribbon].tip = nil
        dirty = true
    }

    func clear() {
        for index in ribbons.indices {
            for node in ribbons[index].nodes.indices { ribbons[index].nodes[node] = Node() }
            for slot in 0..<ribbons[index].count { batch.clear(ribbons[index].first + slot) }
            ribbons[index].tip = nil
            ribbons[index].head = 0
        }
        dirty = true
    }

    func mark(_ ribbon: Int, at contact: SIMD3<Float>, up: SIMD3<Float>, width: Float, strength: Float, clock: Double) {
        guard ribbons.indices.contains(ribbon) else { return }
        dirty = true
        guard let tip = ribbons[ribbon].tip else {
            ribbons[ribbon].direction = .zero
            var start = Node(center: contact, across: .zero, strength: 0.001, born: clock, joined: false)
            append(start, to: ribbon, clock: clock)
            start.joined = true
            start.strength = strength
            ribbons[ribbon].tip = start
            return
        }
        let previous = last(of: ribbon)
        let travel = contact - previous.center
        let length = simd_length(travel)
        guard length < 8 else { ribbons[ribbon].tip = nil; return }
        guard length > 0.02 else { return }
        var direction = travel / length
        if simd_length_squared(ribbons[ribbon].direction) > 0 { direction = simd_normalize(direction + ribbons[ribbon].direction * 0.6) }
        let across = simd_normalize(simd_cross(up, direction)) * width * 0.5
        let blended = tip.strength + (strength - tip.strength) * min(1, length / 0.9)
        let node = Node(center: contact, across: across, strength: blended, born: clock, joined: true)
        if simd_length_squared(previous.across) == 0 {
            let slot = lastSlot(of: ribbon)
            ribbons[ribbon].nodes[slot].across = across
        }
        ribbons[ribbon].tip = node
        if length >= Self.spacing {
            ribbons[ribbon].direction = direction
            append(node, to: ribbon, clock: clock)
        } else {
            write(from: last(of: ribbon), to: node, slot: ribbons[ribbon].first + ribbons[ribbon].head, clock: clock)
        }
    }

    private func lastSlot(of ribbon: Int) -> Int { (ribbons[ribbon].head + ribbons[ribbon].count - 1) % ribbons[ribbon].count }
    private func last(of ribbon: Int) -> Node { ribbons[ribbon].nodes[lastSlot(of: ribbon)] }

    private func append(_ node: Node, to ribbon: Int, clock: Double) {
        let previous = last(of: ribbon)
        let slot = ribbons[ribbon].head
        ribbons[ribbon].nodes[slot] = node
        ribbons[ribbon].head = (slot + 1) % ribbons[ribbon].count
        if node.joined { write(from: previous, to: node, slot: ribbons[ribbon].first + slot, clock: clock) }
        else { batch.clear(ribbons[ribbon].first + slot) }
        batch.clear(ribbons[ribbon].first + ribbons[ribbon].head)
        ribbons[ribbon].nodes[ribbons[ribbon].head] = Node()
    }

    private func write(from a: Node, to b: Node, slot: Int, clock: Double) {
        let va = Self.shade(a, clock: clock), vb = Self.shade(b, clock: clock)
        batch.set(slot, .init(a.center - a.across, 0.01, va), .init(a.center + a.across, 0.99, va),
                  .init(b.center + b.across, 0.99, vb), .init(b.center - b.across, 0.01, vb))
    }

    private static func shade(_ node: Node, clock: Double) -> Float {
        let age = Float(max(0, min(1, (clock - node.born) / lifetime)))
        return 0.996 - 0.99 * min(1, node.strength) * (1 - age * age)
    }

    func update(clock: Double) {
        guard !ribbons.isEmpty else { return }
        let ribbon = sweep % ribbons.count
        sweep += 1
        for slot in 0..<ribbons[ribbon].count {
            let node = ribbons[ribbon].nodes[slot]
            guard node.strength > 0, node.joined else { continue }
            if clock - node.born > Self.lifetime {
                ribbons[ribbon].nodes[slot].strength = 0
                batch.clear(ribbons[ribbon].first + slot)
                dirty = true
                continue
            }
            let previous = ribbons[ribbon].nodes[(slot + ribbons[ribbon].count - 1) % ribbons[ribbon].count]
            if previous.strength > 0 { write(from: previous, to: node, slot: ribbons[ribbon].first + slot, clock: clock) }
            else { batch.clear(ribbons[ribbon].first + slot) }
            dirty = true
        }
        guard dirty else { return }
        batch.commit()
        dirty = false
    }
}
