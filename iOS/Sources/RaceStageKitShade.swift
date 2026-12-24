import CoreGraphics
import RealityKit
import UIKit
import simd

struct RaceSilhouette: Sendable {
    static let side = 96
    let cover: [Float]

    init(cover: [Float]) { self.cover = cover }

    @MainActor init?(image: CGImage) {
        let side = Self.side
        var bytes = [UInt8](repeating: 0, count: side * side)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        cover = bytes.map { Float($0) / 255 }
    }

    func sample(_ u: Float, _ v: Float) -> Float {
        guard u >= 0, u < 1, v >= 0, v < 1 else { return 0 }
        let side = Self.side
        let x = u * Float(side) - 0.5, y = (1 - v) * Float(side) - 0.5
        let c = max(0, min(side - 2, Int(x))), r = max(0, min(side - 2, Int(y)))
        let tx = max(0, min(1, x - Float(c))), ty = max(0, min(1, y - Float(r)))
        return cover.withUnsafeBufferPointer { cover in
            let start = r * side + c
            let low = cover[start] * (1 - tx) + cover[start + 1] * tx
            let high = cover[start + side] * (1 - tx) + cover[start + side + 1] * tx
            return low + (high - low) * ty
        }
    }

    @MainActor private static func draw(_ body: (CGContext, CGFloat) -> Void) -> RaceSilhouette {
        let size = CGFloat(side)
        let image = RaceTextures.image(width: side, height: side, opaque: false) { cg, _ in
            cg.setFillColor(UIColor.black.cgColor)
            cg.setStrokeColor(UIColor.black.cgColor)
            body(cg, size)
        }
        return image.flatMap { RaceSilhouette(image: $0) } ?? RaceSilhouette(cover: Array(repeating: 1, count: side * side))
    }

    @MainActor private static func dapple(_ cg: CGContext, in inside: (Double, Double) -> Double, count: Int, radius: ClosedRange<Double>, seed: Int) {
        var dice = RaceDice(seed)
        for _ in 0..<count {
            let x = dice.roll(), y = dice.roll()
            guard dice.roll() < inside(x, y) else { continue }
            let r = dice.roll(radius.lowerBound, radius.upperBound)
            cg.fillEllipse(in: CGRect(x: (x - r) * Double(side), y: (y - r * 0.8) * Double(side), width: 2 * r * Double(side), height: 1.6 * r * Double(side)))
        }
    }

    @MainActor static let crown = draw { cg, s in
        cg.fill(CGRect(x: s * 0.475, y: s * 0.55, width: s * 0.05, height: s * 0.45))
        dapple(cg, in: { x, y in
            let d = simd_length(SIMD2((x - 0.5) / 0.46, (y - 0.34) / 0.33))
            return d < 1 ? 1 - d * 0.35 : 0
        }, count: 1_150, radius: 0.016...0.052, seed: 11)
    }

    @MainActor static let conifer = draw { cg, s in
        cg.fill(CGRect(x: s * 0.48, y: s * 0.5, width: s * 0.04, height: s * 0.5))
        dapple(cg, in: { x, y in
            let tier = 0.75 + 0.25 * abs(sin(y * 34))
            return y < 0.92 && abs(x - 0.5) < (0.03 + y * 0.44) * tier ? 0.95 : 0
        }, count: 2_300, radius: 0.012...0.034, seed: 23)
    }

    @MainActor static let palm = draw { cg, s in
        cg.fill(CGRect(x: s * 0.485, y: s * 0.24, width: s * 0.03, height: s * 0.76))
        for index in 0..<13 {
            let angle = Double(index) / 13 * 2 * .pi
            let tip = CGPoint(x: s * (0.5 + 0.47 * cos(angle)), y: s * (0.24 + 0.20 * sin(angle) + 0.05))
            cg.setLineWidth(s * 0.045)
            cg.setLineDash(phase: 0, lengths: [s * 0.028, s * 0.012])
            cg.move(to: CGPoint(x: s * 0.5, y: s * 0.24))
            cg.addQuadCurve(to: tip, control: CGPoint(x: (s * 0.5 + tip.x) / 2, y: min(tip.y, s * 0.24) - s * 0.05))
            cg.strokePath()
        }
    }

