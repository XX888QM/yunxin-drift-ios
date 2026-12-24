import math

from mathutils import Matrix, Vector
from mathutils.geometry import tessellate_polygon

import parts
import wheels
from designs import road_parts as road
from mesh import block, facing, letters, outward, outward_lathe, strip, sweep, tube
from surface import Arch
from trim import FRONT, REAR, SIDE, TOP, Flat, Lens, Radial, full, inset, joined, pane, pocket, polar, rounded, seam, smooth

UP = Vector((0, 0, 1))
FRONT_F = (0, .22, .42, .52, .68, .83, .93, 1)
REAR_F = (0, .24, .46, .58, .74, .86, .94, 1)
FRONT_ARCH = Arch((1.30, .345), .386, power=2.06, flare=0, drop=.10)
REAR_ARCH = Arch((-1.24, .345), .386, power=2.06, flare=0)
FLARE = (.984, 1.002)

LOOKS = {"accent": dict(color=(.82, .19, .006), roughness=.30, coat=.6), "caliper": dict(color=(.82, .19, .006)),
         "face": dict(color=(.40, .27, .125), metallic=.9, roughness=.32), "rim": dict(color=(.22, .145, .068), metallic=.9, roughness=.42)}


def DETAIL(x, y, z):
    return .20 if y > .75 and z > .82 and abs(x) < .74 else .58


def cornered(last, nose, tail):
    def edit(part, i, j, p):
        if j != 7 or part not in ("nose", "tail", "top") or part == "top" and i not in (0, last):
            return p
        dx, dy = nose if p[1] > 0 else tail
        return p[0] - dx, p[1] - math.copysign(dy, p[1]), p[2]
    return edit


def crowned(spine, places, fall):
    out = []
    for keys in places:
        out.append([(y, x, float(z) - fall * (x / .45) ** 2) for (y, z), x in zip(spine, keys)])
    return out


HOOD_SPINE = [(1.75, .862), (1.42, .896), (1.10, .918), (.86, .934)]
HOOD_COLUMNS = crowned(HOOD_SPINE, [(0, 0, 0, 0), (.185, .200, .215, .225), (.340, .360, .380, .395), (.428, .455, .480, .498)], .022)

