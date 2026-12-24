import math

from mathutils import Matrix, Vector

import parts
from designs import road_parts as road
from designs.hatch import cornered, crowned, flare, shelves, tip, tray
from mesh import facing, lathe, outward, outward_lathe, strip, sweep
from surface import Arch
from trim import FRONT, REAR, SIDE, TOP, Flat, Lens, full, joined, pane, pocket, rounded, seam, skin, smooth

UP = Vector((0, 0, 1))
FRONT_F = (0, .22, .42, .56, .72, .85, .94, 1)
REAR_F = (0, .24, .46, .60, .76, .88, .95, 1)
FRONT_ARCH = Arch((1.385, .340), .379, flare=0, drop=.10)
REAR_ARCH = Arch((-1.365, .340), .378, flare=0)

CREAM = (.56, .535, .465)
LOOKS = {"metal": dict(color=(.60, .61, .64), roughness=.26), "accent": dict(color=CREAM, roughness=.30), "caliper": dict(color=(.42, .02, .03)), "face": dict(color=CREAM, metallic=0, roughness=.28, coat=1.0),
         "rim": dict(color=CREAM, metallic=0, roughness=.36, coat=.6), "chrome": dict(color=(.62, .62, .64), metallic=1.0, roughness=.10)}


def DETAIL(x, y, z):
    return .28 if y > .80 and z > .80 and abs(x) < .72 else .42


HOOD = [(1.70, .866), (1.42, .894), (1.16, .912), (.95, .924)]
CROWN = crowned(HOOD, [(0, 0, 0, 0), (.165, .180, .190, .200), (.315, .340, .358, .375), (.425, .455, .478, .500)], .018)

EYE, IRIS = (.600, .645), .100
FOG, SPOT = (.694, .366), .044
EYE_Y, EYE_YAW = 1.8973, math.radians(16.4)


def flatten(p, n):
    r = math.hypot(p.x - EYE[0], p.z - EYE[1])
    if r > .22 or p.y < 1.70:
        return 0.0
    ease = lambda t: (lambda k: k * k * (3 - 2 * k))(min(1, max(0, t)))
    w = (1 - ease((r - .102) / .100)) * ease((p.z - .522) / .040) * ease((.776 - p.z) / .036)
    return Vector((0, (EYE_Y - (p.x - EYE[0]) * math.tan(EYE_YAW) - p.y) * w, 0))


