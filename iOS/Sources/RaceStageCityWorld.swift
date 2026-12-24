import RealityKit
import UIKit
import simd

extension RaceAtmosphere {
    static var city: RaceAtmosphere {
        var value = RaceAtmosphere(environment: "city_night", sky: UIColor(red: 0.16, green: 0.12, blue: 0.20, alpha: 1), sunIntensity: 900,
                                   sunColor: UIColor(red: 0.62, green: 0.74, blue: 1, alpha: 1))
        value.night = true
        value.showsSkybox = false
        value.sunDirection = [-0.5, 1.0, 0.45]
        value.lightingExponent = 1.45
        value.wetness = 0.92
        value.fog.color = [0.105, 0.060, 0.120]
        value.fog.sunColor = [0.16, 0.10, 0.17]
        value.fog.density = 0.0021
        value.fog.heightFalloff = 0.012
        value.fog.maximum = 0.78
        value.fog.sky = 0.12
        value.look.exposure = 1.16
        value.look.contrast = 1.10
        value.look.saturation = 1.10
        value.look.bloomThreshold = 0.72
        value.look.bloomKnee = 0.22
        value.look.bloomStrength = 0.62
        value.look.headlights = 0.8
        value.look.sunGlow = 0
        value.look.sunShafts = 0
        value.look.flare = 0
        value.look.vignette = 0.26
        value.look.motionBlur = 0.62
        value.look.reflectionStrength = 1.25
        value.look.shadowTint = [0.94, 0.97, 1.10]
        value.look.highlightTint = [1.03, 1.0, 0.97]
        return value
    }
}

extension RaceStage {
    func makeCity(_ track: RaceTrack, ground: RaceTerrain) throws {
        let city = RaceCityBuilder(stage: self)
        city.lay()
        finishCity(city.glow, ambient: [0.030, 0.027, 0.050], movers: city.movers)
        try hangCityDome()
        landmarks.formUnion(["city.neon-gates", "city.street-lights", "city.skyline"])
    }

    private func hangCityDome() throws {
        guard let picture = RaceTextures.load("city_dome.jpg") else { return }
        let centre = (lane.low + lane.high) / 2, radius: Float = 1_480, columns = 96, rows = 24, lowest: Float = -2.7
        var mesh = RaceKitMesh()
        mesh.patch(columns: columns, rows: rows) { column, row in
            let u = Float(column) / Float(columns), t = Float(row) / Float(rows), elevation = lowest + (90 - lowest) * t * t
            let azimuth = (180 - 360 * (u - 0.5)) * .pi / 180, high = elevation * .pi / 180
            let way = SIMD3<Float>(sin(azimuth) * cos(high), sin(high), cos(azimuth) * cos(high))
            return (SIMD3(Float(centre.x), 0, Float(centre.y)) + way * radius, [u, (elevation + 2.8125) / 92.8125])
        }
        var material = UnlitMaterial()
        material.color = .init(tint: .white, texture: .init(picture))
        material.writesDepth = false
        let dome = ModelEntity(mesh: try mesh.resource(name: "city.sky"), materials: [material])
        dome.name = "city.sky"
        root.addChild(dome)
    }
}

