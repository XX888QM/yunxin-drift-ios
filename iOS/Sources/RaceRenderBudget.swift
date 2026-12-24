import Foundation

struct RaceRenderBudget {
    static let highest = 4
    static let gpuBudget = 5.5
    static let slowFrame = 19.5

    private(set) var level: Int
    private(set) var ceiling = highest
    private(set) var occlusion: Float
    private(set) var reflection: Float
    private(set) var shafts: Float
    private var load = 0.0
    private var interval = 1000.0 / 60
    private var heavy = 0
    private var light = 0
    private var patience = 600
    private var sinceRise = Int.max / 2

    init(level: Int = highest) {
        self.level = min(Self.highest, max(0, level))
        occlusion = level >= 2 ? 1 : 0
        reflection = level >= 1 ? 1 : 0
        shafts = level >= 3 ? 1 : 0
    }

    var occlusionTaps: Int { level >= 4 ? 12 : 8 }
    var reflectionSteps: Int { [12, 14, 18, 22, 26][level] }
    var motionTaps: Int { [8, 10, 14, 20, 26][level] }

    static func ceiling(thermal: ProcessInfo.ThermalState, lowPower: Bool) -> Int {
        let heat: Int
        switch thermal {
        case .nominal: heat = highest
        case .fair: heat = 3
        case .serious: heat = 1
        default: heat = 0
        }
        return lowPower ? min(heat, 2) : heat
    }

    static func renderScale(level: Int, points: CGSize, native: CGFloat) -> CGFloat {
        let pixels: [CGFloat] = [1_200_000, 1_500_000, 2_000_000, 2_500_000, 3_000_000]
        let wanted = (pixels[min(highest, max(0, level))] / max(1, points.width * points.height)).squareRoot()
        return min(native, max(1, (wanted * 20).rounded(.down) / 20))
    }

    mutating func limit(to value: Int) {
        ceiling = min(Self.highest, max(0, value))
        if level > ceiling { level = ceiling; heavy = 0; light = 0 }
    }

    mutating func record(gpu: Double, interval gap: Double) {
        load += (min(gpu, 40) - load) * 0.06
        interval += (min(max(gap, 0), 40) - interval) * 0.06
        sinceRise = min(sinceRise + 1, Int.max / 2)
        let over = load > Self.gpuBudget || (interval > Self.slowFrame && load > Self.gpuBudget * 0.55)
        let under = load < Self.gpuBudget * 0.5 && interval < Self.slowFrame - 2
        heavy = over ? heavy + 1 : max(0, heavy - 2)
        light = under ? light + 1 : 0
        if heavy >= 40, level > 0 {
            if sinceRise < 1_200 { patience = min(patience * 2, 36_000) }
            level -= 1
            heavy = 0
            light = 0
        } else if light >= patience, level < ceiling {
            level += 1
            light = 0
            sinceRise = 0
        }
    }

    mutating func advance(_ dt: Float) {
        let step = max(0, dt) / 0.7
        func ease(_ value: Float, _ on: Bool) -> Float { on ? min(1, value + step) : max(0, value - step) }
        occlusion = ease(occlusion, level >= 2)
        reflection = ease(reflection, level >= 1)
        shafts = ease(shafts, level >= 3)
    }
}
