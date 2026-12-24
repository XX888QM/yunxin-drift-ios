import math

from mathutils import Vector

import parts
import wheels
from designs.offroad_parts import cabin, clear_liner, flare, shield
from designs.surfacing import glazing
from mesh import block, facing, outward, strip, sweep
from surface import Arch
from trim import FRONT, REAR, SIDE, TOP, Flat, Lens, Radial, clip, full, inset, joined, pane, pocket, polar, rounded, seam, skin, smooth

FRONT_ARCH = Arch((1.46, .37), .404, flare=.012, fade=.085, drop=.10)
REAR_ARCH = Arch((-1.40, .37), .404, flare=.012, fade=.085)
FRONT_F = (0, .21, .41, .50, .67, .82, .92, 1)
REAR_F = (0, .20, .40, .55, .70, .82, .915, 1)
DETAIL = .6
LOOKS = {"caliper": dict(color=(.02, .20, .62)), "face": dict(color=(.50, .51, .53), roughness=.22), "rim": dict(color=(.022, .023, .026), metallic=.6, roughness=.24)}
AT = (1.86, 1.46, .95, .45, 0, -.50, -1.0, -1.40, -1.80)


def row(xs, zs):
    return list(zip(AT, xs, zs))


BODY = {
    "stations": [1.90, 1.73, 1.56, 1.39, 1.22, 1.05, .83, .60, .37, .13, -.11, -.35, -.59, -.83, -1.07, -1.31, -1.55, -1.80, -2.05],
    "cabin": (.83, -2.05),
    "arches": [FRONT_ARCH, REAR_ARCH],
    "side": [
        row((.868, .900, .892, .880, .875, .886, .924, .950, .922), (.962, 1.006, 1.028, 1.034, 1.040, 1.058, 1.096, 1.122, 1.136)),
        row((.893, .927, .914, .900, .895, .908, .952, .982, .950), (.932, .974, .996, 1.002, 1.008, 1.026, 1.062, 1.088, 1.102)),
        row((.916, .952, .937, .922, .917, .932, .984, 1.014, .980), (.872, .900, .906, .910, .916, .932, .962, .984, .996)),
        row((.918, .951, .924, .906, .901, .915, .970, 1.012, .978), (.800, .826, .820, .816, .820, .838, .876, .900, .908)),
        row((.918, .948, .908, .888, .882, .897, .954, 1.008, .978), (.650, .700, .660, .648, .650, .672, .734, .764, .770)),
        row((.918, .945, .892, .865, .859, .876, .930, 1.002, .974), (.520, .549, .512, .495, .500, .524, .582, .612, .634)),
        row((.916, .941, .916, .908, .906, .917, .950, .992, .968), (.420, .424, .396, .404, .418, .436, .464, .488, .540)),
        row((.910, .934, .914, .906, .902, .910, .940, .980, .958), (.340, .338, .322, .322, .324, .328, .338, .354, .402)),
        row((.890, .911, .895, .886, .882, .890, .918, .954, .930), (.286, .282, .276, .275, .275, .276, .282, .296, .332)),
        row((.830, .850, .838, .828, .824, .830, .852, .880, .860), (.274, .270, .264, .263, .263, .264, .270, .284, .320)),
    ],
    "nose": {"columns": FRONT_F, "bow": (2.5, 1.7), "rows": [
        (2.130, .934, .950, .815, 1.952), (2.206, .900, .918, .846, 1.962), (2.240, .860, .872, .866, 1.966), (2.262, .790, .800, .876, 1.966), (2.292, .660, .666, .884, 1.964),
        (2.312, .530, .534, .888, 1.962), (2.318, .436, .438, .888, 1.960), (2.306, .350, .350, .880, 1.956), (2.274, .284, .286, .856, 1.948), (2.196, .270, .272, .796, 1.930)]},
    "tail": {"columns": REAR_F, "bow": (2.8, 1.8), "rows": [
        (-2.262, 1.196, 1.146, .820, -2.112), (-2.276, 1.170, 1.120, .846, -2.116), (-2.206, 1.094, 1.056, .872, -2.094), (-2.208, .986, .960, .884, -2.096), (-2.268, .902, .878, .896, -2.112),
        (-2.262, .790, .765, .898, -2.110), (-2.292, .694, .662, .896, -2.118), (-2.268, .492, .474, .886, -2.108), (-2.206, .352, .348, .862, -2.088), (-2.130, .338, .334, .804, -2.078)]},
    "top": [
        {"hood": [(1.95, 0, .992), (1.65, 0, 1.032), (1.35, 0, 1.060), (1.05, 0, 1.080)], "deck": [(-2.14, 0, 1.196)]},
        {"hood": [(1.95, .185, .991), (1.65, .200, 1.031), (1.35, .216, 1.059), (1.05, .232, 1.079)], "deck": [(-2.14, .165, 1.196)]},
        {"hood": [(1.95, .356, .987), (1.65, .386, 1.027), (1.35, .416, 1.055), (1.02, .448, 1.077)], "deck": [(-2.135, .33, 1.194)]},
        {"hood": [(1.95, .420, .972), (1.65, .452, 1.012), (1.35, .484, 1.040), (.99, .520, 1.063)], "deck": [(-2.125, .45, 1.191)]},
        {"hood": [(1.95, .560, .966), (1.65, .584, 1.005), (1.35, .608, 1.034), (.92, .640, 1.059)], "deck": [(-2.11, .56, 1.187)]},
        [(1.92, .688, .964), (1.60, .712, 1.006), (1.25, .732, 1.036), (.83, .750, 1.054), (.40, .764, 1.062), (-.10, .770, 1.070), (-.60, .765, 1.087), (-1.10, .740, 1.116), (-1.55, .698, 1.148), (-2.05, .632, 1.178)],
        [(1.92, .790, .960), (1.60, .822, 1.002), (1.42, .834, 1.016), (.92, .835, 1.041), (.45, .826, 1.046), (0, .821, 1.052), (-.50, .828, 1.070), (-1.0, .850, 1.106), (-1.40, .860, 1.138), (-2.05, .782, 1.158)],
    ],
    "cowl": (1.00, .83, 2.0),
    "deck": (-2.150, -2.05, 2.2),
    "roof": {"rail": [(.235, .598, 1.520), (-.16, .636, 1.582), (-.57, .638, 1.574), (-.98, .620, 1.526), (-1.37, .590, 1.448)],
             "spine": [(.345, 1.568), (-.07, 1.633), (-.49, 1.637), (-.93, 1.592), (-1.38, 1.506)], "arc": 2.3, "bow": 2.2},
    "glass": {"front": (.05, .34, .68, .93), "rear": (.06, .35, .70, .94), "front_bulge": .014, "rear_bulge": .011, "side_bulge": .012, "rear_out": (0, -.35, .92)},
    "creases": [
        ("nose", 1, [(0, 2.4), (.6, 2.2), (.9, 1.0), (1, 0)]),
        ("nose", 3, [(0, 0), (1, 0)]),
        ("tail", 0, [(0, 2.6), (.85, 2.4), (1, 1.0)]), ("tail", 1, 2.4), ("tail", 4, [(0, 2.2), (.7, 2.2), (1, 1.2)]), ("tail", 6, 2.2),
        ("side", 2, [(-2.1, 2.2), (-.9, 2.4), (.9, 2.4), (1.6, 2.0), (1.95, .8)]),
        ("side", 6, [(-2.0, 1.8), (.9, 2.4), (1.0, 0)]),
        ("top", 2, [(2.1, 2.2), (1.05, 2.2), (.95, 0)]),
        ("top", 3, [(2.1, 1.0), (1.05, 1.0), (.95, 0)]),
        ("side", 8, .8),
    ],
}