    @MainActor static let shrub = draw { cg, s in
        dapple(cg, in: { x, y in
            let d = simd_length(SIMD2((x - 0.5) / 0.48, (y - 0.62) / 0.4))
            return d < 1 ? 0.95 : 0
        }, count: 620, radius: 0.02...0.055, seed: 31)
    }

    @MainActor static let post = draw { cg, s in cg.fill(CGRect(x: s * 0.38, y: 0, width: s * 0.24, height: s)) }
    @MainActor static let sign = draw { cg, s in
        cg.fill(CGRect(x: s * 0.02, y: s * 0.02, width: s * 0.96, height: s * 0.5))
        cg.fill(CGRect(x: s * 0.16, y: s * 0.5, width: s * 0.05, height: s * 0.5))
        cg.fill(CGRect(x: s * 0.79, y: s * 0.5, width: s * 0.05, height: s * 0.5))
    }
    @MainActor static let truss = draw { cg, s in
        cg.setLineWidth(s * 0.03)
        cg.stroke(CGRect(x: s * 0.02, y: s * 0.02, width: s * 0.96, height: s * 0.96))
        for index in 0..<12 {
            let x = s * CGFloat(index) / 12, next = s * CGFloat(index + 1) / 12
            cg.move(to: CGPoint(x: index.isMultiple(of: 2) ? x : next, y: 0))
            cg.addLine(to: CGPoint(x: index.isMultiple(of: 2) ? next : x, y: s))
        }
        cg.strokePath()
    }
}

@MainActor final class RaceShadeMap {
    static let lapTexel = 0.15
    static let lapReach = 9.3
    static let lapWidth = 2_048
    static let lapPad = 4
    static let veilReach = 6.0
    let lane: RaceLane
    let away: SIMD2<Float>
    let drop: Float
    let origin: SIMD2<Double>
    let texel: Double
    let width: Int
    let height: Int
    let band: Int
    let strips: Int
    let stripLength: Double
    private(set) var light: [Float]
    private(set) var verge: [Float]
    private(set) var accent: [Float]
    private(set) var pool: [Float]
    private var lapLight: [Float]
    private var lapRubber: [Float]
    private var lapPatch: [Float]
    private var lapPool: [Float]
    private let columns: Int
    var muted = false
    private var settled = false
    private var plan: TextureResource?
    private var cover = [UInt8]()
    private var columnSpot: [SIMD2<Float>]
    private var columnRight: [SIMD2<Float>]

    init(lane: RaceLane, sun: SIMD3<Float>, margin: Double = 130) {
        self.lane = lane
        let level = SIMD2<Float>(sun.x, sun.z)
        let run = max(0.001, simd_length(level))
        away = -level / run
        drop = min(3.2, run / max(0.05, sun.y))
        let low = lane.low - margin, span = lane.high - lane.low + margin * 2
        texel = max(span.x, span.y) / 2_048
        origin = low
        width = Int((span.x / texel / 4).rounded(.up)) * 4
        height = Int((span.y / texel / 4).rounded(.up)) * 4
        band = Int((Self.lapReach * 2 / Self.lapTexel).rounded(.up)) + 4
        stripLength = Double(Self.lapWidth - Self.lapPad * 2) * Self.lapTexel
        strips = Int((lane.length / stripLength).rounded(.up))
        columns = Int((lane.length / Self.lapTexel).rounded(.up))
        light = Array(repeating: 1, count: width * height)
        verge = Array(repeating: 0, count: width * height)
        accent = Array(repeating: 0, count: width * height)
        pool = Array(repeating: 0, count: width * height)
        lapLight = Array(repeating: 1, count: columns * band)
        lapRubber = Array(repeating: 0, count: columns * band)
        lapPatch = Array(repeating: 0, count: columns * band)
        lapPool = Array(repeating: 0, count: columns * band)
        columnSpot = []
        columnRight = []
        columnSpot.reserveCapacity(columns)
        columnRight.reserveCapacity(columns)
        for index in 0..<columns {
            let frame = lane.frame(at: Double(index) * Self.lapTexel)
            columnSpot.append(SIMD2(Float(frame.position.x), Float(frame.position.y)))
            columnRight.append(SIMD2(Float(frame.right.x), Float(frame.right.y)))
        }
    }

