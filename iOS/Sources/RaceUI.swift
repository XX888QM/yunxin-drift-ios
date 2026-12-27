import UIKit

struct RaceLayout {
    let bounds: CGRect
    let safeInsets: UIEdgeInsets
    var focus: CGRect?

    var safeBounds: CGRect { bounds.inset(by: safeInsets) }
    var isCompact: Bool { safeBounds.width < 760 || safeBounds.height < 390 }
    var hudBounds: CGRect { safeBounds.insetBy(dx: safeInsets.left > 20 ? 6 : 18, dy: 6) }
    var contentRect: CGRect { safeBounds.insetBy(dx: isCompact ? 18 : 24, dy: isCompact ? 12 : 16) }
    var stageRect: CGRect {
        if let focus { return focus }
        let base = contentRect
        let width = min(base.width, 1180)
        let height = min(base.height, 760)
        return CGRect(x: base.midX - width / 2, y: base.midY - height / 2, width: width, height: height)
    }
    func focusing(on rect: CGRect) -> RaceLayout { RaceLayout(bounds: bounds, safeInsets: safeInsets, focus: rect) }
    var scale: CGFloat { min(1.42, max(0.86, min(stageRect.width / 780, stageRect.height / 384))) }
}

@MainActor enum RaceUI {
    static let background = UIColor(red: 0.036, green: 0.043, blue: 0.055, alpha: 1)
    static let panel = UIColor(red: 0.118, green: 0.133, blue: 0.161, alpha: 0.74)
    static let accent = UIColor(red: 1, green: 90 / 255, blue: 35 / 255, alpha: 1)
    static let accentLight = UIColor(red: 1, green: 0.47, blue: 0.24, alpha: 1)
    static let ice = UIColor(red: 0.35, green: 0.88, blue: 1.0, alpha: 1)
    static let gold = UIColor(red: 1.0, green: 0.76, blue: 0.24, alpha: 1)
    static let danger = UIColor(red: 1.0, green: 0.34, blue: 0.32, alpha: 1)
    static let positive = UIColor(red: 0.32, green: 0.88, blue: 0.62, alpha: 1)
    static let ink = UIColor(red: 0.07, green: 0.05, blue: 0.045, alpha: 1)
    static let secondary = UIColor(red: 0.80, green: 0.83, blue: 0.87, alpha: 1)
    static let tertiary = UIColor(red: 0.62, green: 0.66, blue: 0.71, alpha: 1)
    static let glance = UIColor(red: 0.95, green: 0.96, blue: 0.975, alpha: 1)
    static let groove = UIColor.white.withAlphaComponent(0.15)

    static var scale: CGFloat = 1

    enum Face {
        case micro, caption, body, strong, heading, title, display

        var size: CGFloat {
            switch self {
            case .micro: 11
            case .caption: 12.5
            case .body, .strong: 14.5
            case .heading: 18
            case .title: 25
            case .display: 34
            }
        }

        var weight: UIFont.Weight {
            switch self {
            case .micro, .caption: .medium
            case .body: .medium
            case .strong: .bold
            case .heading: .bold
            case .title, .display: .heavy
            }
        }
    }

    static var textScale: CGFloat {
        let wanted = UIFontMetrics(forTextStyle: .body).scaledValue(for: 100) / 100
        return min(1.22, max(0.94, wanted))
    }

    static func font(_ face: Face) -> UIFont {
        let growth = face == .title || face == .display ? 1 : textScale
        let size = max(11, face.size * scale * growth)
        guard face == .title || face == .display, !L10n.isChinese else {
            return .systemFont(ofSize: size, weight: face.weight)
        }
        return .systemFont(ofSize: size, weight: face.weight, width: .condensed)
    }