BODY = {
    "edit": cornered(19, (.027, .014), (.024, .013)),
    "stations": [1.74, 1.58, 1.41, 1.24, 1.07, .90, .74, .56, .34, .10, -.15, -.40, -.62, -.82, -1.02, -1.23, -1.44, -1.64],
    "cabin": (.74, -1.64),
    "arches": [FRONT_ARCH, REAR_ARCH],
    "fairing": .003,
    "side": [
        [(1.60, .838, .838), (1.30, .850, .858), (.85, .848, .878), (.30, .842, .894), (-.30, .844, .914), (-.85, .852, .942), (-1.24, .856, .960), (-1.55, .844, .970)],
        [(1.60, .870, .806), (1.30, .884, .826), (.85, .879, .846), (.30, .871, .862), (-.30, .873, .881), (-.85, .884, .909), (-1.24, .891, .926), (-1.55, .877, .936)],
        [(1.60, .892, .762), (1.30, .908, .778), (.85, .896, .790), (.30, .884, .802), (-.30, .886, .818), (-.85, .904, .843), (-1.24, .916, .858), (-1.55, .899, .866)],
        [(1.60, .908, .706), (1.30, .924, .718), (.85, .905, .722), (.30, .888, .730), (-.30, .891, .743), (-.85, .916, .765), (-1.24, .933, .780), (-1.55, .914, .786)],
        [(1.60, .916, .634), (1.30, .931, .644), (.85, .905, .642), (.30, .883, .646), (-.30, .886, .658), (-.85, .920, .680), (-1.24, .942, .695), (-1.55, .922, .700)],
        [(1.60, .919, .550), (1.30, .932, .556), (.85, .899, .548), (.30, .872, .548), (-.30, .875, .560), (-.85, .917, .584), (-1.24, .944, .600), (-1.55, .924, .606)],
        [(1.60, .919, .440), (1.30, .931, .440), (.85, .895, .426), (.30, .866, .424), (-.30, .869, .438), (-.85, .913, .466), (-1.24, .941, .484), (-1.55, .922, .496)],
        [(1.60, .918, .318), (1.30, .930, .312), (.85, .911, .300), (.30, .899, .304), (-.30, .902, .322), (-.85, .919, .350), (-1.24, .938, .368), (-1.55, .919, .384)],
        [(1.60, .913, .212), (1.30, .925, .208), (.85, .912, .202), (.30, .904, .202), (-.30, .906, .206), (-.85, .917, .214), (-1.24, .930, .222), (-1.55, .913, .240)],
        [(1.60, .895, .164), (1.30, .907, .162), (.85, .897, .160), (.30, .891, .160), (-.30, .893, .162), (-.85, .901, .166), (-1.24, .912, .172), (-1.55, .895, .190)],
        [(1.60, .825, .152), (1.30, .838, .150), (.85, .830, .148), (.30, .824, .148), (-.30, .826, .150), (-.85, .834, .154), (-1.24, .842, .160), (-1.55, .826, .180)],
    ],
    "nose": {"columns": FRONT_F, "bow": (3.0, 2.2), "rows": [
        (1.982, .814, .804, .806, 1.836),
        (2.016, .784, .772, .840, 1.850),
        (2.026, .742, .730, .866, 1.856),
        (2.030, .690, .678, .890, 1.858),
        (2.032, .630, .618, .904, 1.858),
        (2.040, .535, .528, .912, 1.858),
        (2.054, .425, .420, .915, 1.858),
        (2.068, .305, .302, .914, 1.858),
        (2.070, .214, .212, .907, 1.854),
        (2.052, .162, .161, .886, 1.844),
        (1.970, .150, .149, .820, 1.806)]},
    "tail": {"columns": REAR_F, "bow": (2.8, 2.2), "rows": [
        (-1.858, 1.006, .984, .806, -1.722),
        (-1.880, .980, .954, .834, -1.734),
        (-1.884, .908, .884, .858, -1.738),
        (-1.888, .832, .812, .878, -1.740),
        (-1.894, .750, .736, .892, -1.742),
        (-1.908, .655, .646, .900, -1.746),
        (-1.940, .545, .540, .902, -1.754),
        (-1.954, .415, .410, .898, -1.756),
        (-1.944, .300, .294, .886, -1.750),
        (-1.905, .222, .218, .862, -1.736),
        (-1.820, .206, .202, .792, -1.706)]},
    "top": [
        {"hood": HOOD_COLUMNS[0], "deck": [(-1.745, 0, 1.030)]},
        {"hood": HOOD_COLUMNS[1], "deck": [(-1.745, .200, 1.029)]},
        {"hood": HOOD_COLUMNS[2], "deck": [(-1.742, .380, 1.027)]},
        {"hood": HOOD_COLUMNS[3], "deck": [(-1.738, .480, 1.025)]},
        {"hood": [(1.75, .555, .832), (1.42, .580, .862), (1.10, .600, .885), (.78, .616, .908)], "deck": [(-1.722, .600, 1.018)]},
        [(1.75, .680, .826), (1.42, .700, .855), (1.10, .716, .880), (.74, .736, .904), (.30, .746, .916), (-.30, .748, .934), (-.85, .740, .958), (-1.24, .726, .976), (-1.64, .702, .992)],
        [(1.75, .775, .826), (1.42, .794, .854), (1.10, .800, .876), (.74, .802, .894), (.30, .800, .904), (-.30, .802, .923), (-.85, .806, .948), (-1.24, .802, .966), (-1.64, .780, .978)],
    ],
    "cowl": (.83, .74, 2.4),
    "deck": (-1.738, -1.64, 3.2),
    "roof": {"columns": (0, .27, .52, .74, .90, 1), "arc": 2.7, "bow": 2.6,
             "rail": [(.235, .616, 1.334), (-.15, .636, 1.374), (-.56, .638, 1.380), (-.97, .626, 1.358), (-1.36, .604, 1.312)],
             "spine": [(.320, 1.376), (-.10, 1.422), (-.55, 1.434), (-1.00, 1.416), (-1.46, 1.370)]},
    "glass": {"front": (.05, .34, .68, .94), "rear": (.05, .34, .68, .94), "front_bulge": .010, "rear_bulge": .006, "side_bulge": .008, "rear_out": (0, -.8, .5)},
    "creases": [
        ("side", 1, [(1.9, 1.4), (1.5, 2.4), (-1.5, 2.4), (-1.8, 1.6)]),
        ("side", 7, [(1.4, 0), (1.0, 2.4), (-1.0, 2.4), (-1.4, 0)]),
        ("nose", 1, [(0, 2.0), (1, 1.4)]),
        ("tail", 1, [(0, 2.2), (1, 1.6)]),
        ("tail", 6, 2.0),
        ("top", 3, [(2.0, 1.6), (1.1, 2.0), (.85, .8), (.7, 0)]),
        ("roof", 5, 1.6), ("tailgate", 0, 1.8), ("header", 0, .8), ("corner", 1, 1.8), ("corner", 0, .8),
    ],
}

DECK = Flat(0, 1, 2, .97, 1.30)
HOOD = Flat(0, 1, 2, .70, 1.10)
NOSE = Radial(.40, 1.45, 1, .30, .92, .12, .86)
TAIL = Radial(.40, -1.40, -1, .30, .92, .18, .975)
BACK = Flat(0, 2, 1, -1.30, -2.20)

HEAD = Lens(NOSE, smooth(polar([(4, .648), (24, .650), (44, .660), (63, .682)])), smooth(polar([(6, .732), (24, .735), (44, .741), (61.5, .749)])), .012)
BRACKET = rounded(polar([(30, .904, .012), (61, .896, .030), (55, .590, .030), (28, .586, .012), (29, .644, .012), (43.5, .648, .022), (47, .838, .022), (30, .842, .012)]), .012, 5)
BRACKET_LINE = rounded(polar([(31.5, .873), (54.2, .867, .034), (49.6, .618, .034), (30, .615)]), .03, 7, closed=False)
MOUTH = rounded(full([(0, .606), (.505, .606, .035), (.560, .470, .05), (.505, .222, .035), (0, .222)]), .03, 5)
DUCT = rounded(polar([(35, .602), (51, .606), (53, .420, .1), (51, .236), (38, .232), (40, .420, .1)]), .016, 5)
GLASS_BASE = smooth([(0, .788), (.25, .778), (.47, .745), (.672, .688)], 6)
SCREEN = full(joined([GLASS_BASE, smooth([(.672, .688), (.622, .47), (.566, .262)], 5), smooth([(.566, .262), (.32, .322), (0, .342)], 6)], (.022, .030), False))
SIDEGLASS = joined([smooth([(.560, .940), (.390, 1.115), (.215, 1.290), (-.12, 1.340), (-.50, 1.350), (-.88, 1.335), (-1.12, 1.308)], 7),
                    [(-1.12, 1.308), (-1.235, 1.060)], [(-1.235, 1.060), (-1.090, .980)], smooth([(-1.090, .980), (-.60, .958), (-.05, .940), (.560, .926)], 6)], (.040, .030, .030, .016))
