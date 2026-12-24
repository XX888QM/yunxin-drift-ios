import UIKit
import simd


enum Piece {
    case straight(Double, to: Double? = nil)
    case closing(to: Double? = nil)
    case left(Double, Double, to: Double? = nil)
    case right(Double, Double, to: Double? = nil)

    var targetHeight: Double? {
        switch self {
        case .straight(_, let height), .closing(let height), .left(_, _, let height), .right(_, _, let height): return height
        }
    }
}

struct Layout {
    let name: String
    let startHeight: Double
    let rounding: Double
    let pieces: [Piece]
}

let layouts: [Layout] = [
    Layout(name: "coast", startHeight: 2, rounding: 40, pieces: [
        .straight(90),
        .left(120, 45),
        .straight(40),
        .left(60, 45),
        .closing(to: 5),
        .left(24, 100),
        .straight(60, to: 3.5),
        .right(60, 40),
        .left(60, 60),
        .closing(to: 6),
        .left(90, 40),
        .straight(60, to: 3),
        .left(26, 100),
        .straight(50, to: 2),
        .right(100, 25),
        .left(120, 35),
        .straight(50)
    ]),
    Layout(name: "alpine", startHeight: 0, rounding: 40, pieces: [
        .straight(130),
        .left(45, 90, to: 2),
        .straight(160, to: 13),
        .right(19, 180, to: 16),
        .straight(100, to: 23),
        .left(19, 180, to: 26),
        .straight(210, to: 40),
        .left(32, 90, to: 41),
        .straight(40),
        .right(40, 40, to: 39.5),
        .left(40, 80, to: 37),
        .right(40, 40, to: 35),
        .closing(to: 28),
        .left(36, 90, to: 24),
        .straight(60, to: 19.5),
        .right(50, 35, to: 16),
        .left(50, 35, to: 12.5),
        .closing(to: 2.5),
        .left(40, 90, to: 0),
        .straight(130)
    ]),
    Layout(name: "city", startHeight: 0, rounding: 40, pieces: [
        .straight(180),
        .left(22, 90),
        .straight(330, to: 1.5),
        .left(20, 90),
        .straight(160),
        .right(26, 45),
        .left(26, 45),
        .straight(60, to: 1),
        .left(24, 90),
        .straight(110, to: 0),
        .right(20, 90),
        .closing(),
        .left(22, 90),
        .closing(),
        .left(25, 90),
        .straight(200)
    ]),
    Layout(name: "desert", startHeight: 0, rounding: 50, pieces: [
        .straight(180),
        .left(110, 50),
        .straight(150, to: 5),
        .right(70, 40, to: 8),
        .left(80, 80, to: 12),
        .closing(to: 9),
        .left(24, 110, to: 8),
        .straight(170, to: 2),
        .right(60, 50, to: 0.5),
        .left(70, 70, to: 5),
        .straight(120, to: 9),
        .right(150, 20, to: 11),
        .left(150, 20, to: 13),
        .closing(to: 11),
        .left(110, 40, to: 9),
        .straight(150, to: 5),
        .left(26, 100, to: 1),
        .straight(150, to: 0)
    ]),
    Layout(name: "harbor", startHeight: 0, rounding: 30, pieces: [
        .straight(140),
        .right(28, 40),
        .left(28, 40),
        .straight(70),
        .left(18, 90),
        .straight(80),
        .left(20, 90),
        .straight(70),
        .right(30, 30),
        .left(30, 30),
        .closing(),
        .right(17, 180),
        .straight(100),
        .left(20, 90),
        .straight(60),
        .left(18, 90),
        .straight(120),
        .right(26, 45),
        .left(26, 45),
        .straight(60),
        .left(20, 90),
        .straight(50),
        .right(30, 35),
        .left(30, 35),
        .closing(),
        .left(22, 90),
        .straight(80)
    ])
]

func require(_ condition: Bool, _ message: @autoclosure () -> String) {
    guard !condition else { return }
    FileHandle.standardError.write((message() + "\n").data(using: .utf8)!)
    exit(1)
}

