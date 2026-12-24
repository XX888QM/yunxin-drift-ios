import UIKit
import simd

@MainActor final class RaceReadout: UIView {
    private struct GlyphKey: Hashable {
        let character: Character
        let color: UIColor
    }

    private struct Glyph {
        let image: CGImage?
        let width: CGFloat
    }

    static let bleed: CGFloat = 5
    var font: UIFont { didSet { if font != oldValue { glyphs.removeAll(); setNeedsLayout() } } }
    var alignment = NSTextAlignment.left
    private(set) var text = ""
    private(set) var color = UIColor.white
    private var glyphs = [GlyphKey: Glyph]()
    private var cells = [CALayer]()
    var spoken: String?

    init(font: UIFont, id: String? = nil) {
        self.font = font
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityTraits = .staticText
        accessibilityIdentifier = id
        isAccessibilityElement = id != nil
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var accessibilityLabel: String? {
        get { spoken ?? text }
        set { spoken = newValue }
    }

    func set(_ next: String, color tint: UIColor = .white) {
        guard next != text || tint != color else { return }
        text = next
        color = tint
        setNeedsLayout()
    }

    func prepare(_ characters: String, colors: [UIColor]) {
        for tint in colors { for character in Set(characters) { _ = glyph(character, tint) } }
    }

    var contentWidth: CGFloat { text.reduce(0) { $0 + glyph($1, color).width } }

    override func layoutSubviews() {
        super.layoutSubviews()
        let images = text.map { glyph($0, color) }
        let width = images.reduce(CGFloat.zero) { $0 + $1.width }
        let line = font.lineHeight
        let fit = min(1, bounds.width / max(1, width), bounds.height / max(1, line))
        let scale = max(1, traitCollection.displayScale)
        let spare = bounds.width - width * fit
        var x: CGFloat = alignment == .right ? spare : alignment == .center ? spare / 2 : 0
        let pad = Self.bleed
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        while cells.count < images.count {
            let cell = CALayer()
            cell.contentsScale = scale
            layer.addSublayer(cell)
            cells.append(cell)
        }
        for (index, cell) in cells.enumerated() {
            guard index < images.count else {
                if !cell.isHidden { cell.isHidden = true }
                continue
            }
            let item = images[index]
            let size = CGSize(width: (item.width + pad * 2) * fit, height: (line + pad * 2) * fit)
            let left = ((x - pad * fit) * scale).rounded() / scale
            let top = ((bounds.height - size.height) * scale / 2).rounded() / scale
            let frame = CGRect(origin: CGPoint(x: left, y: top), size: size)
            if cell.isHidden { cell.isHidden = false }
            if cell.frame != frame { cell.frame = frame }
            if cell.contents as AnyObject? !== item.image { cell.contents = item.image }
            x += item.width * fit
        }
        CATransaction.commit()
    }

    private func glyph(_ character: Character, _ tint: UIColor) -> Glyph {
        let key = GlyphKey(character: character, color: tint)
        if let known = glyphs[key] { return known }
        let string = String(character) as NSString
        let size = string.size(withAttributes: [.font: font])
        let pad = Self.bleed
        let canvas = CGSize(width: max(1, size.width) + pad * 2, height: font.lineHeight + pad * 2)
        let font = font
        let image = UIGraphicsImageRenderer(size: canvas).image { renderer in
            renderer.cgContext.setShadow(offset: CGSize(width: 0, height: 1), blur: 3, color: UIColor.black.withAlphaComponent(0.72).cgColor)
            string.draw(at: CGPoint(x: pad, y: pad), withAttributes: [.font: font, .foregroundColor: tint])
        }
        let made = Glyph(image: image.cgImage, width: size.width)
        glyphs[key] = made
        return made
    }
}

@MainActor final class RaceTag: UIView {
    private let picture = CALayer()
    private var shown = ""
    private var tint = UIColor.white
    private let font: UIFont
    private(set) var contentWidth: CGFloat = 0
    var alignment = NSTextAlignment.left { didSet { setNeedsLayout() } }

    init(font: UIFont, id: String? = nil) {
        self.font = font
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityTraits = .staticText
        accessibilityIdentifier = id
        isAccessibilityElement = id != nil
        picture.actions = ["contents": NSNull(), "position": NSNull(), "bounds": NSNull()]
        layer.addSublayer(picture)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var text: String { shown }
    var lineHeight: CGFloat { ceil(font.lineHeight) }

    func set(_ text: String, color: UIColor = .white) {
        guard text != shown || color != tint else { return }
        shown = text
        tint = color
        accessibilityLabel = text
        guard !text.isEmpty else {
            picture.contents = nil
            contentWidth = 0
            return
        }
        let string = text as NSString
        let size = string.size(withAttributes: [.font: font])
        contentWidth = ceil(size.width)
        let font = font
        let image = UIGraphicsImageRenderer(size: CGSize(width: contentWidth + 12, height: ceil(size.height) + 12)).image { renderer in
            renderer.cgContext.setShadow(offset: CGSize(width: 0, height: 1), blur: 3, color: UIColor.black.withAlphaComponent(0.78).cgColor)
            string.draw(at: CGPoint(x: 6, y: 6), withAttributes: [.font: font, .foregroundColor: color])
        }
        picture.contentsScale = image.scale
        picture.contents = image.cgImage
        picture.bounds.size = image.size
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let fit = min(1, bounds.width / max(1, contentWidth))
        picture.setAffineTransform(CGAffineTransform(scaleX: fit, y: fit))
        let half = picture.bounds.width * fit / 2
        let x: CGFloat = alignment == .right ? bounds.width + 6 * fit - half : alignment == .center ? bounds.midX : half - 6 * fit
        picture.position = CGPoint(x: x, y: bounds.midY)
    }
}

struct RaceGearbox {
    private(set) var gear = 0
    private(set) var revs = 0.0

