import math

from mathutils import Matrix, Vector

import parts
from designs.offroad_parts import UP, Spot, Swap, bar, boss, cabin, chassis, clear_liner, flare, guard, hinge, latch, pin, rear_spare, shackle, shield, studs, tailpipe, text
from designs.surfacing import glazing
from mesh import block, facing, outward, strip, sweep, tube
from surface import Arch
from trim import FRONT, REAR, SIDE, TOP, Flat, Lens, full, inset, pocket, rounded, seam, skin, smooth

FRONT_ARCH = Arch((1.36, .37), .452, power=2.4, flare=0, lip=.026)
REAR_ARCH = Arch((-1.27, .37), .452, power=2.4, flare=0, lip=.026)
LOOKS = {"clad": dict(color=(.026, .027, .029), roughness=.58), "caliper": dict(color=(.80, .16, .02)), "rim": dict(color=(.035, .036, .039), metallic=.6, roughness=.38),
         "face": dict(color=(.42, .43, .45), roughness=.28)}
DETAIL = .4
FRONT_F = (0, .22, .455, .500, .68, .85, .945, 1)
REAR_F = (0, .22, .42, .52, .70, .85, .945, 1)
RISE = (1.74, 1.60, 1.45, 1.28, .95, 0, -.90, -1.18, -1.34, -1.48, -1.66)


def level(x, z, nose=0, rear=0):
    return [(1.70, x - .004 + nose, z), (.90, x, z), (0, x + .002, z), (-.90, x, z), (-1.66, x - .004 + rear, z)]


def keel(x, *zs):
    return [(y, x - (.004 if abs(y) > 1.5 else 0), zs[min(len(zs) - 1, k)]) for y, k in zip(RISE, (0, 1, 2, 3, 3, 3, 3, 3, 2, 1, 0))]


def edit(part, i, j, p):
    x, y, z = p
    if part == "top" and i == 0 and j <= 2:
        z += .026
    if part == "nose" and i == 1 and j <= 2:
        z += .020
    return x, y, z