    static func digits(_ size: CGFloat, weight: UIFont.Weight = .heavy) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight, width: .condensed)
        let spacing: [[UIFontDescriptor.FeatureKey: Int]] = [[.type: kNumberSpacingType, .selector: kMonospacedNumbersSelector]]
        return UIFont(descriptor: base.fontDescriptor.addingAttributes([.featureSettings: spacing]), size: size)
    }

    static func icon(_ symbol: String) -> UIImage? {
        UIImage(named: "lucide-" + symbol)?.withRenderingMode(.alwaysTemplate)
    }

    static func label(_ text: String, _ face: Face, color: UIColor = .white, lines: Int = 1) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = font(face)
        label.textColor = color
        label.numberOfLines = lines
        label.adjustsFontSizeToFitWidth = lines == 1
        label.minimumScaleFactor = 0.62
        label.baselineAdjustment = .alignCenters
        return label
    }

    static func number(_ text: String, size: CGFloat, color: UIColor = .white, weight: UIFont.Weight = .heavy) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = digits(size, weight: weight)
        label.textColor = color
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.5
        label.baselineAdjustment = .alignBaselines
        return label
    }

    static func symbol(_ name: String, color: UIColor = .white) -> UIImageView {
        let view = UIImageView(image: icon(name))
        view.tintColor = color
        view.contentMode = .scaleAspectFit
        view.isUserInteractionEnabled = false
        return view
    }

    static func time(_ value: Double) -> String {
        guard value.isFinite, value >= 0,
              let hundredths = Int(exactly: (value * 100).rounded(.toNearestOrEven)) else { return "--:--.--" }
        return String(format: "%02ld:%02ld.%02ld", hundredths / 6000, hundredths / 100 % 60, hundredths % 100)
    }

    static func grouped(_ value: Int) -> String {
        numberFormatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    private static let numberFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.usesGroupingSeparator = true
        return formatter
    }()

    static func shade(_ view: UIView, opacity: Float = 0.55, radius: CGFloat = 5, y: CGFloat = 1.5) {
        view.layer.shadowColor = UIColor.black.cgColor
        view.layer.shadowOpacity = opacity
        view.layer.shadowRadius = radius
        view.layer.shadowOffset = CGSize(width: 0, height: y)
    }

    static func animate(_ duration: Double, delay: Double = 0, reduced: Bool = UIAccessibility.isReduceMotionEnabled,
                        _ changes: @escaping () -> Void, completion: (() -> Void)? = nil) {
        guard delay <= 0 else {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { animate(duration, reduced: reduced, changes, completion: completion) }
            return
        }
        guard duration > 0 else { changes(); completion?(); return }
        let curve = UICubicTimingParameters(controlPoint1: CGPoint(x: 0.16, y: 1), controlPoint2: CGPoint(x: 0.3, y: 1))
        let animator = UIViewPropertyAnimator(duration: reduced ? min(0.18, duration) : duration, timingParameters: curve)
        animator.addAnimations(changes)
        if let completion { animator.addCompletion { _ in completion() } }
        animator.startAnimation()
    }

    static func starPath(in rect: CGRect) -> UIBezierPath {
        let path = UIBezierPath()
        let center = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.04)
        let outer = min(rect.width, rect.height) * 0.46, inner = outer * 0.50
        for index in 0..<10 {
            let angle = -CGFloat.pi / 2 + CGFloat(index) * .pi / 5
            let radius = index % 2 == 0 ? outer : inner
            let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.close()
        return path
    }
}

@MainActor final class RaceButton: UIButton {
    enum Kind { case primary, secondary, quiet, round, danger }

    let kind: Kind
    private let plate = CAGradientLayer()
    private let icon = UIImageView()
    let caption = UILabel()
    private let trailing: Bool
    private let stacked: Bool