extension RaceCityBuilder {
    private static let oldStreet = RaceCityDistrict(styles: [1, 1, 6, 0, 2], floors: 2...5, shops: [1, 14, 2, 13, 24, 36, 8, 40, 31, 30, 25, 27, 34, 7, 28, 35], blades: 0.7, blade: [0, 1, 3, 8, 13, 16, 21, 27, 29, 35, 42, 44], awnings: 0.5, bays: 3...5, towers: 0.05)
    private static let market = RaceCityDistrict(styles: [0, 2, 1, 0, 2], floors: 3...7, shops: [13, 28, 30, 1, 25, 24, 31, 42, 0, 26, 9, 27, 38, 10, 35, 5], blades: 0.85, blade: [0, 3, 8, 12, 13, 16, 21, 26, 29, 18, 35, 42, 43], awnings: 0.6, bays: 3...5, towers: 0.15)
    private static let canyon = RaceCityDistrict(styles: [0, 2, 0, 3, 5], floors: 6...10, shops: [3, 9, 5, 32, 43, 6, 26, 0, 37, 34, 7, 29, 38, 33, 25, 41], blades: 1.4, awnings: 0.3, bays: 3...5, towers: 0.35, led: 0.3)
    private static let finance = RaceCityDistrict(styles: [4, 4, 3, 6, 4], floors: 7...13, shops: [11, 12, 29, 32, 45, 44, 33, 0, 27, 34], blades: 0.08, blade: [4, 6, 14, 24, 32, 36], awnings: 0.05, bays: 5...8, towers: 0.55, led: 0.8)
    private static let garages = RaceCityDistrict(styles: [7, 7, 1, 0, 3], floors: 2...4, shops: [4, 16, 17, 18, 19, 20, 21, 22, 23, 39, 47], blades: 0.55, blade: [2, 11, 15, 17, 38, 39, 40, 41, 45], awnings: 0.1, bays: 4...7, towers: 0.05)
    private static let living = RaceCityDistrict(styles: [5, 5, 3, 0, 5, 2], floors: 5...9, shops: [10, 0, 7, 8, 27, 41, 42, 29, 36, 35, 39, 40, 44, 26, 37], blades: 0.45, awnings: 0.35, bays: 4...6, towers: 0.45, led: 0.3)
    private static let plaza = RaceCityDistrict(styles: [3, 4, 5, 6, 4], floors: 6...10, shops: [12, 45, 11, 44, 29, 0, 6, 33, 27, 32], blades: 0.3, blade: [4, 9, 19, 23, 25, 36, 47], awnings: 0.1, bays: 5...7, towers: 0.6, led: 0.8)

    func lay() {
        let length = stage.track.length
        railway(at: 318)
        expressway(from: 1_452, to: 1_552)
        landmarks()
        riverside()
        sideStreets()
        frontage(length)
        hangSigns()
        mural()
        for side in [-1.0, 1.0] { pavement(from: 0, to: length, side: side) }
        parapet(length)
        pitLane()
        lamps()
        dressing()
        islands()
        for corner in lane.corners(tighterThan: 70) where corner.radius < 48 {
            for along in stride(from: corner.apex - 8, to: corner.to + 10, by: 1.5) { take(lane.frame(at: along).local(-corner.sign * 10.3), width: 1.3, depth: 1.5) }
        }
        settle()
        backdrop()
        horizon()
        heavens()
        weather(length)
    }

    private static let streets: [(along: Double, side: Double)] = [
        (92, 1), (118, -1), (262, 1), (276, -1), (402, 1), (438, -1), (512, 1), (664, -1), (700, 1), (858, 1), (996, 1), (1_010, -1), (1_252, 1), (1_290, -1), (1_340, 1), (1_466, -1), (1_500, 1), (1_580, 1)]
    private static let streetHalf = 5.6

    private func gaps(_ side: Double) -> [ClosedRange<Double>] {
        var spans = Self.streets.filter { $0.side == side }.map { ($0.along - Self.streetHalf)...($0.along + Self.streetHalf) }
        spans.append(311.5...324.5)
        return spans.sorted { $0.lowerBound < $1.lowerBound }
    }

