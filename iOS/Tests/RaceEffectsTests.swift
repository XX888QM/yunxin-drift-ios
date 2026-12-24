import XCTest
import RealityKit
import simd
@testable import YunxinDrift

@MainActor final class RaceEffectsTests: XCTestCase {
    @MainActor private struct Bench {
        let race: RaceSimulation
        let effects: RaceEffects
        let vehicles: [RaceVehicleModel]
        let camera = PerspectiveCamera()
        let root = AnchorEntity(world: .zero)

        init(trackID: Int = 0, mode: RaceMode = .free, vehicleID: Int = 0) throws {
            race = RaceSimulation(trackID: trackID, mode: mode, vehicleID: vehicleID, upgrades: UpgradeState())
            vehicles = try ([race.player] + (mode == .circuit ? race.opponents : [])).map { try RaceVehicleModel(id: $0.vehicleID) }
            effects = RaceEffects(camera: camera, space: root, carCount: vehicles.count)
            root.addChild(camera)
            root.addChild(effects.root)
            vehicles.forEach { root.addChild($0.entity) }
            show(0)
        }

        func show(_ dt: Double) {
            let field = [race.player] + (race.mode == .circuit ? race.opponents : [])
            for (car, model) in zip(field, vehicles) {
                let road = race.track.sample(at: car.lastAlong)
                model.entity.position = [Float(car.position.x), Float(road.height) + 0.025, Float(car.position.y)]
                let incline = simd_quatf(angle: -Float(atan(road.grade)), axis: [Float(road.right.x), 0, Float(road.right.y)])
                model.entity.orientation = incline * simd_quatf(angle: Float(car.heading), axis: [0, 1, 0])
                model.animate(speed: car.speed, steering: car.steering, slip: car.slip, braking: car.braking, boost: car.boosting, dt: dt,
                              rollingSpeed: simd_dot(car.velocity, car.forward), cornerLoad: car.cornerLoad)
            }
            let car = race.player
            let back = SIMD3<Float>(Float(car.forward.x), 0, Float(car.forward.y)) * -6
            let spot = vehicles[0].entity.position
            camera.look(at: spot + [0, 1, 0], from: spot + back + [0, 2, 0], relativeTo: nil)
            effects.update(race, field: field, vehicles: vehicles, dt: dt)
        }

        func drive(_ seconds: Double, _ input: RaceInput) {
            for _ in 0..<Int(seconds * 60) {
                race.step(1.0 / 60, input: input)
                show(1.0 / 60)
            }
        }
    }

    private func entityCount(_ entity: Entity) -> Int { entity.children.reduce(1) { $0 + entityCount($1) } }

    func testSlidingRearTiresBuildAPooledSmokeCloudThatClears() throws {
        let bench = try Bench()
        bench.drive(5.5, RaceInput(throttle: 1))
        XCTAssertLessThan(bench.effects.activeSmoke, 12, "a car rolling straight does not smoke its tyres")
        let entities = entityCount(bench.effects.root)
        bench.drive(1.2, RaceInput(steering: -0.74, throttle: 1, drift: true))
        XCTAssertTrue(bench.race.player.tailLoose)
        let puffs = bench.effects.smokePuffs
        XCTAssertGreaterThan(puffs.count, 40)
        XCTAssertGreaterThan(Set(puffs.map(\.shape)).count, 2, "puffs share one silhouette")
        XCTAssertTrue(puffs.allSatisfy { $0.position.y >= $0.ground && $0.radius < 3 })
        let car = bench.race.player
        let side = SIMD2(car.forward.y, -car.forward.x)
        let fresh = puffs.filter { $0.age < 0.06 }.map { simd_dot(SIMD2(Double($0.position.x), Double($0.position.z)) - car.position, side) }
        XCTAssertGreaterThan((fresh.max() ?? 0) - (fresh.min() ?? 0), 1.2, "both rear tyres smoke")
        XCTAssertEqual(entityCount(bench.effects.root), entities, "a drift must not create entities")
        bench.drive(6, RaceInput(brake: 1))
        XCTAssertLessThan(bench.effects.activeSmoke, 20)
    }