DECK = Flat(0, 1, 2, 1.13, 1.45)
HOOD = Flat(0, 1, 2, .87, 1.25)
NOSE = Radial(.30, 1.45, 1, .42, 1.0, .24, .96)
TAIL = Radial(.30, -1.42, -1, .42, 1.0, .27, 1.13)

HEAD = Lens(NOSE, smooth(polar([(11, .834), (28, .837), (44, .848), (58, .868), (71, .894)])), smooth(polar([(11, .880), (28, .886), (44, .900), (58, .916), (73, .928)])), .007)
MAIN = Lens(NOSE, polar([(29.0, .628), (43, .636), (55.0, .652)]), polar([(28.0, .744), (43, .756), (56.6, .774)]), .010)
MASK = joined([polar([(14, .742), (26.5, .762), (43, .774), (59.6, .794)]), polar([(59.6, .794), (57.0, .634)]), polar([(57.0, .634), (43, .617), (28, .609), (14, .650)])], (.016, .016, .012))
DUCT = joined([polar([(35.0, .560), (54.5, .580)]), polar([(54.5, .580), (49.0, .372)]), polar([(49.0, .372), (39.5, .362)]), polar([(39.5, .362), (35.0, .560)])], (.014, .014, .012, .014))
LINK = polar([(16, .462), (40, .468), (40, .428), (16, .424)])
MOUTH = full(joined([[(0, .806), (.30, .805), (.505, .800)], [(.505, .800), (.572, .704)], [(.572, .704), (.500, .588)], [(.500, .588), (.25, .582), (0, .581)]], (.022, .020, .024), False))
LOWER = full(joined([[(0, .472), (.36, .470), (.575, .462)], [(.575, .462), (.600, .400)], [(.600, .400), (.520, .346)], [(.520, .346), (.25, .340), (0, .339)]], (.018, .016, .020), False))
BAND = rounded(full([(0, .880), (.500, .882), (.500, .835), (0, .834)]), .004, 3)
REARLIGHT = Lens(TAIL, smooth(polar([(-27, .988), (0, .988), (18, .980), (34, .950), (50, .926), (64, .926), (69, .934)])),
                 smooth(polar([(-27, 1.050), (0, 1.050), (18, 1.051), (34, 1.049), (50, 1.042), (64, 1.032), (71.5, 1.022)])), .009)
