import UIKit
import simd

@MainActor final class RaceStarTrack: UIView {
    private let rail = CALayer()
    private let fill = CALayer()
    private var marks = [CAShapeLayer]()
    private var lines = [Int]()
    private var score = -1

    init(count: Int = 3) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        rail.backgroundColor = UIColor.white.withAlphaComponent(0.24).cgColor
        fill.backgroundColor = RaceUI.gold.cgColor
        for part in [rail, fill] {
            part.actions = ["bounds": NSNull(), "position": NSNull()]
            part.anchorPoint = CGPoint(x: 0, y: 0.5)
            layer.addSublayer(part)
        }
        marks = (0..<count).map { _ in
            let mark = CAShapeLayer()
            mark.lineJoin = .round
            mark.actions = ["fillColor": NSNull(), "position": NSNull()]
            layer.addSublayer(mark)
            return mark
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func share(_ value: Int) -> CGFloat {
        guard lines.count == marks.count else { return 0 }
        let step = 1 / CGFloat(lines.count)
        var low = 0
        for (index, line) in lines.enumerated() {
            if value < line { return step * (CGFloat(index) + CGFloat(max(0, value - low)) / CGFloat(max(1, line - low))) }
            low = line
        }
        return 1
    }

    func set(score next: Int, lines thresholds: [Int], reduceMotion: Bool) {
        guard next != score || thresholds != lines else { return }
        let before = lines.filter { score >= $0 }.count
        let fresh = thresholds != lines
        lines = thresholds
        score = next
        let earned = lines.filter { next >= $0 }.count
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.bounds.size.width = (bounds.width - bounds.height * 0.5) * share(next)
        for (index, mark) in marks.enumerated() {
            mark.fillColor = (index < earned ? RaceUI.gold : UIColor(white: 0.42, alpha: 1)).cgColor
        }
        CATransaction.commit()
        guard !fresh, !reduceMotion, earned > before else { return }
        let pop = CASpringAnimation(keyPath: "transform.scale")
        pop.fromValue = 2.4
        pop.toValue = 1
        pop.damping = 12
        pop.stiffness = 240
        pop.duration = pop.settlingDuration
        marks[earned - 1].add(pop, forKey: "pop")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = bounds.height, reach = bounds.width - side * 0.5
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for part in [rail, fill] {
            part.cornerRadius = side * 0.13
            part.position = CGPoint(x: 0, y: bounds.midY)
        }
        rail.bounds = CGRect(x: 0, y: 0, width: reach, height: side * 0.26)
        fill.bounds = CGRect(x: 0, y: 0, width: reach * share(score), height: side * 0.26)
        for (index, mark) in marks.enumerated() {
            mark.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            mark.path = RaceUI.starPath(in: mark.bounds).cgPath
            mark.strokeColor = RaceUI.background.withAlphaComponent(0.55).cgColor
            mark.lineWidth = 1.6
            mark.position = CGPoint(x: reach * CGFloat(index + 1) / CGFloat(marks.count), y: bounds.midY)
        }
        CATransaction.commit()
    }
}

@MainActor final class RaceGatePips: UIView {
    private var pips = [CALayer]()
    private var passed = -1

