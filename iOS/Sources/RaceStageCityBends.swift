import RealityKit
import UIKit
import simd

extension RaceCityBuilder {
    func bends() {
        for (from, to, side, strip, light) in [(181.0, 226.0, 1.0, 0, SIMD3<Float>(1.0, 0.36, 0.05)), (564, 604, 1, 4, [0.05, 0.60, 1.0]), (888, 936, 1, 5, [1.0, 0.12, 0.40]),
                                               (1_052, 1_098, -1, 4, [0.05, 0.60, 1.0]), (1_152, 1_196, 1, 0, [1.0, 0.36, 0.05]), (1_378, 1_430, 1, 5, [1.0, 0.12, 0.40])] {
            let slim = strip == 4
            ribbon(from: from + (slim ? 6 : 0), to: to - (slim ? 6 : 0), side: side, offset: 11.9, low: slim ? 1.02 : 0.86, height: slim ? 0.60 : 0.82, strip: strip, speed: -0.16, light: light)
        }
        cinema(at: 205)
        carPark(at: 585)
        sodaCorner(at: 912)
        pagoda(at: 1_083, side: -1, offset: 23)
        riverSign()
        neonRing(at: 1_404)
    }

    private func cinema(at along: Double) {
        hero(at: along, offset: 17.5, bays: 8, floors: 9, advert: nil, led: .redLight)
        _ = claim("shop", [46], [], at: along)
        let reel = RaceCityTile.street(.cinema), red = RaceCityTile.street(.lacquer), steps = 14, from = along - 17, step = 34.0 / Double(steps)
        for index in 0..<steps {
            let a = lane.frame(at: from + Double(index) * step), b = lane.frame(at: from + Double(index + 1) * step), low: Float = 4.7, tall: Float = 1.7
            stage.draw(RaceCityFinish.block, along: a.along, reach: .street) { mesh in
                mesh.pane(a.point(13.4, low), b.point(13.4, low), b.point(13.4, low + tall), a.point(13.4, low + tall), RaceTile(low: reel.low, high: reel.high), [0.2, 0.62])
                mesh.pane(b.point(13.4, low), a.point(13.4, low), a.point(17.3, low), b.point(17.3, low), red, [0, 0.10])
                mesh.pane(a.point(13.4, low), b.point(13.4, low), b.point(17.3, low), a.point(17.3, low), red, [0, 0.10])
                mesh.pane(a.point(13.4, low + tall), b.point(13.4, low + tall), b.point(17.3, low + tall), a.point(17.3, low + tall), RaceCityTile.street(.roofing), .zero)
                for lateral in [14.1, 15.1, 16.1] {
                    for part in 0..<2 {
                        let at = lane.frame(at: a.along + (Double(part) + 0.5) * step / 2)
                        mesh.slab(at.local(lateral, low - 0.04), [0.13, 0.07, 0.13], RaceCityTile.swatch(.warmLight), [0, 5], base: true)
                    }
                }
                for y in [low, low + tall] { mesh.pole(a.point(13.36, y), b.point(13.36, y), 0.05, RaceCityTile.swatch(.amberLight), [0, 3.4], sides: 5) }
            }
            if index.isMultiple(of: 3) { bright([1.0, 0.66, 0.36], at: a.point(14, 4), radius: 7, strength: 0.85) }
        }
        stage.draw(RaceCityFinish.signs, along: along, reach: .skyline) { $0.sheet(facing(along, 1, 13.2).moved(0, 7.9, 0), 11.2, 2.8, RaceCityTile.fascia(46), [0.1, 1.25]) }
        for (spot, advert) in [(along - 13.5, RaceCityAdvert.film), (along + 13.5, .bloom), (along, .film)] {
            let wall = facing(spot, 1, spot == along ? 17.2 : 15.6)
            poster(advert, wall.moved(0, spot == along ? 15.4 : 12.2, 0), height: 9.6)
        }
        for index in 0..<8 { folk(at: along - 14 + Double(index) * 3.9, side: 1, offset: 13.6 + dice.roll(0, 1.4)) }
        stage.landmarks.insert("city.cinema")
        stage.featureCount += 1
    }

