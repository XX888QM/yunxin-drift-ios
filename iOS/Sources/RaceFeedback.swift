import AVFoundation
import UIKit
import simd

@MainActor
final class FeedbackController: NSObject {
    enum Cue: String, CaseIterable {
        case click = "ui-click", confirm = "ui-confirm", purchase = "ui-purchase", unlock, paint = "paint-change"
        case countdownBeep = "countdown-beep", countdownGo = "countdown-go", finalLap = "final-lap"
        case coin, chime, gate = "gate-pass"
        case nitro, nitroThump = "nitro-thump", nitroRelease = "nitro-release"
        case impactHeavy = "impact-heavy", impactBody = "impact-body"
        case gearShift = "gear-shift", exhaustPop = "exhaust-pop", passBy = "pass-by"
        case finishWin = "finish-win", finishLose = "finish-lose"

        var volume: Float {
            switch self {
            case .click: 0.50
            case .confirm: 0.46
            case .purchase, .countdownBeep, .countdownGo, .impactBody: 0.82
            case .unlock, .finishLose: 0.62
            case .paint, .passBy: 0.50
            case .finalLap: 0.84
            case .gate: 0.64
            case .coin: 0.36
            case .chime: 0.40
            case .nitro: 0.70
            case .nitroThump, .impactHeavy, .finishWin: 0.88
            case .nitroRelease: 0.50
            case .gearShift: 0.34
            case .exhaustPop: 0.44
            }
        }

        var spacing: Double {
            switch self {
            case .coin: 0.075
            case .impactHeavy: 0.12
            case .finalLap, .finishWin, .finishLose: 3
            default: 0
            }
        }
    }

    enum Music: String, CaseIterable {
        case menu = "music-menu", raceA = "music-race-a", raceB = "music-race-b"

        static func race(theme: RaceTrack.Theme, mode: RaceMode) -> Self {
            if mode == .drift || mode == .free || theme == .city { return .raceB }
            return .raceA
        }

        var volume: Float { self == .menu ? 0.50 : 0.40 }
    }

    struct Note: Equatable {
        var degree: Int
        var delay: Double
    }

    private static let rollingSpeed = 4.0
    private static let loader = DispatchQueue(label: "com.yunxin.drift.samples", qos: .userInitiated)
    private let mixer = RaceSoundMixer(cueCount: Cue.allCases.count)
    private let output: RaceSoundOutput
    private let haptics = RaceHaptics()
    private var model = RaceSoundModel()
    private var voice: RaceEngineVoice?
    private var music: Music?
    private var active = true
    private var driving = false
    private var interrupted = false
    private var audioSuspended = false
    private(set) var lastPlayed = [Cue: Double]()
    private var coinStreak = 0
    private var skillStreak = 0
    private var lastSkill = -Double.infinity
    private var pendingImpact = false
    private var lastVelocity = SIMD2<Double>.zero
    private var announced: UUID?
    private var lastLap = 0
    private var lastWarning = 0
    var isDriving: Bool { driving }
    var isAudible: Bool { active && !interrupted && !audioSuspended }
    var effectsEnabled = true {
        didSet {
            guard effectsEnabled != oldValue else { return }
            if !effectsEnabled { stopRaceAudio() }
            settle()
        }
    }

