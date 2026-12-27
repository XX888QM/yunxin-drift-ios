import UIKit

@MainActor final class RaceCarCard: UIButton {
    let skin: VehicleSkin
    private let plate = UIView()
    private let picture = UIImageView()
    private let name: UILabel
    private let status: UILabel
    private let lock = RaceUI.symbol("lock", color: RaceUI.gold)
    private let badge = UIView()
    private let ring = CAShapeLayer()
    private let dab = UIView()
    private let shade = CAGradientLayer()

    init(_ skin: VehicleSkin, action: @escaping () -> Void) {
        self.skin = skin
        name = RaceUI.label(skin.title, .caption)
        status = RaceUI.label("", .micro, color: RaceUI.tertiary)
        super.init(frame: .zero)
        name.font = .systemFont(ofSize: max(11, 12 * RaceUI.scale), weight: .bold)
        plate.layer.cornerCurve = .continuous
        plate.layer.cornerRadius = 14
        plate.backgroundColor = RaceUI.panel
        picture.image = UIImage(named: "car-\(skin.id)")
        picture.contentMode = .scaleAspectFill
        picture.clipsToBounds = true
        picture.layer.cornerCurve = .continuous
        picture.layer.cornerRadius = 14
        shade.colors = [0, 0.30, 0.90].map { RaceUI.background.withAlphaComponent($0).cgColor }
        shade.locations = [0, 0.48, 1]
        picture.layer.addSublayer(shade)
        ring.fillColor = nil
        ring.strokeColor = RaceUI.accent.cgColor
        ring.lineWidth = 2.5
        badge.backgroundColor = RaceUI.background.withAlphaComponent(0.72)
        for view in [plate, picture, dab, name, badge, status, lock] { view.isUserInteractionEnabled = false; addSubview(view) }
        layer.addSublayer(ring)
        accessibilityIdentifier = "garage.car.\(skin.id)"
        accessibilityLabel = skin.title
        addAction(UIAction { _ in action() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func refresh(selected: Bool, career: RaceCareer) {
        let save = career.save
        let owned = save.unlocked.contains(skin.id), driving = save.skin == skin.id
        let tint = driving ? RaceUI.positive : save.coins >= skin.price ? RaceUI.gold : RaceUI.secondary
        status.text = owned ? "" : RaceUI.grouped(skin.price)
        status.textColor = tint
        for view in [badge, lock] { view.isHidden = owned && !driving }
        lock.image = RaceUI.icon(driving ? "check" : "lock")
        lock.tintColor = tint
        picture.alpha = owned || selected ? 1 : 0.72
        ring.isHidden = !selected
        plate.backgroundColor = selected ? UIColor(red: 0.20, green: 0.215, blue: 0.25, alpha: 0.9) : RaceUI.panel
        accessibilityValue = driving ? L10n.text("Equipped") : owned ? L10n.text("Owned") : L10n.text("%ld coins", skin.price)
        accessibilityTraits = selected ? [.button, .selected] : .button
        let paint = career.paint(for: skin.id)
        dab.isHidden = picture.image != nil && paint == RacePaint.factory(for: skin.id)
        dab.backgroundColor = RacePaint.catalog[paint].color
        dab.layer.borderColor = UIColor.white.withAlphaComponent(0.75).cgColor
        dab.layer.borderWidth = 1.2
        setNeedsLayout()
    }

    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.7 : 1 } }

    override func layoutSubviews() {
        super.layoutSubviews()
        plate.frame = bounds
        ring.path = UIBezierPath(roundedRect: bounds.insetBy(dx: 1.25, dy: 1.25), cornerRadius: 13).cgPath
        let line = ceil(name.font.lineHeight), low = ceil(status.font.lineHeight)
        let foot = bounds.height - 8, high = low + 6
        let priceWidth = (status.text ?? "").isEmpty ? 0 : ceil(status.intrinsicContentSize.width) + 4
        name.frame = CGRect(x: 11, y: foot - line, width: bounds.width - 22, height: line)
        badge.frame = CGRect(x: bounds.width - 7 - priceWidth - high, y: 7, width: priceWidth + high, height: high)
        badge.layer.cornerRadius = high / 2
        lock.frame = CGRect(x: badge.frame.minX + (priceWidth > 0 ? 6 : (high - 12) / 2), y: badge.frame.midY - 6, width: 12, height: 12)
        status.frame = CGRect(x: lock.frame.maxX + 3, y: badge.frame.midY - low / 2, width: priceWidth, height: low)
        picture.isHidden = picture.image == nil
        picture.frame = bounds
        dab.frame = CGRect(x: 11, y: 10, width: 13, height: 13)
        dab.layer.cornerRadius = 6.5
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shade.frame = bounds
        CATransaction.commit()
    }
}

struct RaceCarStats {
    struct Row {
        let key: String
        let share: CGFloat
        let value: Int
        let unit: String
    }

