import math

from mathutils import Vector

import parts
from designs import trio_kit as kit
from surface import Arch
from trim import FRONT, REAR, SIDE, TOP, Flat, Lens, Radial, clip, full, inset, joined, pane, pocket, polar, rounded, seam, skin, smooth

FRONT_F = (0, .22, .40, .48, .66, .82, .93, 1)
REAR_F = (0, .20, .38, .52, .70, .84, .94, 1)
FRONT_ARCH = Arch((1.43, .355), .390, power=2.12, flare=0, drop=.10)
REAR_ARCH = Arch((-1.34, .365), .400, power=2.12, flare=0)


def DETAIL(x, y, z):
    if z < .20:
        return 1.2
    if z > 1.0 and -1.5 < y < .7:
        return .8
    if y > .7 and z > .80 and x < .80:
        return .13
    return .16


YS = (1.76, 1.43, 1.00, .50, 0, -.45, -.88, -1.34, -1.76)
XS = (.908, .936, .928, .912, .907, .922, .958, .978, .958)
ZS = (.866, .886, .899, .906, .908, .916, .950, .996, 1.000)
LOW = (.165, .162, .160, .160, .160, .160, .164, .176, .205)
IN = lambda a, b, c: (a, a, a * .55 + b * .45, b, b, b, b * .40 + c * .60, c, c)

