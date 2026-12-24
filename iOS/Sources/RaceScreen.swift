import UIKit

@MainActor final class RaceBackdrop: UIView {
    struct Look: Equatable {
        var veil: CGFloat = 0
        var left: CGFloat = 0
        var right: CGFloat = 0
        var top: CGFloat = 0
        var bottom: CGFloat = 0
        var blurred = false

        static let clear = Look()
        static let home = Look(left: 0.92, top: 0.55, bottom: 0.80)
        static let garage = Look(left: 0.94, top: 0.55, bottom: 1)
        static let bench = Look(left: 1, top: 0.40, bottom: 0.35)
        static let showcase = Look(bottom: 0.55)
        static let browse = Look(veil: 0.62, top: 0.30, bottom: 0.45, blurred: true)
        static let paused = Look(veil: 0.42, left: 0.70, blurred: true)
        static let result = Look(right: 1, top: 1, bottom: 0.90)
        static let dark = Look(veil: 1)
    }

    private let blur = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
    private let veil = UIView()
    private let left = CAGradientLayer()
    private let top = CAGradientLayer()
    private let bottom = CAGradientLayer()
    private let right = CAGradientLayer()
    private let hosts = [UIView(), UIView(), UIView(), UIView()]
    private(set) var look = Look.clear

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        blur.alpha = 0
        veil.backgroundColor = RaceUI.background
        veil.alpha = 0
        addSubview(blur)
        addSubview(veil)
        for (host, shade) in zip(hosts, [left, right, top, bottom]) {
            host.layer.addSublayer(shade)
            host.alpha = 0
            addSubview(host)
        }
        func tones(_ values: [CGFloat]) -> [CGColor] { values.map { RaceUI.background.withAlphaComponent($0).cgColor } }
        left.startPoint = CGPoint(x: 0, y: 0.5)
        left.endPoint = CGPoint(x: 1, y: 0.5)
        left.colors = tones([1, 0.88, 0.44, 0])
        left.locations = [0.16, 0.40, 0.72, 1]
        right.startPoint = CGPoint(x: 1, y: 0.5)
        right.endPoint = CGPoint(x: 0, y: 0.5)
        right.colors = left.colors
        right.locations = [0.30, 0.64, 0.82, 1]
        top.colors = tones([0.88, 0.40, 0])
        top.locations = [0, 0.5, 1]
        bottom.colors = tones([0, 0.62, 0.95])
        bottom.locations = [0, 0.55, 1]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        for view in [blur, veil] + hosts { view.frame = bounds }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        left.frame = CGRect(x: 0, y: 0, width: bounds.width * 0.60, height: bounds.height)
        right.frame = CGRect(x: bounds.width * 0.36, y: 0, width: bounds.width * 0.64, height: bounds.height)
        top.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height * 0.34)
        bottom.frame = CGRect(x: 0, y: bounds.height * 0.52, width: bounds.width, height: bounds.height * 0.48)
        CATransaction.commit()
    }

    func set(_ next: Look, duration: Double) {
        guard next != look else { return }
        look = next
        RaceUI.animate(duration) {
            self.blur.alpha = next.blurred ? 1 : 0
            self.veil.alpha = next.veil
            for (host, value) in zip(self.hosts, [next.left, next.right, next.top, next.bottom]) { host.alpha = value }
        }
    }
}

@MainActor final class RacePassthrough: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

@MainActor final class RaceStrip: UIScrollView {
    init(id: String, margins: UIEdgeInsets) {
        super.init(frame: .zero)
        accessibilityIdentifier = id
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        contentInset = UIEdgeInsets(top: 0, left: margins.left, bottom: 0, right: margins.right)
        clipsToBounds = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func reveal(_ target: CGRect, animated: Bool) {
        let start = -contentInset.left
        let end = max(start, contentSize.width + contentInset.right - bounds.width)
        setContentOffset(CGPoint(x: min(end, max(start, target.midX - bounds.width / 2)), y: 0), animated: animated)
    }
}

@MainActor class RaceScreenView: UIView {
    unowned let game: RacingGameViewController
    let layout: RaceLayout
    private var staged = [UIView]()
    var stage: CGRect { layout.stageRect }
    var s: CGFloat { layout.scale }
    var backdrop: RaceBackdrop.Look { .browse }
    private(set) var carArea: CGRect?
    weak var coinLabel: UILabel?