    func testEffectMaterialsAreUnlitAndEveryBatchIsOneMesh() throws {
        let bench = try Bench()
        let names = ["tire.smoke", "tire.skids", "road.dust", "wheel.blur", "effects.glow"]
        XCTAssertEqual(Set(bench.effects.root.children.map(\.name)).subtracting(["car.reflections"]), Set(names))
        for name in names {
            let model = try XCTUnwrap(bench.effects.root.findEntity(named: name) as? ModelEntity)
            let materials = try XCTUnwrap(model.model?.materials)
            XCTAssertEqual(materials.count, 1, name)
            XCTAssertTrue(materials[0] is UnlitMaterial, name)
        }
    }

    func testSkidRibbonsAreContinuousAndFollowTheRoadSurface() throws {
        let bench = try Bench(trackID: 1, mode: .drift)
        bench.drive(3.2, RaceInput())
        bench.drive(4.2, RaceInput(throttle: 1))
        bench.drive(0.9, RaceInput(steering: 0.8, throttle: 1, drift: true))
        for side in 0..<2 {
            let nodes = bench.effects.skidNodes(car: 0, side: side)
            XCTAssertGreaterThan(nodes.count, 12)
            for (previous, node) in zip(nodes, nodes.dropFirst()) where node.joined {
                XCTAssertLessThan(simd_distance(previous.center, node.center), 1.4)
                XCTAssertGreaterThan(simd_length(node.across), 0.08)
                let near = bench.race.track.nearest(to: SIMD2(Double(node.center.x), Double(node.center.z)))
                XCTAssertEqual(Double(node.center.y), bench.race.track.height(at: near.along), accuracy: 0.13)
            }
        }
        let contact = bench.vehicles[0].tyreContacts[2]
        let tyre = bench.vehicles[0].entity.convert(position: contact, to: nil)
        let tip = try XCTUnwrap(bench.effects.skidNodes(car: 0, side: 0).last)
        XCTAssertLessThan(simd_distance(SIMD2(tyre.x, tyre.z), SIMD2(tip.center.x, tip.center.z)), 0.05, "the mark ends at the tyre")
    }

    func testNitroLightsEveryExhaustWithoutCreatingEntities() throws {
        for id in [0, 2, 3, 5, 7, 8] {
            let car = try RaceVehicleModel(id: id)
            XCTAssertGreaterThanOrEqual(car.exhausts.count, 2, car.assetName)
            XCTAssertTrue(car.exhausts.contains { $0.x < 0 } && car.exhausts.contains { $0.x > 0 }, car.assetName)
            let rear = car.tyreContacts.suffix(2).map(\.z).reduce(0, +) / 2
            XCTAssertTrue(car.exhausts.allSatisfy { $0.z < rear }, car.assetName)
            XCTAssertLessThan(car.exhaustDirection().z, -0.95, car.assetName)
        }
        let bench = try Bench()
        bench.drive(6, RaceInput(throttle: 1))
        let idle = bench.effects.glowSprites
        let entities = entityCount(bench.effects.root)
        bench.drive(0.3, RaceInput(throttle: 1, nitro: true))
        XCTAssertTrue(bench.race.player.boosting)
        let lit = bench.effects.glowSprites
        XCTAssertGreaterThan(lit, idle + 20)
        XCTAssertEqual(entityCount(bench.effects.root), entities)
        bench.drive(1.4, RaceInput(throttle: 1))
        XCTAssertLessThan(bench.effects.glowSprites, lit - 15)
    }

    func testWallHitsThrowSparksAndRecoverQuietly() throws {
        let bench = try Bench(trackID: 0, mode: .drift)
        bench.drive(3.1, RaceInput())
        bench.drive(3, RaceInput(throttle: 1))
        XCTAssertEqual(bench.effects.liveSparks, 0)
        var most = 0
        for _ in 0..<240 {
            bench.drive(1.0 / 60, RaceInput(steering: 1, throttle: 1))
            most = max(most, bench.effects.liveSparks)
        }
        XCTAssertGreaterThan(bench.race.collisionCount, 0)
        XCTAssertGreaterThan(most, 8)
        bench.effects.reset()
        XCTAssertEqual(bench.effects.liveSparks, 0)
        XCTAssertTrue(bench.effects.smokePuffs.isEmpty)
        XCTAssertTrue(bench.effects.skidNodes(car: 0, side: 0).isEmpty)
    }

    func testRivalsSmokeTheirTyresToo() throws {
        let bench = try Bench(trackID: 0, mode: .circuit)
        bench.drive(3.6, RaceInput())
        let start = SIMD2(Double(bench.vehicles[0].entity.position.x), Double(bench.vehicles[0].entity.position.z))
        XCTAssertTrue(bench.effects.smokePuffs.contains { simd_distance(SIMD2(Double($0.position.x), Double($0.position.z)), start) > 5 },
                      "the grid launches with smoke from the rivals")
    }

