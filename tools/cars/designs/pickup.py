import math

from mathutils import Matrix, Vector

import parts
from designs.offroad_parts import Spot, Swap, bar, boss, cabin, chassis, clear_liner, flare, guard, pin, rear_spare, rod, shackle, shield, studs, tailpipe, text
from designs.surfacing import glazing
from mesh import block, facing, lathe, outward, strip, sweep, tube
from surface import Arch
from trim import FRONT, REAR, SIDE, TOP, Flat, Lens, Radial, dense, full, inset, pocket, polar, rounded, seam, skin, smooth

FRONT_ARCH = Arch((1.50, .37), .466, power=2.0, flare=0, lip=.026)
REAR_ARCH = Arch((-1.44, .37), .466, power=2.0, flare=0, lip=.026)
LOOKS = {"clad": dict(color=(.026, .027, .029), roughness=.58), "caliper": dict(color=(.75, .02, .02)), "rim": dict(color=(.30, .185, .085), metallic=.9, roughness=.34),
         "face": dict(color=(.050, .051, .055), metallic=.7, roughness=.30)}
DETAIL = .6
FRONT_F = (0, .23, .43, .52, .68, .84, .94, 1)
REAR_F = (0, .23, .44, .57, .73, .86, .945, 1)
AT = (2.02, 1.80, 1.50, 1.10, .85, .55, 0, -.55, -.78, -1.02, -1.44, -1.84, -2.14)
LIFT = (1, .86, .30, 0, 0, 0, 0, 0, 0, 0, .30, .90, 1)


def row(xs, zs):
    return list(zip(AT, xs, zs if isinstance(zs, tuple) else (zs,) * len(AT)))


def keel(xs, high, low):
    return [(y, x, low + (high - low) * k) for y, x, k in zip(AT, xs, LIFT)]


def edit(part, i, j, p):
    x, y, z = p
    if part == "top" and i == 0 and j <= 2:
        z += .036
    if part == "nose" and i == 1 and j <= 2:
        z += .026
    return x, y, z


