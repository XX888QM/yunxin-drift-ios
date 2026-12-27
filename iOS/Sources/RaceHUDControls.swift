import UIKit

struct RaceSteeringSetup: Equatable {
    enum Method: Int, CaseIterable { case buttons, slider }
    enum Feel: Int, CaseIterable {
        case gentle, standard, sharp
        var gain: Double { [0.82, 1, 1.2][rawValue] }
    }

    var method = Method.buttons
    var feel = Feel.standard
    var leftHanded = false

    init() {}

    init(store: UserDefaults) {
        method = Method(rawValue: store.integer(forKey: "race.steering")) ?? .buttons
        feel = store.object(forKey: "race.steeringFeel").flatMap { $0 as? Int }.flatMap(Feel.init) ?? .standard
        leftHanded = store.bool(forKey: "race.leftHanded")
    }

    func save(to store: UserDefaults) {
        store.set(method.rawValue, forKey: "race.steering")
        store.set(feel.rawValue, forKey: "race.steeringFeel")
        store.set(leftHanded, forKey: "race.leftHanded")
    }
}

@MainActor final class RaceControls: UIView {
    enum Action: Hashable { case left, right, gas, brake, drift, nitro }
    fileprivate enum DriftPress: Hashable { case keyboard, button, finger(ObjectIdentifier) }

    var automaticThrottle = true { didSet { if automaticThrottle != oldValue { setNeedsLayout() } } }
    var setup = RaceSteeringSetup() {
        didSet {
            guard setup != oldValue else { return }
            releaseAll()
            setNeedsLayout()
        }
    }
    var forwardSpeed = 0.0
    var onUserInteraction: (() -> Void)?
    var onLessonMatch: (() -> Void)?
    private var touchHeld = Set<Action>()
    private var gestureHeld = Set<Action>()
    private var keyboardHeld = Set<Action>()
    private var showingLesson = false
    private var lessonTarget = Set<Action>()
    private var lessonMatched = false
    fileprivate var waitingForLesson: Bool { !lessonTarget.isEmpty }
    fileprivate var pendingDrift = Set<DriftPress>()
    private var pads = [Action: RacePad]()
    private var frames = [Action: CGRect]()
    private let slider = RaceSteeringSlider()
    private var sliderValue = 0.0
    private var reduceMotion = UIAccessibility.isReduceMotionEnabled
    private lazy var padGesture = RacePadGestureRecognizer(controls: self)

    static func touchSteeringScale(for speed: Double) -> Double {
        RaceInput.touchSteeringScale(for: speed)
    }

    var input: RaceInput {
        guard !showingLesson else { return RaceInput() }
        let touchAxis = (touchHeld.contains(.left) || gestureHeld.contains(.left) ? 1.0 : 0)
            - (touchHeld.contains(.right) || gestureHeld.contains(.right) ? 1.0 : 0)
        let keyLeft = keyboardHeld.contains(.left), keyRight = keyboardHeld.contains(.right)
        let keyboardAxis = (keyLeft ? 1.0 : 0) - (keyRight ? 1.0 : 0)
        let reach = Self.touchSteeringScale(for: forwardSpeed)
        let touch = setup.method == .slider ? sliderValue * min(1, reach * 1.2) : touchAxis * min(1, reach * setup.feel.gain)
        let braking = isPressed(.brake)
        let gas = isPressed(.gas)
        let assisted = (keyLeft || keyRight) ? keyboardAxis != 0 && touch == 0 : abs(touch) > 0.45
        return RaceInput(steering: min(1, max(-1, touch + keyboardAxis)),
                         throttle: !braking && (automaticThrottle || gas) ? 1 : 0,
                         brake: braking ? 1 : 0, drift: isPressed(.drift), nitro: isPressed(.nitro),
                         automaticThrottle: automaticThrottle && !gas && !braking,
                         steeringButton: assisted)
    }

