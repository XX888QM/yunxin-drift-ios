import RealityKit
import UIKit
import simd

struct RaceReach: Hashable {
    var near: Float
    var far: Float
    static let detail = RaceReach(near: 0, far: 110)
    static let close = RaceReach(near: 0, far: 190)
    static let standard = RaceReach(near: 0, far: 340)
    static let distant = RaceReach(near: 0, far: 700)
    static let always = RaceReach(near: 0, far: .infinity)

    func beyond(to limit: Float = .infinity) -> RaceReach { RaceReach(near: far, far: limit) }
}

struct RaceFinish {
    let name: String
    let material: any RealityKit.Material
    var layered = false
    var cards = false
    var worldTiled: Float?
}

struct RaceSpot {
    let position: SIMD2<Double>
    let along: Double
    let lateral: Double
    let distance: Double
    let index: Int
    let ground: SIMD3<Float>
    var side: Double { lateral < 0 ? -1 : 1 }
}

@MainActor final class RaceStage {
    static weak var live: RaceStage?
    let root = Entity()
    let track: RaceTrack
    let ground: RaceTerrain
    let lane: RaceLane
    let atmosphere: RaceAtmosphere
    let style: RaceRoadStyle
    let shade: RaceShadeMap
    var featureCount = 0
    var landmarks = Set<String>()
    var gantry: RaceGantry?
    private var canopies = [RaceCanopy]()
    var signs = [SIMD2<Double>]()
    var pits: (from: Double, to: Double, side: Double)?

    private struct BatchKey: Hashable {
        let finish: String
        let section: Int
        let reach: RaceReach
    }
    private struct Layer: Hashable {
        let finish: String
        let reach: RaceReach
    }
    private struct GroupKey: Hashable {
        let sections: ClosedRange<Int>
        let reach: RaceReach
    }
    private struct Group {
        let entity: Entity
        let reach: RaceReach
        let sections: ClosedRange<Int>
        var shown: Bool
    }
    private struct Flock {
        let entity: Entity
        let members: [Int]
    }
    private var finishes = [String: RaceFinish]()
    private var batches = [BatchKey: RaceKitMesh]()
    private var groups = [Group]()
    private var groupIndex = [GroupKey: Int]()
    private var flocks = [Flock]()
    private var markers = [[SIMD2<Float>]]()
    private var nextCull = 0.0
    private var clock = 0.0
    private var sealed = false
    private static var props = [String: Entity?]()
    private static let sectionLength = 64.0
    private static let runTriangles = 14_000
    private static let flockSpan = 5
    private static let palette = "kit.paint"
    static let groundInkName = "kit.groundprint"

    init(track: RaceTrack) throws {
        self.track = track
        ground = RaceTerrain(track: track)
        lane = ground.lane
        atmosphere = .make(for: track)
        style = .make(for: track)
        shade = RaceShadeMap(lane: lane, sun: atmosphere.sunDirection)
        root.name = "stage"
        let sections = max(1, Int((track.length / Self.sectionLength).rounded()))
        markers = (0..<sections).map { section in
            (0...4).map { part in
                let spot = lane.frame(at: (Double(section) + Double(part) / 4) * track.length / Double(sections)).position
                return SIMD2(Float(spot.x), Float(spot.y))
            }
        }
        if track.id == RaceTrack.arena.id {
            try buildPad()
        } else {
            try buildCircuit()
        }
        try seal()
        shade.settle()
        Self.silenceSceneryShadows(root)
        hangCanopies()
        Self.live = self
    }

    private func buildCircuit() throws {
        shade.layVerge(reach: style.vergeReach)
        shade.layRubber()
        shade.layPatches(seed: track.id + 3)
        try buildRoadside()
        try buildStart()
        switch track.theme {
        case .coast:
            try layCoast()
            try makeCoast(track, ground: ground)
        case .alpine:
            try layAlpine()
            try makeAlpine(track, ground: ground)
        case .city:
            try layCity()
            try makeCity(track, ground: ground)
        case .desert:
            try layDesert()
            try makeDesert(track, ground: ground)
        case .harbor:
            try layHarbor()
            try makeHarbor(track, ground: ground)
        }
        try buildRoad()
        try buildGround()
        layPitLane()
        if track.theme == .coast { try dressCoast() }
    }