    func lapCoordinate(along: Double, lateral: Double, strip: Int) -> SIMD2<Float> {
        let start = Double(strip) * stripLength
        let u = ((along - start) / Self.lapTexel + Double(Self.lapPad)) / Double(Self.lapWidth)
        let v = (Double(strip * band) + (lateral + Self.lapReach) / Self.lapTexel + 2) / Double(strips * band)
        return [Float(u), Float(v)]
    }

    private enum Channel { case shade, pool }

    private func stamp(_ centre: SIMD2<Double>, radius: Double, _ channel: Channel, _ value: (SIMD2<Float>) -> Float) {
        guard !settled, !muted else { return }
        let c0 = max(0, Int((centre.x - radius - origin.x) / texel)), c1 = min(width - 1, Int((centre.x + radius - origin.x) / texel) + 1)
        let r0 = max(0, Int((centre.y - radius - origin.y) / texel)), r1 = min(height - 1, Int((centre.y + radius - origin.y) / texel) + 1)
        if c0 <= c1, r0 <= r1 {
            let ox = Float(origin.x), oy = Float(origin.y), size = Float(texel)
            for row in r0...r1 {
                for column in c0...c1 {
                    let amount = value([ox + (Float(column) + 0.5) * size, oy + (Float(row) + 0.5) * size])
                    guard amount > 0.003 else { continue }
                    let index = row * width + column
                    if channel == .shade { light[index] *= 1 - amount } else { pool[index] = min(1, pool[index] + amount) }
                }
            }
        }
        let near = radius + Self.lapReach
        let limit = near * near
        let stride = 6
        var column = 0
        let spot = SIMD2<Float>(Float(centre.x), Float(centre.y))
        while column < columns {
            guard Double(simd_distance_squared(columnSpot[column], spot)) <= limit else {
                column += stride
                continue
            }
            for index in column..<min(columns, column + stride) {
                let start = columnSpot[index], right = columnRight[index]
                for row in 0..<band {
                    let lateral = (Float(row) - 1.5) * Float(Self.lapTexel) - Float(Self.lapReach)
                    let amount = value(start + right * lateral)
                    guard amount > 0.003 else { continue }
                    let slot = index * band + row
                    if channel == .shade { lapLight[slot] *= 1 - amount } else { lapPool[slot] = min(1, lapPool[slot] + amount) }
                }
            }
            column += stride
        }
    }

    func contact(_ spot: SIMD2<Double>, radius: Double, strength: Float = 0.6) {
        let centre = SIMD2<Float>(Float(spot.x), Float(spot.y)), r = Float(radius)
        stamp(spot, radius: radius, .shade) { point in
            let t = max(0, 1 - simd_distance(point, centre) / r)
            return strength * t * t * (3 - 2 * t)
        }
    }