SHOULDER = (1.078, 1.092, 1.106, 1.118, 1.126, 1.133, 1.138, 1.142, 1.145, 1.150, 1.158, 1.164, 1.166)
BODY = {
    "stations": [2.02, 1.84, 1.66, 1.48, 1.30, 1.12, .86, .64, .40, .14, -.12, -.36, -.58, -.80, -1.02, -1.24, -1.44, -1.64, -1.84, -2.02, -2.17],
    "cabin": (.86, -.80),
    "arches": [FRONT_ARCH, REAR_ARCH],
    "fairing": .002,
    "edit": edit,
    "side": [
        row((.900, .905, .906, .902, .897, .894, .892, .894, .897, .902, .907, .907, .902), SHOULDER),
        row((.926, .931, .932, .928, .923, .920, .918, .920, .923, .928, .933, .933, .928), tuple(z - .030 for z in SHOULDER)),
        row((.944, .949, .950, .946, .934, .921, .920, .921, .934, .948, .952, .951, .946), (.990, .996, 1.000, 1.002, 1.004, 1.007, 1.010, 1.012, 1.013, 1.015, 1.018, 1.020, 1.022)),
        row((.966, .982, .988, .984, .944, .909, .908, .909, .944, .985, .990, .985, .966), (.944, .948, .950, .950, .944, .936, .932, .936, .946, .955, .958, .958, .957)),
        keel((.968, .984, .990, .985, .932, .894, .892, .894, .934, .986, .992, .987, .968), .862, .780),
        keel((.964, .980, .986, .978, .926, .892, .890, .892, .928, .980, .988, .983, .964), .762, .606),
        keel((.958, .974, .980, .970, .924, .908, .907, .908, .926, .972, .982, .977, .960), .690, .534),
        keel((.940, .956, .962, .952, .914, .899, .896, .899, .916, .954, .964, .959, .942), .646, .458),
        keel((.870, .888, .896, .886, .852, .837, .834, .837, .854, .888, .898, .891, .872), .634, .446),
    ],
    "nose": {"columns": FRONT_F, "bow": (4.5, 2.6), "rows": [
        (2.205, 1.060, 1.044, .870, 2.104), (2.252, 1.030, 1.014, .900, 2.120), (2.272, .982, .974, .922, 2.126), (2.280, .936, .930, .940, 2.126), (2.284, .858, .856, .944, 2.126),
        (2.282, .764, .760, .942, 2.124), (2.266, .694, .690, .930, 2.118), (2.230, .650, .646, .904, 2.102), (2.156, .638, .634, .828, 2.072)]},
    "tail": {"columns": REAR_F, "bow": (6.0, 3.0), "rows": [
        (-2.315, 1.176, 1.168, .864, -2.252), (-2.340, 1.148, 1.138, .896, -2.266), (-2.346, 1.036, 1.030, .922, -2.272), (-2.348, .964, .960, .940, -2.272), (-2.348, .864, .862, .944, -2.272),
        (-2.346, .766, .764, .942, -2.272), (-2.338, .696, .692, .930, -2.268), (-2.312, .650, .646, .904, -2.254), (-2.248, .638, .634, .828, -2.226)]},
    "top": [
        {"hood": [(1.98, 0, 1.096), (1.40, 0, 1.140), (1.14, 0, 1.152), (.93, 0, 1.142)], "deck": [(-.92, 0, 1.154), (-1.50, 0, 1.164), (-2.17, 0, 1.173)]},
        {"hood": [(1.98, .200, 1.096), (1.40, .200, 1.140), (1.14, .200, 1.152), (.93, .200, 1.142)], "deck": [(-.92, .20, 1.154), (-1.50, .20, 1.164), (-2.17, .20, 1.173)]},
        {"hood": [(1.98, .382, 1.094), (1.40, .372, 1.138), (1.14, .366, 1.150), (.93, .360, 1.142)], "deck": [(-.92, .39, 1.154), (-1.50, .39, 1.164), (-2.17, .39, 1.173)]},
        {"hood": [(1.98, .430, 1.058), (1.40, .420, 1.099), (1.14, .414, 1.118), (.93, .408, 1.139)], "deck": [(-.92, .50, 1.154), (-1.50, .50, 1.164), (-2.17, .50, 1.173)]},
        {"hood": [(1.98, .590, 1.058), (1.40, .590, 1.097), (1.14, .590, 1.115), (.93, .590, 1.134)], "deck": [(-.92, .64, 1.154), (-1.50, .64, 1.164), (-2.17, .64, 1.173)]},
        [(2.0, .742, 1.066), (1.50, .756, 1.098), (.86, .764, 1.134), (.40, .768, 1.144), (-.30, .768, 1.149), (-.80, .764, 1.153), (-1.50, .780, 1.164), (-2.17, .766, 1.172)],
        [(2.0, .838, 1.074), (1.50, .852, 1.102), (1.0, .844, 1.122), (.50, .838, 1.134), (0, .836, 1.140), (-.50, .838, 1.145), (-1.0, .846, 1.151), (-1.50, .856, 1.163), (-2.17, .840, 1.171)],
    ],
    "cowl": (.915, .86, 3.0),
    "deck": (-.835, -.80, 3.0),
    "roof": {"columns": (0, .28, .54, .76, .93, 1), "arc": 3.0, "bow": 3.0,
             "rail": [(.400, .640, 1.702), (.10, .658, 1.732), (-.20, .660, 1.734), (-.50, .652, 1.720), (-.735, .640, 1.694)],
             "spine": [(.450, 1.742), (.10, 1.774), (-.20, 1.778), (-.50, 1.764), (-.778, 1.736)]},
    "glass": {"front": (.05, .34, .68, .95), "rear": (.05, .34, .68, .95), "front_bulge": .016, "rear_bulge": .003, "side_bulge": .004, "rear_out": (0, -.95, .1)},
    "creases": [("side", 1, 2.2), ("nose", 1, 2.4), ("tail", 1, 2.2), ("side", 0, 1.0),
                ("side", 3, [(2.2, 1.6), (2.0, 2.6), (1.05, 2.6), (.62, 0), (-.62, 0), (-.95, 2.6), (-2.1, 2.6), (-2.3, 1.6)]),
                ("side", 2, [(2.2, .6), (2.0, 1.6), (1.05, 1.6), (.62, 0), (-.62, 0), (-.95, 1.6), (-2.1, 1.6), (-2.3, .6)]),
                ("side", 6, [(1.1, 0), (.9, 2.2), (-.9, 2.2), (-1.1, 0)]),
                ("top", 2, [(2.2, 2.6), (1.1, 2.6), (.90, 0)]), ("top", 3, [(2.2, 2.2), (1.1, 2.2), (.90, 0)]),
                ("roof", 5, 1.8), ("header", 0, 1.4), ("tailgate", 0, 1.8), ("corner", 0, 1.6), ("corner", 1, 2.4), ("side", 7, 1.2), ("nose", 7, 1.2), ("tail", 7, 1.2), ("nose", 3, 1.6), ("tail", 3, 1.6)],
}

