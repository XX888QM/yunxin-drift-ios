import Metal
import RealityKit
import UIKit
import simd

@MainActor struct RacePostFrame {
    let atmosphere: RaceAtmosphere
    let cameraToWorld: simd_float4x4
    let speedFraction: Double
    let boosting: Bool
    let reduceMotion: Bool
    let dt: Double
    let travel: SIMD3<Float>
    let cars: [simd_float4x4]
    let driving: Bool

    init(race: RaceSimulation, atmosphere: RaceAtmosphere, camera: PerspectiveCamera, reduceMotion: Bool, dt: Double) {
        self.atmosphere = atmosphere
        cameraToWorld = camera.transformMatrix(relativeTo: nil)
        let racing = race.phase == .racing
        speedFraction = racing ? race.player.speed / max(1, race.player.maximumSpeed) : 0
        boosting = racing && race.player.boosting
        self.reduceMotion = reduceMotion
        self.dt = dt
        driving = race.phase != .finished
        let velocity = race.player.velocity
        travel = racing ? SIMD3(Float(velocity.x), 0, Float(velocity.y)) : .zero
        let view = cameraToWorld
        cars = ([race.player] + (race.mode == .circuit ? race.opponents : [])).prefix(4).map { car in
            let road = race.track.sample(at: car.lastAlong)
            let incline = simd_quatf(angle: -Float(atan(road.grade)), axis: [Float(road.right.x), 0, Float(road.right.y)])
            var place = simd_float4x4(incline * simd_quatf(angle: Float(car.heading), axis: [0, 1, 0]))
            place.columns.3 = [Float(car.position.x), Float(road.height) + 0.025, Float(car.position.y), 1]
            return place.inverse * view
        }
    }
}

final class RacePostProcess: @unchecked Sendable {
    private struct Scene {
        var look = RaceLook()
        var fog = RaceFog()
        var camera: simd_float4x4?
        var cars = [simd_float4x4]()
        var sun = SIMD3<Float>(0, 1, 0)
        var travel = SIMD3<Float>.zero
        var reach: Float = 0
        var chroma: Float = 0
        var wetness: Float = 0
        var puddles: Float = 1
        var glow: Float = 0
        var still = false

        mutating func goBlind() {
            fog.density = 0
            wetness = 0
            reach = 0
            glow = 0
            look.occlusion = 0
        }
    }

    private struct Targets {
        let color, reach, occlusionRaw, occlusion, reflectionRaw, reflection, motion: MTLTexture
        let down, up: [MTLTexture]
        let width, height: Int
    }

    private let lock = NSLock()
    private var scene = Scene()
    private var budget = RaceRenderBudget()
    private var pipelines = [String: MTLComputePipelineState]()
    private var targets: Targets?
    private var probe: MTLBuffer?
    private var lastGPUEnd: Double?
    private var lastEncode: Double?
    private var boost: Float = 0
    private var flare: Float = 1
    private var blindFrames = 0
    private var isReady = false
    private var message: String?
    private var seed: Float = 0
    private let adapts: Bool