    override init() {
        output = RaceSoundOutput(mixer: mixer)
        super.init()
        let mixer = mixer
        Self.loader.async {
            for (index, cue) in Cue.allCases.enumerated() { mixer.setClip(Self.clip(cue.rawValue), at: index) }
            for loop in RaceLoop.allCases {
                if let name = loop.sample { mixer.setClip(Self.clip(name), at: mixer.loopBase + loop.rawValue) }
            }
        }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(audioInterrupted(_:)), name: AVAudioSession.interruptionNotification, object: nil)
        center.addObserver(self, selector: #selector(audioRouteChanged(_:)), name: AVAudioSession.routeChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(otherAudioChanged), name: AVAudioSession.silenceSecondaryAudioHintNotification, object: nil)
        center.addObserver(self, selector: #selector(mediaServicesReset), name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    func prepareRaceAudio(vehicleID: Int? = nil) {
        guard effectsEnabled else { return }
        haptics.prepare()
        if let vehicleID { loadEngine(.forVehicle(vehicleID)) }
    }

    func play(_ events: [GameEvent]) {
        guard active, effectsEnabled else { return }
        for event in events {
            switch event {
            case .coin: playCoin()
            case .gate: play(Cue.gate)
            case .crash: pendingImpact = true
            case .record: play(.finishWin)
            case .revive: play(.countdownGo)
            case .perfect(let combo): playMotif([Note(degree: combo - 1, delay: 0), Note(degree: combo + 1, delay: 0.08)], step: 0)
            case .skill(let skill): playSkill(skill)
            }
        }
    }

    func play(_ cue: Cue, haptic: Bool = true) {
        guard active, effectsEnabled, claim(cue) else { return }
        shoot(cue)
        switch cue {
        case .impactHeavy: shoot(.impactBody)
        case .nitro: shoot(.nitroThump)
        case .finishWin, .finishLose, .unlock: output.duckMusic(for: 2.6)
        case .finalLap: output.duckMusic(for: 1.2)
        default: break
        }
        guard haptic else { return }
        haptics.play(Self.haptic(for: cue))
    }

    func setMusic(_ next: Music?) {
        music = next
        settle()
    }

    func resumeAudioIfSuspended() {
        guard audioSuspended || interrupted else { return }
        audioSuspended = false
        interrupted = false
        settle()
    }

    func clearUnusedBuffers() {
        guard !driving else { return }
        voice = nil
        mixer.setClip(nil, at: mixer.bankIndex)
    }

    func playClick(resumeAudio: Bool = false) {
        resumeAudioIfSuspended()
        if resumeAudio { output.settle() }
        play(.click)
    }

    func updateRacing(car: RaceCar, input: RaceInput, driving: Bool, active: Bool, dt: Double, race: RaceSimulation? = nil) {
        if self.active != active { setActive(active) }
        let blow = simd_length(car.velocity - lastVelocity)
        lastVelocity = car.velocity
        if pendingImpact { playImpact(blow.isFinite ? Float(min(1, blow / 26)) : 0.5) }
        pendingImpact = false
        let counting = race?.phase == .countdown
        let rolling = race?.phase == .finished && car.speed > Self.rollingSpeed
        guard active, effectsEnabled, driving || counting || rolling, isAudible else {
            stopDriving(release: race?.phase == .finished ? 0.5 : 0.07)
            return
        }
        self.driving = true
        loadEngine(.forVehicle(car.vehicleID))
        var scene = RaceSoundScene(car: car, input: input)
        if let race {
            scene.halfWidth = race.mode == .free ? nil : race.track.halfWidth
            scene.touchingWall = race.touchingWall
            scene.rivals = race.opponents
            scene.launch = counting ? 1 - race.countdown / 3 : nil
            announce(race)
        }
        for moment in model.step(scene, dt: dt) { play(moment) }
        mixer.drive(model.targets)
    }

    func stopRaceAudio() {
        mixer.silenceCues()
        stopDriving(release: 0.07)
    }

    func setActive(_ active: Bool) {
        if active {
            interrupted = false
            audioSuspended = false
        }
        self.active = active
        if !active { stopRaceAudio() }
        settle()
        if active { output.settle() }
    }

    static func motif(for skill: RaceSkill) -> [Note] {
        switch skill {
        case .perfectStart: [Note(degree: 0, delay: 0), Note(degree: 2, delay: 0.07), Note(degree: 4, delay: 0.14)]
        case .overtake: [Note(degree: 0, delay: 0), Note(degree: 3, delay: 0.08)]
        case .nearMiss: [Note(degree: 4, delay: 0)]
        case .cleanCorner: [Note(degree: 0, delay: 0), Note(degree: 1, delay: 0.07)]
        case .driftBanked: [Note(degree: 0, delay: 0), Note(degree: 1, delay: 0.06), Note(degree: 2, delay: 0.12), Note(degree: 4, delay: 0.18)]
        default: [Note(degree: 1, delay: 0)]
        }
    }

    static func pitch(degree: Int) -> Float {
        let degree = min(12, max(0, degree))
        return Float(pow(2, Double([0, 2, 5, 7, 9][degree % 5] + degree / 5 * 12) / 12))
    }

    static func haptic(for cue: Cue) -> RaceHaptics.Moment {
        switch cue {
        case .countdownBeep: .countdown
        case .countdownGo: .go
        case .coin: .coin
        case .gate, .finalLap: .gate
        case .nitro, .nitroThump: .nitro
        case .impactHeavy, .impactBody: .impact(strength: 0.8)
        case .purchase, .unlock: .reward
        case .finishWin: .win
        case .finishLose: .lose
        default: .tap
        }
    }

    private nonisolated static func clip(_ name: String) -> RaceClip? {
        Bundle.main.url(forResource: name, withExtension: "wav").flatMap { RaceClip(contentsOf: $0) }
    }

    private func loadEngine(_ next: RaceEngineVoice) {
        guard next != voice else { return }
        voice = next
        let mixer = mixer
        Self.loader.async { mixer.setClip(Self.clip(next.rawValue), at: mixer.bankIndex) }
    }

    private func claim(_ cue: Cue) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - (lastPlayed[cue] ?? -.infinity) >= cue.spacing else { return false }
        lastPlayed[cue] = now
        return true
    }

    private func shoot(_ cue: Cue, gain: Float = 1, rate: Float = 1, pan: Float = 0, delay: Double = 0) {
        guard let index = Cue.allCases.firstIndex(of: cue) else { return }
        mixer.play(RaceSoundMixer.Shot(clip: index, gain: cue.volume * gain, rate: rate, pan: pan, delay: delay))
    }