    mutating func update(car: RaceCar, live: Bool, dt: Double) {
        gear = RaceEngineModel.gear(speed: car.speed, topSpeed: car.maximumSpeed, from: gear, braking: car.braking)
        var target = max(0.14, min(1, RaceEngineModel.roadRPM(speed: car.speed, topSpeed: car.maximumSpeed, gear: gear, redline: 1)))
        if live, gear == 0, !car.braking { target = max(target, 0.46) }
        if car.tailLoose { target = min(1, target + 0.12) }
        let rate = target < revs ? 16.0 : 9.0
        revs += (target - revs) * (dt > 0 ? 1 - exp(-dt * rate) : 1)
    }
}

@MainActor final class RaceGauge: UIView {
    private let rail = CALayer()
    private let litRevs = CALayer()
    private let litNitro = CALayer()
    private let speed: RaceReadout
    private let gear: RaceReadout
    private let unit: RaceTag
    private let gearCaption: RaceTag
    private let scale: CGFloat
    private var drawnSize = CGSize.zero
    private var revShare: CGFloat = -1
    private var nitroShare: CGFloat = -1
    private var boosting = false
    private var gearbox = RaceGearbox()
    private var nitroArt: (calm: CGImage?, hot: CGImage?)

    static func size(_ scale: CGFloat) -> CGSize { CGSize(width: 164 * share * scale, height: 78 * share * scale) }
    static let share: CGFloat = 0.80

    init(scale hud: CGFloat) {
        let scale = hud * Self.share
        self.scale = scale
        speed = RaceReadout(font: RaceUI.digits(47 * scale, weight: .black), id: "race.speed")
        gear = RaceReadout(font: RaceUI.digits(20 * scale, weight: .heavy))
        unit = RaceTag(font: .systemFont(ofSize: max(9.5, 10.5 * scale), weight: .bold))
        gearCaption = RaceTag(font: .systemFont(ofSize: max(9.5, 10.5 * scale), weight: .bold))
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        speed.alignment = .center
        gear.alignment = .right
        gearCaption.alignment = .left
        for part in [rail, litRevs, litNitro] {
            part.actions = ["bounds": NSNull(), "position": NSNull(), "contents": NSNull(), "contentsRect": NSNull()]
            layer.addSublayer(part)
        }
        for view in [gear, speed, unit, gearCaption] { addSubview(view) }
        unit.set("km/h", color: RaceUI.glance)
        if L10n.isChinese { gearCaption.set(L10n.text("Gear"), color: RaceUI.glance) }
        speed.prepare("0123456789", colors: [.white, RaceUI.ice])
        gear.prepare("0123456R", colors: [.white])
        speed.set("0")
        gear.set("1")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, s = scale
        speed.frame = CGRect(x: w / 2 - 42 * s, y: 23 * s, width: 84 * s, height: 52 * s)
        let captioned = gearCaption.contentWidth > 0
        gear.frame = CGRect(x: captioned ? 4 * s : 12 * s, y: 44 * s, width: 20 * s, height: 26 * s)
        gearCaption.frame = CGRect(x: 26 * s, y: 51 * s, width: 20 * s, height: 16 * s)
        unit.frame = CGRect(x: w / 2 + 39 * s, y: 51 * s, width: 42 * s, height: 16 * s)
        guard drawnSize != bounds.size, w > 20 else { return }
        drawnSize = bounds.size
        revShare = -1
        nitroShare = -1
        let format = UIGraphicsImageRendererFormat.preferred()
        func art(_ draw: @escaping (CGContext) -> Void) -> CGImage? {
            UIGraphicsImageRenderer(size: bounds.size, format: format).image { draw($0.cgContext) }.cgImage
        }
        let segments = 28
        func revs(_ context: CGContext, color: (Int) -> UIColor) {
            context.setLineWidth(6 * s)
            for index in 0..<segments {
                context.setStrokeColor(color(index).cgColor)
                strokeArc(context, from: (Double(index) + 0.16) / Double(segments), to: (Double(index) + 0.84) / Double(segments), inset: 5 * s)
            }
        }
        let dark = art { [self] context in
            context.setShadow(offset: CGSize(width: 0, height: 1), blur: 4, color: UIColor.black.withAlphaComponent(0.55).cgColor)
            revs(context) { $0 >= segments - 5 ? RaceUI.danger.withAlphaComponent(0.42) : UIColor.white.withAlphaComponent(0.26) }
            context.setLineCap(.round)
            context.setLineWidth(4 * s)
            context.setStrokeColor(UIColor.white.withAlphaComponent(0.20).cgColor)
            strokeArc(context, from: 0.10, to: 0.90, inset: 14 * s)
        }
        let lit = art { context in
            revs(context) { $0 >= segments - 5 ? RaceUI.danger : $0 >= segments - 11 ? RaceUI.accentLight : .white }
        }
        func charge(_ color: UIColor, glow: CGFloat) -> CGImage? {
            art { [self] context in
                context.setShadow(offset: .zero, blur: glow, color: color.withAlphaComponent(0.8).cgColor)
                context.setLineCap(.round)
                context.setLineWidth(4 * s)
                context.setStrokeColor(color.cgColor)
                strokeArc(context, from: 0.10, to: 0.90, inset: 14 * s)
            }
        }
        nitroArt = (charge(RaceUI.ice, glow: 3), charge(.white, glow: 7))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for part in [rail, litRevs, litNitro] {
            part.contentsScale = format.scale
            part.anchorPoint = .zero
            part.frame = bounds
        }
        rail.contents = dark
        litRevs.contents = lit
        litNitro.contents = nitroArt.calm
        CATransaction.commit()
    }