BODY = {
    "stations": [1.92, 1.73, 1.54, 1.35, 1.16, .97, .80, .62, .40, .17, -.07, -.31, -.55, -.79, -1.02, -1.24, -1.45, -1.66, -1.84, -2.00],
    "cabin": (.62, -1.66),
    "arches": [FRONT_ARCH, REAR_ARCH],
    "side": kit.flank(YS, XS, ZS, LOW, [
        (0, 0), (.055, .006), (.16, IN(.008, -.003, .008)), (.30, IN(.010, -.004, .012)), (.43, IN(.011, .004, .014)),
        ((.57, .57, .58, .58, .58, .57, .56, .54, .53), IN(.010, .012, .014)), ((.70, .70, .70, .70, .70, .69, .68, .67, .67), IN(.008, -.026, .008)),
        (.86, IN(.004, -.024, .002)), (1, IN(-.010, -.016, -.014)), (1.02, IN(-.076, -.080, -.084))]),
    "nose": {
        "columns": FRONT_F,
        "bow": (3.4, 2.2),
        "rows": [
            (2.380, .834, .850, .864, 2.160),
            (2.392, .803, .816, .886, 2.170),
            (2.338, .768, .756, .902, 2.164),
            (2.318, .634, .650, .904, 2.152),
            (2.364, .590, .584, .918, 2.166),
            (2.374, .534, .500, .914, 2.168),
            (2.356, .420, .400, .910, 2.162),
            (2.344, .280, .280, .903, 2.158),
            (2.322, .165, .165, .884, 2.144),
            (2.248, .152, .152, .818, 2.104),
        ],
    },
    "tail": {
        "columns": REAR_F,
        "bow": (3.6, 2.4),
        "rows": [
            (-2.396, 1.074, 1.004, .872, -2.200),
            (-2.408, 1.048, .966, .892, -2.206),
            (-2.342, .970, .878, .906, -2.184),
            (-2.346, .800, .776, .904, -2.180),
            (-2.396, .742, .690, .920, -2.198),
            (-2.396, .636, .588, .915, -2.198),
            (-2.402, .528, .484, .908, -2.198),
            (-2.370, .360, .342, .898, -2.184),
            (-2.294, .218, .215, .876, -2.154),
            (-2.214, .205, .202, .812, -2.118),
        ],
    },
    "top": [
        {"hood": [(1.95, 0, .880), (1.60, 0, .906), (1.25, 0, .923), (.98, 0, .939), (.80, 0, .950)],
         "deck": [(-1.74, 0, 1.082), (-1.95, 0, 1.064), (-2.20, 0, 1.060)]},
        {"hood": [(1.95, .200, .879), (1.60, .206, .905), (1.25, .212, .922), (.98, .218, .938), (.79, .222, .950)],
         "deck": [(-1.74, .170, 1.082), (-1.95, .172, 1.064), (-2.20, .174, 1.060)]},
        {"hood": [(1.95, .346, .875), (1.60, .362, .901), (1.25, .378, .917), (.98, .390, .933), (.77, .398, .947)],
         "deck": [(-1.73, .330, 1.081), (-1.95, .335, 1.063), (-2.20, .340, 1.059)]},
        {"hood": [(1.95, .404, .853), (1.60, .424, .877), (1.25, .444, .898), (.98, .458, .920), (.75, .466, .937)],
         "deck": [(-1.72, .450, 1.078), (-1.95, .455, 1.061), (-2.20, .460, 1.056)]},
        {"hood": [(1.95, .566, .858), (1.60, .586, .879), (1.25, .604, .896), (.98, .616, .917), (.70, .626, .937)],
         "deck": [(-1.70, .550, 1.072), (-1.95, .585, 1.055), (-2.20, .610, 1.049)]},
        [(1.95, .712, .866), (1.60, .738, .889), (1.25, .752, .904), (.90, .758, .920), (.62, .762, .933), (.17, .768, .944), (-.31, .766, .955),
         (-.79, .740, .990), (-1.24, .684, 1.038), (-1.66, .634, 1.062), (-1.95, .690, 1.047), (-2.12, .722, 1.041)],
        [(1.95, .812, .866), (1.60, .840, .891), (1.25, .850, .904), (.90, .846, .915), (.62, .842, .921), (.17, .840, .927), (-.31, .844, .938),
         (-.79, .860, .970), (-1.24, .874, 1.012), (-1.66, .862, 1.028), (-1.95, .840, 1.026)],
    ],
    "cowl": (.80, .62, 2.2),
    "deck": (-1.74, -1.66, 2.2),
    "roof": {
        "rail": [(-.02, .592, 1.262), (-.28, .612, 1.290), (-.56, .614, 1.294), (-.84, .600, 1.276), (-1.12, .562, 1.232)],
        "spine": [(.10, 1.304), (-.17, 1.338), (-.46, 1.348), (-.77, 1.334), (-1.08, 1.288)],
        "arc": 2.6, "bow": 2.6,
    },
    "glass": {"front": (.05, .34, .68, .93), "rear": (.06, .35, .70, .94), "front_bulge": .012, "rear_bulge": .008, "side_bulge": .012},
    "sculpt": [kit.flush(FRONT_ARCH, .946, .160, ahead=.014, behind=.012), kit.flush(REAR_ARCH, .990, .180, ahead=.014, behind=.014)],
    "creases": [
        ("side", 0, 2.8),
        ("side", 5, [(-2.2, 0), (-1.75, 1.4), (-1.0, 1.4), (-.55, 2.6), (.9, 2.6), (1.15, 0)]),
        ("nose", 0, [(0, 2.8), (.8, 2.8), (1, 2.6)]),
        ("nose", 1, [(0, 2.6), (.75, 2.4), (1, .6)]),
        ("nose", 4, [(0, 2.6), (.75, 2.4), (1, 1.8)]),
        ("nose", 8, 1.6),
        ("tail", 0, 2.8),
        ("tail", 1, [(0, 2.6), (.8, 2.4), (1, .6)]),
        ("tail", 4, [(0, 2.4), (.85, 2.2), (1, 1.8)]),
        ("side", 4, [(-2.25, 1.8), (-2.0, 1.2), (-1.80, 0), (1.72, 0), (1.95, 1.2), (2.2, 1.8)]),
        ("tail", 6, [(0, 2.4), (.85, 2.0), (1, 1.0)]),
        ("top", 2, [(2.3, 1.6), (1.9, 2.4), (.95, 2.4), (.78, 1.6), (.66, 0)]),
        ("top", 3, [(2.3, 1.0), (1.9, 1.6), (.95, 1.5), (.78, .8), (.66, 0)]),
    ],
}

