import UIKit

struct RaceTrackShape {
    let path: CGPath
    let transform: (SIMD2<Double>, Double) -> CGPoint

    init(track: RaceTrack, in rect: CGRect, tilt: CGFloat = 1, shear: CGFloat = 0, lift: CGFloat = 0) {
        let arena = track.id == RaceTrack.arena.id
        func raw(_ point: SIMD2<Double>, _ height: Double) -> CGPoint {
            CGPoint(x: -point.x + shear * point.y, y: -tilt * point.y - height * lift)
        }
        let source = CGMutablePath()
        if arena {
            let outer = RaceTrack.arenaRadius + track.halfWidth
            source.addEllipse(in: CGRect(x: -outer, y: -outer * tilt, width: outer * 2, height: outer * 2 * tilt))
        } else {
            for (index, point) in track.points.enumerated() {
                let place = raw(point, track.heights[index])
                if index == 0 { source.move(to: place) } else { source.addLine(to: place) }
            }
            source.closeSubpath()
        }
        let box = source.boundingBoxOfPath
        let scale = min(rect.width / max(1, box.width), rect.height / max(1, box.height))
        var map = CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
                                    tx: rect.midX - box.midX * scale, ty: rect.midY - box.midY * scale)
        path = source.copy(using: &map) ?? source
        let place = map
        transform = { raw($0, $1).applying(place) }
    }
}

@MainActor final class RaceMinimap: UIView {
    private let road = CALayer()
    private var gates = [CALayer]()
    private var rivals = [CALayer]()
    private let player = CAShapeLayer()
    private var shape: RaceTrackShape?
    private var raceID: UUID?
    private var drawnSize = CGSize.zero
    private var passed = -1

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        layer.addSublayer(road)
        let arrow = CGMutablePath()
        arrow.move(to: CGPoint(x: 0, y: -7))
        arrow.addLine(to: CGPoint(x: 5.5, y: 6))
        arrow.addLine(to: CGPoint(x: 0, y: 3))
        arrow.addLine(to: CGPoint(x: -5.5, y: 6))
        arrow.closeSubpath()
        player.path = arrow
        player.fillColor = RaceUI.accent.cgColor
        player.strokeColor = UIColor.white.cgColor
        player.lineWidth = 1.2
        player.lineJoin = .round
        player.actions = ["position": NSNull(), "transform": NSNull()]
        layer.addSublayer(player)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if drawnSize != bounds.size { raceID = nil }
    }

    private func dot(_ side: CGFloat, color: UIColor) -> CALayer {
        let mark = CALayer()
        mark.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        mark.cornerRadius = side / 2
        mark.backgroundColor = color.cgColor
        mark.borderColor = UIColor.black.withAlphaComponent(0.5).cgColor
        mark.borderWidth = 0.8
        mark.actions = ["position": NSNull(), "backgroundColor": NSNull(), "bounds": NSNull()]
        layer.insertSublayer(mark, below: player)
        return mark
    }

    private func install(_ race: RaceSimulation) {
        guard bounds.width > 20, bounds.height > 20 else { return }
        raceID = race.id
        drawnSize = bounds.size
        passed = -1
        (gates + rivals).forEach { $0.removeFromSuperlayer() }
        let next = RaceTrackShape(track: race.track, in: bounds.insetBy(dx: 9, dy: 9))
        shape = next
        let arena = race.track.id == RaceTrack.arena.id
        let image = UIGraphicsImageRenderer(size: bounds.size).image { renderer in
            let context = renderer.cgContext
            context.setLineJoin(.round)
            context.setLineCap(.round)
            context.addPath(next.path)
            context.setStrokeColor(UIColor.black.withAlphaComponent(0.42).cgColor)
            context.setLineWidth(6.5)
            context.strokePath()
            context.addPath(next.path)
            context.setStrokeColor(UIColor.white.withAlphaComponent(0.92).cgColor)
            context.setLineWidth(2.6)
            context.strokePath()
            guard !arena else { return }
            let start = race.track.sample(at: RaceTrack.startLine)
            let half = race.track.halfWidth * 1.9
            let a = next.transform(start.position - start.right * half * 2.2, start.height)
            let b = next.transform(start.position + start.right * half * 2.2, start.height)
            context.setLineCap(.butt)
            context.setStrokeColor(UIColor.white.cgColor)
            context.setLineWidth(2.4)
            context.move(to: a)
            context.addLine(to: b)
            context.strokePath()
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        road.frame = bounds
        road.contentsScale = image.scale
        road.contents = image.cgImage
        gates = race.checkpointGates.map { gate in
            let mark = dot(6, color: .white)
            let sample = race.track.sample(at: gate.distance)
            mark.position = next.transform(sample.position, sample.height)
            return mark
        }
        rivals = race.mode == .circuit ? race.opponents.map { _ in dot(7, color: RaceUI.gold) } : []
        CATransaction.commit()
    }

    func update(_ race: RaceSimulation) {
        if raceID != race.id { install(race) }
        guard let shape else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (mark, car) in zip(rivals, race.opponents) { mark.position = shape.transform(car.position, race.track.height(at: car.lastAlong)) }
        player.position = shape.transform(race.player.position, race.track.height(at: race.player.lastAlong))
        player.setAffineTransform(CGAffineTransform(rotationAngle: -CGFloat(race.player.heading)))
        if race.checkpointsPassed != passed {
            passed = race.checkpointsPassed
            for (index, mark) in gates.enumerated() {
                let next = index == passed
                mark.backgroundColor = (index < passed ? UIColor.white.withAlphaComponent(0.3) : next ? RaceUI.ice : UIColor.white).cgColor
                mark.bounds.size = CGSize(width: next ? 10 : 6, height: next ? 10 : 6)
                mark.cornerRadius = next ? 5 : 3
            }
        }
        CATransaction.commit()
    }
}