HATCH = rounded(full([(0, 1.050), (.606, 1.050, .05)] + smooth([(.556, 1.298), (.30, 1.317), (.12, 1.3215), (0, 1.322)], 4)), .04, 5)
VENT = [(.150, 1.560), (.372, 1.530), (.392, 1.290), (.176, 1.312)]
FENDER = [(.900, .690), (.762, .690), (.706, .474), (.806, .474)]
DIFFUSER = rounded(full([(0, .405), (.500, .405, .03), (.560, .440, .03), (.720, .440, .035), (.752, .330, .03), (.700, .08), (0, .08)]), .02, 5)
PLATE = rounded(full([(0, .716), (.270, .716), (.262, .604), (0, .604)]), .014, 5)


def cuts():
    door = rounded([(.690, .930), (.668, .850, .10), (.664, .700, .20), (.660, .420, .2), (.630, .232, .06), (-.430, .232, .08), (-.560, .420, .15), (-.590, .700, .15), (-.640, .975)], .1, 6, closed=False)
    fuel = rounded([(-1.33, .955), (-1.33, .885), (-1.44, .885), (-1.44, .955)], .02, 6)
    lead = smooth([(-.05, 1.950), (.20, 1.946), (.42, 1.925), (.60, 1.874), (.680, 1.836)], 5)
    bonnet = joined([lead, smooth([(.680, 1.836), (.707, 1.655), (.7235, 1.305), (.733, 1.00), (.728, .72)], 5)], .030, False)
    cowl = full([(x, y + .036) for x, y in GLASS_BASE] + GLASS_BASE[::-1])
    return [
        pocket("lamp", NOSE, HEAD.outline(), .058, "gloss", "gloss", cover=True),
        pocket("tail", TAIL, BRACKET, .016, "gloss", "ruby"),
        pocket("mouth", FRONT, MOUTH, .135, "dark", "dark", lip=.014),
        pocket("duct", NOSE, DUCT, .080, "gloss", "dark", lip=.014),
        pocket("vent", TOP, rounded(VENT, .018, 5), .045, "gloss", "dark", lip=.006),
        pocket("fender", SIDE, rounded(FENDER, .014, 5), .035, "gloss", "dark", lip=.006),
        pocket("diffuser", REAR, DIFFUSER, .085, "dark", "dark"),
        pocket("plate", REAR, PLATE, .018, "paint", "paint"),
        pane("dlo", SIDE, SIDEGLASS, .015, pillars=[((-.545, .90), (-.600, 1.40))], split=.052),
        pane("screen", TOP, SCREEN, .024),
        pane("hatch", BACK, HATCH, .020),
        pocket("cowl", TOP, cowl, .010, "dark", "dark"),
        seam("door", SIDE, door, .005),
        seam("fuel", SIDE, fuel, .0045, True, side=1),
        seam("bonnet", HOOD, bonnet, .005),
        seam("bumper", SIDE, [(1.800, .700), (1.560, .620)], .005),
        seam("gate", BACK, smooth([(.648, 1.005), (.632, 1.060), (.604, 1.19), (.580, 1.312)], 5), .005),
        seam("gate_deck", DECK, [(.647, -1.668), (.652, -1.760), (.652, -1.900)], .005),
        seam("gate_low", REAR, rounded([(.652, .990), (.640, .720, .2), (.608, .520, .05), (-.05, .520)], .05, 7, closed=False), .005),
        seam("bumper_rear", SIDE, [(-1.810, .640), (-1.640, .560), (-1.500, .520)], .005),
    ]


def bead(car, frame, poly, r, look="paint", lift=0.0):
    ring = [car.on(frame, q, lift)[0] for q in poly]
    keep = [p for i, p in enumerate(ring) if (p - ring[i - 1]).length > 2e-4]
    car.put(look, *tube(keep, r, 6, closed=True), angle=80, mirror=True)


def slab(outer, holes, x0, x1, bevel=.002):
    loops = [outer] + list(holes)
    middle = (x0 + x1) / 2
    verts, faces, starts = [], [], []
    for n, loop in enumerate(loops):
        starts.append(len(verts))
        inner = parts.trim.inset(loop, bevel if n == 0 else -bevel)
        for x, line in ((x0, inner), (x0 + bevel, loop), (x1 - bevel, loop), (x1, inner)):
            verts += [Vector((x, a, b)) for a, b in line]
    centre = lambda f: sum((verts[i] for i in f), Vector()) / len(f)
    for start, loop in zip(starts, loops):
        m = len(loop)
        for r in range(3):
            faces += [[start + r * m + i, start + r * m + (i + 1) % m, start + (r + 1) * m + (i + 1) % m, start + (r + 1) * m + i] for i in range(m)]
    index = [s + i for s, l in zip(starts, loops) for i in range(len(l))]
    top = [s + 3 * len(l) + i for s, l in zip(starts, loops) for i in range(len(l))]
    flat = [[Vector((a, b, 0)) for a, b in parts.trim.inset(l, bevel if n == 0 else -bevel)] for n, l in enumerate(loops)]
    for t in tessellate_polygon(flat):
        faces += [[index[i] for i in t], [top[i] for i in t]]
    solid = []
    for f in faces:
        n = (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[0]])
        c = centre(f)
        if abs(n.normalized().x) > .5:
            good = n.x * (c.x - middle) > 0
        else:
            probe = c + n.normalized() * .0006
            good = not parts.trim.contains(outer, (probe.y, probe.z)) or any(parts.trim.contains(h, (probe.y, probe.z)) for h in holes)
        solid.append(f if good else f[::-1])
    return verts, solid