    private func frontage(_ length: Double) {
        let out = gaps(1), inner = gaps(-1)
        terrace(from: 72, to: 186, side: 1, district: Self.market, gaps: out)
        terrace(from: 60, to: 180, side: -1, district: Self.market, gaps: inner)
        terrace(from: 186, to: 232, side: 1, offset: 16, district: Self.plaza)
        terrace(from: 184, to: 232, side: -1, district: Self.market)
        terrace(from: 232, to: 400, side: 1, district: Self.canyon, gaps: out)
        terrace(from: 232, to: 390, side: -1, district: Self.living, gaps: inner)
        terrace(from: 400, to: 562, side: 1, offset: 17, district: Self.finance, gaps: out)
        terrace(from: 390, to: 556, side: -1, offset: 17, district: Self.finance, gaps: inner)
        terrace(from: 562, to: 612, side: 1, offset: 16, district: Self.finance)
        terrace(from: 560, to: 612, side: -1, district: Self.plaza)
        terrace(from: 612, to: 772, side: 1, district: Self.oldStreet, gaps: out)
        terrace(from: 612, to: 772, side: -1, district: Self.oldStreet, gaps: inner)
        terrace(from: 772, to: 890, side: 1, district: Self.living, gaps: out)
        terrace(from: 772, to: 890, side: -1, district: Self.living, gaps: inner)
        terrace(from: 890, to: 946, side: 1, offset: 16, district: Self.plaza)
        terrace(from: 890, to: 946, side: -1, district: Self.canyon)
        terrace(from: 946, to: 1_040, side: 1, district: Self.canyon, gaps: out)
        terrace(from: 946, to: 1_056, side: -1, district: Self.canyon, gaps: inner)
        terrace(from: 1_056, to: 1_104, side: -1, offset: 16, district: Self.plaza)
        terrace(from: 1_104, to: 1_204, side: -1, district: Self.living)
        terrace(from: 1_214, to: 1_378, side: 1, district: Self.garages, gaps: out)
        terrace(from: 1_204, to: 1_378, side: -1, district: Self.garages, gaps: inner)
        terrace(from: 1_378, to: 1_436, side: 1, offset: 16, district: Self.plaza)
        terrace(from: 1_378, to: 1_436, side: -1, district: Self.living)
        terrace(from: 1_436, to: length - 2, side: 1, district: Self.canyon, gaps: out)
        terrace(from: 1_436, to: length - 42, side: -1, district: Self.canyon, gaps: inner)
        terrace(from: -2, to: 72, side: 1, offset: 29, district: Self.plaza)
        terrace(from: -42, to: 60, side: -1, offset: 33, district: Self.plaza)
    }

    private func landmarks() {
        neonGate(at: 968, height: 8.2, tones: [.blueLight, .coolLight, .violetLight], light: [0.08, 0.55, 1.0])
        neonGate(at: 1_036, height: 8.2, tones: [.pinkLight, .violetLight, .redLight], light: [1.0, 0.10, 0.45])
        archway(at: 640)
        footbridge(at: 846, strip: 6)
        bends()
    }

    func hero(at along: Double, side: Double = 1, offset: Double, bays: Int, floors: Int, advert: RaceCityAdvert?, height: Float = 12, middle: Float = 18, led: RaceCityTile.Swatch = .violetLight, ticker: Int? = nil) {
        var district = Self.plaza
        district.styles = [4]
        let made = lot(at: along, side: side, offset: offset, bays: bays, floors: floors, district: district) { shape in
            shape.blades = []
            shape.tower = 8
            shape.led = led
        }
        guard made else { return }
        let frame = facing(along, side, offset)
        if let advert { poster(advert, frame.moved(0, middle, 0.5), height: height) }
        if let ticker { screen(frame.moved(0, middle - height / 2 - 1.5, 0.5), width: Float(bays) * Self.bay * 0.86, height: 1.6, strip: ticker, speed: 0.04, light: [0.8, 0.6, 1.0]) }
    }

    private func sideStreets() {
        for (index, street) in Self.streets.enumerated() { sideStreet(at: street.along, side: street.side, index: index) }
    }

