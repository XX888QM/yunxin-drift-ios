import math

from mathutils import Matrix, Vector

import parts
from designs.exotic_parts import finish, holds, honeycomb, stroke, undertray, venturi, weld
from mesh import facing, lathe, outward, outward_lathe, strip, sweep, tube
from surface import Arch
from trim import FRONT, REAR, SIDE, TOP, Flat, Radial, full, inset, joined, lerp1, pane, pocket, polar, rounded, seam, skin, smooth

FRONT_ARCH = Arch((1.40, .345), .379, flare=.008, fade=.08, drop=.10, lip=.020)
REAR_ARCH = Arch((-1.30, .366), .400, flare=.009, fade=.09)

FRONT_F = (0, .21, .41, .52, .68, .82, .92, 1)
REAR_F = (0, .14, .27, .37, .48, .64, .85, 1)

LOOKS = {"accent": dict(color=(.46, .20, .075), metallic=1.0, roughness=.30, coat=.6), "caliper": dict(color=(.62, .20, .035)), "face": dict(color=(.34, .345, .36), roughness=.24)}
DETAIL = .55

BODY = {
    "stations": [1.70, 1.52, 1.34, 1.17, 1.01, .86, .66, .44, .20, -.05, -.31, -.57, -.82, -1.05, -1.26, -1.45, -1.62, -1.75, -1.86],
    "cabin": (.86, -1.62),
    "arches": [FRONT_ARCH, REAR_ARCH],
    "well": .525,
    "side": [
        [(1.62, .862, .738), (1.40, .890, .784), (.95, .884, .784), (.50, .880, .796), (.05, .888, .820), (-.40, .914, .850), (-.85, .946, .874), (-1.30, .950, .880), (-1.74, .908, .858)],
        [(1.62, .898, .704), (1.40, .924, .752), (.95, .914, .750), (.50, .908, .761), (.05, .915, .785), (-.40, .943, .815), (-.85, .978, .838), (-1.30, .986, .843), (-1.74, .944, .822)],
        [(1.62, .916, .630), (1.40, .946, .668), (.95, .926, .669), (.50, .908, .684), (.05, .904, .708), (-.31, .914, .730), (-.57, .948, .746), (-.82, .994, .758), (-1.05, 1.006, .766), (-1.30, 1.010, .770), (-1.74, .974, .752)],
        [(1.62, .922, .550), (1.40, .954, .578), (.95, .920, .580), (.50, .872, .600), (.05, .850, .630), (-.31, .848, .654), (-.57, .888, .670), (-.82, .990, .682), (-1.05, 1.008, .690), (-1.30, 1.009, .694), (-1.74, .990, .674)],
        [(1.62, .922, .455), (1.40, .954, .472), (.95, .906, .474), (.50, .838, .498), (.05, .808, .528), (-.31, .802, .552), (-.57, .850, .566), (-.82, .984, .578), (-1.05, 1.006, .586), (-1.30, 1.009, .590), (-1.74, .991, .572)],
        [(1.62, .920, .360), (1.40, .950, .368), (.95, .902, .370), (.50, .834, .394), (.05, .804, .422), (-.31, .798, .444), (-.57, .846, .456), (-.82, .980, .466), (-1.05, 1.002, .476), (-1.30, 1.008, .484), (-1.74, .990, .474)],
        [(1.62, .918, .275), (1.40, .946, .278), (.95, .916, .282), (.50, .888, .294), (.05, .878, .308), (-.31, .882, .320), (-.57, .908, .331), (-.82, .974, .344), (-1.05, .992, .360), (-1.30, 1.003, .378), (-1.74, .987, .382)],
        [(1.62, .914, .200), (1.40, .940, .198), (.95, .938, .198), (.50, .930, .204), (.05, .929, .211), (-.40, .936, .221), (-.85, .964, .242), (-1.30, .990, .276), (-1.74, .960, .302)],
        [(1.62, .890, .118), (1.40, .914, .118), (.95, .924, .118), (.50, .922, .118), (.05, .922, .119), (-.40, .930, .123), (-.85, .950, .138), (-1.30, .968, .172), (-1.74, .932, .222)],
        [(1.62, .820, .104), (1.40, .844, .104), (.95, .850, .104), (.50, .848, .104), (.05, .848, .105), (-.40, .852, .109), (-.85, .870, .124), (-1.30, .888, .160), (-1.74, .858, .210)],
    ],
    "nose": {"columns": FRONT_F, "bow": (2.2, 1.6), "rows": [
        (2.150, .505, .655, .805, 1.880), (2.265, .455, .605, .848, 1.900), (2.290, .425, .555, .868, 1.905), (2.285, .380, .490, .878, 1.900), (2.270, .325, .405, .884, 1.895),
        (2.275, .262, .322, .886, 1.893), (2.300, .208, .252, .886, 1.893), (2.322, .158, .184, .882, 1.893), (2.312, .112, .118, .858, 1.885), (2.232, .100, .104, .786, 1.850)]},
    "tail": {"columns": REAR_F, "bow": (3.0, 2.0), "rows": [
        (-2.108, .848, .824, .806, -1.990), (-2.138, .823, .798, .836, -2.002), (-2.066, .758, .736, .854, -1.988), (-2.062, .672, .656, .868, -1.988), (-2.074, .588, .580, .876, -1.994),
        (-2.098, .524, .518, .880, -2.002), (-2.040, .440, .438, .874, -1.988), (-1.985, .360, .360, .862, -1.968), (-1.930, .288, .288, .836, -1.942), (-1.870, .276, .276, .770, -1.905)]},
    "top": [
        {"hood": [(1.90, 0, .592), (1.60, 0, .675), (1.32, 0, .740), (1.12, 0, .780)], "deck": [(-1.72, 0, .876), (-1.90, 0, .858), (-2.03, 0, .851)]},
        {"hood": [(1.90, .180, .597), (1.60, .188, .679), (1.32, .196, .743), (1.11, .204, .783)], "deck": [(-1.71, .114, .876), (-1.90, .118, .858), (-2.03, .120, .851)]},
        {"hood": [(1.88, .345, .612), (1.60, .362, .690), (1.32, .380, .752), (1.07, .395, .792)], "deck": [(-1.70, .228, .876), (-1.90, .232, .857), (-2.03, .234, .850)]},
        {"hood": [(1.86, .440, .614), (1.60, .456, .683), (1.32, .476, .746), (1.03, .492, .793)], "deck": [(-1.68, .318, .876), (-1.90, .322, .857), (-2.03, .322, .849)]},
        {"hood": [(1.84, .560, .647), (1.60, .576, .729), (1.32, .592, .780), (.95, .612, .797)], "deck": [(-1.66, .392, .876), (-1.90, .406, .856), (-2.03, .410, .847)]},
        [(1.70, .678, .706), (1.40, .702, .806), (1.10, .714, .806), (.86, .722, .806), (.40, .724, .822), (-.10, .692, .848), (-.60, .630, .872), (-1.10, .560, .888), (-1.62, .500, .886), (-1.86, .512, .864), (-1.98, .532, .850)],
        [(1.70, .784, .728), (1.40, .826, .814), (.95, .824, .804), (.50, .818, .812), (.05, .820, .834), (-.40, .836, .864), (-.85, .858, .890), (-1.30, .848, .898), (-1.78, .774, .872)],
    ],
    "cowl": (1.12, .86, 2.0),
    "deck": (-1.72, -1.62, 2.0),
    "roof": {"rail": [(.54, .496, 1.020), (.28, .514, 1.060), (-.02, .502, 1.060), (-.36, .464, 1.028), (-.74, .422, .976), (-1.12, .396, .924)],
             "spine": [(.64, 1.064), (.36, 1.110), (.06, 1.117), (-.30, 1.094), (-.68, 1.042), (-1.10, .972)], "arc": 2.2, "bow": 2.2},
    "glass": {"front": (.05, .34, .68, .93), "rear": (.20, .44, .70, .92), "front_bulge": .012, "rear_bulge": .004, "side_bulge": .012},
    "creases": [
        ("nose", 1, [(0, 2.4), (.6, 2.0), (1, .6)]), ("nose", 7, 2.2), ("nose", 4, [(0, 1.0), (1, 0)]),
        ("side", 1, [(-2.0, 2.4), (.2, 2.4), (1.1, 1.6), (1.6, 0)]), ("side", 7, [(-1.9, 1.6), (-.9, 2.4), (.9, 2.4), (1.2, .4)]),
        ("side", 3, [(-.70, 0), (-.40, 2.2), (.40, 1.8), (.95, 0)]),
        ("tail", 0, 2.4), ("tail", 1, 2.6), ("tail", 5, 2.4), ("tail", 2, 1.2),
        ("top", 3, [(2.0, 1.8), (1.2, 1.6), (.95, 0)]), ("top", 6, [(-2.0, .8), (-.6, 1.6), (.2, 0)]),
    ],
}