BODY = {
    "edit": cornered(19, (.026, .014), (.020, .012)),
    "stations": [1.66, 1.50, 1.34, 1.17, 1.00, .82, .62, .42, .20, -.02, -.24, -.46, -.68, -.90, -1.12, -1.34, -1.53, -1.70],
    "cabin": (.82, -1.70),
    "arches": [FRONT_ARCH, REAR_ARCH],
    "fairing": .003,
    "sculpt": [flatten],
    "side": [
        [(1.55, .794, .842), (1.32, .806, .858), (.85, .808, .874), (.30, .804, .884), (-.30, .804, .890), (-.90, .812, .898), (-1.32, .816, .902), (-1.60, .802, .902)],
        [(1.55, .830, .808), (1.32, .842, .824), (.85, .842, .840), (.30, .837, .850), (-.30, .837, .856), (-.90, .848, .864), (-1.32, .853, .868), (-1.60, .838, .868)],
        [(1.55, .856, .748), (1.32, .868, .761), (.85, .864, .771), (.30, .857, .778), (-.30, .857, .783), (-.90, .872, .791), (-1.32, .880, .795), (-1.60, .864, .794)],
        [(1.55, .871, .668), (1.32, .883, .680), (.85, .876, .683), (.30, .867, .686), (-.30, .867, .690), (-.90, .886, .697), (-1.32, .896, .701), (-1.60, .880, .700)],
        [(1.55, .876, .574), (1.32, .888, .584), (.85, .876, .580), (.30, .864, .578), (-.30, .864, .582), (-.90, .886, .592), (-1.32, .900, .598), (-1.60, .884, .594)],
        [(1.55, .876, .470), (1.32, .887, .470), (.85, .872, .460), (.30, .856, .454), (-.30, .856, .458), (-.90, .882, .470), (-1.32, .899, .480), (-1.60, .884, .490)],
        [(1.55, .873, .350), (1.32, .885, .340), (.85, .876, .330), (.30, .866, .328), (-.30, .866, .332), (-.90, .882, .344), (-1.32, .896, .354), (-1.60, .882, .376)],
        [(1.55, .865, .224), (1.32, .877, .218), (.85, .872, .212), (.30, .866, .210), (-.30, .866, .212), (-.90, .876, .218), (-1.32, .886, .226), (-1.60, .872, .250)],
        [(1.55, .847, .171), (1.32, .859, .168), (.85, .856, .165), (.30, .851, .164), (-.30, .851, .165), (-.90, .858, .170), (-1.32, .866, .178), (-1.60, .852, .198)],
        [(1.55, .781, .159), (1.32, .793, .156), (.85, .792, .153), (.30, .788, .152), (-.30, .788, .153), (-.90, .794, .158), (-1.32, .800, .166), (-1.60, .786, .188)],
    ],
    "nose": {"columns": FRONT_F, "bow": (2.4, 2.0), "rows": [
        (1.924, .822, .810, .784, 1.780),
        (1.965, .790, .778, .822, 1.794),
        (1.973, .728, .718, .845, 1.798),
        (1.974, .650, .644, .858, 1.799),
        (1.974, .530, .528, .865, 1.799),
        (1.992, .502, .500, .871, 1.806),
        (1.996, .370, .369, .870, 1.807),
        (1.987, .236, .235, .861, 1.802),
        (1.962, .173, .173, .838, 1.788),
        (1.892, .161, .161, .770, 1.750)]},
    "tail": {"columns": REAR_F, "bow": (2.5, 2.0), "rows": [
        (-1.892, .944, .920, .786, -1.776),
        (-1.926, .906, .882, .822, -1.790),
        (-1.944, .824, .806, .846, -1.796),
        (-1.952, .718, .708, .863, -1.799),
        (-1.958, .560, .555, .871, -1.800),
        (-1.976, .532, .528, .877, -1.806),
        (-1.986, .388, .384, .876, -1.807),
        (-1.976, .264, .260, .866, -1.801),
        (-1.940, .206, .204, .840, -1.788),
        (-1.862, .195, .193, .772, -1.756)]},
    "top": [
        {"hood": CROWN[0], "deck": [(-1.800, 0, .958)]},
        {"hood": CROWN[1], "deck": [(-1.800, .190, .957)]},
        {"hood": CROWN[2], "deck": [(-1.797, .360, .955)]},
        {"hood": CROWN[3], "deck": [(-1.791, .470, .952)]},
        {"hood": [(1.70, .545, .840), (1.42, .575, .866), (1.16, .598, .884), (.90, .620, .902)], "deck": [(-1.776, .590, .945)]},
        [(1.70, .656, .832), (1.40, .690, .858), (1.10, .712, .878), (.82, .736, .898), (.30, .742, .904), (-.40, .744, .912), (-1.0, .742, .920), (-1.40, .732, .926), (-1.70, .705, .929)],
        [(1.70, .736, .824), (1.40, .757, .848), (1.10, .769, .866), (.82, .775, .881), (.30, .777, .892), (-.40, .779, .900), (-1.0, .783, .908), (-1.40, .781, .913), (-1.70, .760, .916)],
    ],
    "cowl": (.925, .82, 2.4),
    "deck": (-1.790, -1.70, 3.0),
    "roof": {"columns": (0, .27, .53, .75, .91, 1), "arc": 2.8, "bow": 2.7,
             "rail": [(.505, .642, 1.372), (.06, .658, 1.408), (-.42, .660, 1.416), (-.95, .652, 1.403), (-1.485, .632, 1.366)],
             "spine": [(.585, 1.418), (.12, 1.456), (-.40, 1.466), (-.97, 1.454), (-1.570, 1.412)]},
    "glass": {"front": (.05, .34, .68, .94), "rear": (.05, .34, .68, .94), "front_bulge": .010, "rear_bulge": .008, "side_bulge": .008, "rear_out": (0, -.9, .3)},
    "creases": [("side", 1, [(1.9, .4), (1.5, 1.8), (1.1, 2.4), (-1.3, 2.4), (-1.9, 1.6)]), ("side", 6, [(1.1, 0), (.85, 1.8), (-.85, 1.8), (-1.1, 0)]),
                ("nose", 5, 2.4), ("nose", 4, 1.0), ("tail", 1, 1.6), ("tail", 5, 2.4), ("tail", 4, 1.0), ("nose", 1, [(0, 1.2), (1, .6)]),
                ("side", 5, [(1.8, 2.0), (1.6, .8), (1.45, 0), (-1.45, 0), (-1.6, .8), (-1.8, 2.0)]),
                ("roof", 5, 1.6), ("tailgate", 0, 1.8), ("header", 0, .8), ("corner", 1, 1.4), ("corner", 0, .8)],
}