func walk(_ layout: Layout) -> (points: [(position: SIMD2<Double>, station: Double)], rawHeights: [(station: Double, height: Double)], length: Double) {
    var pieces = layout.pieces
    func heading(after count: Int) -> Double {
        pieces.prefix(count).reduce(0.0) { total, piece in
            switch piece {
            case .left(_, let degrees, _): return total + degrees * .pi / 180
            case .right(_, let degrees, _): return total - degrees * .pi / 180
            default: return total
            }
        }
    }
    let turned = heading(after: pieces.count) * 180 / .pi
    require(abs(abs(turned) - 360) < 0.001, "\(layout.name): the pieces turn \(turned) degrees, not a full lap")
    let closing = pieces.indices.filter { if case .closing = pieces[$0] { return true } else { return false } }
    require(closing.count == 2, "\(layout.name): exactly two closing straights are needed")

    func trace(_ pieces: [Piece], emit: ((SIMD2<Double>, Double) -> Void)? = nil, ramp: ((Double, Double?) -> Void)? = nil) -> SIMD2<Double> {
        var position = SIMD2<Double>.zero
        var heading = 0.0
        var station = 0.0
        for piece in pieces {
            switch piece {
            case .straight(let length, _):
                let forward = SIMD2(cos(heading), sin(heading))
                let lead = min(15, length / 3)
                var stops = [lead]
                let middle = Int(((length - 2 * lead) / 80).rounded(.up))
                for index in 1...max(1, middle) { stops.append(lead + (length - 2 * lead) * Double(index) / Double(max(1, middle))) }
                stops.append(length)
                for stop in stops where length >= 10 || stop == length { emit?(position + forward * stop, station + stop) }
                position += forward * length
                station += length
            case .left(let radius, let degrees, _), .right(let radius, let degrees, _):
                let sign: Double = { if case .left = piece { return 1 } else { return -1 } }()
                let angle = degrees * .pi / 180
                let easing = min(0.5 * radius * angle, 10 + 0.3 * radius)
                let length = radius * angle + easing
                let spans = max(4, Int((degrees / 18).rounded(.up)) + 2)
                let stepsPerSpan = Int((length / Double(spans) / 0.05).rounded(.up))
                let step = length / Double(spans * stepsPerSpan)
                let entry = heading
                for index in 0..<(spans * stepsPerSpan) {
                    let middle = (Double(index) + 0.5) * step
                    let bend = sign / radius * min(1, middle / easing, (length - middle) / easing)
                    heading += bend * step / 2
                    position += SIMD2(cos(heading), sin(heading)) * step
                    heading += bend * step / 2
                    if (index + 1) % stepsPerSpan == 0 { emit?(position, station + Double(index + 1) * step) }
                }
                heading = entry + sign * angle
                station += length
            case .closing:
                require(false, "closing straights are solved before tracing")
            }
            ramp?(station, piece.targetHeight)
        }
        return position
    }

    var open = pieces
    for index in closing { open[index] = .straight(0, to: pieces[index].targetHeight) }
    let gap = trace(open)
    let first = heading(after: closing[0]), second = heading(after: closing[1])
    let a = SIMD2(cos(first), sin(first)), b = SIMD2(cos(second), sin(second))
    let determinant = a.x * b.y - a.y * b.x
    require(abs(determinant) > 0.01, "\(layout.name): the closing straights must not be parallel")
    let lengths = [(-gap.x * b.y + gap.y * b.x) / determinant, (-a.x * gap.y + a.y * gap.x) / determinant]
    require(lengths.allSatisfy { $0 > 20 }, "\(layout.name): closing straights come out as \(lengths) m")
    print("   \(layout.name): closing straights \(lengths.map { f($0) }) m")
    for (index, length) in zip(closing, lengths) { pieces[index] = .straight(length, to: pieces[index].targetHeight) }

    var points = [(position: SIMD2<Double>, station: Double)]()
    var ramps = [(station: Double, height: Double)]()
    var height = layout.startHeight
    ramps.append((0, height))
    let end = trace(pieces, emit: { points.append(($0, $1)) }, ramp: { station, target in
        height = target ?? height
        ramps.append((station, height))
    })
    require(simd_length(end) < 0.05 && abs(height - layout.startHeight) < 0.001, "\(layout.name) does not close: \(end), height \(height)")
    let length = points.last!.station
    points.removeLast()
    points.insert((.zero, 0), at: 0)
    return (points, ramps, length)
}