    private func sideStreet(at along: Double, side: Double, index: Int) {
        let mouth = facing(along, side, 9.7), into = mouth.forward * -1, right = mouth.right, depth: Float = 74
        let half = Float(Self.streetHalf), here = spot(mouth), base = mouth.origin
        guard lane.locate(here + SIMD2(Double(into.x), Double(into.z)) * 40.0).distance > 30 else { return }
        stage.draw(RaceCityFinish.block, at: here, reach: .street) { mesh in
            let tar = RaceCityTile.street(.tar), steps = 14
            for step in 0..<steps {
                let a = Float(step) / Float(steps) * depth + 5, b = Float(step + 1) / Float(steps) * depth + 5
                for (l, r, tile) in [(-half, -half + 1.6, RaceCityTile.street(.paver)), (-half + 1.6, 0, tar), (0, half - 1.6, tar), (half - 1.6, half, RaceCityTile.street(.paver))] {
                    mesh.floor(base + into * a + right * l, base + into * a + right * r, base + into * b + right * r, base + into * b + right * l, tile)
                }
            }
            for x: Float in [-2.6, 0, 2.6] { mesh.floor(base + into * 1.0 + right * (x - 1.3) + [0, 0.012, 0], base + into * 1.0 + right * (x + 1.3) + [0, 0.012, 0], base + into * 4.6 + right * (x + 1.3) + [0, 0.012, 0], base + into * 4.6 + right * (x - 1.3) + [0, 0.012, 0], RaceCityTile.street(.zebra)) }
        }
        let district = [Self.market, Self.canyon, Self.living][index % 3]
        let end = RaceFrame(origin: base + into * 78, right: right, forward: into * -1)
        if fits(RaceCityPlot(end, width: 19.2, depth: 9.6)) {
            var shape = Shape(bays: 6, floors: 8 + index % 5, deep: 3, style: [3, 5, 0, 4][index % 4], hue: index % 16, shops: district.shops)
            shape.blades = [index * 3 % 48, (index * 7 + 3) % 48, (index * 11 + 19) % 48]
            building(end, shape)
            if index.isMultiple(of: 2) { screen(end.moved(0, 13, 0.4), width: 12, height: 6, strip: 3, speed: 0.03, light: [0.6, 0.4, 1.0], repeats: 0.25) }
            else { poster((RaceCityAdvert.city + RaceCityAdvert.tall)[index / 2 % 7], end.moved(0, 13.5, 0.4), height: 9) }
        }
        for way: Float in [-1, 1] {
            var travel: Float = 21
            while travel < 68 {
                let bays = 3 + dice.pick(3), width = Float(bays) * Self.bay
                let frame = RaceFrame(origin: base + into * (travel + width / 2) + right * way * half, right: into * -way, forward: right * -way)
                travel += width
                guard fits(RaceCityPlot(frame, width: width, depth: 9.6)) else { continue }
                var shape = Shape(bays: bays, floors: district.floors.lowerBound + dice.pick(district.floors.count), deep: 3, style: district.styles[dice.pick(district.styles.count)], hue: dice.pick(16), shops: district.shops)
                shape.awning = 0.3
                shape.sides = travel < 40
                building(frame, shape)
            }
        }
        vapour(at: base + into * 13 + right * 1.5 + [0, 0.02, 0], height: 5.5, width: 2.0, strength: 0.5)
        for (deep, x) in [(Float(17), Float(-2.4)), (27, 2.4), (38, -2.4)] {
            let frame = RaceFrame(origin: base + into * deep + right * x, right: right, forward: into)
            car(frame, at: here, reach: .sidewalk)
        }
        signal(at: along - Self.streetHalf - 1.2, side: side, phase: index % 3 == 0 ? 0 : 2)
    }

    private func mural() {
        let frame = lane.frame(at: 1_213.8), back = frame.local().forward * -1
        poster(.soda, RaceFrame(origin: frame.point(20.8, 7.4), right: simd_cross([0, 1, 0], back), forward: back), height: 8, power: 0.9)
        let wall = facing(1_338, 1, 14.42)
        stage.draw(RaceCityFinish.block, at: spot(wall), reach: .street) { mesh in
            mesh.sheet(wall.moved(0, 6.9, 0), 7.6, 3.8, RaceTile(low: RaceCityTile.street(.muralDrift).low + [0, 0.032], high: RaceCityTile.street(.muralDrift).high - [0, 0.030]), [0.2, 0.05])
        }
        bright([1.0, 0.85, 0.7], at: wall.point(0, 7, 2.5), radius: 7, strength: 0.8)
    }

