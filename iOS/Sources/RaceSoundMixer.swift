import AVFAudio
import os

enum RaceLoop: Int, CaseIterable {
    case road, kerb, scrub, squeal, wind, nitro, scrape, rival

    var sample: String? {
        switch self {
        case .road: "road-loop"
        case .kerb: "kerb-loop"
        case .scrub: "tire-scrub-loop"
        case .squeal: "tire-screech-loop"
        case .wind: "wind-loop"
        case .nitro: "nitro-loop"
        case .scrape: "rail-scrape-loop"
        case .rival: nil
        }
    }

    fileprivate var attack: Double { [0.10, 0.015, 0.045, 0.040, 0.22, 0.050, 0.012, 0.070][rawValue] }
    fileprivate var release: Double { [0.16, 0.050, 0.110, 0.130, 0.30, 0.200, 0.080, 0.090][rawValue] }
    fileprivate var spread: Double { [1, 0, 1.06, 0.92, 1, 0.94, 1.09, 0][rawValue] }
}

struct RaceSoundTargets: Equatable {
    var rpm: Float = 950
    var load: Float = 0
    var engine: Float = 0
    var limiter: Float = 0
    var rivalPan: Float = 0
    var gains = SIMD8<Float>()
    var rates = SIMD8<Float>(repeating: 1)

    subscript(loop: RaceLoop) -> (gain: Float, rate: Float) {
        get { (gains[loop.rawValue], rates[loop.rawValue]) }
        set { gains[loop.rawValue] = newValue.gain; rates[loop.rawValue] = newValue.rate }
    }
}

struct RaceClip: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
    let samples: UnsafePointer<Float>
    let frames: Int

    init?(buffer: AVAudioPCMBuffer) {
        guard let channel = buffer.floatChannelData?[0], buffer.frameLength > 1 else { return nil }
        self.buffer = buffer
        samples = UnsafePointer(channel)
        frames = Int(buffer.frameLength)
    }

    init?(contentsOf url: URL) {
        guard let file = try? AVAudioFile(forReading: url),
              file.processingFormat.sampleRate == RaceSoundMixer.sampleRate, file.processingFormat.channelCount == 1,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil else { return nil }
        self.init(buffer: buffer)
    }
}

enum RaceEngineBank {
    static let rpm = [950.0, 1500, 2250, 3200, 4400, 5800, 7400]
    static let cycles = [12, 18, 26, 36, 48, 64, 80]
    static let layers = rpm.count
    static let rivalLayer = 4

    static func framesPerCycle(_ layer: Int) -> Int { Int((RaceSoundMixer.sampleRate * 120 / rpm[layer]).rounded()) }
    static func frames(_ layer: Int) -> Int { framesPerCycle(layer) * cycles[layer] }
    static func offset(_ layer: Int, loaded: Bool) -> Int {
        (0..<layer).reduce(loaded ? 0 : totalFrames / 2) { $0 + frames($1) }
    }
    static var totalFrames: Int { (0..<layers).reduce(0) { $0 + frames($1) } * 2 }
}

final class RaceSoundMixer: @unchecked Sendable {
    static let sampleRate = 44_100.0
    static let voiceCount = 14
    static let ceiling: Float = 0.86
    static let staleAfter = 0.35

    struct Shot {
        var clip: Int
        var gain: Float
        var rate: Float = 1
        var pan: Float = 0
        var delay: Double = 0
    }

    private struct Source { var samples: UnsafePointer<Float>?; var frames = 0 }
    private struct Shared {
        var targets = RaceSoundTargets()
        var driving = false
        var release = 0.07
        var updated = false
        var flush = false
        var shotCount = 0
    }
    private struct Voice {
        var source = Source()
        var position = 0.0
        var rate = 1.0
        var left: Float = 0
        var right: Float = 0
        var level: Float = 1
        var delay = 0
        var leaving = false
        var lastLeft: Float = 0
        var lastRight: Float = 0
    }
    private struct Layer { var offset = 0; var frames = 0; var cycles = 1.0; var framesPerCycle = 1.0; var pitch = 0.0 }

    private static let chunk = 256
    private static let shotLimit = 32
    private static let phaseSpan = 37_440.0
    private let lock = OSAllocatedUnfairLock()
    private let shared = UnsafeMutablePointer<Shared>.allocate(capacity: 1)
    private let shots = UnsafeMutablePointer<Shot>.allocate(capacity: shotLimit)
    private let sources: UnsafeMutablePointer<Source>
    private let sourceCount: Int
    private var retained: [RaceClip?]

