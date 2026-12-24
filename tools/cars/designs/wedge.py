import math
from functools import partial

from mathutils import Vector

import parts
import surface
from car import Car
from designs import trio_kit as kit, trio_mesh
from mesh import Shell, outward, sweep
from surface import Arch
from trim import FRONT, REAR, SIDE, TOP, Flat, Lens, Radial, chop, clip, full, inset, joined, pane, pocket, polar, rounded, seam, skin, smooth

FRONT_F = (0, .17, .34, .51, .702, .712, .91, 1)
REAR_F = (0, .20, .36, .50, .66, .80, .944, 1)

CABIN = Flat(1, 2, 0, .30, 1.30)
SIDE.near = .70


class Facet(Arch):
    lines = ((90, 1.0), (46, 1.025), (134, 1.025), (4, 1.02), (176, 1.02), (-90, 1.7))
    corner = 26

    def at(self, q, extra=0.0):
        return super().at(q, min(extra, .010))

    def ring(self, extra, steps=96):
        return [super(Facet, self).at(math.tau * i / steps, extra) for i in range(steps)]

    def edge(self, q):
        total = sum((max(0, math.cos(q - math.radians(a))) / k) ** self.corner for a, k in self.lines)
        return self.radius * total ** (-1 / self.corner)


FRONT_ARCH = Facet((1.26, .335), .366, flare=0, drop=.0, lip=.022)
REAR_ARCH = Facet((-1.32, .358), .390, flare=0, lip=.028)


def DETAIL(x, y, z):
    if z < .20:
        return 1.4
    if z > .94:
        return .5
    return .30


def bent(points, reach):
    points = sorted(points)

    def line(y):
        for a, b in zip(points, points[1:]):
            if y <= b[0] or b is points[-1]:
                return a[1] + (b[1] - a[1]) * (y - a[0]) / (b[0] - a[0])

    def soft(y):
        return sum(line(y + reach * k) * w for k, w in ((-1, 1), (-.75, 2), (-.5, 3), (-.25, 4), (0, 5), (.25, 4), (.5, 3), (.75, 2), (1, 1))) / 25
    return soft


NOSE_Y, TAIL_Y = 1.904, -2.040
fold_x = bent([(3, .800), (1.904, .884), (1.26, .928), (.10, .934), (-1.10, .986), (-1.66, .986), (-2.04, .958), (-3, .88)], .16)
fold_z = lambda y: .420 + (NOSE_Y - y) * .0475
lean_x = bent([(3, .060), (1.904, .058), (1.50, .030), (1.00, .032), (.45, .048), (-.45, .048), (-.95, .030), (-2.04, .028), (-3, .028)], .14)
bevel = bent([(3, 0), (1.904, .000), (1.50, .034), (1.00, .038), (.40, .044), (-3, .052)], .10)
top_z = bent([(3, .02), (1.904, .534), (1.49, .744), (.76, .784), (-.40, .834), (-1.50, .914), (-2.04, .930), (-3, .955)], .10)
rise_x = lambda y: fold_x(y) - lean_x(y)
rise_z = lambda y: top_z(y) - bevel(y)
hood_z = lambda y: .470 + (2.186 - y) * .236
inner_x = lambda y: .587 + (2.012 - y) * .0902


def wall_x(y):
    k = min(1, max(0, (1.08 - y) / .22))
    return inner_x(y) - max(.0065, (top_z(y) - hood_z(y)) * .95) - .040 * k * k * (3 - 2 * k)

YS = [1.74, 1.58, 1.42, 1.26, 1.10, .94, .76, .56, .34, .11, -.13, -.38, -.63, -.86, -1.08, -1.29, -1.50, -1.68, -1.82, -1.95]


def upper(f):
    return [(y, rise_x(y) + (fold_x(y) - rise_x(y)) * f, rise_z(y) + (fold_z(y) - rise_z(y)) * f) for y in YS]