SIDE.near = .56
FLANK = Flat(1, 2, 0, .30, 1.30)
HOOD = Flat(0, 1, 2, .56, .95)
DECK = Flat(0, 1, 2, .78, 1.10)
NOSE = Radial(.35, 1.40, 1, .42, 1.05, .08, .80)

BROW = smooth(polar([(7, .490), (20, .531), (34, .574), (48, .622), (61, .668)]))
LEG = joined([smooth(polar([(61, .668), (56.5, .612), (54, .520), (53.2, .400), (50.5, .235)])), polar([(50.5, .235), (47.4, .235)]), smooth(polar([(47.4, .235), (48.6, .360), (47.0, .480)])),
              smooth(polar([(47.0, .480), (36, .478), (22, .462), (7, .490)]))], (.010, .008, .030), False)
SOCKET = joined([BROW, LEG], (.006, .010))
DUCT = joined([smooth(polar([(15.5, .436), (24, .446), (36, .458), (44.6, .458)])), smooth(polar([(44.6, .458), (46.1, .360), (44.8, .190)])), smooth(polar([(44.8, .190), (36, .176), (27.5, .172)])), polar([(27.5, .172), (15.5, .436)])], (.030, .016, .022, .020))
LOWER = full(joined([smooth([(0, .330), (.20, .334), (.375, .346)], 4), [(.375, .346), (.560, .176)], smooth([(.560, .176), (.30, .152), (0, .146)], 4)], (.022, .020), False))
OUTLET = joined([smooth([(.060, 1.690), (.200, 1.668), (.330, 1.620)], 4), [(.330, 1.620), (.300, 1.440)], smooth([(.300, 1.440), (.180, 1.500), (.085, 1.530)], 4), [(.085, 1.530), (.060, 1.690)]], .022)
BASE = smooth([(0, 1.080), (.25, 1.052), (.47, .984), (.650, .876)], 6)
SCREEN = full(joined([BASE, smooth([(.650, .876), (.570, .700), (.466, .550)], 5), smooth([(.466, .550), (.28, .640), (0, .676)], 6)], (.022, .030), False))
SIDEGLASS = joined([smooth([(.750, .840), (.610, .938), (.470, 1.000), (.280, 1.032), (0, 1.030), (-.300, .998), (-.655, .9265)], 7), [(-.655, .9265), (-.628, .9030)],
                    smooth([(-.628, .9030), (-.300, .884), (.050, .860), (.400, .840), (.750, .834)], 6)], (.012, .012, .020))