    func cast(_ shape: RaceSilhouette, at spot: SIMD2<Double>, width: Double, height: Double, strength: Float = 0.92) {
        guard height > 0.1, width > 0.05 else { return }
        let length = Float(height) * drop
        let start = SIMD2<Float>(Float(spot.x), Float(spot.y)), direction = away
        let side = SIMD2<Float>(-direction.y, direction.x), wide = Float(width)
        let middle = spot + SIMD2(Double(direction.x), Double(direction.y)) * Double(length) / 2
        let radius = simd_length(SIMD2(width / 2, Double(length) / 2)) + 0.3
        stamp(middle, radius: radius, .shade) { point in
            let gap = point - start
            let v = simd_dot(gap, direction) / length
            let u = simd_dot(gap, side) / wide + 0.5
            return shape.sample(u, v) * strength * (1 - v * 0.18)
        }
    }

    func prism(_ spot: SIMD2<Double>, size: SIMD2<Double>, yaw: Float, height: Double, base: Double = 0, strength: Float = 0.92) {
        let length = Float(height - base) * drop, offset = Float(base) * drop
        let start = SIMD2<Float>(Float(spot.x), Float(spot.y)) + away * offset
        let right = SIMD2<Float>(cos(yaw), -sin(yaw)), forward = SIMD2<Float>(sin(yaw), cos(yaw))
        let half = SIMD2<Float>(Float(size.x) / 2, Float(size.y) / 2)
        let slide = SIMD2<Float>(simd_dot(away, right), simd_dot(away, forward)) * length
        let middle = SIMD2<Double>(Double(start.x + away.x * length / 2), Double(start.y + away.y * length / 2))
        let radius = simd_length(size) / 2 + Double(length) / 2 + 0.4
        stamp(middle, radius: radius, .shade) { point in
            let gap = point - start
            let local = SIMD2<Float>(simd_dot(gap, right), simd_dot(gap, forward))
            var enter: Float = 0, leave: Float = 1
            for axis in 0..<2 {
                let edge = half[axis] + 0.12
                if abs(slide[axis]) < 1e-4 {
                    if abs(local[axis]) > edge { return 0 }
                    continue
                }
                let a = (local[axis] - edge) / slide[axis], b = (local[axis] + edge) / slide[axis]
                enter = max(enter, min(a, b))
                leave = min(leave, max(a, b))
            }
            return leave > enter ? strength * min(1, (leave - enter) * length * 1.6 + 0.25) : 0
        }
    }

    func glow(_ spot: SIMD2<Double>, radius: Double, strength: Float = 0.8) {
        let centre = SIMD2<Float>(Float(spot.x), Float(spot.y)), r = Float(radius)
        stamp(spot, radius: radius, .pool) { point in
            let t = max(0, 1 - simd_distance_squared(point, centre) / (r * r))
            return strength * t * t * t
        }
    }

    func soil(_ spot: SIMD2<Double>, radius: Double, strength: Float = 1, verge asVerge: Bool = false) {
        guard !settled, !muted else { return }
        let c0 = max(0, Int((spot.x - radius - origin.x) / texel)), c1 = min(width - 1, Int((spot.x + radius - origin.x) / texel) + 1)
        let r0 = max(0, Int((spot.y - radius - origin.y) / texel)), r1 = min(height - 1, Int((spot.y + radius - origin.y) / texel) + 1)
        guard c0 <= c1, r0 <= r1 else { return }
        for row in r0...r1 {
            for column in c0...c1 {
                let point = origin + SIMD2(Double(column) + 0.5, Double(row) + 0.5) * texel
                let t = max(0, 1 - simd_distance(point, spot) / radius)
                let amount = strength * Float(min(1, t * 2.2))
                let index = row * width + column
                if asVerge { verge[index] = max(verge[index], amount) } else { accent[index] = max(accent[index], amount) }
            }
        }
    }

    func layVerge(reach: Double) {
        ribbon(from: 0, to: lane.length, inner: -reach, outer: reach, feather: 3.2) { slot, amount in self.verge[slot] = max(self.verge[slot], amount) }
    }

    func layAccent(from: Double, to: Double, inner: Double, outer: Double, feather: Double = 4) {
        ribbon(from: from, to: to, inner: inner, outer: outer, feather: feather) { slot, amount in self.accent[slot] = max(self.accent[slot], amount) }
    }