low_z = bent([(3, .130), (-1.05, .130), (-1.45, .150), (-2.04, .245), (-3, .34)], .14)


def lower(f, tuck=0.0, drop=0.0):
    return [(y, fold_x(y) - .040 * f - tuck, fold_z(y) + (low_z(y) - fold_z(y)) * f - drop) for y in YS]


def corner(y, f, end):
    a, b = Vector((rise_x(y), rise_z(y))), Vector((fold_x(y), fold_z(y)))
    return a.lerp(b, f)


def fascia(rows, y, back):
    out = []
    for yc, zc, f in rows:
        if f <= 1:
            x, z = corner(y, f, 1)
            out.append((yc, zc, z, x, y + back * (1 - f)))
        else:
            g = min(1, f - 1)
            x, z = fold_x(y) - .040 * g, fold_z(y) + (low_z(y) - fold_z(y)) * g
            out.append((yc, zc, z, x, y - back * g * 1.5))
    yc, zc, z, x, yk = out[-1]
    out.append((yc - math.copysign(.075, yc), zc - .012, z - .012, x - .066, yk - math.copysign(.030, yc)))
    return out


def edit(part, i, j, p):
    if part == "top" and i == len(YS) + 1 and j in (5, 6):
        return (p[0], p[1], top_z(p[1]) + (.004 if j == 5 else 0)) if j == 5 else (rise_x(TAIL_Y) - bevel(TAIL_Y), p[1], top_z(p[1]))
    return p


hood = lambda pairs, lift=0.0: [(y, x, hood_z(y) + lift) for y, x in pairs]

BODY = {
    "stations": YS,
    "cabin": (.76, -1.50),
    "arches": [FRONT_ARCH, REAR_ARCH],
    "fairing": 0,
    "edit": edit,
    "side": [upper(0), upper(.22), upper(.50), upper(.78), upper(1), lower(.34), lower(.67), lower(1), lower(1, .066, .012)],
    "nose": {
        "columns": FRONT_F,
        "bow": (1.55, 1.30),
        "rows": fascia([(2.186, .470, 0), (2.188, .457, .16), (2.158, .447, .32), (2.158, .409, .76), (2.188, .397, 1), (2.150, .306, 1.34), (2.132, .218, 1.67), (2.152, .130, 2)], NOSE_Y, -.006),
    },
    "tail": {
        "columns": REAR_F,
        "bow": (2.6, 2.0),
        "rows": fascia([(-2.116, .946, 0), (-2.128, .868, .22), (-2.141, .780, .50), (-2.154, .690, .78), (-2.166, .604, 1), (-2.128, .492, 1.34), (-2.092, .378, 1.67), (-2.052, .262, 2)], TAIL_Y, .014),
    },
    "top": [
        {"hood": hood([(1.95, 0), (1.60, 0), (1.25, 0), (.98, 0)]), "deck": [(-1.58, 0, .957), (-1.80, 0, .954), (-2.00, 0, .949)]},
        {"hood": hood([(1.95, .145), (1.60, .163), (1.25, .182), (.98, .198)]), "deck": [(-1.58, .165, .957), (-1.80, .170, .954), (-2.00, .175, .949)]},
        {"hood": hood([(1.95, .290), (1.60, .320), (1.25, .350), (.96, .375)]), "deck": [(-1.57, .300, .957), (-1.80, .308, .953), (-2.00, .316, .948)]},
        {"hood": hood([(1.95, .430), (1.60, .455), (1.25, .485), (.92, .520)]), "deck": [(-1.56, .420, .955), (-1.80, .432, .951), (-2.00, .440, .946)]},
        {"hood": hood([(y, wall_x(y)) for y in (1.92, 1.80, 1.68, 1.56, 1.44, 1.32, 1.20, 1.08, .97, .86)]), "deck": [(-1.54, .540, .946), (-1.80, .565, .945), (-2.00, .580, .941)]},
        [(y, inner_x(y), top_z(y) + .002) for y in (1.88, 1.74, 1.58, 1.42, 1.26, 1.05, .85)] + [(y, x, top_z(y) + .002) for y, x in ((.76, .700), (.45, .703), (.20, .704), (-.40, .700), (-.90, .674), (-1.32, .634), (-1.50, .622), (-1.80, .690), (-1.95, .712))],
        [(y, rise_x(y) - bevel(y) - max(0, y - 1.5) * .18, top_z(y)) for y in [1.86] + YS],
    ],
    "cowl": (.98, .76, 1.7),
    "deck": (-1.58, -1.50, 2.0),
    "roof": {
        "rail": [(.10, .492, 1.030), (-.12, .512, 1.056), (-.36, .514, 1.062), (-.60, .500, 1.050), (-.84, .470, 1.014)],
        "spine": [(.18, 1.058), (-.06, 1.088), (-.32, 1.096), (-.58, 1.082), (-.82, 1.044)],
        "arc": 3.0, "bow": 2.4,
    },
    "glass": {"front": (.05, .34, .68, .94), "rear": (.05, .34, .68, .94), "front_bulge": .006, "rear_bulge": .002, "side_bulge": .003},
    "creases": [
        ("side", 0, 3.4), ("side", 4, 3.6), ("side", 7, 2.6),
        ("nose", 0, 3.4), ("nose", 1, 2.6), ("nose", 4, 3.4), ("nose", 7, 2.4),
        ("tail", 0, 3.4), ("tail", 4, 3.6), ("tail", 7, 2.4),
        ("top", 4, [(2.2, 3.0), (1.1, 3.0), (.90, 1.0), (.80, 0)]), ("top", 5, [(2.2, 3.2), (1.1, 3.2), (.85, 1.6), (.70, 0)]), ("top", 6, 3.2),
        ("roof", 5, 2.2), ("header", 0, 2.0), ("tailgate", 0, 2.4), ("corner", 0, 2.0), ("corner", 1, 2.2),
    ],
}

