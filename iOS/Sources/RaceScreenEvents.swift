import UIKit

extension RaceMission {
    var offer: String { title + "  +" + L10n.text("%ld coins", bonus) }
}

@MainActor enum RaceCircuitArt {
    static func name(_ theme: RaceTrack.Theme) -> String {
        switch theme {
        case .coast: "coast"
        case .alpine: "alpine"
        case .city: "city"
        case .desert: "desert"
        case .harbor: "harbor"
        }
    }

    static func photo(_ track: RaceTrack) -> UIImage? {
        UIImage(named: "circuit-" + (track.id == RaceTrack.arena.id ? "pad" : name(track.theme)))
    }

    static func tones(_ theme: RaceTrack.Theme) -> [UIColor] {
        switch theme {
        case .coast: [UIColor(red: 0.98, green: 0.60, blue: 0.36, alpha: 1), UIColor(red: 0.20, green: 0.30, blue: 0.40, alpha: 1)]
        case .alpine: [UIColor(red: 0.52, green: 0.70, blue: 0.82, alpha: 1), UIColor(red: 0.11, green: 0.23, blue: 0.20, alpha: 1)]
        case .city: [UIColor(red: 0.22, green: 0.24, blue: 0.50, alpha: 1), UIColor(red: 0.05, green: 0.06, blue: 0.14, alpha: 1)]
        case .desert: [UIColor(red: 0.95, green: 0.70, blue: 0.42, alpha: 1), UIColor(red: 0.44, green: 0.20, blue: 0.12, alpha: 1)]
        case .harbor: [UIColor(red: 0.62, green: 0.62, blue: 0.70, alpha: 1), UIColor(red: 0.13, green: 0.20, blue: 0.27, alpha: 1)]
        }
    }
}

@MainActor final class RaceTrackLine: UIView {
    private let ribbon = CAShapeLayer()
    private let shadow = CAShapeLayer()
    private let runner = CAShapeLayer()
    private let track: RaceTrack
    private var drawnSize = CGSize.zero
    private var running = false
    var weight: CGFloat = 3 { didSet { drawnSize = .zero; setNeedsLayout() } }

    init(_ track: RaceTrack, color: UIColor = .white) {
        self.track = track
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        runner.isHidden = true
        for part in [shadow, ribbon, runner] {
            part.fillColor = nil
            part.lineJoin = .round
            part.lineCap = .round
            layer.addSublayer(part)
        }
        shadow.strokeColor = UIColor.black.withAlphaComponent(0.40).cgColor
        ribbon.strokeColor = color.cgColor
        runner.strokeColor = UIColor.white.cgColor
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard drawnSize != bounds.size, bounds.width > 10, bounds.height > 10 else { return }
        drawnSize = bounds.size
        let shape = RaceTrackShape(track: track, in: bounds.insetBy(dx: weight * 1.4, dy: weight * 1.4), tilt: 0.62, shear: 0.22, lift: 1.4)
        for part in [shadow, ribbon, runner] { part.path = shape.path; part.frame = bounds }
        ribbon.lineWidth = weight
        runner.lineWidth = weight
        shadow.lineWidth = weight * 2.2
        shadow.position.y += weight * 0.5
        if running { run() }
    }