ENGINE = full(joined([smooth([(0, -.560), (.18, -.568), (.300, -.600)], 5), smooth([(.300, -.600), (.296, -1.00), (.252, -1.500)], 6), smooth([(.252, -1.500), (.14, -1.548), (0, -1.560)], 5)], (.050, .050), False))
CANOPY = full([(0, .720), (.40, .700), (.590, .840), (.656, .890)] + smooth([(.704, .765), (.684, .680), (.634, .480), (.604, .200), (.592, -.100), (.590, -.400), (.592, -.600), (.558, -.740), (.480, -.900), (.392, -1.100), (.330, -1.300), (.268, -1.480), (.160, -1.600), (0, -1.630)], 6))
INTAKE = joined([smooth([(-.560, .800), (-.700, .806), (-.846, .800)], 5), smooth([(-.846, .800), (-.800, .640), (-.778, .460), (-.742, .286)], 6), smooth([(-.742, .286), (-.460, .272), (-.170, .262)], 5), smooth([(-.170, .262), (-.330, .420), (-.460, .610), (-.560, .800)], 7)], (.040, .030, .020, .035))
LOUVRE = rounded([(.560, -1.420), (.725, -1.380), (.712, -1.650), (.590, -1.690)], .025, 5)
GILL = joined([smooth([(-1.760, .560), (-1.850, .580), (-1.940, .588)], 4), smooth([(-1.940, .588), (-1.930, .470), (-1.890, .345)], 4), [(-1.890, .345), (-1.815, .330)], smooth([(-1.815, .330), (-1.800, .450), (-1.760, .560)], 5)], (.018, .016, .014, .018))
PANEL = rounded(full([(0, .782), (.690, .772, .03), (.775, .696, .03), (.775, .632, .03), (.690, .556, .03), (.275, .556, .03), (.215, .440, .03), (0, .440)]), .02, 6)
DIFFUSER = rounded(full([(0, .392), (.268, .392, .03), (.352, .484, .04), (.690, .484, .05), (.735, .10), (0, .10)]), .02, 5)
BLADE = [(.928, .430, .150), (.944, .110, .164), (.955, -.070, .245), (.962, -.225, .430), (.961, -.345, .620), (.955, -.430, .752)]