    init(count: Int) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        pips = (0..<count).map { _ in
            let pip = CALayer()
            pip.actions = ["backgroundColor": NSNull()]
            layer.addSublayer(pip)
            return pip
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func set(_ next: Int) {
        guard next != passed else { return }
        passed = next
        for (index, pip) in pips.enumerated() {
            pip.backgroundColor = (index < next ? RaceUI.ice : index == next ? UIColor.white : UIColor.white.withAlphaComponent(0.28)).cgColor
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let gap = bounds.height * 0.8
        let width = (bounds.width - gap * CGFloat(pips.count - 1)) / CGFloat(max(1, pips.count))
        for (index, pip) in pips.enumerated() {
            pip.frame = CGRect(x: CGFloat(index) * (width + gap), y: 0, width: width, height: bounds.height)
            pip.cornerRadius = bounds.height / 2
        }
    }
}

struct RaceTutorial {
    enum Step: String, CaseIterable { case launch, gas, steer, brake, drift, nitro }

    private static let key = "race.hints.v2"
    private let store: UserDefaults
    private var done: Set<String>
    private(set) var current: Step?
    private var shownFor = 0.0
    private var performedFor = 0.0
    private var rest = 0.0
    static let hold = 5.0
    private static let corner = 1.0 / 75

    init(store: UserDefaults) {
        self.store = store
        done = Set(store.stringArray(forKey: Self.key) ?? [])
    }

    var finished: Bool { current == nil && Step.allCases.allSatisfy { done.contains($0.rawValue) } }

    mutating func startRace() {
        current = nil
        shownFor = 0
        performedFor = 0
        rest = 0
    }

    private mutating func close(_ step: Step, learned: Bool) {
        let shownBefore = step.rawValue + ".shown"
        done.insert(learned || done.contains(shownBefore) ? step.rawValue : shownBefore)
        store.set(done.sorted(), forKey: Self.key)
        current = nil
        shownFor = 0
        performedFor = 0
        rest = 1.4
    }

    mutating func update(_ race: RaceSimulation, input: RaceInput, automaticThrottle: Bool, dt: Double) {
        if race.phase == .countdown, race.elapsed == 0, race.mode != .free {
            if race.countdown < 2.9, current == nil, !done.contains(Step.launch.rawValue) { current = .launch }
            return
        }
        guard race.phase == .racing, !finished else { return }
        if current == .launch {
            if race.elapsed > 0.4 { close(.launch, learned: performed(.launch, race: race, input: input)) }
            return
        }
        let car = race.player
        let bend = race.track.id == RaceTrack.arena.id ? 0 : [18.0, 30, 44, 60].map { abs(race.track.curvature(at: car.lastAlong + $0)) }.max() ?? 0
        if let step = current {
            let performing = performed(step, race: race, input: input)
            shownFor += dt
            if performing { performedFor += dt }
            let learned = performedFor > 0.45
            let cornering = race.mode == .free || max(bend, abs(race.track.curvature(at: car.lastAlong))) > Self.corner
            let outdated = step == .nitro ? bend > Self.corner : (step == .brake || step == .drift) && !cornering
            if learned || shownFor > Self.hold || outdated && !performing { close(step, learned: learned) }
            return
        }
        rest = max(0, rest - dt)
        guard rest == 0 else { return }
        let wants: [(Step, Bool)] = [
            (.gas, !automaticThrottle && race.elapsed > 0.2),
            (.steer, race.elapsed > 1.4 && car.speed > 6),
            (.brake, bend > 1 / 60 && car.speed > 26),
            (.drift, race.mode == .free ? race.elapsed > 7 : bend > Self.corner && car.speed > 14 && race.elapsed > 6),
            (.nitro, race.elapsed > 11 && car.nitro > 0.35 && bend < 1 / 150 && car.speed > 14)
        ]
        current = wants.first { $0.1 && !done.contains($0.0.rawValue) }?.0
    }

    private func performed(_ step: Step, race: RaceSimulation, input: RaceInput) -> Bool {
        switch step {
        case .launch: race.launch == .perfect
        case .gas: input.throttle > 0
        case .steer: abs(input.steering) > 0.15
        case .brake: input.brake > 0
        case .drift: race.driftActive
        case .nitro: race.player.boosting
        }
    }
}

enum RaceResetPrompt: Equatable {
    case free, endsRun, penalty(Int)

    init(_ race: RaceSimulation) {
        let cost = race.resetCost
        if cost <= 0 {
            self = .free
        } else if race.mode == .checkpoint && cost >= race.checkpointTimeRemaining {
            self = .endsRun
        } else {
            let hundredths = max(1, Int((cost * 100).rounded(.toNearestOrEven)))
            self = .penalty(race.mode == .circuit ? hundredths : -hundredths)
        }
    }

    var title: String {
        switch self {
        case .free: return L10n.text("Back on track")
        case .endsRun: return L10n.text("Reset ends run")
        case .penalty(let hundredths):
            let seconds = (Double(abs(hundredths)) / 100).formatted(.number)
            return L10n.text("Reset car (%@s)", (hundredths > 0 ? "+" : "−") + seconds)
        }
    }
}

@MainActor final class RaceHUD: UIView {
    let pauseButton: RaceButton
    let rescueButton: RaceButton
    let map = RaceMinimap()
    let hint = RaceHintBubble()
    let banner: RaceBanner
    let callouts: RaceCallouts
    let lights: RaceStartLights
    private let gauge: RaceGauge
    private let drift: RaceDriftReadout
    private let order: RaceRunningOrder
    private let place: RaceReadout
    private let field: RaceReadout
    private let clock: RaceReadout
    private let lap: RaceTag
    private let missionTitle: RaceTag
    private let missionStatus: RaceTag
    private let elite: RaceTag
    private let feedback: RaceReadout
    private let starTrack = RaceStarTrack()
    private let pips = RaceGatePips(count: RaceSimulation.checkpointCount)
    private let condition: RaceTag
    private let conditionMark = RaceUI.symbol("shield-alert")
    private let topShade = CAGradientLayer()
    private let bottomShade = CAGradientLayer()
    private let cornerShade = CAGradientLayer()
    private let orderPlate = CALayer()
    private let mapPlate = CALayer()
    private let gaugePlate = CALayer()
    private let scale: CGFloat

    var anchor: (RaceControls.Action) -> CGRect = { _ in .zero }
    var tutorial: RaceTutorial.Step?
    var reduceMotion = false
    var sliderSteering = false
    var automaticThrottle = true
    private var resetPrompt: RaceResetPrompt = .free
    private var mode = RaceMode.circuit
    private var raceID: UUID?
    private var shownLap = 1
    private var wrongWay = 0.0
    private var warnedWrongWay = false
    private var lastUpdate = 0.0
    private var lowClock = false
    private var calledFinalSeconds = false
    private var calledDeadline = false
    private var calledDuel = false
    private var nextMissionUpdate = 0.0
    private var lastFeedback: Double?
    private var launch = RaceLaunch.waiting
    private var lesson: (speed: RaceButton, follow: RaceButton, cue: UILabel, wait: UILabel)?
    private var guidedLesson = false
    private var lessonKey = ""

    init(frame: CGRect = .zero, onPause: @escaping () -> Void, onRescue: @escaping () -> Void) {
        scale = min(1.36, max(0.84, min(max(frame.width, 1) / 780, max(frame.height, 1) / 392)))
        let s = scale
        pauseButton = RaceButton("", icon: "pause", kind: .round, id: "race.pause", action: onPause)
        rescueButton = RaceButton(L10n.text("Back on track"), icon: "undo-2", kind: .primary, id: "race.rescue", action: onRescue)
        gauge = RaceGauge(scale: s)
        drift = RaceDriftReadout(scale: s)
        order = RaceRunningOrder(scale: s)
        banner = RaceBanner(scale: s)
        callouts = RaceCallouts(scale: s)
        lights = RaceStartLights(scale: s * 0.54)
        place = RaceReadout(font: RaceUI.digits(54 * s, weight: .black), id: "race.checkpoints")
        field = RaceReadout(font: RaceUI.digits(21 * s, weight: .bold))
        clock = RaceReadout(font: RaceUI.digits(20 * s, weight: .bold), id: "race.clock")
        lap = RaceTag(font: .systemFont(ofSize: 12.5 * s, weight: .bold), id: "race.lap")
        let missionFont = UIFont.systemFont(ofSize: max(11, 13 * s), weight: .bold)
        missionTitle = RaceTag(font: missionFont, id: "race.mission")
        missionStatus = RaceTag(font: missionFont, id: "race.missionStatus")
        elite = RaceTag(font: missionFont, id: "race.elite")
        feedback = RaceReadout(font: RaceUI.digits(24 * s, weight: .black), id: "race.timeFeedback")
        condition = RaceTag(font: RaceUI.digits(14 * s, weight: .bold), id: "race.condition")
        super.init(frame: frame)
        topShade.colors = [UIColor.black.withAlphaComponent(0.46).cgColor, UIColor.black.withAlphaComponent(0.20).cgColor, UIColor.clear.cgColor]
        topShade.locations = [0, 0.45, 1]
        bottomShade.colors = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.24).cgColor]
        cornerShade.type = .radial
        cornerShade.startPoint = .zero
        cornerShade.endPoint = CGPoint(x: 1, y: 1)
        cornerShade.colors = [UIColor.black.withAlphaComponent(0.52).cgColor, UIColor.black.withAlphaComponent(0.30).cgColor, UIColor.clear.cgColor]
        cornerShade.locations = [0, 0.55, 1]
        for plate in [orderPlate, mapPlate, gaugePlate] {
            plate.backgroundColor = UIColor(red: 0.02, green: 0.024, blue: 0.032, alpha: 0.46).cgColor
            plate.cornerCurve = .continuous
            plate.cornerRadius = 12 * s
        }
        for shade in [topShade, cornerShade, bottomShade, orderPlate, mapPlate, gaugePlate] { layer.addSublayer(shade) }
        for view in [map, order, starTrack, pips, place, field, clock, lap, feedback, conditionMark, condition,
                     missionTitle, missionStatus, elite, gauge, drift, banner, callouts, lights, hint, pauseButton, rescueButton] { addSubview(view) }
        missionTitle.alignment = .right
        missionStatus.alignment = .right
        elite.alignment = .center
        elite.backgroundColor = RaceUI.background.withAlphaComponent(0.8)
        elite.layer.cornerRadius = 4 * s
        elite.set(L10n.text("Elite"), color: RaceUI.accentLight)
        pauseButton.accessibilityLabel = L10n.text("Pause")
        rescueButton.isHidden = true
        condition.isHidden = true
        conditionMark.isHidden = true
        feedback.alpha = 0
        let digits = "0123456789"
        place.prepare(digits + ",", colors: [.white])
        clock.prepare(digits + ":.", colors: [.white, RaceUI.danger])
        field.prepare("/46", colors: [RaceUI.glance])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func install(_ race: RaceSimulation, names: [String]) {
        endLesson()
        raceID = race.id
        mode = race.mode
        shownLap = race.lap
        wrongWay = 0
        warnedWrongWay = false
        lowClock = false
        clock.layer.removeAnimation(forKey: "pulse")
        calledFinalSeconds = false
        calledDeadline = false
        calledDuel = false
        nextMissionUpdate = 0
        elite.isHidden = !race.elite || mode == .free
        missionTitle.isHidden = race.mission == nil || mode == .free
        missionStatus.isHidden = missionTitle.isHidden
        missionTitle.set(race.mission?.title ?? "")
        launch = race.launch
        let s = scale
        order.isHidden = mode != .circuit
        if mode == .circuit { order.install(names: names) }
        starTrack.isHidden = mode != .drift
        pips.isHidden = mode != .checkpoint
        field.isHidden = mode == .drift || mode == .free
        let score = mode == .drift || mode == .free
        place.font = RaceUI.digits((score ? 36 : 54) * s, weight: .black)
        clock.font = RaceUI.digits((mode == .checkpoint ? 46 : 20) * s, weight: mode == .checkpoint ? .black : .bold)
        clock.alignment = mode == .checkpoint ? .center : .left
        clock.prepare("0123456789:.", colors: [.white, RaceUI.danger])
        drift.isHidden = mode == .checkpoint
        clock.isHidden = mode == .free
        banner.hide(reduceMotion: true)
        callouts.clear()
        lights.reset()
        gauge.reset()
        hint.hide(reduceMotion: true)
        rescueButton.isHidden = true
        feedback.alpha = 0
        setNeedsLayout()
        layoutIfNeeded()
        update(race)
        animate(race, dt: 0)
    }

    func showLesson(_ input: RaceInput, race: RaceSimulation, slow: Bool, guided: Bool = false, waiting: Bool = false,
                    onToggleGuided: (() -> Void)? = nil, onToggleSpeed: @escaping () -> Void) {
        if lesson == nil {
            let speed = RaceButton("", id: "lesson.speed", action: onToggleSpeed)
            speed.accessibilityHint = L10n.text("Toggle half speed")
            let follow = RaceButton("", kind: .primary, face: .strong, id: "lesson.follow") { onToggleGuided?() }
            follow.isHidden = onToggleGuided == nil
            let cue = RaceUI.label("", .strong)
            cue.accessibilityIdentifier = "lesson.cue"
            let wait = RaceUI.label("", .caption)
            wait.accessibilityIdentifier = "lesson.wait"
            wait.isHidden = true
            for label in [cue, wait] {
                label.textAlignment = .center
                label.backgroundColor = RaceUI.background.withAlphaComponent(0.9)
                label.layer.cornerRadius = 10 * scale
                label.layer.cornerCurve = .continuous
                label.clipsToBounds = true
            }
            lesson = (speed, follow, cue, wait)
            addSubview(speed)
            addSubview(follow)
            addSubview(cue)
            addSubview(wait)
            missionTitle.isHidden = true
            missionStatus.isHidden = true
            rescueButton.isHidden = true
            hint.hide(reduceMotion: true)
            callouts.clear()
            setNeedsLayout()
            layoutIfNeeded()
        }
        guard let lesson else { return }
        let rate = slow ? "0.5×" : "1×"
        if lesson.speed.accessibilityValue != rate {
            lesson.speed.setTitle(lesson.follow.isHidden ? "\(L10n.text("Drift lesson"))  \(rate)" : rate)
            lesson.speed.accessibilityLabel = L10n.text("Playback speed")
            lesson.speed.accessibilityValue = rate
            lesson.speed.tone = slow ? RaceUI.gold : .white
        }
        let paused = guided && waiting
        let left = input.steering > 0
        let key: String
        if paused {
            if input.steering == 0 { key = input.brake > 0 ? "Press BRAKE" : "Press DRIFT" }
            else if input.drift { key = left ? "LEFT + DRIFT" : "RIGHT + DRIFT" }
            else if input.brake > 0 { key = left ? "LEFT + BRAKE" : "RIGHT + BRAKE" }
            else if input.steering * race.player.slip < -0.05 { key = left ? "Countersteer left" : "Countersteer right" }
            else { key = left ? "Press LEFT" : "Press RIGHT" }
        } else if guided {
            key = "Watch for lit buttons"
        } else if race.phase == .countdown {
            key = "Watch the buttons"
        } else if input.drift && input.brake == 0 && input.steering != 0 {
            key = left ? "Drift left" : "Drift right"
        } else if input.steering * race.player.slip < -0.05 {
            if input.brake > 0 { key = left ? "Brake + steer left" : "Brake + steer right" }
            else { key = left ? "Countersteer left" : "Countersteer right" }
        } else if input.brake > 0 {
            key = "Brake before turning"
        } else if input.steering != 0 {
            key = left ? "Steer left" : "Steer right"
        } else {
            key = abs(race.player.slip) > 0.08 ? "Straighten up" : "Auto throttle"
        }
        let changed = guidedLesson != guided || lesson.wait.isHidden == paused
        guard changed || key != lessonKey else { return }
        if changed {
            guidedLesson = guided
            lesson.wait.isHidden = !paused
            lesson.cue.backgroundColor = paused ? RaceUI.gold : RaceUI.background.withAlphaComponent(0.9)
            setNeedsLayout()
            layoutIfNeeded()
        }
        lessonKey = key
        lesson.follow.setTitle(L10n.text(guided ? "Demo" : "Follow"))
        lesson.cue.text = L10n.text(key)
        if paused {
            let pair = input.steering != 0 && (input.brake > 0 || input.drift)
            lesson.wait.text = L10n.text(pair ? "Paused · Press both together" : "Paused · Press the lit button")
            lesson.cue.textColor = RaceUI.ink
            if UIAccessibility.isVoiceOverRunning {
                UIAccessibility.post(notification: .announcement, argument: [lesson.cue.text, lesson.wait.text].compactMap { $0 }.joined(separator: ", "))
            }
        } else {
            lesson.cue.textColor = guided ? .white : input.brake > 0 ? RaceUI.gold : input.drift ? RaceUI.ice : .white
        }
    }

    func endLesson() {
        guard let lesson else { return }
        lesson.speed.removeFromSuperview()
        lesson.follow.removeFromSuperview()
        lesson.cue.removeFromSuperview()
        lesson.wait.removeFromSuperview()
        self.lesson = nil
        guidedLesson = false
        lessonKey = ""
        missionTitle.isHidden = missionTitle.text.isEmpty
        missionStatus.isHidden = missionTitle.isHidden
        setNeedsLayout()
    }

    func animate(_ race: RaceSimulation, dt: Double) {
        gauge.update(race.player, live: race.phase == .racing, dt: dt)
    }

    func celebrate(_ skill: RaceSkill) {
        guard lesson == nil, skill != .driftBanked else { return }
        let color: UIColor = skill == .perfectStart ? RaceUI.gold : skill == .slipstream ? RaceUI.ice : .white
        placeCallouts()
        callouts.show(L10n.text(skill.title), color: color, reduceMotion: reduceMotion)
    }

    func update(_ race: RaceSimulation) {
        if raceID != race.id { install(race, names: ["", "", "", ""]) }
        let now = race.elapsed
        let step = max(0, now - lastUpdate)
        lastUpdate = now
        updateStanding(race)
        updateClock(race)
        gauge.updateText(race.player)
        if mode != .checkpoint { drift.update(race, reduceMotion: reduceMotion) }
        lights.update(race, reduceMotion: reduceMotion)
        updateCondition(race)
        updateLap(race)
        if lesson == nil { updateGuidance(race, dt: min(0.25, step)) }
        map.update(race)
        placeCallouts()
        updateChallenge(race)
    }

    private func updateChallenge(_ race: RaceSimulation) {
        guard race.elapsed >= nextMissionUpdate else { return }
        nextMissionUpdate = race.elapsed + 0.25
        if !missionStatus.isHidden, let mission = race.mission {
            let met = mission.isMet(in: race)
            if met {
                missionStatus.set(L10n.text("Target met"), color: RaceUI.positive)
            } else if case .score(let target) = mission, Int(race.driftScore) >= target {
                missionStatus.set(L10n.text("Bank your drift"), color: RaceUI.gold)
            } else {
                missionStatus.set(mission.progress(in: race) ?? L10n.text("Finish to confirm"), color: RaceUI.glance)
            }
        }
        guard !calledDuel, mode == .circuit, race.phase == .racing, race.lap == RaceSimulation.lapCount,
              !banner.showing, callouts.idle, hint.shown == nil, rescueButton.isHidden, wrongWay == 0,
              race.player.speed > 2,
              let leader = race.opponents.max(by: { $0.progress < $1.progress }), leader.finishTime == nil,
              abs(leader.progress - race.player.progress) <= 20 else { return }
        calledDuel = true
        let message = race.ranking == 1 ? L10n.text("Hold the lead") : L10n.text("Take the lead")
        callouts.show(message, color: RaceUI.accentLight, reduceMotion: reduceMotion)
    }

    private func updateStanding(_ race: RaceSimulation) {
        switch mode {
        case .circuit:
            place.set("\(race.ranking)")
            place.spoken = L10n.text("Position %ld of %ld", race.ranking, race.opponents.count + 1)
            field.set("/\(race.opponents.count + 1)", color: RaceUI.glance)
            lap.set(race.finishDeadline == nil ? L10n.text("LAP %ld / 2", race.lap) : L10n.text("Time left"), color: RaceUI.glance)
            order.update(race, reduceMotion: reduceMotion)
        case .drift:
            let lines = RaceObjectives.driftThresholds(trackID: race.track.id)
            let banked = race.bankedDriftScore
            place.set(RaceUI.grouped(banked))
            place.spoken = L10n.text("DRIFT %ld / %ld", banked, lines.first { $0 > banked } ?? lines.last ?? 0)
            starTrack.set(score: banked, lines: lines, reduceMotion: reduceMotion)
            lap.set(L10n.text("Time left"), color: RaceUI.glance)
        case .checkpoint:
            place.set("\(race.checkpointsPassed)")
            place.spoken = L10n.text("GATE %ld / %ld", race.checkpointsPassed, RaceSimulation.checkpointCount)
            field.set("/\(RaceSimulation.checkpointCount)", color: RaceUI.glance)
            pips.set(race.checkpointsPassed)
            lap.set(L10n.text("Blue lanes %ld", race.precisionGates), color: race.precisionGates > 0 ? RaceUI.ice : RaceUI.glance)
        case .free:
            let banked = race.bankedDriftScore
            place.set(RaceUI.grouped(banked))
            place.spoken = L10n.text("DRIFT %ld", banked)
            lap.set(L10n.text("Free drive"), color: RaceUI.glance)
        }
    }

    private func updateClock(_ race: RaceSimulation) {
        let value = mode == .drift ? race.remaining : mode == .checkpoint ? race.checkpointTimeRemaining : race.finishDeadline ?? race.elapsed
        let timed = mode == .drift || mode == .checkpoint || race.finishDeadline != nil
        let limit = mode == .drift ? 10.0 : mode == .checkpoint ? 5.0 : 30.0
        let low = timed && value < limit && race.phase == .racing
        clock.set(RaceUI.time(value), color: low ? RaceUI.danger : .white)
        let early = mode == .checkpoint && race.elapsed < 1
        if (clock.alpha < 1) != early { RaceUI.animate(0.3, reduced: reduceMotion) { self.clock.alpha = early ? 0 : 1 } }
        if low != lowClock {
            lowClock = low
            clock.layer.removeAnimation(forKey: "pulse")
            if low, !reduceMotion {
                let pulse = CABasicAnimation(keyPath: "transform.scale")
                pulse.fromValue = 1
                pulse.toValue = 1.07
                pulse.duration = 0.5
                pulse.autoreverses = true
                pulse.repeatCount = .infinity
                clock.layer.add(pulse, forKey: "pulse")
            }
        }
        if mode == .drift, low, !calledFinalSeconds, lesson == nil {
            calledFinalSeconds = true
            callouts.show(L10n.text("Last 10 seconds"), color: RaceUI.gold, reduceMotion: reduceMotion)
        }
        if let deadline = race.finishDeadline, !calledDeadline {
            calledDeadline = true
            banner.show(L10n.text("The field has finished"), detail: L10n.text("%ld seconds to reach the line", Int(deadline.rounded(.up))), icon: "timer",
                        hold: 2.6, reduceMotion: reduceMotion)
        }
        if let change = race.timeFeedback {
            if lastFeedback != change || feedback.alpha == 0 {
                lastFeedback = change
                let text = (change > 0 ? "+" : "−") + abs(change).formatted(.number.precision(.fractionLength(0...2)))
                feedback.set(text, color: change > 0 && mode == .checkpoint ? RaceUI.ice : RaceUI.danger)
                feedback.transform = reduceMotion ? .identity : CGAffineTransform(translationX: 0, y: 14)
                RaceUI.animate(0.3, reduced: reduceMotion) {
                    self.feedback.alpha = 1
                    self.feedback.transform = .identity
                }
            }
        } else if feedback.alpha == 1 {
            RaceUI.animate(0.2, reduced: reduceMotion) { self.feedback.alpha = 0 }
        }
    }

    private func updateCondition(_ race: RaceSimulation) {
        let health = race.player.integrity
        let hidden = mode == .free || health > 0.995
        if condition.isHidden != hidden {
            condition.isHidden = hidden
            conditionMark.isHidden = hidden
            setNeedsLayout()
        }
        guard !hidden else { return }
        let color = health < 0.28 ? RaceUI.danger : health < 0.58 ? RaceUI.gold : RaceUI.glance
        condition.set(L10n.text("CAR %ld%%", Int((health * 100).rounded(.up))), color: color)
        if conditionMark.tintColor != color { conditionMark.tintColor = color }
    }

    private func updateLap(_ race: RaceSimulation) {
        if race.launch != launch {
            launch = race.launch
            if launch == .wheelspin { callouts.show(L10n.text("Wheelspin"), color: RaceUI.danger, reduceMotion: reduceMotion) }
        }
        guard mode == .circuit, race.phase == .racing, race.lap != shownLap else { return }
        let finished = shownLap
        shownLap = race.lap
        guard race.lap > finished else { return }
        let past = max(0, race.player.progress - race.track.line(afterLaps: finished)) / max(1, race.player.speed)
        let split = max(0, race.elapsed - min(0.25, past))
        banner.show(L10n.text("Final lap"), detail: L10n.text("Lap %ld  %@", finished, RaceUI.time(split)), icon: "flag",
                    hold: 2.2, reduceMotion: reduceMotion)
    }

    private func updateGuidance(_ race: RaceSimulation, dt: Double) {
        let racing = race.phase == .racing
        let along = simd_dot(race.player.velocity, race.track.sample(at: race.player.lastAlong).forward)
        wrongWay = racing && mode != .free && race.player.speed > 2 && along < -1.5 ? wrongWay + dt : 0
        let stuck = racing && race.needsRescue
        let counting = race.phase == .countdown && tutorial == .launch
        if wrongWay > 0.8 {
            if !warnedWrongWay {
                warnedWrongWay = true
                banner.show(L10n.text("Wrong way"), detail: L10n.text("Turn around, or tap Back on track"), icon: "undo-2",
                            color: RaceUI.danger, hold: nil, reduceMotion: reduceMotion)
            }
        } else if warnedWrongWay {
            warnedWrongWay = false
            banner.hide(reduceMotion: reduceMotion)
        }
        if stuck {
            let prompt = RaceResetPrompt(race)
            if prompt != resetPrompt {
                resetPrompt = prompt
                rescueButton.setTitle(prompt.title)
            }
        }
        if rescueButton.isHidden == stuck {
            rescueButton.isHidden = !stuck
            if stuck {
                rescueButton.alpha = 0
                RaceUI.animate(0.24, reduced: reduceMotion) { self.rescueButton.alpha = 1 }
            }
        }
        let scraping = racing && !stuck && (race.touchingWall || race.wallHintRemaining > 0)
        if scraping {
            coach(L10n.text("Steer toward the middle of the track."), at: anchor(.left).union(anchor(.right)), beside: false)
        } else if racing || counting, !stuck || tutorial == .gas, let tutorial {
            coach(L10n.text(message(for: tutorial)), at: target(for: tutorial), beside: isBeside(tutorial))
        } else {
            hint.hide(reduceMotion: reduceMotion)
        }
    }

    private func gaugeOrigin(_ size: CGSize) -> CGPoint {
        let steering = anchor(.left).union(anchor(.right))
        guard steering.width > 0 else { return CGPoint(x: (bounds.width - size.width) / 2, y: bounds.height - size.height) }
        return CGPoint(x: steering.midX > bounds.midX ? bounds.width - size.width : 0, y: steering.minY - 14 * scale - size.height)
    }

    var panels: [CGRect] {
        let state = conditionMark.frame.union(condition.frame)
        return [gaugePlate.frame, mapPlate.frame] + (mode == .free ? [] : [mode == .circuit ? orderPlate.frame.union(state) : state])
    }

    var fixtures: [CGRect] {
        let instruments = [gauge, map, order, pauseButton, place, field, clock, lap, starTrack, pips, missionTitle, missionStatus, elite].filter { !$0.isHidden }.map(\.frame)
        let pads = [RaceControls.Action.left, .right, .gas, .brake, .drift, .nitro].map(anchor)
        let teaching = lesson.map { [$0.speed, $0.follow, $0.cue, $0.wait].filter { !$0.isHidden }.map(\.frame) } ?? []
        return (instruments + panels + pads + teaching).filter { !$0.isEmpty }
    }

    private var stage: [CGRect] {
        let w = bounds.width, h = bounds.height
        return [banner.frame, callouts.frame, drift.frame, rescueButton.frame,
                CGRect(x: w * 0.38, y: h * 0.5, width: w * 0.24, height: h * 0.5)]
    }

    private func coach(_ message: String, at target: CGRect, beside: Bool) {
        if banner.showing, hint.shown != nil, hint.frame.intersects(banner.frame) { return hint.hide(reduceMotion: reduceMotion) }
        guard hint.shown != message else { return }
        let size = hint.size(for: message, within: bounds)
        var spot = Self.spot(for: size, near: target, beside: beside, in: bounds, keeping: fixtures, sparing: stage)
        if RaceHintBubble.reach(from: spot, to: target) > RaceHintBubble.longest {
            let lane = CGRect(x: (bounds.width - size.width) / 2, y: laneTop, width: size.width, height: size.height)
            if !fixtures.contains(where: { $0.intersects(lane) }) { spot = lane }
        }
        guard !banner.showing || !spot.intersects(banner.frame) else { return hint.hide(reduceMotion: reduceMotion) }
        hint.show(message, in: spot, toward: target, reduceMotion: reduceMotion)
    }

    static func spot(for size: CGSize, near target: CGRect, beside: Bool, in room: CGRect, keeping fixed: [CGRect], sparing soft: [CGRect]) -> CGRect {
        let right = target.midX > room.midX
        let ideal = beside
            ? CGPoint(x: right ? target.minX - size.width - 16 : target.maxX + 16, y: target.midY - size.height / 2)
            : CGPoint(x: min(room.maxX - size.width, max(room.minX, target.midX - size.width / 2)), y: target.minY - size.height - 15)
        let zones = fixed.map { $0.insetBy(dx: -8, dy: -8) }
        var best = CGRect(origin: ideal, size: size), lowest = CGFloat.infinity
        func weigh(_ rect: CGRect) {
            guard room.contains(rect) else { return }
            let away = hypot(rect.minX - ideal.x, rect.minY - ideal.y)
            guard away < lowest, !zones.contains(where: { $0.intersects(rect) }) else { return }
            let cost = away + soft.reduce(0) { $0 + ($1.intersects(rect) ? 40 + $1.intersection(rect).width * 0.6 : 0) }
            if cost < lowest { best = rect; lowest = cost }
        }
        weigh(best)
        for x in stride(from: room.minX, through: room.maxX - size.width, by: 6) {
            for y in stride(from: room.minY, through: room.maxY - size.height, by: 6) { weigh(CGRect(origin: CGPoint(x: x, y: y), size: size)) }
        }
        return best
    }

    private func isBeside(_ step: RaceTutorial.Step) -> Bool {
        switch step {
        case .steer, .brake: false
        case .gas, .drift: true
        case .nitro, .launch: anchor(.drift).maxY > anchor(.brake).minY
        }
    }

    private func message(for step: RaceTutorial.Step) -> String {
        switch step {
        case .launch: automaticThrottle ? "Press NITRO as the lights go green" : "Hold GAS, press NITRO on green"
        case .gas: "Hold the tall pedal to accelerate"
        case .steer: sliderSteering ? "Drag left or right to steer" : "Hold a side to steer"
        case .brake: "Sharp corner: hold the wide pedal to brake"
        case .drift: mode == .free ? "Hold DRIFT and steer to start a slide." : "Hold DRIFT and steer into the corner"
        case .nitro: automaticThrottle ? "Straight ahead: hold NITRO" : "Hold GAS and NITRO together"
        }
    }

    private func target(for step: RaceTutorial.Step) -> CGRect {
        switch step {
        case .gas: anchor(.gas)
        case .steer: anchor(.left).union(anchor(.right))
        case .brake: anchor(.brake)
        case .drift: anchor(.drift)
        case .nitro, .launch: anchor(.nitro)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let s = scale, w = bounds.width, h = bounds.height
        let full = superview?.bounds.size ?? bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topShade.frame = CGRect(x: -frame.minX, y: -frame.minY, width: full.width, height: 150 * s + frame.minY)
        cornerShade.frame = CGRect(x: -frame.minX, y: -frame.minY, width: frame.minX + 260 * s, height: frame.minY + 250 * s)
        let lower = 118 * s
        bottomShade.frame = CGRect(x: -frame.minX, y: full.height - frame.minY - lower, width: full.width, height: lower)
        CATransaction.commit()

        pauseButton.frame = CGRect(x: w - 44, y: 2, width: 44, height: 44)
        let mapSize = CGSize(width: 122 * s, height: 84 * s)
        let mapY = lesson == nil ? 54 * max(1, s * 0.96) : 54 + (guidedLesson ? 65 : 40) * s
        let mapHeight = lesson == nil ? mapSize.height : max(0, min(mapSize.height, h * 0.5 - mapY))
        map.frame = CGRect(x: w - mapSize.width, y: mapY, width: mapSize.width, height: mapHeight)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mapPlate.frame = map.frame
        orderPlate.isHidden = mode != .circuit
        let orderSize = RaceRunningOrder.size(s)
        orderPlate.frame = CGRect(x: -4, y: 63 * s, width: orderSize.width + 12 * s, height: orderSize.height + (condition.isHidden ? 12 : 34) * s)
        CATransaction.commit()

        let score = mode == .drift || mode == .free
        let column = 156 * s
        if score {
            place.frame = CGRect(x: 0, y: 0, width: column, height: 42 * s)
            starTrack.frame = CGRect(x: 0, y: 46 * s, width: column, height: 15 * s)
            let row = mode == .drift ? 68 * s : 46 * s
            lap.frame = CGRect(x: 0, y: row, width: 62 * s, height: 24 * s)
            clock.frame = CGRect(x: 66 * s, y: row, width: 90 * s, height: 24 * s)
        } else {
            place.frame = CGRect(x: 0, y: 0, width: 36 * s, height: 58 * s)
            field.frame = CGRect(x: 34 * s, y: 25 * s, width: 28 * s, height: 26 * s)
            lap.frame = CGRect(x: 70 * s, y: 8 * s, width: 96 * s, height: 18 * s)
            if mode == .checkpoint {
                clock.frame = CGRect(x: w / 2 - 95 * s, y: 0, width: 190 * s, height: 54 * s)
                pips.frame = CGRect(x: 0, y: 62 * s, width: column, height: 5 * s)
            } else {
                clock.frame = CGRect(x: 70 * s, y: 27 * s, width: 90 * s, height: 24 * s)
            }
            order.frame = CGRect(x: orderPlate.frame.minX + 6 * s, y: orderPlate.frame.minY + 6 * s, width: orderSize.width, height: orderSize.height)
        }
        feedback.frame = mode == .checkpoint ? CGRect(x: w / 2 + 102 * s, y: 13 * s, width: 60 * s, height: 30 * s)
            : CGRect(x: clock.frame.maxX + 6 * s, y: clock.frame.midY - 15 * s, width: 60 * s, height: 30 * s)
        let below: CGFloat = mode == .circuit ? 154 : mode == .drift ? 98 : mode == .checkpoint ? 78 : 76
        let inset = mode == .circuit ? orderPlate.frame.minX + 9 * s : 0
        conditionMark.frame = CGRect(x: inset, y: below * s - 1, width: 18 * s, height: 18 * s)
        condition.frame = CGRect(x: inset + 24 * s, y: below * s, width: 110 * s, height: 16 * s)

        let gaugeSize = RaceGauge.size(s)
        gauge.frame = CGRect(origin: gaugeOrigin(gaugeSize), size: gaugeSize)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gaugePlate.frame = gauge.frame.insetBy(dx: -5 * s, dy: -4 * s)
        CATransaction.commit()
        let driftSize = RaceDriftReadout.size(s)
        let driftWidth = min(driftSize.width, w - 2 * max(column, mapSize.width) - 24)
        drift.frame = CGRect(x: (w - driftWidth) / 2, y: 0, width: driftWidth, height: driftSize.height)
        let right = pauseButton.frame.minX - (lesson == nil ? 8 * s : 4)
        let left = max(right - 180 * s, (mode == .checkpoint ? feedback.frame.maxX : drift.frame.maxX) + (lesson == nil ? 6 * s : 2))
        let row = max(17, 18 * s)
        let tag = elite.isHidden ? 0 : elite.contentWidth + 10 * s
        missionTitle.frame = CGRect(x: left, y: 4, width: max(0, right - left), height: row)
        if let lesson {
            let speedWidth = lesson.follow.isHidden ? right - left : min(right - left - 48, max(44, 62 * s))
            lesson.speed.frame = CGRect(x: right - speedWidth, y: 2, width: speedWidth, height: 44)
            lesson.follow.frame = CGRect(x: left, y: 2, width: max(0, lesson.speed.frame.minX - left - 4), height: 44)
            let cueHeight = guidedLesson && lesson.wait.isHidden ? 60 * s : 34 * s
            lesson.cue.frame = CGRect(x: left, y: 54, width: w - left, height: cueHeight)
            lesson.wait.frame = CGRect(x: left, y: lesson.cue.frame.maxY + 2 * s, width: w - left, height: 24 * s)
        }
        elite.frame = CGRect(x: right - tag, y: 6 + row, width: tag, height: row)
        missionStatus.frame = CGRect(x: left, y: 6 + row, width: max(0, right - left - tag - (elite.isHidden ? 0 : 6 * s)), height: row)
        let wide = max(orderPlate.frame.maxX, w - mapPlate.frame.minX) + 10 * s
        banner.frame = CGRect(x: 0, y: h * 0.26, width: w, height: 76 * s).insetBy(dx: wide, dy: 0)
        placeCallouts()
        let lightSize = RaceStartLights.size(s * 0.54)
        lights.frame = CGRect(x: (w - lightSize.width) / 2, y: mode == .circuit || mode == .free ? 0 : 62 * s, width: lightSize.width, height: lightSize.height)
        let rescueWidth = min(230, max(168, w * 0.26))
        rescueButton.frame = CGRect(x: (w - rescueWidth) / 2, y: h * 0.52, width: rescueWidth, height: 52)
    }

    private var laneTop: CGFloat { (lights.alpha > 0 ? 125 : 92) * scale }

    private func placeCallouts() {
        guard banner.showing || callouts.idle else { return }
        let coached = hint.shown != nil && abs(hint.frame.midX - bounds.midX) < 2
        let top = banner.showing ? banner.frame.maxY + 12 * scale : coached ? max(laneTop, hint.frame.maxY + 10 * scale) : laneTop
        guard callouts.frame.minY != top || callouts.bounds.width != bounds.width * 0.36 else { return }
        callouts.frame = CGRect(x: bounds.width * 0.32, y: top, width: bounds.width * 0.36, height: 90 * scale)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}