func heightProfile(_ ramps: [(station: Double, height: Double)], length: Double, rounding: Double) -> (Double) -> Double {
    let count = Int(length.rounded(.up))
    var raw = (0..<count).map { index -> Double in
        let station = Double(index) * length / Double(count)
        let next = ramps.firstIndex { $0.station > station } ?? ramps.count - 1
        let from = ramps[max(0, next - 1)], to = ramps[next]
        return to.station > from.station ? from.height + (to.height - from.height) * (station - from.station) / (to.station - from.station) : to.height
    }
    let reach = max(1, Int(rounding / 2))
    for _ in 0..<2 {
        raw = raw.indices.map { index in
            (-reach...reach).reduce(0) { $0 + raw[((index + $1) % count + count) % count] } / Double(2 * reach + 1)
        }
    }
    return { station in
        let position = station / length * Double(count)
        let low = Int(position.rounded(.down))
        let t = position - Double(low)
        return raw[(low % count + count) % count] * (1 - t) + raw[((low + 1) % count + count) % count] * t
    }
}

func build(_ layout: Layout) -> (controls: [SIMD3<Double>], track: RaceTrack) {
    let (points, ramps, length) = walk(layout)
    let height = heightProfile(ramps, length: length, rounding: layout.rounding)
    let low = points.reduce(SIMD2(repeating: Double.infinity)) { simd_min($0, $1.position) }
    let high = points.reduce(SIMD2(repeating: -Double.infinity)) { simd_max($0, $1.position) }
    let centre = (low + high) / 2
    let controls = points.map { point -> SIMD3<Double> in
        let plan = point.position - centre
        return SIMD3((plan.x * 10).rounded() / 10, (plan.y * 10).rounded() / 10, (height(point.station) * 100).rounded() / 100)
    }
    let track = RaceTrack(id: 0, name: layout.name, subtitle: "", theme: .coast, unlockStars: 0, rivals: [], driftStars: [],
                          checkpointStartTime: 0, gateBonus: 0, controls: controls)
    return (controls, track)
}

func f(_ value: Double, _ digits: Int = 1) -> String { String(format: "%.\(digits)f", value) }

struct Figures {
    var minimumRadius = Double.infinity
    var minimumRadiusAt = 0.0
    var steepest = 0.0
    var lowest = Double.infinity
    var highest = -Double.infinity
    var closestApproach = Double.infinity
    var straightBefore = 0.0
    var straightAfter = 0.0
    var flatOut = 0.0
    var sharpestJoint = 0.0
    var corners = [(start: Double, radius: Double, degrees: Double)]()
}