def cuts():
    door = rounded([(.742, .846), (.775, .780, .05), (.822, .620, .12), (.800, .360, .2), (.690, .232, .06), (.060, .238, .02), (-.100, .300)], .1, 6, closed=False)
    top = smooth([(-.470, .760), (-.420, .830), (-.330, .900)], 5)
    return [
        pocket("lamp", NOSE, SOCKET, .066, "dark", "dark", cover=True, lip=.006),
        pocket("duct", NOSE, DUCT, .066, "dark", "dark", lip=.020),
        pocket("lower", FRONT, LOWER, .100, "dark", "dark", lip=.012),
        pocket("outlet", HOOD, OUTLET, .040, "gloss", "dark", lip=.008),
        pocket("intake", SIDE, INTAKE, .120, "dark", "dark", taper=.015, lip=.045),
        pocket("panel", REAR, PANEL, .075, "dark", "dark", lip=.010),
        pocket("diffuser", REAR, DIFFUSER, .090, "dark", "dark"),
        pocket("louvre", DECK, LOUVRE, .045, "gloss", "dark", lip=.008),
        pocket("gill", SIDE, GILL, .040, "dark", "dark", lip=.012),
        pane("dlo", FLANK, SIDEGLASS, .012),
        pane("screen", TOP, SCREEN, .022),
        pocket("engine", TOP, ENGINE, .120, "dark", "dark", rim=("gloss", .022), cover=True),
        *[pane(f"open_{i}", frame, inset(poly, .004)[::3], .003) for i, (frame, poly) in enumerate(((TOP, ENGINE), (DECK, LOUVRE), (SIDE, INTAKE)))],
        pocket("cowl", TOP, full([(x, y + .036) for x, y in BASE] + BASE[::-1]), .010, "dark", "dark"),
        skin("roof", TOP, CANOPY, "gloss", -.0030),
        seam("door", SIDE, door),
        seam("door_top", SIDE, top),
        parts.flush_handle("handle", -.190, .752, .135, .022, .004),
        seam("frunk", HOOD, smooth([(.688, .880), (.640, 1.080), (.606, 1.320), (.600, 1.580), (.640, 1.780), (.715, 1.885), (.818, 1.968)], 6)),
        seam("clam", DECK, smooth([(.300, -1.060), (.520, -1.150), (.760, -1.180), (.930, -1.170)], 5)),
        seam("bumper", SIDE, [(-1.680, .545), (-1.900, .612), (-2.120, .660)]),
    ]


def headlamps(car):
    main = joined([smooth(polar([(9.0, .4835), (20, .5150), (34, .5575), (52.3, .6235)]), 4), smooth(polar([(52.3, .6235), (51.6, .520), (51.0, .400), (48.9, .246)]), 4)], (.045,), False, 7)
    stroke(car, NOSE, main, lambda f: .0140 - .0060 * max(0, f - .45) / .55, .006, .010, steps=1)
    stroke(car, NOSE, polar([(46, .6005), (51, .6200), (55, .6355), (59, .6525)]), lambda f: .0140 - .0060 * f, .006, .010)
    for q in polar([(27.5, .4985), (38.5, .5250)]):
        p, n = car.on(NOSE, q)
        aim = Vector((n.x * .55, 1, n.z * .1)).normalized()
        m = facing(p - n * .034, aim) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
        r = .0255
        car.put("gloss", *outward_lathe([(-.030, r * 1.16), (.014, r * 1.16), (.015, r * 1.10), (.004, r * 1.04)], 26, m), angle=40, mirror=True)
        car.put("metal", *outward_lathe([(.004, r * 1.04), (.0075, r), (.0070, r * .88), (-.004, r * .84)], 26, m), angle=40, mirror=True)
        car.put("optics", *outward_lathe([(-.004, r * .84), (-.008, r * .76), (-.008, r * .68)], 26, m), angle=60, mirror=True)
        car.put("lamp", *outward_lathe([(-.008, r * .70), (-.001, r * .65), (.004, r * .40), (.0055, 0)], 22, m), angle=60, mirror=True)
    stroke(car, NOSE, polar([(15, .4775), (24, .4800), (36, .4945), (45, .4975)]), .010, .026, .036, "gloss")


