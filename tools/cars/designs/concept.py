import math

from mathutils import Matrix, Vector

import parts
from designs.exotic_parts import finish, honeycomb, stroke, undertray, venturi, weld
from mesh import outward, strip, sweep
from surface import Arch
from trim import FRONT, REAR, SIDE, TOP, Flat, Lens, Radial, full, joined, pane, pocket, polar, rounded, seam, smooth

FRONT_ARCH = Arch((1.44, .355), .390, flare=.007, fade=.09, drop=.10, lip=.022)
REAR_ARCH = Arch((-1.40, .365), .400, flare=.008, fade=.09)

FRONT_F = (0, .20, .39, .52, .67, .81, .92, 1)
REAR_F = (0, .19, .37, .50, .63, .76, .89, 1)

LOOKS = {"accent": dict(color=(.46, .50, .54), metallic=.75, roughness=.30, coat=.6), "caliper": dict(color=(.62, .66, .68), metallic=.3), "face": dict(color=(.50, .515, .53), roughness=.34),
         "rim": dict(color=(.020, .021, .024), metallic=.6, roughness=.34)}
DETAIL = .45

BODY = {
    "stations": [1.76, 1.58, 1.40, 1.22, 1.06, .88, .66, .42, .18, -.06, -.30, -.54, -.78, -1.01, -1.23, -1.44, -1.64, -1.80, -1.92],
    "cabin": (1.06, -1.80),
    "arches": [FRONT_ARCH, REAR_ARCH],
    "side": [
        [(1.66, .862, .774), (1.44, .884, .820), (1.00, .876, .842), (.50, .866, .857), (0, .865, .876), (-.50, .880, .900), (-1.00, .912, .926), (-1.42, .918, .931), (-1.80, .886, .922)],
        [(1.66, .892, .741), (1.44, .914, .790), (1.00, .900, .811), (.50, .887, .825), (0, .886, .844), (-.50, .905, .869), (-1.00, .942, .897), (-1.42, .952, .902), (-1.80, .920, .894)],
        [(1.66, .908, .675), (1.44, .934, .722), (1.00, .916, .740), (.50, .898, .754), (0, .898, .775), (-.50, .920, .804), (-1.00, .960, .836), (-1.42, .974, .843), (-1.80, .948, .836)],
        [(1.66, .914, .590), (1.44, .944, .624), (1.00, .906, .640), (.50, .886, .656), (0, .884, .678), (-.50, .896, .706), (-.78, .930, .724), (-1.05, .976, .742), (-1.42, .985, .752), (-1.80, .974, .748)],
        [(1.66, .915, .500), (1.44, .946, .520), (1.00, .876, .540), (.50, .832, .560), (0, .814, .586), (-.40, .812, .608), (-.66, .840, .626), (-.88, .912, .642), (-1.10, .978, .656), (-1.42, .988, .668), (-1.80, .981, .672)],
        [(1.66, .914, .402), (1.44, .944, .410), (1.00, .868, .420), (.50, .818, .440), (0, .802, .468), (-.40, .806, .492), (-.66, .840, .510), (-.88, .908, .526), (-1.10, .974, .542), (-1.42, .987, .562), (-1.80, .980, .580)],
        [(1.66, .912, .302), (1.44, .940, .300), (1.00, .900, .296), (.50, .878, .312), (0, .876, .340), (-.40, .884, .366), (-.70, .910, .388), (-1.00, .960, .414), (-1.42, .981, .444), (-1.80, .971, .478)],
        [(1.66, .908, .206), (1.44, .934, .200), (1.00, .930, .192), (.50, .924, .196), (0, .925, .208), (-.50, .934, .230), (-1.00, .952, .264), (-1.42, .966, .302), (-1.80, .942, .352)],
        [(1.66, .886, .134), (1.44, .908, .128), (1.00, .910, .122), (.50, .908, .120), (0, .909, .121), (-.50, .915, .127), (-1.00, .928, .144), (-1.42, .938, .176), (-1.80, .914, .240)],
        [(1.66, .816, .120), (1.44, .838, .114), (1.00, .840, .108), (.50, .836, .106), (0, .837, .107), (-.50, .841, .113), (-1.00, .852, .130), (-1.42, .862, .162), (-1.80, .840, .226)],
    ],
    "nose": {"columns": FRONT_F, "bow": (2.2, 1.7), "rows": [
        (2.105, .546, .682, .800, 1.900), (2.226, .508, .644, .842, 1.920), (2.300, .462, .584, .862, 1.930), (2.294, .414, .512, .870, 1.932), (2.262, .356, .434, .874, 1.930),
        (2.240, .300, .356, .878, 1.930), (2.262, .246, .282, .880, 1.934), (2.274, .182, .200, .876, 1.934), (2.240, .126, .134, .852, 1.924), (2.156, .112, .118, .784, 1.888)]},
    "tail": {"columns": REAR_F, "bow": (3.4, 2.0), "rows": [
        (-2.228, .958, .926, .800, -2.055), (-2.256, .931, .900, .830, -2.068), (-2.180, .862, .834, .850, -2.046), (-2.172, .770, .750, .862, -2.044), (-2.186, .686, .672, .870, -2.050),
        (-2.212, .606, .598, .872, -2.060), (-2.196, .505, .500, .866, -2.054), (-2.140, .400, .398, .852, -2.032), (-2.070, .286, .286, .828, -2.006), (-1.990, .272, .272, .758, -1.970)]},
    "top": [
        {"hood": [(1.95, 0, .629), (1.70, 0, .740), (1.45, 0, .832)], "deck": [(-1.99, 0, .966), (-2.10, 0, .960)]},
        {"hood": [(1.95, .172, .632), (1.70, .180, .742), (1.44, .190, .837)], "deck": [(-1.99, .155, .966), (-2.10, .154, .960)]},
        {"hood": [(1.94, .334, .641), (1.70, .350, .748), (1.40, .368, .850)], "deck": [(-1.98, .305, .965), (-2.10, .300, .959)]},
        {"hood": [(1.93, .442, .655), (1.70, .464, .758), (1.34, .490, .860)], "deck": [(-1.96, .415, .964), (-2.10, .405, .957)]},
        {"hood": [(1.91, .560, .685), (1.70, .580, .779), (1.26, .612, .862)], "deck": [(-1.93, .515, .961), (-2.08, .510, .954)]},
        [(1.80, .692, .754), (1.44, .722, .840), (1.06, .744, .866), (.50, .754, .881), (0, .752, .899), (-.50, .738, .921), (-1.00, .708, .942), (-1.42, .690, .954), (-1.80, .650, .958), (-2.00, .634, .952)],
        [(1.80, .786, .762), (1.44, .818, .843), (1.00, .820, .862), (.50, .816, .875), (0, .815, .894), (-.50, .820, .917), (-1.00, .826, .942), (-1.42, .808, .950), (-1.80, .758, .944)],
    ],
    "cowl": (1.50, 1.06, 2.0),
    "deck": (-1.99, -1.80, 2.2),
    "roof": {"rail": [(.32, .558, 1.094), (0, .580, 1.133), (-.32, .587, 1.140), (-.64, .573, 1.124), (-.96, .546, 1.086)],
             "spine": [(.48, 1.132), (.13, 1.172), (-.24, 1.186), (-.60, 1.173), (-.96, 1.133)], "arc": 2.2, "bow": 2.2},
    "glass": {"front": (.05, .34, .68, .93), "rear": (.18, .42, .68, .91), "front_bulge": .012, "rear_bulge": .010, "side_bulge": .014},
    "creases": [
        ("nose", 1, [(0, 1.8), (.8, 1.6), (1, .4)]), ("nose", 2, [(0, 2.2), (.85, 2.0), (1, 0)]), ("nose", 5, [(0, 1.8), (.8, 1.8), (1, 0)]), ("nose", 7, 1.8),
        ("side", 2, [(-2.0, 2.2), (.6, 2.4), (1.2, 1.4), (1.5, 0)]), ("side", 3, [(-1.10, 0), (-.85, 2.0), (.40, 2.2), (1.00, 0)]), ("side", 7, [(-1.9, .6), (-1.0, 2.0), (1.0, 2.2), (1.2, .4)]),
        ("tail", 0, 2.6), ("tail", 1, 2.6), ("tail", 5, 2.0),
        ("top", 6, [(-2.1, 1.4), (-1.2, 1.2), (-.2, 0)]),
    ],
}