    let rows: [Row]

    init(_ skin: VehicleSkin) {
        func share(_ value: Double, _ low: Double, _ high: Double) -> CGFloat { CGFloat(min(1, max(0.08, 0.16 + 0.84 * (value - low) / (high - low)))) }
        func share(_ value: (VehicleSkin) -> Double) -> CGFloat {
            let all = VehicleSkin.catalog.map(value)
            return share(value(skin), all.min() ?? 0, all.max() ?? 1)
        }
        let speed = share { $0.raceTopSpeed }
        let power = share { $0.raceAccelerationMultiplier }
        let grip = share { $0.raceGrip }
        let tough = share { -$0.raceDurability }
        rows = [Row(key: "Top speed", share: speed, value: Int((skin.raceTopSpeed * 3.6).rounded()), unit: "km/h"),
                Row(key: "Acceleration", share: power, value: Int((power * 100).rounded()), unit: ""),
                Row(key: "Grip", share: grip, value: Int((grip * 100).rounded()), unit: ""),
                Row(key: "Toughness", share: tough, value: Int((tough * 100).rounded()), unit: "")]
    }
}

@MainActor final class RaceStatBoard: UIView {
    private struct Line {
        let name: UILabel
        let meter: RaceMeter
        let value: UILabel
        let delta: UILabel
    }

    private var lines = [Line]()

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityIdentifier = "garage.stats"
        lines = (0..<4).map { _ in
            Line(name: RaceUI.label("", .caption, color: RaceUI.secondary), meter: RaceMeter(),
                 value: RaceUI.number("", size: 17 * RaceUI.scale, weight: .bold), delta: RaceUI.number("", size: 13 * RaceUI.scale, weight: .bold))
        }
        for line in lines {
            line.value.textAlignment = .right
            line.delta.textAlignment = .left
            [line.name, line.meter, line.value, line.delta].forEach(addSubview)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let s = RaceUI.scale
        let row = bounds.height / CGFloat(lines.count)
        let label = (L10n.isChinese ? 44 : 84) * s, value = 34 * s, delta = 34 * s
        for (index, line) in lines.enumerated() {
            let y = CGFloat(index) * row
            line.name.frame = CGRect(x: 0, y: y, width: label, height: row)
            line.delta.frame = CGRect(x: bounds.width - delta, y: y, width: delta, height: row)
            line.value.frame = CGRect(x: bounds.width - delta - 6 * s - value, y: y, width: value, height: row)
            line.meter.frame = CGRect(x: label + 8 * s, y: y + row / 2 - 3 * s, width: line.value.frame.minX - label - 18 * s, height: 6 * s)
        }
    }