_weave = surface.weave


def folded(body):
    cage = _weave(body)
    for end, sharp in (("nose", 3.2), ("tail", 3.2)):
        line = []
        for row in body[end]["rows"]:
            goal = Vector((row[3], row[4], row[2]))
            line.append(min(range(len(cage.points)), key=lambda i: (Vector(cage.points[i]) - goal).length_squared))
        for a, b in zip(line, line[1:]):
            cage.crease(a, b, sharp)
    return cage


surface.weave = folded
trio_mesh.RELAX[0] = False
_under = Car.under
Car.under = lambda self, x, y, z, margin=.014: _under(self, x, y, z, .030 if .44 < abs(x) < .60 and y > .80 else margin)


HOOD = Flat(0, 1, 2, .400, 1.10)
DECK = Flat(0, 1, 2, .925, 1.30)
TAILGATE = Flat(0, 2, 1, -1.99, -2.90)
SLIT = Lens(FRONT, [(0, .4115), (.20, .4150), (.40, .4245), (.60, .4350), (.822, .4480)], [(0, .4460), (.20, .4515), (.40, .4650), (.60, .4780), (.812, .4935)], .004)
CENTRE = full(rounded([(0, .356), (.392, .361, .014), (.350, .168, .014), (0, .163)], .014, 4, closed=False))
OUTER = rounded([(.450, .363), (.768, .375), (.706, .184), (.407, .171)], .014, 4)
STRAKE = rounded([(.300, fold_z(.300) + .014, .004), (-.868, fold_z(-.868) + .014, .012), (-.905, .772, .016)], .01, 5)
TIP, REAR_LOW, REAR_TOP = (.300, fold_z(.300) + .014), (-.868, fold_z(-.868) + .014), (-.905, .772)
RAMP = .074
SPLIT_Y = -.600
BASE = smooth([(0, .940), (.25, .902), (.45, .836), (.632, .752)], 6)
SCREEN = full(joined([BASE, smooth([(.632, .752), (.536, .420), (.436, .138)], 5), smooth([(.436, .138), (.28, .192), (0, .214)], 6)], (.018, .020), False))
SIDEGLASS = rounded([(.602, .806, .010), (.084, 1.008, .06), (-.120, 1.031, .4), (-.360, 1.037, .4), (-.600, 1.025, .3), (-.690, 1.010, .030), (-.868, .888, .020), (-.400, .858, .4), (.200, .828, .4)], .02, 5)
SPINE = full(rounded([(0, -.862), (.394, -.880, .016), (.498, -1.440, .5), (.528, -1.905, .016), (0, -1.918)], .02, 5, closed=False))
OUTLET = full(rounded([(0, 1.375), (.350, 1.355, .012), (.322, 1.205, .012), (0, 1.215)], .012, 4, closed=False))
PANEL = Lens(REAR, [(0, .654), (.4, .654), (.850, .650)], [(0, .852), (.4, .852), (.836, .846)], .010)
SPLIT = .240
PLATE = rounded(full([(0, .582), (.246, .582, .010), (.234, .472, .010), (0, .472)]), .012, 4)
VALANCE = rounded(full([(0, .452), (.290, .452, .012), (.336, .506, .012), (.742, .506, .012), (.812, .330, .012), (.800, .100), (0, .100)]), .012, 4)
DIAL = 5


