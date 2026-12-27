import UIKit
import RealityKit
import Combine

@MainActor
private final class DisplayLinkProxy: NSObject {
    weak var target: RacingGameViewController?
    init(target: RacingGameViewController) { self.target = target }
    @objc func tick(_ link: CADisplayLink) {
        guard let target else { link.invalidate(); return }
        target.handleDisplayLink(link)
    }
}

private final class DriftLessonPlayback {
    let race: RaceSimulation
    let originalSetup: RaceSteeringSetup
    private var driver: DriftLessonDriver
    private var frames = 0.0
    private(set) var input = RaceInput()
    private(set) var elapsedStep = 0.0
    var slow = false
    var guided = false
    private var pending: RaceInput?
    private var matched = false
    private var needsTurn = true
    private var needsCountersteer = false
    private var lastBrake = -Double.infinity
    private var lastDrift = -Double.infinity

    var waiting: Bool { guided && pending != nil }

    func confirm() {
        if waiting { matched = true }
    }

    func cancelPress() {
        matched = false
    }

    private func needsPress(_ next: RaceInput) -> Bool {
        guard guided, race.phase == .racing, race.player.speed > 10 else { return false }
        let time = race.elapsed
        if next.drift && !input.drift && time - lastDrift > 1 {
            lastDrift = time
            needsTurn = false
            needsCountersteer = true
            return true
        }
        if needsCountersteer && !next.drift {
            needsCountersteer = false
            if next.steering * race.player.slip < -0.05 { return true }
        }
        if next.brake > 0 && input.brake == 0 && time - lastBrake > 2.5 && time - lastDrift > 1 {
            lastBrake = time
            needsTurn = true
            return true
        }
        if needsTurn && next.steering != 0 && next.brake == 0 && !next.drift {
            needsTurn = false
            return true
        }
        return false
    }

    init(setup: RaceSteeringSetup) {
        originalSetup = setup
        race = RaceSimulation(trackID: 0, mode: .drift, vehicleID: 0, upgrades: UpgradeState())
        driver = DriftLessonDriver(race: race)
    }

    func advance(_ dt: Double) {
        elapsedStep = 0
        guard dt.isFinite, dt > 0 else { return }
        if let pending {
            guard !guided || matched else { return }
            self.pending = nil
            matched = false
            race.step(1.0 / 60, input: pending)
            elapsedStep = 1.0 / 60
            return
        }
        frames += min(0.1, dt) * (slow ? 30 : 60)
        while frames >= 1 - 1e-8, race.phase == .countdown || race.phase == .racing {
            frames -= 1
            let next = driver.input(race)
            let stop = needsPress(next)
            input = race.phase == .countdown ? RaceInput() : next
            if stop {
                pending = next
                frames = 0
                return
            }
            race.step(1.0 / 60, input: next)
            elapsedStep += 1.0 / 60
        }
    }
}

final class RacingGameViewController: UIViewController {
    enum Screen { case home, garage, showcase, paint, upgrades, events, settings, guide, loading, race, pause, result, wrecked }
    enum Flow: Equatable { case intro(Double), live, outro(Double) }

    static let introLength = 2.8
    static let outroLength = 3.0