    init(_ title: String, icon symbol: String? = nil, kind: Kind = .secondary, trailing: Bool = false, stacked: Bool = false,
         face: RaceUI.Face? = nil, id: String, action: @escaping () -> Void) {
        self.kind = kind
        self.trailing = trailing
        self.stacked = stacked
        super.init(frame: .zero)
        plate.cornerCurve = .continuous
        plate.actions = ["colors": NSNull(), "bounds": NSNull(), "position": NSNull(), "cornerRadius": NSNull()]
        layer.insertSublayer(plate, at: 0)
        icon.image = symbol.flatMap(RaceUI.icon)
        icon.isHidden = symbol == nil
        icon.contentMode = .scaleAspectFit
        caption.text = title
        caption.font = RaceUI.font(face ?? (kind == .primary ? .heading : .strong))
        caption.adjustsFontSizeToFitWidth = true
        caption.minimumScaleFactor = 0.6
        caption.baselineAdjustment = .alignCenters
        caption.textAlignment = .center
        for view in [icon, caption] { view.isUserInteractionEnabled = false; addSubview(view) }
        accessibilityIdentifier = id
        accessibilityLabel = title
        addAction(UIAction { _ in action() }, for: .touchUpInside)
        if kind == .primary {
            layer.shadowColor = RaceUI.accent.cgColor
            layer.shadowOpacity = 0.34
            layer.shadowRadius = 16
            layer.shadowOffset = CGSize(width: 0, height: 8)
        }
        recolor()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var compact = false { didSet { setNeedsLayout() } }
    private var mark: CGFloat { icon.isHidden ? 0 : min(kind == .primary ? 24 : 21, bounds.height * 0.46) * max(1, RaceUI.scale * 0.94) }
    private var isTight: Bool { !stacked && ceil(caption.intrinsicContentSize.width) > bounds.width - 33 - mark }

    static func level(_ buttons: [RaceButton]) {
        if buttons.contains(where: \.isTight) { buttons.forEach { $0.compact = true } }
        let shares = buttons.map { button -> CGFloat in
            button.layoutIfNeeded()
            return min(1, button.caption.bounds.width / max(1, ceil(button.caption.intrinsicContentSize.width)))
        }
        guard let least = shares.min(), least < 0.995 else { return }
        let share = least * 0.97
        for button in buttons {
            button.caption.font = button.caption.font.withSize(max(10, button.caption.font.pointSize * share))
            button.setNeedsLayout()
        }
    }

    var tone: UIColor? { didSet { recolor() } }
    var iconTone: UIColor? { didSet { recolor() } }

    func setTitle(_ title: String) {
        guard caption.text != title else { return }
        caption.text = title
        accessibilityLabel = title
        setNeedsLayout()
    }

    override var isHighlighted: Bool {
        didSet {
            guard isHighlighted != oldValue else { return }
            recolor()
            let down = isHighlighted && !UIAccessibility.isReduceMotionEnabled
            RaceUI.animate(down ? 0.12 : 0.28) { self.transform = down ? CGAffineTransform(scaleX: 0.965, y: 0.965) : .identity }
        }
    }

    override var isEnabled: Bool { didSet { if isEnabled != oldValue { recolor() } } }

    private func recolor() {
        let face: UIColor
        let fill: [UIColor]
        switch kind {
        case .primary:
            face = RaceUI.ink
            fill = isHighlighted ? [RaceUI.accent, RaceUI.accent] : [RaceUI.accentLight, RaceUI.accent]
        case .danger:
            face = .white
            fill = [RaceUI.danger.withAlphaComponent(isHighlighted ? 0.62 : 0.46), RaceUI.danger.withAlphaComponent(isHighlighted ? 0.62 : 0.38)]
        case .secondary, .round:
            face = tone ?? .white
            let lift: CGFloat = isHighlighted ? 0.12 : 0
            fill = [UIColor(red: 0.175 + lift, green: 0.195 + lift, blue: 0.23 + lift, alpha: 0.80),
                    UIColor(red: 0.125 + lift, green: 0.14 + lift, blue: 0.17 + lift, alpha: 0.80)]
        case .quiet:
            face = tone ?? .white
            fill = [UIColor.white.withAlphaComponent(isHighlighted ? 0.12 : 0), UIColor.white.withAlphaComponent(isHighlighted ? 0.12 : 0)]
        }
        let color = isEnabled ? face : (tone ?? RaceUI.tertiary)
        caption.textColor = color
        icon.tintColor = isEnabled ? iconTone ?? color : color
        plate.colors = (isEnabled || kind != .primary ? fill : [RaceUI.panel, RaceUI.panel]).map(\.cgColor)
        if kind == .primary { layer.shadowOpacity = isEnabled ? 0.34 : 0 }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        plate.frame = bounds
        plate.cornerRadius = kind == .round ? bounds.height / 2 : min(16, bounds.height * 0.29)
        CATransaction.commit()
        let empty = (caption.text ?? "").isEmpty
        let close = compact || isTight
        let mark = close && !empty ? mark * 0.82 : mark
        guard !empty else {
            icon.frame = CGRect(x: (bounds.width - mark) / 2, y: (bounds.height - mark) / 2, width: mark, height: mark)
            return
        }
        if stacked {
            let line = caption.font.lineHeight
            let total = mark + 5 + line
            icon.frame = CGRect(x: (bounds.width - mark) / 2, y: (bounds.height - total) / 2, width: mark, height: mark)
            caption.frame = CGRect(x: 4, y: icon.frame.maxY + 5, width: bounds.width - 8, height: line)
            return
        }
        let gap: CGFloat = mark > 0 ? close ? 6 : 9 : 0
        let inset: CGFloat = close ? 7 : 12
        let width = min(ceil(caption.intrinsicContentSize.width), bounds.width - inset * 2 - mark - gap)
        let start = (bounds.width - width - mark - gap) / 2
        let textX = trailing ? start : start + mark + gap
        caption.frame = CGRect(x: textX, y: 0, width: width, height: bounds.height)
        icon.frame = CGRect(x: trailing ? start + width + gap : start, y: (bounds.height - mark) / 2, width: mark, height: mark)
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let dx = min(0, (bounds.width - 44) / 2), dy = min(0, (bounds.height - 44) / 2)
        return bounds.insetBy(dx: dx, dy: dy).contains(point)
    }
}

@MainActor final class RaceTabs: UIView {
    private let plate = UIView()
    private let thumb = UIView()
    private var buttons = [UIButton]()
    private(set) var selected: Int
    private let onChange: (Int) -> Void