    private func strokeArc(_ context: CGContext, from start: Double, to end: Double, inset: CGFloat) {
        let half = bounds.width / 2 - 5 * scale, rise = 30 * scale
        let radius = (half * half + rise * rise) / (2 * rise)
        let reach = asin(half / radius)
        let center = CGPoint(x: bounds.midX, y: radius + inset)
        let a = -CGFloat.pi / 2 - reach + reach * 2 * CGFloat(start)
        let b = -CGFloat.pi / 2 - reach + reach * 2 * CGFloat(end)
        context.beginPath()
        context.addArc(center: center, radius: radius, startAngle: a, endAngle: b, clockwise: false)
        context.strokePath()
    }

    private func crop(_ part: CALayer, from: CGFloat, to share: CGFloat) {
        let reach = from + (1 - from * 2) * share
        part.contentsRect = CGRect(x: 0, y: 0, width: reach, height: 1)
        part.bounds = CGRect(x: 0, y: 0, width: bounds.width * reach, height: bounds.height)
        part.position = .zero
    }

    func reset() { gearbox = RaceGearbox() }

    func update(_ car: RaceCar, live: Bool, dt: Double) {
        guard drawnSize != .zero else { return }
        gearbox.update(car: car, live: live, dt: dt)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let revs = CGFloat(car.boosting ? min(1, gearbox.revs + 0.1) : gearbox.revs)
        if abs(revs - revShare) > 0.004 {
            revShare = revs
            crop(litRevs, from: 0, to: revs)
        }
        let charge = CGFloat(min(1, max(0, car.nitro)))
        if abs(charge - nitroShare) > 0.003 {
            nitroShare = charge
            litNitro.isHidden = charge < 0.012
            crop(litNitro, from: 0.10, to: charge)
        }
        if boosting != car.boosting {
            boosting = car.boosting
            litNitro.contents = boosting ? nitroArt.hot : nitroArt.calm
        }
        CATransaction.commit()
    }

    func updateText(_ car: RaceCar) {
        speed.set("\(Int(car.speed * 3.6))", color: car.boosting ? RaceUI.ice : .white)
        let reversing = simd_dot(car.velocity, car.forward) < -0.4
        gear.set(reversing ? "R" : "\(gearbox.gear + 1)")
    }
}

@MainActor final class RaceDriftReadout: UIView {
    enum State: Equatable { case idle, sliding, chain, banked }

    private let score: RaceReadout
    private let factor: RaceReadout
    private let angle: RaceReadout
    private let note: RaceTag
    private let rail = CALayer()
    private let fuse = CALayer()
    private let scale: CGFloat
    private(set) var state = State.idle
    private var shownCombo = 1
    private var bankedUntil = 0.0
    private var lastBanked = 0.0
    private var raceID: UUID?
    private var spokenScore = ""

    static func size(_ scale: CGFloat) -> CGSize { CGSize(width: 330 * scale, height: 84 * scale) }

