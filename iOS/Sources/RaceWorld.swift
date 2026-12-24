import RealityKit
import UIKit
import simd

@MainActor final class RaceWorld {
    let view: ARView
    let root = AnchorEntity(world: .zero)
    private let camera = PerspectiveCamera()
    private let light = DirectionalLight()
    private let cars = Entity()
    private let chase: RaceChaseCamera
    private let lights: RaceRenderLights
    private var stage: RaceStage?
    private var pickups: RacePickups?
    private var effects: RaceEffects?
    private var bay: Entity?
    private var vehicles = [RaceVehicleModel]()
    private var environments = [String: EnvironmentResource]()
    var reduceMotion = UIAccessibility.isReduceMotionEnabled
    private var showroom: RaceShowroom?
    private var surveying = false
    private(set) var activeTrackID: Int?
    var scenicFeatureCount: Int { stage?.featureCount ?? 0 }
    var sceneLandmarks: Set<String> { stage?.landmarks ?? [] }
    let post = RacePostProcess()
    var paintForVehicle: (Int) -> Int = { RacePaint.factory(for: $0) }
    var shot: RaceChaseCamera.Shot {
        get { chase.shot }
        set { chase.shot = newValue }
    }

    func repaint(_ index: Int) { showroom?.vehicle.applyPaint(index) }

    init(view: ARView) {
        self.view = view
        chase = RaceChaseCamera(camera: camera)
        let post = post
        view.renderCallbacks.prepareWithDevice = { device in
            DispatchQueue.global(qos: .userInitiated).async { post.prepare(device: device) }
        }
        view.renderCallbacks.postProcess = { post.encode($0) }
        view.automaticallyConfigureSession = false
        view.renderOptions.insert(.disableDepthOfField)
        view.renderOptions.insert(.disableMotionBlur)
        view.environment.background = .color(UIColor(red: 0.035, green: 0.045, blue: 0.06, alpha: 1))
        camera.camera.fieldOfViewInDegrees = RaceFeel.restFieldOfView
        camera.camera.near = 0.1
        camera.camera.far = 1800
        root.addChild(camera)
        root.addChild(cars)
        light.light.intensity = 3_000
        light.light.color = UIColor(red: 1, green: 0.97, blue: 0.92, alpha: 1)
        var shadow = DirectionalLightComponent.Shadow()
        shadow.shadowProjection = .automatic(maximumDistance: 18)
        if #available(iOS 27.0, *) { shadow.cascades = .fixed(1) }
        light.shadow = shadow
        light.look(at: .zero, from: [40, 65, 25], relativeTo: nil)
        root.addChild(light)
        lights = RaceRenderLights(sun: light)
        view.scene.addAnchor(root)
    }

    func refreshReduceMotion() {
        reduceMotion = UIAccessibility.isReduceMotionEnabled
    }

    func orbitShowroom(by deltaRadians: Float, tilt: Float = 0) {
        showroom?.drag(by: deltaRadians, tilt: tilt)
    }

    func magnifyShowroom(by scale: Float) { showroom?.magnify(by: scale) }
    func resetShowcase() { showroom?.resetShowcase() }
    var showcaseZoomText: String { "\(Int(((showroom?.zoom ?? 1) * 100).rounded()))%" }

    func releaseShowroom(velocity: Float) {
        showroom?.release(angularVelocity: velocity)
    }

    func layoutShowroom(_ layout: RaceLayout, mode: RaceShowroom.Mode) {
        matchRenderScale()
        showroom?.layout(in: layout.bounds, stage: layout.stageRect, mode: mode)
    }

    func showGarage(vehicleID: Int) throws {
        if let showroom {
            try showroom.replace(id: vehicleID, paint: paintForVehicle(vehicleID), in: cars)
            return
        }
        let vehicle = try RaceVehicleModel(id: vehicleID, paint: paintForVehicle(vehicleID))
        let nextBay = try RaceShowroom.buildBay()
        clearWorld()
        view.environment.background = .color(RaceUI.background)
        view.environment.lighting.resource = environment("race_studio")
        view.environment.lighting.intensityExponent = 0.15
        lights.showStudio(from: [-4, 7, 3], intensity: 2_000, color: UIColor(red: 1, green: 0.97, blue: 0.93, alpha: 1))
        root.addChild(nextBay)
        bay = nextBay
        cars.addChild(vehicle.entity)
        showroom = RaceShowroom(id: vehicleID, vehicle: vehicle, camera: camera)
        layoutShowroom(RaceLayout(bounds: view.bounds, safeInsets: view.safeAreaInsets), mode: .home)
        post.showStudio(RaceAtmosphere.showroom, camera: camera.transformMatrix(relativeTo: nil))
    }