    private func ribbon(from: Double, to: Double, inner: Double, outer: Double, feather: Double, _ put: (Int, Float) -> Void) {
        guard !settled, !muted else { return }
        let low = min(inner, outer), high = max(inner, outer)
        var along = from
        while along <= to {
            let frame = lane.frame(at: along)
            var lateral = low - feather
            while lateral <= high + feather {
                let spot = frame.plan(lateral)
                let column = Int((spot.x - origin.x) / texel), row = Int((spot.y - origin.y) / texel)
                if column > 0, row > 0, column < width - 1, row < height - 1 {
                    let edge = min(lateral - low, high - lateral) / feather
                    let amount = Float(max(0, min(1, edge * 0.5 + 0.5)))
                    put(row * width + column, amount)
                    put(row * width + column + 1, amount)
                    put((row + 1) * width + column, amount)
                }
                lateral += texel * 0.8
            }
            along += texel * 0.8
        }
    }

    func layRubber() {
        for column in 0..<columns {
            let along = Double(column) * Self.lapTexel
            let centre = lane.racing(at: along)
            let bend = min(1, abs(lane.frame(at: along + 4).curvature) * 38)
            let busy = 0.42 + 0.58 * bend
            let drift = RaceNoise.value(along / 21, 3.7, seed: 9) * 0.35
            for row in 0..<band {
                let lateral = (Double(row) - 1.5) * Self.lapTexel - Self.lapReach
                var total = 0.0
                for tyre in [-0.82, 0.82] {
                    let gap = (lateral - centre - drift - tyre) / 0.42
                    total += exp(-gap * gap)
                }
                let wide = (lateral - centre) / (1.9 + bend * 0.9)
                total = total * 0.75 + exp(-wide * wide) * 0.55
                lapRubber[column * band + row] = Float(min(1, total * busy))
            }
        }
    }

    func layPatches(seed: Int) {
        var dice = RaceDice(seed)
        var along = 40.0
        while along < lane.length - 30 {
            along += dice.roll(38, 120)
            let length = dice.roll(4, 26), wide = dice.roll(1.4, 3.6), centre = dice.roll(-5, 5), tone = Float(dice.roll(0.35, 1))
            let first = Int(along / Self.lapTexel), last = min(columns - 1, Int((along + length) / Self.lapTexel))
            guard first < last else { break }
            for column in first...last {
                let end = min(column - first, last - column)
                for row in 0..<band {
                    let lateral = (Double(row) - 1.5) * Self.lapTexel - Self.lapReach
                    let edge = wide / 2 - abs(lateral - centre)
                    guard edge > 0 else { continue }
                    let seam = edge < 0.16 || end < 1
                    lapPatch[column * band + row] = seam ? 1 : tone * 0.55
                }
            }
        }
    }

    func lapTexture() -> TextureResource? {
        let rows = strips * band, wide = Self.lapWidth
        var bytes = [UInt8](repeating: 0, count: wide * rows * 4)
        bytes.withUnsafeMutableBufferPointer { out in
            for strip in 0..<strips {
                let start = strip * (wide - Self.lapPad * 2)
                for column in 0..<wide {
                    let place = start + column - Self.lapPad
                    let source = ((place % columns) + columns) % columns
                    for row in 0..<band {
                        let from = source * band + row, to = ((strip * band + row) * wide + column) * 4
                        out[to] = UInt8(max(0, min(1, lapLight[from])) * 255)
                        out[to + 1] = UInt8(lapRubber[from] * 255)
                        out[to + 2] = UInt8(lapPatch[from] * 255)
                        out[to + 3] = UInt8(lapPool[from] * 255)
                    }
                }
            }
        }
        return Self.texture(bytes, width: wide, height: rows)
    }

