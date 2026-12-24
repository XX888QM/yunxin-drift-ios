import RealityKit
import UIKit
import simd

@MainActor final class RaceShowroom {
    enum Mode { case home, garage, showcase }
    private(set) var vehicle: RaceVehicleModel
    private(set) var id: Int
    private var size: SIMD3<Float>
    private var yaw = portrait
    private var velocity: Float = 0
    private var held = false
    private var idle = 0.0
    private var mode = Mode.home
    private(set) var zoom: Float = 1
    private var elevation: Float = 0.145
    private var viewport = CGRect.zero
    private var stage = CGRect.zero
    private let camera: PerspectiveCamera
    private struct Framing {
        var target = SIMD3<Float>(0, 0.7, 0)
        var eye = SIMD3<Float>(0, 1.8, radius)
        var zoom: Float = 0.3
    }
    nonisolated private static let radius: Float = 9.4
    private static let portrait: Float = -1.14
    private var framing = Framing()
    private var goal = Framing()
    private var framed = false
    private var calm = UIAccessibility.isReduceMotionEnabled

    init(id: Int, vehicle: RaceVehicleModel, camera: PerspectiveCamera) {
        self.id = id
        self.vehicle = vehicle
        self.camera = camera
        size = Self.dimensions(of: vehicle)
        rotateCar()
    }

    private static func dimensions(of vehicle: RaceVehicleModel) -> SIMD3<Float> {
        let shell = vehicle.entity.findEntity(named: "race.car") ?? vehicle.entity
        return shell.visualBounds(relativeTo: vehicle.entity).extents
    }

    func replace(id: Int, paint: Int, in cars: Entity) throws {
        guard self.id != id else { return }
        let next = try RaceVehicleModel(id: id, paint: paint)
        size = Self.dimensions(of: next)
        vehicle.entity.removeFromParent()
        self.id = id
        vehicle = next
        if !calm {
            yaw -= 0.62
            velocity = 0.62 * 5.2
            held = false
            idle = 0
        }
        rotateCar()
        cars.addChild(next.entity)
        frameCar()
    }

    func layout(in bounds: CGRect, stage: CGRect, mode: Mode) {
        guard bounds != viewport || stage != self.stage || self.mode != mode else { return }
        viewport = bounds
        self.stage = stage
        if self.mode != mode {
            held = false
            idle = 0
            zoom = 1
            elevation = 0.145
        }
        self.mode = mode
        frameCar()
    }

    private func frameCar() {
        guard viewport.width > 0, viewport.height > 0, stage.width > 0, stage.height > 0 else { return }
        let still = mode == .showcase
        let height = still ? size.y * 0.43 : size.y * 0.5
        var next = Framing()
        next.target = [0, height, 0]
        next.eye = still ? next.target + SIMD3<Float>(0, sin(elevation), cos(elevation)) * Self.radius : [0, size.y * 0.55 + 1.04, Self.radius]
        let turns: [Float] = mode == .home ? [Self.portrait - 0.125, Self.portrait, Self.portrait + 0.125] : (0..<12).map { Float($0) * .pi / 12 }
        for _ in 0..<3 {
            let (low, high) = outline(from: next, turns: turns)
            let scale = min(Float(stage.width) / (high.x - low.x), Float(stage.height) / (high.y - low.y))
            next.zoom = Float(viewport.height) / (2 * scale)
            let wanted = SIMD2(Float(stage.midX - viewport.midX), Float(viewport.midY - stage.midY)) / scale
            let shift = (low + high) / 2 - wanted
            next.target.x += shift.x * Self.radius
            next.eye.x += shift.x * Self.radius
            next.target.y += shift.y * Self.radius
            if still { next.eye.y += shift.y * Self.radius }
        }
        next.zoom /= zoom
        goal = next
        if !framed || still && zoom != 1 || held { settle(1) }
        framed = true
    }

    private func outline(from view: Framing, turns: [Float]) -> (SIMD2<Float>, SIMD2<Float>) {
        let forward = simd_normalize(view.target - view.eye), right = simd_normalize(simd_cross(forward, [0, 1, 0])), up = simd_cross(right, forward)
        var low = SIMD2<Float>(repeating: .infinity), high = -low
        for turn in turns {
            for corner in 0..<8 {
                let side: Float = corner & 1 == 0 ? -0.5 : 0.5, end: Float = corner & 2 == 0 ? -0.46 : 0.46
                let point = SIMD3(side * size.x * cos(turn) + end * size.z * sin(turn), corner & 4 == 0 ? 0 : size.y,
                                  end * size.z * cos(turn) - side * size.x * sin(turn)) - view.eye
                let depth = simd_dot(point, forward), spot = SIMD2(simd_dot(point, right), simd_dot(point, up)) / depth
                low = simd_min(low, spot)
                high = simd_max(high, spot)
            }
        }
        return (low, high)
    }