    private let voices = UnsafeMutablePointer<Voice>.allocate(capacity: voiceCount)
    private let layers = UnsafeMutablePointer<Layer>.allocate(capacity: RaceEngineBank.layers * 2)
    private let live: UnsafeMutablePointer<Source>
    private let loopPosition = UnsafeMutablePointer<Double>.allocate(capacity: RaceLoop.allCases.count)
    private let loopAttack = UnsafeMutablePointer<Float>.allocate(capacity: RaceLoop.allCases.count)
    private let loopRelease = UnsafeMutablePointer<Float>.allocate(capacity: RaceLoop.allCases.count)
    private let loopSpread = UnsafeMutablePointer<Double>.allocate(capacity: RaceLoop.allCases.count)
    private let loopFar = UnsafeMutablePointer<Double>.allocate(capacity: RaceLoop.allCases.count)
    private let phases = UnsafeMutablePointer<Double>.allocate(capacity: chunk)
    private let scratch = UnsafeMutablePointer<Float>.allocate(capacity: chunk * 5)
    private var goal = RaceSoundTargets()
    private var now = RaceSoundTargets()
    private var goalDriving = false
    private var goalRelease = 0.07
    private var bus: Float = 0
    private var staleFrames = 0
    private var phase = 0.0
    private var limiterPhase = 0.0
    private var limiterDip: Float = 1
    private var cueEnvelope: Float = 0
    private var duck: Float = 1
    private var masterGain: Float = 1
    private var residueLeft: Float = 0
    private var residueRight: Float = 0

    let bankIndex: Int
    let loopBase: Int

    init(cueCount: Int) {
        loopBase = cueCount
        bankIndex = cueCount + RaceLoop.allCases.count
        sourceCount = bankIndex + 1
        sources = .allocate(capacity: sourceCount)
        live = .allocate(capacity: sourceCount)
        retained = Array(repeating: nil, count: sourceCount)
        sources.initialize(repeating: Source(), count: sourceCount)
        live.initialize(repeating: Source(), count: sourceCount)
        shared.initialize(to: Shared())
        shots.initialize(repeating: Shot(clip: 0, gain: 0), count: Self.shotLimit)
        voices.initialize(repeating: Voice(), count: Self.voiceCount)
        phases.initialize(repeating: 0, count: Self.chunk)
        scratch.initialize(repeating: 0, count: Self.chunk * 5)
        for loop in RaceLoop.allCases {
            (loopPosition + loop.rawValue).initialize(to: 0)
            (loopAttack + loop.rawValue).initialize(to: Self.blend(loop.attack))
            (loopRelease + loop.rawValue).initialize(to: Self.blend(loop.release))
            (loopSpread + loop.rawValue).initialize(to: loop.spread)
            (loopFar + loop.rawValue).initialize(to: 0)
        }
        for index in 0..<RaceEngineBank.layers * 2 {
            let layer = index % RaceEngineBank.layers
            (layers + index).initialize(to: Layer(offset: RaceEngineBank.offset(layer, loaded: index < RaceEngineBank.layers),
                                                 frames: RaceEngineBank.frames(layer), cycles: Double(RaceEngineBank.cycles[layer]),
                                                 framesPerCycle: Double(RaceEngineBank.framesPerCycle(layer)),
                                                 pitch: log2(RaceEngineBank.rpm[layer])))
        }
    }

    deinit {
        shared.deallocate(); shots.deallocate(); sources.deallocate(); live.deallocate(); voices.deallocate(); layers.deallocate()
        loopPosition.deallocate(); loopAttack.deallocate(); loopRelease.deallocate(); loopSpread.deallocate(); loopFar.deallocate()
        phases.deallocate(); scratch.deallocate()
    }

    private static func blend(_ seconds: Double) -> Float { Float(1 - exp(-Double(chunk) / sampleRate / seconds)) }