DECK = Flat(0, 1, 2, .88, 1.30)
BONNET = Flat(0, 1, 2, .69, 1.10)
ROOF = Flat(0, 1, 2, 1.30, 1.60)
BACK = Flat(0, 2, 1, -1.38, -2.20)


def disc(centre, r, yaw, count=44, start=0.0, end=1.0):
    return [(centre[0] + r * math.cos(yaw) * math.cos(math.tau * (start + (end - start) * i / count)), centre[1] + r * math.sin(math.tau * (start + (end - start) * i / count))) for i in range(count + (end - start < 1))]


FOG_YAW = math.radians(20)
turn = math.asin(.034 / (IRIS + .013)) / math.tau
BAND = rounded(full([(0, EYE[1] + .034)] + disc(EYE, IRIS + .013, EYE_YAW, 8, .5 - turn, .5 + turn) + [(0, EYE[1] - .034)]), .004, 3)
MOUTH = rounded(full([(0, .452), (.520, .452, .050), (.488, .232, .050), (0, .232)]), .05, 6)
GLASS_BASE = smooth([(0, .882), (.25, .873), (.47, .842), (.672, .772)], 6)
SCREEN = full(joined([GLASS_BASE, smooth([(.672, .772), (.632, .64), (.592, .518)], 5), smooth([(.592, .518), (.32, .578), (0, .598)], 6)], (.022, .030), False))
SIDEGLASS = rounded([(.680, .934, .020), (.515, 1.300, .05), (.470, 1.358, .04), (.06, 1.384), (-.42, 1.391), (-.95, 1.379), (-1.440, 1.346, .05), (-1.585, .964, .045)], .05, 6)
HATCH = rounded(full([(0, .992), (.622, .985, .06)] + smooth([(.584, 1.340), (.30, 1.358), (.12, 1.3625), (0, 1.363)], 4)), .05, 6)
TAILLIGHT = Lens(REAR, [(.612, .622), (.780, .622)], [(.612, .812), (.780, .812)], .022)
RECESS = rounded(full([(0, .398), (.250, .398, .05), (.330, .10, .01), (0, .10)]), .03, 5)
PLATE = rounded(full([(0, .690), (.262, .690), (.262, .578), (0, .578)]), .02, 5)
STRIP = rounded(full([(0, .806), (.578, .806), (.578, .738), (0, .738)]), .012, 4)
LOWER = [(0, .486), (.545, .486, .05), (.610, .318, .05), (1.10, .306), (1.10, .05), (0, .05)]
SKIRT = [(0, .430), (.300, .430, .06), (.372, .318, .06), (1.10, .306), (1.10, .05), (0, .05)]


def stripes(name, frame, a, b, width=1.0, near=1.0, far=1.0):
    line = lambda x0, x1: [(x0 * near, a), (x1 * near, a), (x1 * far, b), (x0 * far, b)]
    return [skin(name, frame, line(.078, .196), "accent"), skin(name + "_pin", frame, line(.206, .2115), "accent")]