    func show(_ skin: VehicleSkin, against current: VehicleSkin, animated: Bool) {
        layoutIfNeeded()
        let next = RaceCarStats(skin), base = RaceCarStats(current)
        let comparing = skin.id != current.id
        var spoken = [String]()
        for (index, line) in lines.enumerated() {
            let row = next.rows[index], old = base.rows[index]
            line.name.text = L10n.text(row.key)
            line.value.text = "\(row.value)"
            let change = row.value - old.value
            line.delta.text = comparing && change != 0 ? (change > 0 ? "+\(change)" : "−\(-change)") : ""
            line.delta.textColor = change > 0 ? RaceUI.positive : RaceUI.danger
            line.meter.set(row.share, against: comparing ? old.share : nil, duration: animated ? 0.45 : 0)
            spoken.append("\(L10n.text(row.key)) \(row.value) \(row.unit)")
        }
        accessibilityLabel = spoken.joined(separator: ", ")
    }
}

@MainActor final class RaceGarageScreen: RaceScreenView {
    override var backdrop: RaceBackdrop.Look { .garage }
    private var cards = [RaceCarCard]()
    private var strip: RaceStrip?
    private var name: UILabel?
    private var category: UILabel?
    private var board: RaceStatBoard?
    private var action: RaceButton?
    private var paintButton: RaceButton?
    private var actionFrame = CGRect.zero
    private var cardSize = CGSize.zero
    private var warmer: Timer?
    private static var warmed = Set<Int>()