SCREEN_FRAME = Flat(0, 2, 1, .20, 1.20)
BACK_FRAME = Flat(0, 2, 1, -.55, -.95)
GAP_FRAME = Flat(1, 2, 0, -.05, 1.30)
CORNER = Radial(.62, 1.90, 1, .20, .62, .60, 1.10)
CORNER.reach = .075
HEAD = Lens(CORNER, polar([(3, .742), (30, .742), (58, .746), (79, .754)]), polar([(3, .986), (30, .986), (58, .984), (73, .980)]), .026)
TAILLIGHT = Lens(REAR, [(.782, .786), (.892, .786)], [(.782, 1.098), (.892, 1.098)], .018)
MASK = rounded(full([(0, .991), (.660, .991, .001), (.660, .737, .001), (0, .737)]), .02, 3)
GRILLE = rounded(full([(0, .978), (.592, .978), (.592, .750), (0, .750)]), .020, 4)
SCREEN = rounded(full([(0, 1.166), (.684, 1.158), (.590, 1.678), (0, 1.714)]), .045, 5)
BACKGLASS = rounded(full([(0, 1.220), (.655, 1.220), (.590, 1.666), (0, 1.694)]), .045, 5)
FRONTGLASS = rounded([(.722, 1.180, .02), (.366, 1.672), (-.004, 1.672), (-.004, 1.180)], .032, 5)
REARGLASS = rounded([(-.108, 1.180), (-.108, 1.672), (-.690, 1.672), (-.724, 1.180)], .032, 5)
VENT = rounded([(1.000, .890), (.945, .700), (.870, .700), (.925, .890)], .014, 4)
EXTRACTOR = rounded([(.048, 1.500), (.318, 1.475), (.306, 1.225), (.048, 1.225)], .022, 4)
BED = rounded(full([(0, -.965), (.700, -.965), (.706, -1.55), (.700, -2.230), (0, -2.230)]), .035, 5)
PRESS = rounded(full([(0, 1.066), (.640, 1.066), (.640, .744), (0, .744)]), .034, 5)
PAIL = rounded(full([(0, 1.130), (.130, 1.130), (.130, 1.084), (0, 1.084)]), .014, 4)


