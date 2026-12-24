#if DEBUG && targetEnvironment(simulator)
import Foundation
import Metal
import ObjectiveC

final class RaceRenderSimulator: @unchecked Sendable {
    static let shared = RaceRenderSimulator()

    private let lock = NSLock()
    private var kept: MTLTexture?
    private var resolved: MTLTexture?
    private var pipeline: MTLRenderPipelineState?
    private var always: MTLDepthStencilState?
    private var installed = false

    func install(on device: MTLDevice) {
        lock.lock()
        defer { lock.unlock() }
        guard !installed, let queue = device.makeCommandQueue(), let buffer = queue.makeCommandBuffer(), let type = object_getClass(buffer) else { return }
        installed = true
        let name = NSSelectorFromString("renderCommandEncoderWithDescriptor:")
        guard let method = class_getInstanceMethod(type, name) else { return }
        typealias Original = @convention(c) (AnyObject, Selector, MTLRenderPassDescriptor) -> AnyObject?
        let original = unsafeBitCast(method_getImplementation(method), to: Original.self)
        let replacement: @convention(block) (AnyObject, MTLRenderPassDescriptor) -> AnyObject? = { [weak self] target, pass in
            if let depth = pass.depthAttachment, let texture = depth.texture, texture.sampleCount > 1, depth.storeAction == .dontCare {
                depth.storeAction = .store
                self?.keep(texture)
            }
            return original(target, name, pass)
        }
        method_setImplementation(method, imp_implementationWithBlock(replacement))
    }

    private func keep(_ texture: MTLTexture) {
        lock.lock()
        kept = texture
        lock.unlock()
    }

    func depth(like source: MTLTexture, buffer: MTLCommandBuffer) -> MTLTexture? {
        lock.lock()
        defer { lock.unlock() }
        guard let kept, kept.width == source.width, kept.height == source.height, prepare(buffer.device), let pipeline, let always else { return nil }
        if resolved?.width != source.width || resolved?.height != source.height {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: source.width, height: source.height, mipmapped: false)
            descriptor.usage = [.renderTarget, .shaderRead]
            descriptor.storageMode = .private
            resolved = buffer.device.makeTexture(descriptor: descriptor)
        }
        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = resolved
        pass.depthAttachment.loadAction = .dontCare
        pass.depthAttachment.storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(always)
        encoder.setFragmentTexture(kept, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        return resolved
    }

    private func prepare(_ device: MTLDevice) -> Bool {
        if pipeline != nil { return true }
        guard let library = try? device.makeLibrary(source: Self.source, options: nil) else { return false }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "raceCover")
        descriptor.fragmentFunction = library.makeFunction(name: "raceResolve")
        descriptor.depthAttachmentPixelFormat = .depth32Float
        pipeline = try? device.makeRenderPipelineState(descriptor: descriptor)
        let state = MTLDepthStencilDescriptor()
        state.depthCompareFunction = .always
        state.isDepthWriteEnabled = true
        always = device.makeDepthStencilState(descriptor: state)
        return pipeline != nil
    }

    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    vertex float4 raceCover(uint id [[vertex_id]]) {
        return float4(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0, 0.0, 1.0);
    }
    struct Resolved { float depth [[depth(any)]]; };
    fragment Resolved raceResolve(float4 position [[position]], depth2d_ms<float> source [[texture(0)]]) {
        return { source.read(uint2(position.xy), 0) };
    }
    """
}
#endif