def cuts():
    door = rounded([(.690, .925), (.700, .840, .06), (.752, .690, .10), (.752, .420, .2), (.690, .300, .02), (-.470, .300, .05), (-.545, .420, .25), (-.545, .940)], .1, 6, closed=False)
    fuel = [(-1.30 + .058 * math.cos(math.tau * i / 28), .846 + .044 * math.sin(math.tau * i / 28)) for i in range(28)]
    cowl = full([(x, y + .036) for x, y in GLASS_BASE] + GLASS_BASE[::-1])
    lead = smooth([(-.05, 1.888), (.20, 1.880), (.40, 1.846), (.56, 1.792), (.655, 1.742)], 5)
    bonnet = joined([lead, smooth([(.655, 1.742), (.690, 1.58), (.716, 1.30), (.731, 1.05), (.728, .80)], 5)], .030, False)
    gate = smooth([(.700, -1.712), (.658, -1.750), (.616, -1.796), (.598, -1.836), (.596, -1.960)], 6)
    roof = full(smooth([(0, .610), (.32, .588), (.625, .510)], 5) + smooth([(.672, .46), (.690, -.42), (.680, -1.05), (.652, -1.500)], 5) + smooth([(.32, -1.565), (0, -1.585)], 5))
    side = [(.812, .912), (.850, .936), (.640, 1.60), (-1.60, 1.60), (-1.90, 1.30), (-1.72, .946), (-1.0, .938), (0, .930), (.70, .920)]
    back = full([(0, .966), (.45, .961), (.66, .949), (.80, .944), (.80, 1.60), (0, 1.60)])
    return [
        pocket("lamp", FRONT, disc(EYE, IRIS, EYE_YAW), .060, "dark", "dark"),
        pocket("band", FRONT, BAND, .040, "gloss", "dark", rim=("metal", .005)),
        pocket("mouth", FRONT, MOUTH, .100, "dark", "dark", lip=.012),
        pocket("fog", FRONT, disc(FOG, SPOT, FOG_YAW, 32), .045, "dark", "dark"),
        pocket("tail", REAR, TAILLIGHT.outline(), .022, "gloss", "gloss", cover=True),
        pocket("strip", REAR, STRIP, .012, "dark", "dark"),
        pocket("recess", REAR, RECESS, .080, "dark", "dark", rim=("metal", .006)),
        pocket("plate", REAR, PLATE, .018, "paint", "paint"),
        pane("dlo", SIDE, SIDEGLASS, .012, pillars=[((-.500, .90), (-.530, 1.45))], split=.040),
        pane("screen", TOP, SCREEN, .024),
        pane("hatch", BACK, HATCH, .018),
        pocket("cowl", TOP, cowl, .010, "dark", "dark"),
        *stripes("roofline", ROOF, .75, -1.75),
        skin("roof", ROOF, roof, "gloss"),
        skin("pillar", SIDE, side, "gloss"),
        skin("brow", BACK, back, "gloss"),
        seam("door", SIDE, door, .005),
        seam("bonnet", BONNET, bonnet, .005),
        seam("gate", DECK, gate, .005),
        seam("gate_low", REAR, [(.596, .905), (.596, .540)], .005),
        seam("bumper_rear", REAR, [(-.05, .546), (.50, .545), (.80, .541), (1.05, .540)], .005),
        seam("bumper", FRONT, [(-.05, .516), (.50, .515), (.80, .514), (1.05, .513)], .005),
        skin("lower", FRONT, rounded(full(LOWER), .02, 5), "dark", .005),
        skin("skirt", REAR, rounded(full(SKIRT), .02, 5), "dark", .005),
        skin("sill", SIDE, [(1.12, .05), (1.12, .285), (-1.10, .285), (-1.10, .05)], "dark", .005),
        skin("pin", SIDE, [(1.05, .2935), (1.05, .3035), (-1.03, .3035), (-1.03, .2935)], "accent"),
        *stripes("stripe", Flat(0, 1, 2, .66, 1.10), 2.06, .80, near=.90),
        *stripes("tailstripe", Flat(0, 2, 1, -1.72, -2.20), 1.0, .800),
    ]


def round_lamp(car, centre, yaw, rings, bars=None, scale=1.0):
    p = car.on(FRONT, centre)[0]
    aim = Vector((math.sin(yaw), math.cos(yaw), 0))
    m = facing(p, aim) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
    for look, count, angle, profile in rings:
        car.put(look, *outward_lathe([(x, r * scale) for x, r in profile], count, m), angle=angle, mirror=True)
    if bars:
        r0, r1, width, depth = (bars[0] * scale, bars[1] * scale, *bars[2:])
        for d in (aim.cross(UP), UP.cross(aim), UP, -UP):
            car.put("lamp", *strip([(p + d.normalized() * r - aim * depth, aim) for r in (r0, (r0 + r1) / 2, r1)], width, .010, .001), angle=50, mirror=True)