    init(_ titles: [String], selected: Int, id: String, face: RaceUI.Face = .strong, onChange: @escaping (Int) -> Void) {
        self.selected = selected
        self.onChange = onChange
        super.init(frame: .zero)
        accessibilityIdentifier = id
        plate.backgroundColor = UIColor(red: 0.075, green: 0.085, blue: 0.105, alpha: 0.72)
        plate.layer.cornerCurve = .continuous
        thumb.backgroundColor = UIColor.white.withAlphaComponent(0.94)
        thumb.layer.cornerCurve = .continuous
        plate.isUserInteractionEnabled = false
        thumb.isUserInteractionEnabled = false
        addSubview(plate)
        addSubview(thumb)
        for (index, title) in titles.enumerated() {
            let button = UIButton(type: .custom)
            button.setTitle(title, for: .normal)
            button.titleLabel?.font = RaceUI.font(face)
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.titleLabel?.minimumScaleFactor = 0.6
            button.titleLabel?.baselineAdjustment = .alignCenters
            button.titleEdgeInsets = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)
            button.accessibilityIdentifier = "\(id).\(index)"
            button.addAction(UIAction { [weak self] _ in self?.choose(index) }, for: .touchUpInside)
            addSubview(button)
            buttons.append(button)
        }
        recolor()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func choose(_ index: Int) {
        guard index != selected else { return }
        selected = index
        recolor()
        RaceUI.animate(0.32) { self.placeThumb() }
        onChange(index)
    }

    private func recolor() {
        for (index, button) in buttons.enumerated() {
            let on = index == selected
            button.setTitleColor(on ? RaceUI.ink : RaceUI.secondary, for: .normal)
            button.isSelected = on
            button.setTitleColor(RaceUI.ink, for: .selected)
            button.accessibilityTraits = on ? [.button, .selected] : .button
        }
    }

    private var weights: [CGFloat] {
        buttons.map { ceil(($0.title(for: .normal) as NSString?)?.size(withAttributes: [.font: $0.titleLabel?.font as Any]).width ?? 0) + 26 }
    }

    var fittingWidth: CGFloat { weights.reduce(6, +) }

    override func layoutSubviews() {
        super.layoutSubviews()
        plate.frame = bounds
        plate.layer.cornerRadius = min(14, bounds.height * 0.32)
        let parts = weights
        let total = max(1, parts.reduce(0, +))
        var x: CGFloat = 3
        for (button, part) in zip(buttons, parts) {
            let width = (bounds.width - 6) * part / total
            button.frame = CGRect(x: x, y: 0, width: width, height: bounds.height)
            x += width
        }
        placeThumb()
    }

    private func placeThumb() {
        guard buttons.indices.contains(selected) else { return }
        thumb.frame = buttons[selected].frame.insetBy(dx: 0, dy: 3)
        thumb.layer.cornerRadius = min(11, thumb.bounds.height * 0.32)
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: 0, dy: min(0, (bounds.height - 44) / 2)).contains(point)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard isUserInteractionEnabled, !isHidden, self.point(inside: point, with: event) else { return nil }
        return buttons.first { $0.frame.minX <= point.x && point.x < $0.frame.maxX } ?? buttons.last
    }
}

@MainActor final class RaceStars: UIView {
    private let marks: [CAShapeLayer]
    private(set) var earned: Int