    private func playCoin() {
        let streaking = ProcessInfo.processInfo.systemUptime - (lastPlayed[.coin] ?? -.infinity) < 2.2
        guard claim(.coin) else { return }
        coinStreak = streaking ? min(5, coinStreak + 1) : 0
        shoot(.coin, rate: 1 + 0.045 * Float(coinStreak))
        haptics.play(.coin)
    }

    private func playSkill(_ skill: RaceSkill) {
        let now = ProcessInfo.processInfo.systemUptime
        skillStreak = now - lastSkill < 5 ? min(5, skillStreak + 1) : 0
        lastSkill = now
        playMotif(Self.motif(for: skill), step: skillStreak)
        if skill == .nearMiss || skill == .slipstream { shoot(.passBy, gain: 0.6, rate: 1.25) }
    }

    private func playMotif(_ notes: [Note], step: Int) {
        for (index, note) in notes.enumerated() {
            shoot(.chime, gain: 1 - 0.07 * Float(index), rate: Self.pitch(degree: note.degree + step), pan: index % 2 == 0 ? -0.18 : 0.18, delay: note.delay)
        }
        haptics.play(.skill(step: (notes.first?.degree ?? 0) + step))
    }

    private func playImpact(_ strength: Float) {
        guard active, effectsEnabled, claim(.impactHeavy) else { return }
        let pan = Float.random(in: -0.25...0.25)
        shoot(.impactBody, gain: 0.45 + 0.55 * strength, rate: .random(in: 0.88...1.14), pan: pan)
        shoot(.impactBody, gain: 0.30 * strength + 0.08, rate: .random(in: 1.35...1.75), pan: -pan, delay: .random(in: 0.03...0.08))
        if strength > 0.3 { shoot(.impactHeavy, gain: 0.35 + 0.65 * strength, rate: .random(in: 0.92...1.10), pan: pan * 0.5) }
        haptics.play(.impact(strength: strength))
    }

    private func play(_ moment: RaceSoundModel.Moment) {
        switch moment {
        case .shift(let up): shoot(.gearShift, rate: up ? .random(in: 0.96...1.05) : .random(in: 0.84...0.92))
        case .pop: shoot(.exhaustPop, gain: .random(in: 0.5...1), rate: .random(in: 0.78...1.25), pan: .random(in: -0.2...0.2), delay: .random(in: 0...0.03))
        case .nitroStart: play(.nitro)
        case .nitroEnd: shoot(.nitroRelease)
        case .pass(let pan, let speed): shoot(.passBy, gain: Float(min(1.3, 0.5 + speed / 18)), rate: Float(min(1.5, 0.85 + speed / 40)), pan: pan)
        case .driftStart: haptics.play(.drift)
        case .driftEnd:
            for index in 0..<2 { shoot(.exhaustPop, gain: 1 - 0.25 * Float(index), rate: .random(in: 0.80...0.95), delay: 0.07 * Double(index)) }
            haptics.play(.tap)
        }
    }

    private func announce(_ race: RaceSimulation) {
        if race.id != announced {
            announced = race.id
            lastLap = 0
        }
        let lap = race.mode == .circuit ? race.lap : 0
        if lap == RaceSimulation.lapCount, lastLap == lap - 1 { play(.finalLap) }
        lastLap = max(lap, lastLap)
        guard race.phase == .racing, race.mode == .checkpoint || race.mode == .drift else { return }
        let left = Int((race.mode == .drift ? race.remaining : race.checkpointTimeRemaining).rounded(.up))
        if left != lastWarning, (1...5).contains(left) {
            shoot(.countdownBeep, gain: 0.6, rate: left == 1 ? 1.335 : 1)
            haptics.play(.tap)
        }
        lastWarning = left
    }

    private func stopDriving(release: Double) {
        guard driving else { return }
        driving = false
        mixer.endDrive(release: release)
        model.reset()
        lastWarning = 0
    }

    private func settle() {
        output.request(RaceSoundOutput.Wish(effects: isAudible && effectsEnabled, track: isAudible ? music : nil))
    }

    @objc private nonisolated func audioInterrupted(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
        let began = raw == AVAudioSession.InterruptionType.began.rawValue
        let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        let shouldResume = AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.interrupted = began
            if began {
                self.output.sessionLost()
                self.stopRaceAudio()
            } else {
                self.audioSuspended = !shouldResume
            }
            self.settle()
            if !began { self.output.settle() }
        }
    }

    @objc private nonisolated func audioRouteChanged(_ note: Notification) {
        let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
        let reason = AVAudioSession.RouteChangeReason(rawValue: raw)
        guard reason == .oldDeviceUnavailable || reason == .newDeviceAvailable else { return }
        Task { @MainActor [weak self] in self?.output.settle() }
    }

    @objc private nonisolated func otherAudioChanged() {
        Task { @MainActor [weak self] in self?.output.settle() }
    }

    @objc private nonisolated func mediaServicesReset() {
        Task { @MainActor [weak self] in self?.output.sessionLost(servicesReset: true) }
    }
}