    func trace() {
        let head = CABasicAnimation(keyPath: "strokeEnd")
        head.fromValue = 0
        head.toValue = 1
        head.duration = 1.5
        head.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.2, 1)
        ribbon.add(head, forKey: "trace")
        running = true
        if drawnSize != .zero { run() }
    }

    private func run() {
        guard let path = runner.path else { return }
        let length = Self.length(of: path)
        guard length > 1 else { return }
        runner.isHidden = false
        runner.lineDashPattern = [NSNumber(value: length * 0.09), NSNumber(value: length * 0.91)]
        let lap = CABasicAnimation(keyPath: "lineDashPhase")
        lap.fromValue = 0
        lap.toValue = -length
        lap.duration = 1.7
        lap.repeatCount = .infinity
        runner.add(lap, forKey: "lap")
    }

    static func length(of path: CGPath) -> Double {
        var total = 0.0, first = CGPoint.zero, last = CGPoint.zero
        func walk(_ next: CGPoint) {
            total += hypot(next.x - last.x, next.y - last.y)
            last = next
        }
        path.applyWithBlock { step in
            let points = step.pointee.points
            switch step.pointee.type {
            case .moveToPoint:
                first = points[0]
                last = first
            case .addLineToPoint: walk(points[0])
            case .addQuadCurveToPoint: walk(points[1])
            case .addCurveToPoint:
                let from = last, a = points[0], b = points[1], to = points[2]
                for part in 1...12 {
                    let t = CGFloat(part) / 12, u = 1 - t
                    let w0 = u * u * u, w1 = 3 * u * u * t, w2 = 3 * u * t * t, w3 = t * t * t
                    walk(CGPoint(x: w0 * from.x + w1 * a.x + w2 * b.x + w3 * to.x, y: w0 * from.y + w1 * a.y + w2 * b.y + w3 * to.y))
                }
            case .closeSubpath: walk(first)
            @unknown default: break
            }
        }
        return total
    }
}

@MainActor final class RaceEventCard: UIButton {
    let track: RaceTrack
    private let photo = UIImageView()
    private let sky = CAGradientLayer()
    private let foot = CAGradientLayer()
    private let ring = CAShapeLayer()
    private let name: UILabel
    private let detail: UILabel
    private let best: UILabel
    private let stars: RaceStars
    private let map: RaceTrackLine
    private let lock = RaceUI.symbol("lock")
    private let veil = UIView()
    private let clip = UIView()
    private var locked = false