def tail(car):
    half = [(0, .762), (.681, .752), (.748, .688), (.748, .640), (.681, .576), (0, .576)]
    ring = rounded(full([(x, z, .050) if x else (x, z) for x, z in half]), .05, 6)
    ring = [q for a, b in zip(ring, ring[1:] + ring[:1]) for q in ([a] if math.dist(a, b) < .16 else [(a[0] + (b[0] - a[0]) * k / 5, a[1] + (b[1] - a[1]) * k / 4) for k in range(4)])]
    chain = car.path(REAR, ring, -.015)
    count = len(chain)
    for look, width, sink, depth in (("ruby", .026, .004, .016), ("tail", .0115, 0, .010)):
        rows = []
        for i in range(count):
            p, n = chain[i]
            t = (chain[(i + 1) % count][0] - chain[i - 1][0]).normalized()
            n = (n - t * n.dot(t)).normalized()
            s = t.cross(n)
            o, w, c = p - n * sink, width / 2, .0020
            rows.append([o + s * w - n * depth, o + s * w - n * c, o + s * (w - c), o - s * (w - c), o - s * w - n * c, o - s * w - n * depth])
        car.put(look, *outward(*sweep(rows, closed_path=True)), angle=40)
    for x, z in ((.26, .760), (.56, .756), (.40, .576), (.62, .576)):
        p, n = car.on(REAR, (x, z), -.026)
        car.put("gloss", *tube([p, p + Vector((0, .045, 0))], .008, 6), angle=60, mirror=True)


def blade(car):
    keys = [(*p, 1, 0, .10) for p in BLADE]
    for frame, q in ((FLANK, (-.490, .822)), (TOP, (.860, -.535)), (TOP, (.760, -.598)), (TOP, (.655, -.655))):
        p, n = car.on(frame, q, .005)
        keys.append((*p, *n))
    chain = [(Vector(q[:3]), Vector(q[3:]).normalized()) for q in smooth(keys, 10)]
    last = len(chain) - 1
    run = [0.0]
    for a, b in zip(chain, chain[1:]):
        run.append(run[-1] + (a[0] - b[0]).length)
    rows, side = [], Vector((0, 1, .4))
    for i, (p, n) in enumerate(chain):
        f = run[i] / run[-1]
        t = (chain[min(i + 1, last)][0] - chain[max(i - 1, 0)][0]).normalized()
        n = (n - t * n.dot(t)).normalized()
        ahead = n.cross(t)
        side = ahead = ahead if ahead.dot(side) > 0 else -ahead
        swell = lerp1([0, .30, .50, .70, .86, 1], [0, .80, 1, .72, .26, .05], f)
        half, deep = .007 + .052 * swell, .004 + .007 * swell
        c = min(.004, half * .3)
        rows.append([p + ahead * a + n * b for a, b in ((half, -.012 * swell - deep), (half, -.012 * swell - .002), (half - c, -.010 * swell), (0, 0), (-half + c, .004 * swell), (-half, .004 * swell - .002), (-half, .004 * swell - deep), (0, -deep - .002))])
    car.put("accent", *outward(*sweep(rows)), angle=24, mirror=True)


