import UIKit

@MainActor final class RaceSettingsScreen: RaceScreenView {
    override func build() {
        let rect = stage
        header(L10n.text("Settings"), label: game.settingsReturnsTo == .pause ? "Back" : "Back to Home") { [weak game] in game?.closeSettings() }
        let gap = 44 * s
        let column = min((rect.width - gap) / 2, 430 * s)
        let left = rect.midX - gap / 2 - column, right = rect.midX + gap / 2
        let headLine = line(.heading)
        let head = headLine + 10 * s, room = rect.height - 60
        let row = min(58 * s, (room - head) / 5)
        let top = rect.minY + 60 + (room - head - row * 5) * 0.4
        text(L10n.text("Controls"), .heading, CGRect(x: left, y: top, width: column, height: headLine)).accessibilityTraits = .header
        text(L10n.text("Sound and help"), .heading, CGRect(x: right, y: top, width: column, height: headLine)).accessibilityTraits = .header
        let start = top + head

        func slot(_ index: Int, _ x: CGFloat) -> CGRect { CGRect(x: x, y: start + CGFloat(index) * row, width: column, height: row) }
        func rule(_ frame: CGRect) {
            let mark = UIView()
            mark.backgroundColor = UIColor.white.withAlphaComponent(0.09)
            put(mark, CGRect(x: frame.minX, y: frame.maxY - 1, width: frame.width, height: 1))
        }
        func choice(_ index: Int, _ title: String, _ options: [String], _ selected: Int, _ id: String, _ change: @escaping (Int) -> Void) {
            let frame = slot(index, left)
            let tabs = RaceTabs(options.map { L10n.text($0) }, selected: selected, id: id, face: .caption, onChange: change)
            let width = min(column * 0.60, max(150 * s, tabs.fittingWidth * 1.12)), height = max(36, 38 * s)
            text(L10n.text(title), .body, CGRect(x: frame.minX, y: frame.minY, width: column - width - 12, height: row))
            put(tabs, CGRect(x: frame.maxX - width, y: frame.midY - height / 2, width: width, height: height))
            rule(frame)
        }
        func toggle(_ index: Int, _ x: CGFloat, _ title: String, _ on: Bool, _ id: String, _ change: @escaping (Bool) -> Void) {
            let frame = slot(index, x)
            text(L10n.text(title), .body, CGRect(x: frame.minX, y: frame.minY, width: column - 76, height: row))
            let control = RaceSwitch(on: on, id: id, label: L10n.text(title), onChange: change)
            let size = control.intrinsicContentSize
            put(control, CGRect(x: frame.maxX - size.width - 2, y: frame.midY - size.height / 2, width: size.width, height: size.height))
            rule(frame)
        }
        func link(_ index: Int, _ title: String, _ icon: String, _ id: String, _ action: @escaping () -> Void) {
            let frame = slot(index, right)
            let button = RaceLinkRow(L10n.text(title), icon: icon, id: id, action: action)
            put(button, frame)
            if index < 4 { rule(frame) }
        }

        let setup = game.controls.setup
        choice(0, "Steering", ["Buttons", "Slider"], setup.method.rawValue, "settings.steering") { [weak game] value in game?.changeSteering { $0.method = .init(rawValue: value) ?? .buttons } }
        choice(1, "Sensitivity", ["Gentle", "Standard", "Sharp"], setup.feel.rawValue, "settings.feel") { [weak game] value in game?.changeSteering { $0.feel = .init(rawValue: value) ?? .standard } }
        toggle(2, left, "Automatic throttle", game.automaticThrottle, "settings.autoThrottle") { [weak game] in game?.setAutomaticThrottle($0) }
        toggle(3, left, "Left-handed layout", setup.leftHanded, "settings.leftHanded") { [weak game] value in game?.changeSteering { $0.leftHanded = value } }
        toggle(0, right, "Music", game.musicEnabled, "settings.music") { [weak game] in game?.setMusic(enabled: $0) }
        toggle(1, right, "Sound effects", game.soundEnabled, "settings.effects") { [weak game] in game?.setEffects(enabled: $0) }
        link(2, "Driving guide", "route", "settings.guide") { [weak game] in game?.showDrivingGuide(startsRace: false) }
        link(3, "Help & Support", "circle-question-mark", "menu.help") { [weak game] in game?.showInformation(privacy: false) }
        link(4, "Privacy Policy", "shield-check", "menu.privacy") { [weak game] in game?.showInformation(privacy: true) }
        let note = slot(4, left)
        text(L10n.text("Keyboard: A/D steer · W gas · S brake · Space drift · N nitro · Esc pause"), .micro, note, color: RaceUI.tertiary, lines: 2)
    }
}

