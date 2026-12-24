import UIKit

@MainActor final class RacePauseScreen: RaceScreenView {
    override var backdrop: RaceBackdrop.Look { .paused }

    override func build() {
        guard let race = game.race else { return }
        let rect = stage
        let width = min(340 * s, rect.width * 0.46)
        let row = max(48, 52 * s), gap = 10 * s
        let titleLine = line(.display), small = line(.body)
        let free = race.mode == .free
        let block = titleLine + small + 24 * s + row * 1.12 + (row + gap) * 2
        let top = rect.minY + max(0, (rect.height - block) / 2)
        text(L10n.text("PAUSED"), .display, CGRect(x: rect.minX, y: top, width: width, height: titleLine)).accessibilityTraits = .header
        text("\(L10n.text(race.track.name)) · \(L10n.text(race.mode.title))", .body, CGRect(x: rect.minX, y: top + titleLine + 2, width: width, height: small), color: RaceUI.secondary)
        var y = top + titleLine + small + 24 * s
        put(RaceButton(L10n.text("Resume"), icon: "play", kind: .primary, id: "pause.resume") { [weak game] in game?.resumeRace() },
            CGRect(x: rect.minX, y: y, width: width, height: row * 1.12))
        y += row * 1.12 + gap
        let half = (width - gap) / 2
        let items: [(String, String, String, () -> Void)] = [
            ("Restart", "rotate-cw", "pause.restart", { [weak game] in game?.queueRaceStart() }),
            (free ? "Back on track" : race.mode == .circuit ? "Reset car (+5s)" : "Reset car (−5s)", "undo-2", "pause.reset", { [weak game] in game?.resetFromPause() }),
            ("Settings", "settings", "pause.settings", { [weak game] in game?.openSettings() }),
            ("Leave race", "x", "pause.leave", { [weak game] in game?.confirmLeave() })
        ]
        RaceButton.level(items.enumerated().map { index, item in
            put(RaceButton(L10n.text(item.0), icon: item.1, face: .caption, id: item.2, action: item.3),
                CGRect(x: rect.minX + CGFloat(index % 2) * (half + gap), y: y + CGFloat(index / 2) * (row + gap), width: half, height: row))
        })
        guard !free else { return }
        status(race, CGRect(x: rect.maxX - rect.width * 0.38, y: top, width: rect.width * 0.38, height: block))
    }

    private func status(_ race: RaceSimulation, _ frame: CGRect) {
        let big = 58 * s
        let main: String
        let unit: String
        var facts = [(String, String)]()
        switch race.mode {
        case .circuit:
            main = "\(race.ranking)"
            unit = "/\(race.opponents.count + 1)"
            facts = [("Lap", "\(race.lap)/\(RaceSimulation.lapCount)"), ("Time", RaceUI.time(race.elapsed))]
        case .drift:
            main = RaceUI.grouped(Int(race.driftScore))
            unit = ""
            facts = [("Time left", RaceUI.time(race.remaining))]
        default:
            main = "\(race.checkpointsPassed)"
            unit = "/\(RaceSimulation.checkpointCount)"
            facts = [("Time left", RaceUI.time(race.checkpointTimeRemaining)), ("Blue lanes", "\(race.precisionGates)")]
        }
        facts.append(("Coins", "\(race.coinsCollected)"))
        let number = RaceUI.number(main, size: big, weight: .black)
        let width = min(frame.width, ceil(number.intrinsicContentSize.width) + 2)
        put(number, CGRect(x: frame.minX, y: frame.minY - 6 * s, width: width, height: big * 1.1))
        let tail = RaceUI.number(unit, size: 24 * s, color: RaceUI.secondary, weight: .bold)
        put(tail, CGRect(x: frame.minX + width + 3 * s, y: frame.minY + big * 0.40, width: 60 * s, height: 30 * s))
        var y = frame.minY + big * 1.1 + 8 * s
        for fact in facts {
            let height = line(.body) + 8 * s
            text(L10n.text(fact.0), .body, CGRect(x: frame.minX, y: y, width: frame.width * 0.5, height: height), color: RaceUI.secondary)
            let value = RaceUI.number(fact.1, size: 18 * s, weight: .bold)
            put(value, CGRect(x: frame.minX + frame.width * 0.5, y: y, width: frame.width * 0.5, height: height))
            y += height
        }
        y += 10 * s
        let earned = game.career.stars(trackID: race.track.id, mode: race.mode)
        for index in 0..<3 {
            let height = line(.caption) + 7 * s
            put(RaceStars(index < earned ? 1 : 0, count: 1), CGRect(x: frame.minX, y: y + height / 2 - 8 * s, width: 16 * s, height: 16 * s))
            text(RaceMilestone.objective(trackID: race.track.id, mode: race.mode, star: index), .caption,
                 CGRect(x: frame.minX + 24 * s, y: y, width: frame.width - 24 * s, height: height), color: RaceUI.secondary)
            y += height
        }
    }
}