    init(game: RacingGameViewController) {
        self.game = game
        layout = game.layout
        super.init(frame: game.layout.bounds)
        build()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func build() {}

    func arrived() {}

    func frameCar(left: CGFloat, top: CGFloat, bottom: CGFloat) {
        let right = bounds.width - max(20, (bounds.width - stage.maxX) * 0.5)
        carArea = CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    func arrive(animated: Bool) {
        guard animated else { arrived(); return }
        let reduced = game.world?.reduceMotion ?? true
        for (index, view) in staged.enumerated() where view.alpha > 0 {
            let shown = view.alpha, rest = view.transform
            view.alpha = 0
            if !reduced { view.transform = rest.translatedBy(x: 0, y: 14) }
            RaceUI.animate(0.38, delay: min(0.16, Double(index) * 0.016), reduced: reduced) {
                view.alpha = shown
                view.transform = rest
            }
        }
        arrived()
    }

    @discardableResult func put<V: UIView>(_ view: V, _ frame: CGRect, in parent: UIView? = nil) -> V {
        view.frame = frame.integral
        if let parent { parent.addSubview(view) } else { addSubview(view); staged.append(view) }
        return view
    }

    @discardableResult func text(_ string: String, _ face: RaceUI.Face, _ frame: CGRect, color: UIColor = .white, lines: Int = 1,
                                 align: NSTextAlignment = .natural, id: String? = nil, in parent: UIView? = nil) -> UILabel {
        let label = RaceUI.label(string, face, color: color, lines: lines)
        label.textAlignment = align
        label.accessibilityIdentifier = id
        return put(label, frame, in: parent)
    }

    func strip(_ id: String, y: CGFloat, height: CGFloat) -> RaceStrip {
        put(RaceStrip(id: id, margins: UIEdgeInsets(top: 0, left: stage.minX, bottom: 0, right: bounds.width - stage.maxX)),
            CGRect(x: 0, y: y, width: bounds.width, height: height))
    }

    func line(_ face: RaceUI.Face) -> CGFloat { ceil(RaceUI.font(face).lineHeight) }

    func header(_ title: String, id: String = "menu.back", label: String = "Back to Home", back: @escaping () -> Void) {
        let button = RaceButton("", icon: "chevron-left", kind: .round, id: id, action: back)
        button.accessibilityLabel = L10n.text(label)
        put(button, CGRect(x: stage.minX, y: stage.minY, width: 44, height: 44))
        text(title, .title, CGRect(x: stage.minX + 58, y: stage.minY, width: stage.width * 0.36, height: 44)).accessibilityTraits = .header
    }

    @discardableResult func wallet(endingAt end: CGFloat, stars: Bool = true) -> CGFloat {
        let amount = RaceUI.label("", .strong)
        amount.font = RaceUI.digits(18 * s, weight: .bold)
        amount.text = RaceUI.grouped(game.career.save.coins)
        amount.accessibilityLabel = L10n.text("Coins  %ld", game.career.save.coins)
        amount.accessibilityIdentifier = "menu.coins"
        let width = max(24 * s, ceil(amount.intrinsicContentSize.width) + 2)
        put(amount, CGRect(x: end - width, y: stage.minY, width: width, height: 44))
        coinLabel = amount
        var x = end - width - 27 * s
        put(RaceUI.symbol("coins", color: RaceUI.gold), CGRect(x: x, y: stage.minY + 22 - 10 * s, width: 20 * s, height: 20 * s))
        guard stars else { return x }
        let total = RaceUI.label("", .strong)
        total.font = RaceUI.digits(18 * s, weight: .bold)
        total.text = "\(game.career.totalStars)/\(RaceCareer.maximumStars)"
        total.accessibilityLabel = L10n.text("CAREER %ld / %ld STARS", game.career.totalStars, RaceCareer.maximumStars)
        total.accessibilityIdentifier = "career.progress"
        let span = ceil(total.intrinsicContentSize.width) + 2
        x -= 20 * s + span
        put(total, CGRect(x: x, y: stage.minY, width: span, height: 44))
        x -= 26 * s
        let mark = RaceStars(1, count: 1)
        mark.isAccessibilityElement = false
        put(mark, CGRect(x: x, y: stage.minY + 22 - 10 * s, width: 20 * s, height: 20 * s))
        return x
    }

    func refreshCoins() {
        guard let coinLabel else { return }
        let amount = RaceUI.grouped(game.career.save.coins)
        guard coinLabel.text != amount else { return }
        let end = coinLabel.frame.maxX
        coinLabel.text = amount
        coinLabel.accessibilityLabel = L10n.text("Coins  %ld", game.career.save.coins)
        let width = min(coinLabel.frame.width, ceil(coinLabel.intrinsicContentSize.width) + 2)
        coinLabel.frame = CGRect(x: end - width, y: coinLabel.frame.minY, width: width, height: coinLabel.frame.height)
        guard !(game.world?.reduceMotion ?? true) else { return }
        coinLabel.transform = CGAffineTransform(scaleX: 1.22, y: 1.22)
        RaceUI.animate(0.4) { coinLabel.transform = .identity }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }
}

@MainActor final class RaceDialog: UIView {
    private let veil = UIView()
    private let card = RaceGlass(radius: 24)
    private let onClose: () -> Void

    init(layout: RaceLayout, title: String, message: String, confirm: String, confirmIcon: String? = nil, danger: Bool = false,
         cancel: String, onConfirm: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.onClose = onClose
        super.init(frame: layout.bounds)
        accessibilityViewIsModal = true
        veil.frame = bounds
        veil.backgroundColor = UIColor.black.withAlphaComponent(0.58)
        addSubview(veil)
        let s = layout.scale
        let width = min(430 * s, layout.stageRect.width - 24)
        let inset = 26 * s
        let heading = RaceUI.label(title, .title, lines: 2)
        let body = RaceUI.label(message, .body, color: RaceUI.secondary, lines: 0)
        let room = CGSize(width: width - inset * 2, height: 400)
        let headingHeight = ceil(heading.sizeThatFits(room).height), bodyHeight = ceil(body.sizeThatFits(room).height)
        let buttonHeight = max(48, 50 * s)
        let height = inset + headingHeight + 10 * s + bodyHeight + 22 * s + buttonHeight + inset * 0.8
        card.frame = CGRect(x: layout.stageRect.midX - width / 2, y: layout.stageRect.midY - height / 2, width: width, height: height)
        addSubview(card)
        heading.frame = CGRect(x: inset, y: inset, width: room.width, height: headingHeight)
        heading.accessibilityIdentifier = "dialog.title"
        body.frame = CGRect(x: inset, y: heading.frame.maxY + 10 * s, width: room.width, height: bodyHeight)
        let half = (room.width - 12 * s) / 2, y = height - inset * 0.8 - buttonHeight
        let no = RaceButton(cancel, kind: .secondary, id: "dialog.cancel") { [weak self] in self?.close() }
        no.frame = CGRect(x: inset, y: y, width: half, height: buttonHeight)
        let yes = RaceButton(confirm, icon: confirmIcon, kind: danger ? .danger : .primary, face: .strong, id: "dialog.confirm") { [weak self] in
            self?.close()
            onConfirm()
        }
        yes.frame = CGRect(x: inset + half + 12 * s, y: y, width: half, height: buttonHeight)
        for view in [heading, body, no, yes] { card.content.addSubview(view) }
        veil.alpha = 0
        card.alpha = 0
        if !UIAccessibility.isReduceMotionEnabled { card.transform = CGAffineTransform(scaleX: 0.94, y: 0.94) }
        RaceUI.animate(0.26) {
            self.veil.alpha = 1
            self.card.alpha = 1
            self.card.transform = .identity
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func close() {
        guard isUserInteractionEnabled else { return }
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        accessibilityViewIsModal = false
        onClose()
        RaceUI.animate(0.16) { self.alpha = 0 } completion: { self.removeFromSuperview() }
    }
}