BODY = {
    "stations": [1.84, 1.66, 1.48, 1.30, 1.12, .94, .76, .56, .32, .08, -.16, -.40, -.64, -.88, -1.12, -1.36, -1.58, -1.76],
    "cabin": (.56, -1.76),
    "arches": [FRONT_ARCH, REAR_ARCH],
    "well": .50,
    "fairing": .0015,
    "edit": edit,
    "side": [
        [(1.70, .884, 1.070), (.90, .892, 1.084), (0, .896, 1.094), (-.90, .896, 1.098), (-1.66, .890, 1.098)],
        [(1.70, .912, 1.046), (.90, .920, 1.060), (0, .923, 1.070), (-.90, .922, 1.074), (-1.66, .916, 1.074)],
        level(.931, .990),
        level(.940, .930),
        level(.925, .908),
        keel(.925, .800, .780, .740, .700),
        keel(.921, .690, .660, .590, .530),
        keel(.905, .606, .572, .490, .428),
        keel(.846, .592, .558, .476, .414),
    ],
    "nose": {"columns": FRONT_F, "bow": (7.0, 4.0), "rows": [
        (1.968, 1.060, 1.054, .852, 1.900), (1.996, 1.030, 1.024, .880, 1.916), (2.004, .972, .967, .892, 1.920), (2.008, .924, .920, .897, 1.920), (2.008, .880, .880, .898, 1.920),
        (2.006, .800, .798, .898, 1.920), (2.000, .700, .694, .895, 1.916), (1.974, .620, .614, .876, 1.904), (1.905, .606, .600, .816, 1.874)]},
    "tail": {"columns": REAR_F, "bow": (7.0, 4.0), "rows": [
        (-1.905, 1.106, 1.096, .860, -1.842), (-1.930, 1.076, 1.066, .884, -1.856), (-1.936, .990, .986, .894, -1.862), (-1.938, .930, .926, .898, -1.862), (-1.938, .885, .885, .898, -1.862),
        (-1.938, .800, .800, .897, -1.862), (-1.932, .700, .696, .892, -1.858), (-1.908, .620, .616, .872, -1.848), (-1.845, .606, .602, .812, -1.814)]},
    "top": [
        {"hood": [(1.80, 0, 1.098), (1.20, 0, 1.118), (.66, 0, 1.130)], "deck": [(-1.80, 0, 1.112)]},
        {"hood": [(1.80, .200, 1.098), (1.20, .204, 1.118), (.66, .208, 1.130)], "deck": [(-1.80, .20, 1.112)]},
        {"hood": [(1.80, .402, 1.096), (1.20, .410, 1.116), (.66, .418, 1.128)], "deck": [(-1.80, .40, 1.112)]},
        {"hood": [(1.80, .436, 1.070), (1.20, .444, 1.088), (.66, .452, 1.104)], "deck": [(-1.80, .50, 1.112)]},
        {"hood": [(1.80, .590, 1.071), (1.20, .598, 1.088), (.62, .604, 1.104)], "deck": [(-1.80, .62, 1.111)]},
        [(1.80, .732, 1.072), (1.20, .744, 1.088), (.56, .750, 1.102), (0, .756, 1.108), (-1.0, .756, 1.111), (-1.76, .748, 1.111)],
        [(1.80, .828, 1.073), (1.20, .836, 1.088), (.56, .840, 1.098), (0, .842, 1.104), (-1.0, .842, 1.108), (-1.76, .836, 1.107)],
    ],
    "cowl": (.600, .56, 3.0),
    "deck": (-1.850, -1.76, 5.0),
    "roof": {"columns": (0, .28, .54, .76, .93, 1), "arc": 4.0, "bow": 4.0,
             "rail": [(.375, .668, 1.640), (0, .682, 1.664), (-.60, .686, 1.670), (-1.20, .684, 1.664), (-1.705, .672, 1.640)],
             "spine": [(.405, 1.672), (0, 1.700), (-.60, 1.708), (-1.20, 1.700), (-1.745, 1.672)]},
    "glass": {"front": (.05, .34, .68, .95), "rear": (.05, .34, .68, .95), "front_bulge": .010, "rear_bulge": .002, "side_bulge": .002, "rear_out": (0, -.95, .1)},
    "creases": [("side", 1, 2.6), ("nose", 1, 2.4), ("tail", 1, 2.2), ("side", 0, 1.2), ("side", 3, [(1.95, .6), (1.75, 2.6), (-1.7, 2.6), (-1.88, .6)]), ("side", 4, [(1.95, .4), (1.75, 1.8), (-1.7, 1.8), (-1.88, .4)]),
                ("top", 2, [(2.1, 2.6), (.6, 2.6), (.5, 0)]), ("top", 3, [(2.1, 2.0), (.6, 2.0), (.5, 0)]),
                ("roof", 5, 2.2), ("roof", 4, .8), ("header", 0, 1.8), ("tailgate", 0, 1.8), ("corner", 0, 1.8), ("corner", 1, 2.4), ("side", 7, 1.5), ("side", 6, .8), ("nose", 7, 1.2), ("tail", 7, 1.2)],
}

SCREEN_FRAME = Flat(0, 2, 1, .10, .90)
HATCH_FRAME = Flat(0, 2, 1, -1.50, -2.20)
HEAD = Lens(FRONT, [(.584, .752), (.802, .752)], [(.584, .970), (.802, .970)], .030)
TAILLIGHT = Lens(REAR, [(.738, .770), (.862, .770)], [(.738, 1.030), (.862, 1.030)], .016)
SCREEN = rounded(full([(0, 1.142), (.668, 1.142), (.612, 1.616), (0, 1.640)]), .040, 5)
HATCH = rounded(full([(0, 1.160), (.655, 1.160), (.606, 1.612), (0, 1.626)]), .045, 5)
FRONTGLASS = rounded([(.476, 1.140), (.324, 1.616), (-.322, 1.616), (-.322, 1.140)], .030, 5)
REARGLASS = rounded([(-.438, 1.140), (-.438, 1.616), (-1.012, 1.616), (-1.024, 1.140)], .030, 5)
CARGO = rounded([(-1.138, 1.140), (-1.126, 1.616), (-1.640, 1.616), (-1.668, 1.140)], .030, 5)
VENT = rounded([(.790, 1.012), (.790, .946), (.590, .946), (.590, 1.012)], .012, 4)
HOODVENT = rounded([(.110, .960), (.345, .960), (.345, .800), (.110, .800)], .020, 4)
TREAD = rounded([(.512, 1.735), (.772, 1.735), (.778, 1.010), (.520, 1.010)], .030, 4)
SLOTS = [(.758, .787), (.803, .830), (.904, .931), (.947, .976)]
GRIPS = (-.205, -.878)