    var screen = Screen.home {
        didSet {
            guard screen != oldValue else { return }
            UIApplication.shared.isIdleTimerDisabled = screen == .race
            setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
        }
    }
    private(set) var flow = Flow.live
    let career: RaceCareer
    let preferences: UserDefaults
    var guideReturnsTo = Screen.events
    var guideStartsRace = false
    var settingsReturnsTo = Screen.home
    var selectedTrack = 0 { didSet { if selectedTrack != oldValue { eliteSelected = false } } }
    var selectedMode = RaceMode.circuit { didSet { if selectedMode != oldValue { eliteSelected = false } } }
    var eliteSelected = false
    var canRaceElite: Bool { selectedMode == .circuit && career.canRaceElite(trackID: selectedTrack) }
    var selectedMission: RaceMission? {
        RaceMission.goal(trackID: selectedTrack, mode: selectedMode,
                         step: career.missionStep(trackID: selectedTrack, mode: selectedMode), elite: eliteSelected && canRaceElite)
    }
    private var modeBeforeQuickDrive: RaceMode?
    var selectedBodyFilter: String?
    var previewVehicle = 0
    var race: RaceSimulation?
    var world: RaceWorld!
    var arView: ARView!
    let menu = UIView()
    private let backdrop = RaceBackdrop()
    private(set) var page: RaceScreenView?
    private(set) weak var dialog: RaceDialog?
    private(set) var titleCard: RaceTitleCard?
    private var finishCard: RaceFinishCard?
    let controls = RaceControls()
    private(set) var hud = RaceHUD(onPause: {}, onRescue: {})
    let feedback = FeedbackController()
    private var tutorial: RaceTutorial
    private var lesson: DriftLessonPlayback?
    var isGuidedLesson: Bool { lesson?.guided == true }
    var waitingForLessonInput: Bool { lesson?.waiting == true }
    var automaticThrottle: Bool
    var soundEnabled: Bool
    var musicEnabled: Bool
    var reward = 0
    var didSetRecord = false
    private(set) var hadRecord = false
    private var displayLink: CADisplayLink?
    private var lastFrame: CFTimeInterval?
    private var lastLayout = CGRect.zero
    private var lastHUDUpdate = 0.0
    private var countdownTick: Int?
    private var toastGeneration = 0
    private var raceStartQueued = false
    private var warmFrames = 0
    private var surveyed = Set<Int>()
    private static let settlingFrames = 4, surveyFrames = 24
    private let curtain = UIView()
    private var curtainFrames = 0
    private var sceneFeed: (any Cancellable)?
    private var sceneFrames = 0
    private var pictured = false
    private var lookedAt = -1
    private var sceneTurn = 0
    private var cover: RaceLaunchCover?
    private var openingFrames = 0
    private var waited = 0.0
    private var steadyFrames = 0
    private let opens: Bool
    private var showroomStirred = 0.0
    private let raceSeed: () -> UInt64
    private let toastPlate = UIView()
    private let toastLabel = UILabel()
    private lazy var showroomPan = UIPanGestureRecognizer(target: self, action: #selector(handleShowroomPan(_:)))
    private lazy var showroomPinch = UIPinchGestureRecognizer(target: self, action: #selector(handleShowroomPinch(_:)))
    private lazy var finishTap = UITapGestureRecognizer(target: self, action: #selector(skipOutro))
    weak var showcaseResetButton: UIButton?
    private(set) var worldError: String?
    #if DEBUG
    private var titleTaps = [CFTimeInterval]()
    private var autopilot: RaceDriver?
    private var autopilotDriftHold = 0.0
    private var autopilotHeldInput = RaceInput()
    private var debugLaunch = RaceDebugLaunch.current
    private var framesToReady = 40
    #endif

    init(career: RaceCareer = RaceCareer(), preferences: UserDefaults = .standard, opens: Bool = false, raceSeed: @escaping () -> UInt64 = { 0 }) {
        self.career = career
        self.preferences = preferences
        self.opens = opens
        self.raceSeed = raceSeed
        tutorial = RaceTutorial(store: preferences)
        automaticThrottle = preferences.object(forKey: "race.autoThrottle") as? Bool ?? true
        if preferences.object(forKey: "race.effects") == nil, preferences.object(forKey: "race.music") == nil {
            let legacy = preferences.object(forKey: "race.sound") as? Bool ?? true
            preferences.set(legacy, forKey: "race.effects")
            preferences.set(legacy, forKey: "race.music")
        }
        soundEnabled = preferences.object(forKey: "race.effects") as? Bool ?? true
        musicEnabled = preferences.object(forKey: "race.music") as? Bool ?? true
        feedback.effectsEnabled = soundEnabled
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { screen == .race ? .all : [] }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation { .landscapeRight }
    override var canBecomeFirstResponder: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = RaceUI.background
        overrideUserInterfaceStyle = .dark
        arView = ARView(frame: view.bounds, cameraMode: .nonAR, automaticallyConfigureSession: false)
        arView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        arView.isUserInteractionEnabled = false
        view.addSubview(arView)
        world = RaceWorld(view: arView)
        world.paintForVehicle = { [career] in career.paint(for: $0) }
        sceneFeed = arView.scene.subscribe(to: SceneEvents.Update.self) { [weak self] _ in self?.sceneFrames += 1 }
        view.addSubview(controls)
        controls.setup = RaceSteeringSetup(store: preferences)
        controls.onUserInteraction = { [weak self] in self?.feedback.resumeAudioIfSuspended() }
        controls.onLessonMatch = { [weak self] in
            guard let self, self.screen == .race, self.flow == .live, self.waitingForLessonInput else { return }
            self.lesson?.confirm()
            self.playClick()
        }
        view.addSubview(menu)
        menu.addSubview(backdrop)
        showroomPan.cancelsTouchesInView = false
        showroomPan.maximumNumberOfTouches = 1
        showroomPan.delegate = self
        menu.addGestureRecognizer(showroomPan)
        showroomPinch.delegate = self
        menu.addGestureRecognizer(showroomPinch)
        finishTap.isEnabled = false
        finishTap.cancelsTouchesInView = false
        view.addGestureRecognizer(finishTap)
        curtain.backgroundColor = RaceUI.background
        curtain.isUserInteractionEnabled = false
        curtain.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        curtain.alpha = 0
        view.addSubview(curtain)
        toastPlate.backgroundColor = UIColor(red: 0.93, green: 0.945, blue: 0.96, alpha: 0.97)
        toastPlate.layer.cornerCurve = .continuous
        toastPlate.isUserInteractionEnabled = false
        toastPlate.alpha = 0
        RaceUI.shade(toastPlate, opacity: 0.4, radius: 18, y: 8)
        toastLabel.textColor = RaceUI.ink
        toastLabel.textAlignment = .center
        toastLabel.numberOfLines = 2
        toastPlate.addSubview(toastLabel)
        view.addSubview(toastPlate)
        previewVehicle = career.save.skin
        rebuildHUD()
        if greets {
            let next = RaceLaunchCover()
            view.addSubview(next)
            cover = next
        } else {
            dropCurtain()
            showGarageWorld()
        }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(deactivate), name: UIApplication.willResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(activate), name: UIApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(reduceMotionChanged), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(textSizeChanged), name: UIContentSizeCategory.didChangeNotification, object: nil)
        rebuildMenu()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        becomeFirstResponder()
        if displayLink == nil {
            let link = CADisplayLink(target: DisplayLinkProxy(target: self), selector: #selector(DisplayLinkProxy.tick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            displayLink = link
            #if DEBUG
            applyDebugLaunch()
            #endif
        }
        displayLink?.isPaused = false
        if (soundEnabled || musicEnabled) && screen != .pause { feedback.setActive(true) }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        displayLink?.isPaused = true
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || view.window == nil { displayLink?.invalidate(); displayLink = nil; controls.releaseAll(); feedback.setActive(false) }
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        feedback.clearUnusedBuffers()
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    var layout: RaceLayout { RaceLayout(bounds: view.bounds, safeInsets: view.safeAreaInsets) }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let layout = layout
        menu.frame = view.bounds
        backdrop.frame = menu.bounds
        guard lastLayout != layout.safeBounds, layout.safeBounds.width > 0 else { return }
        lastLayout = layout.safeBounds
        RaceUI.scale = layout.scale
        controls.frame = layout.hudBounds
        controls.automaticThrottle = lesson != nil || automaticThrottle
        rebuildHUD()
        layoutShowroom()
        cover?.arrange(layout)
        rebuildMenu()
    }

    private func rebuildHUD() {
        let shown = hud.alpha
        hud.removeFromSuperview()
        hud = RaceHUD(frame: layout.hudBounds, onPause: { [weak self] in self?.pauseRace() }, onRescue: { [weak self] in self?.rescueFromWall() })
        hud.automaticThrottle = lesson != nil || automaticThrottle
        hud.anchor = { [weak self] action in
            guard let self else { return .zero }
            self.controls.layoutIfNeeded()
            return self.controls.frame(of: action).offsetBy(dx: self.controls.frame.minX - self.hud.frame.minX, dy: self.controls.frame.minY - self.hud.frame.minY)
        }
        hud.reduceMotion = world?.reduceMotion ?? true
        hud.sliderSteering = controls.setup.method == .slider
        hud.alpha = shown
        view.insertSubview(hud, aboveSubview: controls)
        if let race {
            hud.install(race, names: fieldNames(race))
            if let lesson, screen == .race && flow == .live { showLessonInput(lesson) }
        }
        showDriving(screen == .race && flow == .live, animated: false)
    }

    private func fieldNames(_ race: RaceSimulation) -> [String] {
        [L10n.text("You")] + race.track.rivals.map { L10n.text($0.name) }
    }

    private func showDriving(_ visible: Bool, animated: Bool) {
        for element in [hud, controls] as [UIView] {
            element.isUserInteractionEnabled = visible
            element.accessibilityElementsHidden = !visible
            guard visible || !element.isHidden else { continue }
            if visible, element.isHidden { element.alpha = 0; element.isHidden = false }
            guard animated, view.window != nil else {
                element.alpha = visible ? 1 : 0
                element.isHidden = !visible
                continue
            }
            RaceUI.animate(visible ? 0.30 : 0.20, reduced: world.reduceMotion) { element.alpha = visible ? 1 : 0 } completion: {
                if !element.isUserInteractionEnabled { element.isHidden = true }
            }
        }
    }

    func handleDisplayLink(_ link: CADisplayLink) {
        let dt = lastFrame.map { min(0.05, max(0, link.timestamp - $0)) } ?? 0
        lastFrame = link.timestamp
        guard UIApplication.shared.applicationState == .active, presentedViewController == nil else { return }
        #if DEBUG
        let began = CACurrentMediaTime()
        #endif
        advanceFrame(dt: dt, timestamp: link.timestamp)
        #if DEBUG
        if screen == .race, warmFrames == 0 { RaceFrameMeter.shared.tick(at: link.timestamp, work: CACurrentMediaTime() - began, race: race?.elapsed ?? 0) }
        #endif
    }

    @objc private func reduceMotionChanged() {
        world?.refreshReduceMotion()
        controls.refreshReduceMotion()
        hud.reduceMotion = world?.reduceMotion ?? true
    }

    @objc private func textSizeChanged() {
        guard screen != .race, screen != .loading, screen != .result else { return }
        rebuildMenu()
    }

    @objc private func handleShowroomPan(_ recognizer: UIPanGestureRecognizer) {
        guard showsVehicle else { return }
        showroomStirred = CACurrentMediaTime()
        let translation = recognizer.translation(in: menu)
        recognizer.setTranslation(.zero, in: menu)
        switch recognizer.state {
        case .began, .changed:
            world.orbitShowroom(by: Float(translation.x) * 0.0085, tilt: Float(translation.y) * 0.003)
        case .ended:
            world.releaseShowroom(velocity: Float(recognizer.velocity(in: menu).x) * 0.0085)
        case .cancelled, .failed:
            world.releaseShowroom(velocity: 0)
        default: break
        }
    }

    @objc private func handleShowroomPinch(_ recognizer: UIPinchGestureRecognizer) {
        guard screen == .showcase, recognizer.state == .changed else { return }
        world.magnifyShowroom(by: Float(recognizer.scale))
        showcaseResetButton?.accessibilityValue = world.showcaseZoomText
        recognizer.scale = 1
    }

    private var greets: Bool {
        #if DEBUG
        return opens && debugLaunch == nil
        #else
        return opens
        #endif
    }

    private var isRendering: Bool {
        guard view.window != nil else { return true }
        return pictured && (world.post.ready || world.post.failure != nil)
    }

    private func lookForPicture() {
        guard !pictured, sceneFrames >= 4, lookedAt < 0 || sceneFrames - lookedAt > 40 else { return }
        lookedAt = sceneFrames
        let turn = sceneTurn
        RacePicture.check(arView) { [weak self] shown in
            guard let self, self.sceneTurn == turn else { return }
            self.pictured = shown
            self.lookedAt = shown ? 0 : -1
        }
    }

    private func awaitFrames() {
        sceneFrames = 0
        sceneTurn += 1
        pictured = false
        lookedAt = -1
        waited = 0
        steadyFrames = 0
    }

    private func isSteady(dt: Double, patience: Double) -> Bool {
        guard view.window != nil else { return true }
        waited += dt
        lookForPicture()
        steadyFrames = dt < 0.034 ? steadyFrames + 1 : 0
        return waited > patience || isRendering && steadyFrames >= 4
    }

    private func dropCurtain() {
        curtain.frame = view.bounds
        view.insertSubview(curtain, belowSubview: toastPlate)
        curtain.layer.removeAllAnimations()
        curtainFrames = 6
        guard view.window != nil else { curtain.alpha = 1; return }
        RaceUI.animate(0.12) { self.curtain.alpha = 1 }
        CATransaction.flush()
    }

    private func liftCurtain(dt: Double) {
        guard curtainFrames > 0 else { return }
        curtainFrames = max(1, curtainFrames - 1)
        guard curtainFrames == 1, isSteady(dt: dt, patience: 3) else { return }
        curtainFrames = 0
        RaceUI.animate(0.45, reduced: world.reduceMotion) { self.curtain.alpha = 0 }
    }

    private func advanceOpening(dt: Double) {
        guard let cover else { return }
        openingFrames += 1
        switch openingFrames {
        case ..<4: return
        case 4:
            showGarageWorld()
            warmCircuits()
        default:
            guard worldError != nil || isSteady(dt: dt, patience: 12) else { return }
            self.cover = nil
            rebuildMenu(animated: true)
            cover.leave(to: (page as? RaceHomeScreen)?.wordmark, reduceMotion: world.reduceMotion)
        }
    }

    func advanceFrame(dt: Double, timestamp: CFTimeInterval) {
        #if DEBUG
        if debugLaunch != nil, framesToReady > 0 {
            framesToReady -= 1
            if framesToReady == 0 { RaceDebugLaunch.markReady() }
        }
        #endif
        advanceOpening(dt: dt)
        liftCurtain(dt: dt)
        guard let race else {
            world.update(simulation: nil, dt: dt)
            return
        }
        var sceneStep = dt
        var input = RaceInput()
        if screen == .race {
            switch flow {
            case .intro(let time): advanceIntro(time, dt: dt)
            case .live:
                input = advanceRace(race, dt: dt)
                if let lesson {
                    sceneStep = lesson.elapsedStep
                    guard sceneStep > 0 else { return }
                }
            case .outro(let time): advanceOutro(time, dt: dt)
            }
        }
        if race.phase == .finished { race.step(sceneStep, input: RaceInput(brake: 0.35)) }
        let live = screen == .race && flow == .live && race.phase == .racing && !waitingForLessonInput
        controls.setNitroState(charge: race.player.nitro, boosting: live && race.player.boosting)
        feedback.effectsEnabled = soundEnabled
        feedback.updateRacing(car: race.player, input: input, driving: live, active: screen != .pause && (soundEnabled || musicEnabled), dt: sceneStep,
                              race: screen == .race && flow == .live || race.phase == .finished ? race : nil)
        let moving = screen == .race || screen == .result
        world.update(simulation: race, dt: moving ? sceneStep : 0)
        guard screen == .race, flow == .live else { return }
        hud.animate(race, dt: sceneStep)
        if timestamp - lastHUDUpdate > 0.05 {
            hud.update(race)
            lastHUDUpdate = timestamp
        }
    }

    private func advanceIntro(_ time: Double, dt: Double) {
        if warmFrames > Self.settlingFrames {
            world.shot = .survey(share: 1 - Double(warmFrames - Self.settlingFrames) / Double(Self.surveyFrames))
            warmFrames -= 1
            return
        }
        if warmFrames > 0 {
            if world.shot != .intro(progress: 0) {
                world.shot = .intro(progress: 0)
                world.resetChase()
                awaitFrames()
            }
            let steady = isSteady(dt: dt, patience: 3)
            if warmFrames > 1 || steady { warmFrames -= 1 }
            if warmFrames == 0 { titleCard?.open(reduceMotion: world.reduceMotion, skippable: true) }
            return
        }
        let next = time + dt
        guard next < Self.introLength else { beginCountdown(); return }
        flow = .intro(next)
        world.shot = .intro(progress: next / Self.introLength)
    }

    func beginCountdown() {
        guard case .intro = flow else { return }
        flow = .live
        warmFrames = 0
        world.shot = .chase
        world.resetChase()
        titleCard?.leave(reduceMotion: world.reduceMotion)
        titleCard = nil
        countdownTick = nil
        lastHUDUpdate = 0
        if let race { hud.update(race) }
        if let lesson { showLessonInput(lesson) }
        showDriving(true, animated: true)
        becomeFirstResponder()
    }

    private func showLessonInput(_ lesson: DriftLessonPlayback) {
        let keys = lesson.guided && !lesson.waiting ? RaceInput() : lesson.input
        controls.showLessonInput(keys, waiting: lesson.waiting)
        hud.showLesson(lesson.input, race: lesson.race, slow: lesson.slow, guided: lesson.guided,
                       waiting: lesson.waiting, onToggleGuided: { [weak self] in
            guard let self, let current = self.lesson, self.screen == .race, self.flow == .live else { return }
            current.guided.toggle()
            current.cancelPress()
            self.showLessonInput(current)
            self.playClick()
        }) { [weak self] in
            guard let self, let current = self.lesson, self.screen == .race, self.flow == .live else { return }
            current.slow.toggle()
            self.showLessonInput(current)
            self.playClick()
        }
    }

    @discardableResult func advanceRace(_ race: RaceSimulation, dt: Double) -> RaceInput {
        guard screen == .race, flow == .live, self.race === race else { return RaceInput() }
        controls.forwardSpeed = race.player.speed
        var input: RaceInput
        if let lesson {
            let wasWaiting = lesson.waiting
            lesson.advance(dt)
            input = lesson.input
            if lesson.waiting, !wasWaiting {
                feedback.stopRaceAudio()
                hud.update(race)
            }
            showLessonInput(lesson)
        } else {
            input = dt > 0 ? controls.consumeInput() : controls.input
            #if DEBUG
            if let piloted = autopilotInput(race, dt: dt) { input = piloted }
            #endif
            race.step(dt, input: input)
            tutorial.update(race, input: input, automaticThrottle: automaticThrottle, dt: dt)
            hud.tutorial = tutorial.current
        }
        let events = race.consumeEvents()
        if lesson == nil {
            for event in events { if case .skill(let skill) = event { hud.celebrate(skill) } }
        }
        let tick = race.phase == .countdown ? Int(race.countdown.rounded(.up)) : 0
        if tick != countdownTick {
            countdownTick = tick
            if tick > 0 { playCue(.countdownBeep) }
        }
        if soundEnabled {
            let lost = race.phase == .wrecked || (race.result.map { RaceObjectives.stars(for: $0) == 0 || ($0.mode == .circuit && $0.position > 3) } ?? false)
            feedback.play(events.filter { !($0 == .revive && race.phase == .countdown) && !($0 == .record && lost) })
            if lost && (race.phase == .wrecked || race.phase == .finished) { feedback.play(.finishLose) }
        }
        if lesson != nil, race.phase == .wrecked { race.abandon() }
        if race.phase == .finished {
            beginOutro(race)
        } else if race.phase == .wrecked {
            controls.releaseAll()
            showDriving(false, animated: true)
            screen = .wrecked
            rebuildMenu(animated: true)
        }
        return input
    }

    private func beginOutro(_ race: RaceSimulation) {
        guard flow == .live, let result = race.result else { return }
        if lesson == nil { settle(result) }
        controls.releaseAll()
        flow = .outro(0)
        world.shot = .outro(time: 0)
        showDriving(false, animated: true)
        finishTap.isEnabled = true
        let title: String, detail: String
        switch result.mode {
        case .circuit:
            title = !result.completed ? L10n.text("Out of time") : result.position == 1 ? L10n.text("Victory") : L10n.text("Finished in place %ld", result.position)
            detail = RaceUI.time(result.time)
        case .checkpoint:
            title = result.completed ? L10n.text("All gates cleared") : race.player.integrity <= 0 ? L10n.text("Car wrecked") : L10n.text("Out of time")
            detail = result.completed ? RaceUI.time(result.time) : L10n.text("GATES %ld / %ld", result.checkpoint?.passed ?? 0, RaceSimulation.checkpointCount)
        case .drift, .free:
            title = L10n.text(lesson == nil ? "Time is up" : isGuidedLesson ? "Practice complete" : "Lesson complete")
            detail = L10n.text("%@ points", RaceUI.grouped(result.driftScore))
        }
        let card = RaceFinishCard(layout: layout, title: title, detail: detail, won: result.completed && RaceObjectives.stars(for: result) == 3)
        view.insertSubview(card, belowSubview: menu)
        finishCard = card
        card.arrive(reduceMotion: world.reduceMotion)
    }

    private func advanceOutro(_ time: Double, dt: Double) {
        let next = time + dt
        flow = .outro(next)
        world.shot = .outro(time: next)
        if next >= Self.outroLength { showResult() }
    }

    @objc private func skipOutro() {
        guard screen == .race, case .outro(let time) = flow, time > 0.7 else { return }
        showResult()
    }

    private func showResult() {
        finishTap.isEnabled = false
        if let card = finishCard {
            RaceUI.animate(0.2) { card.alpha = 0 } completion: { card.removeFromSuperview() }
        }
        finishCard = nil
        guard screen != .result else { return }
        screen = .result
        setAside(true)
        if soundEnabled || musicEnabled { feedback.setActive(true) }
        rebuildMenu(animated: true)
    }

    private func setAside(_ aside: Bool) {
        guard aside else { arView.transform = .identity; return }
        RaceUI.animate(0.7, delay: 0.24, reduced: world.reduceMotion) {
            guard self.screen == .result else { return }
            self.arView.transform = CGAffineTransform(translationX: -self.view.bounds.width * 0.19, y: 0)
        }
    }

    private func settle(_ result: RaceResult) {
        let previous = career.currentBest(trackID: result.trackID, mode: result.mode)
        hadRecord = previous != nil
        didSetRecord = result.completed && (result.mode.usesFinishTime
            ? previous.map { result.time < $0.bestTime } ?? true
            : result.driftScore > (previous?.bestScore ?? 0))
        reward = career.settle(result)
    }

    func playCue(_ cue: FeedbackController.Cue) { if soundEnabled { feedback.play(cue) } }

    func playClick() { if soundEnabled { feedback.playClick() } }

    func updateMusic() {
        guard musicEnabled else { feedback.setMusic(nil); return }
        switch screen {
        case .pause: feedback.setMusic(nil)
        case .race, .result, .wrecked, .loading: feedback.setMusic(race.map { .race(theme: $0.track.theme, mode: $0.mode) } ?? .menu)
        default: feedback.setMusic(settingsReturnsTo == .pause && race != nil ? nil : .menu)
        }
    }

    private func makePage() -> RaceScreenView? {
        guard cover == nil else { return nil }
        if worldError != nil, screen != .race { return RaceErrorScreen(game: self) }
        if lesson != nil, screen == .pause || screen == .result { return DriftLessonScreen(game: self) }
        switch screen {
        case .home: return RaceHomeScreen(game: self)
        case .garage: return RaceGarageScreen(game: self)
        case .showcase: return RaceShowcaseScreen(game: self)
        case .paint: return RacePaintScreen(game: self)
        case .upgrades: return RaceUpgradeScreen(game: self)
        case .events: return RaceEventScreen(game: self)
        case .settings: return RaceSettingsScreen(game: self)
        case .guide: return RaceGuideScreen(game: self)
        case .pause: return RacePauseScreen(game: self)
        case .result: return RaceResultScreen(game: self)
        case .wrecked: return RaceWreckScreen(game: self)
        case .loading, .race: return nil
        }
    }

    func rebuildMenu(animated: Bool = false) {
        updateMusic()
        let motion = animated && view.window != nil
        if let old = page {
            old.isUserInteractionEnabled = false
            old.accessibilityElementsHidden = true
            if motion {
                RaceUI.animate(0.16, reduced: world.reduceMotion) { old.alpha = 0 } completion: { old.removeFromSuperview() }
            } else {
                old.removeFromSuperview()
            }
        }
        let next = makePage()
        page = next
        menu.isUserInteractionEnabled = next != nil
        menu.accessibilityElementsHidden = next == nil
        backdrop.set(next?.backdrop ?? .clear, duration: motion ? 0.34 : 0)
        guard let next else { return }
        menu.addSubview(next)
        layoutShowroom()
        next.arrive(animated: motion)
        if motion { UIAccessibility.post(notification: .screenChanged, argument: nil) }
    }

    func navigate(_ next: Screen) {
        controls.releaseAll()
        dialog?.close()
        playClick()
        if next == .home || next == .events, let previous = modeBeforeQuickDrive {
            selectedMode = previous
            modeBeforeQuickDrive = nil
        }
        screen = next
        rebuildMenu(animated: true)
    }

    #if DEBUG
    func recordTitleTap(at timestamp: CFTimeInterval = CACurrentMediaTime()) {
        guard screen == .home else { return }
        titleTaps.append(timestamp)
        titleTaps.removeAll { $0 < timestamp - 2 }
        guard titleTaps.count >= 5 else { return }
        titleTaps.removeAll()
        guard career.unlockGarageBonus() else { return }
        rebuildMenu()
        toast("🎉 All cars unlocked! +5000 coins")
    }

    @objc func homeTitleTapped(_ recognizer: UITapGestureRecognizer) { recordTitleTap() }
    #endif

    private func layoutShowroom() {
        guard let area = page?.carArea else { return }
        world?.layoutShowroom(layout.focusing(on: area), mode: screen == .showcase ? .showcase : screen == .garage ? .garage : .home)
    }

    var showroomIsQuiet: Bool { CACurrentMediaTime() - showroomStirred > 0.9 }

    func showGarageWorld() {
        showroomStirred = CACurrentMediaTime()
        do {
            try world.showGarage(vehicleID: previewVehicle)
            layoutShowroom()
            awaitFrames()
            worldError = nil
        } catch {
            worldError = error.localizedDescription
        }
    }

    func openGarage() {
        selectedBodyFilter = nil
        navigate(.garage)
    }

    func follow(_ ticket: RaceTicket) {
        let destination: Screen
        var preview: Int?
        switch ticket.target {
        case .events: destination = .events
        case .upgrades: destination = .upgrades
        case .garage(let car):
            destination = .garage
            preview = car
        }
        guard race == nil else { leaveRace(destination: destination, preview: preview); return }
        if let preview {
            previewVehicle = preview
            showGarageWorld()
        }
        selectedBodyFilter = nil
        navigate(destination)
    }

    func leaveGarage() {
        selectedBodyFilter = nil
        if previewVehicle != career.save.skin {
            previewVehicle = career.save.skin
            showGarageWorld()
        }
        navigate(.home)
    }

    func openSettings() {
        settingsReturnsTo = screen
        navigate(.settings)
    }

    func closeSettings() {
        let destination = settingsReturnsTo
        settingsReturnsTo = .home
        navigate(destination)
    }

    func changeSteering(_ change: (inout RaceSteeringSetup) -> Void) {
        var setup = controls.setup
        change(&setup)
        controls.setup = setup
        setup.save(to: preferences)
        hud.sliderSteering = setup.method == .slider
        followControls()
        playClick()
    }

    private func followControls() {
        hud.hint.hide(reduceMotion: true)
        hud.setNeedsLayout()
        hud.layoutIfNeeded()
    }

    func setAutomaticThrottle(_ enabled: Bool) {
        automaticThrottle = enabled
        controls.automaticThrottle = enabled
        hud.automaticThrottle = enabled
        followControls()
        preferences.set(enabled, forKey: "race.autoThrottle")
    }

    func setMusic(enabled: Bool) {
        musicEnabled = enabled
        preferences.set(enabled, forKey: "race.music")
        if enabled || soundEnabled { feedback.setActive(true) }
        updateMusic()
    }

    func setEffects(enabled: Bool) {
        soundEnabled = enabled
        preferences.set(enabled, forKey: "race.effects")
        feedback.effectsEnabled = enabled
        if !enabled { feedback.stopRaceAudio() }
        if enabled || musicEnabled { feedback.setActive(true) }
    }

    func requestFreeDrive() {
        guard screen == .home else { return }
        modeBeforeQuickDrive = selectedMode
        selectedMode = .free
        requestRaceStart()
    }

    func continueCareer() {
        guard screen == .home else { return }
        guard let goal = RaceMilestone.next(for: career) else { navigate(.events); return }
        eliteSelected = false
        selectedTrack = goal.trackID
        selectedMode = goal.mode
        requestRaceStart()
    }

    func requestRaceStart() {
        if selectedMode != .free, !career.isUnlocked(trackID: selectedTrack) {
            selectedTrack = 0
            rebuildMenu()
            return
        }
        if preferences.bool(forKey: "race.guideSeen") { queueRaceStart() } else { showDrivingGuide(startsRace: true) }
    }

    func showDrivingGuide(startsRace: Bool) {
        guideReturnsTo = screen
        guideStartsRace = startsRace
        navigate(.guide)
    }

    func finishDrivingGuide() {
        preferences.set(true, forKey: "race.guideSeen")
        if guideStartsRace { queueRaceStart() } else { navigate(guideReturnsTo) }
    }

    func startDriftLesson(guided: Bool? = nil) {
        guard !raceStartQueued, screen == .home || (lesson != nil && (screen == .pause || screen == .result)) else { return }
        let playback = DriftLessonPlayback(setup: lesson?.originalSetup ?? controls.setup)
        playback.slow = lesson?.slow ?? false
        playback.guided = guided ?? isGuidedLesson
        lesson = playback
        queueRaceStart()
    }

    private func endDriftLesson() {
        guard let lesson else { return }
        self.lesson = nil
        hud.endLesson()
        controls.showLessonInput(nil)
        controls.setup = lesson.originalSetup
        controls.automaticThrottle = automaticThrottle
        hud.automaticThrottle = automaticThrottle
        hud.sliderSteering = controls.setup.method == .slider
    }

    func practiceDrift() {
        guard lesson != nil, screen == .result, !raceStartQueued else { return }
        endDriftLesson()
        selectedTrack = 0
        selectedMode = .drift
        eliteSelected = false
        queueRaceStart()
    }

    private var startingTrack: RaceTrack {
        lesson?.race.track ?? (selectedMode == .free ? RaceTrack.arena : RaceTrack.with(id: selectedTrack))
    }

    func queueRaceStart() {
        guard !raceStartQueued else { return }
        raceStartQueued = true
        dialog?.close()
        toastGeneration += 1
        toastPlate.alpha = 0
        controls.releaseAll()
        playClick()
        screen = .loading
        showTitleCard()
        rebuildMenu(animated: true)
        CATransaction.flush()
        let track = startingTrack
        Task { [weak self] in
            await RaceGraphs.warm(RaceGraphs.names(for: track))
            guard let self else { return }
            self.raceStartQueued = false
            guard self.screen == .loading else { return }
            self.startRace()
        }
    }

    private func warmCircuits() {
        let tracks = [RaceTrack.with(id: selectedTrack)] + RaceTrack.catalog.filter { career.isUnlocked(trackID: $0.id) && $0.id != selectedTrack }
        Task { [weak self] in
            for track in tracks {
                guard let self, self.race == nil else { return }
                await RaceGraphs.warm(RaceGraphs.names(for: track))
            }
        }
    }

    private func showTitleCard() {
        titleCard?.removeFromSuperview()
        let mode = lesson?.race.mode ?? selectedMode
        let card = RaceTitleCard(layout: layout, track: startingTrack, mode: mode,
                                 stars: mode == .free || lesson != nil ? 0 : career.stars(trackID: selectedTrack, mode: mode),
                                 mission: lesson == nil ? selectedMission : nil, elite: lesson == nil && eliteSelected && canRaceElite,
                                 lesson: lesson != nil, guided: isGuidedLesson) { [weak self] in
            guard let self, self.warmFrames == 0, self.screen == .race else { return }
            self.beginCountdown()
        }
        view.insertSubview(card, belowSubview: toastPlate)
        titleCard = card
        guard view.window != nil else { return }
        card.alpha = 0
        RaceUI.animate(0.22) { card.alpha = 1 }
    }

    #if DEBUG
    private func autopilotInput(_ race: RaceSimulation, dt: Double) -> RaceInput? {
        if let debugLaunch, debugLaunch.pilot == .idle { return RaceInput() }
        guard var input = autopilot?.input(for: race.player, player: nil, others: race.opponents, selfIndex: nil,
                                           track: race.track, elapsed: race.elapsed, dt: dt) else { return nil }
        guard let debugLaunch else { return input }
        if debugLaunch.pilot == .flat { input.throttle = 1; input.brake = 0; input.drift = false }
        if debugLaunch.pilot == .drift {
            autopilotDriftHold -= dt
            if autopilotDriftHold > 0 { return autopilotHeldInput }
            if input.drift { input.drift = false; input.throttle = 0; input.brake = 1 }
            input = RaceDebugLaunch.driftInput(race, grip: input)
            if input.drift { autopilotDriftHold = 0.1; autopilotHeldInput = input }
        }
        return input
    }

    private func hideInterface() {
        for element in [hud, controls, menu, toastPlate] as [UIView] { element.layer.opacity = 0; element.layer.isHidden = true }
    }

    private func applyDebugLaunch() {
        guard let launch = debugLaunch else { return }
        preferences.set(true, forKey: "race.guideSeen")
        if launch.coins != nil || launch.vehicle != nil { career.grantDebugGarage(coins: launch.coins ?? career.save.coins) }
        if let vehicle = launch.vehicle {
            _ = career.chooseCar(vehicle)
            previewVehicle = career.save.skin
            showGarageWorld()
        }
        selectedTrack = launch.track
        selectedMode = launch.mode
        let menus: [String: Screen] = ["home": .home, "garage": .garage, "showcase": .showcase, "paint": .paint, "upgrades": .upgrades,
                                       "events": .events, "settings": .settings, "guide": .guide]
        if let next = menus[launch.screen] {
            if let preview = launch.preview {
                previewVehicle = preview
                showGarageWorld()
            }
            navigate(next)
            if launch.clean { hideInterface() }
            return
        }
        if launch.screen == "intro" || launch.screen == "loading" { queueRaceStart(); return }
        startRace()
        beginCountdown()
        guard let race else { return }
        let step = 1.0 / 60
        let limit = launch.screen == "finish" ? 240 : launch.skip
        for frame in 0..<Int(ceil(limit / step)) {
            guard race.phase == .racing || race.phase == .countdown else { break }
            let time = Double(frame) * step
            let crash = launch.screen == "wrecked" && fmod(time, 5) > 3.6
            race.step(step, input: crash ? RaceInput(steering: 1, throttle: 1) : autopilotInput(race, dt: step) ?? RaceInput())
            if race.phase != .finished { _ = race.consumeEvents() }
        }
        world.resetChase()
        hud.install(race, names: fieldNames(race))
        if launch.clean { hideInterface() }
        if launch.screen == "pause" { pauseRace() }
        if launch.screen == "result" {
            if race.phase != .finished { race.abandon() }
            beginOutro(race)
            showResult()
        }
    }
    #endif

    private var nextSeed: UInt64 {
        #if DEBUG
        if debugLaunch != nil { return 0 }
        #endif
        return raceSeed()
    }

    func startRace() {
        controls.releaseAll()
        let next = lesson?.race ?? RaceSimulation(trackID: selectedTrack, mode: selectedMode, vehicleID: career.save.skin, upgrades: career.save.upgrades,
                                  seed: nextSeed, elite: eliteSelected && canRaceElite,
                                  missionStep: career.missionStep(trackID: selectedTrack, mode: selectedMode))
        if soundEnabled { feedback.prepareRaceAudio(vehicleID: next.player.vehicleID) }
        world.shot = .intro(progress: 0)
        do {
            #if DEBUG
            try RaceDebugLaunch.measured("track") { try world.showTrack(next) }
            #else
            try world.showTrack(next)
            #endif
        } catch {
            raceStartQueued = false
            world.shot = .chase
            titleCard?.leave(reduceMotion: world.reduceMotion)
            titleCard = nil
            race = nil
            showGarageWorld()
            let destination: Screen = lesson == nil ? .events : .home
            endDriftLesson()
            if screen == .loading { navigate(destination) }
            toast(L10n.text("Unable to load the track. Please try again."))
            return
        }
        race = next
        setAside(false)
        #if DEBUG
        let pace = debugLaunch?.pace ?? preferences.double(forKey: "raceAutopilot")
        autopilotDriftHold = 0
        autopilot = pace > 0 ? RaceDriver(rival: RaceRival(vehicleID: next.player.vehicleID, topSpeed: next.player.maximumSpeed,
                                                           acceleration: next.player.skin.raceAccelerationMultiplier * next.player.tuning.power,
                                                           grip: next.player.lateralGrip, pace: pace),
                                          gridIndex: 0, track: next.track, startLateral: next.player.lateral) : nil
        #endif
        if titleCard == nil { showTitleCard() }
        finishCard?.removeFromSuperview()
        finishCard = nil
        finishTap.isEnabled = false
        showDriving(false, animated: false)
        screen = .race
        flow = .intro(0)
        warmFrames = Self.settlingFrames + (view.window != nil && surveyed.insert(next.track.id).inserted ? Self.surveyFrames : 0)
        awaitFrames()
        reward = 0
        didSetRecord = false
        settingsReturnsTo = .home
        countdownTick = nil
        if let lesson {
            var setup = RaceSteeringSetup()
            setup.leftHanded = lesson.originalSetup.leftHanded
            controls.setup = setup
            controls.showLessonInput(RaceInput())
            hud.tutorial = nil
            hud.sliderSteering = false
        } else {
            tutorial.startRace()
        }
        controls.automaticThrottle = lesson != nil || automaticThrottle
        hud.automaticThrottle = controls.automaticThrottle
        controls.setNitroState(charge: next.player.nitro, boosting: false)
        lastFrame = nil
        if soundEnabled || musicEnabled {
            feedback.setActive(true)
            feedback.resumeAudioIfSuspended()
        }
        rebuildMenu()
        hud.install(next, names: fieldNames(next))
        becomeFirstResponder()
    }

    func pauseRace() {
        guard screen == .race, flow == .live, let race, race.phase == .racing || race.phase == .countdown else { return }
        if lesson == nil { race.pause() }
        lesson?.cancelPress()
        controls.releaseAll()
        feedback.setActive(false)
        showDriving(false, animated: true)
        screen = .pause
        rebuildMenu(animated: true)
    }

    func resumeRace() {
        guard let race, screen == .pause else { return }
        controls.releaseAll()
        if lesson == nil { race.resume() }
        screen = .race
        lastFrame = nil
        if soundEnabled || musicEnabled {
            feedback.setActive(true)
            feedback.resumeAudioIfSuspended()
        }
        if soundEnabled { feedback.playClick(resumeAudio: true) }
        rebuildMenu(animated: true)
        hud.update(race)
        if let lesson { showLessonInput(lesson) }
        showDriving(true, animated: true)
        becomeFirstResponder()
    }

    func resetFromPause(confirmed: Bool = false) {
        guard lesson == nil, let race, screen == .pause else { return }
        if !confirmed, RaceResetPrompt(race) == .endsRun {
            ask(title: L10n.text("Reset ends run"), message: L10n.text("The reset penalty will use all your remaining time."),
                confirm: L10n.text("End run"), danger: true, cancel: L10n.text("Cancel")) { [weak self] in
                self?.resetFromPause(confirmed: true)
            }
            return
        }
        race.resetCar()
        world.resetChase()
        resumeRace()
        if race.phase == .finished { beginOutro(race) }
    }

    func recoverFromWreck() {
        guard let race, screen == .wrecked else { return }
        guard career.recover(race) else {
            toast(L10n.text("Not enough coins"))
            return
        }
        world.resetChase()
        controls.releaseAll()
        countdownTick = nil
        screen = .race
        rebuildMenu(animated: true)
        hud.update(race)
        showDriving(true, animated: true)
        if soundEnabled { feedback.playClick(resumeAudio: true) }
        becomeFirstResponder()
    }

    func leaveRace(destination: Screen = .home, preview: Int? = nil) {
        controls.releaseAll()
        race?.abandon()
        endDriftLesson()
        race = nil
        flow = .live
        world.shot = .chase
        feedback.stopRaceAudio()
        if soundEnabled || musicEnabled { feedback.setActive(true) }
        previewVehicle = preview ?? career.save.skin
        settingsReturnsTo = .home
        dropCurtain()
        showGarageWorld()
        setAside(false)
        navigate(destination)
    }

    func confirmLeave() {
        if race?.mode == .free { return leaveRace() }
        ask(title: L10n.text("Leave this race?"), message: L10n.text("An unfinished race earns no completion reward."),
            confirm: L10n.text("Leave race"), danger: true, cancel: L10n.text("Cancel")) { [weak self] in self?.leaveRace() }
    }

    func goToNextEvent(after result: RaceResult) {
        if result.mode == .circuit {
            selectedMode = .drift
        } else if result.mode == .drift {
            selectedMode = .checkpoint
        } else {
            let next = result.trackID + 1
            let goal = career.isUnlocked(trackID: next) ? nil : RaceMilestone.next(for: career)
            selectedMode = goal?.mode ?? .circuit
            selectedTrack = goal?.trackID ?? (career.isUnlocked(trackID: next) ? next : 0)
        }
        leaveRace(destination: .events)
    }

    func rescueFromWall() {
        guard lesson == nil, screen == .race, flow == .live, let race else { return }
        if RaceResetPrompt(race) == .endsRun {
            pauseRace()
            resetFromPause()
            return
        }
        race.resetCar()
        world.resetChase()
        hud.update(race)
        if race.phase == .finished { beginOutro(race) }
    }

    func ask(title: String, message: String, confirm: String, icon: String? = nil, danger: Bool = false, cancel: String, onConfirm: @escaping () -> Void) {
        guard dialog == nil else { return }
        let card = RaceDialog(layout: layout, title: title, message: message, confirm: confirm, confirmIcon: icon, danger: danger, cancel: cancel,
                              onConfirm: onConfirm, onClose: { [weak self] in
            self?.dialog = nil
            self?.menu.accessibilityElementsHidden = false
        })
        view.insertSubview(card, belowSubview: toastPlate)
        dialog = card
        menu.accessibilityElementsHidden = true
        playClick()
    }

    func shareResult(from source: UIView? = nil) {
        guard lesson == nil, let result = race?.result, result.canShare else { return }
        let text = result.mode == .circuit
            ? L10n.text("I finished %@ in %@, position %ld/4. Yunxin Drift!", L10n.text(RaceTrack.with(id: result.trackID).name), RaceUI.time(result.time), result.position)
            : result.mode == .checkpoint
                ? L10n.text("I cleared %ld / %ld gates in %@ with %ld precision lines. Yunxin Drift!", result.checkpoint?.passed ?? 0, RaceSimulation.checkpointCount, L10n.text(RaceTrack.with(id: result.trackID).name), result.checkpoint?.precision ?? 0)
                : L10n.text("I scored %ld drift points in Yunxin Drift!", result.driftScore)
        let activity = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        activity.popoverPresentationController?.sourceView = source ?? view
        activity.popoverPresentationController?.sourceRect = source?.bounds ?? CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        present(activity, animated: true)
    }

    func showInformation(privacy: Bool) {
        let navigation = UINavigationController(rootViewController: GameInformationViewController(isPrivacy: privacy))
        navigation.overrideUserInterfaceStyle = .dark
        present(navigation, animated: true)
    }

    func toast(_ message: String) {
        toastGeneration += 1
        let generation = toastGeneration
        let layout = layout
        toastLabel.font = RaceUI.font(.strong)
        toastLabel.text = message
        let widest = min(420 * layout.scale, layout.safeBounds.width - 80)
        let size = toastLabel.sizeThatFits(CGSize(width: widest - 40, height: 80))
        let plate = CGSize(width: ceil(size.width) + 40, height: max(42, ceil(size.height) + 20))
        toastPlate.transform = .identity
        toastPlate.frame = CGRect(x: layout.safeBounds.midX - plate.width / 2, y: layout.stageRect.minY, width: plate.width, height: plate.height)
        toastPlate.layer.cornerRadius = plate.height / 2
        toastLabel.frame = toastPlate.bounds.insetBy(dx: 18, dy: 6)
        view.bringSubviewToFront(toastPlate)
        let reduced = world?.reduceMotion ?? true
        if !reduced { toastPlate.transform = CGAffineTransform(translationX: 0, y: -20) }
        RaceUI.animate(0.32, reduced: reduced) {
            self.toastPlate.alpha = 1
            self.toastPlate.transform = .identity
        }
        UIAccessibility.post(notification: .announcement, argument: message)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            guard let self, self.toastGeneration == generation else { return }
            RaceUI.animate(0.22, reduced: reduced) { self.toastPlate.alpha = 0 }
        }
    }

    @objc private func deactivate() {
        controls.releaseAll()
        lastFrame = nil
        if screen == .race {
            switch flow {
            case .intro: beginCountdown(); pauseRace()
            case .live: pauseRace()
            case .outro: showResult()
            }
        }
        feedback.setActive(false)
    }

    func sceneWillResignActive() { deactivate() }

    @objc private func activate() {
        lastFrame = nil
        if (soundEnabled || musicEnabled) && screen != .pause { feedback.setActive(true) }
    }

    private func driveAction(_ key: UIKey) -> RaceControls.Action? {
        switch key.keyCode {
        case .keyboardLeftArrow, .keyboardA: return .left
        case .keyboardRightArrow, .keyboardD: return .right
        case .keyboardUpArrow, .keyboardW: return .gas
        case .keyboardDownArrow, .keyboardS: return .brake
        case .keyboardSpacebar: return .drift
        case .keyboardN: return .nitro
        default: return nil
        }
    }

    private func escape() {
        guard presentedViewController == nil else { return }
        if let dialog { dialog.close(); return }
        switch screen {
        case .race: if case .intro = flow, warmFrames == 0 { beginCountdown() } else { pauseRace() }
        case .pause: resumeRace()
        default: break
        }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var unhandled = Set<UIPress>()
        var actions = Set<RaceControls.Action>()
        for press in presses {
            guard let key = press.key else { unhandled.insert(press); continue }
            if key.keyCode == .keyboardEscape {
                escape()
            } else if screen == .race, flow == .live, let action = driveAction(key) {
                actions.insert(action)
            } else {
                unhandled.insert(press)
            }
        }
        if screen == .race, flow == .live { controls.pressKeys(actions) }
        if !unhandled.isEmpty { super.pressesBegan(unhandled, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var unhandled = Set<UIPress>()
        for press in presses {
            if let key = press.key, let action = driveAction(key) {
                controls.set(action, pressed: false, keyboard: true)
            } else {
                unhandled.insert(press)
            }
        }
        if !unhandled.isEmpty { super.pressesEnded(unhandled, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        controls.releaseKeyboard()
        super.pressesCancelled(presses, with: event)
    }
}

extension RacingGameViewController: UIGestureRecognizerDelegate {
    private var showsVehicle: Bool {
        screen == .home || screen == .garage || screen == .showcase || screen == .upgrades || screen == .paint
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if gestureRecognizer === showroomPinch, screen != .showcase { return false }
        guard showsVehicle else { return false }
        var current: UIView? = touch.view
        while let view = current, view !== menu {
            if view is UIControl || view is UIScrollView || view is RaceTabs { return false }
            current = view.superview
        }
        return true
    }
}

@MainActor final class RaceErrorScreen: RaceScreenView {
    override var backdrop: RaceBackdrop.Look { .dark }

    override func build() {
        let rect = stage
        text(L10n.text("Unable to load the showroom"), .title, CGRect(x: rect.minX, y: rect.midY - 80 * s, width: rect.width * 0.7, height: line(.title)))
        text(game.worldError ?? "", .body, CGRect(x: rect.minX, y: rect.midY - 36 * s, width: rect.width * 0.7, height: line(.body) * 3), color: RaceUI.secondary, lines: 3)
        put(RaceButton(L10n.text("Try again"), icon: "rotate-cw", kind: .primary, id: "world.retry") { [weak game] in
            game?.showGarageWorld()
            game?.rebuildMenu()
        }, CGRect(x: rect.minX, y: rect.midY + 40 * s, width: 200 * s, height: 54 * s))
    }
}