    init(_ earned: Int, id: String? = nil, count: Int = 3) {
        self.earned = earned
        marks = (0..<count).map { _ in CAShapeLayer() }
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        for mark in marks {
            mark.lineJoin = .round
            layer.addSublayer(mark)
        }
        accessibilityIdentifier = id
        isAccessibilityElement = true
        accessibilityTraits = .staticText
        recolor()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func set(_ value: Int, popping: Bool) {
        let previous = earned
        earned = value
        recolor()
        guard popping, !UIAccessibility.isReduceMotionEnabled, value > previous else { return }
        for index in previous..<min(value, marks.count) {
            let pop = CASpringAnimation(keyPath: "transform.scale")
            pop.fromValue = 2.1
            pop.toValue = 1
            pop.damping = 13
            pop.stiffness = 260
            pop.duration = pop.settlingDuration
            marks[index].add(pop, forKey: "pop")
        }
    }

    private func recolor() {
        for (index, mark) in marks.enumerated() {
            let on = index < earned
            mark.fillColor = (on ? RaceUI.gold : UIColor.white.withAlphaComponent(0.26)).cgColor
            mark.strokeColor = (on ? RaceUI.gold : UIColor.clear).cgColor
        }
        accessibilityLabel = L10n.text("%ld of %ld stars", earned, marks.count)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = min(bounds.height, bounds.width / CGFloat(marks.count))
        for (index, mark) in marks.enumerated() {
            mark.frame = CGRect(x: CGFloat(index) * side * 1.08, y: (bounds.height - side) / 2, width: side, height: side)
            mark.path = RaceUI.starPath(in: mark.bounds).cgPath
            mark.lineWidth = side * 0.09
        }
    }
}

@MainActor final class RaceMeter: UIView {
    private let fill = CALayer()
    private let delta = CALayer()
    private let notch = CALayer()
    private var value: CGFloat = 0
    private var reference: CGFloat?
    var tint = UIColor.white { didSet { recolor() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = RaceUI.groove
        layer.masksToBounds = true
        for part in [delta, fill, notch] { layer.addSublayer(part) }
        notch.backgroundColor = UIColor.white.cgColor
        recolor()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func set(_ next: CGFloat, against base: CGFloat? = nil, duration: Double = 0) {
        value = min(1, max(0, next))
        reference = base.map { min(1, max(0, $0)) }
        recolor()
        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1))
        CATransaction.setDisableActions(duration <= 0)
        place()
        CATransaction.commit()
    }

    private func recolor() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.backgroundColor = tint.cgColor
        if let reference {
            delta.backgroundColor = (value >= reference ? RaceUI.positive : RaceUI.danger.withAlphaComponent(0.8)).cgColor
        }
        delta.isHidden = reference == nil
        notch.isHidden = true
        CATransaction.commit()
    }

    private func place() {
        let low = min(value, reference ?? value), high = max(value, reference ?? value)
        fill.frame = CGRect(x: 0, y: 0, width: bounds.width * low, height: bounds.height)
        delta.frame = CGRect(x: 0, y: 0, width: bounds.width * high, height: bounds.height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        place()
        CATransaction.commit()
    }
}

@MainActor final class RaceGlass: UIView {
    private let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterialDark))
    private let tintLayer = CAGradientLayer()
    let content = UIView()

    init(radius: CGFloat = 22) {
        super.init(frame: .zero)
        blur.layer.cornerRadius = radius
        blur.layer.cornerCurve = .continuous
        blur.clipsToBounds = true
        tintLayer.colors = [UIColor(red: 0.16, green: 0.18, blue: 0.215, alpha: 0.62).cgColor,
                            UIColor(red: 0.075, green: 0.085, blue: 0.105, alpha: 0.72).cgColor]
        blur.contentView.layer.addSublayer(tintLayer)
        addSubview(blur)
        addSubview(content)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.5
        layer.shadowRadius = 34
        layer.shadowOffset = CGSize(width: 0, height: 18)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        blur.frame = bounds
        content.frame = bounds
        tintLayer.frame = bounds
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: blur.layer.cornerRadius).cgPath
    }
}

@MainActor final class RaceSwitch: UISwitch {
    init(on: Bool, id: String, label: String, onChange: @escaping (Bool) -> Void) {
        super.init(frame: .zero)
        onTintColor = RaceUI.accent
        isOn = on
        accessibilityIdentifier = id
        accessibilityLabel = label
        addAction(UIAction { [weak self] _ in if let self { onChange(self.isOn) } }, for: .valueChanged)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