def slot(z0, z1):
    return rounded(full([(0, z1), (.528, z1), (.528, z0), (0, z0)]), .0125, 4)


def cuts():
    front_door = rounded([(.344, 1.650), (.510, 1.130, .03), (.510, .590, .05), (.430, .500, .05), (-.310, .500, .05), (-.380, .560), (-.380, 1.650)], .05, 5, closed=False)
    rear_door = rounded([(-.380, .560), (-.380, .500, .001), (-.690, .500, .05), (-.770, .640, .10), (-.880, .860, .10), (-1.056, .960, .06), (-1.076, 1.300, .02), (-1.076, 1.650)], .05, 5, closed=False)
    cowl = full([(0, .588), (.40, .583), (.712, .546), (.700, .612), (.40, .662), (0, .668)])
    out = [pocket(f"grip{i}", SIDE, rounded([(y + .012, 1.012), (y + .012, .958), (y - .142, .958), (y - .142, 1.012)], .016, 4), .022, "dark", "dark") for i, y in enumerate(GRIPS)]
    out += [pocket(f"slot{i}", FRONT, slot(*z), .062, "dark", "dark", lip=.006) for i, z in enumerate(SLOTS)]
    out += [
        pocket("lamp", FRONT, HEAD.outline(), .070, "optics", "optics", cover=True, rim=("gloss", .012)),
        pocket("tail", REAR, TAILLIGHT.outline(), .022, "gloss", "gloss", rim=("gloss", .006)),
        pocket("mouth", FRONT, rounded(full([(0, .716), (.440, .716), (.424, .674), (0, .674)]), .010, 4), .050, "dark", "dark"),
        pocket("vent", SIDE, VENT, .030, "gloss", "dark", rim=("gloss", .007), side=-1),
        pocket("hoodvent", TOP, HOODVENT, .030, "gloss", "dark", rim=("gloss", .008)),
        skin("tread", TOP, TREAD, "clad", .005),
        skin("sill", SIDE, [(1.10, .30), (1.10, .515), (-1.0, .515), (-1.0, .30)], "clad", .010),
        glazing("dlo", SIDE, FRONTGLASS, .012, look="dark", sink=.011),
        glazing("rearglass", SIDE, REARGLASS, .012, look="dark", sink=.011),
        glazing("cargo", SIDE, CARGO, .012, look="dark", sink=.011),
        glazing("screen", SCREEN_FRAME, SCREEN, .024, sink=.006, lift=.001),
        glazing("hatch", HATCH_FRAME, HATCH, .018, look="dark", sink=.010),
        pocket("cowl", TOP, cowl, .008, "dark", "dark"),
        seam("front_door", SIDE, front_door, .0065),
        seam("rear_door", SIDE, rear_door, .0065),
        seam("bonnet", SIDE, [(2.02, 1.014), (1.88, 1.014), (1.40, 1.022), (.80, 1.032), (.612, 1.038), (.612, 1.12)], .0065),
        seam("bonnet_nose", FRONT, [(-.05, 1.014), (.40, 1.014), (.888, 1.014)], .0065),
        seam("tailgate", REAR, rounded([(.700, 1.180), (.700, .720), (.64, .670), (-.05, .670)], .04, 4, closed=False), .0065),
        seam("fuel", SIDE, rounded([(-1.46, 1.030), (-1.46, .948), (-1.60, .948), (-1.60, 1.030)], .02, 4), .0045, True, side=1),
    ]
    return out


def headlamps(car):
    q = HEAD.at(.5, .5)
    square = lambda k, s: [(q[0] + s * a * k, q[1] + b * k) for a, b in ((.36, -1), (1, -1), (1, 1), (.36, 1))]
    for s in (1, -1):
        ring = rounded(square(.083, s), .024, 6, closed=False)
        car.put("lamp", *strip(car.path(FRONT, ring, -.007), .0125, .016, .0015), angle=45, mirror=True)
    parts.projector(car, HEAD, .5, .5, .060, .020, halo=False)
    parts.hoop(car, FRONT, q, .066, .0075, .014, "metal", count=36)