    func showTrack(_ race: RaceSimulation) throws {
        clearWorld()
        matchRenderScale()
        activeTrackID = race.track.id
        let nextStage = try RaceStage(track: race.track)
        let nextPickups = try RacePickups(race: race)
        stage = nextStage
        pickups = nextPickups
        root.addChild(nextStage.root)
        root.addChild(nextPickups.root)
        light(nextStage.atmosphere)
        let own = paintForVehicle(race.player.vehicleID)
        let paints = [own] + RaceRival.paints(for: race.track.rivals, avoiding: own)
        for (car, paint) in zip([race.player] + (race.mode == .circuit ? race.opponents : []), paints) {
            let vehicle = try RaceVehicleModel(id: car.vehicleID, paint: paint)
            cars.addChild(vehicle.entity)
            vehicles.append(vehicle)
        }
        if post.qualityLevel < 2 {
            for vehicle in vehicles.dropFirst() { RaceStage.silenceSceneryShadows(vehicle.entity) }
        }
        let nextEffects = RaceEffects(camera: camera, space: root, carCount: vehicles.count)
        effects = nextEffects
        root.addChild(nextEffects.root)
        update(simulation: race, dt: 0)
    }

    func resetChase() {
        chase.reset()
        effects?.reset()
        pickups?.refresh()
    }

    func update(simulation: RaceSimulation?, dt: Double) {
        if let showroom {
            showroom.update(dt: dt, reduceMotion: reduceMotion)
            post.showStudio(RaceAtmosphere.showroom, camera: camera.transformMatrix(relativeTo: nil))
            return
        }
        guard let race = simulation, let stage else { return }
        let field = [race.player] + (race.mode == .circuit ? race.opponents : [])
        for (index, car) in field.enumerated() where index < vehicles.count {
            let model = vehicles[index]
            let road = race.track.sample(at: car.lastAlong)
            model.entity.position = flat(car.position, height: Float(road.height) + 0.025)
            let incline = simd_quatf(angle: -Float(atan(road.grade)), axis: flat(road.right))
            model.entity.orientation = incline * simd_quatf(angle: Float(car.heading), axis: [0, 1, 0])
            let driving = race.phase == .racing && dt > 0
            model.animate(speed: car.speed, steering: car.steering, slip: car.slip, braking: car.braking,
                          boost: driving && car.boosting, dt: dt, reduceMotion: reduceMotion, restrained: index > 0,
                          rollingSpeed: simd_dot(car.velocity, car.forward), cornerLoad: car.cornerLoad)
        }
        if let lead = vehicles.first { lights.follow(lead.entity.position, heading: Float(race.player.heading)) }
        chase.reduceMotion = reduceMotion
        chase.update(race, terrain: stage.ground, dt: dt)
        pickups?.update(race, dt: dt)
        if case .survey(let share) = chase.shot {
            surveying = true
            stage.cull(from: race.track.sample(at: share * race.track.length).position)
        } else if surveying {
            surveying = false
            stage.cull(from: race.player.position)
        }
        effects?.reduceMotion = reduceMotion
        effects?.update(race, field: field, vehicles: vehicles, dt: dt)
        post.showRace(RacePostFrame(race: race, atmosphere: stage.atmosphere, camera: camera, reduceMotion: reduceMotion, dt: dt))
    }

    private func matchRenderScale() {
        let native = view.window?.screen.scale ?? view.traitCollection.displayScale
        guard native > 0, view.bounds.width > 0 else { return }
        let scale = RaceRenderBudget.renderScale(level: post.qualityLevel, points: view.bounds.size, native: native)
        if abs(view.contentScaleFactor - scale) > 0.01 { view.contentScaleFactor = scale }
    }

    private func light(_ atmosphere: RaceAtmosphere) {
        let lighting = environment(atmosphere.environment)
        view.environment.lighting.resource = lighting
        view.environment.lighting.intensityExponent = atmosphere.lightingExponent
        if atmosphere.showsSkybox, let lighting {
            view.environment.background = .skybox(lighting)
        } else {
            view.environment.background = .color(atmosphere.sky)
        }
        lights.showTrack(atmosphere)
    }

    private func environment(_ name: String) -> EnvironmentResource? {
        if let cached = environments[name] { return cached }
        let resource = try? EnvironmentResource.load(named: name)
        environments[name] = resource
        return resource
    }

    private func clearWorld() {
        showroom = nil
        activeTrackID = nil
        bay?.removeFromParent()
        stage?.root.removeFromParent()
        pickups?.root.removeFromParent()
        effects?.root.removeFromParent()
        bay = nil
        stage = nil
        pickups = nil
        effects = nil
        cars.children.removeAll()
        vehicles.removeAll()
        chase.reset()
    }

    private func flat(_ vector: SIMD2<Double>, height: Float = 0) -> SIMD3<Float> { [Float(vector.x), height, Float(vector.y)] }
}