def cuts():
    front_door = rounded([(.390, 1.690), (.754, 1.172, .02), (.754, .680, .06), (.680, .522, .05), (.020, .522, .05), (-.055, .590), (-.055, 1.692)], .05, 5, closed=False)
    rear_door = rounded([(-.055, .590), (-.055, .522, .001), (-.690, .522, .06), (-.752, .610, .06), (-.752, 1.200, .02), (-.720, 1.690)], .05, 5, closed=False)
    cowl = full([(0, .872), (.40, .866), (.735, .815), (.722, .905), (.40, .958), (0, .964)])
    cap = [(.716, -.930), (.838, -.930), (.850, -1.50), (.834, -2.235), (.716, -2.235)]
    return [
        pocket("lamp", CORNER, HEAD.outline(), .062, "optics", "optics", cover=True, rim=("gloss", .008)),
        pocket("grille", FRONT, GRILLE, .085, "dark", "dark"),
        skin("mask", FRONT, MASK, "gloss", .004),
        pocket("tail", REAR, TAILLIGHT.outline(), .024, "gloss", "gloss", rim=("gloss", .006)),
        pocket("latch", REAR, PAIL, .026, "dark", "dark", rim=("clad", .007)),
        pocket("press", REAR, PRESS, .012, "paint", "paint", taper=.010),
        pocket("vent", SIDE, VENT, .035, "gloss", "dark"),
        pocket("extractor", TOP, EXTRACTOR, .045, "gloss", "dark", rim=("gloss", .010)),
        pocket("bed", TOP, BED, .318, "clad", "dark", along=(0, 0, -1), lip=.010),
        pocket("gap", GAP_FRAME, [(-.846, .30), (-.846, 1.40), (-.874, 1.40), (-.874, .30)], .100, "dark", "dark", lip=.016),
        skin("cap", TOP, rounded(cap, .02, 4), "clad", .006),
        skin("sill", SIDE, [(1.20, .30), (1.20, .500), (-1.20, .500), (-1.20, .30)], "clad", .006),
        glazing("dlo", SIDE, FRONTGLASS, .012, look="dark", sink=.011),
        glazing("rearglass", SIDE, REARGLASS, .012, look="dark", sink=.011),
        glazing("screen", SCREEN_FRAME, SCREEN, .026, sink=.006, lift=.001),
        glazing("hatch", BACK_FRAME, BACKGLASS, .018, look="dark", sink=.010),
        pocket("cowl", TOP, cowl, .008, "dark", "dark"),
        seam("front_door", SIDE, front_door, .0060),
        seam("rear_door", SIDE, rear_door, .0060),
        seam("bonnet", Flat(0, 1, 2, .99, 1.33), smooth([(.700, 2.20), (.742, 1.95), (.752, 1.50), (.748, 1.10), (.738, .840)], 5), .0060),
        seam("bonnet_nose", FRONT, [(-.05, 1.022), (.40, 1.022), (.704, 1.022)], .0060),
        seam("tailgate", REAR, rounded([(.742, 1.210), (.742, .720), (.700, .684), (-.05, .684)], .035, 4, closed=False), .0065),
        seam("fuel", SIDE, rounded([(-1.965, 1.022), (-1.965, .920), (-2.105, .920), (-2.105, 1.022)], .022, 4), .0045, True, side=1),
    ]


def lamps(car):
    turn = rounded([HEAD.at(.20, .905), HEAD.at(.940, .905), HEAD.at(.940, .095), HEAD.at(.20, .095)], .034, 6, closed=False)
    car.put("lamp", *strip(car.path(CORNER, dense(turn, .022, False), -.006), .0230, .018, .0018), angle=45, mirror=True)
    for v in (.330, .670):
        parts.projector(car, HEAD, .36, v, .0350, .022, halo=False)
        parts.hoop(car, CORNER, HEAD.at(.36, v), .0400, .0065, .016, "gloss", count=22)
    for v in (.26, .42, .58, .74):
        car.put("metal", *strip(car.path(CORNER, [HEAD.at(.62 + .05 * k, v) for k in range(5)], -.026), .0060, .012, .0008), angle=45, mirror=True)
    for z, spread in ((1.063, .115),):
        for x in (-spread, 0, spread):
            p, n = car.on(FRONT, (x, z))
            m = facing(p, n)
            for size, lift, look in (((.064, .022, .010), .001, "dark"), ((.050, .012, .006), .006, "lamp")):
                v, f = block(size, (0, 0, lift), bevel=.003)
                car.put(look, [m @ q for q in v], f, 30)
    p = TAILLIGHT.at(.5, .5)
    ring = rounded([(p[0] - .020, p[1] + .140), (p[0] + .041, p[1] + .140), (p[0] + .041, p[1] - .140), (p[0] - .020, p[1] - .140)], .016, 6, closed=False)
    car.put("tail", *strip(car.path(REAR, ring, -.006), .0165, .018, .0018), angle=45, mirror=True)
    for v in (.24, .50, .76):
        parts.patch(car, TAILLIGHT, .12, .64, v - .085, v + .085, .012, .010, "ruby", 2, 2)
        parts.patch(car, TAILLIGHT, .20, .60, v - .022, v + .022, .009, .012, "tail", 2, 1, bevel=.0015)