    private func carPark(at along: Double) {
        let frame = facing(along, 1, 17), here = spot(frame), wide: Float = 27.5, deep: Float = 13, rise: Float = 3.1, levels = 5
        guard fits(RaceCityPlot(frame, width: wide, depth: deep)) else { return }
        plots.append(RaceCityPlot(frame, width: wide, depth: deep))
        _ = claim("shop", [47], [], at: along)
        let concrete = RaceCityTile.street(.concrete), wet = RaceCityTile.street(.barrier), soffit = RaceCityTile.street(.soffit), centre = frame.moved(0, 0, -deep / 2)
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            for level in 0...levels {
                let y = Float(level) * rise + (level == 0 ? 0 : 0.4)
                mesh.slab(centre.moved(0, y, 0), [wide, 0.30, deep], level == 0 ? RaceCityTile.street(.tar) : soffit, .zero, spread: 6)
                guard level > 0 else { continue }
                mesh.slab(frame.moved(0, y + 0.55, 0.02), [wide, 0.95, 0.18], wet, [0.3, 0])
                mesh.slab(frame.moved(0, y + 1.06, 0.06), [wide, 0.07, 0.10], RaceCityTile.swatch(level.isMultiple(of: 2) ? .blueLight : .coolLight), [0, 2.4])
                for side: Float in [-1, 1] { mesh.slab(centre.moved(side * wide / 2, y + 0.55, 0), [0.18, 0.95, deep], wet, [0.3, 0]) }
            }
            for column in 0...5 {
                let x = (Float(column) / 5 - 0.5) * (wide - 0.8)
                for z: Float in [-0.4, -deep + 0.4] { mesh.slab(frame.moved(x, Float(levels) * rise / 2, z), [0.55, Float(levels) * rise + 0.8, 0.55], concrete) }
            }
            for level in 0..<levels {
                let y = Float(level + 1) * rise + 0.2
                mesh.slab(centre.moved(0, y - rise / 2 + 0.2, -deep * 0.30), [wide - 1, rise - 0.5, 0.2], concrete, [0, 0.10])
                for x: Float in [-9.5, -3.2, 3.2, 9.5] { mesh.slab(centre.moved(x, y - 0.06, 1.2), [3.6, 0.06, 0.16], RaceCityTile.swatch(level == 2 ? .warmLight : .coolLight), [0, 5]) }
            }
            mesh.sheet(frame.moved(0, 0.17, -2.8).tipped(-.pi / 2), 5.2, 5.2, RaceCityTile.street(.ramp), [0, 0.12])
            mesh.sheet(frame.moved(wide / 2 - 3.0, Float(levels) * rise + 3.4, 0.3), 5.2, 5.2, RaceCityTile.street(.parkingSign), [0.2, 1.0])
            mesh.slab(frame.moved(wide / 2 - 3.0, Float(levels) * rise + 3.4, 0.12), [5.5, 5.5, 0.28], RaceCityTile.swatch(.graphite), [0.3, 0])
            for x: Float in [-2.7, 2.7] { mesh.slab(frame.moved(x, 1.6, 0.1), [0.35, 3.2, 0.5], RaceCityTile.street(.hazard), [0.3, 0.05]) }
        }
        stage.draw(RaceCityFinish.signs, at: here, reach: .skyline) { $0.sheet(frame.moved(-3.2, Float(levels) * rise + 2.4, 0.3), 12.8, 3.2, RaceCityTile.fascia(47), [0.1, 1.25]) }
        for level in 0..<levels {
            for slot in 0..<6 where dice.roll() < 0.62 {
                car(frame.moved((Float(slot) - 2.5) * 4.1 + dice.float(-0.3, 0.3), Float(level) * rise + (level == 0 ? 0.16 : 0.56), -3.4).turned(dice.roll() < 0.5 ? 0 : .pi), at: here, reach: .sidewalk, lit: dice.roll() < 0.25, stacked: true)
            }
        }
        for x: Float in [-9, 0, 9] {
            bright([0.80, 0.90, 1.0], at: frame.point(x, 5, -2), radius: 8, strength: 0.7)
            bright([0.30, 0.55, 1.0], at: frame.point(x, 14, 1), radius: 8, strength: 0.5)
        }
        stage.landmarks.insert("city.car-park")
        stage.featureCount += 1
    }

    private func sodaCorner(at along: Double) {
        hero(at: along, offset: 18, bays: 8, floors: 11, advert: nil, led: .pinkLight)
        let frame = facing(along, 1, 16.6), here = spot(frame), iron = RaceCityTile.swatch(.graphite)
        poster(.noodles, frame.moved(-5.6, 13.2, 0.3).turned(-0.30), height: 11)
        poster(.radio, frame.moved(5.6, 13.2, 0.3).turned(0.30), height: 11)
        let can = frame.moved(0, 7.9, 3.4), tilted = can.turned(-0.35).tipped(0.26), soda = RaceCityTile.soda
        stage.draw(RaceCityFinish.neon, at: here, reach: .skyline) { mesh in
            let sides = 26, tall: Float = 6.6, round: Float = 1.95
            for index in 0..<sides {
                let p = Float(index) / Float(sides), q = Float(index + 1) / Float(sides), a = p * 2 * .pi, b = q * 2 * .pi
                func rim(_ angle: Float, _ y: Float, _ r: Float) -> SIMD3<Float> { tilted.point(sin(angle) * r, y, cos(angle) * r) }
                let u0 = abs((p * 2).truncatingRemainder(dividingBy: 1) - 0.0), u1 = u0 + 2 / Float(sides), wide = soda.high.x - soda.low.x
                let tile = RaceTile(low: [soda.low.x + u0 * wide, soda.low.y], high: [soda.low.x + min(1, u1) * wide, soda.high.y])
                mesh.pane(rim(a, 0, round), rim(b, 0, round), rim(b, tall, round), rim(a, tall, round), tile, [1.4, 1.15])
            }
        }
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            for (y, r) in [(Float(-0.28), Float(1.70)), (6.6, 1.95)] {
                let first = mesh.positions.count
                mesh.lathe(tilted.moved(0, y, 0), profile: y < 0 ? [[r, 0], [1.95, 0.28]] : [[1.95, 0], [1.62, 0.42], [1.50, 0.42], [1.44, 0.30], [0.01, 0.30]], sides: 26)
                mesh.recast(from: first, RaceCityTile.swatch(.silver), [1.2, 0.35])
            }
            mesh.pole(tilted.point(0, 0.4, -1.8), frame.point(0, 9.5, -0.6), 0.22, iron)
            mesh.pole(tilted.point(0, 5.8, -1.8), frame.point(0, 13.5, -0.6), 0.22, iron)
        }
        for x: Float in [-5, 0, 5] { bright([1.0, 0.25, 0.50], at: frame.point(x, 9, 4), radius: 11, strength: 0.6) }
        stage.landmarks.insert("city.soda-corner")
        stage.featureCount += 1
    }

    private func hip(_ mesh: inout RaceKitMesh, _ frame: RaceFrame, half: Float, rise: Float, top: Float) {
        let green = RaceCityTile.street(.glazed), gold = RaceCityTile.swatch(.brass), red = RaceCityTile.street(.lacquer), steps = 8
        for side in 0..<4 {
            let face = frame.turned(Float(side) * .pi / 2)
            func edge(_ t: Float) -> SIMD3<Float> { face.point(t * half, pow(abs(t), 3.4) * rise * 0.45, half * (1 + 0.05 * pow(abs(t), 4))) }
            func waist(_ t: Float) -> SIMD3<Float> { face.point(t * half * 0.70, rise * 0.42 + pow(abs(t), 3.4) * rise * 0.12, half * 0.70) }
            func peak(_ t: Float) -> SIMD3<Float> { face.point(t * top, rise, top) }
            for step in 0..<steps {
                let p = Float(step) / Float(steps) * 2 - 1, q = Float(step + 1) / Float(steps) * 2 - 1
                mesh.pane(edge(p), edge(q), waist(q), waist(p), green, [0.8, 0.02])
                mesh.pane(waist(p), waist(q), peak(q), peak(p), green, [0.8, 0.02])
                mesh.pane(edge(q), edge(p), face.point(p * top, -0.1, top), face.point(q * top, -0.1, top), red, [0, 0.30])
                mesh.pole(edge(p), edge(q), 0.07, gold, [0.6, 0.9], sides: 5)
            }
            mesh.pole(edge(1), waist(1), 0.10, green, [0.5, 0.02], sides: 5)
            mesh.pole(waist(1), peak(1), 0.10, green, [0.5, 0.02], sides: 5)
        }
    }

    private func pagoda(at along: Double, side: Double, offset: Double) {
        let front = facing(along, side, offset), here = spot(front), base = front.moved(0, 0, -5)
        guard fits(RaceCityPlot(front, width: 12, depth: 12)) else { return }
        plots.append(RaceCityPlot(front.moved(0, 0, 9), width: 15, depth: 21))
        let red = RaceCityTile.street(.lacquer), stone = RaceCityTile.street(.granite)
        var y: Float = 1.2
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            mesh.slab(base.moved(0, 0.5, 0), [12, 1.4, 12], stone)
            for (index, (half, tall)) in [(Float(4.2), Float(4.0)), (3.5, 3.4), (2.8, 3.1), (2.1, 2.8)].enumerated() {
                mesh.slab(base.moved(0, y + tall / 2, 0), [half * 1.8, tall, half * 1.8], RaceCityTile.swatch(.warmLight), [0, 0.42])
                for turn in 0..<4 {
                    let face = base.moved(0, y, 0).turned(Float(turn) * .pi / 2)
                    for column in 0...4 { mesh.pole(face.point((Float(column) / 4 - 0.5) * half * 1.9, 0, half * 0.95), face.point((Float(column) / 4 - 0.5) * half * 1.9, tall, half * 0.95), 0.13, red, [0.4, 0.06], sides: 7) }
                    for band in [Float(0.35), tall - 0.55] { mesh.slab(face.moved(0, band, half * 0.93), [half * 1.9, 0.45, 0.12], red, [0.3, 0.12]) }
                    lantern(&mesh, at: face.point(half * 1.28, tall - 1.35, half * 1.28), size: 0.75)
                }
                hip(&mesh, base.moved(0, y + tall - 0.1, 0), half: half * 1.55, rise: index == 3 ? 2.6 : 1.5, top: index == 3 ? 0.12 : half * 0.80)
                y += tall + (index == 3 ? 2.4 : 0.85)
            }
            mesh.pole(base.point(0, y - 0.2, 0), base.point(0, y + 2.4, 0), 0.16, RaceCityTile.swatch(.brass), [0.8, 0.5], tip: 0.03)
        }
        for level: Float in [3, 8, 13] { for x: Float in [-5, 5] { bright([1.0, 0.45, 0.16], at: front.point(x, level, 2), radius: 9, strength: 0.6) } }
        stage.landmarks.insert("city.pagoda")
        stage.featureCount += 1
    }

    private func riverSign() {
        let end = RaceFrame(origin: SIMD3(-251, 0, 33), yaw: .pi / 2)
        plots.append(RaceCityPlot(end, width: 26, depth: 4))
        poster(.drift, end.moved(0, 13.5, 0), height: 12, power: 1.05, legs: 7.6)
        screen(end.moved(0, 5.6, 0.2), width: 24, height: 1.6, strip: 7, speed: 0.05, light: [1.0, 0.6, 0.3], repeats: 1.9)
        for step in 0..<6 { stall(at: 1_156 + Double(step) * 7, side: 1, offset: 14.2, kind: step * 2) }
        strollers(from: 1_152, to: 1_198, side: 1, every: 2.2...4.5, offsets: 12.8...13.4)
    }

    private func neonRing(at along: Double) {
        hero(at: along, offset: 24, bays: 8, floors: 13, advert: .line, height: 12, middle: 33, led: .blueLight)
        let frame = facing(along, 1, 19), here = spot(frame), stone = RaceCityTile.street(.granite), iron = RaceCityTile.swatch(.graphite), centre = frame.moved(0, 9.6, 0)
        plots.append(RaceCityPlot(facing(along, 1, 13.4), width: 21, depth: 9.5))
        stage.draw(RaceCityFinish.block, at: here, reach: .skyline) { mesh in
            for (radius, thick, tone, power) in [(Float(7.4), Float(0.42), RaceCityTile.Swatch.graphite, Float(0)), (6.86, 0.12, .pinkLight, 4.2), (7.94, 0.10, .blueLight, 4.0), (6.3, 0.05, .violetLight, 3.2)] {
                let steps = 44
                for step in 0..<steps {
                    let a = Float(step) / Float(steps) * 2 * .pi, b = Float(step + 1) / Float(steps) * 2 * .pi
                    mesh.pole(centre.point(cos(a) * radius, sin(a) * radius, 0), centre.point(cos(b) * radius, sin(b) * radius, 0), thick, RaceCityTile.swatch(tone), [power == 0 ? 1 : 0, power], sides: 7)
                }
            }
            mesh.slab(frame.moved(0, 0.9, 0), [9, 2.0, 3.4], stone)
            for x: Float in [-3.2, 3.2] { mesh.pole(frame.point(x, 1.6, 0), frame.point(x * 1.05, 3.1, 0), 0.4, iron) }
        }
        poster(.radio, centre, height: 7.2, power: 1.1)
        for x: Float in [-5, 5] {
            bright([1.0, 0.18, 0.50], at: frame.point(x, 6, 3), radius: 10, strength: 0.7)
            bright([0.15, 0.50, 1.0], at: frame.point(x, 14, 3), radius: 10, strength: 0.5)
        }
        stage.landmarks.insert("city.neon-ring")
        stage.featureCount += 1
    }

    func islands() {
        flowerBed(from: 186, to: 224, side: -1, inner: 13.4, outer: 15.2)
        for index in 0..<3 { taxi(at: 191.5 + Double(index) * 9.5, side: -1, offset: 11.6) }
        for along in [198.0, 208.5, 216] { folk(at: along, side: -1, offset: 13.0, pose: [9, 0, 1][Int(along) % 3]) }
        flowerBed(from: 568, to: 602, side: -1, inner: 10.7, outer: 12.2)
        for index in 0..<9 { scooter(facing(572 + Double(index) * 2.2, -1, 13.8).turned(0.4)) }
        flowerBed(from: 896, to: 928, side: -1, inner: 11.4, outer: 13.6)
        cart(at: 912, side: -1, offset: 15.6)
        flowerBed(from: 1_058, to: 1_096, side: 1, inner: 10.7, outer: 12.0)
        for index in 0..<7 { scooter(facing(1_068 + Double(index) * 2.4, 1, 13.4).turned(-0.4)) }
        flowerBed(from: 1_156, to: 1_194, side: -1, inner: 11.8, outer: 13.4)
        for index in 0..<2 { cart(at: 1_166 + Double(index) * 16, side: -1, offset: 15.4) }
        flowerBed(from: 1_384, to: 1_426, side: -1, inner: 10.7, outer: 12.4)
        booth(at: 1_405, side: -1, offset: 16)
        for along in [576.0, 594, 902, 922, 1_064, 1_088, 1_162, 1_186, 1_392, 1_418] {
            folk(at: along, side: (1_050...1_100).contains(along) ? 1 : -1, offset: 14.4)
        }
    }

    private func flowerBed(from: Double, to: Double, side: Double, inner: Double, outer: Double) {
        let count = max(4, Int((to - from) / 2.4)), step = (to - from) / Double(count), stone = RaceCityTile.street(.granite), bloom = RaceCityTile.swatch(.leaf)
        for index in 0..<count {
            let a = lane.frame(at: from + Double(index) * step), b = lane.frame(at: from + Double(index + 1) * step)
            guard lane.locate(a.plan(side * outer)).distance > 10.2, lane.locate(b.plan(side * outer)).distance > 10.2 else { continue }
            take(lane.frame(at: from + (Double(index) + 0.5) * step).local(side * (inner + outer) / 2), width: Float(outer - inner), depth: Float(step))
            stage.draw(RaceCityFinish.block, along: a.along, reach: .sidewalk) { mesh in
                func wall(_ lateral: Double, _ outward: Bool) {
                    let p = a.point(side * lateral, 0.05), q = b.point(side * lateral, 0.05), up = SIMD3<Float>(0, 0.46, 0)
                    if (side > 0) == outward { mesh.pane(p, q, q + up, p + up, stone, [0.8, 0]) } else { mesh.pane(q, p, p + up, q + up, stone, [0.8, 0]) }
                }
                wall(inner, true)
                wall(outer, false)
                mesh.floor(a.point(side * inner, 0.51), a.point(side * (inner + 0.22), 0.51), b.point(side * (inner + 0.22), 0.51), b.point(side * inner, 0.51), stone, [0, 0])
                let middle = (inner + outer) / 2
                for (l, r, y0, y1) in [(inner + 0.2, middle, Float(0.55), Float(0.86)), (middle, outer, 0.86, 0.58)] {
                    mesh.floor(a.point(side * l, y0 - 0.12), a.point(side * r, y1 - 0.12), b.point(side * r, y1 - 0.12), b.point(side * l, y0 - 0.12), bloom, [0, 0])
                }
                mesh.pole(a.point(side * (inner - 0.02), 0.44), b.point(side * (inner - 0.02), 0.44), 0.022, RaceCityTile.swatch(.warmLight), [0, 2.6], sides: 4)
            }
            stage.draw(RaceCityFinish.canopy, along: a.along, reach: .close) { mesh in
                for step in 0..<11 {
                    let bush = step % 4 == 0, size: Float = bush ? 0.46 : 0.30, rise: Float = bush ? 0.98 : 0.80
                    let point = a.point(side * dice.roll(inner + 0.35, outer - 0.2), rise) + (b.point(0) - a.point(0)) * dice.float(0, 1), turn = dice.float(0, .pi), right = SIMD3<Float>(cos(turn), 0, sin(turn)) * size
                    mesh.pane(point - right - [0, 0.36, 0], point + right - [0, 0.36, 0], point + right + [0, size * 0.72, 0], point - right + [0, size * 0.72, 0], bush ? RacePlant.clump.tile : RacePlant.flowers.tile, [0.4, dice.float(0.65, 0.95)])
                }
            }
            if index.isMultiple(of: 3) { bright([1.0, 0.70, 0.40], at: a.point(side * inner, 0.8), radius: 4, strength: 0.6) }
        }
    }

    private func taxi(at along: Double, side: Double, offset: Double) {
        let frame = lane.frame(at: along).local(side * offset, 0.10), here = spot(frame)
        guard lane.locate(here).distance > 10.8 else { return }
        car(frame, at: here, reach: .sidewalk, lit: true, tone: .ochre) { [self] in
            stage.draw(RaceCityFinish.block, at: here, reach: .sidewalk) { mesh in
                for turn: Float in [0, .pi] { mesh.sheet(frame.moved(0, 1.56, -0.2).turned(turn).moved(0, 0, 0.12), 0.80, 0.30, RaceTile(low: RaceCityTile.street(.taxi).low + [0, 0.055], high: RaceCityTile.street(.taxi).high), [0.2, 1.3]) }
            }
            stage.shade.contact(here, radius: 2.4, strength: 0.7)
            bright([1.0, 0.72, 0.20], at: frame.point(0, 1.6, 0), radius: 3.5, strength: 0.5)
        }
    }

    private func cart(at along: Double, side: Double, offset: Double) {
        let frame = facing(along, side, offset), here = spot(frame), cloth = RaceCityTile.street(.umbrella)
        guard lane.locate(here).distance > 11.5 else { return }
        stage.draw(RaceCityFinish.block, at: here, reach: .sidewalk) { mesh in
            mesh.slab(frame.moved(0, 0.62, 0), [2.1, 0.80, 1.0], RaceCityTile.street(.planks), [0.2, 0.02])
            mesh.slab(frame.moved(0, 1.04, 0.04), [2.3, 0.05, 1.2], RaceCityTile.swatch(.silver), [0.8, 0])
            mesh.pole(frame.point(0, 1.0, -0.2), frame.point(0, 2.75, -0.2), 0.03, RaceCityTile.swatch(.silver), sides: 6)
            for index in 0..<10 {
                let a = Float(index) / 10 * 2 * .pi, b = Float(index + 1) / 10 * 2 * .pi, top = frame.point(0, 2.85, -0.2)
                let p = frame.point(cos(a) * 1.7, 2.35, -0.2 + sin(a) * 1.7), q = frame.point(cos(b) * 1.7, 2.35, -0.2 + sin(b) * 1.7)
                mesh.pane(q, p, top, top, cloth, [0.5, 0.05])
                mesh.pane(p, q, top, top, cloth, [0, 0.30])
            }
            mesh.sheet(frame.moved(0, 0.62, 0.52), 1.9, 0.62, RaceCityTile.street(.menu), [0, 0.35])
            for x: Float in [-0.6, 0.6] { mesh.slab(frame.moved(x, 2.20, 0.3), [0.14, 0.18, 0.14], RaceCityTile.swatch(.warmLight), [0, 6]) }
        }
        vapour(at: frame.point(-0.4, 1.1, 0), height: 2.8, width: 0.7, strength: 0.5, grate: false)
        person(at: frame.point(0.3, 0, -0.85), facing: frame.forward, pose: 8, own: 0.18)
        person(at: frame.point(-1.0, 0, 1.0), facing: frame.right, pose: 3)
        bright([1.0, 0.62, 0.30], at: frame.point(0, 2, 0.8), radius: 5, strength: 0.9)
    }

    private func booth(at along: Double, side: Double, offset: Double) {
        let frame = facing(along, side, offset), here = spot(frame), wall = RaceCityTile.street(.booth)
        guard lane.locate(here).distance > 12 else { return }
        stage.draw(RaceCityFinish.block, at: here, reach: .sidewalk) { mesh in
            for turn in 0..<4 { mesh.sheet(frame.moved(0, 1.2, 0).turned(Float(turn) * .pi / 2).moved(0, 0, 1.05), 2.1, 2.4, wall, [0.3, 0.14]) }
            mesh.slab(frame.moved(0, 2.5, 0), [2.6, 0.16, 2.6], RaceCityTile.swatch(.graphite), [0.5, 0])
            for (x, tone) in [(Float(-0.4), RaceCityTile.Swatch.redLight), (0.4, .blueLight)] { mesh.slab(frame.moved(x, 2.68, 0.6), [0.55, 0.16, 0.22], RaceCityTile.swatch(tone), [0, 4.5]) }
        }
        bright([0.45, 0.55, 1.0], at: frame.point(0, 2.4, 1.6), radius: 5, strength: 0.7)
        folk(at: along + 3, side: side, offset: offset - 1.4, pose: 10)
    }
}
