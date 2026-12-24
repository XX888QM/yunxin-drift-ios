import RealityKit
import UIKit
import simd

enum RaceDockSign: Hashable {
    case board, name, port, draught, number(Int), berth(Int), load(Int), lifting, clearance, hook, stop, speed, helmet, hose, truck, gate, exit, stripes

    private var area: SIMD4<Float> {
        switch self {
        case .board: return [0, 0, 1_792, 640]
        case .draught: return [1_792, 0, 256, 640]
        case .name: return [0, 640, 1_280, 288]
        case .port: return [1_280, 640, 768, 288]
        case .number(let value): return [Float((value - 1) % 8) * 256, 928, 256, 256]
        case .berth(let value): return [Float((value - 1) % 4) * 512, 1_184, 512, 256]
        case .load(let value): return [Float(value % 2) * 512, 1_440, 512, 256]
        case .lifting: return [1_024, 1_440, 512, 256]
        case .clearance: return [1_536, 1_440, 512, 256]
        case .hook: return [0, 1_696, 256, 256]
        case .stop: return [256, 1_696, 256, 256]
        case .speed: return [512, 1_696, 256, 256]
        case .helmet: return [768, 1_696, 256, 256]
        case .hose: return [1_024, 1_696, 256, 256]
        case .truck: return [1_280, 1_696, 256, 256]
        case .gate: return [1_536, 1_696, 256, 256]
        case .exit: return [1_792, 1_696, 256, 256]
        case .stripes: return [0, 1_952, 1_024, 96]
        }
    }

    var shape: Float { area.z / area.w }

    var tile: RaceTile {
        let a = area
        return RaceTile(low: [(a.x + 2) / 2_048, 1 - (a.y + a.w - 2) / 2_048], high: [(a.x + a.z - 2) / 2_048, 1 - (a.y + 2) / 2_048])
    }

    private var frame: CGRect { CGRect(x: CGFloat(area.x), y: CGFloat(area.y), width: CGFloat(area.z), height: CGFloat(area.w)) }

    @MainActor static func material() -> any RealityKit.Material {
        if var material = RaceDockyard.graph("HarborSign") as? ShaderGraphMaterial, let sheet {
            RaceSurfaces.set(&material, ["Face": .textureResource(sheet)])
            return material
        }
        var material = RaceSurfaces.printed(sheet, glow: 0.35, roughness: 0.55)
        material.opacityThreshold = 0.5
        return material
    }