    func testThickSmokeNeverHidesMoreThanAThirdOfTheCar() {
        let camera = PerspectiveCamera()
        camera.look(at: [0, 1, 0], from: [0, 2, -6], relativeTo: nil)
        let view = RaceEffectView(camera: camera)
        var dice = RaceEffectDice()
        for count in [2, 12, 80, 240] {
            var screen = RaceSmokeScreen()
            screen.begin()
            let spot = SIMD3<Float>(0, 0.8, 0)
            screen.cover(spot, in: view)
            let depth = simd_dot(spot - view.eye, view.forward), height = simd_dot(spot - view.eye, view.up)
            let puffs = (0..<count).map { _ in SIMD3<Float>(dice.signed(), height + dice.signed(), depth - dice.unit() * 3) }
            for puff in puffs { screen.add(puff, radius: 1, strength: 0.8) }
            var load: Float = 0
            for puff in puffs {
                let scale = puff.z / depth, x = -puff.x, y = height * scale - puff.y
                load += RaceSmokeScreen.profile(x * x + y * y) * 0.8 * RaceSmokeScreen.thickness * screen.clearance(puff, radius: 1)
            }
            XCTAssertLessThan(1 - exp(-load), 0.42, "\(count) puffs")
            XCTAssertEqual(screen.clearance([0, height, depth + 2], radius: 1), 1, "smoke beyond the car stays thick")
            XCTAssertEqual(screen.clearance([4, height, depth - 1], radius: 1), 1, "smoke beside the car stays thick")
        }
    }

    func testLampGlowSitsOnTheLenses() throws {
        for id in VehicleSkin.catalog.indices {
            let car = try RaceVehicleModel(id: id)
            let body = try XCTUnwrap(car.entity.findEntity(named: "body"))
            for (lamps, name) in [(car.tailLamps, "BodyTaillights"), (car.headLamps, "BodyHeadlights")] {
                XCTAssertTrue(lamps.contains { $0.center.x < -0.2 } && lamps.contains { $0.center.x > 0.2 }, "\(car.assetName) \(name)")
                let lens = RaceVehicleModel.triangles(of: try XCTUnwrap(car.entity.findEntity(named: name)), relativeTo: body)
                for lamp in lamps {
                    let gap = lens.map { simd_distance(($0.0 + $0.1 + $0.2) / 3, lamp.center) }.min() ?? 9
                    XCTAssertLessThan(gap, 0.13, "\(car.assetName) \(name): glow at \(lamp.center) is off the lens")
                    XCTAssertGreaterThan(lamp.facing.z * (name == "BodyTaillights" ? -1 : 1), 0.2, car.assetName)
                }
            }
        }
    }

    func testSpritesNeverRewriteAMeshTheScreenMayStillShow() throws {
        let batch = try RaceQuadBatch(name: "ring", capacity: 8, material: UnlitMaterial(), order: 0)
        var shown = [ObjectIdentifier]()
        for _ in 0..<12 {
            batch.begin(at: .zero)
            batch.sprite([0, 1, 0], [0.5, 0, 0], [0, 0.5, 0], RaceSpriteCell(column: 0, row: 0, columns: 4, rows: 4))
            batch.commit()
            batch.upload()
            shown.append(ObjectIdentifier(try XCTUnwrap(batch.entity.model?.mesh)))
        }
        for index in 3..<shown.count { XCTAssertEqual(Set(shown[(index - 3)...index]).count, 4, "a mesh came back after fewer than three frames") }
        XCTAssertEqual(Set(shown).count, RaceQuadBatch.framesInFlight)
    }

    func testEveryTailpipeHasItsOwnFlame() throws {
        for id in VehicleSkin.catalog.indices {
            let car = try RaceVehicleModel(id: id)
            let body = try XCTUnwrap(car.entity.findEntity(named: "body"))
            XCTAssertEqual(car.exhausts.count, [1, 6, 10].contains(id) ? 4 : 2, car.assetName)
            for side in ["L", "R"] {
                let pipe = try XCTUnwrap(car.entity.findEntity(named: "Exhaust_bore_\(side)"))
                let pipes = RaceVehicleModel.islands(of: pipe, relativeTo: body)
                for mouth in pipes {
                    XCTAssertTrue(car.exhausts.contains { abs($0.x - mouth.center.x) < 0.003 && abs($0.y - mouth.center.y) < 0.003 && abs($0.z - mouth.min.z) < 0.003 },
                                  "\(car.assetName): no flame in the pipe at \(mouth.center)")
                }
            }
        }
    }