def taillamps(car):
    for v0, v1 in ((.05, .43), (.95, .57)):
        ring = rounded([(TAILLIGHT.at(.13, v1)), TAILLIGHT.at(.13, v0), TAILLIGHT.at(.87, v0), TAILLIGHT.at(.87, v1)], .014, 5, closed=False)
        car.put("tail", *strip(car.path(REAR, ring, -.006), .0135, .014, .0015), angle=45, mirror=True)
    parts.patch(car, TAILLIGHT, .30, .70, .13, .455, .010, .010, "ruby", 2, 2)
    parts.patch(car, TAILLIGHT, .30, .70, .545, .87, .010, .010, "ruby", 2, 2)
    parts.patch(car, TAILLIGHT, .08, .92, .478, .522, .006, .012, "tail", 3, 1, bevel=.0015)


def face(car):
    for i, z in enumerate(SLOTS):
        parts.grille(car, FRONT, inset(slot(*z), .001), "bars", .040, sink=.030, width=.0090)
    q = car.on(FRONT, (0, .867))
    car.put("metal", *text("YUNXIN", .066, .0026, facing(q[0] + q[1] * .0015, Vector((0, 1, 0))), 1.7, .0017), angle=30)


def steel(car):
    bar(car, "clad", [(.200, 2.118, .478, .642, .11), (.362, 2.118, .478, .642, .11)])
    for low, high in ((.602, .642), (.478, .516)):
        bar(car, "clad", [(-.206, 2.118, low, high, .11), (.206, 2.118, low, high, .11)], mirror=False)
    bar(car, "clad", [(.378, 2.108, .498, .640, .11), (.600, 2.092, .512, .640, .11), (.790, 2.030, .546, .638, .10), (.880, 1.946, .572, .632, .07), (.908, 1.866, .584, .628, .03)])
    v, f = block((.430, .010, .100), (0, 2.050, .558), bevel=.002)
    car.put("dark", v, f, 30)
    for dz in (-.020, .020):
        car.put("metal", *tube([Vector((-.115, 2.092, .558 + dz)), Vector((.115, 2.092, .558 + dz))], .0125, 12), angle=50)
    for dx in (-.128, .128):
        car.put("metal", *tube([Vector((dx, 2.090, .524)), Vector((dx, 2.090, .592))], .0115, 12), angle=50)
    shackle(car, .281, 2.128, .560, "ruby")
    lamp = Matrix.Translation((.690, 2.074, .580)) @ Matrix.Rotation(-.31, 4, "Z")
    for size, dy, look in (((.150, .030, .058), .002, "dark"), ((.128, .012, .036), .016, "optics"), ((.054, .010, .024), .021, "metal")):
        v, f = block(size, (0, dy, 0), bevel=.005)
        for dx in ((-.031, .031) if look == "metal" else (0,)):
            car.put(look, [lamp @ (p + Vector((dx, 0, 0))) for p in v], f, 30, mirror=True)
    hoop = [(.300, 2.070, .620), (.300, 2.086, .706), (.262, 2.092, .736), (0, 2.094, .736)]
    car.put("clad", *tube([Vector((s * x, y, z)) for s, pts in ((-1, hoop), (1, hoop[-2::-1])) for x, y, z in pts], .0165, 12), angle=60)
    guard(car, [(2.064, .502, .350), (1.930, .372, .330), (1.790, .322, .300), (1.520, .300, .270)])
    bar(car, "clad", [(-.366, -2.030, .490, .628, .11), (.366, -2.030, .490, .628, .11)], -1, mirror=False)
    bar(car, "clad", [(.382, -2.022, .506, .626, .11), (.640, -2.008, .520, .626, .11), (.820, -1.956, .548, .624, .09), (.890, -1.884, .570, .620, .06), (.908, -1.812, .580, .616, .03)], -1)
    shackle(car, .306, -2.040, .558, "ruby", out=-1)
    parts.plate(Spot(car, -2.032), .560, (.40, .098), -.004)