def cell(car, x, z, w, h, deep=.055, wall=.012, look="clad"):
    y = car.on(FRONT, (abs(x), z))[0].y + .004

    def loop(k, a, c):
        return [Vector((x + sx * (w / 2 - k - (c if i else 0)), y - a, z + sz * (h / 2 - k - (0 if i else c)))) for sx, sz, order in ((1, 1, (0, 1)), (-1, 1, (1, 0)), (-1, -1, (0, 1)), (1, -1, (1, 0))) for i in order]

    rings = [loop(0, deep, .009), loop(0, .006, .009), loop(.002, .001, .009), loop(wall - .002, 0, .008), loop(wall, .005, .007), loop(wall + .003, deep, .006)]
    v = [p for r in rings for p in r]
    f = [[r * 8 + i, r * 8 + (i + 1) % 8, (r + 1) * 8 + (i + 1) % 8, (r + 1) * 8 + i] for r in range(5) for i in range(8)]
    n = (v[17] - v[16]).cross(v[24] - v[16])
    if n.y < 0:
        f = [k[::-1] for k in f]
    car.put(look, v, f, 40, mirror=True)


def grille(car):
    for z in (.9475, .7805):
        for i in range(5):
            cell(car, .0585 + .1165 * i, z, .108, .052)
    chain = [(Vector((x, car.on(FRONT, (abs(x), .864))[0].y + .002, .864)), Vector((0, 1, 0))) for x in (-.590, -.40, -.20, 0, .20, .40, .590)]
    car.put("gloss", *strip(chain, .108, .060, .004), angle=30)
    y = car.on(FRONT, (0, .864))[0].y + .0062
    car.put("metal", *text("YUNXIN", .108, .004, facing(Vector((0, y, .864)), Vector((0, 1, 0))), 1.55, .0018), angle=30)


def armour(car):
    bar(car, "clad", [(-.430, 2.378, .546, .676, .10), (.430, 2.378, .546, .676, .10)], mirror=False)
    v, f = block((.560, .034, .062), (0, 2.368, .612), bevel=.008)
    car.put("dark", v, f, 30)
    for i in range(6):
        v, f = block((.078, .012, .040), (-.2125 + .085 * i, 2.386, .612), bevel=.005)
        car.put("lamp", v, f, 30)
    guard(car, [(2.324, .570, .400), (2.160, .418, .372), (1.980, .352, .330), (1.690, .318, .290)])
    shackle(car, .372, 2.384, .610, "ruby")
    for path, r in (([(.400, 2.330, .652), (.560, 2.312, .654), (.740, 2.238, .660), (.852, 2.132, .668), (.880, 2.040, .676)], .024),
                    ([(.400, 2.330, .572), (.540, 2.300, .576), (.680, 2.222, .604), (.790, 2.130, .650), (.812, 2.060, .672)], .021)):
        car.put("clad", *tube([Vector(p) for p in smooth(path, 4)], r, 10), angle=60, mirror=True)
    rod(car, (.600, 2.296, .650), (.600, 2.268, .588), .016)
    v, f = block((.012, .110, .118), (.436, 2.318, .612), bevel=.003)
    car.put("clad", v, f, 30, mirror=True)
    bar(car, "clad", [(-.430, -2.412, .558, .678, .10), (.430, -2.412, .558, .678, .10)], -1, mirror=False)
    parts.plate(Spot(car, -2.414), .618, (.40, .096), -.004, text="0816")
    shackle(car, .350, -2.418, .616, "ruby", out=-1)
    for path, r in (([(.400, -2.372, .656), (.600, -2.368, .656), (.800, -2.330, .662), (.880, -2.240, .670), (.890, -2.140, .678)], .024),
                    ([(.400, -2.372, .580), (.580, -2.376, .584), (.740, -2.316, .614), (.812, -2.230, .660), (.822, -2.160, .676)], .021)):
        car.put("clad", *tube([Vector(p) for p in smooth(path, 4)], r, 10), angle=60, mirror=True)
    slider = smooth([(.450, .932, .400), (.760, .925, .396), (.905, .885, .384), (.962, .780, .380), (.966, .10, .380), (.962, -.660, .380), (.905, -.765, .384), (.760, -.805, .396), (.450, -.812, .400)], 5)
    car.put("clad", *tube([Vector(p) for p in slider], .030, 10), angle=60, mirror=True)
    for y in (.44, -.32):
        v, f = block((.200, .060, .020), (.858, y, .410), bevel=.005)
        car.put("clad", v, f, 30, mirror=True)
        v, f = block((.020, .060, .060), (.800, y, .440), bevel=.005)
        car.put("clad", v, f, 30, mirror=True)
    pads = [(Vector((.968, y, .4095)), Vector((0, 0, 1))) for y in (.62, .30, -.02, -.34, -.60)]
    car.put("dark", *strip(pads, .034, .004, .002), angle=40, mirror=True)


