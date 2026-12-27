import UIKit

@MainActor final class DriftLessonScreen: RaceScreenView {
    override var backdrop: RaceBackdrop.Look {
        guard game.race?.result != nil else { return .paused }
        var look = RaceBackdrop.Look.result
        look.left = 0.68
        return look
    }

    override func build() {
        guard let race = game.race else { return }
        let rect = stage, finished = race.result != nil
        let gap = 12 * s, row = max(50, 56 * s)
        let y = rect.maxY - row
        let right = rect.width * 0.43, x = rect.maxX - right
        let left = x - rect.minX - gap * 2
        let guided = game.isGuidedLesson
        let title = guided ? (finished ? "Practice complete" : "Practice paused") : (finished ? "Lesson complete" : "Lesson paused")
        let heading = text(L10n.text(title), .display,
                           CGRect(x: rect.minX, y: rect.minY, width: left, height: line(.display)), id: "lesson.title")
        heading.accessibilityTraits = .header
        text("\(L10n.text(race.track.name)) · \(L10n.text(guided ? "Guided practice" : "Drift lesson"))", .strong,
             CGRect(x: rect.minX, y: heading.frame.maxY + 4 * s, width: left, height: line(.strong)), color: RaceUI.secondary)

        let labelHeight = line(.strong)
        let noteHeight = line(.body) * (finished ? 3 : 4)
        let scoreHeight = 72 * s, detailHeight = 32 * s
        let block = labelHeight + scoreHeight + detailHeight + gap + noteHeight
        let top = rect.minY + max(0, (y - rect.minY - block) / 2)
        text(L10n.text("Drift points"), .strong, CGRect(x: x, y: top, width: right, height: labelHeight), color: RaceUI.secondary)
        let score = RaceUI.number(RaceUI.grouped(race.bankedDriftScore), size: 62 * s, weight: .black)
        score.accessibilityIdentifier = "lesson.score"
        score.accessibilityLabel = L10n.text("DRIFT %ld", race.bankedDriftScore)
        put(score, CGRect(x: x, y: top + labelHeight, width: right, height: scoreHeight))
        let detailY = score.frame.maxY
        if let result = race.result {
            put(RaceStars(RaceObjectives.stars(for: result), id: "lesson.stars"),
                CGRect(x: x, y: detailY, width: detailHeight * 3.2, height: detailHeight))
        } else {
            text("\(L10n.text("Time left"))  \(RaceUI.time(race.remaining))", .heading,
                 CGRect(x: x, y: detailY, width: right, height: detailHeight), color: RaceUI.gold)
        }
        let note: String
        if guided {
            note = finished ? "Guided practice does not count toward your career."
                            : "The car pauses at key moments. Press the lit buttons together to continue."
        } else {
            note = finished ? "Demo scores and stars do not count toward your career."
                            : "The car drives itself. Watch the lit buttons. Pause or switch to half speed anytime."
            put(RaceButton(L10n.text("Start guided practice"), icon: "route", id: "lesson.startFollow") { [weak game] in
                game?.startDriftLesson(guided: true)
            }, CGRect(x: rect.minX, y: heading.frame.maxY + line(.strong) + 18 * s, width: min(left, 192 * s), height: 44))
        }
        let hint = text(L10n.text(note), .body, CGRect(x: x, y: detailY + detailHeight + gap, width: right, height: noteHeight),
                        color: RaceUI.secondary, lines: 0)
        hint.frame.size.height = min(noteHeight, ceil(hint.sizeThatFits(CGSize(width: right, height: 1000)).height))
        hint.adjustsFontSizeToFitWidth = true

        let primary = rect.width * 0.4, secondary = (rect.width - primary - gap * 2) / 2
        put(RaceButton(L10n.text(finished ? "Try it yourself" : guided ? "Resume practice" : "Resume lesson"), icon: finished ? "flag" : "play", kind: .primary,
                       id: finished ? "lesson.practice" : "pause.resume") { [weak game] in
            if finished { game?.practiceDrift() } else { game?.resumeRace() }
        }, CGRect(x: rect.minX, y: y, width: primary, height: row))
        put(RaceButton(L10n.text(guided ? "Repeat practice" : "Watch again"), icon: "rotate-ccw", id: "lesson.replay") { [weak game] in game?.startDriftLesson() },
            CGRect(x: rect.minX + primary + gap, y: y, width: secondary, height: row))
        put(RaceButton(L10n.text("Back to Home"), icon: "chevron-left", id: "lesson.exit") { [weak game] in game?.leaveRace() },
            CGRect(x: rect.maxX - secondary, y: y, width: secondary, height: row))
    }
}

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
        text("\(L10n.text(race.track.name)) · \(L10n.text(race.elite ? "Elite rematch" : race.mode.title))", .body, CGRect(x: rect.minX, y: top + titleLine + 2, width: width, height: small), color: RaceUI.secondary)
        var y = top + titleLine + small + 24 * s
        put(RaceButton(L10n.text("Resume"), icon: "play", kind: .primary, id: "pause.resume") { [weak game] in game?.resumeRace() },
            CGRect(x: rect.minX, y: y, width: width, height: row * 1.12))
        y += row * 1.12 + gap
        let half = (width - gap) / 2
        let items: [(String, String, String, () -> Void)] = [
            (L10n.text("Restart"), "rotate-cw", "pause.restart", { [weak game] in game?.queueRaceStart() }),
            (RaceResetPrompt(race).title, "undo-2", "pause.reset", { [weak game] in game?.resetFromPause() }),
            (L10n.text("Settings"), "settings", "pause.settings", { [weak game] in game?.openSettings() }),
            (L10n.text("Leave race"), "x", "pause.leave", { [weak game] in game?.confirmLeave() })
        ]
        RaceButton.level(items.enumerated().map { index, item in
            put(RaceButton(item.0, icon: item.1, face: .caption, id: item.2, action: item.3),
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
            main = RaceUI.grouped(race.bankedDriftScore)
            unit = ""
            facts = [("Time left", RaceUI.time(race.remaining))]
        default:
            main = "\(race.checkpointsPassed)"
            unit = "/\(RaceSimulation.checkpointCount)"
            facts = [("Time left", RaceUI.time(race.checkpointTimeRemaining)), ("Blue lanes", "\(race.precisionGates)")]
        }
        let number = RaceUI.number(main, size: big, weight: .black)
        if race.mode == .drift {
            number.accessibilityIdentifier = "pause.driftScore"
            number.accessibilityLabel = L10n.text("DRIFT %ld", race.bankedDriftScore)
        }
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
        if let mission = race.mission {
            let height = line(.strong) + 8 * s
            text(mission.offer, .strong, CGRect(x: frame.minX, y: y + 3 * s, width: frame.width, height: height), color: RaceUI.gold, id: "pause.mission")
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
        let detail: String
        if race.hasRecovered {
            detail = L10n.text("Recovery already used in this race.")
        } else if race.mode == .drift {
            let seconds = race.penaltyCost.formatted(.number.precision(.fractionLength(0...2)))
            detail = race.penaltyCost > 0 ? L10n.text("Repair and continue with %@s less.", seconds) : L10n.text("Repair and continue without a time penalty.")
        } else {
            detail = L10n.text("Repair once and carry on from here, five seconds down.")
        }
        text(detail, .body, CGRect(x: rect.minX, y: top + titleLine + 4, width: width, height: small * 2), color: RaceUI.secondary, lines: 2)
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
    override var backdrop: RaceBackdrop.Look {
        var look = RaceBackdrop.Look.result
        look.left = 0.68
        return look
    }
    private var steps = [(delay: Double, run: (Bool) -> Void)]()
    private var cursor = 0
    private var clock: Timer?
    private var counter: (label: UILabel, target: Int, format: (Int) -> String)?
    private var counting: CADisplayLink?
    private var countStarted = 0.0
    private(set) var complete = false

    static func earnings(_ result: RaceResult, paid: Int) -> [(title: String, coins: Int)] {
        guard paid > 0 else { return [] }
        return [("Mission bonus", result.missionReward), ("Victory bonus", result.winReward), ("New stars", paid - result.reward)].filter { $0.1 > 0 }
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
        let left = rect.width - right - 24 * s
        let head = text(L10n.text(status), .title, CGRect(x: rect.minX, y: rect.minY, width: left, height: line(.title)), color: tone, id: "result.status")
        head.accessibilityTraits = .header
        let track = text("\(L10n.text(RaceTrack.with(id: result.trackID).name)) · \(L10n.text(result.elite ? "Elite rematch" : result.mode.title))", .caption,
                         CGRect(x: rect.minX, y: head.frame.maxY, width: left, height: line(.caption)), color: RaceUI.secondary)
        var detailY = track.frame.maxY + 14 * s
        if let mission = result.mission {
            let met = mission.isMet(by: result)
            let outcome = text(L10n.text(met ? "Mission complete" : "Mission missed"), .strong,
                               CGRect(x: rect.minX, y: detailY, width: left, height: line(.strong)), color: met ? RaceUI.positive : RaceUI.gold, id: "result.missionStatus")
            let target = text(mission.title, .body, CGRect(x: rect.minX, y: outcome.frame.maxY + 2 * s, width: left, height: line(.body)), id: "result.mission")
            RaceUI.shade(outcome)
            RaceUI.shade(target)
            detailY = target.frame.maxY + 8 * s
        }
        let skills = result.skills.filter { $0.value > 0 }.sorted {
            $0.value == $1.value ? $0.key.rawValue < $1.key.rawValue : $0.value > $1.value
        }
        if !skills.isEmpty {
            let parts = skills.prefix(3).map { "\(L10n.text($0.key.title)) ×\($0.value)" }
            let summary = text(parts.joined(separator: "  ·  "), .caption, CGRect(x: rect.minX, y: detailY, width: left, height: line(.caption)), id: "result.skills")
            summary.accessibilityLabel = L10n.text("Driving skills") + ", " + parts.joined(separator: ", ")
            RaceUI.shade(summary)
        }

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
        let unlockedElite = result.winReward > 0 && !result.elite && game.reward > 0 && game.career.record(trackID: result.trackID, mode: .circuit)?.wins == 1
        let milestone = unlockedElite ? L10n.text("Elite rematch unlocked") : L10n.text("All three stars earned")
        let note = text(shortfall ?? (next.isEmpty ? milestone : L10n.text("Next star: %@", next)), .body,
                        CGRect(x: x, y: top + heroHeight + 2 * s, width: right, height: noteLine), color: unlockedElite ? RaceUI.gold : RaceUI.secondary, id: "result.shortfall")

        var y = note.frame.maxY + 12 * s
        var rowViews = [UIView]()
        for row in rows {
            let host = put(UIView(), CGRect(x: x, y: y, width: right, height: rowHeight))
            let value = RaceUI.number(row.1, size: 18 * s, weight: .bold)
            value.textAlignment = .right
            if row.0 == "Time" { value.accessibilityIdentifier = "result.time" }
            let valueWidth = min(right * 0.5, ceil(value.intrinsicContentSize.width) + 2)
            put(value, CGRect(x: right - valueWidth, y: 0, width: valueWidth, height: rowHeight), in: host)
            let showPenalty = row.0 == "Time" && result.mode == .circuit && race.penalty > 0
            let title = showPenalty ? L10n.text("Time (incl. +%@s)", race.penalty.formatted(.number)) : L10n.text(row.0)
            text(title, .body, CGRect(x: 0, y: 0, width: right - valueWidth - 10 * s, height: rowHeight),
                 color: RaceUI.secondary, id: showPenalty ? "result.penalty" : nil, in: host)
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
        let fits = total.frame.maxY + ticketHeight <= footY - 8 * s
        let career = careerLine(below: fits ? total.frame.maxY + 6 * s : footY - ticketHeight - 8 * s,
                                x: fits ? x : rect.minX, width: fits ? right : left, limit: footY - 8 * s)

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
        let wide = (frame.width - gap * 2 - (result.canShare ? icon + gap : 0)) / 3
        let retry = RaceButton(L10n.text("Race Again"), icon: "rotate-cw", kind: onward ? .secondary : .primary, face: .strong, id: "result.retry") { [weak game] in game?.queueRaceStart() }
        let next = RaceButton(L10n.text("Next event"), icon: "chevrons-right", kind: onward ? .primary : .secondary, trailing: true, face: .strong, id: "result.next") { [weak game] in game?.goToNextEvent(after: result) }
        let home = RaceButton(L10n.text("Back to garage"), icon: "car", id: "result.home") { [weak game] in game?.leaveRace(destination: .garage) }
        var row: [(UIView, CGFloat)] = [(onward ? next : retry, wide), (onward ? retry : next, wide), (home, wide)]
        if result.canShare {
            weak var anchor: UIView?
            let share = RaceButton("", icon: "share", id: "result.share") { [weak game] in game?.shareResult(from: anchor) }
            anchor = share
            share.accessibilityLabel = L10n.text("Share Score")
            row.append((share, icon))
        }
        var x = frame.minX
        for (view, width) in row {
            put(view, CGRect(x: x, y: frame.minY, width: width, height: frame.height))
            x += width + gap
        }
        RaceButton.level([retry, next, home])
        return row.map { $0.0 }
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