    func update(_ race: RaceSimulation, dt: Double) {
        clock += dt
        gantry?.show(race)
        for (canopy, car) in zip(canopies, [race.player] + (race.mode == .circuit ? race.opponents : [])) { canopy.cover(car, road: track.sample(at: car.lastAlong)) }
        guard clock >= nextCull || dt == 0 else { return }
        nextCull = clock + 0.12
        cull(from: race.player.position)
    }

    private func hangCanopies() {
        guard !atmosphere.night else { return }
        let sun = simd_normalize(atmosphere.sunDirection)
        guard let veil = shade.veil(sun: sun) else { return }
        canopies = (0...track.rivals.count).map { _ in RaceCanopy(sun: sun, material: veil) }
        for canopy in canopies { root.addChild(canopy.root) }
    }

    func cull(from spot: SIMD2<Double>) {
        let eye = SIMD2<Float>(Float(spot.x), Float(spot.y))
        let distances = markers.map { points in points.reduce(Float.infinity) { min($0, simd_distance_squared($1, eye)) }.squareRoot() }
        for index in groups.indices {
            let group = groups[index]
            let distance = distances[group.sections].min() ?? 0, slack: Float = group.shown ? 6 : -6
            let shown = distance < group.reach.far + slack && (group.reach.near == 0 || distance >= group.reach.near - slack)
            if shown != group.shown {
                groups[index].shown = shown
                group.entity.isEnabled = shown
            }
        }
        for flock in flocks {
            let whole = flock.members.allSatisfy { groups[$0].shown }
            flock.entity.isEnabled = whole
            for member in flock.members { groups[member].entity.isEnabled = groups[member].shown && !whole }
        }
    }

    func light(at spot: SIMD2<Double>) -> Float { shade.sample(spot) }

    func section(at along: Double) -> Int {
        let wrapped = (along.truncatingRemainder(dividingBy: track.length) + track.length).truncatingRemainder(dividingBy: track.length)
        return min(markers.count - 1, Int(wrapped / track.length * Double(markers.count)))
    }

    func finish(_ name: String, layered: Bool = false, cards: Bool = false, worldTiled: Float? = nil, _ make: () -> any RealityKit.Material) -> RaceFinish {
        if let known = finishes[name] { return known }
        let finish = RaceFinish(name: name, material: make(), layered: layered || cards, cards: cards, worldTiled: worldTiled)
        finishes[name] = finish
        return finish
    }

    private func inPitLane(_ hit: RaceSpot) -> Bool {
        guard let pits, hit.side == pits.side, hit.distance < 22 else { return false }
        return hit.along < pits.to || hit.along > track.length + pits.from
    }

    func draw(_ finish: RaceFinish, along: Double, reach: RaceReach = .standard, _ body: (inout RaceKitMesh) -> Void) {
        if shade.muted {
            var spare = RaceKitMesh()
            return body(&spare)
        }
        body(&batches[BatchKey(finish: finish.name, section: section(at: along), reach: reach), default: RaceKitMesh()])
    }

    func draw(_ finish: RaceFinish, at spot: SIMD2<Double>, reach: RaceReach = .standard, _ body: (inout RaceKitMesh) -> Void) {
        draw(finish, along: lane.locate(spot).along, reach: reach, body)
    }

    func run(_ finish: RaceFinish, from: Double, to: Double, step: Double = 4, reach: RaceReach = .standard, _ body: (inout RaceKitMesh, [RaceLane.Frame]) -> Void) {
        guard to > from else { return }
        let size = track.length / Double(markers.count)
        var start = from
        while start < to - 0.01 {
            let end = min(to, (((start + 0.001) / size).rounded(.down) + 1) * size)
            var frames = [lane.frame(at: start)]
            var along = start
            while along < end - 0.01 {
                let bend = abs(lane.frame(at: along + step / 2).curvature)
                along = min(end, along + (bend > 0.006 ? min(step, 2) : step))
                frames.append(lane.frame(at: along))
            }
            for index in frames.indices { frames[index].along = index == 0 ? start : frames[index].along }
            draw(finish, along: (start + end) / 2, reach: reach) { body(&$0, frames) }
            start = end
        }
    }