def tip(car, x, z, size, shape="round", squash=1.0, stick=.030, wall=.009, look="metal", tilt=0.0, count=44):
    y = car.skin.on(REAR, (x, z))[0].y - stick
    ring = lambda off, d: [Vector((x + a, y + d, z + b)) for a, b in parts.ring_points(shape, 2 * (size - off), 2 * (size * squash - off), count, tilt)]
    t = wall / 2
    levels = [(.006, .150), (.0015, .045), (0, t * 1.2)] + [(t - t * math.cos(a), t * 1.2 - t * 1.2 * math.sin(a)) for a in (.5, 1.05, 1.57, 2.09, 2.64)] + [(wall, t * 1.4), (wall + .0045, .022), (wall + .0070, .058)]
    v, f = sweep([ring(*l) for l in levels], caps=False)
    car.put(look, *parts._face(v, f, Vector((0, -1, 0)), 5 * count), angle=60, mirror=True)
    v = ring(wall + .0066, .056)
    v, f = parts._face(v, [list(range(count))], Vector((0, -1, 0)), 0)
    car.put("bore_r", v, f, 60)
    car.put("bore_l", [Vector((-p.x, p.y, p.z)) for p in v], [k[::-1] for k in f], 60)


def tray(car, rear, half=.520, high=.300):
    arch = car.arches[-1]
    hy, hz = arch.hub
    low = car.skin.hem(hy)[1] - .003
    edge = hy - arch.radius - .028
    foot = hy - math.sqrt((arch.radius + .024) ** 2 - (hz - low) ** 2) - .004
    for spans in (((hy + arch.radius, half, high), (foot, half, high)), [(foot, None, low + .006)] + [(edge + (rear - edge) * i / 6, None, high) for i in range(7)]):
        rows = []
        for y, w, top in spans:
            x, z = car.skin.hem(y)
            w = w or x - .010
            f = min(1, max(0, (edge - y) / .16))
            b = low + (max(low, z) - low) * f * f
            rows.append([Vector((-w, y, b)), Vector((w, y, b)), Vector((w, y, top)), Vector((-w, y, top))])
        car.put("dark", *outward(*sweep(rows)), angle=20)