HOOD = Flat(0, 1, 2, .700, 1.10)
DECK = Flat(0, 1, 2, .985, 1.30)
NOSE = Radial(.30, 1.55, 1, .42, .98, .10, .84)
SLOT = full(joined([[(0, .776), (.40, .776), (.838, .776)], [(.838, .776), (.806, .642)], [(.806, .642), (.40, .632), (0, .632)]], (.022, .026), False))
LAMPS = (.498, .704)
CENTRE = full([(0, .770), (.390, .770), (.402, .638), (0, .638)])
MOUTH = full(joined([[(0, .530), (.28, .530), (.492, .532)], [(.492, .532), (.606, .222)], [(.606, .222), (.30, .216), (0, .216)]], (.030, .026), False))
DUCT = joined([polar([(29.0, .528), (34, .530), (41, .532)]), polar([(41, .532), (43.6, .246)]), polar([(43.6, .246), (39, .240), (35.0, .238)]), polar([(35.0, .238), (29.0, .528)])], (.014, .014, .014, .014))
BASE = smooth([(0, .762), (.25, .744), (.47, .694), (.672, .590)], 6)
SCREEN = full(joined([BASE, smooth([(.672, .590), (.612, .300), (.538, .008)], 5), smooth([(.538, .008), (.33, .088), (0, .122)], 6)], (.022, .030), False))
SIDEGLASS = joined([smooth([(.462, .960), (.24, 1.076), (.02, 1.184), (-.24, 1.250), (-.52, 1.267), (-.80, 1.248), (-1.045, 1.196)], 7), [(-1.045, 1.196), (-1.010, 1.080)],
                    smooth([(-1.010, 1.080), (-.72, 1.010), (-.34, .977), (.10, .962), (.462, .953)], 6)], (.022, .022, .014))
BACKLIGHT = full(joined([smooth([(0, -1.116), (.25, -1.124), (.488, -1.156)], 6), smooth([(.488, -1.156), (.522, -1.37), (.552, -1.590)], 5), smooth([(.552, -1.590), (.30, -1.688), (0, -1.708)], 6)], (.050, .045), False))
REARLIGHT = Lens(REAR, [(0, .800), (.40, .800), (.806, .806)], [(0, .952), (.40, .952), (.830, .942)], .018)
VALANCE = full([(0, .420), (.340, .420, .04), (.410, .478, .04), (.722, .478, .05), (.790, .372, .03), (.770, .08), (0, .08)])
DIFFUSER = rounded(VALANCE, .02, 5)
PLATE = rounded(full([(0, .690), (.270, .690, .016), (.252, .568, .016), (0, .568)]), .016, 5)
SHAKER = full(smooth([(0, 1.622), (.10, 1.621), (.18, 1.616)], 3) + rounded([(.18, 1.616), (.228, 1.612, .028), (.192, .872, .042), (0, .866)], .04, 7, closed=False)[1:])
BARS = ((.520, .616), (.652, .762), (.798, .930))
SLANT = .10