def engine(car):
    inner = inset(ENGINE, .018)
    for i in range(6):
        y = -.690 - .128 * i
        line = []
        for j in range(60):
            x = .006 * j
            q = (x, y - .085 * (x / .26) ** 1.25)
            if j and not holds(inner, q):
                break
            line.append(q)
        line = [line[0], *line[4:-3:5], line[-1]]
        chain = [(p, Vector((0, .30, 1)).normalized()) for p, n in car.path(TOP, line, .004)]
        car.put("gloss", *strip(chain, .046, .008, .001), angle=40, mirror=True)
    spine = car.path(TOP, [(0, -.584 - .956 * i / 14) for i in range(15)], 0)
    rows = [[p + Vector((s * .013 * k, 0, h)) for s, k, h in ((-1, 1, -.012), (-1, .8, .009), (-1, .3, .013), (1, .3, .013), (1, .8, .009), (1, 1, -.012))] for p, n in spine]
    car.put("accent", *outward(*sweep(rows)), angle=40)
    deck = lambda x, y, d: Vector((x, y, car.on(TOP, (x, y))[0].z - d))
    for x, y0, y1, w, d, look in ((.062, -.68, -1.10, .070, .052, "metal"), (.182, -.70, -1.12, .070, .070, "accent")):
        rows = []
        for y in (y0, y0 - .02, (y0 + y1) / 2, y1 + .02, y1):
            e = .7 if y in (y0, y1) else 1
            o = deck(x, y, d)
            rows.append([o + Vector((a * w * e / 2, 0, b * e)) for a, b in ((-1, -.06), (-1, -.012), (-.72, 0), (.72, 0), (1, -.012), (1, -.06))])
        car.put(look, *outward(*sweep(rows)), angle=35, mirror=True)
    for i in range(5):
        y = -.72 - .085 * i
        car.put("metal", *tube([deck(.085, y, .058), deck(.115, y, .040), deck(.150, y, .062)], .013, 6), angle=70, mirror=True)
    car.put("metal", *tube([deck(.262, -.64, .040), deck(.04, -1.20, .050)], .010, 8), angle=60, mirror=True)


def bulkhead(car):
    xs = [.56 * (i / 6 - 1) for i in range(13)]
    v = [q for x in xs for q in (Vector((x, -.535, .70)), Vector((x, -.535, car.under(x, -.535, 2.0, .016))))]
    car.put("dark", *parts._face(v, [[2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1] for i in range(12)], Vector((0, 1, 0)), 0), 60)


def snorkel(car):
    front, back, half = .200, -.575, .135
    rows, floor = [], []
    levels = (0, .03, .10, .22, .38, .56, .76, .92, 1)
    for f in levels:
        y = front + (back - front) * f
        h = .062 * (1 - max(0, f - .12) / .88) ** 1.15 if f > .12 else .062
        w = half * (1 - .16 * f)
        lean = .075 * (1 - f) ** 3
        rows.append([car.on(TOP, (w * u, y - lean * (1 - abs(u) ** 2.6)))[0] + Vector((0, 0, h * (1 - abs(u) ** 2.6) ** .62 - .004)) for u in (math.sin(math.pi / 2 * (i / 9 - 1)) for i in range(19))])
    v = [p for r in rows for p in r]
    f = [[a * 19 + i, a * 19 + i + 1, a * 19 + 20 + i, a * 19 + 19 + i] for a in range(len(rows) - 1) for i in range(18)]
    v2, f2 = parts._face(v, f, Vector((0, 0, 1)), 9)
    car.put("gloss", v2, f2, angle=50)
    mouth = rows[0]
    car.put("gloss", *tube([p + Vector((0, .001, 0)) for p in mouth], .0042, 6), angle=70)
    inside = [[p + Vector((0, d, 0)) * 1.0 for p in mouth] for d in (0, -.09)]
    inside[1] = [Vector((p.x * .92, p.y, min(p.z - .004, car.on(TOP, (p.x, p.y))[0].z + .040))) for p in inside[1]]
    v = inside[0] + inside[1]
    f = [[i, i + 1, 20 + i, 19 + i] for i in range(18)] + [[19 + i for i in range(19)]]
    v, f = parts._face(v, f, Vector((0, 1, 0)), 18)
    car.put("dark", v, f, angle=60)
    p = car.on(TOP, (0, front - .079))[0]
    rows = [[p + Vector((a, b, c)) for a, b in ((0, .012), (.004, 0), (.004, -.05), (-.004, -.05), (-.004, 0))] for c in (-.004, .056)]
    car.put("gloss", *outward(*sweep(rows)), angle=40)