def shelves(car, ahead=.10, behind=.035):
    for key, s, reach in (("cowl", 1, ahead), ("deck", -1, behind)):
        yc, yp, power = car.body[key]
        edge = sorted(car.body["top"][5])
        w = parts.trim.lerp1([k[0] for k in edge], [k[1] for k in edge], yp)
        verts, faces = [], []
        for i in range(17):
            x = (w - .015) * (i / 8 - 1)
            line = yc - (yc - yp) * (abs(x) / w) ** power
            cap = car.under(x, line + s * .030, 9, .006)
            spots = [(yp - s * .06) * (1 - f) + (line + s * reach) * f for f in (0, .3, .6, .8, 1)]
            row = [Vector((x, y, min(cap, car.under(x, y, 9, .006)))) for y in spots]
            verts += row + [row[-1] - UP * .16]
        for i in range(16):
            faces += [[6 * i + j, 6 * i + 6 + j, 6 * i + 7 + j, 6 * i + 1 + j] for j in range(5)]
        for part, way in (([f for k, f in enumerate(faces) if k % 5 < 4], UP), (faces[4::5], Vector((0, -s, 0)))):
            car.put("dark", *parts._face(verts, part, way, len(part) // 2), angle=60)


def flare(car, arch, x0, wide=.060, look="paint", start=-29, end=209):
    rows = []
    count = 52
    for i in range(count + 1):
        q = math.radians(start + (end - start) * i / count)

        def spot(e):
            y, z = arch.at(q, e)
            return y, max(z, car.skin.hem(y)[1] + .006)

        base = lambda e: car.on(SIDE, spot(e))[0].x
        draft = .34 + .30 * abs(math.cos(q)) ** 2
        e1 = wide + .0075
        for _ in range(4):
            e1 = wide + .0075 + min(.042, draft * (x0 - .009 - base(e1)))
        b = base(e1)
        line = [(-.0045, base(.004) - .052), (-.0045, x0 - .0065), (-.0022, x0 - .0018), (.0026, x0), (wide * .5, x0 + .0012), (wide, x0),
                (wide + .0036, x0 - .0012), (wide + .0062, x0 - .0044), (wide + .0075, x0 - .009),
                (e1 - (e1 - wide - .0075) * .013 / max(.02, x0 - .009 - b), b + .013), (e1 + .0016, b + .0056), (e1 + .0065, base(e1 + .0065) + .0012), (e1 + .0110, base(e1 + .0110) - .0030)]
        if look != "paint":
            line = line[:9] + [(wide + .0075, base(wide + .0075) - .008)]
        rows.append([Vector((x, *spot(e))) for e, x in line])
    v, f = outward(*sweep(rows))
    m = len(rows[0])
    f = [k for k in f if len(k) > 4 or not {k[0] % m, k[1] % m} == {0, m - 1}]
    car.put(look, v, f, angle=38, mirror=True)


def vent_blades(car, frame, quad, count, look="gloss", sink=.007, chord=.030, height=.0045, tilt=28, gap=.004):
    a, b, c, d = (Vector(q) for q in quad)
    for i in range(count):
        f = (i + .5) / count
        p, q = a.lerp(d, f), b.lerp(c, f)
        k = (q - p).normalized() * gap
        p, q = p + k, q - k
        chain = car.path(frame, [tuple(p.lerp(q, j / 4)) for j in range(5)], -sink)
        t = (chain[-1][0] - chain[0][0]).normalized()
        across = chain[0][1].cross(t).normalized()
        car.put(look, *parts.blade(chain, chord, height, across if across.z >= 0 else -across, math.radians(tilt)), angle=45, mirror=True)


def boss(car, frame, poly, high, look, soft=.0025, angle=40):
    rings = [[car.on(frame, q, d)[0] for q in line] for line, d in ((poly, -.003), (poly, high - soft), (inset(poly, soft * .4), high - soft * .3), (inset(poly, soft), high))]
    m = len(poly)
    verts = [p for r in rings for p in r]
    faces = [[k * m + i, k * m + (i + 1) % m, (k + 1) * m + (i + 1) % m, (k + 1) * m + i] for k in range(3) for i in range(m)] + [[3 * m + i for i in range(m)]]
    n = car.on(frame, poly[0])[1]
    car.put(look, *parts._face(verts, faces, n, len(faces) - 1), angle=angle, mirror=True)


def light_pod(car):
    y0, z0, half, soft = 1.842, .902, .500, .030
    back = lambda x: y0 - .050 * (abs(x) / half) ** 2.2
    xs = [half - soft + soft * math.sin(math.pi / 2 * i / 6) for i in range(1, 7)]
    xs = [-x for x in xs[::-1]] + [(half - soft) * (i / 10 - 1) for i in range(21)] + xs
    rows = []
    for x in xs:
        t = max(0, abs(x) - (half - soft)) / soft
        c = soft * (1 - math.sqrt(max(0, 1 - t * t)))
        y = back(x)
        deck = lambda yy: car.on(TOP, (abs(x), yy), -.008)[0].z
        front, rear, top = y + .022 - c, y - .165 + c, z0 + .056 - c
        rows.append([Vector((x, *q)) for q in ((front, deck(front)), (front, z0 - .030), (front - .002, top - .022), (front - .008, top - .009), (front - .020, top - .001), (front - .040, top), (front - .075, top - .006),
                                              (rear + .020, max(deck(rear) + .020, z0 - .020 - c)), (rear + .005, max(deck(rear) + .012, z0 - .034 - c)), (rear, deck(rear)))])
    car.put("gloss", *outward(*sweep(rows)), angle=50)
    base = [r[0] + Vector((0, .002, .009)) for r in rows] + [r[-1] + Vector((0, -.002, .009)) for r in rows[::-1]]
    car.put("dark", *tube(base, .0055, 6, closed=True), angle=80)
    for x in (.125, .345):
        lamp(car, Vector((x, back(x) + .056, z0 + .001)), .079)
    for x in (.235, .440):
        spot = (x, back(x) - .188)
        boss(car, TOP, [(spot[0] + a, spot[1] + b) for a, b in road.box_ring(.034, .062, .008, 3)], .006, "metal")
        p = car.on(TOP, spot, .006)[0]
        v, f = block((.022, .040, .014), p + Vector((0, .010, .006)), bevel=.004)
        car.put("dark", v, f, 40, mirror=True)


def lamp(car, centre, r):
    m = facing(centre, Vector((0, 1, 0))) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
    put = lambda look, profile, n, angle: car.put(look, *outward_lathe(profile, n, m), angle=angle, mirror=True)
    put("dark", [(-.075, r * .50), (-.045, r * .90), (-.004, r), (.020, r), (.024, r * .965), (.022, r * .915), (.012, r * .900)], 40, 40)
    put("metal", [(.012, r * .900), (.008, r * .885), (-.004, r * .790), (-.006, r * .770), (-.022, r * .440), (-.030, r * .330)], 40, 28)
    put("lamp", [(-.030, r * .36), (-.012, r * .34), (-.004, r * .24), (-.002, 0)], 28, 60)
    put("cover", [(.0125, r * .905), (.018, r * .60), (.020, 0)], 28, 60)
    c = Vector(centre) + Vector((0, .0175, 0))
    for d in (Vector((1, 0, 0)), Vector((-1, 0, 0)), UP, -UP):
        a, b = c + d * r * .90 - Vector((0, .004, 0)), c + d * r * .30 + Vector((0, .002, 0))
        car.put("dark", *tube([a, a.lerp(b, .5) + Vector((0, .002, 0)), b], .0028, 6), angle=60, mirror=True)
    car.put("dark", *tube([c + Vector((r * .32 * math.cos(a), .0015, r * .32 * math.sin(a))) for a in (math.tau * i / 24 for i in range(24))], .0026, 6, closed=True), angle=60, mirror=True)
    for i in range(6):
        a = math.tau * (i + .5) / 6
        q = Vector(centre) + Vector((r * .955 * math.cos(a), .0225, r * .955 * math.sin(a)))
        n = facing(q, Vector((0, 1, 0))) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
        car.put("metal", *outward_lathe([(-.002, .0032), (.0008, .0032), (.0014, .0022), (.0014, 0)], 6, n), angle=25, mirror=True)


def foil(chord, thick):
    return [(c * chord, t * thick) for c, t in ((0, 0), (.02, .34), (.08, .62), (.22, .92), (.42, 1.0), (.66, .78), (.86, .42), (1.0, .10), (1.0, -.04), (.80, -.10), (.50, -.34), (.22, -.46), (.06, -.30))]


def plane(car, y, z, half, chord, thick, angle, look):
    a = math.radians(angle)
    rows = []
    for i in range(17):
        u = i / 8 - 1
        dip = .012 * (1 - abs(u) ** 2.4)
        rows.append([Vector((half * u, y - c * math.cos(a) - t * math.sin(a), z - dip + c * math.sin(a) + t * math.cos(a))) for c, t in foil(chord, thick)])
    car.put(look, *outward(*sweep(rows)), angle=40)


def aero(car):
    half, y, z = .655, -1.318, 1.586
    plane(car, y, z, half, .235, .026, 5, "gloss")
    plane(car, y - .222, z + .046, half, .135, .018, 27, "accent")
    outer = rounded([(y + .030, z - .010, .03), (y - .010, z + .044, .05), (y - .190, z + .066, .06), (y - .300, z + .128, .02), (y - .356, z + .128, .018), (y - .345, z - .020, .03), (y - .262, z - .068, .04), (y - .060, z - .056, .05)], .03, 5)
    slots = [rounded(q, .0075, 3) for q in ([(y - .110, z - .038), (y - .240, z - .046), (y - .240, z - .030), (y - .110, z - .022)], [(y - .258, z + .092), (y - .330, z + .110), (y - .330, z + .094), (y - .258, z + .076)])]
    v, f = slab(outer, slots, half - .002, half + .006, .002)
    car.put("gloss", v, f, angle=30, mirror=True)
    car.put("gloss", *tube([Vector((half + .004, a, b)) for a, b in outer], .0052, 6, closed=True), angle=70, mirror=True)
    x = .365
    foot = car.on(TOP, (x, y - .050), 0)[0]
    rows = []
    section = [(0, 0), (.05, .55), (.16, .90), (.34, 1.0), (.62, .70), (.86, .30), (1.0, 0), (.86, -.30), (.62, -.70), (.34, -1.0), (.16, -.90), (.05, -.55)]
    for i in range(9):
        k = i / 8
        h = foot.z - .010 + (z + .006 - foot.z + .010) * k
        chord = .150 - .030 * math.sin(math.pi * k) + .020 * k
        front = y + .070 - .050 * k ** 1.4
        rows.append([Vector((x + .007 * t, front - c * chord, h)) for c, t in section])
    car.put("gloss", *outward(*sweep(rows)), angle=50, mirror=True)
    boss(car, TOP, [(x + p, y - .004 + q) for p, q in road.box_ring(.066, .190, .018, 4)], .0060, "gloss")
    for dx, dy in ((.020, .074), (-.020, .074), (.020, -.082), (-.020, -.082)):
        p, n = car.on(TOP, (x + dx, y + dy), .005)
        m = facing(p, n) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
        car.put("metal", *outward_lathe([(-.001, .0062), (.0030, .0062), (.0042, .0045), (.0042, 0)], 8, m), angle=25, mirror=True)


def sills(car):
    a, b = .905, -.835
    for low, thick, out, look in ((.128, .020, .024, "dark"), (.082, .013, .056, "dark")):
        rows = []
        for i in range(29):
            f = i / 28
            y = a + (b - a) * f
            x = car.skin.on(SIDE, (y, .200))[0].x
            k = min(1, .35 + f / .10) if out > .03 else 1
            kick = max(0, (f - .84) / .16) ** 1.6 * (.072 if out > .03 else 0)
            t = thick
            o = x + out * k
            rows.append([Vector((px, y, low + kick * min(1, max(0, (px - x + .02) / .05)) + pz)) for px, pz in
                         ((o - .006, 0), (o - .001, t * .25), (o, t * .6), (o - .004, t), (o - .020, t * 1.05), (x - .030, t), (x - .100, t), (x - .100, 0), (x - .030, 0))])
        car.put(look, *outward(*sweep(rows)), angle=40, mirror=True)
    for y in (.62, .15, -.32):
        x = car.skin.on(SIDE, (y, .200))[0].x
        v, f = block((.040, .012, .046), (x + .004, y, .112), bevel=.003)
        car.put("metal", v, f, 40, mirror=True)
    for i in range(3):
        y = -.46 - .085 * i
        x = car.skin.on(SIDE, (y - .04, .215))[0].x
        shape = rounded([(y, .094, .004), (y - .020, .200, .012), (y - .058, .236 + .012 * i, .010), (y - .072, .236 + .012 * i, .004), (y - .060, .094, .004)], .01, 3)
        v, f = slab(shape, [], x + .020, x + .027, .0014)
        car.put("gloss", v, f, angle=30, mirror=True)


def flaps(car):
    for arch, x1, depth in ((FRONT_ARCH, FLARE[0] - .012, .070), (REAR_ARCH, FLARE[1] - .012, .150)):
        y = arch.hub[0] - arch.radius + (.006 if arch is FRONT_ARCH else .010)
        x0, top = x1 - .225, .245
        low = .150 - depth if arch is FRONT_ARCH else .070
        rows = []
        for j in range(9):
            f = j / 8
            z = low + (top - low) * f
            yy = y - .030 * (1 - f) ** 1.8
            cut = .020 * max(0, 1 - f * 6) ** 2
            rows.append([Vector((a, yy + d, z)) for a, d in ((x0 + cut, -.003), (x0 + .002 + cut, -.0035), (x1 - .002 - cut, -.0035), (x1 - cut, -.003), (x1 - cut, .003), (x1 - .002 - cut, .0035), (x0 + .002 + cut, .0035), (x0 + cut, .003))])
        car.put("dark", *outward(*sweep(rows)), angle=40, mirror=True)
        v, f = block((.205, .006, .020), ((x0 + x1) / 2, y - .0075, .150), bevel=.002)
        car.put("metal", v, f, 40, mirror=True)
        for k in (-1, 0, 1):
            m = Matrix.Translation(((x0 + x1) / 2 + k * .078, y - .0105, .150)) @ Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "Z")
            car.put("dark", *outward_lathe([(-.001, .0065), (.0035, .0065), (.0045, .0045), (.0045, 0)], 6, m), angle=25, mirror=True)
    y = REAR_ARCH.hub[0] - REAR_ARCH.radius + .010
    for side in (1, -1):
        m = facing(Vector((side * (FLARE[1] - .125), y - .0245, .104)), Vector((0, -1, .20)))
        car.put("accent", *letters("YUNXIN", .036, .0012, m, 1.1), angle=30)


def strap(car, frame, x, z, s):
    p, n = car.on(frame, (x, z))
    base = facing(p + Vector((0, s * .001, 0)), Vector((0, s, n.z)).normalized())
    v, f = block((.052, .040, .006), (0, 0, .001), bevel=.002)
    car.put("metal", [base @ q for q in v], f, 40)
    loop = [(.002, .010), (.016, .012), (.027, .004), (.029, -.012), (.024, -.030), (.012, -.036), (.004, -.026), (.003, -.010)]
    path = smooth([(a, b) for a, b in loop], 3)
    rows = [[base @ Vector((w, b + sign * t[1], a + sign * t[0])) for sign, w in ((1, -.015), (1, .015), (-1, .015), (-1, -.015))] for (a, b), t in
            (((a, b), ((path[max(i - 1, 0)][1] - path[min(i + 1, len(path) - 1)][1]) * .0018 / max(1e-6, math.dist(path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)])),
                       (path[min(i + 1, len(path) - 1)][0] - path[max(i - 1, 0)][0]) * .0018 / max(1e-6, math.dist(path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)])))) for i, (a, b) in enumerate(path))]
    car.put("accent", *outward(*sweep(rows)), angle=50)
    car.put("metal", *tube([base @ Vector((-.021, .004, .004)), base @ Vector((.021, .004, .004))], .006, 8), angle=60)