SLASH = polar([(21, .93), (31, 1.07)])
POD, STRIP = (clip([tuple(q) for q in REARLIGHT.outline()], *line) for line in (SLASH[::-1], SLASH))
LIP = [(-.0015, -.027), (-.0015, .0035), (.0025, .0085), (.0220, .0090), (.0275, .0060), (.0290, -.003)]
GLASS_BASE = smooth([(0, .950), (.25, .930), (.47, .880), (.648, .805)], 6)
SCREEN = full(joined([GLASS_BASE, smooth([(.648, .805), (.600, .500), (.548, .240)], 5), smooth([(.548, .240), (.32, .292), (0, .312)], 6)], (.022, .030), False))
SIDEGLASS = joined([smooth([(.690, 1.086), (.520, 1.228), (.340, 1.372), (.190, 1.482), (.03, 1.532), (-.16, 1.553), (-.57, 1.545), (-.98, 1.497), (-1.30, 1.424), (-1.58, 1.326), (-1.815, 1.216)], 7),
                    smooth([(-1.815, 1.216), (-1.775, 1.182)], 2), smooth([(-1.775, 1.182), (-1.20, 1.142), (-.60, 1.108), (.05, 1.090), (.690, 1.086)], 6)], (.030, .010, .012))
HATCH = full(joined([smooth([(0, -1.462), (.25, -1.460), (.500, -1.448)], 6), smooth([(.500, -1.448), (.540, -1.75), (.566, -2.015)], 5), smooth([(.566, -2.015), (.30, -2.078), (0, -2.092)], 6)], (.045, .045), False))
ROOF = full(joined([[(0, .350), (.552, .262)], smooth([(.552, .262), (.578, -.16), (.580, -.57), (.562, -.98), (.534, -1.35)], 5), [(.534, -1.35), (0, -1.378)]], (.01, .02), False))
GILL = rounded([(1.000, .782, .010), (.946, .792, .010), (.884, .490, .012), (.934, .482, .012)], .01, 4)
HOODVENT = rounded([(.470, 1.420, .012), (.560, 1.440, .012), (.585, 1.100, .012), (.512, 1.085, .012)], .012, 4)
DIFFUSER = rounded(full([(0, .618), (.330, .618, .03), (.430, .604, .04), (.735, .604, .03), (.800, .540, .03), (.785, .455, .02), (0, .432)]), .02, 5)
PLATE = rounded(full([(0, .868), (.270, .868, .016), (.252, .748, .016), (0, .748)]), .016, 5)