func figures(_ track: RaceTrack) -> Figures {
    var result = Figures()
    for metre in 0..<Int(track.length) {
        let sample = track.sample(at: Double(metre))
        result.steepest = max(result.steepest, abs(sample.grade))
        result.lowest = min(result.lowest, sample.height)
        result.highest = max(result.highest, sample.height)
    }
    let pieces = track.points.count - 1
    for index in 0..<pieces {
        let before = track.points[index + 1] - track.points[index]
        let after = track.points[(index + 1) % pieces + 1] - track.points[(index + 1) % pieces]
        let bend = abs(raceAngle(atan2(after.x, after.y) - atan2(before.x, before.y)))
        result.sharpestJoint = max(result.sharpestJoint, bend)
        let radius = (simd_length(before) + simd_length(after)) / 2 / max(bend, 0.000001)
        if radius < result.minimumRadius { result.minimumRadius = radius; result.minimumRadiusAt = track.distances[index + 1] }
    }
    let spots = stride(from: 0.0, to: track.length, by: 4).map { ($0, track.sample(at: $0).position) }
    for (index, first) in spots.enumerated() {
        for second in spots[(index + 1)...] {
            let apart = min(second.0 - first.0, track.length - (second.0 - first.0))
            if apart > 80 { result.closestApproach = min(result.closestApproach, simd_distance(first.1, second.1)) }
        }
    }
    while result.straightAfter < track.length, abs(track.curvature(at: result.straightAfter)) < 1.0 / 500 { result.straightAfter += RaceTrack.analysisStep }
    while result.straightBefore < track.length, abs(track.curvature(at: -result.straightBefore - RaceTrack.analysisStep)) < 1.0 / 500 { result.straightBefore += RaceTrack.analysisStep }
    let flagship = track.speedProfile(lateralGrip: 19.3, topSpeed: 50, braking: 10)
    var run = 0.0
    for index in 0..<(flagship.count * 2) {
        run = flagship[index % flagship.count] >= 49.99 ? run + RaceTrack.analysisStep : 0
        result.flatOut = max(result.flatOut, min(run, track.length))
    }
    var seen = Set<Int>()
    for distance in stride(from: 0.0, to: track.length, by: RaceTrack.analysisStep) {
        guard let corner = track.corner(at: distance), seen.insert(corner).inserted else { continue }
        var tightest = 0.0, turned = 0.0, along = distance
        while track.corner(at: along) == corner, along < distance + track.length {
            tightest = max(tightest, abs(track.curvature(at: along)))
            turned += track.curvature(at: along) * RaceTrack.analysisStep
            along += RaceTrack.analysisStep
        }
        result.corners.append((Double(corner) * RaceTrack.analysisStep, 1 / tightest, turned * 180 / .pi))
    }
    result.corners.sort { $0.start < $1.start }
    return result
}

