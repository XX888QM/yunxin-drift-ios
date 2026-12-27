import XCTest
import RealityKit
import UIKit
@testable import YunxinDrift

@MainActor final class RacePresentationTests: XCTestCase {
    func testStopLampsOnlyLightWhenBraking() throws {
        let equipped = Set(VehicleSkin.catalog.indices).subtracting([14])
        for id in VehicleSkin.catalog.indices {
            let car = try RaceVehicleModel(id: id)
            let stop = car.entity.findEntity(named: "BodyCenterStop")
            XCTAssertEqual(stop != nil, equipped.contains(id), car.assetName)
            XCTAssertFalse(stop?.isEnabled ?? false)
            XCTAssertTrue(["Trim_tail_lens", "Trim_smoke"].contains { car.entity.findEntity(named: $0) != nil }, car.assetName)
            for braking in [true, false, true, false] {
                for _ in 0..<(braking ? 1 : 18) { car.animate(speed: 23, steering: 0, slip: 0, braking: braking, boost: !braking, dt: 1 / 60) }
                if let stop { XCTAssertEqual(stop.isEnabled, braking) }
                XCTAssertEqual(car.stopping, braking)
                XCTAssertFalse(car.reversing)
            }
        }
    }

    func testStopLampsStaySteadyWhenTheBrakeIsTapped() throws {
        let car = try RaceVehicleModel(id: 2)
        for frame in 0..<60 {
            car.animate(speed: 23, steering: 0, slip: 0, braking: frame % 4 == 0, boost: false, dt: 1.0 / 60)
            XCTAssertTrue(car.stopping, "the brake lamps blinked in frame \(frame)")
        }
    }

    func testFrontWheelsCountersteerAsRearBreaksLoose() throws {
        let car = try RaceVehicleModel(id: 0)
        let body = try XCTUnwrap(car.entity.findEntity(named: "body"))
        let pivot = try XCTUnwrap(car.frontPivots.first)
        let home = pivot.orientation(relativeTo: body)
        for slip in [-0.66, 0.66] {
            car.animate(speed: 22, steering: slip, slip: slip, braking: false, boost: false, dt: 1 / 60)
            let yaw = pivot.orientation(relativeTo: body) * home.inverse
            XCTAssertLessThan(Double(yaw.act(SIMD3<Float>(0, 0, 1)).x) * slip, -0.10)
        }
    }

    func testWheelsReverseAndSuspensionKeepsTiresPlanted() throws {
        for id in VehicleSkin.catalog.indices {
            let model = try RaceVehicleModel(id: id)
            let wheel = try XCTUnwrap(model.wheels.first)
            let neutral = wheel.orientation
            let initial = model.wheels.map { $0.position(relativeTo: model.entity).y }
            model.animate(speed: 3, steering: 0, slip: 0, braking: false, boost: false, dt: 1 / 60, rollingSpeed: 3)
            XCTAssertLessThan(abs(simd_dot(wheel.orientation.vector, neutral.vector)), 0.9999)
            model.animate(speed: 3, steering: 0, slip: 0, braking: true, boost: false, dt: 1 / 60, rollingSpeed: -3)
            XCTAssertGreaterThan(abs(simd_dot(wheel.orientation.vector, neutral.vector)), 0.99999)
            let body = try XCTUnwrap(model.entity.findEntity(named: "body"))
            for _ in 0..<24 {
                model.animate(speed: 25, steering: 1, slip: 0.42, braking: true, boost: false, dt: 1 / 60, cornerLoad: 1)
            }
            for (hub, height) in zip(model.wheels, initial) {
                XCTAssertEqual(hub.position(relativeTo: model.entity).y, height, accuracy: 0.001, model.assetName)
                let travel = hub.position(relativeTo: body).y - height
                XCTAssertLessThan(travel, 0.027, "\(model.assetName): the tyre meets the arch")
                XCTAssertGreaterThan(travel, -0.075, "\(model.assetName): the wheel hangs out of the arch")
            }
            for hub in model.wheels {
                let axle = simd_normalize(hub.orientation(relativeTo: model.entity).act(model.wheelSpinAxes[0]))
                XCTAssertLessThan(abs(axle.y), 0.002, "\(model.assetName): a leaning body must not lift a tyre edge")
            }
        }
    }