def pod(car, x, y, z, r=.066, deep=.046):
    m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.pi / 2, 4, "Z")
    back = [(-deep, 0), (-deep, r * .56)]
    for k in range(3):
        d = -deep + .004 + k * .0110
        w = r * (.62 + .13 * k)
        back += [(d, w - .010), (d + .0035, w), (d + .0070, w - .010)]
    v, f = lathe(back + [(-.010, r * .94), (-.004, r), (.004, r), (.006, r * .95), (.002, r * .88), (-.010, r * .85)], 18, matrix=m)
    car.put("clad", *parts._face(v, f, Vector((0, -1, 0)), 0), angle=72, mirror=True)
    v, f = lathe([(-.010, r * .85), (-.022, r * .55), (-.024, r * .34), (-.012, r * .28), (-.008, 0)], 18, matrix=m)
    car.put("metal", *parts._face(v, f, Vector((0, 1, 0)), 3), angle=50, mirror=True)
    v, f = lathe([(-.003, r * .88), (.003, r * .60), (.005, 0)], 18, matrix=m)
    car.put("cover", *parts._face(v, f, Vector((0, 1, 0)), 1), angle=60, mirror=True)
    side = [Vector((x + s * (r + .010), y - .012, z + d)) for s, d in ((-1, .008), (-1, -r * .70), (-.62, -r - .012), (.62, -r - .012), (1, -r * .70), (1, .008))]
    rows = [[p + Vector((0, a, 0)) + b for a, b in ((-.013, Vector()), (.013, Vector()))] for p in side]
    v = [q for r_ in rows for q in r_]
    f = [[2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2] for i in range(5)]
    thick = [Vector((x, y - .012, z)) + (q - Vector((x, y - .012, z))) * .955 for q in v]
    v2 = v + [Vector((t.x, q.y, t.z)) for q, t in zip(v, thick)]
    n = len(v)
    f2 = f + [[n + k for k in q[::-1]] for q in f] + [[2 * i + s, 2 * i + 2 + s, n + 2 * i + 2 + s, n + 2 * i + s][::1 if s else -1] for i in range(5) for s in (0, 1)]
    car.put("clad", *outward(v2, f2), angle=30, mirror=True)
    for s in (-1, 1):
        pin(car, "metal", Matrix.Translation((x + s * (r + .011), y - .012, z)) @ (Matrix.Identity(4) if s > 0 else Matrix.Rotation(math.pi, 4, "Z")), .009, .007)


