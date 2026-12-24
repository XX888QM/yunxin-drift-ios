import Metal
import RealityKit
import XCTest
import simd
@testable import YunxinDrift

@MainActor final class RaceRenderTests: XCTestCase {
    private let width = 256, height = 128

    func testBudgetIgnoresASpikeAndStepsDownOnceUnderSteadyLoad() {
        var budget = RaceRenderBudget()
        budget.record(gpu: 38, interval: 40)
        for _ in 0..<120 { budget.record(gpu: 2, interval: 16.7) }
        XCTAssertEqual(budget.level, 4)
        var levels = [Int]()
        for _ in 0..<130 {
            budget.record(gpu: 9, interval: 16.7)
            levels.append(budget.level)
        }
        XCTAssertLessThan(budget.level, 4)
        XCTAssertEqual(levels, levels.sorted(by: >), "Quality may only fall while the load stays high")
        XCTAssertTrue(zip(levels, levels.dropFirst()).allSatisfy { $0 - $1 <= 1 })
    }

    func testBudgetWaitsLongerAfterEveryFailedUpgrade() {
        var budget = RaceRenderBudget(level: 3)
        var climbs = [Int]()
        for frame in 0..<40_000 {
            let before = budget.level
            budget.record(gpu: before == 4 ? 9 : 2, interval: 16.7)
            if budget.level > before { climbs.append(frame) }
        }
        XCTAssertGreaterThan(climbs.count, 2)
        let gaps = zip(climbs.dropFirst(), climbs).map { $0 - $1 }
        XCTAssertEqual(gaps, gaps.sorted())
        XCTAssertGreaterThan(gaps[gaps.count - 1], gaps[0] * 3)
    }

    func testBudgetEffectsFadeInsteadOfSwitching() {
        var budget = RaceRenderBudget()
        budget.limit(to: 0)
        XCTAssertEqual(budget.level, 0)
        var last = budget.occlusion
        for _ in 0..<90 {
            budget.advance(1 / 60)
            XCTAssertLessThan(abs(budget.occlusion - last), 0.05)
            last = budget.occlusion
        }
        XCTAssertEqual(budget.occlusion, 0)
        XCTAssertEqual(budget.reflection, 0)
        for _ in 0..<2_000 { budget.record(gpu: 1, interval: 16.7) }
        XCTAssertEqual(budget.level, 0, "Quality must respect the ceiling")
    }

    func testHeatAndLowPowerCapQuality() {
        XCTAssertEqual(RaceRenderBudget.ceiling(thermal: .nominal, lowPower: false), 4)
        XCTAssertEqual(RaceRenderBudget.ceiling(thermal: .nominal, lowPower: true), 2)
        XCTAssertLessThan(RaceRenderBudget.ceiling(thermal: .serious, lowPower: false), 2)
        XCTAssertEqual(RaceRenderBudget.ceiling(thermal: .critical, lowPower: true), 0)
    }

    func testRenderScaleFollowsQualityAndNeverExceedsTheScreen() {
        let phone = CGSize(width: 956, height: 440)
        let scales = (0...4).map { RaceRenderBudget.renderScale(level: $0, points: phone, native: 3) }
        XCTAssertEqual(scales, scales.sorted())
        XCTAssertGreaterThan(scales[0], 1.5)
        XCTAssertLessThanOrEqual(scales[4], 3)
        XCTAssertEqual(RaceRenderBudget.renderScale(level: 4, points: CGSize(width: 667, height: 375), native: 2), 2)
    }

    func testShadowMapMovesInWholeTexelsWithTheCar() {
        let sun = DirectionalLight()
        let lights = RaceRenderLights(sun: sun)
        lights.showTrack(RaceAtmosphere.coast)
        lights.follow([12, 1, -40], heading: 0.4)
        let start = sun.position
        let across = sun.orientation.inverse
        let texel = RaceRenderLights.shadowSpan / 1024
        for index in 1..<200 {
            let move = Float(index) * 0.013
            lights.follow([12 + move, 1, -40 + move * 2], heading: 0.4)
            let steps = across.act(sun.position - start) / texel
            XCTAssertEqual(steps.x, steps.x.rounded(), accuracy: 0.02)
            XCTAssertEqual(steps.y, steps.y.rounded(), accuracy: 0.02)
        }
        XCTAssertGreaterThan(simd_distance(start, sun.position), 2)
    }