    override func arrived() {
        guard window != nil, warmer == nil else { return }
        warmer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.warmNextCar() }
        }
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        guard newWindow == nil else { return }
        warmer?.invalidate()
        warmer = nil
    }

    private func warmNextCar() {
        guard game.showroomIsQuiet, let strip, !strip.isTracking, !strip.isDecelerating,
              let middle = cards.firstIndex(where: { $0.skin.id == game.previewVehicle }) else { return }
        Self.warmed.insert(game.previewVehicle)
        let near = cards.indices.sorted { abs($0 - middle) < abs($1 - middle) }.prefix(7).map { cards[$0].skin.id }
        guard let next = near.first(where: { !Self.warmed.contains($0) }) else { return }
        Self.warmed.insert(next)
        _ = try? RaceVehicleModel(id: next)
    }

    override func build() {
        let rect = stage
        header(L10n.text("Garage")) { [weak game] in game?.leaveGarage() }
        wallet(endingAt: rect.maxX)
        let column = min(312 * s, rect.width * 0.42)
        let cardHeight = max(62, 78 * s), rowHeight = max(44, 48 * s)
        let stripTop = rect.maxY - cardHeight
        let rowTop = stripTop - 12 * s - rowHeight
        let titleLine = line(.title), small = line(.caption)
        let room = rowTop - 14 * s - (rect.minY + 54)
        let boardHeight = min(126 * s, room - titleLine - small - 10 * s)
        let block = titleLine + small + 10 * s + boardHeight
        let top = rect.minY + 54 + max(0, (room - block) * 0.55)
        name = text("", .title, CGRect(x: rect.minX, y: top, width: column, height: titleLine), id: "garage.name")
        category = text("", .caption, CGRect(x: rect.minX, y: top + titleLine + 2, width: column, height: small), color: RaceUI.secondary)
        board = put(RaceStatBoard(), CGRect(x: rect.minX, y: top + titleLine + small + 10 * s, width: column, height: boardHeight))
        frameCar(left: rect.minX + column + 10 * s, top: rect.minY + 44, bottom: rowTop - 6 * s)

        let types = VehicleSkin.bodyTypes
        let filter = game.selectedBodyFilter.flatMap { types.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        let tabs = RaceTabs([L10n.text("All")] + types.map { L10n.text($0) }, selected: filter, id: "garage.type", face: .caption) { [weak self] in self?.choose(type: $0) }
        let ctaWidth = min(212 * s, rect.width * 0.28)
        let toolWidth = min(98 * s, rect.width * 0.128), toolGap = 9 * s
        let toolX = rect.maxX - ctaWidth - (toolWidth + toolGap) * 2
        put(tabs, CGRect(x: rect.minX, y: rowTop + (rowHeight - 40 * s) / 2, width: min(tabs.fittingWidth * 1.1, toolX - rect.minX - 14 * s), height: 40 * s))
        paintButton = put(RaceButton(L10n.text("Paint"), icon: "spray-can", face: .caption, id: "garage.paint") { [weak self] in self?.openPaint() },
                          CGRect(x: toolX, y: rowTop, width: toolWidth, height: rowHeight))
        let inspect = RaceButton(L10n.text("Inspect"), icon: "maximize", face: .caption, id: "garage.inspect") { [weak game] in game?.navigate(.showcase) }
        put(inspect, CGRect(x: toolX + toolWidth + toolGap, y: rowTop, width: toolWidth, height: rowHeight))
        inspect.accessibilityLabel = L10n.text("Full-screen view")
        RaceButton.level([paintButton, inspect].compactMap { $0 })
        actionFrame = CGRect(x: rect.maxX - ctaWidth, y: rowTop, width: ctaWidth, height: rowHeight)

        let scroller = strip("garage.cars", y: stripTop, height: cardHeight)
        strip = scroller
        cardSize = CGSize(width: min(168 * s, max(136, rect.width / 4.9)), height: scroller.frame.height)
        fillStrip()
        refresh(animated: false)
        center(animated: false)
    }

    private func fillStrip() {
        guard let strip else { return }
        cards.forEach { $0.removeFromSuperview() }
        cards.removeAll()
        var x: CGFloat = 0
        for type in game.selectedBodyFilter.map({ [$0] }) ?? VehicleSkin.bodyTypes {
            for skin in VehicleSkin.catalog where skin.raceCategory == type {
                let card = RaceCarCard(skin) { [weak self] in self?.preview(skin.id) }
                card.frame = CGRect(x: x, y: 0, width: cardSize.width, height: cardSize.height)
                strip.addSubview(card)
                cards.append(card)
                x += cardSize.width + 9 * s
            }
        }
        strip.contentSize = CGSize(width: max(1, x - 9 * s), height: cardSize.height)
    }

    private func choose(type index: Int) {
        let types = VehicleSkin.bodyTypes
        game.playClick()
        game.selectedBodyFilter = index == 0 ? nil : types[index - 1]
        fillStrip()
        let save = game.career.save
        if let filter = game.selectedBodyFilter {
            let cars = VehicleSkin.catalog.filter { $0.raceCategory == filter }
            if !cars.contains(where: { $0.id == game.previewVehicle }),
               let pick = cars.first(where: { $0.id == save.skin }) ?? cars.first(where: { save.unlocked.contains($0.id) }) ?? cars.first {
                preview(pick.id)
                return
            }
        }
        refresh(animated: false)
        center(animated: false)
    }

    private func preview(_ id: Int) {
        guard id != game.previewVehicle else { return }
        game.playClick()
        game.previewVehicle = id
        game.showGarageWorld()
        refresh(animated: true)
        center(animated: true)
    }

    private func center(animated: Bool) {
        guard let strip, let card = cards.first(where: { $0.skin.id == game.previewVehicle }) else { return }
        strip.reveal(card.frame, animated: animated && !(game.world?.reduceMotion ?? true))
    }

    private func refresh(animated: Bool) {
        let save = game.career.save
        let skin = VehicleSkin.catalog[game.previewVehicle]
        let owned = save.unlocked.contains(skin.id), equipped = save.skin == skin.id
        name?.text = skin.title
        category?.text = equipped ? L10n.text(skin.raceCategory)
            : L10n.text(skin.raceCategory) + " · " + L10n.text("compared with %@", VehicleSkin.catalog[save.skin].title)
        board?.show(skin, against: VehicleSkin.catalog[save.skin], animated: animated)
        cards.forEach { $0.refresh(selected: $0.skin.id == skin.id, career: game.career) }
        paintButton?.isEnabled = owned
        action?.removeFromSuperview()
        let affordable = save.coins >= skin.price
        let title = equipped ? L10n.text("Equipped") : owned ? L10n.text("Equip car") : L10n.text("Unlock · %ld coins", skin.price)
        let button = RaceButton(title, icon: equipped ? "check" : owned ? "car" : "lock", kind: equipped || !owned && !affordable ? .secondary : .primary,
                                face: .strong, id: "garage.equip") { [weak self] in self?.act() }
        if equipped { button.tone = RaceUI.positive } else if !owned && !affordable { button.tone = RaceUI.gold }
        button.isEnabled = !equipped
        button.frame = actionFrame.integral
        addSubview(button)
        action = button
        refreshCoins()
    }

    private func openPaint() { game.navigate(.paint) }

    private func act() {
        let skin = VehicleSkin.catalog[game.previewVehicle], save = game.career.save
        if save.unlocked.contains(skin.id) {
            equip(skin, cue: .confirm)
            return
        }
        guard save.coins >= skin.price else {
            game.toast(L10n.text("Not enough coins"))
            return
        }
        game.ask(title: L10n.text("Unlock %@?", skin.title),
                 message: L10n.text("Costs %1$@ coins. You will have %2$@ left.", RaceUI.grouped(skin.price), RaceUI.grouped(save.coins - skin.price)),
                 confirm: L10n.text("Unlock"), icon: "coins", cancel: L10n.text("Cancel")) { [weak game] in
            (game?.page as? RaceGarageScreen)?.equip(skin, cue: .unlock)
        }
    }

    private func equip(_ skin: VehicleSkin, cue: FeedbackController.Cue) {
        guard game.career.chooseCar(skin.id) else {
            game.toast(L10n.text("Not enough coins"))
            return
        }
        game.playCue(cue)
        refresh(animated: true)
        game.toast(L10n.text("Car ready"))
    }
}