def cuts():
    door = rounded([(.690, .830), (.690, .600, .02), (.668, .206, .030), (-.392, .206, .030), (-.500, .560, .02), (-.700, .900)], .05, 5, closed=False)
    lamp = rounded([(.290, 1.880), (.440, 1.850), (.476, 1.640), (.290, 1.640)], .022, 6)
    lerp = lambda a, b, y: a[1] + (b[1] - a[1]) * (y - a[0]) / (b[0] - a[0])
    split = SPLIT_Y
    low, high = lerp(TIP, REAR_LOW, split), lerp(TIP, REAR_TOP, split)
    intake = clip_rear(split)
    return [
        pocket("slit", FRONT, SLIT.outline(), .030, "gloss", "gloss", cover=True, lip=.004),
        pocket("centre", FRONT, CENTRE, .110, "dark", "dark", lip=.020),
        pocket("outer", FRONT, OUTER, .080, "dark", "dark", lip=.020),
        pocket("intake", SIDE, intake, .088, "gloss", "dark", lip=.012, joins=("strake",)),
        pocket("strake", SIDE, clip_rear(split, True), .088, "paint", None, lip=.012, joins=("intake",)),
        pocket("pod", REAR, PANEL.part(SPLIT, 1), .020, "gloss", "gloss", lip=.006, joins=("panel",)),
        pocket("panel", REAR, PANEL.part(0, SPLIT), .020, "gloss", "gloss", lip=.006, joins=("pod",)),
        pocket("plate", REAR, PLATE, .020, "paint", "paint"),
        pocket("valance", REAR, VALANCE, .090, "blade", "blade", rim=("gloss", .008)),
        pocket("outlet", TOP, OUTLET, .045, "gloss", "dark", lip=.006),
        pocket("spine", TOP, SPINE, .050, "gloss", "dark", rim=("gloss", .012)),
        pane("hatch", TOP, inset(SPINE, .003), .003),
        pane("dlo", CABIN, SIDEGLASS, .012),
        pane("screen", TOP, SCREEN, .022),
        pocket("cowl", TOP, full([(x, y + .034) for x, y in BASE] + BASE[::-1]), .010, "dark", "dark"),
        skin("lip_front", SIDE, clip(FRONT_ARCH.ring(.016), (0, .196), (1, .196)), "paint", .004),
        skin("lip_rear", SIDE, clip(REAR_ARCH.ring(.020), (0, .206), (1, .206)), "paint", .004),
        skin("chin", FRONT, full([(0, .152), (1.10, .152), (1.10, .05), (0, .05)]), "gloss"),
        skin("sill", SIDE, [(1.30, .05), (1.30, .186), (-1.20, .196), (-1.20, .05)], "gloss"),
        parts.flush_handle("handle", -.290, .742, .150, .021, .008),
        seam("door", SIDE, door, .0050, depth=.0006),
        seam("popup", HOOD, lamp, .0045, True, depth=.0003),
        seam("frunk", HOOD, rounded([(-.05, 1.500), (.440, 1.500, .03), (.505, .780)], .05, 6, closed=False), .0045, depth=.0003),
        seam("cover", DECK, rounded([(.500, -1.380), (.590, -1.560, .03), (.605, -2.30)], .05, 5, closed=False), .0045, depth=.0003),
        seam("tailgate", TAILGATE, rounded([(.605, .934), (.605, .616, .014), (-.05, .616)], .014, 5, closed=False), .0050, depth=.0006),
    ]