def roof_rack(car):
    top, x, front, rear = 1.772, .630, .235, -1.640
    ring = rounded([(x, front), (x, rear), (-x, rear), (-x, front)], .070, 6)
    car.put("clad", *tube([Vector((a, b, top + .010)) for a, b in ring], .0165, 10, closed=True), angle=60)
    for i in range(8):
        y = front - .115 - (front - rear - .23) * i / 7
        v, f = block((2 * x - .01, .060, .014), (0, y, top + .004), bevel=.004)
        car.put("clad", v, f, 30)
    for y in (.080, -.480, -1.040, -1.560):
        p, n = car.on(SIDE, (y, 1.648))
        pts = [p + Vector((-.012, 0, -.006)), p + Vector((.020, 0, .010)), Vector((x + .020, y, top - .030)), Vector((x, y, top + .006))]
        rows = [[q + Vector((0, a, 0)) + Vector((b, 0, 0)) for a, b in ((-.026, -.006), (.026, -.006), (.026, .006), (-.026, .006))] for q in pts]
        car.put("clad", *outward(*sweep(rows)), angle=25, mirror=True)
    v, f = block((1.04, .062, .058), (0, front + .040, top + .022), bevel=.010, segments=2)
    car.put("dark", v, f, 40)
    for i in range(10):
        a = -.4725 + .105 * i
        frame = rounded([(a - .046, top + .001), (a + .046, top + .001), (a + .046, top + .043), (a - .046, top + .043)], .004, 2)
        car.put("dark", *tube([Vector((x, front + .080, z)) for x, z in frame], .0045, 6, closed=True), angle=40)
        for b in (-.0225, .0225):
            c = Vector((a + b, front + .0860, top + .022))
            v = [c + Vector((x * k * .0205, -d, z * k * .0185)) for k, d in ((1.0, 0), (.38, .0125)) for x, z in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
            car.put("metal", v, [[4 + k, 4 + (k + 1) % 4, (k + 1) % 4, k] for k in range(4)] + [[7, 6, 5, 4]], 10)


FLARE = [(-.010, -.034), (-.010, .040), (-.004, .053), (.008, .057), (.048, .053), (.062, .042), (.077, .010), (.079, -.004)]


def details(car):
    for a in car.arches:
        flare(car, a, FLARE, bolts=9)
    ribs = [(.545 + .046 * i, i) for i in range(6)]
    for x, i in ribs:
        path = car.path(TOP, [(x, 1.700 - .110 * k) for k in range(7)], .0055)
        car.put("clad", *strip(path, .016, .006, .0030), angle=50, mirror=True)
    latch(car, SIDE, (1.640, 1.022))
    latch(car, SIDE, (1.080, 1.027))
    for z in (.640, .866):
        hinge(car, .510, z)
        hinge(car, -.380, z)
    for z in (.800, 1.046):
        p, n = car.on(REAR, (.700, z))
        for dx, w in ((-.044, .074), (.0185, .031)):
            boss(car, "clad", REAR, (.700 + dx, z), (w, .060, .012), .003, mirror=False)
        car.put("clad", *tube([p + n * .012 - UP * .040, p + n * .012 + UP * .040], .011, 10), angle=50)
    boss(car, "clad", REAR, (-.560, 1.000), (.130, .050, .020), .007, mirror=False, segments=2)
    car.put("paint", *strip(car.path(SIDE, [(.352 - .1032 * i, 1.6385) for i in range(21)], .0), .015, .014, .012), angle=40, mirror=True)
    parts.louvres(Spot(car, 0, -1), SIDE, inset(VENT, .007), 6, 90, .030, .007, .003, tilt=30)
    parts.louvres(car, TOP, inset(HOODVENT, .008), 5, 0, .034, .007, .003, tilt=30)


def snorkel(car):
    root, n = car.on(SIDE, (.720, .946))
    path = [Vector(p) for p in smooth([(root.x - .006, .720, .946), (root.x + .036, .716, .975), (root.x + .040, .700, 1.040), (.930, .655, 1.120), (.838, .585, 1.215), (.772, .515, 1.340), (.735, .450, 1.500), (.722, .405, 1.660), (.722, .395, 1.780)], 5)]
    rows = []
    for i, p in enumerate(path):
        t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        a = Vector((1, 0, 0)) - t * t.x
        a.normalize()
        b = t.cross(a)
        k = 1 + .55 * max(0, 1 - i / 7) ** 1.6
        rows.append([p + (a * u * .025 + b * v * .036) * k for u, v in ((-1, -.6), (-.6, -1), (.6, -1), (1, -.6), (1, .6), (.6, 1), (-.6, 1), (-1, .6))])
    car.put("clad", *outward(*sweep(rows)), angle=45)
    boss(car, "clad", SIDE, (.720, .952), (.156, .118, .014), .006, mirror=False, segments=2)
    for dy in (-.062, .062):
        for dz in (-.042, .042):
            p, m = car.on(SIDE, (.720 + dy, .952 + dz), .010)
            pin(car, "dark", facing(p, m) @ Matrix.Rotation(-math.pi / 2, 4, "Y"), .0085, .006, mirror=False)
    for i in (28, 35):
        p, q = path[i], car.on(SIDE, (path[i].y - .045, path[i].z))[0]
        v, f = block((.060, .094, .022), p.lerp(q, .32), bevel=.006)
        car.put("dark", v, f, 30)
    v, f = block((.086, .120, .105), (.722, .402, 1.822), bevel=.014, segments=2)
    car.put("clad", v, f, 40)
    v, f = block((.066, .006, .080), (.722, .462, 1.822), bevel=.002)
    car.put("dark", v, f, 30)
    for i in range(4):
        v, f = block((.066, .010, .006), (.722, .466, 1.792 + .020 * i), bevel=.001)
        car.put("clad", v, f, 30)


RAILS = [(.400, 1.985, .540), (.400, 1.800, .530), (.420, 1.560, .440), (.420, 1.250, .372), (.420, .800, .362), (.420, -.720, .362), (.420, -1.060, .400), (.420, -1.420, .450), (.400, -1.660, .520), (.400, -1.960, .540)]


def dress(car):
    clear_liner(car, lambda p: abs(p.x) > .505 and p.z < .600 and (p.y > 1.62 or p.y < -1.52))
    headlamps(car)
    taillamps(car)
    face(car)
    steel(car)
    chassis(car, 1.36, -1.27, .37, RAILS)
    details(car)
    snorkel(car)
    roof_rack(car)
    parts.step(car, .760, -.680, .296, .075, "clad", .130, .040)
    for i in range(3):
        y = .52 - .50 * i
        pad = [(Vector((car.skin.hem(yy)[0] + .018, yy, .3372)), UP) for yy in (y, y - .16, y - .32)]
        car.put("dark", *strip(pad, .060, .004, .002), angle=40, mirror=True)
    boss(car, "clad", SIDE, (.415, 1.036), (.066, .112, .016), .006, segments=2)
    parts.mirror(car, .415, 1.042, .150, .150, (.160, .090, .200), "block", look="paint", under="clad")
    parts.wipers(car, "screen", ((-.58, -.04), (.02, .56)), .040)
    for y in GRIPS:
        parts.handle(car, y, .985, .130, .026, .012, look="clad")
    tailpipe(car, .560, -1.930, .452, .031, .48)
    rear_spare(Swap(car, {"face": "metal"}), {**WHEELS, "lugs": 16}, Vector((0, -2.070, .985)), .338, .108)
    parts.stop(car, HATCH_FRAME, [(.012 * i, 1.655) for i in range(12)], .012)
    cabin(car, (.37, -.24), -.98)


def beadlock(w):
    o = w.outer
    w.dish = o - .046
    face = lambda f: w.dish + .004 + .012 * math.sin(math.pi * min(1, f * 1.05)) + .010 * f
    for s in (1, -1):
        w.spokes(6, [(0, .030), (.4, .026), (1, .036)], face, .036, turn=lambda f: s * (.150 + .055 * f), end=w.rim - .020, bevel=.006, top="spokes")
    w.spokes(6, [(0, .060), (.5, .052), (1, .062)], lambda f: w.dish - .010 - .006 * f, .022, end=w.rim - .074, top="spokes", stations=(0, .5, 1))
    w.ring("spokes", [(o - .014, w.rim - .018), (o - .024, w.rim - .024), (o - .030, w.rim - .046), (o - .046, w.rim - .050)], 60, 30)
    w.ring("rim", [(o - .014, w.rim + .008), (o + .003, w.rim + .008), (o + .006, w.rim + .004), (o + .006, w.rim - .015), (o + .002, w.rim - .019), (o - .016, w.rim - .020)], 72, 30)
    w.ring("spokes", [(o - .024, w.rim - .022), (.02, w.rim - .030), (-w.half * .86, w.rim - .020), (-w.half * .87, w.rim)], 44, 40)
    studs(w, "detail", 24, w.rim - .0055, o + .0055, .0062, .0050)
    w.centre(bolts=6, size=.066)
    shield(w)


WHEELS = {"design": beadlock, "looks": {"rim": "face"}, "tyre": "terrain", "rim": .635, "dish": .046, "width": .270, "poke": -.030, "rotor": .66}