    private func settle(_ share: Float) {
        framing.target += (goal.target - framing.target) * share
        framing.eye += (goal.eye - framing.eye) * share
        framing.zoom += (goal.zoom - framing.zoom) * share
        camera.camera.fieldOfViewInDegrees = 2 * atan(framing.zoom) * 180 / .pi
        camera.look(at: framing.target, from: framing.eye, relativeTo: nil)
    }

    private var arriving: Bool { abs(goal.zoom - framing.zoom) > 0.0002 || simd_distance(goal.eye, framing.eye) + simd_distance(goal.target, framing.target) > 0.002 }

    func drag(by radians: Float, tilt: Float) {
        held = true
        idle = 0
        velocity = 0
        yaw += radians
        rotateCar()
        if mode == .showcase {
            elevation = min(0.75, max(0.015, elevation + tilt))
            frameCar()
        }
    }

    func magnify(by scale: Float) {
        guard mode == .showcase, scale.isFinite, scale > 0 else { return }
        zoom = min(2.5, max(0.8, zoom * scale))
        velocity = 0
        frameCar()
    }

    func resetShowcase() {
        guard mode == .showcase else { return }
        velocity = 0
        zoom = 1
        yaw = Self.portrait
        elevation = 0.145
        rotateCar()
        frameCar()
    }

    func release(angularVelocity: Float) {
        held = false
        velocity = min(5, max(-5, angularVelocity))
    }

    func update(dt: Double, reduceMotion: Bool) {
        calm = reduceMotion
        if dt > 0, arriving { settle(reduceMotion ? 1 : 1 - Float(exp(-dt * 9))) }
        guard !held, dt > 0 else { return }
        if reduceMotion { velocity = 0; return }
        idle += dt
        if abs(velocity) > 0.001 {
            let damping = Float(exp(-dt * 5.2))
            yaw += velocity * (1 - damping) / 5.2
            velocity *= damping
        } else if idle > 3.5 && mode != .showcase {
            if mode == .garage {
                yaw += 0.16 * Float(dt) * min(1, Float(idle - 3.5))
            } else {
                let delta = Self.portrait + 0.125 * sin(Float(idle - 3.5) * 0.46) - yaw
                yaw += atan2(sin(delta), cos(delta)) * Float(1 - exp(-dt * 1.5))
            }
        } else { return }
        rotateCar()
    }