    func testRivalHeadlightsFadeInsteadOfVanishingBehindTheCamera() throws {
        let bench = try Bench(trackID: 2, mode: .circuit)
        bench.drive(3.4, RaceInput(throttle: 1))
        XCTAssertEqual(bench.race.phase, .racing)
        let beams = try XCTUnwrap(bench.effects.root.findEntity(named: "headlight.beams"))
        let shadow = try XCTUnwrap(bench.vehicles[0].entity.findEntity(named: "contact.shadow"))
        XCTAssertLessThan(try XCTUnwrap(beams.components[ModelSortGroupComponent.self]).order,
                          try XCTUnwrap(shadow.components[ModelSortGroupComponent.self]).order, "a rival's beam must not light up the shadow under a car")
        let field = [bench.race.player] + bench.race.opponents
        let view = RaceEffectView(camera: bench.camera)
        let rival = bench.vehicles[1].entity
        var seen = [Float]()
        for step in 0...175 {
            rival.position = view.eye + view.forward * (10 - Float(step) * 0.2) + view.right * 2.5 - SIMD3(0, 2, 0)
            bench.effects.update(bench.race, field: field, vehicles: bench.vehicles, dt: 1.0 / 60)
            seen.append(bench.effects.beamLight)
        }
        let first = try XCTUnwrap(seen.first), last = try XCTUnwrap(seen.last)
        XCTAssertGreaterThan(first - last, 0.08, "a rival far behind the camera no longer lights the road")
        for (previous, next) in zip(seen, seen.dropFirst()) { XCTAssertLessThan(abs(next - previous), (first - last) * 0.03) }
    }

    func testFaintSmokeFadesInFineSteps() {
        let levels = stride(from: Float(1), through: 0, by: -0.002).map { RacePuffField.level($0) }
        let drawn = levels.compactMap { $0 }
        XCTAssertEqual(drawn, drawn.sorted(), "less smoke must never draw a thicker puff")
        XCTAssertEqual(Set(drawn).count, 40)
        XCTAssertNil(RacePuffField.level(0))
        XCTAssertNil(RacePuffField.level(0.007))
        XCTAssertNotNil(RacePuffField.level(0.02), "the last visible step is about one percent")
    }

    func testFlashesStartWhereTheyAreFired() throws {
        let glow = try RaceGlowField(camera: PerspectiveCamera(), night: false)
        let spot = SIMD3<Float>(0, 0.4, -6), pace = SIMD3<Float>(0, 0, -50)
        glow.emit(.init(position: spot, velocity: pace, life: 0.2, size: 1, power: 1, sprite: .ignition))
        glow.emit(.init(position: spot, velocity: pace, ground: 0, life: 0.2, width: 0.03, heat: 1))
        glow.stepSparks(1.0 / 60)
        XCTAssertEqual(glow.bursts[0].position, spot, "the flash left the tailpipe one frame early")
        XCTAssertEqual(glow.sparks[0].position, spot)
        glow.stepSparks(1.0 / 60)
        XCTAssertEqual(glow.bursts[0].position.z, spot.z + pace.z / 60, accuracy: 0.001)
    }

    func testDesertDustRisesBesideTheRearTyres() throws {
        let bench = try Bench(trackID: 3, mode: .drift, vehicleID: 1)
        bench.drive(7, RaceInput(throttle: 1))
        let car = bench.race.player, side = SIMD2(car.forward.y, -car.forward.x)
        let fresh = bench.effects.dustPuffs.filter { $0.age < 0.05 }.map { puff -> SIMD2<Double> in
            let offset = SIMD2(Double(puff.position.x), Double(puff.position.z)) - car.position
            return SIMD2(simd_dot(offset, side), simd_dot(offset, car.forward))
        }
        XCTAssertFalse(fresh.isEmpty)
        let track = Double(abs(bench.vehicles[0].tyreContacts[2].x))
        for spot in fresh {
            XCTAssertGreaterThan(abs(spot.x), track, "dust rose under the car")
            XCTAssertLessThan(spot.y, 0, "dust rose ahead of the rear wheels")
        }
    }
}