    func testDriftBodyMovesAndSettlesBack() throws {
        let vehicle = try RaceVehicleModel(id: 0)
        let body = try XCTUnwrap(vehicle.entity.findEntity(named: "body"))
        for _ in 0..<30 { vehicle.animate(speed: 22, steering: 0.5, slip: 0.4, braking: false, boost: false, dt: 1.0 / 60) }
        XCTAssertGreaterThan(abs(body.orientation.angle), 0.04)
        for _ in 0..<120 { vehicle.animate(speed: 0, steering: 0, slip: 0, braking: false, boost: false, dt: 1.0 / 60) }
        XCTAssertLessThan(abs(body.orientation.angle), 0.002)
    }

    func testDriftBodyRollsOutwardInsteadOfInward() throws {
        let vehicle = try RaceVehicleModel(id: 0)
        let body = try XCTUnwrap(vehicle.entity.findEntity(named: "body"))
        for _ in 0..<30 { vehicle.animate(speed: 24, steering: 0.8, slip: 0.4, braking: false, boost: false, dt: 1.0 / 60) }
        let roofUp = body.orientation.act(SIMD3<Float>(0, 1, 0))
        XCTAssertLessThan(roofUp.x, -0.02, "Left turn must roll body outward (-X), got \(roofUp)")
    }

    func testBodySquatsUnderPowerAndDivesUnderBraking() throws {
        let car = try RaceVehicleModel(id: 0)
        let body = try XCTUnwrap(car.entity.findEntity(named: "body"))
        func nose() -> Float { body.orientation.act(SIMD3<Float>(0, 0, 1)).y }
        for frame in 0..<30 { car.animate(speed: 24 + Double(frame) * 0.2, steering: 0, slip: 0, braking: false, boost: true, dt: 1.0 / 60) }
        XCTAssertGreaterThan(nose(), 0.008)
        for frame in 0..<30 { car.animate(speed: 30 - Double(frame) * 0.35, steering: 0, slip: 0, braking: true, boost: false, dt: 1.0 / 60) }
        XCTAssertLessThan(nose(), -0.012)
        XCTAssertGreaterThan(car.brakeHeat, 0.2)
        for _ in 0..<400 { car.animate(speed: 0, steering: 0, slip: 0, braking: false, boost: false, dt: 1.0 / 60) }
        XCTAssertLessThan(car.brakeHeat, 0.05)
    }

    func testReversingShowsNoStopLamp() throws {
        let car = try RaceVehicleModel(id: 0)
        car.animate(speed: 3, steering: 0, slip: 0, braking: true, boost: false, dt: 1.0 / 60, rollingSpeed: -3)
        XCTAssertTrue(car.reversing)
        XCTAssertFalse(car.stopping)
        XCTAssertFalse(car.entity.findEntity(named: "BodyCenterStop")?.isEnabled ?? false)
    }

    func testReverseLightsTrackWheelTravelOnEveryCar() throws {
        for id in VehicleSkin.catalog.indices {
            let car = try RaceVehicleModel(id: id)
            let lamp = try XCTUnwrap(car.entity.findEntity(named: "BodyReverse"), car.assetName)
            XCTAssertFalse(lamp.isEnabled)
            let left = try XCTUnwrap(car.reverseLamps.first { $0.center.x < 0 })
            let right = try XCTUnwrap(car.reverseLamps.first { $0.center.x > 0 })
            XCTAssertLessThan(left.center.z, 0, car.assetName)
            XCTAssertEqual(left.center.x, -right.center.x, accuracy: 0.001, car.assetName)
            XCTAssertEqual(left.center.y, right.center.y, accuracy: 0.001, car.assetName)
            XCTAssertEqual(left.center.z, right.center.z, accuracy: 0.001, car.assetName)
            XCTAssertGreaterThan(right.center.x - left.center.x, left.half.x + right.half.x, car.assetName)
            for speed in [-3.0, 0.0, -2.0, 12.0] {
                car.animate(speed: abs(speed), steering: 0, slip: 0, braking: true, boost: false, dt: 1 / 60, rollingSpeed: speed)
                XCTAssertEqual(lamp.isEnabled, speed < 0, car.assetName)
                XCTAssertEqual(car.reversing, speed < 0, car.assetName)
                if speed < 0 { XCTAssertFalse(car.stopping) }
            }
        }
    }