def clip_rear(split, front=False):
    a, b = (split, 0), (split, 2)
    return clip(STRAKE, b, a) if front else clip(STRAKE, a, b)


def dial(w):
    step, o, count, points = w.style["step"], w.outer, DIAL, 36
    top = o - step - .003
    r0, r1 = .058, w.rim - .024
    w.dish = top - w.style["dish"]
    centre = (r0 + r1) / 2 + .009
    hole = min((r1 - r0) / 2 - .013, centre * math.sin(math.pi / count) - .014)
    half, lip = math.pi / count, .0095

    def face(r):
        f = max(0, min(1, (r - r0) / (r1 - r0)))
        return w.dish + (top - w.dish) * f ** 1.35

    corners = [math.atan2(y, x) for r in (r0, r1) for q in (half, -half) for x, y in ((r * math.cos(q) - centre, r * math.sin(q)),)]
    angles = sorted([math.tau * i / points for i in range(points)] + [c % math.tau for c in corners])
    rim = []
    for t in angles:
        dx, dy = math.cos(t), math.sin(t)
        best = 9
        for r in (r0, r1):
            b, c = centre * dx, centre * centre - r * r
            d = b * b - c
            if d > 0:
                for k in (-b - math.sqrt(d), -b + math.sqrt(d)):
                    if k > 1e-6:
                        best = min(best, k)
        for q in (half, -half):
            nx, ny = -math.sin(q), math.cos(q)
            d = dx * nx + dy * ny
            if abs(d) > 1e-9:
                k = -centre * nx / d
                if k > 1e-6:
                    best = min(best, k)
        rim.append(best)
    n = len(angles)
    for s in range(count):
        turn = math.tau * s / count + math.pi / 2
        plate, sheen = [], []
        for f in (0, .30, .65, 1):
            for t, k in zip(angles, rim):
                q = hole + lip + (max(k, hole + lip) - hole - lip) * f
                x, y = centre + q * math.cos(t), q * math.sin(t)
                r, a = math.hypot(x, y), math.atan2(y, x) + turn
                slope = (face(r + .001) - face(r - .001)) / .002
                plate.append(Vector((w.side * face(r), r * math.cos(a), r * math.sin(a))))
                sheen.append(Vector((w.side, -slope * math.cos(a), -slope * math.sin(a))).normalized())
        loops = []
        for out, up in ((lip + .0015, -.0010), (lip - .0010, .0042), (lip - .0030, .0052), (.0015, .0052), (-.0005, .0040), (-.0060, -.0060), (-.0085, -.0120), (-.0095, -.036)):
            loop = []
            for t in angles:
                q = hole + out
                x, y = centre + q * math.cos(t), q * math.sin(t)
                r, a = math.hypot(x, y), math.atan2(y, x) + turn
                level = face(math.hypot(centre + hole * math.cos(t), hole * math.sin(t)))
                loop.append(Vector((level + up, r * math.cos(a), r * math.sin(a))))
            loops.append(loop)
        faces = [[j * n + i, (j + 1) * n + i, (j + 1) * n + (i + 1) % n, j * n + (i + 1) % n] for j in range(3) for i in range(n)]
        w.parts.setdefault("spokes", Shell()).add(plate, sheen, faces)
        tube = lambda rows: ([p for r in rows for p in r], [[j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i] for j in range(len(rows) - 1) for i in range(n)])
        w.put("machined", *tube(loops[:7]), 40)
        w.put("spokes", *tube(loops[6:]), 40)
    w.centre(size=.060)
    w.barrel(step)