@MainActor final class RaceShowcaseScreen: RaceScreenView {
    override var backdrop: RaceBackdrop.Look { .showcase }

    override func build() {
        let rect = layout.contentRect
        let back = put(RaceButton("", icon: "chevron-left", kind: .round, id: "showcase.back") { [weak game] in game?.navigate(.garage) },
                       CGRect(x: rect.minX, y: rect.minY, width: 44, height: 44))
        back.accessibilityLabel = L10n.text("Back to garage")
        let reset = put(RaceButton("", icon: "rotate-ccw", kind: .round, id: "showcase.reset") { [weak game] in
            guard let game else { return }
            game.world.resetShowcase()
            game.showcaseResetButton?.accessibilityValue = game.world.showcaseZoomText
        }, CGRect(x: rect.maxX - 44, y: rect.minY, width: 44, height: 44))
        reset.accessibilityLabel = L10n.text("Reset camera")
        reset.accessibilityValue = game.world.showcaseZoomText
        game.showcaseResetButton = reset
        let skin = VehicleSkin.catalog[game.previewVehicle]
        text(skin.title, .title, CGRect(x: rect.minX, y: rect.maxY - line(.title), width: rect.width * 0.5, height: line(.title)))
        frameCar(left: rect.minX + 30, top: rect.minY + 14 * s, bottom: rect.maxY - line(.title) - 4 * s)
        text(L10n.text("Drag to orbit · Pinch to zoom"), .caption, CGRect(x: rect.midX, y: rect.maxY - line(.title), width: rect.width / 2, height: line(.title)),
             color: RaceUI.secondary, align: .right, id: "showcase.hint")
    }
}

@MainActor final class RaceSwatch: UIButton {
    private let gloss = CAGradientLayer()
    private let ring = CAShapeLayer()

    init(_ paint: RacePaint, index: Int, action: @escaping () -> Void) {
        super.init(frame: .zero)
        backgroundColor = paint.color
        switch paint.finish {
        case .solid: gloss.colors = [UIColor.white.withAlphaComponent(0.34).cgColor, UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.20).cgColor]
        case .metallic: gloss.colors = [UIColor.white.withAlphaComponent(0.66).cgColor, UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.42).cgColor]
        case .pearl: gloss.colors = [UIColor.white.withAlphaComponent(0.50).cgColor, RaceUI.ice.withAlphaComponent(0.16).cgColor, UIColor.black.withAlphaComponent(0.30).cgColor]
        case .satin: gloss.colors = [UIColor.white.withAlphaComponent(0.14).cgColor, UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.14).cgColor]
        }
        gloss.startPoint = CGPoint(x: 0.2, y: 0)
        gloss.endPoint = CGPoint(x: 0.8, y: 1)
        layer.addSublayer(gloss)
        ring.fillColor = nil
        ring.lineWidth = 2.5
        layer.addSublayer(ring)
        accessibilityIdentifier = "paint.\(index)"
        accessibilityLabel = L10n.text(paint.name)
        addAction(UIAction { _ in action() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: min(0, (bounds.width - 44) / 2), dy: min(0, (bounds.height - 44) / 2)).contains(point)
    }

    func mark(_ chosen: Bool) {
        ring.strokeColor = (chosen ? UIColor.white : UIColor.clear).cgColor
        accessibilityTraits = chosen ? [.button, .selected] : .button
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
        gloss.frame = bounds
        gloss.cornerRadius = bounds.height / 2
        ring.path = UIBezierPath(ovalIn: bounds.insetBy(dx: -5, dy: -5)).cgPath
    }
}