    func testEveryPaintFinishBuildsItsOwnLacquer() throws {
        let finishes = Dictionary(grouping: RacePaint.catalog, by: \.finish).compactMapValues(\.first)
        let looks = finishes.mapValues { RaceMaterials.bodywork($0) }
        XCTAssertNil(try XCTUnwrap(looks[.solid]).normal.texture)
        XCTAssertNotNil(try XCTUnwrap(looks[.metallic]).normal.texture)
        XCTAssertGreaterThan(try XCTUnwrap(looks[.pearl]).clearcoat.scale, 0.9)
        XCTAssertGreaterThan(try XCTUnwrap(looks[.satin]).clearcoatRoughness.scale, 0.3)
        let car = try RaceVehicleModel(id: 0)
        let shell = try XCTUnwrap(car.entity.findEntity(named: "Body_paint"))
        func meshes(_ node: Entity) -> [MeshResource] { (node.components[ModelComponent.self].map { [$0.mesh] } ?? []) + node.children.flatMap(meshes) }
        let parts = meshes(shell).flatMap { $0.contents.models.flatMap { Array($0.parts) } }
        XCTAssertFalse(parts.isEmpty)
        XCTAssertTrue(parts.allSatisfy { $0.textureCoordinates?.count == $0.positions.count })
    }