def sport_bar(car):
    hoop = smooth([(.772, -1.030, 1.140), (.752, -1.035, 1.360), (.706, -1.045, 1.650), (.640, -1.050, 1.765), (.520, -1.052, 1.802), (.260, -1.054, 1.814), (0, -1.054, 1.816)], 5)
    whole = [Vector((-x, y, z)) for x, y, z in hoop] + [Vector(p) for p in hoop[-2::-1]]
    car.put("clad", *tube(whole, .031, 11), angle=60)
    stay = [Vector(p) for p in smooth([(.690, -1.060, 1.690), (.728, -1.330, 1.510), (.764, -1.740, 1.245), (.772, -1.850, 1.150)], 5)]
    car.put("clad", *tube(stay, .026, 9), angle=60, mirror=True)
    car.put("clad", *tube([Vector((-.735, -1.040, 1.450)), Vector((.735, -1.040, 1.450))], .022, 9), angle=60)
    for x, y in ((.772, -1.030), (.772, -1.850)):
        z = car.on(TOP, (x, y))[0].z
        v, f = block((.100, .130, .014), (x + .004, y, z + .010), bevel=.004)
        car.put("clad", v, f, 30, mirror=True)
        for dy in (-.048, .048):
            pin(car, "metal", Matrix.Translation((x + .036, y + dy, z + .016)) @ Matrix.Rotation(-math.pi / 2, 4, "Y"), .009, .007)
    for x in (.150, .440):
        pod(car, x, -.968, 1.846)
        rod(car, (x, -.985, 1.768), (x, -1.052, 1.790), .013, sides=8)
    lead = smooth([(-.440, -1.018, 1.836), (-.300, -1.030, 1.800), (-.150, -1.018, 1.836), (0, -1.030, 1.802), (.150, -1.018, 1.836), (.300, -1.030, 1.800), (.440, -1.018, 1.836), (.560, -1.072, 1.770), (.690, -1.076, 1.640)], 4)
    car.put("dark", *tube([Vector(p) for p in lead], .0055, 6), angle=60)


LEAN = Matrix.Translation((0, -1.325, 1.142)) @ Matrix.Rotation(math.radians(-24), 4, "X")


def bed(car):
    v, f = block((.230, .900, .100), (.590, -1.440, .892), bevel=.030, segments=2)
    car.put("clad", v, f, 40, mirror=True)
    for i in range(7):
        x = .066 * i
        v, f = block((.030, 1.230, .012), (x, -1.598, .853), bevel=.004)
        car.put("clad", v, f, 30, mirror=x > 0)
    rear_spare(Leaning(Swap(car, {"gloss": "rim", "metal": "clad", "face": "clad"}), LEAN), {**WHEELS, "lugs": 14}, Vector((0, 0, 0)), .322, .112)
    plate = rounded([(-.150, .085), (.150, .085), (0, -.165)], .040, 4)
    v = [LEAN @ Vector((x, -.142 + d, z)) for d in (0, .012) for x, z in plate]
    n = len(plate)
    car.put("clad", *outward(v, [list(range(n)), [n + i for i in range(n)][::-1]] + [[(i + 1) % n, i, n + i, n + (i + 1) % n] for i in range(n)]), angle=30)
    knob = LEAN @ Matrix.Translation((0, -.142, 0)) @ Matrix.Rotation(-math.pi / 2, 4, "Z")
    v, f = lathe([(-.006, .034), (.018, .030), (.026, .020), (.040, .018), (.040, 0)], 14, matrix=knob)
    car.put("clad", *outward(v, f), angle=35)
    v, f = block((.110, .014, .026), (0, -.172, 0), bevel=.005)
    car.put("clad", [LEAN @ p for p in v], f, 30)
    rod(car, LEAN @ Vector((.20, .130, .10)), Vector((.300, -1.040, 1.450)), .017)


class Leaning:
    def __init__(self, car, m):
        self.car, self.m = car, m

    def add(self, look, verts, normals, faces, mirror=False):
        self.car.add(look, [self.m @ Vector(p) for p in verts], [self.m.to_3x3() @ Vector(n) for n in normals], faces, mirror)