@MainActor final class RaceLinkRow: UIButton {
    private let mark: UIImageView
    private let title: UILabel
    private let chevron = RaceUI.symbol("chevron-right", color: RaceUI.tertiary)

    init(_ name: String, icon: String, id: String, action: @escaping () -> Void) {
        mark = RaceUI.symbol(icon, color: RaceUI.secondary)
        title = RaceUI.label(name, .body)
        super.init(frame: .zero)
        for view in [mark, title, chevron] { addSubview(view) }
        accessibilityIdentifier = id
        accessibilityLabel = name
        addAction(UIAction { _ in action() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.55 : 1 } }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = min(20 * RaceUI.scale, bounds.height * 0.5)
        mark.frame = CGRect(x: 0, y: (bounds.height - side) / 2, width: side, height: side)
        title.frame = CGRect(x: side + 12, y: 0, width: bounds.width - side * 2 - 24, height: bounds.height)
        chevron.frame = CGRect(x: bounds.width - side * 0.9, y: (bounds.height - side * 0.9) / 2, width: side * 0.9, height: side * 0.9)
    }
}

@MainActor final class RaceGuideScreen: RaceScreenView {
    override func build() {
        let rect = stage
        header(L10n.text("Driving guide"), label: "Back") { [weak game] in
            guard let game else { return }
            game.navigate(game.guideReturnsTo)
        }
        let free = game.selectedMode == .free && game.guideReturnsTo != .settings
        let slider = game.controls.setup.method == .slider
        let steps: [(String, String, [RaceControls.Action])] = [
            ("Steer and brake", slider ? "Drag anywhere on the slider to steer. The wide pedal brakes; use it before a tight corner."
             : "Hold a side to steer. The wide pedal brakes; use it before a tight corner.", [.left, .right, .brake]),
            ("Drift", free ? "Hold DRIFT and steer to swing the tail out. Let go to straighten up."
             : "Hold DRIFT and steer into the corner. Link corners before the bar empties to raise the multiplier.", [.drift]),
            ("Nitro", game.automaticThrottle ? "Drifting fills the tank. Hold NITRO once the road runs straight."
             : "Drift to refill. Hold GAS and NITRO together on straights.", game.automaticThrottle ? [.nitro] : [.gas, .nitro])
        ]
        let gap = 26 * s
        let width = (rect.width - gap * 2) / 3
        let footHeight = max(52, 56 * s)
        let top = rect.minY + 62, bottom = rect.maxY - footHeight - 16 * s
        let art = min(104 * s, (bottom - top) * 0.44)
        let headLine = line(.heading)
        let detailRoom = bottom - top - art - headLine - 28 * s
        for (index, step) in steps.enumerated() {
            let x = rect.minX + CGFloat(index) * (width + gap)
            let side = min(art * 0.92, step.2.count == 1 ? .infinity : (width - 10) / 2.76)
            if slider, index == 0 {
                let rail = put(RaceSteeringSlider(), CGRect(x: x, y: top + (art - side * 0.84) / 2, width: side * 1.84 + 5, height: side * 0.84))
                rail.isHidden = false
                rail.isAccessibilityElement = false
            }
            for (order, action) in step.2.enumerated() where !slider || index > 0 || order == 2 {
                let sample = RacePad(action)
                sample.isUserInteractionEnabled = false
                sample.isAccessibilityElement = false
                sample.accessibilityElementsHidden = true
                put(sample, CGRect(x: x + CGFloat(order) * (side * 0.92 + 5), y: top + (art - side) / 2, width: step.2.count > 1 ? side * 0.92 : side, height: action == .brake ? side * 0.75 : side))
            }
            text(L10n.text(step.0), .heading, CGRect(x: x, y: top + art + 16 * s, width: width, height: headLine))
            let detail = text(L10n.text(step.1), .body, CGRect(x: x, y: top + art + 16 * s + headLine + 6 * s, width: width, height: detailRoom), color: RaceUI.secondary, lines: 0, id: "guide.step.\(index)")
            let fit = detail.sizeThatFits(CGSize(width: width, height: 1000))
            detail.frame.size.height = min(detailRoom, ceil(fit.height))
            detail.adjustsFontSizeToFitWidth = true
        }
        text(L10n.text("Steering, throttle and sound can be changed in Settings."), .caption, CGRect(x: rect.minX, y: rect.maxY - footHeight, width: rect.width * 0.6, height: footHeight), color: RaceUI.tertiary, lines: 2)
        let button = min(230 * s, rect.width * 0.32)
        put(RaceButton(L10n.text(game.guideStartsRace ? "Let's drive" : "Got it"), icon: game.guideStartsRace ? "flag" : "check", kind: .primary, id: "guide.continue") { [weak game] in game?.finishDrivingGuide() },
            CGRect(x: rect.maxX - button, y: rect.maxY - footHeight, width: button, height: footHeight))
    }
}