    func testEveryCircuitHasAUsableSunAndGrade() {
        for track in RaceTrack.catalog + [RaceTrack.arena] {
            let value = RaceAtmosphere.make(for: track)
            XCTAssertGreaterThan(simd_normalize(value.sunDirection).y, 0.1, track.name)
            XCTAssertLessThan(value.fog.maximum, 1, track.name)
            XCTAssertGreaterThan(value.look.exposure, 0.5, track.name)
            XCTAssertTrue((0...1).contains(value.wetness), track.name)
        }
    }

    func testFogGrowsWithDistanceAndLeavesTheForegroundAlone() throws {
        let bench = try Bench(width: width, height: height)
        var atmosphere = RaceAtmosphere.coast
        plain(&atmosphere)
        atmosphere.fog.color = [0.1, 0.2, 0.9]
        atmosphere.fog.sunColor = atmosphere.fog.color
        atmosphere.fog.density = 0.01
        let near = try bench.render(atmosphere, metres: 6), middle = try bench.render(atmosphere, metres: 90), far = try bench.render(atmosphere, metres: 600)
        XCTAssertEqual(near.z, near.x, accuracy: 0.02)
        XCTAssertGreaterThan(middle.z - middle.x, 0.05)
        XCTAssertGreaterThan(far.z - far.x, middle.z - middle.x)
    }

    func testMissingDepthNeverHazesThePicture() throws {
        let bench = try Bench(width: width, height: height)
        var atmosphere = RaceAtmosphere.city
        plain(&atmosphere)
        atmosphere.fog.color = [0.1, 0.2, 0.9]
        atmosphere.fog.density = 0.05
        var last = SIMD3<Float>.zero
        for _ in 0..<20 { last = try bench.render(atmosphere, metres: nil) }
        XCTAssertEqual(last.z, last.x, accuracy: 0.02)
    }

    func testReduceMotionRemovesSpeedEffects() throws {
        let bench = try Bench(width: width, height: height)
        var atmosphere = RaceAtmosphere.desert
        plain(&atmosphere)
        let still = try bench.picture(atmosphere, metres: 12, moving: false, reduceMotion: true)
        let fast = try bench.picture(atmosphere, metres: 12, moving: true, reduceMotion: true)
        let streaked = try bench.picture(atmosphere, metres: 12, moving: true, reduceMotion: false)
        XCTAssertEqual(still, fast)
        XCTAssertNotEqual(still, streaked)
    }

    func testBlurredBackgroundStaysBehindANearBarrier() throws {
        let bench = try Bench(width: 2048, height: 1024)
        var atmosphere = RaceAtmosphere.desert
        plain(&atmosphere)
        let edge = 1500
        let still = try bench.barrier(atmosphere, edge: edge, moving: false), fast = try bench.barrier(atmosphere, edge: edge, moving: true)
        func level(_ bytes: [UInt8], _ x: Int) -> Int { Int(bytes[(512 * 2048 + x) * 4]) }
        XCTAssertLessThan(level(still, edge + 4), 60)
        XCTAssertGreaterThan(level(still, edge - 40), 180)
        XCTAssertLessThan(level(fast, edge + 30), 62, "the bright distance shines through the barrier")
        XCTAssertLessThan(level(fast, edge + 6), 130, "the edge of the barrier dissolved")
        XCTAssertGreaterThan(level(fast, edge - 40), 180, "the barrier smeared over the distance")
    }

    private func plain(_ value: inout RaceAtmosphere) {
        value.fog.density = 0
        value.wetness = 0
        value.look = RaceLook()
        value.look.sunGlow = 0
        value.look.bloomStrength = 0
        value.look.vignette = 0
        value.look.grain = 0
        value.look.occlusion = 0
    }
}

@MainActor private final class Bench {
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let post = RacePostProcess()
    private let source, target: MTLTexture
    private let width, height: Int
    private let camera = PerspectiveCamera()
    private let still = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
    private let fast = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
    private let projection: simd_float4x4