    func fix(_ mesh: RaceKitMesh, _ finish: RaceFinish, name: String? = nil, to parent: Entity? = nil) throws {
        guard !mesh.isEmpty else { return }
        var mesh = mesh
        let layered = finish.material is PhysicallyBasedMaterial || finish.material is UnlitMaterial ? false : finish.layered
        if !layered, let scale = finish.worldTiled { mesh.uvs = mesh.positions.map { [$0.x * scale, $0.z * scale] } }
        if finish.cards { mesh.doubleSided() }
        let title = name ?? finish.name
        let resource = try layered ? mesh.layered(name: title) : mesh.resource(name: title)
        let entity = ModelEntity(mesh: resource, materials: [finish.material])
        entity.name = title
        (parent ?? root).addChild(entity)
    }

    private func group(_ sections: ClosedRange<Int>, _ reach: RaceReach) -> Entity {
        if reach == .always { return root }
        let key = GroupKey(sections: sections, reach: reach)
        if let index = groupIndex[key] { return groups[index].entity }
        let entity = Entity()
        entity.isEnabled = reach.near == 0
        root.addChild(entity)
        groupIndex[key] = groups.count
        groups.append(Group(entity: entity, reach: reach, sections: sections, shown: entity.isEnabled))
        return entity
    }

    private func pourPalette() {
        let solids = finishes.values.filter { finish in
            guard !finish.layered, let solid = finish.material as? PhysicallyBasedMaterial else { return false }
            return ["kit.", "guard.", "pace.", "circuit.", "checker", "curb.", "pad."].contains { finish.name.hasPrefix($0) } && RaceSurfaces.isPlain(solid)
        }.sorted { $0.name < $1.name }
        guard solids.count > 1 else { return }
        let material = RaceSurfaces.palette(solids.compactMap { $0.material as? PhysicallyBasedMaterial }, name: "\(Self.palette).\(track.id)")
        finishes[Self.palette] = RaceFinish(name: Self.palette, material: material)
        for (index, solid) in solids.enumerated() {
            let swatch = SIMD2<Float>((Float(index) + 0.5) / Float(solids.count), 0.5)
            for key in batches.keys.filter({ $0.finish == solid.name }).sorted(by: { ($0.section, $0.reach.far) < ($1.section, $1.reach.far) }) {
                guard var mesh = batches.removeValue(forKey: key) else { continue }
                mesh.uvs = Array(repeating: swatch, count: mesh.uvs.count)
                batches[BatchKey(finish: Self.palette, section: key.section, reach: key.reach), default: RaceKitMesh()].join(mesh)
            }
        }
    }

    private func gather(_ keys: [BatchKey], _ finish: RaceFinish, into distant: inout [GroupKey: Entity]) throws {
        for (block, members) in Dictionary(grouping: keys, by: { $0.section / Self.flockSpan }) {
            let key = GroupKey(sections: block * Self.flockSpan...block * Self.flockSpan + Self.flockSpan - 1, reach: members[0].reach)
            let entity = distant[key] ?? Entity()
            entity.isEnabled = false
            if distant.updateValue(entity, forKey: key) == nil { root.addChild(entity) }
            var whole = RaceKitMesh()
            for member in members.sorted(by: { $0.section < $1.section }) { if let mesh = batches[member] { whole.join(mesh) } }
            try fix(whole, finish, to: entity)
        }
    }

    private func seal() throws {
        guard !sealed else { return }
        sealed = true
        pourPalette()
        let ink = finishes[Self.groundInkName] == nil ? nil : shadedInk()
        if let ink { finishes[Self.groundInkName] = RaceFinish(name: Self.groundInkName, material: ink, layered: true, cards: true) }
        let layers = Dictionary(grouping: batches.keys) { Layer(finish: $0.finish, reach: $0.reach) }
        var distant = [GroupKey: Entity]()
        let handovers = Set(layers.keys.filter { $0.reach.near > 0 }.map { Layer(finish: $0.finish, reach: RaceReach(near: 0, far: $0.reach.near)) })
        for (layer, keys) in layers.sorted(by: { ($0.key.finish, $0.key.reach.far) < ($1.key.finish, $1.key.reach.far) }) {
            guard let finish = finishes[layer.finish] else { continue }
            let alone = layer.reach.near > 0 || handovers.contains(layer)
            let span = alone ? 1 : layer.reach == .always ? markers.count : max(1, Int(layer.reach.far / 62)), budget = layer.finish == Self.palette ? Self.runTriangles * 2 : Self.runTriangles
            var run = RaceKitMesh(), first = 0, last = 0
            if layer.reach.near > 0 { try gather(keys, finish, into: &distant) }
            func flush() throws {
                if layer.finish == Self.groundInkName, ink == nil {
                    for index in run.positions.indices { run.extras[index].y = light(at: SIMD2(Double(run.positions[index].x), Double(run.positions[index].z))) }
                }
                try fix(run, finish, to: group(first...last, layer.reach))
            }
            for key in keys.sorted(by: { $0.section < $1.section }) {
                guard let mesh = batches.removeValue(forKey: key) else { continue }
                if !run.isEmpty, key.section - first >= span || run.triangleCount + mesh.triangleCount > budget {
                    try flush()
                    run = RaceKitMesh()
                }
                if run.isEmpty { first = key.section }
                last = key.section
                run.join(mesh)
            }
            try flush()
        }
        flocks = distant.map { key, entity in Flock(entity: entity, members: key.sections.compactMap { groupIndex[GroupKey(sections: $0...$0, reach: key.reach)] }) }
    }

