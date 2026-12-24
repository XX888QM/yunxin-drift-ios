import RealityKit
import UIKit

enum RacePicture {
    @MainActor static func check(_ view: ARView, _ found: @escaping @MainActor @Sendable (Bool) -> Void) {
        view.snapshot(saveToHDR: false, completion: judge(found))
    }

    nonisolated private static func judge(_ found: @escaping @MainActor @Sendable (Bool) -> Void) -> (UIImage?) -> Void {
        { image in
            let shown = image?.cgImage.map(isDrawn) ?? false
            DispatchQueue.main.async { found(shown) }
        }
    }

    nonisolated static func isDrawn(_ image: CGImage) -> Bool {
        let width = 32, height = 16
        var tones = [UInt8](repeating: 0, count: width * height)
        let drawn = tones.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return true }
        return (tones.max() ?? 0) > 44
    }
}

@MainActor final class RaceWordmark: UIView {
    let logo = UILabel()
    private let line = UILabel()

    init(height: CGFloat) {
        super.init(frame: .zero)
        let chinese = L10n.isChinese
        let name = L10n.text("YUNXIN DRIFT")
        let size = height * (chinese ? 0.60 : 0.54), small = size * 0.31
        let letters = NSMutableAttributedString(string: name, attributes: [
            .font: UIFont.systemFont(ofSize: size, weight: .black, width: .condensed), .foregroundColor: UIColor.white,
            .kern: -size * 0.01, .obliqueness: 0.20
        ])
        let range = (name as NSString).range(of: chinese ? "漂移" : "DRIFT")
        if range.location != NSNotFound { letters.addAttribute(.foregroundColor, value: RaceUI.accent, range: range) }
        logo.attributedText = letters
        logo.accessibilityLabel = name
        RaceUI.shade(logo, opacity: 0.4, radius: 8, y: 2)
        line.attributedText = NSAttributedString(string: chinese ? "YUNXIN DRIFT" : "MOTORSPORT", attributes: [
            .font: UIFont.systemFont(ofSize: small, weight: .black, width: .expanded), .foregroundColor: RaceUI.secondary,
            .kern: small * 0.22, .obliqueness: 0.20
        ])
        line.isAccessibilityElement = false
        let wide = ceil(max(letters.size().width + size * 0.3, line.intrinsicContentSize.width + small))
        logo.frame = CGRect(x: 0, y: 0, width: wide, height: size * 1.25)
        line.frame = CGRect(x: 1, y: size * 1.2, width: wide, height: small * 1.4)
        bounds = CGRect(x: 0, y: 0, width: wide, height: line.frame.maxY)
        addSubview(logo)
        addSubview(line)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

@MainActor final class RaceLaunchCover: UIView {
    private let ground = UIView()
    private let glow = CAGradientLayer()
    private let rail = CALayer()
    private let spark = CAGradientLayer()
    private var mark: RaceWordmark?

    init() {
        super.init(frame: .zero)
        ground.backgroundColor = UIColor(named: "LaunchBackground") ?? RaceUI.background
        glow.type = .radial
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        glow.colors = [UIColor(red: 0.30, green: 0.36, blue: 0.47, alpha: 0.34).cgColor, UIColor(red: 0.30, green: 0.36, blue: 0.47, alpha: 0).cgColor]
        ground.layer.addSublayer(glow)
        rail.backgroundColor = UIColor.white.withAlphaComponent(0.13).cgColor
        rail.masksToBounds = true
        spark.startPoint = CGPoint(x: 0, y: 0.5)
        spark.endPoint = CGPoint(x: 1, y: 0.5)
        spark.colors = [RaceUI.accent.withAlphaComponent(0).cgColor, RaceUI.accent.cgColor, RaceUI.accentLight.cgColor]
        rail.addSublayer(spark)
        ground.layer.addSublayer(rail)
        addSubview(ground)
        accessibilityIdentifier = "launch.cover"
        accessibilityViewIsModal = true
        isAccessibilityElement = true
        accessibilityLabel = L10n.text("YUNXIN DRIFT")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func arrange(_ layout: RaceLayout) {
        frame = layout.bounds
        ground.frame = bounds
        mark?.removeFromSuperview()
        let next = RaceWordmark(height: 112 * layout.scale)
        next.center = CGPoint(x: bounds.midX, y: bounds.midY - 12 * layout.scale)
        addSubview(next)
        mark = next
        let width = min(next.bounds.width, bounds.width * 0.5), height = max(2, 2.5 * layout.scale)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.frame = CGRect(x: bounds.midX - bounds.width * 0.42, y: bounds.midY - bounds.height * 0.62, width: bounds.width * 0.84, height: bounds.height * 1.24)
        rail.frame = CGRect(x: bounds.midX - width / 2, y: next.frame.maxY + 26 * layout.scale, width: width, height: height)
        rail.cornerRadius = height / 2
        spark.frame = CGRect(x: -width * 0.34, y: 0, width: width * 0.34, height: height)
        CATransaction.commit()
        let run = CABasicAnimation(keyPath: "position.x")
        run.fromValue = -width * 0.17
        run.toValue = width * 1.17
        run.duration = 1.15
        run.repeatCount = .infinity
        run.timingFunction = CAMediaTimingFunction(controlPoints: 0.45, 0.05, 0.4, 0.95)
        spark.add(run, forKey: "run")
        for (part, wait) in [(glow as CALayer, 0.0), (next.layer, 0.05), (rail, 0.25)] {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.toValue = 1
            fade.duration = 0.35
            fade.beginTime = CACurrentMediaTime() + wait
            fade.fillMode = .backwards
            part.add(fade, forKey: "arrive")
        }
    }

    func leave(to home: RaceWordmark?, reduceMotion: Bool) {
        isUserInteractionEnabled = false
        accessibilityViewIsModal = false
        accessibilityElementsHidden = true
        let target = home.map { $0.convert($0.bounds, to: self) }
        home?.isHidden = true
        RaceUI.animate(0.22, reduced: reduceMotion) { self.rail.opacity = 0 }
        let fly = !reduceMotion && target != nil
        UIView.animate(withDuration: fly ? 0.62 : 0.4, delay: 0, options: [.curveEaseInOut]) {
            self.ground.alpha = 0
            guard fly, let mark = self.mark, let target else {
                self.mark?.alpha = 0
                return
            }
            let share = target.width / max(1, mark.bounds.width)
            mark.transform = CGAffineTransform(scaleX: share, y: share)
            mark.center = CGPoint(x: target.midX, y: target.midY)
        } completion: { _ in
            home?.isHidden = false
            self.removeFromSuperview()
        }
    }
}