    init(scale: CGFloat) {
        self.scale = scale
        score = RaceReadout(font: RaceUI.digits(48 * scale, weight: .black))
        factor = RaceReadout(font: RaceUI.digits(28 * scale, weight: .black))
        angle = RaceReadout(font: RaceUI.digits(24 * scale, weight: .bold))
        note = RaceTag(font: .systemFont(ofSize: 13 * scale, weight: .bold))
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .staticText
        accessibilityIdentifier = "race.chain"
        score.alignment = .center
        angle.alignment = .right
        note.alignment = .center
        rail.backgroundColor = UIColor.black.withAlphaComponent(0.36).cgColor
        fuse.backgroundColor = UIColor.white.cgColor
        for part in [rail, fuse] {
            part.cornerRadius = 2 * scale
            part.actions = ["bounds": NSNull(), "position": NSNull(), "backgroundColor": NSNull(), "opacity": NSNull()]
            layer.addSublayer(part)
        }
        for view in [angle, factor, score, note] { addSubview(view) }
        score.prepare("0123456789,+", colors: [.white, RaceUI.gold, RaceUI.positive])
        factor.prepare("×12345", colors: [RaceUI.accentLight, RaceUI.gold])
        angle.prepare("0123456789°", colors: [.white])
        alpha = 0
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var accessibilityLabel: String? {
        get { state == .idle ? nil : spokenScore }
        set { spokenScore = newValue ?? "" }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let s = scale, w = bounds.width
        score.frame = CGRect(x: w / 2 - 95 * s, y: 0, width: 190 * s, height: 52 * s)
        note.frame = CGRect(x: 0, y: 62 * s, width: w, height: 18 * s)
        placeSides()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rail.bounds = CGRect(x: 0, y: 0, width: 190 * s, height: 4 * s)
        rail.position = CGPoint(x: w / 2, y: 57 * s)
        fuse.bounds.size.height = 4 * s
        fuse.position = rail.position
        CATransaction.commit()
    }

    private func placeSides() {
        let s = scale, w = bounds.width
        let half = min(95 * s, score.contentWidth / 2)
        factor.bounds = CGRect(x: 0, y: 0, width: 46 * s, height: 34 * s)
        factor.center = CGPoint(x: w / 2 + half + 10 * s + 23 * s, y: 29 * s)
        angle.frame = CGRect(x: w / 2 - half - 10 * s - 52 * s, y: 14 * s, width: 52 * s, height: 30 * s)
    }

    func update(_ race: RaceSimulation, reduceMotion: Bool) {
        if raceID != race.id {
            raceID = race.id
            lastBanked = race.lastChainScore
            bankedUntil = 0
            shownCombo = 1
        }
        let sliding = race.player.tailLoose && abs(race.player.slip) > 0.15 && race.player.speed > 7
        let degrees = Int((abs(race.player.slip) * 180 / .pi).rounded())
        if race.lastChainScore != lastBanked {
            lastBanked = race.lastChainScore
            if lastBanked >= 25 { bankedUntil = race.elapsed + 1.5 }
        }
        let next: State = race.chainScore >= 25 ? .chain : race.elapsed < bankedUntil ? .banked : sliding ? .sliding : .idle
        let changed = next != state
        state = next
        switch next {
        case .idle:
            break
        case .sliding:
            score.set("\(degrees)°")
            angle.set("")
            factor.set("")
            note.set(changed || note.text.isEmpty ? L10n.text("Slip angle") : note.text, color: RaceUI.secondary)
            accessibilityLabel = L10n.text("SLIP ANGLE  %ld°", degrees)
        case .chain:
            let hot = race.combo >= 4
            let total = RaceUI.grouped(Int(race.chainScore))
            score.set(total, color: hot ? RaceUI.gold : .white)
            angle.set(sliding ? "\(degrees)°" : "")
            factor.set("×\(race.combo)", color: hot ? RaceUI.gold : RaceUI.accentLight)
            note.set("")
            accessibilityLabel = "\(degrees)° " + L10n.text("CHAIN ×%ld  +%ld", race.combo, Int(race.chainScore))
        case .banked:
            let tint = race.chainCut ? RaceUI.gold : RaceUI.positive
            score.set("+" + RaceUI.grouped(Int(lastBanked)), color: tint)
            angle.set("")
            factor.set("")
            note.set(L10n.text(race.chainCut ? "Rail hit: only a quarter kept" : "Drift banked"), color: tint)
            accessibilityLabel = L10n.text("BANKED +%ld", Int(lastBanked))
        }
        placeSides()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let share = CGFloat(min(1, max(0, race.chainRemaining)))
        fuse.bounds.size.width = 190 * scale * share
        fuse.backgroundColor = (share < 0.34 ? RaceUI.danger : race.combo >= 4 ? RaceUI.gold : RaceUI.accentLight).cgColor
        rail.opacity = next == .chain ? 1 : 0
        fuse.opacity = next == .chain ? 1 : 0
        CATransaction.commit()
        if next == .chain, race.combo > shownCombo, !reduceMotion { pop(factor.layer, from: 1.9) }
        shownCombo = next == .chain ? race.combo : 1
        guard changed else { return }
        layer.removeAnimation(forKey: "bank")
        if next == .banked, !race.chainCut, !reduceMotion { pop(score.layer, from: 1.28) }
        if next == .idle {
            RaceUI.animate(0.22, reduced: reduceMotion) {
                self.alpha = 0
                if !reduceMotion { self.transform = CGAffineTransform(translationX: 0, y: -14) }
            }
        } else {
            transform = .identity
            RaceUI.animate(0.14, reduced: reduceMotion) { self.alpha = 1 }
        }
    }

    private func pop(_ target: CALayer, from size: CGFloat) {
        let spring = CASpringAnimation(keyPath: "transform.scale")
        spring.fromValue = size
        spring.toValue = 1
        spring.damping = 15
        spring.stiffness = 320
        spring.duration = spring.settlingDuration
        target.add(spring, forKey: "pop")
    }
}

@MainActor final class RaceRunningOrder: UIView {
    private final class Row: UIView {
        let place: RaceReadout
        let name: RaceTag
        let gap: RaceReadout
        let mark = UIView()