    init(_ track: RaceTrack, action: @escaping () -> Void) {
        self.track = track
        name = RaceUI.label(L10n.text(track.name), .heading)
        detail = RaceUI.label(L10n.text(track.subtitle), .caption, color: RaceUI.secondary)
        best = RaceUI.number("", size: 14 * RaceUI.scale, weight: .bold)
        stars = RaceStars(0, id: "event.stars.\(track.id)")
        map = RaceTrackLine(track)
        super.init(frame: .zero)
        photo.image = RaceCircuitArt.photo(track)
        photo.contentMode = .scaleAspectFill
        clip.clipsToBounds = true
        clip.layer.cornerCurve = .continuous
        sky.colors = RaceCircuitArt.tones(track.theme).map(\.cgColor)
        foot.colors = [0.62, 0.06, 0.50, 0.92].map { RaceUI.background.withAlphaComponent($0).cgColor }
        foot.locations = [0, 0.40, 0.68, 1]
        veil.backgroundColor = RaceUI.background.withAlphaComponent(0.62)
        clip.layer.addSublayer(sky)
        clip.addSubview(photo)
        clip.layer.addSublayer(foot)
        clip.addSubview(veil)
        ring.fillColor = nil
        ring.strokeColor = RaceUI.accent.cgColor
        ring.lineWidth = 3
        best.textAlignment = .right
        for view in [clip, map, name, detail, best, stars, lock] { view.isUserInteractionEnabled = false; addSubview(view) }
        layer.addSublayer(ring)
        RaceUI.shade(self, opacity: 0.35, radius: 14, y: 8)
        RaceUI.shade(stars, opacity: 0.85, radius: 4, y: 1)
        accessibilityIdentifier = "event.track.\(track.id)"
        accessibilityLabel = L10n.text(track.name)
        addAction(UIAction { _ in action() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func refresh(career: RaceCareer, mode: RaceMode, selected: Bool) {
        locked = !career.isUnlocked(trackID: track.id)
        let earned = career.stars(trackID: track.id, mode: mode)
        stars.set(earned, popping: false)
        stars.isHidden = locked
        lock.isHidden = !locked
        veil.isHidden = !locked
        map.alpha = locked ? 0.45 : 0.95
        let record = career.currentBest(trackID: track.id, mode: mode)
        best.text = locked ? "" : record.map { mode.usesFinishTime ? RaceUI.time($0.bestTime) : RaceUI.grouped($0.bestScore) } ?? ""
        detail.text = locked ? Self.need(track, career) : String(format: "%.1f km · ", track.length / 1000) + L10n.text(track.subtitle)
        detail.textColor = locked ? RaceUI.gold : RaceUI.secondary
        ring.isHidden = !selected
        accessibilityValue = locked ? L10n.text("Locked") : selected ? L10n.text("Selected") : nil
        accessibilityHint = [L10n.text("%ld of %ld stars", earned, 3), best.text ?? ""].joined(separator: ", ")
        accessibilityTraits = selected ? [.button, .selected] : .button
        setNeedsLayout()
    }

    private static func need(_ track: RaceTrack, _ career: RaceCareer) -> String {
        let missing = track.unlockStars - career.totalStars
        return missing == 1 ? L10n.text("1 more star to unlock") : L10n.text("%ld more stars to unlock", missing)
    }

    override var isHighlighted: Bool {
        didSet { RaceUI.animate(0.2) { self.transform = self.isHighlighted && !UIAccessibility.isReduceMotionEnabled ? CGAffineTransform(scaleX: 0.975, y: 0.975) : .identity } }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let s = RaceUI.scale, w = bounds.width, h = bounds.height, pad = 14 * s
        clip.frame = bounds
        clip.layer.cornerRadius = 20
        photo.frame = bounds
        veil.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sky.frame = bounds
        foot.frame = bounds
        ring.path = UIBezierPath(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5), cornerRadius: 18.5).cgPath
        CATransaction.commit()
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 20).cgPath
        let titleLine = ceil(name.font.lineHeight), small = ceil(detail.font.lineHeight)
        detail.frame = CGRect(x: pad, y: h - pad - small, width: w - pad * 2, height: small)
        let bestWidth = (best.text ?? "").isEmpty ? 0 : ceil(best.intrinsicContentSize.width) + 2
        name.frame = CGRect(x: pad, y: detail.frame.minY - titleLine - 1, width: w - pad * 2 - bestWidth - 6, height: titleLine)
        best.frame = CGRect(x: w - pad - bestWidth, y: name.frame.minY, width: bestWidth, height: titleLine)
        stars.frame = CGRect(x: pad - 1, y: pad, width: 58 * s, height: 18 * s)
        lock.frame = CGRect(x: pad, y: pad, width: 18 * s, height: 18 * s)
        let line = CGSize(width: w * 0.36, height: h * 0.36)
        map.weight = max(2, 2.4 * s)
        map.frame = CGRect(x: w - pad * 0.6 - line.width, y: pad * 0.6, width: line.width, height: line.height)
    }
}

@MainActor final class RaceEventScreen: RaceScreenView {
    private var cards = [RaceEventCard]()
    private var strip: RaceStrip?
    private var pad: UIView?
    private var summary: UILabel?
    private var mission: UILabel?
    private var elite: RaceButton?
    private var goals = UIView()
    private var start: RaceButton?

