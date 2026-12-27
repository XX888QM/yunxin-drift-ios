import XCTest
import RealityKit
import simd
@testable import YunxinDrift

@MainActor final class RaceWorldQualityTests: XCTestCase {
    func testShowroomKeepsTheBayAndViewingAngleWhenSwitchingCars() throws {
        let view = ARView(frame: CGRect(x: 0, y: 0, width: 852, height: 393), cameraMode: .nonAR, automaticallyConfigureSession: false)
        let world = RaceWorld(view: view)
        XCTAssertNoThrow(try EnvironmentResource.load(named: "race_studio"))
        try world.showGarage(vehicleID: 0)
        let bay = try XCTUnwrap(world.root.findEntity(named: "showroom.bay"))
        let first = try XCTUnwrap(world.root.findEntity(named: "vehicle.0"))
        world.orbitShowroom(by: 0.62)
        world.releaseShowroom(velocity: 2.1)
        let angle = first.orientation
        world.reduceMotion = true
        world.update(simulation: nil, dt: 0.12)
        XCTAssertEqual(first.orientation.vector, angle.vector)
        try world.showGarage(vehicleID: 0)
        XCTAssertTrue(first === world.root.findEntity(named: "vehicle.0"))
        try world.showGarage(vehicleID: 3)
        let next = try XCTUnwrap(world.root.findEntity(named: "vehicle.3"))
        XCTAssertEqual(next.orientation.vector, angle.vector)
        XCTAssertTrue(bay === world.root.findEntity(named: "showroom.bay"))
        XCTAssertNil(world.root.findEntity(named: "vehicle.0"))
        let free = RaceSimulation(trackID: 0, mode: .free, vehicleID: 3, upgrades: UpgradeState())
        try world.showTrack(free)
        XCTAssertNil(world.root.findEntity(named: "showroom.bay"))
        XCTAssertNil(world.root.findEntity(named: "coin"))
        XCTAssertNil(world.root.findEntity(named: "circuit.start"))
        try world.showGarage(vehicleID: 3)
        XCTAssertNotNil(world.root.findEntity(named: "showroom.bay"))
        XCTAssertNil(world.activeTrackID)
    }