def cuts():
    front_door = rounded([(.668, 1.100), (.678, 1.000, .06), (.722, .880, .12), (.735, .60, .3), (.690, .352, .08), (-.300, .356, .001), (-.372, .356), (-.385, 1.110)], .1, 6, closed=False)
    rear_door = rounded([(-.372, .420), (-.372, .356, .001), (-.820, .358, .12), (-.950, .500, .25), (-1.040, .780, .2), (-1.110, 1.150)], .1, 6, closed=False)
    bonnet = smooth([(.640, 2.160), (.700, 1.980), (.730, 1.720), (.742, 1.420), (.738, 1.120), (.712, .950), (.630, .858)], 6)
    gate = smooth([(.706, 1.140), (.704, 1.000), (.690, .900), (.650, .780), (.575, .724), (.420, .708), (.20, .704), (-.05, .703)], 6)
    lid = smooth([(.548, -2.000), (.652, -2.066), (.698, -2.126), (.706, -2.190), (.706, -2.330)], 6)
    cowl = full([(x, y + .046) for x, y in GLASS_BASE] + GLASS_BASE[::-1])
    return [
        pocket("lamp", NOSE, HEAD.outline(), .034, "optics", "optics", cover=True),
        pocket("band", FRONT, BAND, .012, "gloss", "gloss"),
        pocket("main", NOSE, MAIN.outline(), .050, "optics", "optics", cover=True),
        pocket("mouth", FRONT, MOUTH, .090, "dark", "dark", rim=("gloss", .010)),
        skin("mask", NOSE, MASK, "gloss", .0015),
        pocket("duct", NOSE, DUCT, .075, "dark", "dark", rim=("gloss", .010)),
        pocket("lower", FRONT, LOWER, .090, "dark", "dark", rim=("gloss", .008)),
        skin("link", NOSE, LINK, "gloss", .0015),
        pocket("tail_pod", TAIL, POD, .034, "gloss", "gloss", joins=("tail",)),
        pocket("tail", TAIL, STRIP, .034, "gloss", "gloss", joins=("tail_pod",)),
        pocket("diffuser", REAR, DIFFUSER, .085, "dark", "dark"),
        pocket("plate", REAR, PLATE, .022, "gloss", "gloss"),
        pocket("gill", SIDE, GILL, .045, "gloss", "dark"),
        pocket("hoodvent", TOP, HOODVENT, .030, "gloss", "dark"),
        glazing("dlo", SIDE, SIDEGLASS, .013, pillars=[((-.360, 1.0), (-.420, 1.6)), ((-1.095, 1.0), (-1.160, 1.6))], split=.050),
        pane("screen", TOP, SCREEN, .026),
        pane("hatch", TOP, HATCH, .020),
        pocket("cowl", TOP, cowl, .010, "dark", "dark"),
        skin("canopy", DECK_ROOF, ROOF, "gloss"),
        pocket("grip_front", SIDE, rounded([(-.172, .884), (-.172, .850), (-.380, .862), (-.380, .896)], .016, 5), .014, "dark", "dark"),
        pocket("grip_rear", SIDE, rounded([(-.810, .906), (-.810, .872), (-1.018, .885), (-1.018, .919)], .016, 5), .014, "dark", "dark"),
        seam("front_door", SIDE, front_door),
        seam("rear_door", SIDE, rear_door),
        skin("sill", SIDE, [(1.25, .20), (1.25, .352), (-1.15, .364), (-1.15, .20)], "gloss", .003),
        skin("chin", FRONT, rounded(full([(0, .322), (.500, .328), (.440, .20), (0, .20)]), .012, 3), "metal", .004),
        skin("guard", REAR, rounded(full([(0, .446), (.480, .446), (.420, .20), (0, .20)]), .012, 3), "metal", .006),
        skin("apron", REAR, full([(0, .444), (1.05, .444), (1.05, .20), (0, .20)]), "gloss", .003),
        seam("fuel", SIDE, [(-1.400 + .060 * math.cos(math.tau * k / 40), .880 + .060 * math.sin(math.tau * k / 40)) for k in range(40)], .0042, True, side=1),
        seam("bonnet", HOOD, bonnet),
        seam("bumper", SIDE, [(1.700, .915), (1.655, .700)]),
        seam("gate", REAR, gate),
        seam("lid", DECK, lid),
        seam("bumper_rear", SIDE, [(-1.720, .990), (-1.640, .660)]),
    ]


DECK_ROOF = Flat(0, 1, 2, 1.30, 2.0)