func draw(_ layout: Layout, _ track: RaceTrack, _ figures: Figures, to url: URL) {
    let size = CGSize(width: 1400, height: 1150)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(size: size, format: format).pngData { page in
        let context = page.cgContext
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        context.setFillColor(UIColor(white: 0.1, alpha: 1).cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        let low = track.points.reduce(SIMD2(repeating: Double.infinity)) { simd_min($0, $1) }
        let high = track.points.reduce(SIMD2(repeating: -Double.infinity)) { simd_max($0, $1) }
        let map = CGRect(x: 40, y: 290, width: size.width - 80, height: size.height - 330)
        let scale = min(map.width / (high.x - low.x + 60), map.height / (high.y - low.y + 60))
        func place(_ point: SIMD2<Double>) -> CGPoint {
            CGPoint(x: map.midX + (point.x - (low.x + high.x) / 2) * scale, y: map.midY + (point.y - (low.y + high.y) / 2) * scale)
        }
        func text(_ string: String, at point: CGPoint, color: UIColor = .white, size: CGFloat = 13) {
            let font = UIFont.systemFont(ofSize: size)
            context.saveGState()
            context.translateBy(x: point.x, y: point.y + font.lineHeight)
            context.scaleBy(x: 1, y: -1)
            (string as NSString).draw(at: .zero, withAttributes: [.foregroundColor: color, .font: font])
            context.restoreGState()
        }
        context.setLineJoin(.round)
        context.setLineWidth(22.4 * scale)
        context.setStrokeColor(UIColor(white: 0.25, alpha: 1).cgColor)
        context.addLines(between: track.points.map(place))
        context.strokePath()
        let range = max(0.5, figures.highest - figures.lowest)
        context.setLineWidth(15 * scale)
        context.setLineCap(.round)
        for index in 0..<(track.points.count - 1) {
            let share = (track.heights[index] - figures.lowest) / range
            context.setStrokeColor(UIColor(hue: 0.62 * (1 - share), saturation: 0.75, brightness: 0.85, alpha: 1).cgColor)
            context.move(to: place(track.points[index]))
            context.addLine(to: place(track.points[index + 1]))
            context.strokePath()
        }
        for distance in stride(from: 0.0, to: track.length, by: 100) {
            let sample = track.sample(at: distance)
            let spot = place(sample.position + sample.right * 16)
            context.setFillColor(UIColor.white.cgColor)
            context.fillEllipse(in: CGRect(x: place(sample.position).x - 2.5, y: place(sample.position).y - 2.5, width: 5, height: 5))
            text(distance == 0 ? "START" : "\(Int(distance))", at: CGPoint(x: spot.x - 12, y: spot.y - 7), color: distance == 0 ? .green : .white, size: 11)
        }
        for corner in figures.corners {
            let sample = track.sample(at: corner.start + 10)
            let spot = place(sample.position - sample.right * 20)
            text("R\(Int(corner.radius))", at: CGPoint(x: spot.x - 12, y: spot.y - 7), color: .yellow, size: 11)
        }
        text("\(layout.name)   \(f(track.length)) m   min radius \(f(figures.minimumRadius)) m   height \(f(figures.lowest))...\(f(figures.highest)) m   steepest \(f(figures.steepest * 100))%",
             at: CGPoint(x: 40, y: size.height - 30), size: 16)
        let plot = CGRect(x: 60, y: 40, width: size.width - 120, height: 200)
        context.setStrokeColor(UIColor(white: 0.4, alpha: 1).cgColor)
        context.setLineWidth(1)
        context.stroke(plot)
        context.setStrokeColor(UIColor.orange.cgColor)
        context.setLineWidth(2)
        context.addLines(between: stride(from: 0.0, through: track.length, by: 2).map {
            CGPoint(x: plot.minX + $0 / track.length * plot.width, y: plot.minY + 8 + (track.height(at: $0) - figures.lowest) / range * (plot.height - 16))
        })
        context.strokePath()
        for distance in stride(from: 0.0, to: track.length, by: 100) {
            text("\(Int(distance))", at: CGPoint(x: plot.minX + distance / track.length * plot.width - 8, y: plot.minY - 18), size: 10)
        }
        text("\(f(figures.highest)) m", at: CGPoint(x: plot.minX - 50, y: plot.maxY - 14), size: 10)
        text("\(f(figures.lowest)) m", at: CGPoint(x: plot.minX - 50, y: plot.minY), size: 10)
    }
    try! image.write(to: url)
}

let arguments = CommandLine.arguments.dropFirst()
let only = arguments.first { layouts.map(\.name).contains($0) }
for layout in layouts where only == nil || only == layout.name {
    let (controls, track) = build(layout)
    let figures = figures(track)
    print("== \(layout.name): \(f(track.length)) m, \(controls.count) control points, \(track.points.count - 1) pieces")
    print("   min radius \(f(figures.minimumRadius)) m at \(Int(figures.minimumRadiusAt)) m, sharpest joint \(f(figures.sharpestJoint * 180 / .pi)) deg")
    print("   height \(f(figures.lowest))...\(f(figures.highest)) m, steepest grade \(f(figures.steepest * 100))%")
    print("   closest approach of separate stretches \(f(figures.closestApproach)) m")
    print("   start straight \(f(figures.straightBefore)) m before the line + \(f(figures.straightAfter)) m after, longest flat-out stretch \(f(figures.flatOut)) m")
    print("   \(figures.corners.count) corners: " + figures.corners.map { "@\(Int($0.start)) R\(Int($0.radius)) \(Int($0.degrees))deg" }.joined(separator: ", "))
    if arguments.contains("points") {
        var lines = [String]()
        var line = ""
        for control in controls {
            let entry = "[\(f(control.x)), \(f(control.y)), \(f(control.z, 2))]"
            if line.count + entry.count > 118 { lines.append(line); line = "" }
            line += (line.isEmpty ? "" : ", ") + entry
        }
        lines.append(line)
        print(lines.map { "            " + $0 }.joined(separator: ",\n"))
    }
    if let flag = arguments.firstIndex(of: "picture"), arguments.indices.contains(flag + 1) {
        draw(layout, track, figures, to: URL(fileURLWithPath: arguments[flag + 1]).appendingPathComponent("\(layout.name).png"))
    }
}