        init(scale: CGFloat) {
            place = RaceReadout(font: RaceUI.digits(14 * scale, weight: .heavy))
            name = RaceTag(font: .systemFont(ofSize: 12.5 * scale, weight: .bold))
            gap = RaceReadout(font: RaceUI.digits(13.5 * scale, weight: .bold))
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            mark.backgroundColor = RaceUI.accent
            mark.layer.cornerRadius = 1.5 * scale
            gap.alignment = .right
            for view in [mark, place, name, gap] { addSubview(view) }
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        func arrange(scale s: CGFloat) {
            mark.frame = CGRect(x: 0, y: 3 * s, width: 3 * s, height: bounds.height - 6 * s)
            place.frame = CGRect(x: 9 * s, y: 0, width: 12 * s, height: bounds.height)
            name.frame = CGRect(x: 27 * s, y: 0, width: bounds.width - 78 * s, height: bounds.height)
            gap.frame = CGRect(x: bounds.width - 48 * s, y: 0, width: 48 * s, height: bounds.height)
        }
    }

    private var rows = [Row]()
    private var places = [Int]()
    private var gaps = [Double]()
    private let scale: CGFloat
    static func size(_ scale: CGFloat) -> CGSize { CGSize(width: 156 * scale, height: 80 * scale) }

    init(scale: CGFloat) {
        self.scale = scale
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .staticText
        accessibilityIdentifier = "race.order"
        rows = (0..<4).map { _ in Row(scale: scale) }
        rows.forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func install(names: [String]) {
        places = Array(repeating: 0, count: rows.count)
        gaps = Array(repeating: 0, count: rows.count)
        for (index, row) in rows.enumerated() {
            let mine = index == 0
            row.isHidden = index >= names.count
            row.mark.isHidden = !mine
            if index < names.count { row.name.set(names[index], color: mine ? .white : RaceUI.glance) }
            row.place.prepare("1234", colors: [.white, RaceUI.glance])
            row.gap.prepare("0123456789.s", colors: [RaceUI.glance])
        }
    }

    func update(_ race: RaceSimulation, reduceMotion: Bool) {
        guard places.count == rows.count else { return }
        let rivals = race.track.rivals
        let height = 20 * scale
        var spoken = [String]()
        for standing in race.standings {
            let index = standing.name.map { name in 1 + (rivals.firstIndex { $0.name == name } ?? 0) } ?? 0
            guard rows.indices.contains(index) else { continue }
            let place = standing.place
            let row = rows[index]
            let slot = CGRect(x: 0, y: CGFloat(place - 1) * height, width: bounds.width, height: height)
            if places[index] == 0 || reduceMotion {
                row.frame = slot
                row.arrange(scale: scale)
            } else if places[index] != place {
                RaceUI.animate(0.34) { row.frame = slot }
            }
            places[index] = place
            row.place.set("\(place)", color: index == 0 ? .white : RaceUI.glance)
            if index > 0 {
                let seconds = min(99, abs(standing.gap))
                gaps[index] += (seconds - gaps[index]) * (gaps[index] == 0 ? 1 : 0.35)
                row.gap.set(standing.finishTime != nil ? "" : String(format: "%.1fs", gaps[index]), color: RaceUI.glance)
            }
            spoken.append("\(place) \(row.name.text)")
        }
        accessibilityLabel = spoken.sorted().joined(separator: ", ")
    }
}

@MainActor final class RaceCallouts: UIView {
    private final class Slip: UIView {
        let mark = UIView()
        let text: RaceTag
        var turn = 0
        init(scale: CGFloat) {
            text = RaceTag(font: .systemFont(ofSize: 19 * scale, weight: .heavy))
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            mark.backgroundColor = RaceUI.accent
            addSubview(mark)
            addSubview(text)
            alpha = 0
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    }

    private let slips: [Slip]
    private let scale: CGFloat
    private var cursor = 0
    private var last = [String: CFTimeInterval]()