def chin(car):
    plan = car.plan(.150, True, 28)
    rows = []
    last = len(plan) - 1
    for i, (p, n) in enumerate(plan):
        f = i / last
        k = min(1, (1 - f) / .10) ** .6
        rise = .026 * min(1, max(0, (.36 - abs(p.x)) / .09)) ** 1.0
        rise = rise * rise * (3 * .026 - 2 * rise) / .026 ** 2
        x, top = car.skin.hem(p.y)
        o = Vector((p.x, p.y, 0)) - n * .014
        out = .046 * k - .004
        z = .058 + rise
        rows.append([o + n * a + Vector((0, 0, b)) for a, b in ((out - .003, z + .003), (out, z + .009), (out - .005, z + .015), (-.050, z + .021), (-.075, top + .008), (-.110, top + .008), (-.200, z + .012), (-.200, z), (out - .020, z))])
    car.put("gloss", *outward(*sweep(rows)), angle=40, mirror=True)
    for x, tall in ((.345, .070), (.845, .110)):
        k = min(range(last), key=lambda i: abs(plan[i][0].x - x))
        p, n = plan[k]
        o = Vector((p.x, p.y, 0)) - n * .014
        t = Vector((-n.y, n.x, 0)) * .0035
        base = [(.036, .062), (.030, tall * .80), (.010, tall), (-.080, tall), (-.080, .062)]
        v = [o + n * a + Vector((0, 0, b)) + t * s for s in (-1, 1) for a, b in base]
        m = len(base)
        car.put("accent" if x > .5 else "gloss", *outward(v, [list(range(m)), [m + i for i in range(m)][::-1]] + [[i, m + i, m + (i + 1) % m, (i + 1) % m] for i in range(m)]), angle=30, mirror=True)


def wing(car):
    y, z, half = -1.905, 1.020, .790
    parts.wing(car, y, z, half, .230, .021, -.045, .034, posts=(), plate=None, look="gloss", angle=7)
    x = .335
    base = car.on(TOP, (x, -1.830), -.014)[0]
    rows = []
    for i in range(9):
        f = i / 8
        o = Vector((x - .010 * f, base.y - .150 * f ** 1.6, base.z + (z + .004 - base.z) * f))
        c, w = .072 - .030 * math.sin(math.pi * f) ** .8, .0095
        rows.append([o + Vector((w * b, c * a, 0)) for a, b in ((1, 0), (.7, .7), (0, 1), (-.7, .7), (-1, 0), (-.7, -.7), (0, -1), (.7, -.7))])
    car.put("gloss", *outward(*sweep(rows)), angle=50, mirror=True)
    seat = [car.on(TOP, (x + .030 * math.cos(a), -1.832 + .102 * math.sin(a)), .0015) for a in (math.tau * k / 24 for k in range(24))]
    car.put("dark", *tube([p for p, n in seat], .0045, 6, closed=True), angle=60, mirror=True)
    foot = car.on(TOP, (x, -1.690), -.004)[0]
    head = Vector((x - .008, -1.925, z - .012))
    car.put("metal", *tube([foot, foot.lerp(head, .55)], .0085, 8), angle=60, mirror=True)
    car.put("accent", *tube([foot.lerp(head, .50), head], .0050, 8), angle=60, mirror=True)
    tip = rounded([(.062, -.010, .020), (.030, .022, .030), (-.150, .040, .020), (-.205, .036, .016), (-.205, -.026, .016), (-.090, -.066, .03), (.020, -.070, .020)], .02, 3)
    m = len(tip)
    v = []
    for dx, k in ((-.0045, .0025), (-.0025, 0), (.0025, 0), (.0045, .0025)):
        for a, b in inset(tip, k) if k else tip:
            curl = .015 * max(0, (-.020 - b) / .05) ** 1.5
            v.append(Vector((half + dx - curl, y + .010 + a, z - .010 + b)))
    f = [[r * m + (i + 1) % m, r * m + i, (r + 1) * m + i, (r + 1) * m + (i + 1) % m] for r in range(3) for i in range(m)]
    car.put("accent", *outward(v, f + [list(range(m)), [3 * m + i for i in range(m)][::-1]]), angle=28, mirror=True)