def eyes(car):
    r = .106
    round_lamp(car, EYE, EYE_YAW, [
        ("dark", 56, 40, [(-.010, r + .004), (.0008, r + .004), (.0012, r + .0005), (-.010, r)]),
        ("metal", 56, 35, [(-.010, r), (.0015, r), (.0034, r - .0014), (.0038, r - .0040), (.0030, r - .0064), (-.0010, r - .0078), (-.008, r - .0084)]),
        ("gloss", 48, 40, [(-.008, r - .0084), (-.012, .0915), (-.012, .074), (-.026, .068), (-.027, .064), (-.036, .060)]),
        ("optics", 48, 40, [(-.036, .060), (-.037, .056), (-.044, .052), (-.045, .040)]),
        ("metal", 48, 35, [(-.0255, .0685), (-.0240, .0675), (-.0255, .0665)]),
        ("metal", 48, 35, [(-.0355, .0605), (-.0340, .0595), (-.0355, .0585)]),
        ("lamp", 56, 60, [(-.013, .0905), (-.0060, .0900), (-.0035, .0865), (-.0030, .0825), (-.0035, .0785), (-.0060, .0750), (-.013, .0745)]),
        ("metal", 40, 35, [(-.045, .0405), (-.014, .0390), (-.0120, .0370), (-.0125, .0345), (-.020, .0325)]),
        ("lamp", 36, 60, [(-.022, .0325), (-.015, .0280), (-.0095, .0170), (-.0080, 0)]),
        ("cover", 44, 60, [(.0020, r - .0070), (.0068, .070), (.0100, .035), (.0110, 0)]),
    ], (.042, .0750, .0105, .0060), IRIS / r)


def fogs(car):
    r = SPOT
    round_lamp(car, FOG, FOG_YAW, [
        ("metal", 40, 35, [(-.010, r + .001), (.0015, r + .001), (.0032, r - .0010), (.0032, r - .0040), (.0010, r - .0058), (-.008, r - .0064)]),
        ("gloss", 32, 40, [(-.008, r - .0064), (-.030, .026), (-.030, .016)]),
        ("lamp", 40, 60, [(-.010, .0385), (-.004, .0375), (-.0025, .0340), (-.004, .0305), (-.010, .0295)]),
        ("metal", 28, 35, [(-.030, .0175), (-.012, .0170), (-.0105, .0150), (-.0140, .0130)]),
        ("lamp", 24, 60, [(-.014, .0135), (-.009, .0090), (-.008, 0)]),
        ("cover", 28, 60, [(.0008, r - .0060), (.0040, .022), (.0050, 0)]),
    ])


def pixels(car):
    gap = .026
    size = (1 - 5 * gap) / 4
    for i in range(4):
        for j in range(4):
            u, v = gap + i * (size + gap), gap + j * (size + gap)
            edge = i in (0, 3) or j in (0, 3)
            parts.patch(car, TAILLIGHT, u + .009, u + size - .009, v + .009, v + size - .009, .0095 if edge else .0115, .011, "tail" if edge else "ruby", 1, 1, bevel=.0016)


def spoiler(car):
    def line(x):
        u = min(1, abs(x) / .612)
        y = -1.520 + .078 * u ** 2.6
        k = max(0, 1 - u ** 7) ** .5
        a, b = car.on(TOP, (x, y + .120), .0008)[0], car.on(TOP, (x, y + .008), .004)[0]
        return a, b, b + Vector((0, -.150 * (.25 + .75 * k), .004 * k))

    rows, tips = [], []
    for i in range(29):
        a, b, end = line(.612 * (i / 14 - 1))
        rows.append([a, b, end, end + Vector((0, .002, -.017)), b + Vector((0, -.030, -.040)), a + Vector((0, 0, -.012))])
        tips.append((end + Vector((0, .0005, -.0085)), Vector((0, -1, 0))))
    car.put("gloss", *outward(*sweep(rows)), angle=40)
    car.put("stop", *strip(tips[9:20], .0085, .006, .001), angle=50)
    for x0, x1, n in ((.078, .196, 4), (.206, .2115, 1)):
        verts = [q + UP * .0011 for i in range(n + 1) for q in line(x0 + (x1 - x0) * i / n)]
        faces = [[3 * i + j, 3 * i + 3 + j, 3 * i + 4 + j, 3 * i + 1 + j] for i in range(n) for j in (0, 1)]
        car.put("accent", *parts._face(verts, faces, UP, 0), angle=40, mirror=True)