WING = Flat(1, 2, 0, .70, 1.30)
DECK = Flat(0, 1, 2, .86, 1.10)
NOSE = Radial(.32, 1.44, 1, .42, 1.05, .08, .86)
TAIL = Radial(.32, -1.44, -1, .40, 1.0, .20, .97)

BAND = Lens(NOSE, smooth(polar([(-27, .444), (0, .451), (20, .473), (38, .516), (52, .566), (66, .640)])), smooth(polar([(-27, .498), (0, .506), (20, .531), (38, .580), (52, .627), (68, .668)])), .010)
CURTAIN = joined([smooth(polar([(29.0, .380), (38, .406), (46.6, .436)]), 4), smooth(polar([(46.6, .436), (47.8, .320), (46.0, .186)]), 4), smooth(polar([(46.0, .186), (40, .181), (34.5, .178)]), 4), smooth(polar([(34.5, .178), (32.2, .280), (29.0, .380)]), 4)], (.016, .018, .012, .014))
INTAKE = full(joined([smooth([(0, .262), (.26, .264), (.470, .272)], 4), smooth([(.470, .272), (.520, .230), (.500, .192)], 3), smooth([(.500, .192), (.26, .182), (0, .180)], 4)], (.014, .012), False))
BASE = smooth([(0, 1.462), (.26, 1.424), (.49, 1.300), (.672, 1.090)], 6)
CANOPY = full(joined([BASE, smooth([(.672, 1.090), (.618, .80), (.570, .52), (.546, .26), (.542, 0), (.538, -.32), (.524, -.66), (.504, -.985), (.506, -1.40), (.514, -1.765)], 6),
                      smooth([(.514, -1.765), (.28, -1.875), (0, -1.900)], 6)], (.026, .045), False))