def cuts():
    door = rounded([(.545, .950), (.552, .905, .05), (.640, .800, .10), (.652, .55, .3), (.620, .215, .06), (-.42, .222, .10), (-.628, .50, .28), (-.700, .80, .2), (-.690, 1.02)], .1, 6, closed=False)
    fuel = rounded([(-1.225, .945), (-1.225, .835), (-1.345, .835), (-1.345, .945)], .024, 6)
    bonnet = smooth([(-.05, 2.320), (0, 2.320), (.30, 2.312), (.50, 2.286), (.648, 2.236), (.736, 2.120), (.775, 1.92), (.790, 1.55), (.794, 1.10), (.790, .615)], 6)
    lid = smooth([(.500, -1.560), (.585, -1.640), (.662, -1.760), (.712, -1.920), (.735, -2.120), (.740, -2.440)], 7)
    boot = rounded([(.740, 1.02), (.742, .800, .04), (.705, .735, .04), (.35, .728, .1), (-.05, .728)], .05, 6, closed=False)
    return [
        pocket("slot", FRONT, SLOT, .096, "gloss", "dark", lip=.010),
        pocket("tail", REAR, REARLIGHT.outline(), .028, "gloss", "gloss", lip=.008),
        pocket("mouth", FRONT, MOUTH, .110, "dark", "dark", rim=("gloss", .009)),
        pocket("duct", NOSE, DUCT, .075, "gloss", "dark", rim=("gloss", .007), lip=.012),
        pocket("diffuser", REAR, DIFFUSER, .100, "satin", "satin", rim=("gloss", .008)),
        pocket("plate", REAR, PLATE, .022, "paint", "paint"),
        pocket("marker", REAR, rounded([(.610, .572), (.820, .572), (.812, .540), (.610, .540)], .010, 4), .007, "gloss", "ruby"),
        pocket("shaker", TOP, SHAKER, .034, "dark", "dark", lip=.006),
        pocket("gill_a", SIDE, rounded([(.905, .800), (.875, .800), (.835, .600), (.865, .600)], .010, 4), .030, "gloss", "dark", lip=.008),
        pocket("gill_b", SIDE, rounded([(.845, .800), (.815, .800), (.782, .635), (.812, .635)], .010, 4), .030, "gloss", "dark", lip=.008),
        pocket("gill_c", SIDE, rounded([(.785, .800), (.755, .800), (.729, .670), (.759, .670)], .010, 4), .030, "gloss", "dark", lip=.008),
        pane("dlo", SIDE, SIDEGLASS, .014, pillars=[((-.622, .90), (-.690, 1.30))], split=.055),
        pane("screen", TOP, SCREEN, .026),
        pane("backlight", TOP, BACKLIGHT, .016),
        pocket("cowl", TOP, full([(x, y + .040) for x, y in BASE] + BASE[::-1]), .010, "dark", "dark"),
        parts.flush_handle("handle", -.440, .820, .180, .028, .006),
        seam("door", SIDE, door),
        seam("fuel", SIDE, fuel, .0045, True, side=1),
        seam("bonnet", HOOD, bonnet, .0045, depth=.0003),
        seam("lid", DECK, lid, .0045, depth=.0003),
        seam("boot", REAR, boot, .0045),
        seam("bumper", SIDE, smooth([(1.780, .560), (1.880, .604), (1.980, .668), (2.070, .706), (2.170, .716), (2.300, .716)], 6)),
        seam("bumper_rear", SIDE, smooth([(-1.690, .575), (-1.840, .636), (-1.970, .722), (-2.080, .792), (-2.190, .826), (-2.340, .834)], 6)),
    ]


def quad_lamp(car, x, z, w, h, sink):
    p, n = car.on(FRONT, (x, z))
    ahead = Vector((n.x * .55, 1, 0)).normalized()
    side = Vector((ahead.y, -ahead.x, 0))
    origin = p - n * sink
    half = rounded([(-w / 2 + h * .30, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2), (-w / 2, -h / 2 + h * .30)], .009, 4)

    def loop(shrink, d):
        return [origin + side * (a * (1 - 2 * shrink / w)) + Vector((0, 0, b * (1 - 2 * shrink / h))) + ahead * d for a, b in half]

    out = lambda *levels: [loop(*l) for l in levels]
    nest(car, "gloss", out((0, -.060), (0, -.002), (.0015, .0005), (.0045, .0008), (.0055, -.002)), ahead, cap=False)
    nest(car, "lamp", out((.0055, -.004), (.0062, -.0012), (.0108, -.0012), (.0116, -.006)), ahead, 50, cap=False)
    nest(car, "gloss", out((.0116, -.006), (.0138, -.008), (.0155, -.0085), (.0180, -.030), (.0190, -.031)), ahead, 25)
    ring = [(math.cos(math.tau * i / 28), math.sin(math.tau * i / 28)) for i in range(28)]
    for dx, r in ((-w * .175, h * .235), (w * .200, h * .235)):
        spot = lambda k, d: [origin + side * (dx + a * r * k) + Vector((0, 0, b * r * k)) + ahead * d for a, b in ring]
        nest(car, "metal", [spot(1.12, -.030), spot(1.12, -.010), spot(1.07, -.008), spot(1.00, -.009), spot(.92, -.018)], ahead, 40, cap=False)
        nest(car, "optics", [spot(.92, -.018), spot(.78, -.0125), spot(.52, -.0090), spot(.30, -.0082)], ahead, 60, cap=False)
        nest(car, "lamp", [spot(.30, -.0082), spot(.14, -.0078)], ahead, 60)