def tailgate(car):
    p, n = car.on(REAR, (0, .905))
    car.put("gloss", *text("YUNXIN", .165, .0030, facing(p - n * .0090, Vector((0, -1, 0))), 1.45, .0022), angle=30)
    p, n = car.on(REAR, (0, 1.107))
    v, f = block((.180, .012, .026), (0, p.y + .006, 1.105), bevel=.005)
    car.put("clad", v, f, 30)
    rows = []
    for i in range(23):
        x = -.722 + 1.444 * i / 22
        k = min(1, min(i, 22 - i) / 2 + .15)
        y, z = car.on(REAR, (abs(x), 1.120))[0].y, car.on(TOP, (abs(x), -2.255))[0].z
        rows.append([Vector((x, y + a, z + b * k)) for a, b in ((.100, -.004), (.060, .010), (.010, .019), (-.020, .021), (-.024, .014), (-.010, .001), (.012, -.020))])
    car.put("paint", *outward(*sweep(rows)), angle=35)


FLARE = [(-.010, -.034), (-.010, .015), (-.004, .027), (.010, .0295), (.054, .027), (.068, .019), (.080, .004), (.082, -.005)]
RAILS = [(.400, 2.290, .600), (.400, 2.000, .575), (.420, 1.700, .455), (.420, 1.380, .398), (.420, .900, .390), (.420, -.900, .390), (.420, -1.240, .430), (.420, -1.600, .490), (.400, -1.880, .575), (.400, -2.330, .600)]


def dress(car):
    clear_liner(car, lambda p: abs(p.x) > .475 and p.z < .630 and (p.y > 1.76 or p.y < -1.70))
    lamps(car)
    grille(car)
    armour(car)
    sport_bar(car)
    bed(car)
    tailgate(car)
    chassis(car, 1.50, -1.44, .37, RAILS, twin=True)
    for a in car.arches:
        flare(car, a, FLARE, bolts=0, steps=44)
    parts.louvres(car, SIDE, inset(VENT, .004), 5, -8, .040, .008, .002, look="paint", tilt=35)
    parts.louvres(car, TOP, inset(EXTRACTOR, .012), 5, 0, .058, .010, .004, tilt=32)
    for y in (.150, -.530):
        parts.handle(car, y, 1.018, .170, .030, .024, look="clad")
    boss(car, "clad", SIDE, (.640, 1.072), (.066, .108, .016), .006, segments=2)
    parts.mirror(car, .640, 1.080, .165, .140, (.185, .100, .175), "block", look="paint", under="clad")
    parts.wipers(car, "screen", ((-.58, -.04), (.02, .56)), .040)
    tailpipe(car, .540, -2.220, .490, .036, .50)
    car.put("tail", *strip(car.path(REAR, [(-.120 + .024 * i, 1.1435) for i in range(11)], .0022), .0085, .006, .001), angle=50)
    parts.fin_antenna(car, -.62)
    cabin(car, (.37, .14), -.20)


def trophy(w):
    o = w.outer
    w.dish = o - .058
    face = lambda f: w.dish + .006 * math.sin(math.pi * f) + .022 * f ** 2
    w.spokes(5, [(0, .066), (.45, .058), (.8, .084), (1, .128)], face, .040, end=w.rim - .020, bevel=.010, groove=.009, top="spokes")
    w.ring("spokes", [(o - .018, w.rim - .017), (o - .026, w.rim - .026), (o - .034, w.rim - .050), (o - .050, w.rim - .054)], 56, 30)
    w.ring("rim", [(o - .014, w.rim + .010), (o + .004, w.rim + .010), (o + .008, w.rim + .005), (o + .008, w.rim - .018), (o + .003, w.rim - .022), (o - .018, w.rim - .023)], 72, 30)
    w.ring("spokes", [(o - .026, w.rim - .024), (.02, w.rim - .032), (-w.half * .86, w.rim - .020), (-w.half * .87, w.rim)], 44, 40)
    studs(w, "spokes", 16, w.rim - .0065, o + .0075, .0075, .0055)
    w.centre(bolts=5, size=.070)
    shield(w)


WHEELS = {"design": trophy, "looks": {"rim": "face"}, "tyre": "terrain", "lugs": 16, "rim": .60, "dish": .058, "width": .285, "poke": -.018, "rotor": .66}