def cube(car, u, v, w, h, sink):
    p, n = car.on(MAIN.frame, MAIN.at(u, v))
    aim = Vector((n.x * .55, max(.5, n.y), n.z * .1)).normalized()
    m = facing(p - n * sink, aim)

    def ring(k, d, x0=-1.0, x1=1.0):
        return [m @ Vector((x * (w / 2 - k), y * (h / 2 - k), d)) for x, y in ((x0, -1), (x1, -1), (x1, 1), (x0, 1))]

    def funnel(look, rings, angle=20, cap=False):
        v = [q for r in rings for q in r]
        f = [[4 * i + k, 4 * i + (k + 1) % 4, 4 * i + 4 + (k + 1) % 4, 4 * i + 4 + k] for i in range(len(rings) - 1) for k in range(4)]
        car.put(look, v, f + ([[4 * len(rings) - 4 + k for k in range(4)]] if cap else []), angle, mirror=True)

    funnel("metal", [ring(-.0005, -.030), ring(0, .0015), ring(.0022, .0024), ring(.0036, .0010), ring(.0115, -.013)])
    funnel("lamp", [ring(.0110, -.013, -1, -.06), ring(.0125, -.0085, -1, -.09)], 60, True)
    funnel("lamp", [ring(.0110, -.013, .06, 1), ring(.0125, -.0085, .09, 1)], 60, True)


def lamps(car):
    parts.light(car, HEAD, HEAD.rail(.010, .985, .0105, "lower", 20), lambda f: .0155 * (.70 + .30 * min(1, f * 3)), look="lamp", raw=True)
    parts.light(car, HEAD, HEAD.rail(.42, .975, .0095, "upper", 10), .0060, sink=.012, look="metal", raw=True)
    cube(car, .28, .57, .086, .064, .012)
    cube(car, .72, .57, .086, .064, .024)
    parts.light(car, MAIN, MAIN.rail(.03, .97, .0105, "lower", 8), .0055, sink=.008, look="lamp", raw=True)
    for k in range(4):
        start, end, drop, sink = .405 - .024 * k, .985 - .006 * k, .0140 + .0225 * k, .0040 + .0055 * k
        rail = REARLIGHT.rail(0 if k == 0 else start, end, drop, "upper", 24 if k == 0 else 11)
        parts.light(car, REARLIGHT, rail, .0165, sink, .024, look="ruby", raw=True, crown=0)
        parts.light(car, REARLIGHT, rail, .0110, sink - .0016, .004, look="tail", raw=True)
    parts.badge(car, REAR, (0, 1.0045), .026, "letters", lift=-.030)
    parts.badge(car, FRONT, (0, .857), .029, "letters", lift=-.0112)


def spoiler(car):
    rows, tips = [], []
    half, long, steps = .572, .240, (0, .10, .28, .52, .76, .95, 1.0)
    for i in range(33):
        u = i / 16 - 1
        x, a = half * u, abs(u)
        p, q = (car.on(TOP, (x, y))[0] for y in (-1.290, -1.340))
        fall = (p.z - q.z) / .050
        reach = long * (1 - .30 * max(0, a - .55) ** 2 / .2025)
        settle = min(1, max(0, (a - .74) / .24)) ** 2
        line, low = [], []
        for f in steps:
            d = reach * f
            skin = car.on(TOP, (x, q.y - d))[0].z
            z = q.z - fall * d + .62 * fall * d * d / reach + .010 * min(1, f * 6) - .004 * (1 - f)
            z += (skin + .008 * math.sin(math.pi * f) + .002 - .008 * (1 - f) - z) * settle
            thick = .004 + .016 * math.sin(math.pi * min(1, .12 + f * .80)) ** .8
            line.append((q.y - d, z))
            low.append((q.y - d + .002, z - thick))
        rows.append([Vector((x, y, z)) for y, z in line + low[::-1]])
        if a < .60:
            tips.append((Vector((x, line[-1][0] + .0006, line[-1][1] - .0045)), Vector((0, -1, 0))))
    car.put("gloss", *outward(*sweep(rows)), angle=40)
    car.put("stop", *strip(tips, .0070, .006, .0012), angle=50)