    init(width: Int, height: Int) throws {
        device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        queue = try XCTUnwrap(device.makeCommandQueue())
        self.width = width
        self.height = height
        post.prepare(device: device)
        XCTAssertTrue(post.ready, post.failure ?? "")
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: width, height: height, mipmapped: false)
        descriptor.usage = [.shaderRead, .shaderWrite]
        descriptor.storageMode = .shared
        source = try XCTUnwrap(device.makeTexture(descriptor: descriptor))
        target = try XCTUnwrap(device.makeTexture(descriptor: descriptor))
        let near: Float = 0.1, far: Float = 1_800
        projection = simd_float4x4(columns: ([1, 0, 0, 0], [0, 2, 0, 0], [0, 0, near / (far - near), -1], [0, 0, near * far / (far - near), 0]))
        for _ in 0..<240 where still.phase != .racing { still.step(1 / 60, input: RaceInput()) }
        for _ in 0..<480 { fast.step(1 / 60, input: RaceInput(throttle: 1)) }
        XCTAssertEqual(still.phase, .racing)
        XCTAssertGreaterThan(fast.player.speed, 20)
    }

    func render(_ atmosphere: RaceAtmosphere, metres: Float?) throws -> SIMD3<Float> {
        fill { _, _ in 118 }
        try draw(atmosphere, metres: metres, moving: false, reduceMotion: true)
        let at = (height / 2 * width + width / 2) * 4
        let bytes = pixels()
        return SIMD3(Float(bytes[at + 2]), Float(bytes[at + 1]), Float(bytes[at])) / 255
    }

    func picture(_ atmosphere: RaceAtmosphere, metres: Float, moving: Bool, reduceMotion: Bool) throws -> [UInt8] {
        fill { x, y in (x / 6 + y / 6) % 2 == 0 ? 60 : 170 }
        try draw(atmosphere, metres: metres, moving: moving, reduceMotion: reduceMotion)
        return pixels()
    }

    func barrier(_ atmosphere: RaceAtmosphere, edge: Int, moving: Bool) throws -> [UInt8] {
        fill { x, _ in x < edge ? 200 : 40 }
        try draw(atmosphere, metres: 400, moving: moving, reduceMotion: false) { x in x < edge ? 400 : 6 }
        return pixels()
    }

    private func fill(_ value: (Int, Int) -> UInt8) {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height { for x in 0..<width { for c in 0..<3 { bytes[(y * width + x) * 4 + c] = value(x, y) } } }
        source.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: bytes, bytesPerRow: width * 4)
    }

    private func pixels() -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        target.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        return bytes
    }

    private func draw(_ atmosphere: RaceAtmosphere, metres: Float?, moving: Bool, reduceMotion: Bool, profile: ((Int) -> Float)? = nil) throws {
        let race = moving ? fast : still
        let place = race.player.position, ahead = place + race.player.forward * 10
        camera.look(at: [Float(ahead.x), 30, Float(ahead.y)], from: [Float(place.x), 30, Float(place.y)], relativeTo: nil)
        post.showRace(RacePostFrame(race: race, atmosphere: atmosphere, camera: camera, reduceMotion: reduceMotion, dt: 1 / 60))
        let depthDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: width, height: height, mipmapped: false)
        depthDescriptor.usage = [.renderTarget, .shaderRead]
        depthDescriptor.storageMode = .private
        let depth = try XCTUnwrap(device.makeTexture(descriptor: depthDescriptor))
        let buffer = try XCTUnwrap(queue.makeCommandBuffer())
        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .store
        pass.depthAttachment.clearDepth = metres.map { Double(projection.columns.3.z / $0 - projection.columns.2.z) } ?? 0
        try XCTUnwrap(buffer.makeRenderCommandEncoder(descriptor: pass)).endEncoding()
        if let profile {
            let row = (0..<width).map { projection.columns.3.z / profile($0) - projection.columns.2.z }
            let values = Array(repeating: row, count: height).flatMap { $0 }
            let memory = try XCTUnwrap(device.makeBuffer(bytes: values, length: values.count * 4, options: .storageModeShared))
            let blit = try XCTUnwrap(buffer.makeBlitCommandEncoder())
            blit.copy(from: memory, sourceOffset: 0, sourceBytesPerRow: width * 4, sourceBytesPerImage: width * height * 4,
                      sourceSize: MTLSize(width: width, height: height, depth: 1), to: depth, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin())
            blit.endEncoding()
        }
        post.encode(source: source, depth: depth, target: target, projection: projection, buffer: buffer)
        buffer.commit()
        buffer.waitUntilCompleted()
        XCTAssertNil(buffer.error)
    }
}