    init(scale: CGFloat) {
        self.scale = scale
        slips = (0..<3).map { _ in Slip(scale: scale) }
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        slips.forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var idle: Bool { slips.allSatisfy { $0.alpha == 0 } }

    func clear() {
        last.removeAll()
        for slip in slips { slip.layer.removeAllAnimations(); slip.alpha = 0 }
    }

    func show(_ message: String, color: UIColor = .white, reduceMotion: Bool) {
        let now = CACurrentMediaTime()
        if let seen = last[message], now - seen < 1.1 { return }
        last[message] = now
        for slip in slips where slip.alpha > 0 {
            RaceUI.animate(0.24, reduced: reduceMotion) { slip.center.y += 28 * self.scale }
        }
        let slip = slips[cursor]
        cursor = (cursor + 1) % slips.count
        slip.layer.removeAllAnimations()
        slip.turn += 1
        let turn = slip.turn
        slip.transform = .identity
        slip.text.set(message, color: color)
        slip.mark.backgroundColor = color == .white ? RaceUI.accent : color
        let height = slip.text.lineHeight
        let width = slip.text.contentWidth + 14 * scale
        slip.frame = CGRect(x: (bounds.width - width) / 2, y: 0, width: width, height: height)
        slip.mark.transform = .identity
        slip.mark.frame = CGRect(x: 0, y: height * 0.16, width: 4 * scale, height: height * 0.68)
        slip.mark.transform = CGAffineTransform(a: 1, b: 0, c: -0.22, d: 1, tx: 0, ty: 0)
        slip.text.frame = CGRect(x: 14 * scale, y: 0, width: width - 14 * scale, height: height)
        slip.alpha = 0
        if !reduceMotion { slip.transform = CGAffineTransform(translationX: 46 * scale, y: 0) }
        RaceUI.animate(0.30, reduced: reduceMotion) {
            slip.alpha = 1
            slip.transform = .identity
        }
        RaceUI.animate(0.24, delay: 1.15, reduced: reduceMotion) {
            guard slip.turn == turn else { return }
            slip.alpha = 0
            if !reduceMotion { slip.transform = CGAffineTransform(translationX: -34 * self.scale, y: 0) }
        }
        UIAccessibility.post(notification: .announcement, argument: message)
    }
}

@MainActor final class RaceBanner: UIView {
    private let band = CAGradientLayer()
    private let feather = CAGradientLayer()
    private let title: UILabel
    private let detail: UILabel
    private let mark: UIImageView
    private var generation = 0
    private(set) var showing = false
    var note: String { detail.text ?? "" }
    private let scale: CGFloat

    init(scale: CGFloat) {
        self.scale = scale
        title = UILabel()
        detail = UILabel()
        mark = RaceUI.symbol("flag")
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        band.startPoint = CGPoint(x: 0, y: 0.5)
        band.endPoint = CGPoint(x: 1, y: 0.5)
        band.colors = [0, 0.64, 0.64, 0].map { UIColor(red: 0.03, green: 0.035, blue: 0.045, alpha: $0).cgColor }
        band.locations = [0, 0.22, 0.78, 1]
        feather.colors = [0, 1, 1, 0].map { UIColor.black.withAlphaComponent($0).cgColor }
        feather.locations = [0, 0.24, 0.76, 1]
        band.mask = feather
        layer.addSublayer(band)
        title.font = RaceUI.digits(34 * scale, weight: .black)
        detail.font = RaceUI.digits(16 * scale, weight: .bold)
        detail.textColor = RaceUI.secondary
        for label in [title, detail] {
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.6
            addSubview(label)
        }
        addSubview(mark)
        alpha = 0
        accessibilityIdentifier = "race.banner"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        band.frame = bounds.insetBy(dx: 0, dy: -bounds.height * 0.18)
        feather.frame = band.bounds
        let s = scale
        let single = (detail.text ?? "").isEmpty
        let line = title.font.lineHeight
        let block = single ? line : line + detail.font.lineHeight
        let top = (bounds.height - block) / 2
        let icon: CGFloat = mark.isHidden ? 0 : 28 * s
        let width = min(bounds.width * 0.84 - icon, ceil(title.intrinsicContentSize.width))
        title.frame = CGRect(x: bounds.midX - width / 2 + (icon > 0 ? icon / 2 + 5 * s : 0), y: top, width: width, height: line)
        mark.frame = CGRect(x: title.frame.minX - icon - 10 * s, y: title.frame.midY - icon / 2, width: icon, height: icon)
        detail.frame = CGRect(x: bounds.width * 0.08, y: top + line, width: bounds.width * 0.84, height: single ? 0 : detail.font.lineHeight)
    }

    func show(_ heading: String, detail line: String = "", icon: String? = nil, color: UIColor = .white,
              hold: Double?, reduceMotion: Bool) {
        generation += 1
        let mine = generation
        showing = true
        title.text = heading
        title.textColor = color
        detail.text = line
        mark.isHidden = icon == nil
        mark.image = icon.flatMap(RaceUI.icon)
        mark.tintColor = color
        setNeedsLayout()
        layoutIfNeeded()
        if !reduceMotion, alpha < 0.1 {
            title.transform = CGAffineTransform(translationX: 60 * scale, y: 0)
            detail.transform = CGAffineTransform(translationX: -40 * scale, y: 0)
        }
        RaceUI.animate(0.42, reduced: reduceMotion) {
            self.alpha = 1
            self.title.transform = .identity
            self.detail.transform = .identity
        }
        UIAccessibility.post(notification: .announcement, argument: [heading, line].filter { !$0.isEmpty }.joined(separator: ", "))
        guard let hold else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + hold) { [weak self] in
            guard let self, self.generation == mine else { return }
            self.hide(reduceMotion: reduceMotion)
        }
    }

    func hide(reduceMotion: Bool) {
        generation += 1
        showing = false
        RaceUI.animate(0.22, reduced: reduceMotion) { self.alpha = 0 }
    }
}

@MainActor final class RaceStartLights: UIView {
    private let housing = UIView()
    private var lamps = [CALayer]()
    private let go: UILabel
    private let scale: CGFloat
    private var art = [Int: CGImage]()
    private var lit = -1
    private var goUntil = 0.0