    func planTexture() -> TextureResource? {
        if let plan { return plan }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBufferPointer { out in
            for index in 0..<(width * height) {
                let row = index / width, column = index % width
                let rim = row == 0 || column == 0 || row == height - 1 || column == width - 1
                out[index * 4] = rim ? 255 : UInt8(max(0, min(1, light[index])) * 255)
                out[index * 4 + 1] = rim ? 0 : UInt8(verge[index] * 255)
                out[index * 4 + 2] = rim ? 0 : UInt8(accent[index] * 255)
                out[index * 4 + 3] = rim ? 0 : UInt8(pool[index] * 255)
            }
        }
        plan = Self.texture(bytes, width: width, height: height)
        return plan
    }

    func composite(width: Int, height: Int, _ pixel: (Int) -> (UInt8, UInt8, UInt8, UInt8)) -> TextureResource? {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBufferPointer { out in
            for index in 0..<(width * height) {
                let (r, g, b, a) = pixel(index)
                out[index * 4] = r
                out[index * 4 + 1] = g
                out[index * 4 + 2] = b
                out[index * 4 + 3] = a
            }
        }
        return Self.texture(bytes, width: width, height: height)
    }

    func settle() {
        settled = true
        spread()
        verge = []
        accent = []
        pool = []
        lapLight = []
        lapRubber = []
        lapPatch = []
        lapPool = []
    }

    private func spread() {
        let columns = width / 2, rows = height / 2, reach = Int((Self.veilReach / texel / 2).rounded(.up)), window = Float(reach * 2 + 1)
        var dark = [Float](repeating: 0, count: columns * rows)
        for row in 0..<rows {
            for column in 0..<columns {
                let at = row * 2 * width + column * 2
                dark[row * columns + column] = max(0, min(1, (0.72 - (light[at] + light[at + 1] + light[at + width] + light[at + width + 1]) / 4) / 0.34))
            }
        }
        func smooth(_ lines: Int, _ length: Int, line: Int, step: Int) {
            var copy = [Float](repeating: 0, count: length)
            for index in 0..<lines {
                for slot in 0..<length { copy[slot] = dark[index * line + slot * step] }
                var sum = copy[0..<min(length, reach)].reduce(0, +)
                for slot in 0..<length {
                    if slot + reach < length { sum += copy[slot + reach] }
                    if slot > reach { sum -= copy[slot - reach - 1] }
                    dark[index * line + slot * step] = sum / window
                }
            }
        }
        smooth(rows, columns, line: columns, step: 1)
        smooth(columns, rows, line: 1, step: columns)
        cover = dark.map { UInt8(max(0, min(1, $0)) * 255) }
    }

    func veil(sun: SIMD3<Float>) -> ShaderGraphMaterial? {
        guard !cover.isEmpty, var material = RaceSurfaces.graph("Veil") as? ShaderGraphMaterial,
              let mask = try? TextureResource(dimensions: .dimensions(width: width / 2, height: height / 2), format: .raw(pixelFormat: .r8Unorm), contents: .init(mipmapLevels: [.mip(data: Data(cover), bytesPerRow: width / 2)])) else { return nil }
        RaceSurfaces.set(&material, ["Mask": .textureResource(mask), "Origin": .simd2Float(SIMD2(Float(origin.x), Float(origin.y))), "Span": .simd2Float(planScale),
                                     "Slope": .simd2Float(SIMD2(sun.x, sun.z) / sun.y), "Sun": .simd3Float(sun), "Rise": .float(sun.y * RaceCanopy.lift)])
        material.faceCulling = .back
        return material
    }

    func veiled(_ spot: SIMD2<Double>) -> Bool {
        let columns = width / 2, rows = height / 2, place = (spot - origin) / (texel * 2) - 0.5, column = Int(place.x.rounded(.down)), row = Int(place.y.rounded(.down))
        guard column >= 0, row >= 0, column < columns - 1, row < rows - 1 else { return false }
        let tx = place.x - Double(column), ty = place.y - Double(row), start = row * columns + column
        let low = Double(cover[start]) * (1 - tx) + Double(cover[start + 1]) * tx, high = Double(cover[start + columns]) * (1 - tx) + Double(cover[start + columns + 1]) * tx
        return low + (high - low) * ty >= 127.5
    }