SIDEGLASS = joined([smooth([(.930, .886), (.66, .976), (.34, 1.064), (.02, 1.107), (-.32, 1.113), (-.64, 1.096), (-.96, 1.056), (-1.340, .990)], 7), [(-1.340, .990), (-1.305, .962)],
                    smooth([(-1.305, .962), (-.90, .950), (-.40, .929), (.20, .905), (.930, .877)], 6)], (.014, .014, .022))
SCOOP = joined([smooth([(-.692, .540), (-.722, .615), (-.728, .694)], 4), smooth([(-.728, .694), (-.900, .708), (-1.092, .730)], 4), smooth([(-1.092, .730), (-1.066, .686), (-1.022, .626)], 4), smooth([(-1.022, .626), (-.860, .574), (-.692, .540)], 4)], (.022, .018, .030, .024))
SLOT = joined([smooth([(.854, .668), (.8555, .590), (.8545, .510), (.850, .440)], 4), [(.850, .440), (.866, .440)], smooth([(.866, .440), (.8715, .510), (.8735, .590), (.873, .668)], 4), [(.873, .668), (.854, .668)]], (.007, .007, .008, .008))
UPPER = smooth(polar([(-27, .876), (0, .876), (28, .869), (48, .845), (60, .802), (66, .762)]), 6)
UNDER = smooth(polar([(66, .762), (55, .698), (41, .648), (25, .606)]), 6)
INNER = smooth(polar([(27, .646), (39, .692), (48, .744), (46, .788), (32, .816), (14, .840), (0, .847), (-27, .848)]), 6)
BOOMERANG = joined([UPPER, UNDER, polar([(25, .606), (27, .646)]), INNER, polar([(-27, .848), (-27, .876)])], (.016, .010, .010, .004, .004))
VENT = joined([smooth(polar([(54, .560), (60, .574), (65, .578)]), 3), smooth(polar([(65, .578), (64, .480), (60.0, .385)]), 3), smooth(polar([(60.0, .385), (56.5, .378)]), 3), smooth(polar([(56.5, .378), (56.5, .470), (54, .560)]), 3)], (.012, .012, .010, .014))
DIFFUSER = rounded(full([(0, .540), (.300, .540, .04), (.440, .405, .06), (.690, .398, .04), (.730, .10), (0, .10)]), .02, 6)