@MainActor final class RaceWreckScreen: RaceScreenView {
    override var backdrop: RaceBackdrop.Look { .paused }

    override func build() {
        guard let race = game.race else { return }
        let rect = stage
        let width = min(400 * s, rect.width * 0.56)
        let row = max(48, 54 * s), gap = 10 * s
        let titleLine = line(.display), small = line(.body)
        let block = titleLine + small * 2 + 26 * s + row * 2 + gap
        let top = rect.minY + (rect.height - block) / 2
        let title = text(L10n.text("Car wrecked"), .display, CGRect(x: rect.minX, y: top, width: width, height: titleLine), id: "wreck.title")
        title.accessibilityTraits = .header
        text(L10n.text(race.hasRecovered ? "Recovery already used in this race." : race.mode == .drift ? "Repair once and carry on from here, five seconds less on the clock." : "Repair once and carry on from here, five seconds down."), .body,
             CGRect(x: rect.minX, y: top + titleLine + 4, width: width, height: small * 2), color: RaceUI.secondary, lines: 2)
        let y = top + titleLine + small * 2 + 26 * s
        let affordable = game.career.save.coins >= race.recoverCost
        let ready = !race.hasRecovered && affordable
        let recover = RaceButton(L10n.text("Recover · %ld coins", race.recoverCost), icon: "wrench", kind: ready ? .primary : .secondary, id: "wreck.recover") { [weak game] in game?.recoverFromWreck() }
        if !race.hasRecovered, !affordable { recover.tone = RaceUI.gold }
        recover.isEnabled = !race.hasRecovered
        put(recover, CGRect(x: rect.minX, y: y, width: width, height: row))
        let half = (width - gap) / 2
        put(RaceButton(L10n.text("Restart"), icon: "rotate-cw", kind: ready ? .secondary : .primary, face: .strong, id: "wreck.restart") { [weak game] in game?.queueRaceStart() },
            CGRect(x: rect.minX, y: y + row + gap, width: half, height: row))
        put(RaceButton(L10n.text("Back to garage"), icon: "car", id: "wreck.home") { [weak game] in game?.leaveRace(destination: .garage) },
            CGRect(x: rect.minX + half + gap, y: y + row + gap, width: half, height: row))
        wallet(endingAt: rect.maxX, stars: false)
    }
}

@MainActor final class RaceResultScreen: RaceScreenView {
    override var backdrop: RaceBackdrop.Look { .result }
    private var steps = [(delay: Double, run: (Bool) -> Void)]()
    private var cursor = 0
    private var clock: Timer?
    private var counter: (label: UILabel, target: Int, format: (Int) -> String)?
    private var counting: CADisplayLink?
    private var countStarted = 0.0
    private(set) var complete = false

    static func earnings(_ result: RaceResult, paid: Int) -> [(title: String, coins: Int)] {
        guard paid > 0 else { return [] }
        let road = min(300, max(0, result.coinsCollected)), skills = result.skillCoins
        return [("Coins on the road", road), ("Driving skills", skills), ("Event reward", paid - road - skills)].filter { $0.1 > 0 }
    }