@MainActor final class RacePaintScreen: RaceScreenView {
    override var backdrop: RaceBackdrop.Look { .bench }
    private var swatches = [RaceSwatch]()
    private var name: UILabel?
    private var finish: UILabel?
    private var factory: RaceButton?

    override func build() {
        let rect = stage
        header(L10n.text("Paint shop"), label: "Back") { [weak game] in game?.navigate(.garage) }
        let titleLine = line(.heading), small = line(.caption)
        let top = rect.minY + 60
        let footer = max(44, 46 * s)
        let gridTop = top + titleLine + small + 16 * s
        let columns = 4, rows = (RacePaint.catalog.count + columns - 1) / columns
        let available = rect.maxY - footer - 18 * s - gridTop
        let pitch = min(66 * s, available / CGFloat(rows))
        let side = max(34, pitch - 16 * s)
        let pitchX = max(pitch, side + 18 * s)
        name = text("", .heading, CGRect(x: rect.minX, y: top, width: 300 * s, height: titleLine), id: "paint.name")
        finish = text("", .caption, CGRect(x: rect.minX, y: top + titleLine, width: 300 * s, height: small), color: RaceUI.secondary)
        for (index, paint) in RacePaint.catalog.enumerated() {
            let swatch = RaceSwatch(paint, index: index) { [weak self] in self?.choose(index) }
            let x = rect.minX + 5 + CGFloat(index % columns) * pitchX, y = gridTop + 5 + CGFloat(index / columns) * pitch
            put(swatch, CGRect(x: x, y: y, width: side, height: side))
            swatches.append(swatch)
        }
        factory = put(RaceButton(L10n.text("Factory paint"), icon: "rotate-ccw", id: "paint.factory") { [weak self] in
            guard let self else { return }
            self.choose(RacePaint.factory(for: self.game.previewVehicle))
        }, CGRect(x: rect.minX, y: rect.maxY - footer, width: 176 * s, height: footer))
        frameCar(left: rect.minX + pitchX * CGFloat(columns) + 16 * s, top: rect.minY + 16 * s, bottom: rect.maxY - footer)
        let skin = VehicleSkin.catalog[game.previewVehicle]
        text(skin.title, .heading, CGRect(x: rect.midX, y: rect.maxY - footer, width: rect.width / 2, height: footer), align: .right)
        refresh()
    }

    private func refresh() {
        let index = game.career.paint(for: game.previewVehicle)
        let paint = RacePaint.catalog[index]
        name?.text = L10n.text(paint.name)
        finish?.text = L10n.text(["Solid gloss", "Metallic", "Pearl", "Satin"][paint.finish.rawValue])
        for (place, swatch) in swatches.enumerated() { swatch.mark(place == index) }
        factory?.isEnabled = index != RacePaint.factory(for: game.previewVehicle)
    }

    private func choose(_ index: Int) {
        guard game.career.setPaint(index, for: game.previewVehicle) else { return }
        game.playCue(.paint)
        game.world.repaint(index)
        game.world.releaseShowroom(velocity: 1.5)
        refresh()
    }
}

@MainActor final class RaceUpgradeScreen: RaceScreenView {
    override var backdrop: RaceBackdrop.Look { .bench }
    private let body = RacePassthrough()