    override func build() {
        let rect = stage
        header(L10n.text("Events")) { [weak game] in game?.navigate(.home) }
        let walletX = wallet(endingAt: rect.maxX)
        let eliteWidth = min(195 * s, walletX - rect.minX - 58 - rect.width * 0.36 - 14 * s)
        elite = put(RaceButton("", icon: "gauge", face: .strong, id: "event.elite") { [weak self] in
            guard let self, self.game.canRaceElite else { return }
            self.game.playClick()
            self.game.eliteSelected.toggle()
            self.refresh()
        }, CGRect(x: walletX - eliteWidth - 14 * s, y: rect.minY, width: eliteWidth, height: 44))
        let tabY = rect.minY + 44 + 12 * s, tabHeight = max(38, 40 * s)
        let tabs = RaceTabs(RaceMode.allCases.map { L10n.text($0.title) }, selected: game.selectedMode.rawValue, id: "event.mode") { [weak self] in self?.choose(mode: $0) }
        let tabWidth = min(rect.width * 0.62, tabs.fittingWidth * 1.1)
        put(tabs, CGRect(x: rect.minX, y: tabY, width: tabWidth, height: tabHeight))
        let info = CGRect(x: rect.minX + tabWidth + 12 * s, y: tabY, width: rect.width - tabWidth - 12 * s, height: tabHeight / 2)
        mission = text("", .strong, info, color: RaceUI.gold, align: .right, id: "event.mission")
        summary = text("", .caption, info.offsetBy(dx: 0, dy: info.height), color: RaceUI.secondary, align: .right)
        let footHeight = max(54, 60 * s)
        let footY = rect.maxY - footHeight
        let stripY = tabY + tabHeight + 14 * s
        let stripHeight = footY - 16 * s - stripY
        let scroller = strip("event.tracks", y: stripY, height: stripHeight)
        strip = scroller
        let cardWidth = min(rect.width * 0.44, stripHeight * 1.34), gap = 14 * s
        for track in RaceTrack.catalog {
            let card = RaceEventCard(track) { [weak self] in self?.choose(track: track) }
            card.frame = CGRect(x: CGFloat(track.id) * (cardWidth + gap), y: 0, width: cardWidth, height: scroller.frame.height).integral
            scroller.addSubview(card)
            cards.append(card)
        }
        scroller.contentSize = CGSize(width: CGFloat(cards.count) * (cardWidth + gap) - gap, height: scroller.frame.height)
        buildPad(CGRect(x: rect.minX, y: stripY, width: rect.width, height: stripHeight))

        let startWidth = min(230 * s, rect.width * 0.30)
        start = put(RaceButton("", icon: "flag", kind: .primary, id: "event.start") { [weak game] in game?.requestRaceStart() },
                    CGRect(x: rect.maxX - startWidth, y: footY, width: startWidth, height: footHeight))
        let guide = put(RaceButton("", icon: "circle-question-mark", kind: .round, id: "event.guide") { [weak game] in game?.showDrivingGuide(startsRace: false) },
                        CGRect(x: rect.maxX - startWidth - 14 * s - 48, y: footY + (footHeight - 48) / 2, width: 48, height: 48))
        guide.accessibilityLabel = L10n.text("Driving guide")
        put(goals, CGRect(x: rect.minX, y: footY, width: guide.frame.minX - rect.minX - 16 * s, height: footHeight))
        goals.isAccessibilityElement = true
        goals.accessibilityTraits = .staticText
        goals.accessibilityIdentifier = "event.objectives"
        refresh()
        center(animated: false)
    }

    private func buildPad(_ frame: CGRect) {
        let card = UIView()
        card.layer.cornerRadius = 20
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true
        put(card, frame)
        let photo = UIImageView(image: RaceCircuitArt.photo(RaceTrack.arena))
        photo.contentMode = .scaleAspectFill
        photo.clipsToBounds = true
        let sky = CAGradientLayer()
        sky.colors = RaceCircuitArt.tones(.desert).map(\.cgColor)
        sky.frame = card.bounds
        card.layer.addSublayer(sky)
        let room = card.bounds.size, shape = photo.image?.size ?? room
        let tall = max(room.height, room.width * shape.height / shape.width)
        photo.frame = CGRect(x: 0, y: min(0, max(room.height - tall, room.height / 2 - tall * 0.65)), width: room.width, height: tall)
        card.addSubview(photo)
        let foot = CAGradientLayer()
        foot.startPoint = CGPoint(x: 0, y: 0.5)
        foot.endPoint = CGPoint(x: 1, y: 0.5)
        foot.colors = [0.92, 0.66, 0].map { RaceUI.background.withAlphaComponent($0).cgColor }
        foot.locations = [0, 0.34, 0.70]
        foot.frame = card.bounds
        card.layer.addSublayer(foot)
        let inset = 24 * s, middle = card.bounds.midY
        text(L10n.text("Drift pad"), .display, CGRect(x: inset, y: middle - line(.display) - 2, width: card.bounds.width * 0.6, height: line(.display)), in: card)
        text(L10n.text("Hold DRIFT and steer to start a slide."), .body, CGRect(x: inset, y: middle + 4, width: card.bounds.width * 0.6, height: line(.body)), color: RaceUI.secondary, in: card)
        pad = card
    }

    private func choose(mode index: Int) {
        guard let mode = RaceMode(rawValue: index) else { return }
        game.playClick()
        game.selectedMode = mode
        refresh()
    }

