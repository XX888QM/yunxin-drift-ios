import AVFoundation
import os

final class RaceSoundOutput: @unchecked Sendable {
    struct Wish: Equatable {
        var effects = false
        var track: FeedbackController.Music?
    }

    private static let fade = 0.09
    private let queue = DispatchQueue(label: "com.yunxin.drift.audio", qos: .userInitiated)
    private let mixer: RaceSoundMixer
    private let wish = OSAllocatedUnfairLock(initialState: Wish())
    private var engine: AVAudioEngine?
    private var engineObserver: (any NSObjectProtocol)?
    private var player: AVAudioPlayer?
    private var track: FeedbackController.Music?
    private var duckGeneration = 0
    private var sessionConfigured = false
    private var sessionActive = false

    init(mixer: RaceSoundMixer) {
        self.mixer = mixer
        queue.async { [weak self] in self?.configureSession() }
    }

    deinit {
        if let engineObserver { NotificationCenter.default.removeObserver(engineObserver) }
        engine?.stop()
    }

    func request(_ next: Wish) {
        let changed = wish.withLock { current in
            defer { current = next }
            return current != next
        }
        if changed { settle() }
    }

    func settle() { queue.async { [weak self] in self?.apply() } }

    func sessionLost(servicesReset: Bool = false) {
        queue.async { [weak self] in
            guard let self else { return }
            self.sessionActive = false
            guard servicesReset else { return }
            self.sessionConfigured = false
            self.player = nil
            self.track = nil
            self.dropEngine()
            self.apply()
        }
    }

    func duckMusic(for seconds: Double) {
        queue.async { [weak self] in
            guard let self, let player = self.player, let track = self.track, player.isPlaying else { return }
            self.duckGeneration += 1
            let generation = self.duckGeneration
            player.setVolume(track.volume * 0.35, fadeDuration: 0.12)
            self.queue.asyncAfter(deadline: .now() + seconds) { [weak self] in
                guard let self, self.duckGeneration == generation, self.track == track else { return }
                self.player?.setVolume(track.volume, fadeDuration: 0.9)
            }
        }
    }

    private func apply() {
        let wanted = wish.withLock { $0 }
        let track = AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint ? nil : wanted.track
        let stopsEngine = !wanted.effects && engine?.isRunning == true
        let stopsMusic = track == nil && player?.isPlaying == true
        if stopsMusic { player?.setVolume(0, fadeDuration: Self.fade * 0.8) }
        if stopsEngine || stopsMusic { Thread.sleep(forTimeInterval: Self.fade) }
        if stopsEngine { engine?.pause() }
        if stopsMusic { player?.pause() }
        guard wanted.effects || track != nil else {
            deactivateSession()
            return
        }
        guard activateSession() else { return }
        if wanted.effects { startEngine() }
        if let track { startMusic(track) }
    }

    private func configureSession() {
        guard !sessionConfigured else { return }
        sessionConfigured = (try? AVAudioSession.sharedInstance().setCategory(.ambient)) != nil
    }

    private func activateSession() -> Bool {
        configureSession()
        guard sessionConfigured else { return false }
        if !sessionActive { sessionActive = (try? AVAudioSession.sharedInstance().setActive(true)) != nil }
        return sessionActive
    }

    private func deactivateSession() {
        guard sessionActive else { return }
        if (try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)) != nil { sessionActive = false }
    }

    private func startEngine() {
        if engine == nil { makeEngine() }
        guard let engine, !engine.isRunning else { return }
        if (try? engine.start()) == nil {
            dropEngine()
            makeEngine()
            try? self.engine?.start()
        }
    }

    private func makeEngine() {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: RaceSoundMixer.sampleRate, channels: 2) else { return }
        let engine = AVAudioEngine()
        let node = Self.source(mixer, format: format)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.prepare()
        engineObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
            self?.queue.async { [weak self] in
                guard let self, self.engine?.isRunning != true else { return }
                self.dropEngine()
                self.apply()
            }
        }
        self.engine = engine
    }

    private func dropEngine() {
        if let engineObserver { NotificationCenter.default.removeObserver(engineObserver) }
        engineObserver = nil
        engine?.stop()
        engine = nil
    }

    static func source(_ mixer: RaceSoundMixer, format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { silence, _, frames, list in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            guard buffers.count == 2, let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            silence.pointee = ObjCBool(!mixer.render(frames: Int(frames), left: left, right: right))
            return noErr
        }
    }

    private func startMusic(_ next: FeedbackController.Music) {
        if next != track {
            if let old = player {
                old.setVolume(0, fadeDuration: 0.35)
                queue.asyncAfter(deadline: .now() + 0.4) { old.stop() }
            }
            track = next
            player = Bundle.main.url(forResource: next.rawValue, withExtension: "m4a").flatMap { try? AVAudioPlayer(contentsOf: $0) }
            player?.numberOfLoops = -1
            player?.volume = 0
            player?.prepareToPlay()
        }
        guard let player, !player.isPlaying else { return }
        player.play()
        player.setVolume(next.volume, fadeDuration: 0.45)
    }
}
