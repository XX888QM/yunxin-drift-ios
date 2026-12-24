import Foundation

enum RaceFeel {
    static let restFieldOfView: Float = 47

    static func targetFieldOfView(speed: Double, topSpeed: Double, boosting: Bool) -> Float {
        let fraction = Float(min(1.35, max(0, speed / max(topSpeed, 1))))
        let wide = min(1, fraction) * 15 + max(0, fraction - 1) * 6
        return restFieldOfView + wide + (boosting ? 9 : 0)
    }

    static func shakeAmplitude(speed: Double, topSpeed: Double, reduceMotion: Bool) -> Float {
        if reduceMotion { return 0 }
        let fraction = speed / max(topSpeed, 1)
        guard fraction > 0.62 else { return 0 }
        return Float(min(0.018, (fraction - 0.62) * 0.04))
    }
}