    private func choose(track: RaceTrack) {
        guard game.career.isUnlocked(trackID: track.id) else {
            let missing = track.unlockStars - game.career.totalStars, name = L10n.text(track.name)
            game.toast(missing == 1 ? L10n.text("Earn 1 more star to unlock %@", name) : L10n.text("Earn %ld more stars to unlock %@", missing, name))
            return
        }
        guard track.id != game.selectedTrack else { return }
        game.playClick()
        game.selectedTrack = track.id
        refresh()
        center(animated: true)
    }

    private func center(animated: Bool) {
        guard let strip, let card = cards.first(where: { $0.track.id == game.selectedTrack }) else { return }
        strip.reveal(card.frame, animated: animated && !(game.world?.reduceMotion ?? true))
    }

    private func refresh() {
        let mode = game.selectedMode, free = mode == .free
        strip?.isHidden = free
        pad?.isHidden = !free
        cards.forEach { $0.refresh(career: game.career, mode: mode, selected: $0.track.id == game.selectedTrack) }
        let selected = game.canRaceElite && game.eliteSelected
        elite?.isHidden = mode != .circuit
        elite?.isEnabled = game.canRaceElite
        elite?.isSelected = selected
        elite?.tone = selected ? RaceUI.gold : nil
        elite?.setTitle(selected ? L10n.text("Elite on · Wins %ld", game.career.eliteWins(trackID: game.selectedTrack))
            : L10n.text(game.canRaceElite ? "Elite rematch" : "Win to unlock Elite"))
        mission?.text = game.selectedMission?.offer
        mission?.isHidden = free
        switch mode {
        case .circuit: summary?.text = L10n.text("2 laps · 3 rivals · Win +%ld", RaceResult.victoryBonus(elite: selected))
        case .drift: summary?.text = L10n.text("90s · Chain drifts for a multiplier")
        case .checkpoint: summary?.text = L10n.text("1 lap · Pass gates to gain time")
        case .free: summary?.text = L10n.text("No timer, no rivals, no damage.")
        }
        if let mission { summary?.center.y = mission.frame.maxY + (free ? 0 : mission.frame.height / 2) }
        start?.setTitle(L10n.text(free ? "Start driving" : "Start race"))
        fillGoals(mode)
    }

    private func fillGoals(_ mode: RaceMode) {
        goals.subviews.forEach { $0.removeFromSuperview() }
        let height = goals.bounds.height, half = height / 2
        guard mode != .free else {
            text(L10n.text("Practice as long as you like. Pause to leave."), .body, CGRect(x: 0, y: 0, width: goals.bounds.width, height: height), color: RaceUI.secondary, in: goals)
            goals.accessibilityLabel = L10n.text("Practice as long as you like. Pause to leave.")
            return
        }
        let earned = game.career.stars(trackID: game.selectedTrack, mode: mode)
        let lines = (0..<3).map { RaceMilestone.objective(trackID: game.selectedTrack, mode: mode, star: $0) }
        var x: CGFloat = 0
        let font = RaceUI.font(.caption), extra = 22 * s + 14 * s
        func measure(_ labels: [String]) -> ([CGFloat], CGFloat) {
            let widths = labels.map { ceil(($0 as NSString).size(withAttributes: [.font: font]).width) + 2 }
            return (widths, min(1, (goals.bounds.width - extra * 3) / max(1, widths.reduce(0, +))))
        }
        var labels = lines
        var (widths, fit) = measure(labels)
        if fit < 0.92, mode == .drift {
            labels = RaceObjectives.driftThresholds(trackID: game.selectedTrack).map { L10n.text("%@ points", RaceUI.grouped($0)) }
            (widths, fit) = measure(labels)
        }
        for (index, line) in labels.enumerated() {
            let star = RaceStars(index < earned ? 1 : 0, count: 1)
            put(star, CGRect(x: x, y: half - 22 * s, width: 17 * s, height: 17 * s), in: goals)
            let label = text(line, .caption, CGRect(x: x + 22 * s, y: half - 24 * s, width: widths[index] * fit + 1, height: 21 * s),
                             color: index < earned ? .white : RaceUI.secondary, in: goals)
            if fit < 1 { label.font = font.withSize(font.pointSize * fit * 0.98) }
            x += widths[index] * fit + extra
        }
        let record = game.career.currentBest(trackID: game.selectedTrack, mode: mode)
        let result = record.map { mode.usesFinishTime ? L10n.text("BEST  %@", RaceUI.time($0.bestTime)) : L10n.text("BEST  %@", RaceUI.grouped($0.bestScore)) }
            ?? L10n.text("Set your first record")
        let bonus = earned < 3 ? "  ·  " + L10n.text("Mission or win · +75 per new star") : ""
        let foot = text(result + bonus, .caption, CGRect(x: 0, y: half + 3 * s, width: goals.bounds.width, height: 21 * s), color: RaceUI.tertiary, in: goals)
        foot.accessibilityIdentifier = "event.best"
        goals.accessibilityLabel = (lines + [result + bonus]).joined(separator: ", ")
    }
}

@MainActor final class RaceTitleCard: UIControl {
    private let veil = UIView()
    private let shade = CAGradientLayer()
    private let map: RaceTrackLine
    private let content = UIView()
    private let hint: UILabel

