import UIKit

@MainActor final class RaceHomeScreen: RaceScreenView {
    override var backdrop: RaceBackdrop.Look { .home }
    private(set) weak var wordmark: RaceWordmark?

    override func build() {
        let rect = stage
        let logo = RaceWordmark(height: 56 * s)
        put(logo, CGRect(x: rect.minX, y: rect.minY - 4 * s, width: logo.bounds.width, height: logo.bounds.height))
        logo.logo.accessibilityIdentifier = "menu.title"
        #if DEBUG
        logo.logo.isUserInteractionEnabled = true
        logo.logo.addGestureRecognizer(UITapGestureRecognizer(target: game, action: #selector(RacingGameViewController.homeTitleTapped(_:))))
        #endif
        wordmark = logo
        let gear = put(RaceButton("", icon: "settings", kind: .round, id: "menu.settings") { [weak game] in game?.openSettings() },
                       CGRect(x: rect.maxX - 44, y: rect.minY, width: 44, height: 44))
        gear.accessibilityLabel = L10n.text("Settings")
        let walletX = wallet(endingAt: rect.maxX - 44 - 22 * s)
        let lessonWidth = 152 * s
        let limit = walletX - 16 * s - lessonWidth
        let fits = limit >= logo.frame.maxX + 12 * s
        let lessonX = fits ? min(limit, max(logo.frame.maxX + 12 * s, rect.midX - lessonWidth / 2)) : rect.maxX - lessonWidth
        let lesson = put(RaceButton(L10n.text("Drift lesson"), icon: "play", id: "menu.driftLesson") { [weak game] in game?.startDriftLesson() },
                         CGRect(x: lessonX, y: fits ? rect.minY : rect.minY + 54, width: lessonWidth, height: 44))
        lesson.iconTone = RaceUI.accentLight

        let dockHeight = max(50, 54 * s)
        let gap = 10 * s
        let dockWidth = min(rect.width * 0.66, 520 * s)
        let cell = (dockWidth - gap * 3) / 4
        let dock: [(String, String, String, () -> Void)] = [
            ("Events", "flag", "menu.race", { [weak game] in game?.navigate(.events) }),
            ("Garage", "car", "menu.garage", { [weak game] in game?.openGarage() }),
            ("Upgrades", "wrench", "menu.upgrades", { [weak game] in game?.navigate(.upgrades) }),
            ("Free drive", "infinity", "menu.freedrive", { [weak game] in game?.requestFreeDrive() })
        ]
        RaceButton.level(dock.enumerated().map { index, item in
            put(RaceButton(L10n.text(item.0), icon: item.1, id: item.2, action: item.3),
                CGRect(x: rect.minX + CGFloat(index) * (cell + gap), y: rect.maxY - dockHeight, width: cell, height: dockHeight))
        })

        if let ticket = RaceTicket.current(for: game.career) {
            put(RaceTicketView(ticket) { [weak game] in game?.follow(ticket) },
                CGRect(x: rect.minX, y: rect.minY + 66 * s, width: min(rect.width * 0.36, 268 * s), height: max(44, 48 * s)))
        }
        let goal = RaceMilestone.next(for: game.career)
        let width = min(rect.width * 0.42, 320 * s)
        let primaryHeight = max(56, 62 * s)
        let primaryY = rect.maxY - dockHeight - 14 * s - primaryHeight
        let started = game.career.totalStars > 0
        put(RaceButton(L10n.text(goal == nil ? "Choose an event" : started ? "Continue" : "Start race"), icon: "chevrons-right", kind: .primary,
                       trailing: true, id: "menu.continue") { [weak game] in game?.continueCareer() },
            CGRect(x: rect.minX, y: primaryY, width: width, height: primaryHeight))
        frameCar(left: rect.minX + width + 14 * s, top: max(rect.minY + 54 * s, lesson.frame.maxY + 4), bottom: rect.maxY - dockHeight / 2 - line(.heading) - 10 * s)

        let bodyLine = line(.body), titleLine = line(.display)
        let detailY = primaryY - 18 * s - bodyLine
        let titleY = detailY - 4 * s - titleLine
        guard let goal else {
            text(L10n.text("Career mastered"), .display, CGRect(x: rect.minX, y: titleY, width: width * 1.3, height: titleLine))
            text(L10n.text("Every star is yours. Beat your own records."), .body, CGRect(x: rect.minX, y: detailY, width: width * 1.3, height: bodyLine), color: RaceUI.secondary)
            carName(in: rect, dockHeight: dockHeight)
            return
        }
        let title = text(L10n.text(RaceTrack.with(id: goal.trackID).name), .display, CGRect(x: rect.minX, y: titleY, width: width * 1.1, height: titleLine))
        let used = min(title.frame.width, ceil(title.intrinsicContentSize.width))
        title.frame.size.width = used
        put(RaceStars(goal.stars, id: "home.stars"), CGRect(x: rect.minX + used + 14 * s, y: titleY + titleLine * 0.27, width: 62 * s, height: 19 * s))
        text("\(L10n.text(goal.mode.title)) · \(goal.objective)", .body, CGRect(x: rect.minX, y: detailY, width: width * 1.35, height: bodyLine),
             color: RaceUI.secondary, id: "home.goal")
        carName(in: rect, dockHeight: dockHeight)
    }

    private func carName(in rect: CGRect, dockHeight: CGFloat) {
        let skin = VehicleSkin.catalog[game.career.save.skin]
        let width = rect.width * 0.32
        let middle = rect.maxY - dockHeight / 2
        text(skin.title, .heading, CGRect(x: rect.maxX - width, y: middle - line(.heading), width: width, height: line(.heading)), align: .right, id: "home.car")
        text(L10n.text("Drag to rotate 360°"), .caption, CGRect(x: rect.maxX - width, y: middle + 2, width: width, height: line(.caption)),
             color: RaceUI.tertiary, align: .right)
    }
}

@MainActor final class RaceTicketView: UIButton {
    private let mark: UIImageView
    private let note: UILabel
    private let count: UILabel
    private let meter = RaceMeter()

    init(_ ticket: RaceTicket, action: @escaping () -> Void) {
        mark = RaceUI.symbol(ticket.icon, color: ticket.ready ? RaceUI.gold : RaceUI.secondary)
        note = RaceUI.label(ticket.text, .caption)
        count = RaceUI.number(ticket.count, size: 14 * RaceUI.scale, color: ticket.ready ? RaceUI.gold : RaceUI.secondary, weight: .bold)
        super.init(frame: .zero)
        count.textAlignment = .right
        meter.tint = RaceUI.gold
        meter.set(CGFloat(ticket.share))
        for view in [mark, note, count, meter] { view.isUserInteractionEnabled = false; addSubview(view) }
        accessibilityIdentifier = "home.next"
        accessibilityLabel = ticket.text
        accessibilityValue = ticket.count
        addAction(UIAction { _ in action() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.55 : 1 } }

    override func layoutSubviews() {
        super.layoutSubviews()
        let s = RaceUI.scale, side = 18 * s, line = ceil(note.font.lineHeight), bar = 4 * s
        let top = (bounds.height - line - 8 * s - bar) / 2
        mark.frame = CGRect(x: 0, y: top + (line - side) / 2, width: side, height: side)
        let tail = min(bounds.width * 0.34, ceil(count.intrinsicContentSize.width) + 2)
        note.frame = CGRect(x: side + 9 * s, y: top, width: bounds.width - side - 17 * s - tail, height: line)
        count.frame = CGRect(x: bounds.width - tail, y: top, width: tail, height: line)
        meter.frame = CGRect(x: 0, y: top + line + 8 * s, width: bounds.width, height: bar)
    }
}