def ramp(car):
    from trim import SIDE as frame
    v, n, f = car.panels.piece({"strake"})
    k = RAMP / (TIP[0] - REAR_LOW[0])
    deep = lambda y: max(0, TIP[0] - y) * k
    car.add("paint", [p - m * deep(p.y) for p, m in zip(v, n)], [(m - Vector((0, k, 0))).normalized() for m in n], f, mirror=True)
    line = []
    for i in range(7):
        z = .545 + (.690 - .545) * i / 6
        y = -.500 - (z - .560) * (.200 / .340)
        p, m = car.on(frame, (y, z))
        line.append((p - m * (deep(y) - .0006), m))
    car.put("dark", *parts.strip(line, .0050, .003, 0), angle=30, mirror=True)
    edge = [car.on(frame, (SPLIT_Y, .520 + .220 * i / 8)) for i in range(9)]
    v = [q for p, m in edge for q in (p - m * (deep(SPLIT_Y) + .0008), p - m * .092)]
    car.put("dark", *parts._face(v, [[2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2] for i in range(8)], Vector((0, -1, 0)), 0), angle=60, mirror=True)


def louvre(car, count=13, pitch=.0785, start=-.918):
    edge = inset(SPINE, .010)
    for i in range(count):
        y = start - pitch * i
        half = max(p[0] for piece in chop(edge, (-1, y), (1, y)) for p in piece)
        line = car.path(TOP, [(-half + 2 * half * k / 10, y) for k in range(11)])
        rows = []
        for p, n in line:
            tail, nose = p + Vector((0, -.035, 0)), p + Vector((0, .036, 0))
            fall = -n.y / max(.2, n.z)
            at = lambda dy, dz: p + Vector((0, dy, dy * fall + dz))
            rows.append([at(-.036, .0010), at(.020, -.0125), at(.037, -.0190), at(.018, -.0205), at(-.034, -.0075)])
        car.put("blade", *outward(*sweep(rows)), angle=25)


def bridge(car):
    foil = ((0, -.08), (.035, .55), (.16, 1.0), (.55, .80), (1.0, .34), (1.0, .10), (.50, -.06), (.12, -.20))
    path = [(.866, .902, -1.765, .205), (.792, 1.040, -1.962, .162), (.42, 1.047, -1.974, .166), (0, 1.050, -1.980, .168)]
    path = path + [(-x, z, y, c) for x, z, y, c in path[-2::-1]]
    rows = []
    for i, (x, z, y, c) in enumerate(path):
        spans = [Vector((b[0] - a[0], 0, b[1] - a[1])).normalized() for a, b in zip(path[max(0, i - 1):i + 1], path[max(0, i - 1) + 1:i + 2]) if a != b]
        ups = [Vector((t.z, 0, -t.x)) for t in spans]
        m = sum(ups, Vector()).normalized()
        k = 1 / max(.5, m.dot(ups[0]))
        rows.append([Vector((x, y - q * c, z)) + m * (h * .0215 * k) for q, h in foil])
    car.put("paint", *outward(*sweep(rows)), angle=24)