def dress(car):
    clear_liner(car, lambda p: abs(p.x) > .505 and p.y < -1.745 and p.z < .350)
    lamps(car)
    parts.grille(car, FRONT, inset(MOUTH, .011), "hex", .058, sink=.046, width=.0066)
    parts.slats(car, FRONT, inset(MOUTH, .010), [.634, .754], .050, .014, .006, "gloss")
    parts.slats(car, FRONT, inset(MOUTH, .004), [.694], .060, .036, -.0015, "gloss")
    parts.grille(car, FRONT, inset(LOWER, .009), "hex", .058, sink=.050, width=.0066)
    parts.slats(car, FRONT, inset(LOWER, .008), [.404], .050, .014, .006, "gloss")
    parts.grille(car, NOSE, inset(DUCT, .010), "hex", .046, sink=.055, width=.0056)
    parts.fin(car, NOSE, polar([(44.4, .572), (44.4, .47), (44.2, .362)]), .062, .018, .001, "gloss")
    parts.fin(car, SIDE, smooth([(.978, .778), (.946, .63), (.912, .494)], 4), .036, .012, .003, "paint")
    parts.louvres(car, TOP, HOODVENT, 7, 0, .034, .006, .003, tilt=34)
    parts.splitter(car, .224, .024, .018)
    parts.skirt(car, .222, .018, .018, kick=.4)
    for x in (0, .120, .240, .360):
        y, z = car.on(REAR, (x, .420))[0].y, .395
        v, f = block((.011, .125, .130), (x, y + .050, z + .060), bevel=.004)
        car.put("gloss", v, f, 30, mirror=x > 0)
    parts.exhaust(car, .619, .520, .044, stick=.024, count=2, gap=.020)
    parts.plate(car, .806, (.44, .098), .010)
    spoiler(car)
    parts.mirror(car, .505, 1.062, out=.185, lift=.080, size=(.205, .130, .132))
    parts.handle(car, -.180, .8675, .192, .021, .0045, slope=.0112)
    parts.handle(car, -.818, .8895, .192, .021, .0045, slope=.0120)
    parts.wipers(car)
    parts.fin_antenna(car, -1.10)
    cabin(car, (.37, -.10), -.86)
    for a in car.arches:
        flare(car, a, LIP, "paint", steps=52)


def low_tyre(w):
    h, r, rim = w.half, w.radius, w.rim
    s, g = r - rim, .0065
    tread = []
    for u in (-.45, 0, .45):
        tread += [(h * u - .0065, r), (h * u, r - g), (h * u + .0065, r)]
    w.ring("tyre", [(-h * .84, rim - .004), (-h, rim + s * .5), (-h * .93, r - s * .2), (-h * .82, r - .0015)] + tread + [
        (h * .82, r - .0012), (h * .91, r - s * .12), (h * .972, r - s * .34), (h, r - s * .56), (h * 1.003, rim + s * .36), (h * .992, rim + s * .33), (h * .990, rim + s * .20), (h * .95, rim + .007), (h * .84, rim - .006)], 48, 50)
    v, f = [], []
    for i in range(36):
        a = math.tau * i / 36
        b = len(v)
        for da, u, lift in ((0, .60, 0), (.032, .60, 0), (.047, .80, -.0010), (.053, .895, -.0080), (.040, .895, -.0080), (.024, .80, -.0010)):
            v.append((h * u, (r + lift) * math.cos(a + da), (r + lift) * math.sin(a + da)))
        f += [[b, b + 1, b + 2, b + 5], [b + 5, b + 2, b + 3, b + 4]]
    w.put("detail", v, f, 20)


wheels.TYRES["low"] = low_tyre


def fork(w):
    o = w.outer
    face = lambda f: w.dish + (o - .012 - w.dish) * f ** 1.7
    split = .42
    end = w.rim - .0065
    knee = .058 + (end - .058) * split
    w.spokes(5, [(0, .062), (.5, .046), (1, .054)], lambda f: face(f * split), lambda f: .036, end=knee + .010, bevel=.006, groove=.0045, stations=(0, .25, .5, .75, 1.0))
    for s in (1, -1):
        w.spokes(5, [(0, .029), (.5, .023), (.85, .025), (1, .036)], lambda f: face(split + (1 - split) * f), lambda f: .034 - .008 * f, turn=lambda f: s * (.085 + .235 * f ** .95), start=knee - .004, bevel=.0045,
                 stations=(0, .15, .35, .55, .75, .9, 1.0))
    w.spokes(5, [(0, .018), (1, .013)], lambda f: w.dish - .008 + (o - .030 - w.dish) * f ** 2, .018, phase=math.pi / 5, bevel=.003, top="spokes", stations=(0, .3, .6, .85, 1.0))
    w.centre(size=.066)
    w.barrel(lip="rim")
    shield(w, -.62)


WHEELS = {"design": fork, "looks": {"rim": "face"}, "tyre": "low", "rim": .800, "dish": .050, "width": .255, "rotor": .76, "rear": {"width": .295, "dish": .066}}