    private func hangSigns() {
        for (index, street) in Self.streets.enumerated() {
            let mouth = facing(street.along, street.side, 9.7), into = mouth.forward * -1, right = mouth.right, base = mouth.origin
            func wall(_ deep: Float, _ way: Float) -> Float? {
                for step in 0..<20 {
                    let reach = Float(Self.streetHalf) - 0.6 + Float(step) * 0.3, point = base + into * deep + right * way * (reach + 0.35)
                    if plots.contains(where: { $0.covers(SIMD2(Double(point.x), Double(point.z))) }) { return reach }
                }
                return nil
            }
            for way: Float in [-1, 1] {
                for step in 0..<4 {
                    let deep = 7 + Float(step) * 8 + dice.float(0, 3)
                    guard let reach = wall(deep, way) else { continue }
                    let point = RaceFrame(origin: base + into * deep + right * way * reach, right: into * -way, forward: right * -way)
                    guard let sign = claim("blade", Self.commonBlades, [], at: street.along) else { continue }
                    blade(point, sign, x: 0, low: 4.8 + dice.float(0, 3.5), width: dice.float(0.9, 1.25), gap: 0.35)
                }
            }
            let lanterns = index.isMultiple(of: 2), high = SIMD3<Float>(0, 6.4, 0)
            for step in 0..<3 {
                let deep = 8 + Float(step) * 11
                guard let one = wall(deep, -1), let two = wall(deep, 1) else { continue }
                let a = base + into * deep
                garland(from: a - right * one + high, to: a + right * two + high, sag: 0.7, count: lanterns ? 5 : 12, size: 0.8, at: street.along, lanterns: lanterns)
                bright(lanterns ? [1.0, 0.30, 0.10] : [1.0, 0.70, 0.40], at: a + high, radius: 8, strength: 0.55)
            }
        }
    }