    init(layout: RaceLayout, track: RaceTrack, mode: RaceMode, stars: Int, mission: RaceMission?, elite: Bool, lesson: Bool = false, guided: Bool = false, onTap: @escaping () -> Void) {
        map = RaceTrackLine(track, color: RaceUI.accent)
        hint = RaceUI.label(L10n.text("Loading the circuit"), .caption, color: RaceUI.secondary)
        super.init(frame: layout.bounds)
        accessibilityIdentifier = "race.title"
        isAccessibilityElement = true
        accessibilityTraits = .button
        let free = mode == .free
        let name = L10n.text(track.name)
        let facts: [String]
        switch mode {
        case .circuit: facts = [L10n.text(elite ? "Elite rematch" : mode.title), L10n.text("%ld laps", RaceSimulation.lapCount), L10n.text("%ld cars", track.rivals.count + 1)]
        case .drift: facts = lesson ? [L10n.text("Drift lesson"), L10n.text(guided ? "Guided practice" : "Three-star demo")]
            : [L10n.text(mode.title), L10n.text("%ld seconds", Int(RaceSimulation.driftDuration))]
        case .checkpoint: facts = [L10n.text(mode.title), L10n.text("%ld gates", RaceSimulation.checkpointCount)]
        case .free: facts = [L10n.text(mode.title)]
        }
        veil.backgroundColor = RaceUI.background
        veil.frame = bounds
        shade.colors = [0, 0.50, 0.92].map { RaceUI.background.withAlphaComponent($0).cgColor }
        shade.locations = [0, 0.55, 1]
        shade.frame = CGRect(x: 0, y: bounds.height * 0.40, width: bounds.width, height: bounds.height * 0.60)
        addSubview(veil)
        layer.addSublayer(shade)
        content.frame = bounds
        for view in [veil, content] { view.isUserInteractionEnabled = false }
        addSubview(content)
        let s = layout.scale, rect = layout.stageRect
        let title = RaceUI.label(name, .display)
        title.font = L10n.isChinese ? .systemFont(ofSize: 46 * s, weight: .black) : .systemFont(ofSize: 50 * s, weight: .black, width: .condensed)
        let line = ceil(title.font.lineHeight), body = ceil(RaceUI.font(.heading).lineHeight)
        let bottom = rect.maxY - 4
        let goal = RaceUI.label(lesson ? L10n.text(guided ? "Press the lit buttons to continue." : "Tap Follow to pause at key moves and press the lit buttons.")
            : free ? L10n.text("Drive any way you like") : stars >= 3 ? L10n.text("All three stars earned. Beat your best.") : L10n.text("Next star: %@", RaceMilestone.objective(trackID: track.id, mode: mode, star: stars)), .body, color: RaceUI.secondary)
        let small = ceil(goal.font.lineHeight)
        goal.frame = CGRect(x: rect.minX, y: bottom - small, width: rect.width * 0.6, height: small)
        let info = RaceUI.label(facts.joined(separator: "  ·  "), .heading)
        var infoBottom = goal.frame.minY
        if let mission {
            let target = RaceUI.label(mission.offer, .strong, color: RaceUI.gold)
            target.frame = CGRect(x: rect.minX, y: infoBottom - small - 3 * s, width: rect.width * 0.60, height: small)
            content.addSubview(target)
            infoBottom = target.frame.minY
        }
        accessibilityLabel = ([name] + facts + [mission?.offer, goal.text].compactMap { $0 }).joined(separator: ", ")
        info.frame = CGRect(x: rect.minX, y: infoBottom - body - 5 * s, width: rect.width * 0.62, height: body)
        title.frame = CGRect(x: rect.minX, y: info.frame.minY - line - 2, width: rect.width * 0.62, height: line)
        hint.textAlignment = .right
        hint.frame = CGRect(x: rect.maxX - rect.width * 0.3, y: bottom - small, width: rect.width * 0.3, height: small)
        let side = min(rect.height * 0.62, rect.width * 0.32)
        map.weight = 5 * s
        map.frame = CGRect(x: rect.maxX - side * 1.25, y: rect.midY - side * 0.62, width: side * 1.25, height: side)
        for view in [map, title, info, goal, hint] { content.addSubview(view) }
        map.trace()
        addAction(UIAction { _ in onTap() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func open(reduceMotion: Bool, skippable: Bool) {
        hint.text = skippable ? L10n.text("Tap to skip") : ""
        RaceUI.animate(0.55, delay: 0.06, reduced: reduceMotion) {
            self.veil.alpha = 0
            self.map.alpha = 0
        }
    }

    func leave(reduceMotion: Bool) {
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        RaceUI.animate(0.30, reduced: reduceMotion) {
            self.alpha = 0
            if !reduceMotion { self.content.transform = CGAffineTransform(translationX: -46, y: 0) }
        } completion: { self.removeFromSuperview() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shade.frame = CGRect(x: 0, y: bounds.height * 0.40, width: bounds.width, height: bounds.height * 0.60)
        CATransaction.commit()
        layer.insertSublayer(shade, above: veil.layer)
    }
}

@MainActor final class RaceFinishCard: UIView {
    private let title: UILabel
    private let detail: UILabel
    private let shade = CAGradientLayer()

    init(layout: RaceLayout, title heading: String, detail line: String, won: Bool) {
        title = RaceUI.label(heading, .display, color: won ? RaceUI.gold : .white)
        detail = RaceUI.number(line, size: 26 * layout.scale, weight: .bold)
        super.init(frame: layout.bounds)
        isUserInteractionEnabled = false
        shade.colors = [0, 0.46, 0.88].map { RaceUI.background.withAlphaComponent($0).cgColor }
        shade.locations = [0, 0.55, 1]
        shade.frame = CGRect(x: 0, y: bounds.height * 0.52, width: bounds.width, height: bounds.height * 0.48)
        layer.addSublayer(shade)
        let s = layout.scale, rect = layout.stageRect
        title.font = L10n.isChinese ? .systemFont(ofSize: 58 * s, weight: .black) : .systemFont(ofSize: 62 * s, weight: .black, width: .condensed)
        let low = ceil(detail.font.lineHeight), high = ceil(title.font.lineHeight)
        detail.frame = CGRect(x: rect.minX + 2, y: rect.maxY - low, width: rect.width * 0.6, height: low)
        title.frame = CGRect(x: rect.minX, y: detail.frame.minY - high, width: rect.width * 0.8, height: high)
        for label in [title, detail] { addSubview(label) }
        UIAccessibility.post(notification: .announcement, argument: heading + ", " + line)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func arrive(reduceMotion: Bool) {
        alpha = 0
        if !reduceMotion {
            title.transform = CGAffineTransform(translationX: 90, y: 0)
            detail.transform = CGAffineTransform(translationX: 130, y: 0)
        }
        RaceUI.animate(0.55, reduced: reduceMotion) {
            self.alpha = 1
            self.title.transform = .identity
            self.detail.transform = .identity
        }
    }
}