    override func build() {
        guard let race = game.race, let result = race.result else { return }
        let rect = stage
        let tap = UITapGestureRecognizer(target: self, action: #selector(finishReveal))
        tap.cancelsTouchesInView = false
        let catcher = put(UIView(), bounds)
        catcher.addGestureRecognizer(tap)
        let earned = RaceObjectives.stars(for: result)
        let expired = result.mode == .checkpoint && race.checkpointTimeRemaining <= 0
        let below = result.mode != .circuit && earned == 0
        let late = result.mode == .circuit && !result.completed
        let status = expired || late ? "Out of time" : below ? "Below the standard" : game.didSetRecord && game.hadRecord ? "New personal best"
            : result.mode == .circuit && result.position == 1 ? "Victory" : result.completed ? "Finished" : "Race over"
        let tone = below || expired || late ? RaceUI.gold : .white
        let footHeight = max(50, 56 * s)
        let footY = rect.maxY - footHeight
        let right = rect.width * 0.45, x = rect.maxX - right
        let headLine = line(.title)
        let head = text(L10n.text(status), .title, CGRect(x: rect.minX, y: rect.minY, width: rect.width - right - 24 * s, height: headLine), color: tone, id: "result.status")
        head.accessibilityTraits = .header
        text("\(L10n.text(RaceTrack.with(id: result.trackID).name)) · \(L10n.text(result.mode.title))", .caption,
             CGRect(x: rect.minX, y: rect.minY + headLine, width: rect.width - right - 24 * s, height: line(.caption)), color: RaceUI.secondary)

        let main: String, unit: String, spoken: String
        switch result.mode {
        case .circuit:
            main = "\(result.position)"
            unit = "/\(race.opponents.count + 1)"
            spoken = L10n.text("Position %ld of %ld", result.position, race.opponents.count + 1)
        case .checkpoint:
            main = result.completed ? RaceUI.time(result.time) : "\(result.checkpoint?.passed ?? 0)"
            unit = result.completed ? "" : "/\(RaceSimulation.checkpointCount)"
            spoken = result.completed ? main : L10n.text("GATES %ld / %ld", result.checkpoint?.passed ?? 0, RaceSimulation.checkpointCount)
        case .drift, .free:
            main = RaceUI.grouped(result.driftScore)
            unit = ""
            spoken = L10n.text("DRIFT %ld", result.driftScore)
        }

        var rows = [(String, String)]()
        if !(result.mode == .checkpoint && result.completed) { rows.append(("Time", RaceUI.time(result.time))) }
        if result.mode == .checkpoint {
            if result.completed { rows.append(("Gates", "\(result.checkpoint?.passed ?? 0)/\(RaceSimulation.checkpointCount)")) }
            rows.append(("Blue lanes", "\(result.checkpoint?.precision ?? 0)"))
        }
        if result.mode == .circuit, result.driftScore > 0 { rows.append(("Drift points", RaceUI.grouped(result.driftScore))) }
        let skills = result.skills.filter { $0.value > 0 }.sorted { $0.key.coins * $0.value > $1.key.coins * $1.value }
        rows += Self.earnings(result, paid: game.reward).map { ($0.title, "+\($0.coins)") }

        let room = footY - 14 * s - rect.minY
        let heroSize = min((result.mode == .circuit ? 78 : 60) * s, room * 0.26)
        let heroHeight = heroSize * 1.06, noteLine = line(.body), rewardHeight = 40 * s, ticketHeight = max(44, 46 * s) + 6 * s
        let fixed = heroHeight + noteLine + 28 * s + rewardHeight
        let rowHeight = min(line(.body) + 9 * s, (room - fixed) / CGFloat(rows.count))
        let block = fixed + rowHeight * CGFloat(rows.count)
        let top = rect.minY + max(0, (room - block - ticketHeight) / 2)
        let hero = RaceUI.number(main, size: heroSize, weight: .black)
        hero.accessibilityIdentifier = result.mode == .checkpoint && result.completed ? "result.time" : "result.hero"
        hero.accessibilityLabel = spoken
        let starSize = min(34 * s, right * 0.12)
        let heroWidth = min(right - starSize * 3.4 - 12 * s, ceil(hero.intrinsicContentSize.width) + 4)
        put(hero, CGRect(x: x - 2, y: top, width: heroWidth, height: heroHeight))
        let tail = RaceUI.number(unit, size: heroSize * 0.40, color: RaceUI.secondary, weight: .bold)
        put(tail, CGRect(x: x + heroWidth + 2, y: top + heroSize * 0.50, width: 60 * s, height: heroSize * 0.48))
        let stars = RaceStars(0, id: "result.stars")
        put(stars, CGRect(x: rect.maxX - starSize * 3.16, y: top + (heroHeight - starSize) / 2, width: starSize * 3.2, height: starSize))
        let next = earned < 3 && result.mode != .free ? RaceMilestone.objective(trackID: result.trackID, mode: result.mode, star: earned) : ""
        let shortfall = RaceObjectives.shortfall(for: result).map {
            L10n.text(result.mode == .drift ? "NEED %ld MORE POINTS FOR ONE STAR" : "NEED %ld MORE GATES FOR ONE STAR", $0)
        }
        let note = text(shortfall ?? (next.isEmpty ? L10n.text("All three stars earned") : L10n.text("Next star: %@", next)), .body,
                        CGRect(x: x, y: top + heroHeight + 2 * s, width: right, height: noteLine), color: RaceUI.secondary, id: "result.shortfall")

        var y = note.frame.maxY + 12 * s
        var rowViews = [UIView]()
        for row in rows {
            let host = put(UIView(), CGRect(x: x, y: y, width: right, height: rowHeight))
            let value = RaceUI.number(row.1, size: 18 * s, weight: .bold)
            value.textAlignment = .right
            let valueWidth = min(right * 0.5, ceil(value.intrinsicContentSize.width) + 2)
            put(value, CGRect(x: right - valueWidth, y: 0, width: valueWidth, height: rowHeight), in: host)
            let name = text(L10n.text(row.0), .body, .zero, color: RaceUI.secondary, in: host)
            let nameWidth = min(right - valueWidth - 10 * s, ceil(name.intrinsicContentSize.width) + 2)
            name.frame = CGRect(x: 0, y: 0, width: nameWidth, height: rowHeight)
            if row.0 == "Driving skills" {
                let start = nameWidth + 14 * s, span = right - valueWidth - 12 * s - start
                var parts = skills.prefix(3).map { "\(L10n.text($0.key.title)) ×\($0.value)" }
                func fits() -> Bool { (parts.joined(separator: "   ") as NSString).size(withAttributes: [.font: RaceUI.font(.micro)]).width <= span }
                while !parts.isEmpty, !fits() { parts.removeLast() }
                if !parts.isEmpty {
                    text(parts.joined(separator: "   "), .micro, CGRect(x: start, y: 0, width: span, height: rowHeight), color: RaceUI.secondary, align: .right, in: host)
                }
            }
            rowViews.append(host)
            y += rowHeight
        }
        let rule = UIView()
        rule.backgroundColor = UIColor.white.withAlphaComponent(0.16)
        put(rule, CGRect(x: x, y: y + 5 * s, width: right, height: 1))
        let total = put(UIView(), CGRect(x: x, y: y + 8 * s, width: right, height: rewardHeight))
        text(L10n.text("Coins earned"), .heading, CGRect(x: 0, y: 0, width: right * 0.6, height: rewardHeight), in: total)
        let coins = RaceUI.number("0", size: 28 * s, color: RaceUI.gold, weight: .black)
        coins.textAlignment = .right
        coins.accessibilityIdentifier = "result.coins"
        put(coins, CGRect(x: right * 0.5, y: 0, width: right * 0.5, height: rewardHeight), in: total)
        let career = careerLine(below: total.frame.maxY + 6 * s, x: x, width: right, limit: footY - 8 * s)

        let foot = buildFoot(result, earned: earned, frame: CGRect(x: rect.minX, y: footY, width: rect.width, height: footHeight))
        let hidden: [UIView] = [hero, tail, note, rule, total] + rowViews + career + foot
        hidden.forEach { $0.alpha = 0 }
        let reduced = game.world?.reduceMotion ?? true
        func reveal(_ views: [UIView], slide: CGFloat) -> (Bool) -> Void {
            { quick in
                for view in views where view.alpha == 0 {
                    if !quick, !reduced { view.transform = CGAffineTransform(translationX: slide, y: 0) }
                    RaceUI.animate(quick ? 0.16 : 0.36, reduced: reduced) {
                        view.alpha = 1
                        view.transform = .identity
                    }
                }
            }
        }
        steps.append((0.16, { quick in
            if !quick, !reduced { hero.transform = CGAffineTransform(scaleX: 1.6, y: 1.6) }
            RaceUI.animate(quick ? 0.16 : 0.42, reduced: reduced) {
                hero.alpha = 1
                tail.alpha = 1
                hero.transform = .identity
            }
        }))
        for index in 0..<3 where index < earned {
            steps.append((index == 0 ? 0.42 : 0.26, { [weak self] quick in
                stars.set(index + 1, popping: !quick)
                if !quick { self?.game.playCue(.chime) }
            }))
        }
        steps.append((0.26, reveal([note], slide: 0)))
        for view in rowViews { steps.append((0.13, reveal([view], slide: 26))) }
        steps.append((0.20, { [weak self] quick in
            reveal([rule, total], slide: 0)(quick)
            guard let self else { return }
            self.counter = (coins, self.game.reward, { "+" + RaceUI.grouped($0) })
            self.count(quick: quick || reduced)
        }))
        steps.append((0.50, reveal(career, slide: 0)))
        steps.append((0.05, { quick in reveal(foot, slide: 0)(quick) }))
    }

    private func careerLine(below top: CGFloat, x: CGFloat, width: CGFloat, limit: CGFloat) -> [UIView] {
        let height = max(44, 46 * s)
        guard top + height <= limit, let ticket = RaceTicket.current(for: game.career) else { return [] }
        return [put(RaceTicketView(ticket) { [weak game] in game?.follow(ticket) }, CGRect(x: x, y: top, width: width, height: height))]
    }

    private func buildFoot(_ result: RaceResult, earned: Int, frame: CGRect) -> [UIView] {
        let gap = 10 * s, icon = frame.height
        let onward = earned >= 2 || game.didSetRecord && earned > 0
        let wide = (frame.width - icon - gap * 3) / 3
        let retry = RaceButton(L10n.text("Race Again"), icon: "rotate-cw", kind: onward ? .secondary : .primary, face: .strong, id: "result.retry") { [weak game] in game?.queueRaceStart() }
        let next = RaceButton(L10n.text("Next event"), icon: "chevrons-right", kind: onward ? .primary : .secondary, trailing: true, face: .strong, id: "result.next") { [weak game] in game?.goToNextEvent(after: result) }
        let home = RaceButton(L10n.text("Back to garage"), icon: "car", id: "result.home") { [weak game] in game?.leaveRace(destination: .garage) }
        weak var anchor: UIView?
        let share = RaceButton("", icon: "share", id: "result.share") { [weak game] in game?.shareResult(from: anchor) }
        anchor = share
        share.accessibilityLabel = L10n.text("Share Score")
        var x = frame.minX
        for (view, width) in [(onward ? next : retry, wide), (onward ? retry : next, wide), (home, wide), (share, icon)] {
            put(view, CGRect(x: x, y: frame.minY, width: width, height: frame.height))
            x += width + gap
        }
        RaceButton.level([retry, next, home])
        return [retry, next, home, share]
    }

    override func arrived() {
        guard !complete, !steps.isEmpty else { return }
        if window == nil || UIAccessibility.isVoiceOverRunning { finishReveal() } else { schedule() }
    }

    private func schedule() {
        guard cursor < steps.count else { complete = true; return }
        clock = Timer.scheduledTimer(withTimeInterval: steps[cursor].delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.cursor < self.steps.count else { return }
                let step = self.steps[self.cursor]
                self.cursor += 1
                step.run(false)
                self.schedule()
            }
        }
    }

    @objc func finishReveal() {
        guard !complete else { return }
        clock?.invalidate()
        while cursor < steps.count {
            steps[cursor].run(true)
            cursor += 1
        }
        count(quick: true)
        complete = true
    }

    private func count(quick: Bool) {
        guard let counter else { return }
        counting?.invalidate()
        counting = nil
        guard !quick, counter.target > 0 else {
            counter.label.text = counter.format(counter.target)
            return
        }
        countStarted = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(tickCount))
        link.add(to: .main, forMode: .common)
        counting = link
    }

    @objc private func tickCount() {
        guard let counter else { return }
        let share = min(1, (CACurrentMediaTime() - countStarted) / 0.75)
        counter.label.text = counter.format(Int(Double(counter.target) * (1 - pow(1 - share, 3))))
        if share >= 1 { counting?.invalidate(); counting = nil }
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        guard newWindow == nil else { return }
        clock?.invalidate()
        counting?.invalidate()
        counting = nil
    }
}