def cuts():
    door = rounded([(.800, .872), (.858, .760, .08), (.850, .420, .2), (.764, .222, .07), (-.420, .238, .08), (-.590, .420, .12), (-.655, .700, .16), (-.640, .945)], .1, 6, closed=False)
    return [
        pocket("band", NOSE, BAND.outline(), .034, "gloss", "gloss", cover=True),
        pocket("curtain", NOSE, CURTAIN, .066, "dark", "dark", lip=.020),
        pocket("intake", FRONT, INTAKE, .080, "dark", "dark", lip=.012),
        pocket("scoop", SIDE, SCOOP, .120, "dark", "dark", lip=.040),
        pocket("slot", SIDE, SLOT, .050, "dark", "dark", lip=.012),
        pocket("tail", TAIL, BOOMERANG, .024, "gloss", "gloss", lip=.005),
        pocket("vent", TAIL, VENT, .036, "dark", "dark", lip=.014),
        pocket("diffuser", REAR, DIFFUSER, .085, "dark", "dark", lip=.010),
        pane("dlo", SIDE, SIDEGLASS, .013, pillars=[((-.500, .90), (-.590, 1.25))]),
        pane("screen", TOP, CANOPY, .030),
        pocket("cowl", TOP, full([(x, y + .030) for x, y in BASE] + BASE[::-1]), .008, "dark", "dark"),
        parts.flush_handle("handle", -.390, .838, .175, .024),
        seam("door", SIDE, door),
        seam("clam", WING, smooth([(.852, .782), (1.10, .789), (1.40, .784), (1.58, .752), (1.72, .706), (1.84, .640)], 6)),
        seam("flap", DECK, smooth([(.500, -1.760), (.540, -1.880), (.545, -2.030), (.535, -2.200), (.530, -2.300)], 6)),
        seam("bumper", TAIL, smooth(polar([(56, .690), (66, .655), (78, .630)]), 5)),
        seam("port", SIDE, rounded([(-1.440, .848), (-1.440, .903), (-1.590, .903), (-1.590, .848)], .020, 6), .0045, True, side=1),
    ]