    func testGridCameraSettlesBeforeGoAndHonorsReducedMotion() throws {
        let world = RaceWorld(view: ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false))
        let race = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        world.reduceMotion = false
        try world.showTrack(race)
        let camera = try XCTUnwrap(world.root.children.compactMap { $0 as? PerspectiveCamera }.first)
        let start = camera.position
        for _ in 0..<150 { race.step(1 / 60, input: RaceInput()); world.update(simulation: race, dt: 1 / 60) }
        XCTAssertEqual(race.phase, .countdown)
        XCTAssertGreaterThan(simd_distance(start, camera.position), 1.5)
        let settled = camera.position
        world.reduceMotion = true
        try world.showTrack(RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState()))
        XCTAssertLessThan(simd_distance(camera.position, settled), 0.002)
    }

    func testChaseCameraSmoothsTurnsAndSnapsAfterReset() throws {
        let view = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        let world = RaceWorld(view: view)
        let race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
        try world.showTrack(race)
        let camera = try XCTUnwrap(world.root.children.compactMap { $0 as? PerspectiveCamera }.first)
        let dt = 1.0 / 60
        for _ in 0..<300 {
            race.step(dt, input: RaceInput(throttle: 1))
            world.update(simulation: race, dt: dt)
        }
        let straight = camera.orientation
        for _ in 0..<42 { race.step(dt, input: RaceInput(steering: 0.7, throttle: 1, drift: true)) }
        world.update(simulation: race, dt: dt)
        let firstTurnFrame = camera.orientation
        let firstTurnPosition = camera.position
        world.update(simulation: race, dt: 0)
        XCTAssertEqual(camera.orientation.vector, firstTurnFrame.vector)
        XCTAssertEqual(camera.position, firstTurnPosition)

        world.resetChase()
        world.update(simulation: race, dt: 0)
        let fullTurn = 2 * acos(min(1, abs(simd_dot(straight.vector, camera.orientation.vector))))
        let easedTurn = 2 * acos(min(1, abs(simd_dot(straight.vector, firstTurnFrame.vector))))
        XCTAssertGreaterThan(fullTurn, 0.12)
        XCTAssertLessThan(easedTurn, fullTurn * 0.4)

        race.resetCar()
        world.resetChase()
        world.update(simulation: race, dt: 0)
        let offset = SIMD2(Double(camera.position.x), Double(camera.position.z)) - race.player.position
        XCTAssertLessThan(simd_dot(offset, race.player.forward), -5)
        XCTAssertLessThan(abs(simd_dot(offset, SIMD2(race.player.forward.y, -race.player.forward.x))), 0.01)
    }

    func testChaseCameraFramesEveryCarBelowTheRoadPreview() throws {
        let dt = 1.0 / 60
        for id in VehicleSkin.catalog.indices {
            let car = try RaceVehicleModel(id: id)
            let model = try XCTUnwrap(car.entity.findEntity(named: "race.car"))
            let body = model.visualBounds(relativeTo: car.entity)
            let race = RaceSimulation(trackID: 0, mode: .free, vehicleID: id, upgrades: UpgradeState())
            let rig = RaceChaseCamera(camera: PerspectiveCamera())
            for _ in 0..<180 { race.step(dt, input: RaceInput()) }
            rig.update(race, terrain: nil, dt: 0)
            for (frames, boosting) in [(0, false), (150, false), (30, true)] {
                for _ in 0..<frames {
                    race.step(dt, input: RaceInput(throttle: 1, nitro: boosting))
                    rig.update(race, terrain: nil, dt: dt)
                }
                XCTAssertEqual(race.player.boosting, boosting, car.assetName)
                let eye = rig.pose.eye
                let center = SIMD3<Float>(Float(race.player.position.x), 0.025, Float(race.player.position.y))
                let yaw = simd_quatf(angle: Float(race.player.heading), axis: [0, 1, 0])
                let forward = simd_normalize(rig.pose.target - eye)
                let pitch = asin(-forward.y) * 180 / Float.pi
                let back = yaw.inverse.act(eye - center)
                XCTAssertTrue((14...18).contains(pitch), "\(car.assetName) pitch \(pitch)")
                if frames == 0 {
                    XCTAssertEqual(eye.y, 3.2, accuracy: 0.55, car.assetName)
                    XCTAssertEqual(-back.z, 6.6, accuracy: 0.95, car.assetName)
                }
                let span = 2 * tan(rig.pose.fieldOfView * .pi / 360)
                func project(_ point: SIMD3<Float>) -> SIMD2<Float> {
                    let view = rig.camera.orientation.inverse.act(center + yaw.act(point) - eye)
                    XCTAssertLessThan(view.z, -0.1)
                    return SIMD2(view.x, -view.y) / (-view.z * span)
                }
                let roof = project([0, body.max.y, 0]).y + 0.5
                let tail = project([0, body.min.y, body.min.z]).y + 0.5
                let road = project([0, -0.025, 20]).y + 0.5
                let width = project([body.max.x, body.center.y, body.min.z]).x - project([body.min.x, body.center.y, body.min.z]).x
                let context = "\(car.assetName), \(frames) frames, roof \(roof), tail \(tail), road \(road)"
                XCTAssertTrue((0.43...0.60).contains(roof), context)
                XCTAssertTrue((0.73...0.96).contains(tail), context)
                XCTAssertGreaterThan(roof - road, 0.10, context)
                XCTAssertGreaterThan(road, 0.20, context)
                for screen in [SIMD2<Float>(667, 375), SIMD2<Float>(852, 393)] {
                    let share = abs(width) * screen.y / screen.x
                    XCTAssertTrue((0.11...0.39).contains(share), "\(context), width \(share)")
                }
            }
        }
    }

    func testTallBoostingCarClearsStartLightsWithoutAJump() throws {
        let car = try RaceVehicleModel(id: 14)
        XCTAssertGreaterThan(car.size.y, 1.8)
        let race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 14, upgrades: UpgradeState())
        let rig = RaceChaseCamera(camera: PerspectiveCamera())
        let dt = 1.0 / 60
        var passed = false
        var previousHeight: Float?
        for _ in 0..<400 {
            race.step(dt, input: RaceInput(throttle: 1, nitro: race.phase == .racing))
            rig.update(race, terrain: nil, dt: dt)
            let eye = rig.pose.eye
            let near = race.track.nearest(to: [Double(eye.x), Double(eye.z)], nearAlong: race.player.lastAlong)
            let height = eye.y - Float(race.track.height(at: near.along))
            if let previousHeight { XCTAssertLessThan(abs(height - previousHeight), 0.08) }
            previousHeight = height
            if abs(near.along - 9) < 1.5 {
                XCTAssertTrue(race.player.boosting)
                XCTAssertLessThanOrEqual(height, 4.01)
                passed = true
            }
            if passed && near.along > 18 { break }
        }
        XCTAssertTrue(passed)
    }

    func testChaseCameraWidensForNitroAndSettlesAfterRelease() throws {
        let world = RaceWorld(view: ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false))
        let race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
        try world.showTrack(race)
        let camera = try XCTUnwrap(world.root.children.compactMap { $0 as? PerspectiveCamera }.first)
        let dt = 1.0 / 60
        for _ in 0..<220 {
            race.step(dt, input: RaceInput(throttle: 1))
            world.update(simulation: race, dt: dt)
        }
        let cruising = camera.camera.fieldOfViewInDegrees
        let beforeBoost = camera.position
        let player = race.player.position
        let beforeDistance = simd_length(SIMD2(Double(beforeBoost.x), Double(beforeBoost.z)) - player)

        for frame in 0..<24 {
            race.step(dt, input: RaceInput(throttle: 1, nitro: true))
            world.update(simulation: race, dt: dt)
            if frame == 0 {
                let delta = camera.position - beforeBoost
                let residual = SIMD2(Double(delta.x), Double(delta.z)) - (race.player.position - player)
                XCTAssertLessThan(simd_length(residual), 0.08, "Nitro should not snap the eye backwards")
            }
        }
        XCTAssertTrue(race.player.boosting)
        let boosted = camera.camera.fieldOfViewInDegrees
        XCTAssertGreaterThan(boosted - cruising, 4)
        let boostDistance = simd_length(SIMD2(Double(camera.position.x), Double(camera.position.z)) - race.player.position)
        XCTAssertGreaterThan(boostDistance, beforeDistance + 0.25)
        XCTAssertGreaterThan(camera.position.y, beforeBoost.y + 0.16)

        race.step(dt, input: RaceInput(throttle: 1))
        world.update(simulation: race, dt: dt)
        XCTAssertFalse(race.player.boosting)
        XCTAssertGreaterThan(camera.camera.fieldOfViewInDegrees, boosted - 0.6)
        for _ in 0..<24 {
            race.step(dt, input: RaceInput(throttle: 1))
            world.update(simulation: race, dt: dt)
        }
        XCTAssertLessThan(camera.camera.fieldOfViewInDegrees, boosted - 2)
    }

    func testFieldOfViewOpensWithSpeedAndReduceMotionKillsShake() {
        let rest = RaceFeel.targetFieldOfView(speed: 0, topSpeed: 42, boosting: false)
        let flatOut = RaceFeel.targetFieldOfView(speed: 42, topSpeed: 42, boosting: false)
        let boosted = RaceFeel.targetFieldOfView(speed: 42, topSpeed: 42, boosting: true)
        XCTAssertEqual(rest, RaceFeel.restFieldOfView)
        XCTAssertGreaterThanOrEqual(flatOut, rest + 12)
        XCTAssertGreaterThan(boosted, flatOut)
        XCTAssertEqual(RaceFeel.shakeAmplitude(speed: 42, topSpeed: 42, reduceMotion: true), 0)
        XCTAssertEqual(RaceFeel.shakeAmplitude(speed: 0, topSpeed: 42, reduceMotion: false), 0)
        XCTAssertGreaterThan(RaceFeel.shakeAmplitude(speed: 42, topSpeed: 42, reduceMotion: false), 0)
    }

    func testEachTrackBuildsItsOwnRoadsideFeatureSet() throws {
        let view = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        let world = RaceWorld(view: view)
        let expectedLandmarks = ["coast.seawall", "alpine.tunnel", "city.neon-gates", "desert.mesas", "harbor.cranes"]
        XCTAssertEqual(expectedLandmarks.count, RaceTrack.catalog.count)
        for (trackID, landmark) in expectedLandmarks.enumerated() {
            let race = RaceSimulation(trackID: trackID, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
            try world.showTrack(race)
            XCTAssertEqual(world.activeTrackID, trackID)
            XCTAssertNil(world.root.findEntity(named: "coin"))
            XCTAssertNotNil(world.root.findEntity(named: "circuit.start"))
            for name in ["road.asphalt", "road.verge", "terrain", "curb.accent", "kit.paint", "circuit.barrier", "circuit.reflectors", "circuit.lights", "kit.crowd"] {
                XCTAssertNotNil(world.root.findEntity(named: name), "track \(trackID), \(name)")
            }
            if trackID == 1 { XCTAssertNotNil(world.root.findEntity(named: "mountain.snow")) }
            if trackID == 3 { XCTAssertNotNil(world.root.findEntity(named: "desert.mesa")) }
            XCTAssertGreaterThan(world.scenicFeatureCount, 10)
            XCTAssertTrue(world.sceneLandmarks.contains(landmark), "track \(trackID)")
            XCTAssertTrue(world.sceneLandmarks.contains("grandstand"), "track \(trackID)")
        }
    }

    private func points(_ mesh: MeshResource) -> [SIMD3<Float>] {
        if let layered = mesh.lowLevelMesh {
            var found = [SIMD3<Float>]()
            layered.withUnsafeBytes(bufferIndex: 0) { raw in
                let values = raw.bindMemory(to: Float.self), stride = layered.descriptor.vertexLayouts[0].bufferStride / 4
                found = (0..<layered.descriptor.vertexCapacity).map { SIMD3(values[$0 * stride], values[$0 * stride + 1], values[$0 * stride + 2]) }
            }
            return found
        }
        let contents = mesh.contents
        return contents.instances.flatMap { item in
            (contents.models[item.model]?.parts.flatMap { $0.positions.elements } ?? []).map { point in
                let world = item.transform * SIMD4(point, 1)
                return SIMD3(world.x, world.y, world.z)
            }
        }
    }

    func testNothingSolidStandsWhereTheCarCanDrive() throws {
        let airy: Set = ["terrain", "water", "city.rain", "city.beam", "city.steam", "city.trees", "gate.beams"]
        for track in RaceTrack.catalog + [RaceTrack.arena] {
            let stage = try RaceStage(track: track)
            let arena = track.id == RaceTrack.arena.id
            let limit = track.halfWidth + 1.4
            var worst = [String: Double](), checked = 0
            func visit(_ node: Entity) {
                if let model = node.components[ModelComponent.self], !airy.contains(node.name) {
                    let matrix = node.transformMatrix(relativeTo: nil), cloud = points(model.mesh)
                    for index in stride(from: 0, to: cloud.count, by: max(1, cloud.count / 4_000)) {
                        let world = matrix * SIMD4(cloud[index], 1)
                        let spot = SIMD2(Double(world.x), Double(world.z)), hit = stage.lane.locate(spot)
                        let rise = Double(world.y) - (arena ? 0 : hit.height)
                        checked += 1
                        if hit.distance < limit, rise > 0.12, rise < 4.1 { worst[node.name] = min(worst[node.name] ?? 100, hit.distance) }
                    }
                }
                node.children.forEach(visit)
            }
            visit(stage.root)
            visit(try RacePickups(race: RaceSimulation(trackID: arena ? 0 : track.id, mode: arena ? .free : .checkpoint, vehicleID: 0, upgrades: UpgradeState())).root)
            XCTAssertGreaterThan(checked, 60_000, "track \(track.id)")
            XCTAssertTrue(worst.isEmpty, "track \(track.id): \(worst)")
        }
    }

    func testEveryViewStaysWithinTheDrawBudget() throws {
        for track in RaceTrack.catalog + [RaceTrack.arena] {
            let stage = try RaceStage(track: track)
            var models = [(entity: Entity, box: BoundingBox)]()
            func visit(_ node: Entity) {
                if node.components[ModelComponent.self] != nil { models.append((node, node.visualBounds(recursive: false, relativeTo: nil, excludeInactive: false))) }
                node.children.forEach(visit)
            }
            visit(stage.root)
            func shown(_ node: Entity) -> Bool { node.isEnabled && (node === stage.root || node.parent.map(shown) ?? true) }
            var worst = 0
            for step in 0..<14 {
                let frame = stage.lane.frame(at: track.length * Double(step) / 14), eye = frame.point(0, 2)
                stage.cull(from: frame.position)
                let live = models.filter { shown($0.entity) }
                for turn in 0..<8 {
                    let angle = Float(turn) * .pi / 4 + Float(atan2(frame.forward.x, frame.forward.y)), half: Float = 0.916
                    let edges = [angle + .pi / 2 - half, angle - .pi / 2 + half].map { SIMD3<Float>(sin($0), 0, cos($0)) }
                    let seen = live.filter { model in
                        edges.allSatisfy { edge in simd_dot(edge, model.box.center - eye) + simd_dot(simd_abs(edge), model.box.extents / 2) > 0 }
                    }
                    worst = max(worst, seen.count)
                }
            }
            XCTAssertLessThanOrEqual(worst + stage.root.children.filter { $0.name == "car.canopy" }.count, 180, "track \(track.id)")
        }
    }

    func testTheRoadsideIsThereRightAfterATeleport() throws {
        let stage = try RaceStage(track: RaceTrack.with(id: 0))
        let groups = stage.root.children.filter { !$0.children.isEmpty }.map { ($0, $0.visualBounds(recursive: true, relativeTo: nil, excludeInactive: false)) }
        func beside(_ spot: SIMD2<Double>) -> Set<ObjectIdentifier> {
            Set(groups.filter { group, box in
                let gap = simd_max(simd_abs(SIMD3(Float(spot.x), box.center.y, Float(spot.y)) - box.center) - box.extents / 2, .zero)
                return group.isEnabled && simd_length(gap) < 60
            }.map { ObjectIdentifier($0.0) })
        }
        for along in stride(from: 40.0, to: stage.track.length, by: 230) {
            let spot = stage.lane.frame(at: along).position
            for step in 0...4 { stage.cull(from: stage.lane.frame(at: along - 40 + Double(step) * 10).position) }
            let driven = beside(spot)
            stage.cull(from: stage.lane.frame(at: along + stage.track.length / 2).position)
            stage.cull(from: spot)
            XCTAssertFalse(driven.isEmpty)
            XCTAssertTrue(driven.isSubset(of: beside(spot)), "at \(along)")
        }
    }

    func testBakedShadeCanBeReadAtTheCar() throws {
        let stage = try RaceStage(track: RaceTrack.with(id: 0))
        let gantry = stage.lane.frame(at: 9), open = stage.lane.frame(at: 300)
        let along = stride(from: -30.0, to: 30, by: 0.5).map { stage.light(at: gantry.position + gantry.forward * $0) }
        XCTAssertLessThan(along.min() ?? 1, 0.4)
        XCTAssertEqual(stage.light(at: SIMD2(9_000, 9_000)), 1)
        XCTAssertGreaterThan(stride(from: -6.0, to: 6, by: 1).map { stage.light(at: open.plan($0)) }.max() ?? 0, 0.9)
    }

    func testGroundNeverRisesThroughTheTarmac() {
        for track in RaceTrack.catalog {
            let ground = RaceTerrain(track: track)
            for along in stride(from: 0.0, to: track.length, by: 3) {
                let frame = ground.lane.frame(at: along)
                for lateral in [-8.6, -4, 0, 4, 8.6] {
                    XCTAssertLessThan(ground.height(at: frame.plan(lateral)), frame.height - 0.1, "track \(track.id) at \(along), \(lateral)")
                }
            }
        }
    }

    func testLaneFindsItsOwnPointsAndTheRacingLineStaysOnTheTarmac() {
        for track in RaceTrack.catalog {
            let lane = RaceLane(track: track)
            XCTAssertLessThanOrEqual(lane.line.map(abs).max() ?? 9, 5.3)
            XCTAssertGreaterThan(lane.line.map(abs).max() ?? 0, 3)
            for along in stride(from: 2.0, to: track.length, by: 11) {
                for lateral in [-9.0, 6, 12] {
                    let hit = lane.locate(lane.frame(at: along).plan(lateral))
                    let exact = track.nearest(to: lane.frame(at: along).plan(lateral))
                    XCTAssertEqual(hit.distance, exact.distance, accuracy: 0.12, "track \(track.id) at \(along)")
                }
            }
        }
    }

    func testStartLightsFillUpAndTurnGreen() throws {
        let gantry = try RaceGantry(frame: RaceFrame(), height: 5)
        func lit() -> Int { (0..<5).filter { gantry.root.findEntity(named: "lights.red.\($0)")?.isEnabled == true }.count }
        let green = try XCTUnwrap(gantry.root.findEntity(named: "lights.green"))
        gantry.showCountdown(3)
        XCTAssertEqual(lit(), 1)
        gantry.showCountdown(1.7)
        XCTAssertEqual(lit(), 3)
        gantry.showCountdown(0.2)
        XCTAssertEqual(lit(), 5)
        XCTAssertFalse(green.isEnabled)
        gantry.showCountdown(0)
        XCTAssertEqual(lit(), 0)
        XCTAssertTrue(green.isEnabled)
    }

    func testShadeSlidesOverTheCarWithoutFlashing() throws {
        var shaded = 0
        for id in [0, 1, 3] {
            let race = RaceSimulation(trackID: id, mode: .drift, vehicleID: 0, upgrades: UpgradeState()), stage = try RaceStage(track: race.track)
            let sun = simd_normalize(stage.atmosphere.sunDirection), slope = SIMD2(Double(sun.x), Double(sun.z)) / Double(sun.y)
            func share(_ car: RaceCar) -> Double {
                let across = SIMD2(car.forward.y, -car.forward.x)
                var covered = 0
                for step in 0..<17 {
                    for side in [-0.9, 0.9] {
                        for height in [0.35, 1.2] where stage.shade.veiled(car.position + car.forward * (Double(step) / 16 * 4.7 - 2.35) + across * side - slope * height) { covered += 1 }
                    }
                }
                return Double(covered) / 68
            }
            var pilot = RaceAutopilot(race), last = share(race.player), since = 60, dark = last > 0.25, frames = 0
            while race.player.progress < race.track.length, race.phase != .finished, frames < 9_000 {
                race.step(1.0 / 60, input: pilot.input(race))
                frames += 1
                let now = share(race.player), travel = race.player.speed / 60
                XCTAssertLessThan(abs(now - last), travel / 4.7 * 1.6 + 0.08, "track \(id) at \(race.player.lastAlong)")
                since += 1
                if (now > 0.25) != dark {
                    XCTAssertGreaterThan(since, 9, "track \(id) at \(race.player.lastAlong): \(dark ? "shade" : "sun") for \(since) frames")
                    dark.toggle()
                    since = 0
                }
                shaded += dark ? 1 : 0
                last = now
            }
            XCTAssertGreaterThan(race.player.progress, race.track.length * 0.99)
        }
        XCTAssertGreaterThan(shaded, 300)
    }

    func testBakedShadeKeepsOtherShadowsOffTheGroundByDay() throws {
        for track in RaceTrack.catalog + [RaceTrack.arena] {
            let stage = try RaceStage(track: track), canopies = stage.root.children.filter { $0.name == "car.canopy" }
            XCTAssertEqual(canopies.count, stage.atmosphere.night ? 0 : track.rivals.count + 1)
            for name in ["road.asphalt"] + (track.theme == .desert && track.id != RaceTrack.arena.id ? [] : ["terrain"]) + (stage.atmosphere.night ? [] : ["kit.groundprint"]) {
                let material = try XCTUnwrap(stage.root.findEntity(named: name)?.components[ModelComponent.self]?.materials.first as? ShaderGraphMaterial, "track \(track.id), \(name)")
                guard case .float(let baked)? = material.getParameter(name: "Baked") else { return XCTFail("track \(track.id), \(name)") }
                XCTAssertEqual(baked, stage.atmosphere.night ? 0 : 1, "track \(track.id), \(name)")
            }
        }
    }

    func testEveryPadBoardCanBeReadFromThePad() {
        func corners(_ site: RacePadSite, stand: Bool) -> [SIMD2<Double>] {
            let out = simd_normalize(site.spot), along = SIMD2(-out.y, out.x), depth = stand ? -0.6...site.size.y : -site.size.y / 2...site.size.y / 2
            return stride(from: -1.0, through: 1, by: 0.1).flatMap { side in [0.0, 0.25, 0.5, 0.75, 1].map { site.spot + along * side * site.size.x / 2 + out * (depth.lowerBound + (depth.upperBound - depth.lowerBound) * $0) } }
        }
        for board in RacePadSite.boards {
            let out = simd_normalize(board.spot), along = SIMD2(-out.y, out.x)
            for (site, stand) in RacePadSite.stands.map({ ($0, true) }) + RacePadSite.crates.map({ ($0, false) }) {
                for corner in corners(site, stand: stand) {
                    let gap = corner - board.spot, side = abs(simd_dot(gap, along)), behind = simd_dot(gap, out)
                    XCTAssertFalse(side < board.size.x / 2 + 0.4 && behind > -12 && behind < 5, "board \(board.index), site \(site.index)")
                }
            }
        }
    }

    func testEveryTrackOnlyPlacesCheckpointGatesAndNeverSpawnsRoadCoins() throws {
        for track in RaceTrack.catalog {
            for mode in RaceMode.events {
                let race = RaceSimulation(trackID: track.id, mode: mode, vehicleID: 0, upgrades: UpgradeState())
                let pickups = try RacePickups(race: race)
                let expected = mode == .checkpoint ? RaceSimulation.checkpointCount : 0
                let context = "track \(track.id), \(mode)"
                XCTAssertEqual(pickups.root.children.count, expected, context)
                XCTAssertNil(pickups.root.findEntity(named: "coin"), context)
                var pilot = RaceAutopilot(race)
                for _ in 0..<600 {
                    race.step(1.0 / 60, input: pilot.input(race))
                    pickups.update(race, dt: 1.0 / 60)
                }
                XCTAssertGreaterThan(race.player.progress, 35, context)
                XCTAssertEqual(pickups.root.children.count, expected, context)
                XCTAssertNil(pickups.root.findEntity(named: "coin"), context)
                for index in 0..<expected {
                    let gate = try XCTUnwrap(pickups.root.findEntity(named: "checkpoint.gate.\(index)"), context)
                    XCTAssertEqual(gate.isEnabled, index == race.checkpointsPassed, context)
                    XCTAssertNotNil(gate.findEntity(named: "precision.arrows"), context)
                }
            }
        }
    }

    func testDistantSceneryIsSwitchedOffAndComesBack() throws {
        let stage = try RaceStage(track: RaceTrack.with(id: 1))
        func shown() -> Int { stage.root.children.filter { $0.isEnabled }.count }
        let far = stage.lane.frame(at: stage.track.length / 2).position
        stage.cull(from: far)
        stage.cull(from: stage.lane.frame(at: 0).position)
        let start = shown()
        XCTAssertLessThan(start, stage.root.children.count)
        stage.cull(from: far)
        stage.cull(from: stage.lane.frame(at: 0).position)
        XCTAssertEqual(shown(), start)
    }

    func testCheckpointWorldShowsOnlyTheNextGateAndItsPrecisionLane() throws {
        let world = RaceWorld(view: ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false))
        let mode = try XCTUnwrap(RaceMode(rawValue: 2))
        let race = RaceSimulation(trackID: 0, mode: mode, vehicleID: 0, upgrades: UpgradeState())
        try world.showTrack(race)
        let first = try XCTUnwrap(world.root.findEntity(named: "checkpoint.gate.0"))
        let second = try XCTUnwrap(world.root.findEntity(named: "checkpoint.gate.1"))
        let firstLane = try XCTUnwrap(first.findEntity(named: "precision.lane"))
        let secondLane = try XCTUnwrap(second.findEntity(named: "precision.lane"))
        XCTAssertTrue(first.isEnabled)
        XCTAssertFalse(second.isEnabled)
        XCTAssertGreaterThan(firstLane.position.x, 0)
        XCTAssertLessThan(secondLane.position.x, 0)
        var pilot = RaceAutopilot(race)
        for _ in 0..<1_600 {
            if race.checkpointsPassed > 0 { break }
            race.step(1.0 / 60, input: pilot.input(race))
        }
        XCTAssertEqual(race.checkpointsPassed, 1)
        world.update(simulation: race, dt: 0)
        XCTAssertFalse(first.isEnabled)
        XCTAssertTrue(second.isEnabled)
        let circuit = RaceSimulation(trackID: 0, mode: .circuit, vehicleID: 0, upgrades: UpgradeState())
        try world.showTrack(circuit)
        XCTAssertNil(world.root.findEntity(named: "checkpoint.gate.0"))
    }

    func testTireSmokeUsesSoftUnlitSprites() throws {
        let world = RaceWorld(view: ARView(frame: CGRect(x: 0, y: 0, width: 800, height: 400), cameraMode: .nonAR, automaticallyConfigureSession: false))
        let race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
        try world.showTrack(race)
        let dt = 1.0 / 60
        for _ in 0..<181 { race.step(dt, input: RaceInput()) }
        for _ in 0..<150 {
            race.step(dt, input: RaceInput(steering: 0.8, throttle: 1, drift: true))
            world.update(simulation: race, dt: dt)
        }
        var smokes = [ModelEntity]()
        func walk(_ entity: Entity) {
            if entity.name == "tire.smoke", let model = entity as? ModelEntity { smokes.append(model) }
            entity.children.forEach(walk)
        }
        walk(world.root)
        XCTAssertFalse(smokes.isEmpty)
        for smoke in smokes {
            let materials = smoke.model?.materials ?? []
            XCTAssertTrue(materials.contains { $0 is UnlitMaterial })
            XCTAssertFalse(materials.contains { $0 is PhysicallyBasedMaterial })
        }
    }
}