    override func build() {
        header(L10n.text("Upgrades")) { [weak game] in game?.navigate(.home) }
        wallet(endingAt: stage.maxX)
        put(body, bounds)
        fill()
        let skin = VehicleSkin.catalog[game.career.save.skin]
        text(skin.title, .heading, CGRect(x: stage.midX, y: stage.maxY - line(.heading), width: stage.width / 2, height: line(.heading)), align: .right)
        frameCar(left: stage.minX + rowWidth + 14 * s, top: stage.minY + 52, bottom: stage.maxY - line(.heading) - 10 * s)
    }

    private var rowWidth: CGFloat { min(stage.width * (L10n.isChinese ? 0.58 : 0.66), 480 * s) }

    private struct Effect { let name: String; let before: String; let after: String? }

    private func effects(_ kind: UpgradeKind, _ skin: VehicleSkin, _ upgrades: UpgradeState) -> [Effect] {
        var next = upgrades
        let level: Int
        switch kind {
        case .steer: level = upgrades.steer; next.steer = min(3, level + 1)
        case .magnet: level = upgrades.magnet; next.magnet = min(3, level + 1)
        case .revive: level = upgrades.revive; next.revive = min(3, level + 1)
        }
        let now = RaceCarTuning(upgrades: upgrades), then = RaceCarTuning(upgrades: next), full = level >= 3
        func pair(_ name: String, _ format: String, _ a: Double, _ b: Double, unit: String = "") -> Effect {
            Effect(name: L10n.text(name), before: String(format: format, a) + (full ? unit : ""), after: full ? nil : String(format: format, b) + unit)
        }
        switch kind {
        case .steer:
            return [pair("Grip", "%.2f", skin.raceGrip * now.grip / 9.81, skin.raceGrip * then.grip / 9.81, unit: " g"),
                    pair("Steering", "%.0f%%", now.response * 100, then.response * 100)]
        case .magnet:
            return [pair("Top speed", "%.0f", skin.raceTopSpeed * now.topSpeed * 3.6, skin.raceTopSpeed * then.topSpeed * 3.6, unit: " km/h"),
                    pair("Acceleration", "%.0f%%", now.power * 100, then.power * 100)]
        case .revive:
            func cost(_ level: Int) -> Double { level == 0 ? 50 : UpgradeKind.revive.levels[level - 1].value }
            return [pair("Wall damage", "%.0f%%", now.damage * 100, then.damage * 100),
                    pair("Rescue cost", "%.0f", cost(level), cost(min(3, level + 1)))]
        }
    }