def dots(car):
    rows, pitch = 3, .0212
    line = [BAND.at(i / 400, .5) for i in range(401)]
    spots = [car.on(NOSE, q)[0] for q in line]
    run, marks, goal = 0.0, [], .0106
    for i in range(1, len(spots)):
        if spots[i].x < 1e-4:
            continue
        step = (spots[i] - spots[i - 1]).length
        while run + step >= goal:
            marks.append((i - 1 + (goal - run) / step) / 400)
            goal += pitch
        run += step
    ease = lambda a, b, f: min(1, max(0, (f - a) / (b - a)))
    for k, u in enumerate(marks):
        f = k / (len(marks) - 1)
        if f > .965:
            continue
        for j in range(rows):
            size = (ease(.26, .52, f), .72 + .28 * ease(0, .3, f), ease(.10, .38, f))[j]
            if size < .12:
                continue
            v = .26 + .24 * j
            q = BAND.at(u, v)
            p, n = car.on(NOSE, q)
            side = (car.on(NOSE, BAND.at(min(1, u + .008), v))[0] - car.on(NOSE, BAND.at(u - .008, v))[0]).normalized()
            up = n.cross(side).normalized()
            m = Matrix((up.cross(n), up, n)).transposed().to_4x4()
            m.translation = p - n * .0095
            a, b = .0070 * size, .0052 * size * (1 - .35 * max(0, f - .75) / .25)
            verts = [m @ Vector((x * a * c, y * b * c, d)) for c, d in ((1, -.004), (.86, .0014)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            faces = [[i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i] for i in range(4)] + [[4, 5, 6, 7]]
            car.put("lamp", verts, faces, 80, mirror=True)


def camera(car):
    root, n = car.on(SIDE, (.720, .874))
    span = Vector((.160, -.036, .078))
    rows = []
    for i in range(10):
        f = i / 9
        o = root + span * f + Vector((0, 0, -.007 * math.sin(math.pi * f))) - n * (.016 * (1 - f))
        chord, thick = .054 - .018 * f ** .7, .0125 - .0045 * f ** .6
        rows.append([o + Vector((-.35 * thick * s, chord * c, thick * s)) for c, s in ((1, 0), (.72, .62), (.20, 1), (-.45, .92), (-1, 0), (-.45, -.92), (.20, -1), (.72, -.62))])
    car.put("gloss", *outward(*sweep(rows)), angle=50, mirror=True)
    car.mirrors = .720
    tip = root + span + Vector((.012, 0, .004))
    rows = []
    for y, kx, kz in ((.092, .10, .16), (.086, .34, .42), (.066, .66, .72), (.034, .90, .94), (-.004, 1, 1), (-.044, .95, .94), (-.058, .88, .86)):
        rows.append([tip + Vector((.036 * kx * math.copysign(abs(math.cos(a)) ** .75, math.cos(a)), y, .0200 * kz * math.copysign(abs(math.sin(a)) ** .85, math.sin(a)) - .004 * (1 - kz))) for a in (math.tau * k / 20 for k in range(20))])
    car.put("gloss", *outward(*sweep(rows)), angle=50, mirror=True)
    ring = [tip + Vector((.026 * math.cos(a), -.0586, .0135 * math.sin(a))) for a in (math.tau * k / 18 for k in range(18))]
    car.put("metal", ring, [list(range(18))], mirror=True)


def tail(car):
    arc = polar([(-24.55, .862), (0, .862), (27, .846), (44, .822), (54.8, .784), (57.2, .752), (50, .708), (40, .666), (28.5, .628)])
    grow = lambda f: min(1, max(0, (f - .20) / .22)) ** 1.5 * min(1, 9 * (1 - f))
    stroke(car, TAIL, arc, lambda f: .010 + .032 * grow(f), .012, .012, "ruby", .001)
    stroke(car, TAIL, arc, lambda f: .0065 + .0125 * grow(f), .006, .014, "tail", .002)
    p, n = car.on(REAR, (0, .300))
    line = [(Vector((0, p.y + .012 + .060 * k, .355 - .200 * k)), Vector((0, -1, .20)).normalized()) for k in (0, .33, .66, 1)]
    car.put("gloss", *strip(line, lambda f: .040 - .012 * f, .090, .003), angle=40)
    car.put("ruby", *strip([(q + m * .0035, m) for q, m in line[:3]], .022, .006, .001), angle=40)
    car.put("stop", *strip([(q + m * .0055, m) for q, m in line[:3]], .018, .006, .001), angle=40)


def shelf(car):
    ys = [.910 + .060 * i for i in range(11)]
    v = [Vector((x, y, car.under(x, y, .852, .022))) for y in ys for x in (.400, .480, .560, .640, .715)]
    f = [[5 * i + k, 5 * i + k + 1, 5 * i + k + 6, 5 * i + k + 5] for i in range(len(ys) - 1) for k in range(4)]
    car.put("dark", v, f, 50, mirror=True)
    ys = [-.780 - .120 * i for i in range(9)]
    v = [Vector((x, y, car.under(x, y, .820, .030))) for y in ys for x in (.520, .640, .740, .850)]
    car.put("dark", v, [[4 * i + k, 4 * i + k + 4, 4 * i + k + 5, 4 * i + k + 1] for i in range(8) for k in range(3)], 50, mirror=True)


def beams(car):
    for y, wide in ((.300, .070), (-1.000, .080)):
        rows = []
        for i in range(13):
            x = .500 * (i / 6 - 1)
            rows.append([Vector((x, y + a, car.on(TOP, (x, y + a))[0].z - d)) for a, d in ((wide / 2, .026), (-wide / 2, .026), (-wide / 2, .050), (wide / 2, .050))])
        car.put("dark", *outward(*sweep(rows)), angle=40)


def chin(car):
    plan = car.plan(.160, True, 26)
    rows = []
    last = len(plan) - 1
    for i, (p, n) in enumerate(plan):
        k = min(1, (1 - i / last) / .10) ** .6
        x, top = car.skin.hem(p.y)
        o = Vector((p.x, p.y, 0)) - n * .016
        out = .030 * k - .004
        rows.append([o + n * a + Vector((0, 0, b)) for a, b in ((out - .002, .076), (out, .082), (out - .004, .089), (-.040, .092), (-.055, top + .008), (-.090, top + .008), (-.180, .090), (-.180, .076))])
    car.put("dark", *outward(*sweep(rows)), angle=40, mirror=True)


def dress(car):
    shelf(car)
    beams(car)
    chin(car)
    undertray(car, .590, [(-1.400, .100), (-1.640, .118), (-1.790, .165), (-1.800, .168, .715), (-1.990, .310, .715), (-2.060, .440, .715), (-2.080, .560, .715)])
    dots(car)
    tail(car)
    camera(car)
    parts.badge(car, FRONT, (0, .372), .046, "letters", lift=.0006, look="gloss")
    stroke(car, NOSE, polar([(39.6, .412), (41.6, .310), (40.6, .180)]), .007, .004, .034, "accent", steps=5)
    honeycomb(car, NOSE, CURTAIN, .036, .044, origin=.30)
    parts.slats(car, FRONT, INTAKE, (.207, .234), .034, .008, .012, tilt=-8)
    parts.slats(car, FRONT, INTAKE, (.221,), .005, .0035, .009, "accent")
    parts.louvres(car, SIDE, SCOOP, 1, -11, .070, .0060, .010, "accent", tilt=4)
    parts.skirt(car, .078, .020, .013, kick=.6, edge="accent")
    venturi(car, (.22, .40, .575), (.500, .420, .385))
    parts.exhaust(car, .310, .330, .011, "rect", squash=.6, stick=-.050, look="dark")
    parts.plate(car, .470, (.34, .085), .020)
    parts.reflector(car, TAIL, polar([(57.5, .545), (58.6, .480), (58.4, .410)]), .014, .004)
    parts.wipers(car, spans=((-.44, .42),), gap=.046)
    parts.cabin(car, (.35, .02), rows=2, second=-.86, wheel_x=-.35, dash=.74, insert="accent", floor=.150)
    finish(car, {"dark": 75, "gloss": 32, "accent": 25, "metal": 25})


def aerodisc(w, count=5):
    o = w.outer
    start, end = .062, w.rim - .0075
    face = lambda f: w.dish + (o - .004 - w.dish) * math.sin(math.pi / 2 * min(1, f * 1.02)) ** .9
    pitch = lambda f: math.tau * (start + (end - start) * f) / count
    lean = lambda f: -w.side * (.10 * f + .34 * f ** 2.2)
    slot = lambda f: .010 + .017 * math.sin(math.pi * min(1, .10 + f * .85))
    levels = (0, .08, .18, .30, .42, .54, .66, .77, .87, .95, 1.0)
    w.spokes(count, lambda f: pitch(f) - slot(f), face, .020, turn=lean, start=start, end=end, bevel=.004, across=6, stations=levels)
    size = lambda f: .003 + .018 * math.sin(math.pi * f) ** .6
    reach = lambda f: .10 + .80 * f
    w.spokes(count, size, lambda f: face(reach(f)) + .0007, .002, turn=lambda f: lean(reach(f)) + w.side * (math.pi / count - (slot(reach(f)) / 2 + size(f) / 2 + .0045) / (start + (end - start) * reach(f))),
             start=start + (end - start) * .10, end=start + (end - start) * .90, bevel=.0004, across=2, top="spokes", stations=(0, .08, .20, .34, .48, .62, .76, .90, 1.0))
    for f0, f1 in ((.915, .930),):
        w.ring("spokes", [(face(f) + .0006, start + (end - start) * f) for f in (f1, f0)], 60, 60)
    w.ring("spokes", [(o - .040, end), (o - .034, start)], 40, 30)
    w.centre(5, .058)
    w.barrel()
    for shell in w.parts.values():
        weld(shell, 22)


WHEELS = {"design": aerodisc, "tyre": "cup", "rim": .795, "dish": .030, "width": .235, "poke": .010, "caliper": (168, 12), "rear": {"width": .275, "dish": .040, "poke": .022}}