    init() {
        #if targetEnvironment(simulator)
        adapts = false
        #else
        adapts = true
        #endif
        #if DEBUG
        if let fixed = UserDefaults.standard.object(forKey: "raceQuality") as? String, let level = Int(fixed) {
            budget = RaceRenderBudget(level: level)
        }
        #endif
        guard adapts else { return }
        let center = NotificationCenter.default
        for name in [ProcessInfo.thermalStateDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange] {
            center.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in self?.refreshCeiling() }
        }
        refreshCeiling()
    }

    var ready: Bool { locked { isReady } }
    var failure: String? { locked { message } }
    var qualityLevel: Int { locked { budget.level } }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private func refreshCeiling() {
        let info = ProcessInfo.processInfo
        let ceiling = RaceRenderBudget.ceiling(thermal: info.thermalState, lowPower: info.isLowPowerModeEnabled)
        locked { budget.limit(to: ceiling) }
    }

    static func startingLevel(for device: MTLDevice) -> Int {
        if device.supportsFamily(.apple9) { return 4 }
        if device.supportsFamily(.apple8) { return 3 }
        return device.supportsFamily(.apple7) ? 2 : 1
    }

    func prepare(device: MTLDevice) {
        guard !ready else { return }
        #if DEBUG && targetEnvironment(simulator)
        RaceRenderSimulator.shared.install(on: device)
        #endif
        do {
            let library = try device.makeLibrary(source: RaceRenderShaders.source, options: nil)
            var built = [String: MTLComputePipelineState]()
            for name in RaceRenderShaders.kernels {
                guard let function = library.makeFunction(name: name) else { throw CocoaError(.featureUnsupported) }
                built[name] = try device.makeComputePipelineState(function: function)
            }
            let memory = device.makeBuffer(length: 16, options: .storageModeShared)
            memory?.contents().initializeMemory(as: UInt8.self, repeating: 0, count: 16)
            locked {
                if adapts {
                    let ceiling = budget.ceiling
                    budget = RaceRenderBudget(level: min(ceiling, Self.startingLevel(for: device)))
                    budget.limit(to: ceiling)
                }
                pipelines = built
                probe = memory
                isReady = memory != nil
            }
        } catch {
            locked { message = String(describing: error) }
        }
    }

    func showStudio(_ look: RaceLook, camera: simd_float4x4) {
        var next = Scene()
        next.look = look
        next.camera = camera
        next.wetness = look.floorReflection
        next.puddles = 0
        next.still = true
        locked { scene = next }
    }

    @MainActor func showRace(_ frame: RacePostFrame) {
        let fraction = Float(min(1.3, max(0, frame.speedFraction)))
        var next = Scene()
        next.look = frame.atmosphere.look
        next.fog = frame.atmosphere.fog
        next.camera = frame.cameraToWorld
        next.cars = frame.cars
        next.sun = simd_normalize(frame.atmosphere.sunDirection)
        next.wetness = frame.atmosphere.wetness
        next.glow = frame.atmosphere.look.sunGlow
        next.still = frame.reduceMotion
        locked {
            let goal: Float = frame.boosting && !frame.reduceMotion ? 1 : 0
            flare += ((frame.driving ? 1 : 0) - flare) * Float(1 - exp(-max(0, frame.dt) * 3))
            next.look.flare *= flare
            boost += (goal - boost) * Float(1 - exp(-max(0, frame.dt) * (goal > boost ? 9 : 5)))
            if !frame.reduceMotion {
                let strength = max(0, min(1, (fraction - 0.25) / 0.6)) * next.look.motionBlur
                let shutter = (0.0062 + 0.0075 * boost) * strength
                next.travel = simd_make_float3(frame.cameraToWorld.inverse * SIMD4(frame.travel, 0)) * shutter
                next.reach = shutter > 0 ? 0.024 + 0.026 * boost : 0
                next.chroma = boost
            }
            scene = next
        }
    }

    private func frame(_ scene: Scene, budget: RaceRenderBudget, projection: simd_float4x4, aspect: Float) -> RaceRenderShaders.Frame {
        var value = RaceRenderShaders.Frame()
        let look = scene.look, fog = scene.fog
        value.lens = [1 / projection.columns.0.x, 1 / projection.columns.1.y, projection.columns.3.z, projection.columns.2.z]
        value.gain = SIMD4(look.gain * look.exposure, look.headlights)
        value.lift = SIMD4(look.lift, 0)
        value.shadows = SIMD4(look.shadowTint, fog.sky)
        value.highlights = SIMD4(look.highlightTint, 0)
        value.tone = [look.contrast, look.saturation, look.vignette, look.grain]
        value.bloom = [look.bloomThreshold, look.bloomStrength, look.bloomKnee, 0]
        value.detail = [look.occlusion * budget.occlusion, look.occlusionRadius, scene.chroma * look.fringe, seed]
        value.limits = [Float(budget.occlusionTaps), Float(budget.motionTaps), budget.shafts * look.sunShafts, Float(min(4, scene.cars.count))]
        guard let camera = scene.camera else { return value }
        value.camera = camera
        for (index, car) in scene.cars.prefix(4).enumerated() {
            withUnsafeMutableBytes(of: &value.cars) { $0.storeBytes(of: car, toByteOffset: index * MemoryLayout<simd_float4x4>.stride, as: simd_float4x4.self) }
        }
        value.fogColor = SIMD4(fog.color, fog.density)
        value.fogSun = SIMD4(fog.sunColor, fog.sunSharpness)
        value.fogShape = [fog.start, max(0.0005, fog.heightFalloff), fog.maximum, fog.baseHeight]
        value.motion = SIMD4(scene.travel, scene.reach)
        value.wet = [scene.wetness * budget.reflection, scene.puddles, Float(budget.reflectionSteps), look.reflectionStrength]
        let view = camera.inverse * SIMD4(scene.sun, 0)
        value.sun = SIMD4(scene.sun, scene.glow)
        if view.z < -0.05, scene.glow > 0 {
            let x = view.x / -view.z * projection.columns.0.x, y = view.y / -view.z * projection.columns.1.y
            let outside = max(abs(x), abs(y))
            let front = max(0, min(1, (1.7 - outside) / 0.6))
            value.sunView = [x * 0.5 + 0.5, 0.5 - y * 0.5, front, look.flare * max(0, min(1, (1.05 - outside) / 0.15))]
        }
        return value
    }

    func encode(_ context: ARView.PostProcessContext) {
        #if DEBUG
        RaceFrameMeter.shared.track(context.commandBuffer)
        #endif
        var depth = context.sourceDepthTexture
        #if DEBUG && targetEnvironment(simulator)
        if let kept = RaceRenderSimulator.shared.depth(like: context.sourceColorTexture, buffer: context.commandBuffer) { depth = kept }
        #endif
        encode(source: context.sourceColorTexture, depth: depth, target: context.targetColorTexture,
               projection: context.projection, buffer: context.commandBuffer)
        guard adapts else { return }
        context.commandBuffer.addCompletedHandler { [weak self] done in
            self?.note(start: done.gpuStartTime, end: done.gpuEndTime)
        }
    }

    private func note(start: Double, end: Double) {
        locked {
            if let last = lastGPUEnd, end > last { budget.record(gpu: (end - start) * 1000, interval: (end - last) * 1000) }
            lastGPUEnd = end
        }
    }

    func encode(source: MTLTexture, depth: MTLTexture, target: MTLTexture, projection: simd_float4x4, buffer: MTLCommandBuffer) {
        lock.lock()
        let now = ProcessInfo.processInfo.systemUptime
        budget.advance(Float(min(0.05, now - (lastEncode ?? now))))
        lastEncode = now
        var scene = scene
        let budget = budget, running = isReady
        let solid = probe?.contents().load(fromByteOffset: 4, as: Float.self) ?? 0
        blindFrames = solid > 0 ? 0 : min(blindFrames + 1, 1_000)
        if blindFrames > 12 { scene.goBlind() }
        seed = scene.still ? 0 : (seed + 7.13).truncatingRemainder(dividingBy: 97)
        var values = frame(scene, budget: budget, projection: projection, aspect: Float(source.width) / Float(source.height))
        lock.unlock()
        guard running, let probe, let set = allocate(buffer.device, source: source),
              let encoder = buffer.makeComputeCommandEncoder() else { return copy(source, to: target, buffer: buffer) }
        encoder.setBytes(&values, length: MemoryLayout<RaceRenderShaders.Frame>.stride, index: 0)
        encoder.setBuffer(probe, offset: 0, index: 1)
        func run(_ name: String, _ textures: [MTLTexture], size: MTLTexture? = nil) {
            guard let pipeline = pipelines[name], let last = size ?? textures.last else { return }
            encoder.setComputePipelineState(pipeline)
            for (index, texture) in textures.enumerated() { encoder.setTexture(texture, index: index) }
            let w = pipeline.threadExecutionWidth, h = max(1, pipeline.maxTotalThreadsPerThreadgroup / w)
            encoder.dispatchThreadgroups(MTLSize(width: (last.width + w - 1) / w, height: (last.height + h - 1) / h, depth: 1),
                                         threadsPerThreadgroup: MTLSize(width: w, height: h, depth: 1))
        }
        run("racePrepare", [source, depth, set.color, set.reach])
        if values.detail.x > 0 {
            run("raceOcclusion", [set.reach, set.occlusionRaw])
            run("raceOcclusionBlur", [set.occlusionRaw, set.reach, set.occlusion])
        }
        if values.wet.x > 0 {
            run("raceReflection", [set.reach, set.color, set.reflectionRaw])
            run("raceReflectionBlur", [set.reflectionRaw, set.reach, set.reflection])
        }
        if values.motion.w > 0 { run("raceMotion", [set.color, set.reach, set.motion]) }
        run("raceBright", [set.color, set.down[0]])
        for index in 1..<set.down.count { run("raceShrink", [set.down[index - 1], set.down[index]]) }
        var small = set.down[set.down.count - 1]
        for index in stride(from: set.down.count - 2, to: 0, by: -1) {
            run("raceGrow", [small, set.down[index], set.up[index]])
            small = set.up[index]
        }
        if let pipeline = pipelines["raceSunProbe"] {
            encoder.setComputePipelineState(pipeline)
            encoder.setTexture(set.reach, index: 0)
            encoder.dispatchThreadgroups(MTLSize(width: 1, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
        }
        run("raceGlow", [small, set.down[0], set.reach, set.up[0]])
        run("raceComposite", [source, target, depth, set.reach, set.occlusion, set.reflection, set.motion, set.up[0]], size: target)
        encoder.endEncoding()
    }

    private func copy(_ source: MTLTexture, to target: MTLTexture, buffer: MTLCommandBuffer) {
        guard let blit = buffer.makeBlitCommandEncoder() else { return }
        blit.copy(from: source, to: target)
        blit.endEncoding()
    }

    private func allocate(_ device: MTLDevice, source: MTLTexture) -> Targets? {
        if let targets, targets.width == source.width, targets.height == source.height { return targets }
        func make(_ format: MTLPixelFormat, _ divisor: Int) -> MTLTexture? {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(1, source.width / divisor),
                                                                      height: max(1, source.height / divisor), mipmapped: false)
            descriptor.usage = [.shaderRead, .shaderWrite]
            descriptor.storageMode = .private
            return device.makeTexture(descriptor: descriptor)
        }
        let down = [4, 8, 16, 32, 64].compactMap { make(.rg11b10Float, $0) }
        let up = [4, 8, 16, 32].compactMap { make(.rg11b10Float, $0) }
        guard let color = make(.rg11b10Float, 2), let reach = make(.r32Float, 2),
              let occlusionRaw = make(.r8Unorm, 2), let occlusion = make(.r8Unorm, 2),
              let reflectionRaw = make(.rgba16Float, 2), let reflection = make(.rgba16Float, 2),
              let motion = make(.rgba16Float, 2), down.count == 5, up.count == 4 else { return nil }
        targets = Targets(color: color, reach: reach, occlusionRaw: occlusionRaw, occlusion: occlusion, reflectionRaw: reflectionRaw,
                          reflection: reflection, motion: motion, down: down, up: up, width: source.width, height: source.height)
        return targets
    }
}