def exhausts(car):
    tip(car, .076, .290, .058, "round", 1.0, .040, .012)
    parts.slats(car, REAR, RECESS, (.366, .328, .290, .252, .214), .040, .0075, .046, "gloss", 0)


def dress(car):
    flare(car, FRONT_ARCH, .9045, wide=.036, look="dark", start=-28, end=208)
    flare(car, REAR_ARCH, .9170, wide=.036, look="dark", start=-28, end=208)
    eyes(car)
    fogs(car)
    pixels(car)
    parts.slats(car, FRONT, BAND, (.632, .668), .030, .0065, .010, "gloss", 0)
    parts.slats(car, FRONT, BAND, (.650,), .030, .0085, .006, "metal", 0)
    parts.grille(car, FRONT, MOUTH, "square", .0371, sink=.036, width=.0060)
    parts.splitter(car, .116, .012, .013, edge="accent")
    parts.skirt(car, .100, .014, .013, edge=None)
    exhausts(car)
    tray(car, -1.86)
    shelves(car)
    parts.plate(car, .634, (.42, .092))
    parts.badge(car, REAR, (0, .772), .042, "letters", lift=-.011)
    spoiler(car)
    road.mirror(car, .640, .905, out=.105, lift=.075, size=(.172, .112, .122), rise=.04, look="accent", foot=(.060, .022),
                corners=((-.50, -.44, .26), (-.50, .40, .34), (.34, .50, .36), (.50, .02, .30), (.36, -.44, .26)))
    parts.wipers(car)
    parts.handle(car, -.310, .812, .185, .025, .015, look="metal")
    parts.cabin(car, (.36, -.12), 2, -.90, insert="accent")


def fivehole(w):
    count, middle, hole = 5, .1385, .0405
    end = w.rim - .013
    o = w.outer
    w.dish = o - .030
    d = w.dish
    face = lambda f: d + .010 * math.sin(math.pi * min(1, f * 1.05)) * (1 - f) + .012 * f ** 4

    def width(f):
        r = .056 + (end - .056) * f
        c = (r * r + middle ** 2 - hole ** 2) / (2 * r * middle)
        return math.tau * r / count + (.010 if c >= .9999 else -2 * r * math.acos(c))

    marks = {0, .12, .94, 1.0} | {(middle + hole * math.sin(math.pi * k / 16) - .056) / (end - .056) for k in range(-8, 9)}
    w.spokes(count, width, face, .020, start=.056, end=end, bevel=.002, across=5, stations=tuple(sorted(marks)))
    level = face((middle - .056) / (end - .056))
    for i in range(count):
        a = math.tau * i / count
        c = Matrix.Translation((0, middle * math.cos(a), middle * math.sin(a)))
        v, f = lathe([(level - .002, hole + .0085), (level + .0022, hole + .0060), (level + .0030, hole + .0035), (level + .0015, hole + .0008), (level - .020, hole - .0005)], 28, matrix=c)
        w.put("machined", v, [k[::-1] for k in f], 45)
    w.ring("spokes", [(d - .030, .076), (d - .004, .074), (d + .003, .068), (d + .004, .050), (d, .047)], 40, 30)
    w.ring("accent", [(d, .0475), (d + .006, .0470), (d + .014, .0420), (d + .020, .0310), (d + .0235, .0160), (d + .0245, 0)], 40, 60)
    w.ring("caliper", [(d + .0225, .0190), (d + .0246, .0160), (d + .0252, .0120), (d + .0255, 0)], 28, 60)
    w.studs("accent", 5, .0590, d + .003, .0060, .0060)
    w.ring("rim", [(o - .012, w.rim + .004), (o + .001, w.rim + .003), (o + .0025, w.rim - .001), (o + .0020, w.rim - .0060), (o - .002, w.rim - .0085), (o - .016, w.rim - .0110), (o - .020, w.rim - .0165)], 64, 30)
    w.ring("spokes", [(o - .034, w.rim - .014), (.02, w.rim - .022), (-w.half * .86, w.rim - .018), (-w.half * .87, w.rim)], 44, 40)


WHEELS = {"design": fivehole, "tyre": "slim", "rim": .640, "width": .225, "poke": -.023, "rotor": .74, "looks": {"machined": "face", "rim": "face", "accent": "chrome"}, "rear": {"width": .235, "poke": -.021}}