    func testFrontWheelsFollowSteeringPivotsWithoutExtraRotation() throws {
        for id in [0, 2, 3, 5] {
            let car = try RaceVehicleModel(id: id)
            let pivot = try XCTUnwrap(car.frontPivots.first)
            let wheel = try XCTUnwrap(car.wheels.first)
            let pivotBefore = pivot.orientation(relativeTo: car.entity)
            let wheelBefore = wheel.orientation(relativeTo: car.entity)
            let localBefore = wheel.orientation(relativeTo: pivot)
            car.animate(speed: 0, steering: 0.75, slip: 0, braking: false, boost: false, dt: 0.1)
            let pivotAfter = pivot.orientation(relativeTo: car.entity)
            let wheelAfter = wheel.orientation(relativeTo: car.entity)
            let localAfter = wheel.orientation(relativeTo: pivot)
            let steeringRotation = pivotAfter * pivotBefore.inverse
            XCTAssertGreaterThan(steeringRotation.axis.y, 0.9999, "vehicle \(id): steering must yaw around the car's vertical axis")
            XCTAssertLessThan(abs(simd_dot(pivotBefore.vector, pivotAfter.vector)), 0.999)
            XCTAssertLessThan(abs(simd_dot(wheelBefore.vector, wheelAfter.vector)), 0.999)
            XCTAssertGreaterThan(abs(simd_dot(localBefore.vector, localAfter.vector)), 0.999)
            car.animate(speed: 20, steering: 0.75, slip: 0, braking: false, boost: false, dt: 0.1)
            XCTAssertGreaterThan(abs(simd_dot(pivotAfter.vector, pivot.orientation(relativeTo: car.entity).vector)), 0.999)
            XCTAssertLessThan(abs(simd_dot(localAfter.vector, wheel.orientation(relativeTo: pivot).vector)), 0.999)
        }
    }
    func testWheelSpinStaysBelowTheFrameStrobeThreshold() throws {
        for dt in [1.0 / 60, 1.0 / 30] {
            for id in [0, 2, 3, 5] {
                let car = try RaceVehicleModel(id: id)
                let before = car.wheels.map { $0.orientation(relativeTo: car.entity) }
                car.animate(speed: 60, steering: 0, slip: 0, braking: false, boost: false, dt: dt)
                for (wheel, previous) in zip(car.wheels, before) {
                    let current = wheel.orientation(relativeTo: car.entity)
                    let frameRotation = 2 * acos(min(1, abs(simd_dot(previous.vector, current.vector))))
                    XCTAssertLessThanOrEqual(frameRotation, 0.31)
                }
            }
        }
    }
    func testWheelDiscsKeepTheirAxleDirectionWhileRollingInATurn() throws {
        continueAfterFailure = false
        for id in [0, 2, 3, 5, 7, 8] {
            let car = try RaceVehicleModel(id: id)
            let body = try XCTUnwrap(car.entity.findEntity(named: "body"))
            let localCenters = car.wheels.map { $0.visualBounds(relativeTo: $0).center }
            let centers = zip(car.wheels, localCenters).map { $0.convert(position: $1, to: body) }
            let localAxles = try car.wheels.map { wheel -> SIMD3<Float> in
                var tire: ModelEntity?
                var largestVolume: Float = 0
                func findTire(_ node: Entity) {
                    if let model = node as? ModelEntity, model.model != nil {
                        let extents = model.visualBounds(relativeTo: wheel).extents
                        let volume = extents.x * extents.y * extents.z
                        if volume > largestVolume { tire = model; largestVolume = volume }
                    }
                    node.children.forEach(findTire)
                }
                findTire(wheel)
                let primaryTire = try XCTUnwrap(tire)
                var points = [SIMD3<Float>]()
                let contents = try XCTUnwrap(primaryTire.model).mesh.contents
                for instance in contents.instances {
                    guard let model = contents.models.first(where: { $0.id == instance.model }) else { continue }
                    for part in model.parts {
                        for point in part.positions {
                            let p = instance.transform * SIMD4<Float>(point, 1)
                            points.append(primaryTire.convert(position: [p.x, p.y, p.z], to: wheel))
                        }
                    }
                }
                XCTAssertGreaterThan(points.count, 20)
                let center = points.reduce(SIMD3<Float>(repeating: 0), +) / Float(points.count)
                var covariance = simd_float3x3(0)
                for point in points {
                    let p = point - center
                    covariance += simd_float3x3(columns: (p * p.x, p * p.y, p * p.z))
                }
                XCTAssertGreaterThan(abs(covariance.determinant), 0.000001)
                let inverse = covariance.inverse
                var axis = simd_normalize(SIMD3<Float>(1, 1, 1))
                for _ in 0..<30 { axis = simd_normalize(inverse * axis) }
                let neutralAxle = simd_normalize(wheel.convert(direction: axis, to: body))
                XCTAssertGreaterThan(abs(neutralAxle.x), 0.999,
                                     "vehicle \(id) \(wheel.name): neutral tire \(primaryTire.name) axle is pre-steered: \(neutralAxle)")
                return axis
            }
            for steering in [0.0, 1.0, -1.0] {
                car.animate(speed: 0, steering: steering, slip: 0, braking: false, boost: false, dt: 1.0 / 60)
                let axles = zip(car.wheels, localAxles).map { simd_normalize($0.convert(direction: $1, to: body)) }
                for frame in 0..<60 {
                    car.animate(speed: 20, steering: steering, slip: 0, braking: false, boost: false, dt: 1.0 / 60)
                    for index in car.wheels.indices {
                        let axle = simd_normalize(car.wheels[index].convert(direction: localAxles[index], to: body))
                        XCTAssertGreaterThan(abs(simd_dot(axles[index], axle)), 0.999,
                                             "vehicle \(id), wheel \(index), steering \(steering), frame \(frame): disc axle wobbled from \(axles[index]) to \(axle)")
                        let center = car.wheels[index].convert(position: localCenters[index], to: body)
                        XCTAssertLessThan(simd_distance(center, centers[index]), 0.025,
                                          "vehicle \(id), wheel \(index): wheel center moved while turning or rolling")
                    }
                }
            }
        }
    }
    func testGTFrontWheelRollingCloseups() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previousWindow = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        let controller = UIViewController()
        let view = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        controller.view = view
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil; previousWindow?.makeKeyAndVisible() }
        controller.view.layoutIfNeeded()
        let world = RaceWorld(view: view)
        try world.showGarage(vehicleID: 0)
        world.root.findEntity(named: "vehicle.0")?.removeFromParent()
        let car = try RaceVehicleModel(id: 0)
        world.root.addChild(car.entity)
        let camera = try XCTUnwrap(world.root.children.compactMap { $0 as? PerspectiveCamera }.first)
        camera.look(at: [0.85, 0.45, 1.3], from: [3.2, 0.95, 2.1], relativeTo: nil)
        for frame in 0..<21 {
            car.animate(speed: 20, steering: 0.7, slip: 0, braking: false, boost: false, dt: 1.0 / 60)
            if frame % 5 == 0 {
                try await Task.sleep(for: .milliseconds(200))
                let snapshot: UIImage? = await withCheckedContinuation { continuation in
                    view.snapshot(saveToHDR: false) { continuation.resume(returning: $0) }
                }
                let attachment = XCTAttachment(image: try XCTUnwrap(snapshot))
                attachment.name = "gt-front-turn-roll-\(frame)"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
    }
    func testRivalBesideTheLensFadesAndComesBack() throws {
        let car = try RaceVehicleModel(id: 0)
        let side = car.size.x / 2
        car.veil(from: [side + 3, 1, 0])
        XCTAssertEqual(car.shown, 1)
        var last: Float = 1
        for step in 0..<40 {
            car.veil(from: [side + 2.2 - Float(step) * 0.05, 1, 0])
            XCTAssertLessThanOrEqual(car.shown, last + 0.001)
            XCTAssertLessThan(last - car.shown, 0.05, "the rival popped")
            last = car.shown
        }
        XCTAssertLessThan(car.shown, 0.02)
        car.veil(from: [0, 1_000, 0])
        XCTAssertEqual(car.shown, 1)
        XCTAssertTrue(car.entity.isEnabled)
    }

    func testRivalsClearTheFinishCameraBeforeTheyReachIt() throws {
        let car = try RaceVehicleModel(id: 6)
        let half = car.size.z / 2
        var last: Float = 1
        for step in 0..<90 {
            let ahead = 20 - Float(step) * 40 / 60
            car.makeRoom(for: [0, 1, ahead], closing: ahead > 0 ? 40 : -40, dt: 1.0 / 60)
            XCTAssertLessThan(abs(car.shown - last), 0.13, "the rival popped")
            if abs(ahead) < half + 1.5 { XCTAssertEqual(car.shown, 0, "a car body crosses the lens at \(ahead) m") }
            last = car.shown
        }
        XCTAssertEqual(car.shown, 1)
        for _ in 0..<60 { car.makeRoom(for: [0, 1, half + 5], closing: 0, dt: 1.0 / 60) }
        XCTAssertEqual(car.shown, 1, "a rival parked behind the winner stays solid")
    }

    func testRimBlurTakesTheMetalOfTheRim() throws {
        let metals = try VehicleSkin.catalog.indices.map { try RaceVehicleModel(id: $0).wheelFace(0).metal }
        for (id, metal) in metals.enumerated() {
            switch id {
            case 7, 14: XCTAssertEqual(metal, .bronze, "car \(id)")
            case 13: XCTAssertEqual(metal, .cream)
            default: XCTAssertTrue([.silver, .graphite].contains(metal), "car \(id) spins \(metal) on a grey rim")
            }
        }
        XCTAssertEqual(metals[1], .silver)
        XCTAssertEqual(metals[3], .graphite)
    }

    func testWheelsTurnAboutTheirOwnCentreOnEveryCar() throws {
        for id in VehicleSkin.catalog.indices {
            let car = try RaceVehicleModel(id: id)
            for (index, wheel) in car.wheels.enumerated() {
                let points = RaceVehicleModel.triangles(of: wheel, relativeTo: wheel).flatMap { [$0.0, $0.1, $0.2] }
                let axis = simd_normalize(car.wheelSpinAxes[index])
                let around = points.map { $0 - axis * simd_dot($0, axis) }
                let radius = around.map { simd_length($0) }.max() ?? 0
                let low = around.reduce(SIMD3<Float>(repeating: 9)) { simd_min($0, $1) }, high = around.reduce(SIMD3<Float>(repeating: -9)) { simd_max($0, $1) }
                XCTAssertLessThan(simd_length((low + high) / 2), 0.004, "\(car.assetName) \(wheel.name) is not centred on its hub")
                XCTAssertEqual(radius, car.entity.convert(position: wheel.position(relativeTo: car.entity), to: car.entity).y, accuracy: 0.02, "\(car.assetName) \(wheel.name) floats or sinks")
                let face = car.wheelFace(index)
                XCTAssertGreaterThan(face.axle.x * wheel.position(relativeTo: car.entity).x, 0, "\(car.assetName) \(wheel.name): the blur faces inwards")
                XCTAssertGreaterThan(face.rimRadius, face.discRadius, car.assetName)
                XCTAssertLessThan(face.rimRadius, radius * 0.9, car.assetName)
            }
        }
    }

    func testBrakeCalipersSteerButDoNotRollWithTires() throws {
        continueAfterFailure = false
        for id in VehicleSkin.catalog.indices { try checkCalipers(id) }
    }

    private func checkCalipers(_ id: Int) throws {
        let car = try RaceVehicleModel(id: id)
        let body = try XCTUnwrap(car.entity.findEntity(named: "body"))
        var calipers = [Entity]()
        func collect(_ node: Entity) {
            let name = node.name.lowercased()
            if name.contains("brakepad") || name.contains("caliper") { calipers.append(node); return }
            node.children.forEach(collect)
        }
        collect(body)
        XCTAssertFalse(calipers.isEmpty)
        car.animate(speed: 0, steering: 0.7, slip: 0, braking: false, boost: false, dt: 0.1)
        let positions = calipers.map { $0.position(relativeTo: car.entity) }
        let orientations = calipers.map { $0.orientation(relativeTo: car.entity) }
        for _ in 0..<60 {
            car.animate(speed: 20, steering: 0.7, slip: 0, braking: false, boost: false, dt: 1.0 / 60)
            for index in calipers.indices {
                XCTAssertGreaterThan(abs(simd_dot(orientations[index].vector, calipers[index].orientation(relativeTo: car.entity).vector)), 0.99999,
                                     "\(calipers[index].name): fixed caliper rotated with the tire")
                XCTAssertLessThan(simd_distance(positions[index], calipers[index].position(relativeTo: car.entity)), 0.001)
            }
        }
    }
    func testWheelAxesFollowBodyLeanAndSteeringPivots() throws {
        for id in [0, 2, 3, 4, 5] {
            let car = try RaceVehicleModel(id: id)
            let frontLocalBefore = zip(car.wheels.prefix(2), car.frontPivots).map { wheel, pivot in
                wheel.orientation(relativeTo: pivot)
            }
            car.animate(speed: 0, steering: 0, slip: 0.4, braking: false, boost: false, dt: 0.1)
            for ((wheel, pivot), expected) in zip(zip(car.wheels.prefix(2), car.frontPivots), frontLocalBefore) {
                XCTAssertGreaterThan(abs(simd_dot(wheel.orientation(relativeTo: pivot).vector, expected.vector)), 0.9999)
            }
            for axis in car.wheelSpinAxes {
                XCTAssertGreaterThan(abs(simd_dot(simd_normalize(axis), SIMD3<Float>(1, 0, 0))), 0.9999,
                                     "vehicle \(id) local wheel axis \(axis)")
            }
        }
    }
    func testEveryCircuitSkyIsLoadable() throws {
        for track in RaceTrack.catalog + [RaceTrack.arena] {
            XCTAssertNoThrow(try EnvironmentResource.load(named: RaceAtmosphere.make(for: track).environment), track.name)
        }
    }
    func testAllCarsHaveGeometryFourWheelsAndWorkingLights() throws {
        var bodyAssets = Set<String>()
        for id in VehicleSkin.catalog.indices {
            let car = try RaceVehicleModel(id: id)
            bodyAssets.insert(car.assetName)
            XCTAssertEqual(car.assetName, RaceVehicleModel.assets[id])
            XCTAssertEqual(car.wheels.count, 4)
            let model = try XCTUnwrap(car.entity.findEntity(named: "race.car"))
            let bounds = model.visualBounds(relativeTo: car.entity)
            XCTAssertGreaterThan(bounds.extents.z, 3.8, car.assetName)
            XCTAssertLessThan(bounds.extents.z, 6, car.assetName)
            XCTAssertGreaterThan(bounds.extents.x, 1.7, car.assetName)
            XCTAssertLessThan(max(abs(bounds.min.z), abs(bounds.max.z)), Float(RaceTrack.gridHalfLength), car.assetName)
            XCTAssertLessThan(max(abs(bounds.min.x), abs(bounds.max.x)), Float(RaceTrack.gridHalfWidth), car.assetName)
            let front = try XCTUnwrap(car.entity.findEntity(named: "BodyHeadlights"))
            let rear = try XCTUnwrap(car.entity.findEntity(named: "BodyTaillights"))
            XCTAssertGreaterThan(front.visualBounds(relativeTo: car.entity).center.z,
                                 rear.visualBounds(relativeTo: car.entity).center.z,
                                 "vehicle \(id) headlights \(front.visualBounds(relativeTo: car.entity).center.z), taillights \(rear.visualBounds(relativeTo: car.entity).center.z)")
            let wheelPositions = car.wheels.map { $0.position(relativeTo: car.entity) }
            XCTAssertLessThan(wheelPositions[0].x * wheelPositions[1].x, 0)
            XCTAssertLessThan(wheelPositions[2].x * wheelPositions[3].x, 0)
            XCTAssertGreaterThan((wheelPositions[0].z + wheelPositions[1].z) / 2,
                                 (wheelPositions[2].z + wheelPositions[3].z) / 2)
            let wheelOrientations = car.wheels.map { $0.orientation(relativeTo: car.entity) }
            car.animate(speed: 20, steering: 0.7, slip: 0.2, braking: true, boost: true, dt: 0.1)
            XCTAssertNotEqual(car.frontPivots[0].orientation, simd_quatf())
            XCTAssertTrue(zip(car.wheels, wheelOrientations).allSatisfy { $0.orientation(relativeTo: car.entity) != $1 })
            XCTAssertGreaterThan(car.paintedPartCount, 0, car.assetName)
            XCTAssertGreaterThan(car.litHeadlightLensCount, 0, car.assetName)
            for wheel in car.wheels {
                let center = wheel.visualBounds(relativeTo: wheel).center
                XCTAssertLessThan(abs(center.x), 0.02, "vehicle \(id) wheel spin-plane x center \(center)")
                XCTAssertLessThan(abs(center.z), 0.02, "vehicle \(id) wheel spin-plane z center \(center)")
            }
        }
        XCTAssertEqual(bodyAssets.count, VehicleSkin.catalog.count, "every garage car has its own body")
        XCTAssertTrue(VehicleSkin.catalog.allSatisfy { RacePaint.catalog.indices.contains(RacePaint.factory(for: $0.id)) })
    }
}