def core(car):
    y, z0, z1, half = 1.950, .246, .520, .400
    v, f = block((2 * half, .030, z1 - z0), (0, y - .020, (z0 + z1) / 2), bevel=.003)
    car.put("dark", v, f, 30)
    count = 7
    pitch = (z1 - z0) / count
    for i in range(count + 1):
        v, f = block((2 * half, .010, .0105), (0, y, z0 + pitch * i), bevel=.0025)
        car.put("metal", v, f, 40)
    verts, faces = [], []
    n = 58
    for i in range(n):
        x = -half + 2 * half * (i + .5) / n
        for k in range(count):
            a, b = z0 + pitch * k + .004, z0 + pitch * (k + 1) - .004
            s = .0032 if (i + k) % 2 else -.0032
            c = len(verts)
            verts += [Vector((x - .0024 - s, y - .003, a)), Vector((x + .0024 - s, y - .003, a)), Vector((x + .0024 + s, y - .003, b)), Vector((x - .0024 + s, y - .003, b))]
            faces.append([c + 1, c, c + 3, c + 2])
    car.put("metal", verts, faces, angle=10)
    v, f = block((.070, .060, z1 - z0 + .024), (half + .032, y - .012, (z0 + z1) / 2), bevel=.016, segments=2)
    car.put("metal", v, f, 50, mirror=True)


