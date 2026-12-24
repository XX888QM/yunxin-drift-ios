import CoreHaptics
import UIKit

final class RaceHaptics: @unchecked Sendable {
    enum Moment: Equatable {
        case tap, coin, gate, skill(step: Int), impact(strength: Float), nitro, drift, countdown, go, reward, win, lose
    }

    private let queue = DispatchQueue(label: "com.yunxin.drift.haptics", qos: .userInteractive)
    private let supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private var engine: CHHapticEngine?
    private var failed = false

    func prepare() {
        guard supported else { return }
        queue.async { [weak self] in _ = self?.running() }
    }

    @MainActor func play(_ moment: Moment) {
        guard supported else { return Self.fallback(moment) }
        queue.async { [weak self] in
            guard let self else { return }
            guard let engine = self.running(),
                  let pattern = try? CHHapticPattern(events: Self.events(for: moment), parameters: []),
                  let player = try? engine.makePlayer(with: pattern), (try? player.start(atTime: CHHapticTimeImmediate)) != nil else {
                Task { @MainActor in Self.fallback(moment) }
                return
            }
        }
    }

    private func running() -> CHHapticEngine? {
        if engine == nil, !failed {
            engine = try? CHHapticEngine()
            engine?.playsHapticsOnly = true
            engine?.isAutoShutdownEnabled = true
            engine?.resetHandler = { [weak self] in self?.queue.async { [weak self] in self?.engine = nil } }
            failed = engine == nil
        }
        guard let engine, (try? engine.start()) != nil else { return nil }
        return engine
    }

    static func events(for moment: Moment) -> [CHHapticEvent] {
        switch moment {
        case .tap: [hit(0, 0.42, 0.55)]
        case .coin: [hit(0, 0.34, 0.85)]
        case .gate: [hit(0, 0.55, 0.45), hit(0.075, 0.75, 0.70)]
        case .skill(let step):
            [hit(0, 0.42 + 0.07 * Float(min(4, max(0, step))), 0.62), hit(0.07, 0.36 + 0.07 * Float(min(4, max(0, step))), 0.80)]
        case .impact(let strength):
            strength < 0.3
                ? [hit(0, 0.45 + strength, 0.35)]
                : [hit(0, min(1, 0.62 + 0.45 * strength), 0.28), hum(0.02, 0.10 + 0.12 * Double(strength), 0.55 * strength, 0.12), hit(0.09, 0.45 * strength, 0.50)]
        case .nitro: [hit(0, 0.90, 0.35), hum(0.02, 0.30, 0.55, 0.42)]
        case .drift: [hit(0, 0.38, 0.25), hum(0.01, 0.18, 0.30, 0.15)]
        case .countdown: [hit(0, 0.55, 0.50)]
        case .go: [hit(0, 1, 0.55), hum(0.01, 0.22, 0.50, 0.40)]
        case .reward: [hit(0, 0.45, 0.60), hit(0.09, 0.62, 0.72), hit(0.18, 0.85, 0.85)]
        case .win: [hit(0, 0.60, 0.45), hit(0.35, 0.60, 0.50), hit(0.70, 1, 0.60), hum(0.71, 0.32, 0.45, 0.30)]
        case .lose: [hit(0, 0.60, 0.30), hit(0.30, 0.48, 0.22), hum(0.60, 0.30, 0.34, 0.08)]
        }
    }

    private static func hit(_ time: Double, _ strength: Float, _ sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: strength),
                                                               CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)], relativeTime: time)
    }

    private static func hum(_ time: Double, _ duration: Double, _ strength: Float, _ sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: strength),
                                                                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
                                                                CHHapticEventParameter(parameterID: .sustained, value: 0),
                                                                CHHapticEventParameter(parameterID: .decayTime, value: Float(duration))],
                      relativeTime: time, duration: duration)
    }

    @MainActor private static func fallback(_ moment: Moment) {
        let style: UIImpactFeedbackGenerator.FeedbackStyle = switch moment {
        case .impact(let strength) where strength >= 0.3: .heavy
        case .gate, .nitro, .go, .win, .lose, .reward: .medium
        default: .light
        }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
}