def nest(car, look, loops, toward, angle=35, cap=True):
    k = len(loops[0])
    verts = [p for loop in loops for p in loop]
    faces = [[r * k + i, r * k + (i + 1) % k, (r + 1) * k + (i + 1) % k, (r + 1) * k + i] for r in range(len(loops) - 1) for i in range(k)]
    if cap:
        faces.append([(len(loops) - 1) * k + i for i in range(k)])
    if sum((a.cross(b) for a, b in zip(loops[0], loops[0][1:] + loops[0][:1])), Vector()).dot(toward) < 0:
        faces = [f[::-1] for f in faces]
    car.put(look, verts, faces, angle, mirror=True)


def shaker(car):
    front, back, wide, narrow, side, tail = 1.608, .878, .216, .180, .020, .034
    long = front - back
    ys = [0, .004, .02, .045, .08, .12, .165, .21, .26, .31, .36, .41, .46, .51, .56, .61, .66, .71, .76, .81, .86, .90, .93, .953, .970, .982, .992, 1.0]
    arc = [math.radians(q) for q in (0, 14, 28, 42, 56, 70, 82, 90)]

    def section(f, grow=0.0):
        y = front - long * f
        end = max(0.0, tail - (1 - f) * long)
        k = 1 - math.sqrt(max(0.0, 1 - (end / tail) ** 2))
        half = wide + (narrow - wide) * f - tail * k + grow
        base = car.on(TOP, (0, y))[0].z
        rise = .084 - .054 * f ** 1.35 + .008 * (1 - (2 * f - 1) ** 2) + grow
        r = min(side, rise * .8)
        top = lambda x: base + rise * (1 - k * .92) + .012 * (1 - (x / half) ** 2)
        line = [(half + .010, base - .030), (half + .004, base + .004), (half, base + rise * (1 - k * .92) - r)]
        line += [(half - r + r * math.cos(q), base + rise * (1 - k * .92) - r + r * math.sin(q)) for q in arc[1:-1]]
        line += [((half - r) * g, top((half - r) * g) - .012 * (1 - ((half - r) / half) ** 2)) for g in (1, .93, .85, .76, .67, .58, .49, .40, .32, .24, .16, .08, 0)]
        return [Vector((x, y - .010 * (x / half) ** 2 * (1 - f), z)) for x, z in line]

    rows = [section(f) for f in ys]
    k = len(rows[0])
    faces = [[j * k + i, j * k + i + 1, (j + 1) * k + i + 1, (j + 1) * k + i] for j in range(len(rows) - 1) for i in range(k - 1)]
    v, f = parts._face([p for r in rows for p in r], faces, Vector((0, 0, 1)), 4 * (k - 1) - 2)
    car.put("paint", v, f, 50, mirror=True)

    lead = rows[0]
    floor = lead[0].z + .044
    ring = [Vector((q.x, q.y, max(q.z, floor))) for q in lead[1:]] + [Vector((0, lead[-1].y, floor))]
    centre = Vector((0, lead[-1].y, (floor + lead[-1].z) / 2))
    size = Vector((wide, 1, (lead[-1].z - floor) / 2))

    def inner(d, ahead):
        out = []
        for q in ring:
            out.append(Vector((q.x * (1 - d / size.x), q.y + ahead, centre.z + (q.z - centre.z) * (1 - d / size.z))))
        return out

    loops = [ring, inner(.0012, .0022), inner(.0030, .0032), inner(.0050, .0022), inner(.0062, -.002), inner(.0068, -.014)]
    k = len(ring)
    edges = [(i, (i + 1) % k) for i in range(k) if i != k - 2]
    faces = [[r * k + i, r * k + j, (r + 1) * k + j, (r + 1) * k + i] for r in range(len(loops) - 1) for i, j in edges]
    v, f = parts._face([p for r in loops for p in r], faces, Vector((0, 1, 0)), 3)
    car.put("paint", v, f, 50, mirror=True)
    loops = [inner(.0068, -.014), inner(.0170, -.060)]
    v, f = parts._face([p for r in loops for p in r], [[i, j, k + j, k + i] for i, j in edges], Vector((0, 0, -1)), k - 4)
    car.put("gloss", v, f, 50, mirror=True)
    back_wall = inner(.0165, -.058)
    v, f = parts._face(back_wall, [list(range(k))], Vector((0, 1, 0)), 0)
    car.put("dark", v, f, mirror=True)
    sill = [Vector((q.x, q.y - .004, z)) for q in (rows[0][1], Vector((wide * .5, lead[-1].y, 0)), Vector((0, lead[-1].y, 0))) for z in (lead[0].z, floor + .002)]
    v, f = parts._face(sill, [[0, 1, 3, 2], [2, 3, 5, 4]], Vector((0, 1, 0)), 0)
    car.put("dark", v, f, 60, mirror=True)
    y = front - .040
    pitch, wall = .0165, .0024
    level = lambda x, j: floor + .006 + (lead[-1].z - floor - .0145 - .013 * (x / wide) ** 2) * j / 4
    lines = []
    for j in range(4):
        for i in range(14):
            x = pitch * (i + (.5 if j % 2 else 0))
            if x < wide - .026:
                lines += [((x, level(x, j)), (x + d, level(x + d, j + 1))) for d in (pitch / 2, -pitch / 2)]
    for a, b in lines:
        a, b = sorted((a, b))
        if a[0] < 0:
            continue
        d = Vector((b[0] - a[0], 0, b[1] - a[1])).normalized()
        s = Vector((-d.z, 0, d.x)) * wall
        p, q = Vector((a[0], y, a[1])), Vector((b[0], y, b[1]))
        lift = Vector((0, .003, 0))
        v, f = parts._face([p - s, q - s, q + lift, p + lift, p + s, q + s], [[0, 1, 2, 3], [3, 2, 5, 4]], Vector((0, 1, 0)), 0)
        car.put("gloss", v, f, 120, mirror=True)
    edge = [Vector((p.x, p.y, p.z)) for p, n in car.path(TOP, inset(SHAKER, .001), .0010)]
    car.put("dark", *parts.tube(edge, .0028, 6, closed=True), angle=60)