def pixels(car):
    step, rows = .0312, 5
    for i in range(20):
        for j in range(rows):
            x = .826 - step * i
            u, k = x / .846, .0120 / .846
            v = .06 + .88 * (j + .5) / rows
            lit = i < 3 or (i < 12 and j in (0, rows - 1))
            parts.patch(car, PANEL, u - k, u + k, v - .070, v + .070, .0050, .010, "tail" if lit else "ruby", 1, 1, bevel=.0016)
    edge = lambda k: (.826 - step * k + step / 2) / .846
    for a, b, v0, v1, m in ((3, 0, .06, .94, 2), (12, 3, .06, .236, 5), (12, 3, .764, .94, 5)):
        parts.patch(car, PANEL, edge(a) + .002, edge(b) - .002, v0 + .006, v1 - .006, .0006, .006, "smoke", m, 2, bevel=.0012)


def dress(car):
    parts.light(car, SLIT, SLIT.rail(0, .985, .0085, "upper", 48), .0075, .0035, .010, raw=True)
    for u in (.575, .680, .785, .890):
        q = SLIT.at(u, .335)
        kit.cell(car, FRONT, q, .058, .0185, .003, .0060, .017, lean=.06, turn=.45, lit=(.80, .70))
    levels = (.196, .232, .268, .304, .340)
    parts.slats(car, FRONT, CENTRE, levels, .050, .0080, .016, "blade", 9)
    parts.slats(car, FRONT, OUTER, levels, .050, .0080, .016, "blade", 9)
    parts.splitter(car, .078, .020, .012, edge=None)
    parts.skirt(car, .084, .006, .012)
    ramp(car)
    slope = math.degrees(math.atan2(REAR_LOW[1] - TIP[1], REAR_LOW[0] - TIP[0]))
    parts.louvres(car, SIDE, STRAKE, 4, slope if abs(slope) < 90 else slope - math.copysign(180, slope), .046, .0095, .0025, "paint", 0, -.003)
    louvre(car)
    parts.slats(car, TOP, OUTLET, (), .02)
    for y in (1.330, 1.290, 1.250):
        half = max(p[0] for piece in chop(inset(OUTLET, .004), (-1, y), (1, y)) for p in piece)
        parts.fin(car, TOP, [(half * k / 4, y) for k in range(5)], .030, .0065, .003, "blade", up=(0, 1, 0), tilt=-38, steps=1)
    bridge(car)
    pixels(car)
    parts.badge(car, REAR, (0, .753), .048, "letters", lift=-.017)
    parts.plate(car, .527, (.42, .092))
    kit.pipe(car, .545, .410, .046, stick=.018, wall=.0075, count=2, gap=.024, shape="rect", squash=.92, inside="blade", sleeve=0, taper=.86)
    parts.diffuser(car, (.10, .27), .440, .170, .010, look="gloss")
    parts.stop(car, REAR, [(.016 * i, .902) for i in range(13)], .009, .0004)
    kit.mirror(car, .500, top_z(.500) - .012, out=.095, lift=.105, size=(.185, .110, .084), rise=.10, foot=(.060, .020),
               corners=((-.50, -.36, .05), (-.46, .30, .06), (.28, .50, .10), (.50, .12, .06), (.44, -.40, .06)))
    parts.wipers(car, spans=((-.42, .38),), gap=.034)
    kit.flap(car, REAR_ARCH)
    kit.bulkhead(car, -.60, -.80, .845, half=.57, margin=.030)
    plain = parts.seat
    parts.seat = partial(plain, scale=.86, recline=27)
    parts.cabin(car, (.33, .02), wheel_x=-.33, dash=.50)
    parts.seat = plain


LOOKS = {"blade": dict(color=(.075, .077, .082), metallic=.6, roughness=.36), "face": dict(color=(.62, .63, .65), roughness=.22), "rim": dict(color=(.070, .073, .080), roughness=.34), "caliper": dict(color=(.85, .50, .01)),
         "smoke": dict(color=(.20, .004, .008), roughness=.22, opacity=.42)}
WHEELS = {"design": dial, "rim": .785, "step": .016, "dish": .044, "width": .238, "poke": .010, "rear": {"width": .295, "dish": .060, "step": .040, "poke": .012}}