def dress(car):
    undertray(car, .640, [(-1.300, .096), (-1.560, .110), (-1.730, .160), (-1.850, .260), (-1.925, .390), (-1.950, .490)])
    headlamps(car)
    tail(car)
    blade(car)
    engine(car)
    snorkel(car)
    chin(car)
    wing(car)
    venturi(car, (.10, .235, .37, .505, .640), .470)
    honeycomb(car, FRONT, LOWER, .046, .050)
    parts.slats(car, FRONT, LOWER, (.242,), .060, .012, .010)
    honeycomb(car, NOSE, DUCT, .042, .046, origin=.31)
    parts.louvres(car, NOSE, DUCT, 3, 5, .042, .009, .012, tilt=14)
    parts.louvres(car, HOOD, OUTLET, 3, -14, .046, .007, .012, tilt=28)
    honeycomb(car, SIDE, INTAKE, .050, .092)
    parts.louvres(car, SIDE, INTAKE, 3, 57, .062, .012, .030, tilt=20)
    parts.louvres(car, SIDE, INTAKE, 3, 57, .004, .006, .0285, "metal", tilt=20)
    parts.louvres(car, DECK, LOUVRE, 5, 6, .036, .007, .004, tilt=35)
    parts.louvres(car, SIDE, GILL, 4, 6, .036, .007, .006, tilt=32)
    honeycomb(car, REAR, PANEL, .050, .052, holes=[(.078, .490, .058)])
    parts.skirt(car, .070, .020, .014, kick=.8, edge="accent")
    parts.exhaust(car, .076, .490, .054, "round", stick=.018)
    parts.plate(car, .669, (.32, .080), .030)
    parts.badge(car, FRONT, (0, .432), .026, "prow")
    parts.stop(car, REAR, [(.02 * i, .806) for i in range(9)], .008)
    parts.mirror(car, .660, .800, .170, .100, (.205, .130, .100), "blade", .045, look="paint")
    parts.wipers(car, spans=((-.38, .40),), gap=.036)
    parts.cabin(car, (.31, .24), wheel_x=-.31, dash=.76, insert="accent", floor=.130, drop=.05)
    bulkhead(car)
    finish(car, {"dark": 75, "gloss": 32, "accent": 25, "metal": 25})


def centrelock(w, nut="accent"):
    d = w.dish
    w.ring("spokes", [(d - .040, .074), (d - .008, .070), (d, .060), (d + .001, .044), (d - .002, .040)], 32, 30)
    v, f = lathe([(d - .006, .0385), (d + .014, .0385), (d + .018, .0345), (d + .018, .0265), (d + .015, .0250)], 6)
    w.put(nut, v, [k[::-1] for k in f], 25)
    w.ring("machined", [(d + .015, .0250), (d + .016, .0205), (d + .006, .0190), (d + .006, 0)], 24, 30)
    for i in range(6):
        a = math.tau * (i + .5) / 6
        c = Matrix.Translation((0, .054 * math.cos(a), .054 * math.sin(a)))
        v, f = lathe([(d - .002, .0045), (d + .004, .0042), (d + .004, 0)], 8, matrix=c)
        w.put("machined", v, [k[::-1] for k in f], 25)


def scythe(w, count=7):
    o = w.outer
    face = lambda f: w.dish + (o - .010 - w.dish) * f ** 1.6
    split = .36
    lean = -w.side
    r0, r1 = .060, w.rim - .0065
    stem = lambda f: .115 * min(1, f / split) + max(0, f - split) * .10
    for bend, wide in ((.40, .024), (-.17, .017)):
        w.spokes(count, [(0, .042), (.25, .030), (split, .0235), (.62, wide * .80), (1, wide * 1.30)], face, lambda f: .034 - .008 * f,
                 turn=lambda f: lean * (stem(f) + bend * (max(0, f - split) / (1 - split)) ** 1.25), start=r0, end=r1, bevel=.004, stations=(0, .18, .32, .40, .50, .62, .75, .88, 1))
    centrelock(w)
    w.barrel()
    for shell in w.parts.values():
        weld(shell, 22)


WHEELS = {"design": scythe, "tyre": "cup", "rim": .785, "dish": .046, "width": .240, "caliper": (168, 12), "poke": .008, "rear": {"width": .295, "dish": .074, "poke": .022}}