    static func size(_ scale: CGFloat) -> CGSize { CGSize(width: 268 * scale, height: 88 * scale) }

    init(scale: CGFloat) {
        self.scale = scale
        go = UILabel()
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        housing.backgroundColor = UIColor(red: 0.04, green: 0.045, blue: 0.055, alpha: 0.86)
        housing.layer.cornerCurve = .continuous
        housing.layer.cornerRadius = 26 * scale
        RaceUI.shade(housing, opacity: 0.45, radius: 18, y: 10)
        addSubview(housing)
        for (key, color) in [(0, UIColor(red: 0.17, green: 0.18, blue: 0.20, alpha: 1)), (1, UIColor(red: 1, green: 0.16, blue: 0.10, alpha: 1)),
                             (2, UIColor(red: 0.22, green: 1, blue: 0.45, alpha: 1))] { art[key] = lamp(color, glowing: key > 0) }
        for _ in 0..<3 {
            let layer = CALayer()
            layer.contentsScale = UIScreen.main.scale
            layer.contents = art[0]
            layer.actions = ["contents": NSNull()]
            housing.layer.addSublayer(layer)
            lamps.append(layer)
        }
        go.text = L10n.text("GO")
        go.font = RaceUI.digits(84 * scale, weight: .black)
        go.textColor = .white
        go.textAlignment = .center
        go.alpha = 0
        RaceUI.shade(go, opacity: 0.5, radius: 14, y: 4)
        addSubview(go)
        alpha = 0
        isAccessibilityElement = true
        accessibilityTraits = .staticText
        accessibilityIdentifier = "race.lights"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func lamp(_ color: UIColor, glowing: Bool) -> CGImage? {
        let side = 96 * scale
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { renderer in
            let context = renderer.cgContext
            let center = CGPoint(x: side / 2, y: side / 2), radius = 28 * scale
            let space = CGColorSpaceCreateDeviceRGB()
            if glowing, let halo = CGGradient(colorsSpace: space, colors: [color.withAlphaComponent(0.55).cgColor, color.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1]) {
                context.drawRadialGradient(halo, startCenter: center, startRadius: radius * 0.7, endCenter: center, endRadius: side / 2, options: [])
            }
            context.setFillColor(UIColor(white: 0.02, alpha: 1).cgColor)
            context.fillEllipse(in: CGRect(x: center.x - radius - 3, y: center.y - radius - 3, width: radius * 2 + 6, height: radius * 2 + 6))
            let disc = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            context.saveGState()
            context.addEllipse(in: disc)
            context.clip()
            let core = glowing ? UIColor.white.withAlphaComponent(0.95) : UIColor(white: 0.30, alpha: 1)
            if let lens = CGGradient(colorsSpace: space, colors: [core.cgColor, color.cgColor, color.withAlphaComponent(0.86).cgColor] as CFArray, locations: [0, glowing ? 0.46 : 0.6, 1]) {
                context.drawRadialGradient(lens, startCenter: CGPoint(x: center.x - radius * 0.18, y: center.y - radius * 0.24), startRadius: 0,
                                           endCenter: center, endRadius: radius, options: [])
            }
            context.setFillColor(UIColor.black.withAlphaComponent(glowing ? 0.10 : 0.22).cgColor)
            let pitch = 6 * scale
            var y = disc.minY
            while y < disc.maxY {
                var x = disc.minX
                while x < disc.maxX {
                    context.fillEllipse(in: CGRect(x: x, y: y, width: pitch * 0.34, height: pitch * 0.34))
                    x += pitch
                }
                y += pitch
            }
            context.restoreGState()
        }.cgImage
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        housing.frame = bounds
        for (index, lamp) in lamps.enumerated() {
            lamp.bounds = CGRect(x: 0, y: 0, width: 96 * scale, height: 96 * scale)
            lamp.position = CGPoint(x: bounds.midX + CGFloat(index - 1) * 80 * scale, y: bounds.midY)
        }
        go.bounds = CGRect(x: 0, y: 0, width: 420 * scale, height: 110 * scale)
        go.center = CGPoint(x: bounds.midX, y: bounds.midY + 6 * scale)
    }

    func reset() {
        lit = -1
        goUntil = 0
        alpha = 0
        go.alpha = 0
        go.transform = .identity
        housing.alpha = 1
        housing.transform = .identity
        for lamp in lamps { lamp.contents = art[0] }
    }

    func update(_ race: RaceSimulation, reduceMotion: Bool) {
        let now = CACurrentMediaTime()
        let count: Int
        if race.phase == .countdown {
            count = min(3, max(1, 4 - Int(race.countdown.rounded(.up))))
        } else {
            if (1...3).contains(lit) { goUntil = now + 1.3 }
            count = race.phase == .racing && now < goUntil ? 4 : 0
        }
        guard count != lit else { return }
        let started = lit > 0
        lit = count
        switch count {
        case 1...3:
            accessibilityLabel = "\(4 - count)"
            for (index, lamp) in lamps.enumerated() { lamp.contents = art[index < count ? 1 : 0] }
            go.alpha = 0
            housing.alpha = 1
            if alpha < 1 {
                if !reduceMotion { housing.transform = CGAffineTransform(translationX: 0, y: -60 * scale) }
                RaceUI.animate(0.34, reduced: reduceMotion) { self.alpha = 1; self.housing.transform = .identity }
            }
        case 4 where started:
            accessibilityLabel = L10n.text("GO")
            for lamp in lamps { lamp.contents = art[2] }
            go.transform = reduceMotion ? .identity : CGAffineTransform(scaleX: 0.55, y: 0.55)
            RaceUI.animate(0.26, reduced: reduceMotion) {
                self.go.alpha = 1
                self.go.transform = .identity
            }
            RaceUI.animate(0.24, delay: 0.16, reduced: reduceMotion) {
                self.housing.alpha = 0
                if !reduceMotion { self.housing.transform = CGAffineTransform(translationX: 0, y: -46 * self.scale) }
            }
            RaceUI.animate(0.30, delay: 0.75, reduced: reduceMotion) {
                guard self.lit == 4 || self.lit == 0 else { return }
                self.go.alpha = 0
                if !reduceMotion { self.go.transform = CGAffineTransform(scaleX: 1.7, y: 1.7) }
            }
        default:
            accessibilityLabel = nil
            RaceUI.animate(0.16, reduced: reduceMotion) { self.alpha = 0 }
        }
    }
}

@MainActor final class RaceHintBubble: UIView {
    private let bubble = UIView()
    private let tail = CAShapeLayer()
    private let label: UILabel
    private(set) var shown: String?