    func setClip(_ clip: RaceClip?, at index: Int) {
        guard index < sourceCount, index != bankIndex || clip == nil || clip?.frames == RaceEngineBank.totalFrames else { return }
        lock.lock()
        let old = retained[index]
        retained[index] = clip
        sources[index] = Source(samples: clip?.samples, frames: clip?.frames ?? 0)
        if index == bankIndex {
            let layer = RaceEngineBank.rivalLayer
            sources[loopBase + RaceLoop.rival.rawValue] = Source(samples: clip.map { $0.samples + RaceEngineBank.offset(layer, loaded: true) },
                                                               frames: clip == nil ? 0 : RaceEngineBank.frames(layer))
        }
        lock.unlock()
        guard let old else { return }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 2) { withExtendedLifetime(old) {} }
    }

    func drive(_ targets: RaceSoundTargets) {
        lock.lock()
        shared.pointee.targets = targets
        shared.pointee.driving = true
        shared.pointee.updated = true
        lock.unlock()
    }

    func endDrive(release: Double) {
        lock.lock()
        shared.pointee.driving = false
        shared.pointee.release = release
        lock.unlock()
    }

    func play(_ shot: Shot) {
        guard shot.clip < loopBase else { return }
        lock.lock()
        if shared.pointee.shotCount < Self.shotLimit {
            shots[shared.pointee.shotCount] = shot
            shared.pointee.shotCount += 1
        }
        lock.unlock()
    }

    func silenceCues() {
        lock.lock()
        shared.pointee.shotCount = 0
        shared.pointee.flush = true
        lock.unlock()
    }

    @discardableResult
    func render(frames: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) -> Bool {
        receive()
        staleFrames += frames
        if staleFrames > Int(Self.staleAfter * Self.sampleRate) { goalDriving = false }
        let quiet = !goalDriving && bus == 0 && residueLeft == 0 && residueRight == 0 && !hasVoices
        guard !quiet else {
            left.update(repeating: 0, count: frames)
            right.update(repeating: 0, count: frames)
            duck = 1
            cueEnvelope = 0
            masterGain = 1
            return false
        }
        var done = 0
        while done < frames {
            let count = min(Self.chunk, frames - done)
            renderChunk(count, left + done, right + done)
            done += count
        }
        return true
    }

    private var hasVoices: Bool {
        for index in 0..<Self.voiceCount where voices[index].source.samples != nil { return true }
        return false
    }

    private func receive() {
        lock.lock()
        let state = shared.pointee
        goalDriving = state.driving
        goalRelease = state.release
        if state.updated { goal = state.targets; staleFrames = 0 }
        if state.flush { for index in 0..<Self.voiceCount { voices[index].leaving = true } }
        for index in 0..<sourceCount { live[index] = sources[index] }
        for index in 0..<state.shotCount { begin(shots[index]) }
        shared.pointee.updated = false
        shared.pointee.flush = false
        shared.pointee.shotCount = 0
        lock.unlock()
    }

    private func begin(_ shot: Shot) {
        let source = live[shot.clip]
        guard source.samples != nil else { return }
        var chosen = 0
        var best = -Double.infinity
        for index in 0..<Self.voiceCount {
            let voice = voices[index]
            let progress = voice.source.samples == nil ? .infinity : voice.position / Double(max(1, voice.source.frames)) - (voice.delay > 0 ? 1 : 0)
            if progress > best { best = progress; chosen = index }
        }
        if voices[chosen].source.samples != nil {
            residueLeft += voices[chosen].lastLeft
            residueRight += voices[chosen].lastRight
        }
        let angle = (Double(min(1, max(-1, shot.pan))) + 1) * .pi / 4
        voices[chosen] = Voice(source: source, rate: Double(min(4, max(0.25, shot.rate))),
                               left: shot.gain * Float(cos(angle) * 1.4142), right: shot.gain * Float(sin(angle) * 1.4142),
                               delay: Int(max(0, shot.delay) * Self.sampleRate))
    }

    private func renderChunk(_ count: Int, _ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>) {
        let carLeft = scratch, carRight = scratch + Self.chunk
        let cueLeft = scratch + Self.chunk * 2, cueRight = scratch + Self.chunk * 3
        carLeft.update(repeating: 0, count: Self.chunk * 4)
        let share = Float(count) / Float(Self.chunk)
        let step = 1 / Float(count)

        let busStart = bus
        if goalDriving {
            if bus == 0 { now = goal; now.gains = SIMD8() }
            bus += (1 - bus) * Self.blend(0.09) * share
            if bus > 0.9995 { bus = 1 }
        } else {
            bus -= bus * Self.blend(goalRelease) * share
            if bus < 0.0006 { bus = 0 }
        }
        if busStart > 0 || bus > 0 {
            renderEngine(count, share, carLeft)
            carRight.update(from: carLeft, count: count)
            renderLoops(count, share, carLeft, carRight)
        }

        renderVoices(count, cueLeft, cueRight)

        var cuePeak: Float = 0
        for index in 0..<count { cuePeak = max(cuePeak, max(abs(cueLeft[index]), abs(cueRight[index]))) }
        cueEnvelope += (cuePeak - cueEnvelope) * (cuePeak > cueEnvelope ? 0.55 : 0.035)
        let duckStart = duck
        duck = 1 / (1 + 0.95 * cueEnvelope)

        var peak: Float = 0
        for index in 0..<count {
            let t = Float(index) * step
            let gain = (busStart + (bus - busStart) * t) * (duckStart + (duck - duckStart) * t)
            residueLeft *= 0.985
            residueRight *= 0.985
            left[index] = carLeft[index] * gain + cueLeft[index] + residueLeft
            right[index] = carRight[index] * gain + cueRight[index] + residueRight
            peak = max(peak, max(abs(left[index]), abs(right[index])))
        }
        if abs(residueLeft) < 1e-5 { residueLeft = 0 }
        if abs(residueRight) < 1e-5 { residueRight = 0 }

        let wanted = peak > Self.ceiling ? Self.ceiling / peak : 1
        let masterStart = masterGain
        masterGain = min(wanted, masterGain + (1 - masterGain) * 0.045)
        for index in 0..<count {
            let gain = masterStart + (masterGain - masterStart) * Float(index) * step
            left[index] = Self.soften(left[index] * gain)
            right[index] = Self.soften(right[index] * gain)
        }
    }

    private static func soften(_ value: Float) -> Float {
        let size = abs(value)
        guard size > 0.8 else { return value }
        let over = size - 0.8
        return (value < 0 ? -1 : 1) * (0.8 + 0.18 * over / (over + 0.18))
    }

    private func renderEngine(_ count: Int, _ share: Float, _ output: UnsafeMutablePointer<Float>) {
        let before = now
        now.rpm += (goal.rpm - now.rpm) * Self.blend(0.022) * share
        now.load += (goal.load - now.load) * Self.blend(0.030) * share
        now.engine += (goal.engine - now.engine) * Self.blend(0.050) * share
        now.limiter += (goal.limiter - now.limiter) * Self.blend(0.040) * share
        let dipStart = limiterDip
        limiterPhase += Double(count) / Self.sampleRate * 13.5
        if limiterPhase >= 1 { limiterPhase -= 1 }
        let cut = Float(min(1, max(0, sin(limiterPhase * 2 * .pi) * 2.2 + 0.2)))
        limiterDip = 1 - now.limiter * 0.62 * cut

        let start = Double(before.rpm) / 120 / Self.sampleRate, end = Double(now.rpm) / 120 / Self.sampleRate
        var cycle = phase
        for index in 0..<count {
            phases[index] = cycle
            cycle += start + (end - start) * Double(index) / Double(count)
        }
        guard let bank = live[bankIndex].samples else {
            phase = cycle >= Self.phaseSpan ? cycle - Self.phaseSpan : cycle
            return
        }
        let step = 1 / Float(count)
        for index in 0..<RaceEngineBank.layers * 2 {
            let loaded = index < RaceEngineBank.layers
            let layer = index % RaceEngineBank.layers
            let first = layerWeight(layer, before.rpm) * loadWeight(before.load, loaded) * before.engine * dipStart
            let last = layerWeight(layer, now.rpm) * loadWeight(now.load, loaded) * now.engine * limiterDip
            guard first > 0.0002 || last > 0.0002 else { continue }
            let shape = layers[index]
            let samples = bank + shape.offset
            let base = (phase / shape.cycles).rounded(.down) * shape.cycles
            for frame in 0..<count {
                var turn = phases[frame] - base
                if turn >= shape.cycles { turn -= shape.cycles }
                let place = turn * shape.framesPerCycle
                let whole = min(shape.frames - 1, Int(place))
                let next = whole + 1 == shape.frames ? 0 : whole + 1
                let value = samples[whole] + (samples[next] - samples[whole]) * Float(place - Double(whole))
                output[frame] += value * (first + (last - first) * Float(frame) * step)
            }
        }
        phase = cycle >= Self.phaseSpan ? cycle - Self.phaseSpan : cycle
    }

    private func layerWeight(_ layer: Int, _ rpm: Float) -> Float {
        let pitch = log2(Double(max(300, rpm)))
        let own = layers[layer].pitch
        if pitch < own {
            guard layer > 0 else { return 1 }
            let below = layers[layer - 1].pitch
            return pitch <= below ? 0 : Float(sin((pitch - below) / (own - below) * .pi / 2))
        }
        guard layer + 1 < RaceEngineBank.layers else { return 1 }
        let above = layers[layer + 1].pitch
        return pitch >= above ? 0 : Float(cos((pitch - own) / (above - own) * .pi / 2))
    }

    private func loadWeight(_ load: Float, _ loaded: Bool) -> Float {
        let share = min(1, max(0, load))
        return loaded ? sqrt(share) : sqrt(1 - share)
    }

    private func renderLoops(_ count: Int, _ share: Float, _ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>) {
        let before = now
        now.rivalPan += (goal.rivalPan - now.rivalPan) * Self.blend(0.05) * share
        let step = 1 / Float(count)
        for index in 0..<RaceLoop.allCases.count {
            let rising = goal.gains[index] > now.gains[index]
            now.gains[index] += (goal.gains[index] - now.gains[index]) * (rising ? loopAttack[index] : loopRelease[index]) * share
            now.rates[index] += (goal.rates[index] - now.rates[index]) * Self.blend(0.05) * share
            let source = live[loopBase + index]
            guard let samples = source.samples, before.gains[index] > 0.0002 || now.gains[index] > 0.0002 else { continue }
            let frames = Double(source.frames)
            var position = loopPosition[index]
            if position >= frames { position = 0 }
            let rateStart = Double(before.rates[index]), rateEnd = Double(now.rates[index])
            let gainStart = before.gains[index], gainEnd = now.gains[index]
            let spread = loopSpread[index]
            if spread > 0 {
                var other = loopFar[index]
                if other >= frames || other == position { other = (frames * 0.43).rounded(.down) }
                for frame in 0..<count {
                    let t = Float(frame) * step
                    let gain = gainStart + (gainEnd - gainStart) * t
                    let near = Self.read(samples, source.frames, position), far = Self.read(samples, source.frames, other)
                    left[frame] += (near * 0.86 + far * 0.30) * gain
                    right[frame] += (far * 0.86 + near * 0.30) * gain
                    let rate = rateStart + (rateEnd - rateStart) * Double(t)
                    position += rate
                    other += rate * spread
                    if position >= frames { position -= frames }
                    if other >= frames { other -= frames }
                }
                loopFar[index] = other
            } else {
                let isRival = index == RaceLoop.rival.rawValue
                let panStart = isRival ? before.rivalPan : 0, panEnd = isRival ? now.rivalPan : 0
                for frame in 0..<count {
                    let t = Float(frame) * step
                    let value = Self.read(samples, source.frames, position) * (gainStart + (gainEnd - gainStart) * t)
                    let pan = panStart + (panEnd - panStart) * t
                    left[frame] += value * min(1, 1 - pan)
                    right[frame] += value * min(1, 1 + pan)
                    position += rateStart + (rateEnd - rateStart) * Double(t)
                    if position >= frames { position -= frames }
                }
            }
            loopPosition[index] = position
        }
    }

    private func renderVoices(_ count: Int, _ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>) {
        let leaving = Float(1 / (0.03 * Self.sampleRate))
        for index in 0..<Self.voiceCount {
            guard let samples = voices[index].source.samples else { continue }
            var voice = voices[index]
            let last = Double(voice.source.frames - 1)
            for frame in 0..<count {
                if voice.delay > 0 {
                    if voice.leaving { voice.source.samples = nil; break }
                    voice.delay -= 1
                    continue
                }
                if voice.leaving { voice.level -= leaving }
                guard voice.position < last, voice.level > 0 else { voice.source.samples = nil; break }
                let value = Self.read(samples, voice.source.frames, voice.position) * voice.level
                voice.lastLeft = value * voice.left
                voice.lastRight = value * voice.right
                left[frame] += voice.lastLeft
                right[frame] += voice.lastRight
                voice.position += voice.rate
            }
            voices[index] = voice
        }
    }

    @inline(__always)
    private static func read(_ samples: UnsafePointer<Float>, _ frames: Int, _ position: Double) -> Float {
        let whole = Int(position)
        let next = whole + 1 == frames ? 0 : whole + 1
        return samples[whole] + (samples[next] - samples[whole]) * Float(position - Double(whole))
    }
}