def spectacles(car):
    ring = lambda q, w, h, r, n=9: [(q[0] + a, q[1] + b) for a, b in road.box_ring(w, h, r, n)]
    mid = lambda u: HEAD.at(u, .5)
    size = .064
    spots = (.17, .47)
    for u in spots:
        q = mid(u)
        poly = ring(q, size, size, .014)
        chain = [car.on(NOSE, p, -.010) for p in poly]
        chain.append(chain[0])
        chain.append(chain[1])
        car.put("lamp", *strip(chain, .0085, .010, .0014), angle=50, mirror=True)
        parts.projector(car, HEAD, u, .5, .0225, .034, halo=False)
        for k, d in ((.86, .016), (.74, .024)):
            chain = [car.on(NOSE, p, -d) for p in ring(q, size * k, size * k, .012, 6)]
            chain += chain[:2]
            car.put("metal" if k > .8 else "optics", *strip(chain, .0045, .010, .001), angle=50, mirror=True)
    step = (size / 2 + .0015) / math.dist(HEAD.at(0, .5), HEAD.at(1, .5))
    for a, b in ((spots[0] + step, spots[1] - step), (spots[1] + step, .975)):
        parts.light(car, HEAD, [HEAD.at(a + (b - a) * i / 14, .5) for i in range(15)], .0085, .010, raw=True)