    override init(frame: CGRect) {
        label = UILabel()
        super.init(frame: frame)
        isUserInteractionEnabled = false
        bubble.backgroundColor = UIColor(red: 0.95, green: 0.96, blue: 0.975, alpha: 0.97)
        bubble.layer.cornerCurve = .continuous
        bubble.layer.cornerRadius = 13
        RaceUI.shade(self, opacity: 0.35, radius: 14, y: 6)
        tail.fillColor = bubble.backgroundColor?.cgColor
        layer.addSublayer(tail)
        addSubview(bubble)
        label.font = RaceUI.font(.strong)
        label.textColor = RaceUI.ink
        label.numberOfLines = 2
        label.textAlignment = .center
        label.accessibilityIdentifier = "race.guidance"
        addSubview(label)
        alpha = 0
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var text: String? { label.text }

    static let longest: CGFloat = 70

    static func reach(from spot: CGRect, to target: CGRect) -> CGFloat {
        hypot(max(0, target.minX - spot.maxX, spot.minX - target.maxX), max(0, target.minY - spot.maxY, spot.minY - target.maxY))
    }

    func size(for message: String, within limit: CGRect) -> CGSize {
        label.text = message
        let widest = min(250 * RaceUI.scale, max(150, limit.width * 0.40))
        let size = label.sizeThatFits(CGSize(width: widest, height: 200))
        return CGSize(width: ceil(min(widest, size.width)) + 28, height: ceil(size.height) + 18)
    }

    func show(_ message: String, in spot: CGRect, toward target: CGRect, reduceMotion: Bool) {
        guard shown != message else { return }
        shown = message
        label.text = message
        transform = .identity
        frame = spot
        let width = spot.width, height = spot.height
        let dx = max(target.minX - spot.maxX, spot.minX - target.maxX), dy = target.minY - spot.maxY
        let onRight = target.midX > spot.midX, below = dy >= dx
        let path = UIBezierPath()
        if below {
            let base = min(width - 22, max(22, target.midX - spot.minX))
            let lean = min(9, max(-9, target.midX - spot.minX - base))
            path.move(to: CGPoint(x: base - 9, y: height - 1))
            path.addLine(to: CGPoint(x: base + lean, y: height + 9))
            path.addLine(to: CGPoint(x: base + 9, y: height - 1))
        } else {
            let base = min(height - 16, max(16, target.midY - spot.minY)), edge = onRight ? width - 1 : 1
            let across = target.midX - spot.minX - edge, down = target.midY - spot.minY - base, length = max(1, hypot(across, down))
            path.move(to: CGPoint(x: edge, y: base - 9))
            path.addLine(to: CGPoint(x: edge + across / length * 13, y: base + down / length * 13))
            path.addLine(to: CGPoint(x: edge, y: base + 9))
        }
        path.close()
        tail.path = path.cgPath
        tail.isHidden = Self.reach(from: spot, to: target) > Self.longest
        bubble.frame = bounds
        label.frame = bounds.insetBy(dx: 14, dy: 9)
        isHidden = false
        if !reduceMotion { transform = below ? CGAffineTransform(translationX: 0, y: 10) : CGAffineTransform(translationX: onRight ? -12 : 12, y: 0) }
        RaceUI.animate(0.34, reduced: reduceMotion) {
            self.alpha = 1
            self.transform = .identity
        }
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    func hide(reduceMotion: Bool) {
        guard shown != nil else { return }
        shown = nil
        RaceUI.animate(0.2, reduced: reduceMotion) { self.alpha = 0 } completion: {
            if self.shown == nil { self.isHidden = true }
        }
    }
}