    @MainActor static let sheet: TextureResource? = RaceTextures.draw("dock.signs", width: 2_048, height: 2_048, opaque: false) { cg, _ in
        let warm = UIColor(red: 1.0, green: 0.93, blue: 0.80, alpha: 1), ink = UIColor(red: 0.05, green: 0.06, blue: 0.08, alpha: 1)
        let orange = UIColor(red: 1.0, green: 0.36, blue: 0.06, alpha: 1), cyan = UIColor(red: 0.22, green: 0.86, blue: 1.0, alpha: 1)
        let yellow = UIColor(red: 0.98, green: 0.74, blue: 0.06, alpha: 1), blue = UIColor(red: 0.06, green: 0.24, blue: 0.52, alpha: 1), red = UIColor(red: 0.80, green: 0.08, blue: 0.06, alpha: 1)
        func write(_ text: String, _ rect: CGRect, _ size: CGFloat, _ color: UIColor, slant: CGFloat = 0, spacing: CGFloat = 0) {
            RaceTextures.write(text, in: rect, size: size, color: color, slant: slant, spacing: spacing, on: cg)
        }
        func slashes(_ x: CGFloat, _ y: CGFloat, _ height: CGFloat, _ count: Int, _ width: CGFloat, _ color: UIColor) {
            color.setFill()
            for index in 0..<count {
                let start = x + CGFloat(index) * width * 1.75
                cg.move(to: CGPoint(x: start, y: y + height))
                for (dx, dy) in [(height * 0.42, 0.0), (height * 0.42 + width, 0), (width, height)] { cg.addLine(to: CGPoint(x: start + dx, y: y + CGFloat(dy))) }
                cg.closePath()
            }
            cg.fillPath()
        }
        func plate(_ sign: RaceDockSign, _ back: UIColor, _ line: UIColor, round: CGFloat = 18) -> CGRect {
            let rect = sign.frame.insetBy(dx: 4, dy: 4)
            back.setFill()
            cg.addPath(CGPath(rect: rect, transform: nil))
            cg.fillPath()
            cg.setStrokeColor(line.cgColor)
            cg.setLineWidth(8)
            cg.addPath(CGPath(roundedRect: rect.insetBy(dx: 14, dy: 14), cornerWidth: round, cornerHeight: round, transform: nil))
            cg.strokePath()
            return rect
        }

        let board = RaceDockSign.board.frame
        cg.saveGState()
        cg.clip(to: board)
        UIColor(red: 0.012, green: 0.020, blue: 0.040, alpha: 1).setFill()
        cg.fill(board)
        if let wash = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(red: 0.04, green: 0.20, blue: 0.32, alpha: 1).cgColor, UIColor(red: 0.02, green: 0.03, blue: 0.07, alpha: 0).cgColor] as CFArray, locations: [0, 1]) {
            cg.drawLinearGradient(wash, start: CGPoint(x: 0, y: 640), end: CGPoint(x: 0, y: 260), options: [])
        }
        slashes(-60, 30, 580, 3, 78, orange)
        write("YUNXIN", CGRect(x: 470, y: 34, width: 1_270, height: 360), 372, warm, slant: 0.2)
        write("DRIFT", CGRect(x: 500, y: 372, width: 860, height: 220), 206, cyan, slant: 0.2, spacing: 30)
        slashes(1_390, 420, 130, 5, 34, orange)
        for (inset, line, color) in [(CGFloat(14), CGFloat(10), orange), (34, 5, cyan)] {
            cg.setStrokeColor(color.cgColor)
            cg.setLineWidth(line)
            cg.stroke(board.insetBy(dx: inset, dy: inset))
        }
        cg.setFillColor(gray: 0, alpha: 0.30)
        for x in stride(from: 0, to: 1_792, by: 8) { cg.fill(CGRect(x: x, y: 0, width: 2, height: 640)) }
        for y in stride(from: 0, to: 640, by: 8) { cg.fill(CGRect(x: 0, y: y, width: 1_792, height: 2)) }
        cg.restoreGState()

        let column = RaceDockSign.draught.frame
        for step in 0..<8 {
            let y = CGFloat(step) * 80
            write("\(11 - step)M", CGRect(x: column.minX + 60, y: y + 6, width: 180, height: 68), 64, warm)
            warm.setFill()
            cg.fill(CGRect(x: column.minX + 14, y: y + 34, width: 44, height: 12))
            cg.fill(CGRect(x: column.minX + 14, y: y + 72, width: 26, height: 8))
        }

        let name = RaceDockSign.name.frame
        slashes(name.minX + 26, name.minY + 40, 208, 2, 62, orange)
        write("YUNXIN", CGRect(x: name.minX + 300, y: name.minY, width: 950, height: name.height), 262, warm, slant: 0.2)
        let port = RaceDockSign.port.frame
        write("YUNXIN DRIFT", CGRect(x: port.minX + 10, y: port.minY + 10, width: port.width - 20, height: 170), 150, warm)
        write("HARBOR BAY 05", CGRect(x: port.minX + 90, y: port.minY + 178, width: port.width - 180, height: 96), 78, warm, spacing: 8)

        for value in 1...8 { write("\(value)", RaceDockSign.number(value).frame, 262, warm) }
        for value in 1...4 {
            let rect = plate(.berth(value), blue, warm)
            write("BERTH", CGRect(x: rect.minX + 24, y: rect.minY, width: 300, height: rect.height), 108, warm)
            write("\(value)", CGRect(x: rect.maxX - 190, y: rect.minY, width: 170, height: rect.height), 220, warm)
        }
        for (value, text) in [(0, "65 T"), (1, "40 T")] {
            let rect = plate(.load(value), yellow, ink)
            write("SWL", CGRect(x: rect.minX + 26, y: rect.minY, width: 180, height: rect.height), 92, ink)
            write(text, CGRect(x: rect.minX + 206, y: rect.minY, width: 276, height: rect.height), 150, ink)
        }
        var rect = plate(.lifting, red, warm)
        write("DANGER", CGRect(x: rect.minX + 30, y: rect.minY + 18, width: rect.width - 60, height: 126), 118, warm)
        write("当心吊物", CGRect(x: rect.minX + 30, y: rect.minY + 142, width: rect.width - 60, height: 84), 76, warm, spacing: 10)
        rect = plate(.clearance, yellow, ink)
        write("MAX", CGRect(x: rect.minX + 26, y: rect.minY, width: 150, height: rect.height), 78, ink)
        write("5.2 m", CGRect(x: rect.minX + 176, y: rect.minY, width: 306, height: rect.height), 138, ink)

        func triangle(_ area: CGRect) {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: area.midX, y: area.minY + 22))
            path.addLine(to: CGPoint(x: area.maxX - 14, y: area.maxY - 26))
            path.addLine(to: CGPoint(x: area.minX + 14, y: area.maxY - 26))
            path.closeSubpath()
            cg.addPath(path)
            cg.setFillColor(yellow.cgColor)
            cg.fillPath()
            cg.addPath(path)
            cg.setStrokeColor(ink.cgColor)
            cg.setLineJoin(.round)
            cg.setLineWidth(18)
            cg.strokePath()
        }
        func disc(_ area: CGRect, _ fill: UIColor, _ rim: UIColor?) {
            fill.setFill()
            cg.fillEllipse(in: area.insetBy(dx: 12, dy: 12))
            if let rim {
                cg.setStrokeColor(rim.cgColor)
                cg.setLineWidth(26)
                cg.strokeEllipse(in: area.insetBy(dx: 26, dy: 26))
            }
        }
        var spot = RaceDockSign.hook.frame
        triangle(spot)
        cg.setStrokeColor(ink.cgColor)
        cg.setLineCap(.round)
        cg.setLineWidth(15)
        cg.move(to: CGPoint(x: spot.midX, y: spot.minY + 88))
        cg.addLine(to: CGPoint(x: spot.midX, y: spot.minY + 138))
        cg.addArc(center: CGPoint(x: spot.midX, y: spot.minY + 166), radius: 28, startAngle: -.pi / 2, endAngle: .pi * 0.9, clockwise: false)
        cg.strokePath()
        spot = RaceDockSign.stop.frame
        disc(spot, red, nil)
        warm.setFill()
        cg.fill(CGRect(x: spot.minX + 58, y: spot.midY - 20, width: 140, height: 40))
        spot = RaceDockSign.speed.frame
        disc(spot, warm, red)
        write("20", spot.insetBy(dx: 50, dy: 40), 118, ink)
        spot = RaceDockSign.helmet.frame
        disc(spot, blue, warm)
        warm.setFill()
        cg.fillEllipse(in: CGRect(x: spot.midX - 34, y: spot.midY - 22, width: 68, height: 84))
        cg.addArc(center: CGPoint(x: spot.midX, y: spot.midY - 2), radius: 52, startAngle: .pi, endAngle: 0, clockwise: false)
        cg.fillPath()
        cg.fill(CGRect(x: spot.midX - 64, y: spot.midY - 8, width: 128, height: 14))
        rect = plate(.hose, red, warm)
        cg.setStrokeColor(warm.cgColor)
        cg.setLineWidth(20)
        cg.strokeEllipse(in: CGRect(x: rect.midX - 52, y: rect.midY - 52, width: 104, height: 104))
        cg.move(to: CGPoint(x: rect.midX + 52, y: rect.midY))
        cg.addLine(to: CGPoint(x: rect.midX + 74, y: rect.midY + 72))
        cg.strokePath()
        rect = plate(.truck, blue, warm)
        write("P", rect, 190, warm)
        rect = plate(.gate, yellow, ink)
        write("G2", rect, 128, ink)
        rect = plate(.exit, UIColor(red: 0.02, green: 0.36, blue: 0.20, alpha: 1), warm)
        write("OUT", CGRect(x: rect.minX + 20, y: rect.minY + 10, width: rect.width - 40, height: 130), 98, warm)
        warm.setFill()
        cg.move(to: CGPoint(x: rect.midX + 74, y: rect.midY + 52))
        for (dx, dy) in [(20.0, 10.0), (20, 36), (-70, 36), (-70, 68), (20, 68), (20, 94)] { cg.addLine(to: CGPoint(x: rect.midX + CGFloat(dx), y: rect.midY + CGFloat(dy))) }
        cg.closePath()
        cg.fillPath()

        let band = RaceDockSign.stripes.frame
        cg.saveGState()
        cg.clip(to: band)
        yellow.setFill()
        cg.fill(band)
        slashes(band.minX - 60, band.minY, band.height, 17, 38, ink)
        cg.restoreGState()
    }
}