    func sample(_ spot: SIMD2<Double>) -> Float {
        let place = (spot - origin) / texel - 0.5, column = Int(place.x.rounded(.down)), row = Int(place.y.rounded(.down))
        guard column >= 0, row >= 0, column < width - 1, row < height - 1 else { return 1 }
        let tx = Float(place.x - Double(column)), ty = Float(place.y - Double(row)), start = row * width + column
        let low = light[start] + (light[start + 1] - light[start]) * tx, high = light[start + width] + (light[start + width + 1] - light[start + width]) * tx
        return low + (high - low) * ty
    }

    var planScale: SIMD2<Float> { [Float(1 / (Double(width) * texel)), Float(1 / (Double(height) * texel))] }

    private static func texture(_ base: [UInt8], width: Int, height: Int) -> TextureResource? {
        var levels = [TextureResource.Contents.MipmapLevel]()
        var bytes = base, w = width, h = height
        while true {
            levels.append(.mip(data: Data(bytes), bytesPerRow: w * 4))
            if w == 1, h == 1 { break }
            let nw = max(1, w / 2), nh = max(1, h / 2)
            var next = [UInt8](repeating: 0, count: nw * nh * 4)
            bytes.withUnsafeBufferPointer { source in
                next.withUnsafeMutableBufferPointer { out in
                    for y in 0..<nh {
                        let y0 = min(h - 1, y * 2) * w, y1 = min(h - 1, y * 2 + 1) * w
                        for x in 0..<nw {
                            let x0 = min(w - 1, x * 2), x1 = min(w - 1, x * 2 + 1)
                            for channel in 0..<4 {
                                let sum = Int(source[(y0 + x0) * 4 + channel]) + Int(source[(y0 + x1) * 4 + channel])
                                    + Int(source[(y1 + x0) * 4 + channel]) + Int(source[(y1 + x1) * 4 + channel])
                                out[(y * nw + x) * 4 + channel] = UInt8((sum + 2) / 4)
                            }
                        }
                    }
                }
            }
            bytes = next
            w = nw
            h = nh
        }
        return try? TextureResource(dimensions: .dimensions(width: width, height: height), format: .raw(pixelFormat: .rgba8Unorm), contents: .init(mipmapLevels: levels))
    }
}

@MainActor final class RaceCanopy {
    let root = ModelEntity()
    private let sun: SIMD3<Float>
    static let lift: Float = 44

    init(sun: SIMD3<Float>, material: any RealityKit.Material) {
        self.sun = sun
        root.name = "car.canopy"
        root.isEnabled = false
        var profile = RaceKitMesh()
        profile.box(RaceFrame(origin: [0, 0.34, 0]), size: [0.94, 0.68, 1])
        profile.box(RaceFrame(origin: [0, 0.82, -0.15]), size: [0.84, 0.36, 0.70])
        if let shape = try? profile.resource(name: "car.canopy") { root.model = ModelComponent(mesh: shape, materials: [material]) }
    }

    func cover(_ car: RaceCar, road: RaceTrack.Sample) {
        let incline = simd_quatf(angle: -Float(atan(road.grade)), axis: [Float(road.right.x), 0, Float(road.right.y)])
        root.isEnabled = true
        root.transform = Transform(scale: RaceVehicleModel.size(of: car.vehicleID) + [0.12, 0.08, 0.16], rotation: incline * simd_quatf(angle: Float(car.heading), axis: [0, 1, 0]),
                                   translation: SIMD3(Float(car.position.x), Float(road.height), Float(car.position.y)) + sun * Self.lift)
    }
}
