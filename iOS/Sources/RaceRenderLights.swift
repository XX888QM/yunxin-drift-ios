import RealityKit
import UIKit
import simd

@MainActor final class RaceRenderLights {
    static let shadowSpan: Float = 44
    static let shadowDepth: Float = 120

    private let sun: DirectionalLight
    private let studioShadow: DirectionalLightComponent.Shadow?
    private var direction = SIMD3<Float>(0, 1, 0)

    init(sun: DirectionalLight) {
        self.sun = sun
        studioShadow = sun.shadow
    }

    func showStudio(from position: SIMD3<Float>, intensity: Float, color: UIColor) {
        sun.shadow = studioShadow
        sun.light.intensity = intensity
        sun.light.color = color
        sun.look(at: .zero, from: position, relativeTo: nil)
    }

    func showTrack(_ atmosphere: RaceAtmosphere) {
        direction = simd_normalize(atmosphere.sunDirection)
        sun.light.intensity = atmosphere.sunIntensity * Self.grazingGain(direction.y)
        sun.light.color = atmosphere.sunColor
        var shadow = DirectionalLightComponent.Shadow()
        shadow.shadowProjection = .fixed(zNear: 1, zFar: Self.shadowDepth, orthographicScale: Self.shadowSpan)
        sun.shadow = shadow
        follow(.zero, heading: 0)
    }

    static func reflections(for atmosphere: RaceAtmosphere) -> Entity? {
        guard let sky = try? EnvironmentResource.load(named: "car_" + atmosphere.environment) else { return nil }
        let lamp = Entity()
        lamp.name = "car.reflections"
        lamp.components.set(ImageBasedLightComponent(source: .single(sky), intensityExponent: atmosphere.lightingExponent + atmosphere.carLight))
        return lamp
    }

    static func reflect(_ lamp: Entity, on car: Entity) {
        car.components.set(ImageBasedLightReceiverComponent(imageBasedLight: lamp))
        car.children.forEach { reflect(lamp, on: $0) }
    }

    static func grazingGain(_ elevation: Float) -> Float { min(1.75, max(1, 0.81 / max(0.1, elevation))) }

    func follow(_ car: SIMD3<Float>, heading: Float) {
        let ahead = SIMD3<Float>(sin(heading), 0, cos(heading))
        let turn = simd_quatf(from: [0, 0, 1], to: direction)
        let step = Self.shadowSpan / 1024
        var local = turn.inverse.act(car + ahead * 10)
        local.x = (local.x / step).rounded() * step
        local.y = (local.y / step).rounded() * step
        local.z = (local.z / step).rounded() * step + Self.shadowDepth * 0.5
        sun.transform = Transform(rotation: turn, translation: turn.act(local))
    }
}