    private func fill() {
        body.subviews.forEach { $0.removeFromSuperview() }
        let rect = stage, save = game.career.save, skin = VehicleSkin.catalog[save.skin]
        let items: [(UpgradeKind, String, String, Int)] = [(.steer, "Handling", "route", save.upgrades.steer), (.magnet, "Engine", "gauge", save.upgrades.magnet),
                                                           (.revive, "Armor", "shield", save.upgrades.revive)]
        let top = rect.minY + 58, gap = 12 * s
        let height = min(118 * s, (rect.maxY - top - gap * 2) / 3)
        let width = rowWidth
        let start = top + (rect.maxY - top - height * 3 - gap * 2) / 2
        let headings = items.map { (L10n.text($0.1) as NSString).size(withAttributes: [.font: RaceUI.font(.heading)]).width }.max() ?? 0
        for (index, item) in items.enumerated() {
            let y = start + CGFloat(index) * (height + gap)
            let row = put(RacePassthrough(), CGRect(x: rect.minX, y: y, width: width, height: height), in: body)
            let icon: CGFloat = 26 * s, headLine = line(.heading), buttonWidth = 104 * s
            put(RaceUI.symbol(item.2, color: .white), CGRect(x: 0, y: height * 0.16 + (headLine - icon) / 2, width: icon, height: icon), in: row)
            text(L10n.text(item.1), .heading, CGRect(x: icon + 14 * s, y: height * 0.16, width: headings + 4, height: headLine), in: row)
            for pip in 0..<3 {
                let mark = UIView()
                mark.backgroundColor = pip < item.3 ? RaceUI.accent : RaceUI.groove
                mark.layer.cornerRadius = 2.5 * s
                put(mark, CGRect(x: icon + 14 * s + CGFloat(pip) * 25 * s, y: height * 0.16 + headLine + 8 * s, width: 21 * s, height: 5 * s), in: row)
            }
            let caption = text(L10n.text("Lv.%ld / 3", item.3), .micro, CGRect(x: icon + 14 * s, y: height * 0.16 + headLine + 18 * s, width: 100 * s, height: line(.micro)), color: RaceUI.tertiary, in: row)
            caption.accessibilityIdentifier = "upgrade.level.\(index)"
            let left = max(icon + 104 * s, icon + 32 * s + headings), room = width - left - buttonWidth - 14 * s
            let changes = effects(item.0, skin, save.upgrades)
            let figures = changes.map(compare), figureWidth = (figures.map { $0.size().width }.max() ?? 0) + 2
            let names = (changes.map { ($0.name as NSString).size(withAttributes: [.font: RaceUI.font(.caption)]).width }.max() ?? 0) + 2
            let labels = min(names, max(room * 0.3, room - 10 * s - figureWidth))
            for (order, effect) in changes.enumerated() {
                let small = line(.caption)
                let lineY = height * 0.5 + (order == 0 ? -small - 5 * s : 5 * s)
                text(effect.name, .caption, CGRect(x: left, y: lineY, width: labels, height: small), color: RaceUI.secondary, in: row)
                let number = UILabel()
                number.attributedText = figures[order]
                number.adjustsFontSizeToFitWidth = true
                number.minimumScaleFactor = 0.6
                put(number, CGRect(x: left + labels + 10 * s, y: lineY - 1, width: room - labels - 10 * s, height: small + 2), in: row)
            }
            let price = item.3 < 3 ? item.0.levels[item.3].price : 0
            let affordable = item.3 < 3 && save.coins >= price
            let button = RaceButton(item.3 == 3 ? L10n.text("MAX") : RaceUI.grouped(price), icon: item.3 == 3 ? "check" : "coins",
                                    face: .heading, id: "upgrade.\(index)") { [weak self] in self?.buy(item.0, name: item.1, price: price) }
            button.accessibilityLabel = L10n.text(item.1) + ", " + (item.3 == 3 ? L10n.text("MAX") : L10n.text("Upgrade · %ld", price))
            if item.3 == 3 {
                button.tone = RaceUI.positive
            } else {
                button.tone = affordable ? .white : RaceUI.tertiary
                button.iconTone = affordable ? RaceUI.gold : RaceUI.tertiary
            }
            button.isEnabled = item.3 < 3
            let buttonHeight = max(44, 46 * s)
            put(button, CGRect(x: width - buttonWidth, y: (height - buttonHeight) / 2, width: buttonWidth, height: buttonHeight), in: row)
            guard index < items.count - 1 else { continue }
            let rule = UIView()
            rule.backgroundColor = UIColor.white.withAlphaComponent(0.09)
            put(rule, CGRect(x: 0, y: height + gap / 2, width: width, height: 1), in: row)
        }
    }

    private func compare(_ effect: Effect) -> NSAttributedString {
        let font = RaceUI.digits(16 * s, weight: .bold)
        let result = NSMutableAttributedString(string: effect.before, attributes: [.font: font, .foregroundColor: effect.after == nil ? UIColor.white : RaceUI.secondary])
        if let after = effect.after {
            result.append(NSAttributedString(string: " → ", attributes: [.font: RaceUI.digits(13 * s, weight: .medium), .foregroundColor: RaceUI.tertiary]))
            result.append(NSAttributedString(string: after, attributes: [.font: font, .foregroundColor: RaceUI.positive]))
        }
        return result
    }

    private func buy(_ kind: UpgradeKind, name: String, price: Int) {
        guard game.career.save.coins >= price else {
            game.toast(L10n.text("Not enough coins"))
            return
        }
        guard game.career.upgrade(kind) else { return }
        game.playCue(.purchase)
        UIView.transition(with: body, duration: 0.22, options: [.transitionCrossDissolve, .allowUserInteraction]) { self.fill() }
        refreshCoins()
        game.toast(L10n.text("Upgrade installed"))
    }
}