    func scatter(_ count: Int, seed: Int, from: Double = 0, to: Double? = nil, side: Double = 0, offset: ClosedRange<Double>, spacing: Double = 3,
                 clearance: Double = 10.4, where rule: ((RaceSpot) -> Bool)? = nil, _ body: (RaceSpot, inout RaceDice) -> Void) {
        var dice = RaceDice(seed &* 7_919 &+ track.id)
        var taken = [SIMD2<Int>: [SIMD2<Double>]]()
        let end = to ?? track.length, size = max(0.5, spacing)
        var made = 0
        for _ in 0..<(count * 4) where made < count {
            let along = dice.roll(from, end)
            let sign = side == 0 ? (dice.roll() < 0.5 ? -1.0 : 1.0) : side
            let spread = dice.roll()
            let lateral = sign * (offset.lowerBound + (offset.upperBound - offset.lowerBound) * spread * (0.45 + 0.55 * spread))
            let spot = lane.frame(at: along).plan(lateral)
            let hit = lane.locate(spot)
            guard hit.distance >= max(clearance, 9.6) else { continue }
            let cell = SIMD2(Int((spot.x / size).rounded(.down)), Int((spot.y / size).rounded(.down)))
            var crowded = false
            for dx in -1...1 {
                for dy in -1...1 where !crowded {
                    crowded = taken[cell &+ SIMD2(dx, dy)]?.contains { simd_distance_squared($0, spot) < size * size } ?? false
                }
            }
            guard !crowded else { continue }
            let place = RaceSpot(position: spot, along: hit.along, lateral: hit.lateral, distance: hit.distance, index: made,
                                 ground: flat(spot, height: Float(ground.height(at: spot, hit: hit))))
            guard rule?(place) ?? true else { continue }
            taken[cell, default: []].append(spot)
            made += 1
            shade.muted = inPitLane(place)
            body(place, &dice)
            shade.muted = false
        }
    }

    func facing(from spot: SIMD2<Double>, toward target: SIMD2<Double>) -> Float {
        let direction = target - spot
        return Float(atan2(direction.x, direction.y))
    }

    func prop(_ name: String) -> Entity? {
        if let cached = Self.props[name] { return cached }
        let entity = try? Entity.load(named: "\(name).usdz")
        entity?.name = name
        Self.props[name] = entity
        return entity
    }

    func rockSurface(_ tint: UIColor) -> PhysicallyBasedMaterial {
        RaceSurfaces.textured("rock_diff.jpg", relief: "ground_rock_norm.jpg", tint: tint, roughness: 1)
    }

    static func silenceSceneryShadows(_ entity: Entity) {
        if entity.components[ModelComponent.self] != nil, !keepsShadow(entity.name) {
            entity.components.set(DynamicLightShadowComponent(castsShadow: false))
        }
        for child in entity.children { silenceSceneryShadows(child) }
    }

    static func keepsShadow(_ name: String) -> Bool { name == "terrain" || name == "road.asphalt" || name == "road.verge" }

    func flat(_ vector: SIMD2<Double>, height: Float = 0) -> SIMD3<Float> { [Float(vector.x), height, Float(vector.y)] }

    func onGround(_ spot: SIMD2<Double>, _ ground: RaceTerrain, height: Float) -> SIMD3<Float> {
        flat(spot, height: Float(ground.height(at: spot)) + height)
    }
}