    private func rotateCar() {
        yaw = yaw.truncatingRemainder(dividingBy: .pi * 2)
        vehicle.entity.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0])
    }

    static func buildBay() throws -> Entity {
        let bay = Entity()
        bay.name = "showroom.bay"
        let white = UIColor(red: 0.82, green: 0.91, blue: 1, alpha: 1)
        let orange = UIColor(red: 1, green: 0.22, blue: 0.045, alpha: 1)
        var floor = RaceMaterials.paint(UIColor(white: 0.25, alpha: 1), metallic: 0.18, roughness: 0.39)
        if let concrete = try? TextureResource.load(named: "concrete_diff.jpg") {
            floor.baseColor = .init(tint: UIColor(red: 0.19, green: 0.21, blue: 0.245, alpha: 1), texture: .init(concrete))
        }
        var slab = RaceMesh()
        slab.quad([-24, -0.004, -10], [-24, -0.004, 14], [24, -0.004, 14], [24, -0.004, -10])
        bay.addChild(ModelEntity(mesh: try slab.resource(name: "studio.floor"), materials: [floor]))

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2048, height: 640), format: format).image { ctx in
            let cg = ctx.cgContext
            let stops = [UIColor(red: 0.055, green: 0.065, blue: 0.085, alpha: 1),
                         UIColor(red: 0.14, green: 0.17, blue: 0.22, alpha: 1),
                         UIColor(red: 0.42, green: 0.46, blue: 0.52, alpha: 1),
                         UIColor(red: 0.23, green: 0.26, blue: 0.30, alpha: 1)]
            let rgb = CGColorSpaceCreateDeviceRGB()
            if let falloff = CGGradient(colorsSpace: rgb, colors: stops.map(\.cgColor) as CFArray, locations: [0, 0.50, 0.96, 1]) {
                cg.drawLinearGradient(falloff, start: .zero, end: CGPoint(x: 0, y: 640), options: [])
            }
            cg.saveGState()
            cg.translateBy(x: 1100, y: 599)
            cg.scaleBy(x: 1, y: 0.53)
            if let pool = CGGradient(colorsSpace: rgb, colors: [white.withAlphaComponent(0.68).cgColor, white.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1]) {
                cg.drawRadialGradient(pool, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 485, options: [])
            }
            cg.restoreGState()
            for x in stride(from: 64, to: 2048, by: 128) {
                UIColor.black.withAlphaComponent(0.17).setFill()
                ctx.fill(CGRect(x: x, y: 0, width: 2, height: 640))
                UIColor.white.withAlphaComponent(0.11).setFill()
                ctx.fill(CGRect(x: x + 2, y: 0, width: 1, height: 640))
            }
            cg.concatenate(CGAffineTransform(a: 1, b: 0, c: -0.47, d: 1, tx: 300, ty: 0))
            for start in [714, 1322] {
                cg.saveGState()
                cg.setShadow(offset: CGSize(width: 4, height: 0), blur: 25, color: UIColor.black.withAlphaComponent(0.75).cgColor)
                UIColor(red: 0.075, green: 0.085, blue: 0.105, alpha: 1).setFill()
                ctx.fill(CGRect(x: start, y: 0, width: 76, height: 640))
                cg.restoreGState()
                for dx in stride(from: 4, to: 72, by: 8) {
                    UIColor.black.withAlphaComponent(0.4).setFill()
                    ctx.fill(CGRect(x: start + dx, y: 0, width: 3, height: 640))
                }
                let light = start < 1000 ? white : orange
                cg.saveGState()
                cg.setShadow(offset: .zero, blur: 24, color: light.cgColor)
                light.setFill()
                ctx.fill(CGRect(x: start + 77, y: 0, width: 6, height: 640))
                ctx.fill(CGRect(x: start + 88, y: 0, width: 2, height: 640))
                cg.restoreGState()
            }
        }
        var wall = UnlitMaterial(color: .darkGray)
        if let cgImage = image.cgImage,
           let texture = try? TextureResource.generate(from: cgImage, options: .init(semantic: .color)) {
            wall.color = .init(tint: .white, texture: .init(texture))
        }
        let backdrop = ModelEntity(mesh: .generatePlane(width: 25.6, height: 8), materials: [wall])
        backdrop.position = [0, 3.98, -6.4]
        bay.addChild(backdrop)

        var trim = RaceMesh(), inlay = RaceMesh(), lines = RaceMesh()
        trim.box(center: [0, 0.057, -6.36], size: [26, 0.12, 0.08])
        lines.box(center: [0, 0.14, -6.36], size: [26, 0.018, 0.085])
        for index in -6...6 {
            let x = Float(index) * 2
            trim.box(center: [x, -0.004, 0], size: [0.007, 0.003, 14])
            trim.box(center: [0, -0.004, x], size: [24, 0.003, 0.007])
        }
        for side: Float in [-1, 1] {
            for i in 0..<14 {
                let x = side * (2.9 + Float(i) * 0.095)
                inlay.orientedBox(center: [x, 0, 0.0], size: [0.036, 0.005, 0.44],
                                 right: [0.91, 0, 0.414], forward: [-0.414, 0, 0.91])
            }
        }
        let graphite = RaceMaterials.paint(UIColor(white: 0.072, alpha: 1), metallic: 0.35, roughness: 0.5)
        for (mesh, name, mat) in [(trim, "reveals", graphite), (lines, "strip", RaceMaterials.glow(white, intensity: 0.65)),
                                  (inlay, "datum", RaceMaterials.glow(orange, intensity: 0.55))] {
            bay.addChild(ModelEntity(mesh: try mesh.resource(name: "studio." + name), materials: [mat]))
        }
        for (inner, outer) in [(3.05 as Float, 3.065 as Float), (3.12, 3.17)] {
            let ring = RaceMesh.ring(inner: inner, outer: outer, height: -0.0035, segments: 192)
            bay.addChild(ModelEntity(mesh: try ring.resource(name: "studio.seam"), materials: [graphite]))
        }
        return bay
    }
}