    private func dressing() {
        for step in 0..<9 {
            let along = 72 + Double(step) * 13
            let frame = lane.frame(at: along)
            garland(from: frame.point(-14.3, 9.2), to: frame.point(14.3, 9.2), sag: 1.7, count: step.isMultiple(of: 2) ? 9 : 22, size: 1.0, at: along, lanterns: step.isMultiple(of: 2))
            for x in [-9.0, 0, 9] { bright(step.isMultiple(of: 2) ? [1.0, 0.32, 0.10] : [1.0, 0.68, 0.36], at: frame.point(x, 8), radius: 11, strength: 0.38) }
        }
        for side in [-1.0, 1] {
            for step in 0..<22 where !gaps(side).contains(where: { $0.contains(72 + Double(step) * 5) }) { stall(at: 72 + Double(step) * 5, side: side, kind: step + (side > 0 ? 1 : 0)) }
        }
        for side in [-1.0, 1] {
            strollers(from: 74, to: 184, side: side, every: 1.8...4.6, offsets: 12.9...14.0, skip: gaps(side))
            strollers(from: 74, to: 184, side: side, every: 5...11, offsets: 10.3...10.7, skip: gaps(side))
            strollers(from: 616, to: 768, side: side, every: 3...8, skip: gaps(side))
            strollers(from: 236, to: 392, side: side, every: 8...18, skip: gaps(side))
            strollers(from: 404, to: 560, side: side, every: 10...22, offsets: 12.8...15.4, skip: gaps(side))
            strollers(from: 774, to: 886, side: side, every: 8...18, skip: gaps(side))
            strollers(from: 948, to: 1_044, side: side, every: 5...12, skip: gaps(side))
            strollers(from: 1_206, to: 1_376, side: side, every: 10...22, skip: gaps(side))
            strollers(from: 1_440, to: 1_590, side: side, every: 7...16, skip: gaps(side))
        }
        for step in 0..<9 {
            let along = 654 + Double(step) * 13.5, frame = lane.frame(at: along)
            garland(from: frame.point(-14.3, 8.4), to: frame.point(14.3, 8.4), sag: 1.4, count: 8, size: 0.95, at: along)
            for x in [-9.0, 0, 9] { bright([1.0, 0.30, 0.09], at: frame.point(x, 7), radius: 10, strength: 0.4) }
        }
        for along in stride(from: 950.0, to: 1_050, by: 17) {
            let frame = lane.frame(at: along)
            garland(from: frame.point(-14.3, 10.5), to: frame.point(14.3, 10.5), sag: 0.9, count: 16, size: 1, at: along, lanterns: false, bulb: along.truncatingRemainder(dividingBy: 34) < 17 ? .coolLight : .pinkLight)
        }
        furniture(from: 236, to: 306, side: 1, cars: 0.5, trees: false, seed: 11)
        furniture(from: 330, to: 398, side: 1, cars: 0.5, trees: false, seed: 23)
        furniture(from: 236, to: 306, side: -1, cars: 0.6, trees: false, seed: 31)
        furniture(from: 330, to: 392, side: -1, cars: 0.5, trees: true, seed: 37)
        shelter(at: 300, side: 1)
        shelter(at: 336, side: -1)
        for side in [-1.0, 1] {
            furniture(from: 404, to: 560, side: side, cars: 0.45, trees: true, seed: side > 0 ? 41 : 59, skip: gaps(side))
            furniture(from: 616, to: 768, side: side, cars: 0.28, trees: false, seed: side > 0 ? 73 : 83, skip: gaps(side))
            furniture(from: 774, to: 886, side: side, cars: 0.35, trees: side > 0, seed: side > 0 ? 97 : 101, skip: gaps(side))
            furniture(from: 948, to: 1_042, side: side, cars: 0.4, trees: false, seed: side > 0 ? 103 : 107, skip: gaps(side))
            furniture(from: 1_206, to: 1_376, side: side, cars: 0.72, trees: false, seed: side > 0 ? 109 : 113, skip: gaps(side))
            furniture(from: 1_440, to: 1_590, side: side, cars: 0.45, trees: false, seed: side > 0 ? 127 : 131, skip: gaps(side))
        }
        furniture(from: 1_106, to: 1_200, side: -1, cars: 0.4, trees: true, seed: 139)
        shelter(at: 1_126, side: -1)
        shelter(at: 836, side: -1)
    }

    private func backdrop() {
        let district = Self.canyon
        for ring in 0..<3 {
            for side in [-1.0, 1] {
                var along = 8.0 + Double(ring) * 9
                while along < stage.track.length {
                    let bays = 5 + dice.pick(4), offset = 36.0 + Double(ring) * 24 + dice.roll(0, 8), frame = facing(along, side, offset), wide = Float(bays) * Self.bay
                    along += Double(wide) + dice.roll(2, 12)
                    guard !RaceCityRiver.covers(spot(frame), margin: 22), fits(RaceCityPlot(frame, width: wide, depth: 16), clearance: 26) else { continue }
                    let floors = 9 + dice.pick(10) + ring * 6, style = [3, 4, 0, 5, 3, 2][dice.pick(6)]
                    var shape = Shape(bays: bays, floors: floors, deep: 5, style: style, hue: dice.pick(16), shops: district.shops)
                    shape.led = dice.roll() < 0.5 ? [.coolLight, .blueLight, .violetLight, .amberLight, .pinkLight][dice.pick(5)] : nil
                    if ring == 0 {
                        shape.ground = false
                        shape.relief = false
                        building(frame.moved(0, -0.6, 0), shape)
                        continue
                    }
                    skyscraper(frame, bays: bays, deep: 5, floors: floors, style: style, led: shape.led)
                    if dice.roll() < 0.22 {
                        poster((RaceCityAdvert.city + RaceCityAdvert.tall)[dice.pick(7)], frame.moved(0, Float(floors) * 3.4 + 6, -1), height: 9, legs: 1.6, glows: false)
                    }
                }
            }
        }
    }