def muscle(w, count=5):
    step = w.style["step"]
    x = w.outer - step
    w.dish = x - .016
    w.spokes(count, lambda f: .080 - .030 * math.sin(math.pi * min(1, f * 1.02)) ** .9 + .020 * f ** 3, lambda f: w.dish + .014 * f ** 1.5, lambda f: .036 - .010 * f, end=w.rim - .018, bevel=.009, across=2)
    w.spokes(count, lambda f: .024 * math.sin(math.pi * (.12 + .80 * f)) ** .5 * (1 - .45 * f), lambda f: w.dish + .0012 + .014 * (.10 + .62 * f) ** 1.5, .004, start=.095, end=.058 + (w.rim - .076) * .72, bevel=.002, top="spokes", stations=(0, .04, .12, .4, .7, .92, 1))
    w.centre(size=.068)
    w.barrel(step)
    w.studs("machined", 30, w.rim - .0185, w.outer - step + .003, .0034, .0034)


def triple(car, a, b):
    v0, v1 = .115, .885
    lean = lambda u, v: REARLIGHT.at(min(1, u + SLANT * (v - .5)), v)
    box = lambda k: rounded([lean(a + k * .9, v0 + k * 6.4), lean(b - k * .9, v0 + k * 6.4), lean(b - k * .9, v1 - k * 6.4), lean(a + k * .9, v1 - k * 6.4)], .0075, 4)
    parts.patch(car, REARLIGHT, a, b, v0, v1, .0145, .012, "ruby", 4, 2, SLANT, bevel=.002)
    kit.hoop(car, REAR, box(.0100), .0080, .0100, .006, "tail", .0008)
    k = (b - a) * .235
    for j in range(5):
        v = .245 + .104 * j
        parts.patch(car, REARLIGHT, a + k, b - k, v, v + .066, .0108, .006, "ruby" if j % 2 else "tail", 2, 1, SLANT, bevel=.0014)
    parts.patch(car, REARLIGHT, a - .002, b + .002, v0 - .012, v1 + .012, .0006, .012, "smoke", 5, 3, SLANT, bevel=.0030)