    func consumeInput() -> RaceInput {
        var next = input
        if !pendingDrift.isEmpty {
            if next.brake == 0 { next.drift = true }
            pendingDrift.removeAll(keepingCapacity: true)
        }
        return next
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        addSubview(slider)
        for (action, title, id) in [(Action.left, "Steer left", "drive.left"), (.right, "Steer right", "drive.right"),
                                    (.brake, "Brake", "drive.brake"), (.gas, "Gas", "drive.gas"),
                                    (.drift, "Drift", "drive.drift"), (.nitro, "Nitro", "drive.nitro")] {
            let pad = RacePad(action)
            pad.isAccessibilityElement = true
            pad.accessibilityIdentifier = id
            pad.accessibilityLabel = L10n.text(title)
            pad.reduceMotion = reduceMotion
            addSubview(pad)
            pads[action] = pad
        }
        addGestureRecognizer(padGesture)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func frame(of action: Action) -> CGRect { action == .gas && automaticThrottle ? .zero : frames[action] ?? .zero }

    func isLessonLit(_ action: Action) -> Bool { showingLesson && pads[action]?.isSelected == true }

    func showLessonInput(_ input: RaceInput?, waiting: Bool = false) {
        var target = Set<Action>()
        if waiting, let input {
            if input.steering > 0 { target.insert(.left) }
            if input.steering < 0 { target.insert(.right) }
            if input.brake > 0 { target.insert(.brake) }
            if input.drift { target.insert(.drift) }
        }
        if showingLesson != (input != nil) || lessonTarget != target {
            releaseAll()
            showingLesson = input != nil
            lessonTarget = target
            padGesture.isEnabled = !showingLesson || waitingForLesson
            for pad in pads.values where pad.isLesson != showingLesson { pad.isLesson = showingLesson }
        }
        guard let input else { return }
        func light(_ action: Action, _ pressed: Bool) {
            guard let pad = pads[action], pad.isSelected != pressed else { return }
            pad.isSelected = pressed
        }
        light(.left, input.steering > 0)
        light(.right, input.steering < 0)
        light(.brake, input.brake > 0)
        light(.drift, input.drift)
    }

    private func matchLesson() {
        guard waitingForLesson, !lessonMatched,
              touchHeld.union(keyboardHeld).union(gestureHeld) == lessonTarget else { return }
        lessonMatched = true
        onLessonMatch?()
    }

    fileprivate func activateLessonPad(_ action: Action) -> Bool {
        guard lessonTarget.contains(action), !lessonMatched else { return false }
        set(action, pressed: !touchHeld.contains(action))
        return true
    }

    func refreshReduceMotion(_ enabled: Bool = UIAccessibility.isReduceMotionEnabled) {
        guard enabled != reduceMotion else { return }
        reduceMotion = enabled
        slider.reduceMotion = enabled
        for pad in pads.values { pad.reduceMotion = enabled }
    }

    func set(_ action: Action, pressed: Bool, keyboard: Bool = false) {
        guard !showingLesson || waitingForLesson else { return }
        let newPress = pressed && !(keyboard ? keyboardHeld : touchHeld).contains(action)
        if !showingLesson, newPress, action == .drift, !isPressed(.brake) {
            pendingDrift.insert(keyboard ? .keyboard : .button)
        }
        if pressed, action == .brake { pendingDrift.removeAll(keepingCapacity: true) }
        if keyboard {
            if pressed { keyboardHeld.insert(action) } else { keyboardHeld.remove(action) }
        } else if pressed {
            touchHeld.insert(action)
        } else {
            touchHeld.remove(action)
        }
        updatePad(action)
        if newPress { matchLesson() }
    }

    func pressKeys(_ actions: Set<Action>) {
        guard waitingForLesson else {
            for action in actions { set(action, pressed: true, keyboard: true) }
            return
        }
        let fresh = actions.subtracting(keyboardHeld)
        guard !fresh.isEmpty else { return }
        keyboardHeld.formUnion(fresh)
        fresh.forEach(updatePad)
        matchLesson()
    }

    func setNitroState(charge: Double, boosting: Bool) {
        pads[.nitro]?.setCharge(charge.isFinite ? min(1, max(0, charge)) : 0, boosting: boosting)
    }

    func releaseKeyboard() {
        pendingDrift.remove(.keyboard)
        let held = keyboardHeld
        keyboardHeld.removeAll()
        held.forEach(updatePad)
    }

    func releaseAll() {
        if showingLesson {
            lessonTarget.removeAll()
            lessonMatched = false
            padGesture.isEnabled = false
            for pad in pads.values { pad.isSelected = false }
        }
        pendingDrift.removeAll(keepingCapacity: true)
        let held = touchHeld.union(gestureHeld).union(keyboardHeld)
        touchHeld.removeAll()
        gestureHeld.removeAll()
        keyboardHeld.removeAll()
        padGesture.clearAllTouches()
        steer(to: nil)
        held.forEach(updatePad)
    }

    fileprivate func updateGestureActions(_ actions: Set<Action>, beganNewTouch: Bool) {
        if beganNewTouch { onUserInteraction?() }
        let changed = gestureHeld.symmetricDifference(actions)
        gestureHeld = actions
        if showingLesson || isPressed(.brake) { pendingDrift.removeAll(keepingCapacity: true) }
        changed.forEach(updatePad)
        if waitingForLesson, !changed.isDisjoint(with: actions) { matchLesson() }
    }

    var sliderReach: CGFloat { slider.travel / CGFloat(setup.feel.gain) }

    func steer(to travel: CGFloat?) {
        let share = travel.map { min(1, max(-1, Double($0 / max(1, sliderReach)))) } ?? 0
        sliderValue = -(share < 0 ? -1 : 1) * pow(abs(share), 1.2)
        slider.show(share, held: travel != nil)
    }

    func isSteering(at point: CGPoint) -> Bool {
        guard let left = frames[.left], let right = frames[.right] else { return false }
        return left.union(right).insetBy(dx: -16, dy: -22).contains(point)
    }

    func action(at point: CGPoint) -> Action? {
        if isSteering(at: point), let left = frames[.left], let right = frames[.right] {
            return point.x <= (left.maxX + right.minX) * 0.5 ? .left : .right
        }
        let order: [Action] = [.nitro, .drift, .brake, .gas]
        for action in order {
            guard pads[action]?.isHidden == false, let rect = frames[action] else { continue }
            if rect.contains(point) { return action }
        }
        var best: (action: Action, distance: CGFloat)?
        for action in order {
            guard pads[action]?.isHidden == false, let rect = frames[action] else { continue }
            let distance = hypot(max(0, rect.minX - point.x, point.x - rect.maxX), max(0, rect.minY - point.y, point.y - rect.maxY))
            if distance <= 16, distance < best?.distance ?? .infinity { best = (action, distance) }
        }
        return best?.action
    }

    private func isPressed(_ action: Action) -> Bool {
        touchHeld.contains(action) || gestureHeld.contains(action) || keyboardHeld.contains(action)
    }

    private func updatePad(_ action: Action) {
        if showingLesson { pads[action]?.lessonHeld = isPressed(action) }
        else { pads[action]?.isSelected = isPressed(action) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 1, bounds.height > 1 else { return }
        let s = min(1.3, max(0.80, min(bounds.width / 780, bounds.height / 392)))
        let bottom = bounds.height - 4
        let steer = CGSize(width: 96 * s, height: 98 * s)
        let gap = 11 * s
        let round = 90 * s, boost = max(62, 74 * s)
        let right = bounds.width
        let pedal = CGSize(width: 104 * s, height: 78 * s)
        let gasWidth = 74 * s
        let gasHeight = min(116 * s, max(88, bottom - 160 * s - boost - gap))
        let gas = CGRect(x: right - (round + gasWidth) / 2, y: bottom - gasHeight, width: gasWidth, height: gasHeight)
        let brake = CGRect(x: right - round - gap - pedal.width, y: bottom - pedal.height, width: pedal.width, height: pedal.height)
        let drift = CGRect(x: (automaticThrottle ? right : brake.maxX) - round, y: (automaticThrottle ? bottom : brake.minY - gap) - round,
                           width: round, height: round)
        let corner = automaticThrottle ? drift : gas
        let nitro = CGRect(x: corner.midX - boost / 2, y: corner.minY - gap - boost, width: boost, height: boost)
        var next: [Action: CGRect] = [.drift: drift, .brake: brake, .nitro: nitro, .gas: gas]
        if setup.leftHanded {
            next = next.mapValues { CGRect(x: right - $0.maxX, y: $0.minY, width: $0.width, height: $0.height) }
        }
        let group = steer.width * 2 + 5 * s
        let start = setup.leftHanded ? right - group : 0
        next[.left] = CGRect(x: start, y: bottom - steer.height, width: steer.width, height: steer.height)
        next[.right] = CGRect(x: start + steer.width + 5 * s, y: bottom - steer.height, width: steer.width, height: steer.height)
        frames = next
        let sliding = setup.method == .slider
        slider.isHidden = !sliding
        slider.frame = CGRect(x: start, y: bottom - 84 * s, width: group, height: 84 * s)
        for (action, pad) in pads {
            guard let rect = next[action] else { continue }
            let hidden = action == .gas ? automaticThrottle : sliding && (action == .left || action == .right)
            if pad.isHidden != hidden { pad.isHidden = hidden }
            pad.bounds = CGRect(origin: .zero, size: rect.size)
            pad.center = CGPoint(x: rect.midX, y: rect.midY)
        }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !showingLesson || waitingForLesson else { return nil }
        if let hit = super.hitTest(point, with: event), hit !== self { return hit }
        return action(at: point) != nil ? self : nil
    }
}

@MainActor final class RacePad: UIButton {
    private let action: RaceControls.Action
    private let face = CALayer()
    private let liquid = CALayer()
    private let glyph = UIImageView()
    private let word = UILabel()
    private var calm: CGImage?
    private var pressed: CGImage?
    private var drawnSize = CGSize.zero
    private var charge = 1.0
    private var boosting = false
    fileprivate var lessonHeld = false {
        didSet { if lessonHeld != oldValue { settle(animated: false) } }
    }
    fileprivate var isLesson = false {
        didSet {
            layer.removeAnimation(forKey: "transform")
            transform = .identity
            if drawnSize != .zero && action != .nitro && action != .gas { pressed = draw(pressed: true) }
        }
    }
    var reduceMotion = false { didSet { if reduceMotion != oldValue { settle(animated: false) } } }
    static let margin: CGFloat = 14

    init(_ action: RaceControls.Action) {
        self.action = action
        super.init(frame: .zero)
        for part in [face, liquid] {
            part.actions = ["contents": NSNull(), "contentsRect": NSNull(), "bounds": NSNull(), "position": NSNull(), "opacity": NSNull()]
            layer.addSublayer(part)
        }
        liquid.isHidden = action != .nitro
        for view in [glyph, word] { view.isUserInteractionEnabled = false; addSubview(view) }
        glyph.contentMode = .scaleAspectFit
        word.textAlignment = .center
        word.adjustsFontSizeToFitWidth = true
        word.minimumScaleFactor = 0.6
        if action == .drift { glyph.image = RaceUI.icon("route"); word.text = L10n.text("Drift") }
        if action == .nitro { glyph.image = RaceUI.icon("zap"); word.text = L10n.text("Nitro") }
        recolor()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isHighlighted: Bool {
        get { false }
        set {}
    }

    override var accessibilityTraits: UIAccessibilityTraits {
        get {
            var traits = super.accessibilityTraits.subtracting([.button, .staticText, .selected])
            traits.insert(isLesson && (superview as? RaceControls)?.waitingForLesson != true ? .staticText : .button)
            if isSelected { traits.insert(.selected) }
            return traits
        }
        set { super.accessibilityTraits = newValue }
    }

    override func accessibilityActivate() -> Bool {
        if isLesson { return (superview as? RaceControls)?.activateLessonPad(action) ?? false }
        return super.accessibilityActivate()
    }

    override var isSelected: Bool {
        didSet {
            guard isSelected != oldValue else { return }
            face.contents = lit ? pressed : calm
            recolor()
            settle(animated: !isLesson)
        }
    }

    private var lit: Bool { action == .nitro ? boosting : isSelected }

    private func settle(animated: Bool) {
        let target = (isLesson ? lessonHeld : isSelected) && !reduceMotion ? CGAffineTransform(scaleX: 0.93, y: 0.93) : .identity
        guard animated, !reduceMotion else { transform = target; return }
        UIView.animate(withDuration: isSelected ? 0.07 : 0.20, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]) {
            self.transform = target
        }
    }

    func setCharge(_ next: Double, boosting active: Bool) {
        if active != boosting {
            boosting = active
            face.contents = lit ? pressed : calm
            recolor()
        }
        let wasReady = charge > 0.05
        guard abs(next - charge) > 0.004 || (next == 1) != (charge == 1) || (next > 0.05) != wasReady else { return }
        charge = next
        if (next > 0.05) != wasReady { recolor() }
        fillLiquid()
    }

    private func fillLiquid() {
        guard action == .nitro, drawnSize != .zero else { return }
        let share = CGFloat(charge)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        liquid.contentsRect = CGRect(x: 0, y: 1 - share, width: 1, height: share)
        liquid.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height * share)
        liquid.position = CGPoint(x: bounds.midX, y: bounds.height * (1 - share / 2))
        CATransaction.commit()
        accessibilityValue = "\(Int((charge * 100).rounded()))%"
    }

    private func recolor() {
        guard action == .drift || action == .nitro else { return }
        let empty = action == .nitro && charge <= 0.05 && !boosting
        let color: UIColor = lit ? RaceUI.ink : empty ? RaceUI.tertiary : .white
        glyph.tintColor = color
        word.textColor = color
        liquid.opacity = boosting ? 0 : 1
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if drawnSize != bounds.size, bounds.width > 10 {
            drawnSize = bounds.size
            calm = draw(pressed: false)
            pressed = draw(pressed: true)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            face.contentsScale = UIScreen.main.scale
            face.frame = bounds.insetBy(dx: -Self.margin, dy: -Self.margin)
            face.contents = lit ? pressed : calm
            if action == .nitro {
                liquid.contentsScale = UIScreen.main.scale
                liquid.contents = drawLiquid()
            }
            CATransaction.commit()
            fillLiquid()
        }
        let side = bounds.width
        word.font = .systemFont(ofSize: max(11, side * (action == .drift ? 0.165 : 0.17)), weight: .heavy)
        let icon = side * (action == .drift ? 0.34 : 0.36)
        glyph.frame = CGRect(x: (side - icon) / 2, y: side * 0.20, width: icon, height: icon)
        word.frame = CGRect(x: side * 0.12, y: side * 0.58, width: side * 0.76, height: side * 0.24)
    }

    private var outline: UIBezierPath {
        let rect = bounds
        switch action {
        case .drift, .nitro: return UIBezierPath(ovalIn: rect)
        case .left, .right:
            let big = rect.height * 0.46, small = rect.height * 0.17
            let path = UIBezierPath()
            let (l, r) = action == .left ? (big, small) : (small, big)
            path.move(to: CGPoint(x: rect.minX + l, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
            path.addArc(withCenter: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r, startAngle: -.pi / 2, endAngle: 0, clockwise: true)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
            path.addArc(withCenter: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: 0, endAngle: .pi / 2, clockwise: true)
            path.addLine(to: CGPoint(x: rect.minX + l, y: rect.maxY))
            path.addArc(withCenter: CGPoint(x: rect.minX + l, y: rect.maxY - l), radius: l, startAngle: .pi / 2, endAngle: .pi, clockwise: true)
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + l))
            path.addArc(withCenter: CGPoint(x: rect.minX + l, y: rect.minY + l), radius: l, startAngle: .pi, endAngle: .pi * 1.5, clockwise: true)
            path.close()
            return path
        case .gas, .brake:
            return UIBezierPath(roundedRect: rect, cornerRadius: min(rect.width, rect.height) * 0.30)
        }
    }

    private func palette(pressed: Bool) -> (top: UIColor, bottom: UIColor, rim: UIColor) {
        let white = UIColor.white
        if isLesson && pressed && action != .nitro { return (UIColor(red: 1, green: 0.92, blue: 0.56, alpha: 1), RaceUI.gold, white) }
        switch action {
        case .drift:
            return pressed ? (RaceUI.accentLight, RaceUI.accent, white)
                : (RaceUI.accent.withAlphaComponent(0.88), RaceUI.accent.withAlphaComponent(0.62), UIColor(red: 1, green: 0.66, blue: 0.48, alpha: 1))
        case .nitro:
            return pressed ? (white, RaceUI.ice, white) : (white.withAlphaComponent(0.16), white.withAlphaComponent(0.04), RaceUI.ice)
        case .brake where pressed:
            return (RaceUI.danger.withAlphaComponent(0.92), RaceUI.danger.withAlphaComponent(0.70), white)
        case .gas where pressed:
            return (RaceUI.accentLight.withAlphaComponent(0.92), RaceUI.accent.withAlphaComponent(0.70), white)
        default:
            return pressed ? (white.withAlphaComponent(0.78), white.withAlphaComponent(0.54), white)
                : (white.withAlphaComponent(0.26), white.withAlphaComponent(0.09), white)
        }
    }

    private func gradient(_ context: CGContext, _ colors: [UIColor], in rect: CGRect) {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let blend = CGGradient(colorsSpace: space, colors: colors.map(\.cgColor) as CFArray, locations: nil) else { return }
        context.drawLinearGradient(blend, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
    }

    private func draw(pressed: Bool) -> CGImage? {
        let margin = Self.margin
        let canvas = CGSize(width: bounds.width + margin * 2, height: bounds.height + margin * 2)
        let shape = outline
        let tones = palette(pressed: pressed)
        let highlight = isLesson && pressed && action != .nitro
        let box = bounds
        return UIGraphicsImageRenderer(size: canvas).image { [self] renderer in
            let context = renderer.cgContext
            context.translateBy(x: margin, y: margin)
            context.saveGState()
            context.addRect(box.insetBy(dx: -margin, dy: -margin))
            context.addPath(shape.cgPath)
            context.clip(using: .evenOdd)
            context.setShadow(offset: CGSize(width: 0, height: 4), blur: 11, color: highlight ? RaceUI.gold.cgColor : UIColor.black.withAlphaComponent(0.42).cgColor)
            context.setFillColor(UIColor.black.cgColor)
            context.addPath(shape.cgPath)
            context.fillPath()
            context.restoreGState()
            context.saveGState()
            context.addPath(shape.cgPath)
            context.clip()
            context.setFillColor(UIColor(red: 0.05, green: 0.06, blue: 0.075, alpha: action == .drift ? 0.20 : 0.38).cgColor)
            context.fill(box)
            gradient(context, [tones.top, tones.bottom], in: box)
            if action == .brake || action == .gas { drawTread(context, pressed: pressed) }
            context.setLineWidth(highlight ? 7 : 3)
            context.addPath(shape.cgPath)
            context.replacePathWithStrokedPath()
            context.clip()
            if highlight {
                context.setFillColor(UIColor.white.cgColor)
                context.fill(box)
            } else {
                gradient(context, [tones.rim.withAlphaComponent(pressed ? 0.95 : 0.72), tones.rim.withAlphaComponent(action == .drift || action == .nitro ? 0.48 : 0.10)], in: box)
            }
            context.restoreGState()
            if action == .left || action == .right { drawChevron(context, pressed: pressed) }
        }.cgImage
    }

    private func drawTread(_ context: CGContext, pressed: Bool) {
        let rows = action == .gas ? 5 : 3
        let inset = CGSize(width: bounds.width * 0.20, height: bounds.height * (action == .gas ? 0.17 : 0.24))
        let area = bounds.insetBy(dx: inset.width, dy: inset.height)
        let pitch = area.height / CGFloat(rows)
        for row in 0..<rows {
            let bar = CGRect(x: area.minX, y: area.minY + (CGFloat(row) + 0.5) * pitch - 3, width: area.width, height: 6)
            context.setFillColor(UIColor.black.withAlphaComponent(0.30).cgColor)
            context.addPath(UIBezierPath(roundedRect: bar.offsetBy(dx: 0, dy: 1.6), cornerRadius: 3).cgPath)
            context.fillPath()
            context.setFillColor(isLesson && pressed ? RaceUI.ink.cgColor : UIColor.white.withAlphaComponent(pressed ? 0.62 : 0.34).cgColor)
            context.addPath(UIBezierPath(roundedRect: bar, cornerRadius: 3).cgPath)
            context.fillPath()
        }
    }

    private func drawChevron(_ context: CGContext, pressed: Bool) {
        let side: CGFloat = action == .left ? -1 : 1
        let reach = bounds.height * 0.15
        let center = CGPoint(x: bounds.midX + side * bounds.width * 0.02, y: bounds.midY)
        context.setLineWidth(max(4, bounds.height * 0.062))
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setStrokeColor((pressed ? RaceUI.ink : UIColor.white.withAlphaComponent(0.94)).cgColor)
        context.move(to: CGPoint(x: center.x - side * reach * 0.52, y: center.y - reach))
        context.addLine(to: CGPoint(x: center.x + side * reach * 0.52, y: center.y))
        context.addLine(to: CGPoint(x: center.x - side * reach * 0.52, y: center.y + reach))
        context.strokePath()
    }

    private func drawLiquid() -> CGImage? {
        let box = bounds
        return UIGraphicsImageRenderer(size: box.size).image { [self] renderer in
            let context = renderer.cgContext
            context.addEllipse(in: box.insetBy(dx: 5, dy: 5))
            context.clip()
            gradient(context, [RaceUI.ice.withAlphaComponent(0.78), RaceUI.ice.withAlphaComponent(0.42)], in: box)
        }.cgImage
    }
}

@MainActor final class RaceSteeringSlider: UIView {
    private let track = CALayer()
    private let knob = CALayer()
    private var drawnSize = CGSize.zero
    private var share = 0.0
    var reduceMotion = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityIdentifier = "drive.slider"
        accessibilityLabel = L10n.text("Steering slider")
        accessibilityTraits = .adjustable
        layer.addSublayer(track)
        layer.addSublayer(knob)
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var travel: CGFloat { max(1, (bounds.width - bounds.height) / 2) }

    override func accessibilityIncrement() { nudge(0.2) }

    override func accessibilityDecrement() { nudge(-0.2) }

    private func nudge(_ delta: Double) {
        guard let controls = superview as? RaceControls else { return }
        let next = min(1, max(-1, share + delta))
        controls.steer(to: controls.sliderReach * CGFloat(next))
    }

    func show(_ next: Double, held: Bool) {
        guard next != share || !held else { return }
        share = next
        CATransaction.begin()
        CATransaction.setDisableActions(held || reduceMotion)
        CATransaction.setAnimationDuration(0.16)
        knob.position = CGPoint(x: bounds.midX + travel * CGFloat(share), y: bounds.midY)
        CATransaction.commit()
        accessibilityValue = "\(Int((share * 100).rounded()))"
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard drawnSize != bounds.size, bounds.width > 20 else { return }
        drawnSize = bounds.size
        let box = bounds, scale = UIScreen.main.scale
        let rail = UIGraphicsImageRenderer(size: box.size).image { renderer in
            let context = renderer.cgContext
            let shape = UIBezierPath(roundedRect: box.insetBy(dx: 1, dy: 1), cornerRadius: box.height / 2)
            UIColor(red: 0.05, green: 0.06, blue: 0.075, alpha: 0.46).setFill()
            shape.fill()
            UIColor.white.withAlphaComponent(0.12).setFill()
            shape.fill()
            UIColor.white.withAlphaComponent(0.34).setStroke()
            shape.lineWidth = 1.4
            shape.stroke()
            context.setLineWidth(3.5)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.setStrokeColor(UIColor.white.withAlphaComponent(0.62).cgColor)
            for side in [CGFloat(-1), 1] {
                let tip = CGPoint(x: box.midX + side * (box.width / 2 - box.height * 0.28), y: box.midY)
                context.move(to: CGPoint(x: tip.x - side * 7, y: tip.y - 9))
                context.addLine(to: tip)
                context.addLine(to: CGPoint(x: tip.x - side * 7, y: tip.y + 9))
                context.strokePath()
            }
        }
        let side = box.height * 0.80
        let ball = UIGraphicsImageRenderer(size: CGSize(width: side + 16, height: side + 16)).image { renderer in
            let context = renderer.cgContext
            let disc = CGRect(x: 8, y: 6, width: side, height: side)
            context.setShadow(offset: CGSize(width: 0, height: 3), blur: 7, color: UIColor.black.withAlphaComponent(0.5).cgColor)
            context.setFillColor(UIColor(white: 0.90, alpha: 0.96).cgColor)
            context.fillEllipse(in: disc)
            context.setShadow(offset: .zero, blur: 0)
            context.setFillColor(UIColor(white: 0.60, alpha: 1).cgColor)
            for offset in [CGFloat(-7), 0, 7] {
                context.addPath(UIBezierPath(roundedRect: CGRect(x: disc.midX + offset - 1.5, y: disc.midY - 11, width: 3, height: 22), cornerRadius: 1.5).cgPath)
            }
            context.fillPath()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        track.contentsScale = scale
        track.contents = rail.cgImage
        track.frame = box
        knob.contentsScale = scale
        knob.contents = ball.cgImage
        knob.bounds = CGRect(origin: .zero, size: ball.size)
        knob.position = CGPoint(x: box.midX + travel * CGFloat(share), y: box.midY)
        CATransaction.commit()
    }
}

@MainActor
final class RacePadGestureRecognizer: UIGestureRecognizer {
    private weak var controls: RaceControls?
    private var contacts = [ObjectIdentifier: (steering: Bool, action: RaceControls.Action?)]()
    private var origin: CGFloat = 0

    init(controls: RaceControls) {
        self.controls = controls
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        requiresExclusiveTouchType = false
    }

    private var sliding: Bool { controls?.setup.method == .slider }

    func clearAllTouches() {
        contacts.removeAll()
        if state == .began || state == .changed { state = .cancelled }
    }

    private func refresh(began: Bool = false) {
        controls?.updateGestureActions(Set(contacts.values.compactMap { $0.action }), beganNewTouch: began)
    }

    func begin(_ id: ObjectIdentifier, at point: CGPoint, refreshImmediately: Bool = true) -> Bool {
        guard isEnabled, let controls else { return false }
        if sliding, controls.isSteering(at: point) {
            guard !contacts.values.contains(where: { $0.steering }) else { return false }
            contacts[id] = (true, nil)
            origin = point.x
            controls.steer(to: 0)
        } else if let action = controls.action(at: point) {
            contacts[id] = (action == .left || action == .right, action)
            if action == .drift { controls.pendingDrift.insert(.finger(id)) }
        } else {
            return false
        }
        if refreshImmediately { refresh(began: true) }
        return true
    }

    func move(_ id: ObjectIdentifier, to point: CGPoint, refreshImmediately: Bool = true) {
        guard let controls, let contact = contacts[id] else { return }
        if contact.steering, sliding {
            let reach = controls.sliderReach
            origin = min(point.x + reach, max(point.x - reach, origin))
            controls.steer(to: point.x - origin)
            return
        }
        let next = contact.steering == controls.isSteering(at: point) ? controls.action(at: point) : nil
        guard contact.action != next else { return }
        contacts[id]?.action = next
        if next == .drift { controls.pendingDrift.insert(.finger(id)) }
        else { controls.pendingDrift.remove(.finger(id)) }
        if refreshImmediately { refresh() }
    }

    func finish(_ id: ObjectIdentifier, cancelled: Bool) {
        guard let contact = contacts.removeValue(forKey: id) else { return }
        if cancelled { controls?.pendingDrift.remove(.finger(id)) }
        if contact.steering, sliding { controls?.steer(to: nil) }
        refresh()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let controls else { return }
        var matched = false
        for touch in touches {
            if begin(ObjectIdentifier(touch), at: touch.location(in: controls), refreshImmediately: false) { matched = true }
        }
        guard matched else {
            if contacts.isEmpty && state == .possible { state = .failed }
            return
        }
        state = state == .possible ? .began : .changed
        refresh(began: true)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let controls else { return }
        for touch in touches { move(ObjectIdentifier(touch), to: touch.location(in: controls), refreshImmediately: false) }
        if state == .began || state == .changed { state = .changed }
        refresh()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { end(touches, cancelled: false) }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { end(touches, cancelled: true) }

    override func reset() {
        super.reset()
        for id in Array(contacts.keys) { finish(id, cancelled: true) }
    }

    private func end(_ touches: Set<UITouch>, cancelled: Bool) {
        for touch in touches { finish(ObjectIdentifier(touch), cancelled: cancelled) }
        guard state == .began || state == .changed else { return }
        if contacts.isEmpty {
            state = cancelled ? .cancelled : .ended
        } else {
            state = .changed
        }
    }
}