    private func skyscraper(_ frame: RaceFrame, bays: Int, deep: Int, floors: Int, style: Int, led: RaceCityTile.Swatch?) {
        let width = Float(bays) * 3.4, depth = Float(deep) * 3.4, tall = Float(floors) * 3.4
        plots.append(RaceCityPlot(frame, width: width, depth: depth))
        let shift = SIMD2<Float>(Float(dice.pick(100)), Float(dice.pick(100))), looks = SIMD2<Float>(Float(style % 3) + dice.float(0.1, 0.9), 0)
        stage.draw(RaceCityFinish.tower, along: 0, reach: .always) { mesh in
            for (turn, wide, gap) in [(Float(0), bays, depth), (.pi / 2, deep, width), (.pi, bays, depth), (-.pi / 2, deep, width)] {
                let face = frame.moved(0, tall / 2 - 1, -depth / 2).turned(turn).moved(0, 0, gap / 2)
                mesh.sheet(face, Float(wide) * 3.4, tall, RaceTile(low: shift, high: shift + SIMD2(Float(wide), Float(floors))), looks)
            }
        }
        stage.draw(RaceCityFinish.block, along: 0, reach: .always) { mesh in
            let roof = frame.moved(0, tall - 0.6, -depth / 2)
            mesh.slab(roof, [width + 0.3, 1.0, depth + 0.3], RaceCityTile.swatch(.graphite), base: false)
            mesh.slab(roof.moved(0, 1.8, 0), [width * 0.5, 2.8, depth * 0.5], RaceCityTile.swatch(.graphite), base: false)
            if let led {
                for z in [-depth / 2 - 0.2, depth / 2 + 0.2] { mesh.slab(roof.moved(0, 0.1, z), [width + 0.5, 0.35, 0.15], RaceCityTile.swatch(led), [0, 1.0]) }
                for x in [-width / 2 - 0.2, width / 2 + 0.2] { mesh.slab(roof.moved(x, 0.1, 0), [0.15, 0.35, depth + 0.5], RaceCityTile.swatch(led), [0, 1.0]) }
            }
            if tall > 70 {
                mesh.pole(roof.origin, roof.point(0, 16, 0), 0.35, RaceCityTile.swatch(.iron), tip: 0.1)
            }
        }
        if tall > 70 { stage.draw(RaceCityFinish.neon, along: 0, reach: .always) { $0.slab(frame.moved(0, tall + 15.4, -depth / 2), [0.9, 0.9, 0.9], RaceCityTile.beacon, [dice.float(0.72, 0.88), 3]) } }
    }

    private func horizon() {
        let middle = (lane.low + lane.high) / 2, leds: [RaceCityTile.Swatch] = [.coolLight, .blueLight, .violetLight, .amberLight, .pinkLight, .warmLight]
        for row in -11...11 {
            for column in -11...11 {
                let here = middle + SIMD2(Double(column) * 52 + dice.roll(-11, 11), Double(row) * 52 + dice.roll(-11, 11)), hit = lane.locate(here)
                guard hit.distance > 74, !RaceCityRiver.covers(here, margin: 26) else { continue }
                let heart = exp(-simd_distance_squared(here, middle) / 26_000), noise = RaceNoise.value(here.x / 130, here.y / 130, seed: 3) * 0.5 + 0.5
                let floors = 14 + Int(noise * 22 + heart * 30 + dice.roll(0, 9)), bays = 6 + dice.pick(4), deep = 6 + dice.pick(3)
                let frame = RaceFrame(origin: SIMD3(Float(here.x), 0, Float(here.y)), yaw: dice.roll() < 0.8 ? 0 : dice.float(0, 1.5)).moved(0, 0, Float(deep) * 1.7)
                guard !plots.contains(where: { $0.meets(RaceCityPlot(frame, width: Float(bays) * 3.4, depth: Float(deep) * 3.4)) }) else { continue }
                skyscraper(frame, bays: bays, deep: deep, floors: floors, style: dice.pick(3), led: dice.roll() < 0.6 ? leds[dice.pick(leds.count)] : nil)
            }
        }
    }
}