def dress(car):
    for x in LAMPS:
        quad_lamp(car, x, .705, .172, .104, .034)
    parts.grille(car, FRONT, inset(CENTRE, .002), "diamond", .040, sink=.056, width=.0052)
    kit.hoop(car, FRONT, inset(CENTRE, .003), .006, .052, .014, "gloss", mirror=False)
    parts.slats(car, FRONT, inset(CENTRE, .006), (.704,), .040, .010, .040, "gloss", 8)
    mark = [[(o + a * 1.0, b) for a, b in ((-.017, -.015), (.001, -.015), (.017, .015), (-.001, .015))] for o in (-.036, 0, .036)]
    kit.relief(car, FRONT, (0, .705), mark, .007, lift=-.036)
    parts.grille(car, FRONT, inset(MOUTH, .009), "hex", .048, sink=.040, width=.0056)
    parts.slats(car, FRONT, inset(MOUTH, .009), (.375,), .060, .020, .010, "paint")
    parts.louvres(car, NOSE, inset(DUCT, .007), 3, 4, .034, .009, .008, "satin", tilt=10)
    parts.splitter(car, .100, .022, .014)
    parts.skirt(car, .098, .010, .013)
    shaker(car)
    for a, b in BARS:
        triple(car, a, b)
    parts.badge(car, REAR, (0, .875), .052, "letters", lift=-.024)
    parts.diffuser(car, (0, .13, .26), .420, .185, look="gloss")
    kit.pipe(car, .575, .358, .0575, stick=.018)
    parts.plate(car, .629)
    parts.stop(car, TOP, [(.018 * i, -1.735) for i in range(9)])
    kit.mirror(car, .400, .934, out=.115, lift=.080, size=(.205, .125, .124), rise=.06)
    parts.wipers(car, spans=((-.60, -.05), (.00, .55)))
    kit.bulkhead(car, -1.50, -1.72, 1.030)
    parts.cabin(car, (.37, -.36), dash=.32)


LOOKS = {"caliper": dict(color=(.70, .015, .02)), "face": dict(color=(.50, .51, .53), roughness=.22), "satin": dict(color=(.040, .041, .044), metallic=.5, roughness=.42),
         "smoke": dict(color=(.16, .003, .006), roughness=.03, coat=1.0, opacity=.40)}
WHEELS = {"design": muscle, "step": .030, "rim": .775, "width": .245, "poke": .008, "rear": {"width": .295, "step": .072, "poke": .010}}