def dress(car):
    flare(car, FRONT_ARCH, FLARE[0])
    flare(car, REAR_ARCH, FLARE[1])
    spectacles(car)
    line = car.path(TAIL, BRACKET_LINE, -.0050)
    car.put("tail", *strip(line, .021, .010, .0022), angle=50, mirror=True)
    core(car)
    parts.fin(car, NOSE, polar([(44.5, .246), (46.5, .420), (43.2, .596)]), .046, .012, .016, "gloss")
    parts.grille(car, NOSE, inset(DUCT, .002), "hex", .040, sink=.060, width=.0055)
    vent_blades(car, TOP, VENT, 5)
    bead(car, TOP, rounded(VENT, .018, 5), .0024)
    vent_blades(car, SIDE, FENDER, 5, sink=.006, chord=.030)
    parts.splitter(car, .098, .034, .014, edge=None)
    sills(car)
    parts.diffuser(car, (.10, .24, .38), .400, .150, blade=.42, look="dark")
    parts.slats(car, REAR, full([(0, .400), (.500, .400), (.500, .200), (0, .200)]), (.372, .334, .296), .050, .008, .018, "gloss", 4, grow=.004)
    bead(car, REAR, [(.612 + a, .352 + b) for a, b in road.box_ring(.158, .130, .034, 6)], .0045, "gloss", -.030)
    tip(car, .612, .352, .062, "rect", .78, .024, .011)
    tray(car, -1.80)
    shelves(car)
    parts.plate(car, .660, (.44, .092))
    parts.badge(car, REAR, (0, .845), .046, "slash", lift=.002)
    parts.badge(car, FRONT, (0, .672), .058, "letters", lift=.002, look="gloss")
    strap(car, FRONT, .330, .186, 1)
    strap(car, REAR, -.400, .455, -1)
    parts.scoop(car, .150, .320, .420, .062, "paint")
    parts.mirror(car, .575, .918, out=.165, lift=.085, size=(.175, .115, .125), style="block", look="paint")
    parts.wipers(car)
    parts.stop(car, BACK, [(.014 * i, 1.346) for i in range(10)], .010)
    parts.handle(car, -.340, .832, .185, .024, .015, look="gloss")
    parts.cabin(car, (.37, -.20), 1, insert="accent")
    light_pod(car)
    aero(car)
    flaps(car)


def gravel_tyre(w):
    tall, count = .0115, 28
    h, r, rim = w.half, w.radius - tall, w.rim
    s = r - rim
    w.ring("tyre", [(-h * .82, rim - .004), (-h * .98, rim + s * .35), (-h * .96, r - s * .16), (-h * .84, r), (h * .84, r), (h * .93, r - s * .07), (h * .975, r - s * .20),
                    (h * .992, r - s * .40), (h, rim + s * .44), (h * .990, rim + s * .42), (h * .982, rim + s * .20), (h * .955, rim + s * .10), (h * .940, rim + .004), (h * .84, rim - .006)], 56, 50)
    verts, faces = [], []

    def lug(a, u0, u1, long, skew, drop=0.0):
        b = len(verts)
        for lift, inset in ((-.004, 0), (tall, .003)):
            for u, t in ((u0, 0), (u1, 0), (u1, 1), (u0, 1)):
                uu = u + math.copysign(inset / h, (u0 + u1) / 2 - u)
                da = (t * long + (inset if t == 0 else -inset)) / r + skew * (u - (u0 + u1) / 2)
                rr = r + lift - drop * max(0, abs(uu) - .78) / .22 * .010
                verts.append(Vector((h * uu, rr * math.cos(a + da), rr * math.sin(a + da))))
        faces.extend([[b + 4, b + 5, b + 6, b + 7]] + ([[b + 3, b + 2, b + 1, b]] if drop else []) + [[b + k, b + (k + 1) % 4, b + 4 + (k + 1) % 4, b + 4 + k] for k in range(4)])

    step = math.tau / count
    long = step * r * .60
    for i in range(count):
        a = i * step
        reach = .985 if i % 2 else 1.02
        lug(a, .56, reach, long, .04, 1)
        lug(a + step * .5, -reach, -.56, long, .04, 1)
        lug(a + step * .30, .05, .47, long, -.09)
        lug(a + step * .80, -.47, -.05, long, -.09)
    fixed = []
    for f in faces:
        n = (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[0]])
        c = sum((verts[i] for i in f), Vector()) / 4
        b = f[0] // 8 * 8
        m = sum((verts[b + k] for k in range(8)), Vector()) / 8
        fixed.append(f if n.dot(c - m) > 0 else f[::-1])
    w.put("tyre", verts, fixed, 80)


wheels.TYRES["gravel"] = gravel_tyre


def gravel(w):
    o = w.outer
    w.dish = o - .040
    face = lambda f: w.dish + .014 * f ** 2.2
    w.spokes(8, [(0, .044), (.40, .040), (.80, .050), (1, .072)], face, .032, end=w.rim - .016, bevel=.006, stations=(0, .20, .45, .70, .88, 1.0))
    w.ring("rim", [(o - .010, w.rim + .004), (o + .002, w.rim + .003), (o + .003, w.rim - .002), (o + .0025, w.rim - .010), (o - .001, w.rim - .013)], 64, 30)
    w.ring("spokes", [(o - .001, w.rim - .013), (o - .022, w.rim - .0165), (o - .034, w.rim - .019), (.02, w.rim - .024), (-w.half * .86, w.rim - .020), (-w.half * .87, w.rim)], 48, 32)
    w.centre(bolts=5, size=.066)


WHEELS = {"design": gravel, "tyre": "gravel", "rim": .632, "width": .238, "poke": -.050, "rotor": .74, "caliper": (168, 12), "looks": {"rim": "face"}, "rear": {"width": .248, "poke": -.050}}
