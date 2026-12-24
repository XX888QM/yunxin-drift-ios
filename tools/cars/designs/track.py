import math

from mathutils import Matrix, Vector

import parts
from designs.exotic_parts import finish, honeycomb, stroke, undertray, venturi, weld
from mesh import block, facing, outward, outward_lathe, strip, sweep, tube
from surface import Arch
from trim import FRONT, REAR, SIDE, TOP, Flat, Lens, Radial, full, inset, joined, pane, pocket, polar, rounded, seam, skin, smooth

FRONT_ARCH = Arch((1.36, .345), .381, power=2.1, flare=0, drop=.10, lip=.022)
REAR_ARCH = Arch((-1.24, .355), .392, power=2.1, flare=0, lip=.025)

FRONT_F = (0, .20, .39, .48, .66, .82, .93, 1)
REAR_F = (0, .20, .40, .54, .70, .83, .93, 1)

LOOKS = {"accent": dict(color=(.72, .022, .018), roughness=.42), "caliper": dict(color=(.72, .022, .018)), "face": dict(color=(.44, .45, .47), roughness=.26), "rim": dict(color=(.050, .052, .057), metallic=.85, roughness=.32),
         "lexan": dict(color=(.020, .027, .033), roughness=.05, coat=1.0, opacity=.28), "metal": dict(color=(.55, .56, .58), metallic=.85, roughness=.28, emission=(.075, .077, .080))}
DETAIL = 1.8

BODY = {
    "stations": [1.74, 1.55, 1.36, 1.19, 1.02, .85, .68, .48, .26, .03, -.21, -.44, -.64, -.82, -.99, -1.17, -1.34, -1.50, -1.66, -1.80],
    "cabin": (.48, -1.50),
    "arches": [FRONT_ARCH, REAR_ARCH],
    "side": [
        [(1.66, .832, .776), (1.36, .848, .834), (1.00, .850, .856), (.50, .845, .866), (0, .842, .874), (-.50, .846, .884), (-1.00, .854, .899), (-1.30, .856, .906), (-1.70, .834, .904)],
        [(1.66, .854, .736), (1.36, .860, .785), (1.02, .856, .800), (.70, .851, .812), (.40, .849, .814), (-.10, .847, .820), (-.55, .851, .828), (-.80, .860, .829), (-1.00, .866, .829), (-1.24, .868, .832), (-1.70, .856, .838)],
        [(1.66, .912, .700), (1.36, .984, .764), (1.19, .985, .776), (1.02, .960, .776), (.85, .908, .772), (.68, .879, .770), (.40, .871, .770), (-.10, .869, .776), (-.44, .872, .784), (-.64, .886, .792), (-.82, .938, .802), (-.99, .990, .809), (-1.24, 1.008, .813), (-1.50, .991, .806), (-1.72, .930, .792)],
        [(1.66, .920, .616), (1.36, .996, .662), (1.19, .997, .674), (1.02, .982, .676), (.85, .926, .674), (.68, .868, .672), (.40, .856, .672), (-.10, .854, .678), (-.44, .859, .686), (-.64, .878, .692), (-.82, .950, .700), (-.99, 1.003, .706), (-1.24, 1.017, .710), (-1.50, 1.009, .706), (-1.72, .958, .698)],
        [(1.66, .922, .524), (1.36, 1.000, .552), (1.19, 1.000, .560), (1.02, .985, .562), (.85, .922, .562), (.68, .852, .562), (.40, .836, .564), (-.10, .834, .570), (-.44, .841, .578), (-.64, .866, .584), (-.82, .948, .590), (-.99, 1.004, .594), (-1.24, 1.019, .598), (-1.50, 1.012, .598), (-1.72, .962, .600)],
        [(1.66, .922, .430), (1.36, 1.000, .444), (1.19, 1.000, .448), (1.02, .984, .450), (.85, .918, .450), (.68, .844, .452), (.40, .828, .454), (-.10, .826, .462), (-.44, .833, .470), (-.64, .860, .476), (-.82, .946, .480), (-.99, 1.003, .484), (-1.24, 1.019, .488), (-1.50, 1.011, .492), (-1.72, .961, .500)],
        [(1.66, .920, .330), (1.36, .997, .338), (1.19, .996, .340), (1.02, .980, .340), (.85, .918, .340), (.68, .864, .342), (.40, .852, .346), (-.10, .850, .354), (-.44, .856, .362), (-.64, .876, .368), (-.82, .944, .374), (-.99, .998, .378), (-1.24, 1.015, .384), (-1.50, 1.006, .394), (-1.72, .954, .408)],
        [(1.66, .914, .232), (1.36, .990, .234), (1.19, .988, .234), (1.02, .960, .232), (.85, .912, .230), (.68, .896, .230), (.40, .890, .230), (-.10, .889, .234), (-.44, .892, .240), (-.64, .904, .244), (-.82, .940, .250), (-.99, .974, .258), (-1.24, .996, .272), (-1.50, .978, .292), (-1.72, .920, .316)],
        [(1.66, .890, .136), (1.36, .945, .134), (1.02, .926, .132), (.68, .894, .130), (.40, .892, .130), (-.10, .891, .132), (-.44, .894, .138), (-.82, .926, .152), (-1.24, .966, .180), (-1.72, .894, .226)],
        [(1.66, .822, .122), (1.36, .874, .120), (1.02, .856, .118), (.68, .826, .116), (.40, .824, .116), (-.10, .823, .118), (-.44, .826, .124), (-.82, .856, .138), (-1.24, .896, .166), (-1.72, .826, .212)],
    ],
    "nose": {"columns": FRONT_F, "bow": (2.8, 2.2), "rows": [
        (2.090, .672, .730, .806, 1.900), (2.164, .642, .694, .846, 1.918), (2.142, .598, .634, .868, 1.924), (2.150, .546, .564, .878, 1.926), (2.182, .496, .504, .884, 1.928),
        (2.172, .436, .442, .884, 1.926), (2.170, .344, .348, .880, 1.924), (2.182, .240, .244, .876, 1.922), (2.172, .130, .136, .856, 1.912), (2.090, .116, .122, .790, 1.880)]},
    "tail": {"columns": REAR_F, "bow": (3.8, 2.4), "rows": [
        (-2.056, .938, .922, .796, -1.930), (-2.088, .912, .892, .826, -1.944), (-2.036, .826, .810, .846, -1.930), (-2.044, .724, .714, .858, -1.934), (-2.068, .640, .632, .866, -1.942),
        (-2.046, .572, .566, .862, -1.934), (-2.056, .460, .458, .854, -1.938), (-2.026, .344, .344, .842, -1.922), (-1.966, .240, .240, .818, -1.898), (-1.886, .226, .226, .752, -1.866)]},
    "top": [
        {"hood": [(1.80, 0, .764), (1.45, 0, .816), (1.10, 0, .853), (.80, 0, .880), (.62, 0, .896)], "deck": [(-1.56, 0, .966), (-1.75, 0, .954), (-1.95, 0, .945)]},
        {"hood": [(1.80, .200, .766), (1.45, .215, .818), (1.10, .232, .855), (.80, .250, .882), (.61, .260, .897)], "deck": [(-1.56, .155, .966), (-1.75, .158, .954), (-1.95, .160, .945)]},
        {"hood": [(1.80, .345, .768), (1.45, .370, .820), (1.10, .396, .857), (.80, .420, .882), (.59, .436, .896)], "deck": [(-1.55, .312, .965), (-1.75, .318, .953), (-1.95, .322, .944)]},
        {"hood": [(1.80, .420, .752), (1.45, .446, .800), (1.10, .472, .838), (.80, .496, .868), (.57, .512, .891)], "deck": [(-1.54, .412, .963), (-1.75, .426, .951), (-1.95, .436, .942)]},
        {"hood": [(1.80, .560, .758), (1.45, .580, .808), (1.10, .600, .843), (.80, .616, .868), (.53, .630, .888)], "deck": [(-1.52, .508, .960), (-1.75, .536, .948), (-1.95, .556, .939)]},
        [(1.76, .690, .768), (1.45, .706, .816), (1.10, .718, .844), (.80, .724, .862), (.48, .726, .880), (0, .726, .891), (-.60, .716, .906), (-1.10, .674, .924), (-1.50, .614, .944), (-1.75, .640, .942), (-1.90, .658, .936)],
        [(1.76, .778, .770), (1.45, .794, .816), (1.10, .800, .844), (.60, .800, .860), (0, .796, .873), (-.60, .800, .890), (-1.20, .800, .910), (-1.70, .766, .922)],
    ],
    "cowl": (.62, .48, 2.2),
    "deck": (-1.56, -1.50, 2.2),
    "roof": {"rail": [(-.02, .526, 1.146), (-.26, .544, 1.173), (-.52, .546, 1.176), (-.78, .532, 1.158), (-1.02, .502, 1.118)],
             "spine": [(.08, 1.180), (-.18, 1.209), (-.46, 1.217), (-.74, 1.203), (-.98, 1.167)], "arc": 2.7, "bow": 2.4},
    "glass": {"front": (.05, .34, .68, .94), "rear": (.06, .35, .70, .94), "front_bulge": .010, "rear_bulge": .006, "side_bulge": .008},
    "creases": [
        ("nose", 1, 2.8), ("nose", 4, [(0, 2.4), (1, 1.2)]), ("nose", 7, 1.4),
        ("side", 0, 1.2), ("side", 1, [(1.6, 0), (1.3, 1.4), (.6, .8), (-.6, .8), (-1.0, 1.4), (-1.6, .4)]), ("side", 2, [(1.9, 1.4), (1.5, 2.6), (-1.6, 2.6), (-1.9, 1.4)]), ("side", 7, 2.0),
        ("tail", 0, 2.6), ("tail", 1, 2.6), ("tail", 4, 2.4),
        ("top", 2, [(2.0, 2.4), (.8, 2.2), (.6, 0)]), ("top", 3, [(2.0, 1.4), (.8, 1.4), (.6, 0)]), ("roof", 5, 1.0),
    ],
}

HOOD = Flat(0, 1, 2, .66, 1.10)
WING = Flat(1, 2, 0, .70, 1.30)
DECK = Flat(0, 1, 2, .86, 1.10)
NOSE = Radial(.34, 1.36, 1, .42, 1.05, .10, .82)
TAIL = Radial(.34, -1.24, -1, .40, 1.05, .20, .95)

HEAD = Lens(NOSE, smooth(polar([(9, .574), (22, .556), (38, .556), (53, .588)])), smooth(polar([(6, .600), (22, .624), (40, .652), (55, .668)])), .012)
UPPER = full(joined([smooth([(0, .497), (.24, .497), (.430, .499)], 3), [(.430, .499), (.468, .455)], smooth([(.468, .455), (.24, .449), (0, .448)], 3)], (.014, .014), False))
GRILLE = full(joined([smooth([(0, .398), (.28, .399), (.480, .402)], 4), [(.480, .402), (.560, .290)], [(.560, .290), (.520, .170)], smooth([(.520, .170), (.26, .160), (0, .158)], 4)], (.024, .040, .026), False))
DUCT = joined([smooth(polar([(21, .490), (31, .495), (41.5, .502)]), 4), smooth(polar([(41.5, .502), (42.4, .360), (36.6, .176)]), 4), smooth(polar([(36.6, .176), (32, .172), (27.5, .170)]), 4), smooth(polar([(27.5, .170), (30.5, .290), (27.0, .400), (21, .490)]), 4)], (.018, .020, .018, .022))
BASE = smooth([(0, .586), (.25, .568), (.47, .522), (.648, .442)], 6)
SCREEN = full(joined([BASE, smooth([(.648, .442), (.578, .20), (.490, -.010)], 5), smooth([(.490, -.010), (.30, .066), (0, .100)], 6)], (.022, .028), False))
SIDEGLASS = joined([smooth([(.330, .916), (.18, 1.004), (0, 1.100), (-.26, 1.143), (-.52, 1.147), (-.78, 1.128), (-1.00, 1.084)], 7), [(-1.00, 1.084), (-1.180, .968)],
                    smooth([(-1.180, .968), (-.80, .943), (-.30, .924), (.330, .908)], 6)], (.022, .046, .030))
HATCH = full(joined([smooth([(0, -1.004), (.23, -1.014), (.430, -1.050)], 6), smooth([(.430, -1.050), (.478, -1.25), (.524, -1.455)], 5), smooth([(.524, -1.455), (.28, -1.514), (0, -1.530)], 6)], (.045, .040), False))
EXTRACT = joined([smooth([(.045, 1.500), (.180, 1.480), (.318, 1.420)], 4), [(.318, 1.420), (.300, 1.140)], smooth([(.300, 1.140), (.180, 1.195), (.045, 1.215)], 4), [(.045, 1.215), (.045, 1.500)]], .022)
FENDER = rounded([(.612, 1.500), (.782, 1.490), (.782, 1.225), (.632, 1.225)], .022, 5)
VENT = joined([smooth([(.948, .742), (.862, .744), (.770, .742)], 3), smooth([(.770, .742), (.772, .560), (.800, .360)], 4), smooth([(.800, .360), (.850, .354), (.892, .356)], 3), smooth([(.892, .356), (.952, .500), (.968, .620), (.948, .742)], 4)], (.024, .024, .022, .030))
SCOOP = joined([smooth([(-.600, .758), (-.700, .764), (-.806, .772)], 4), smooth([(-.806, .772), (-.790, .620), (-.795, .452)], 4), [(-.795, .452), (-.722, .448)], smooth([(-.722, .448), (-.690, .600), (-.600, .758)], 5)], (.022, .018, .016, .030))
EXIT = joined([smooth([(-1.690, .668), (-1.750, .672), (-1.815, .670)], 3), smooth([(-1.815, .670), (-1.800, .520), (-1.770, .372)], 4), smooth([(-1.770, .372), (-1.725, .366), (-1.695, .368)], 3), smooth([(-1.695, .368), (-1.712, .520), (-1.690, .668)], 4)], (.016, .016, .014, .016))
PANEL = rounded(full([(0, .888), (.400, .885, .020), (.380, .772, .020), (0, .772)]), .02, 5)
DIFFUSER = rounded(full([(0, .520), (.310, .520, .05), (.400, .452, .05), (.545, .452, .05), (.585, .500, .05), (.752, .498, .05), (.785, .10), (0, .10)]), .02, 6)
LAMPS = ((.492, .826), (.686, .820))


def disc(x, z, r, count=32):
    return [(x + r * math.cos(math.tau * i / count), z + r * math.sin(math.tau * i / count)) for i in range(count)]


def cuts():
    door = rounded([(.440, .900), (.440, .640, .08), (.380, .200, .06), (-.400, .206, .08), (-.505, .400, .16), (-.525, .720, .12), (-.590, .940)], .08, 6, closed=False)
    return [
        pocket("lamp", NOSE, HEAD.outline(), .064, "dark", "dark", cover=True, lip=.005),
        pocket("upper", FRONT, UPPER, .070, "dark", "dark", lip=.014),
        pocket("grille", FRONT, GRILLE, .125, "dark", "dark", lip=.018),
        pocket("duct", NOSE, DUCT, .095, "dark", "dark", lip=.018),
        pocket("extract", HOOD, EXTRACT, .055, "dark", "dark", lip=.012),
        pocket("fender", HOOD, FENDER, .042, "dark", "dark", lip=.010),
        pocket("vent", WING, VENT, .075, "dark", "dark", lip=.018),
        pocket("scoop", WING, SCOOP, .075, "dark", "dark", lip=.020),
        pocket("exit", WING, EXIT, .050, "dark", "dark", lip=.012),
        pocket("lamp_in", REAR, disc(*LAMPS[0], .070), .040, "gloss", "gloss", lip=.008),
        pocket("lamp_out", REAR, disc(*LAMPS[1], .070), .040, "gloss", "gloss", lip=.008),
        pocket("panel", REAR, PANEL, .020, "gloss", "gloss", lip=.010),
        pocket("diffuser", REAR, DIFFUSER, .100, "dark", "dark", lip=.012),
        skin("dlo_in", SIDE, inset(SIDEGLASS, .016), "lexan", -.0016),
        skin("dlo", SIDE, SIDEGLASS, "gloss", -.0012),
        pane("screen", TOP, SCREEN, .024),
        skin("hatch_in", TOP, inset(HATCH, .020), "lexan", -.0016),
        skin("hatch", TOP, HATCH, "gloss", -.0012),
        *[pane(f"open_{i}", frame, inset(poly, .013)[::3], .003) for i, (frame, poly) in enumerate(((SIDE, SIDEGLASS), (TOP, HATCH)))],
        skin("roof", TOP, full(smooth([(0, .086), (.30, .050), (.486, -.026)], 5) + smooth([(.486, -.026), (.504, -.260), (.504, -.520), (.490, -.780), (.436, -1.036)], 6)[1:] + smooth([(.436, -1.036), (.23, -1.002), (0, -.992)], 5)[1:]), "gloss", -.0025),
        pocket("cowl", TOP, full([(x, y + .036) for x, y in BASE] + BASE[::-1]), .010, "dark", "dark"),
        seam("door", SIDE, door),
        parts.flush_handle("handle", -.330, .846, .170, .024, .003),
        seam("bonnet", HOOD, joined([smooth([(.700, .420), (.572, .640), (.550, .90), (.546, 1.30), (.536, 1.70), (.508, 2.000)], 6), smooth([(.508, 2.000), (.30, 2.034), (0, 2.048), (-.05, 2.048)], 4)], .060, False)),
        seam("bumper", WING, smooth([(1.660, .560), (1.720, .640), (1.780, .800)], 4)),
        seam("lid", DECK, smooth([(.520, -1.440), (.578, -1.60), (.592, -1.80), (.589, -2.12)], 6)),
        seam("lid_back", REAR, rounded([(.589, .960), (.589, .800), (.586, .658)], .02, 3, closed=False)),
        seam("bumper_rear", TAIL, smooth(polar([(-27, .660), (10, .660), (36, .660), (60, .662), (80, .650)]), 5)),
    ]


def rivets(car):
    for arch, spots in ((FRONT_ARCH, range(28, 172, 20)), (REAR_ARCH, range(14, 172, 20))):
        for a in spots:
            p, n = car.on(WING, arch.at(math.radians(a), .026))
            m = facing(p, n) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
            car.put("metal", *outward_lathe([(-.001, .0078), (.0024, .0066), (.0040, 0)], 8, m), angle=80, mirror=True)


def plane(car, points, reach, lift):
    rows = []
    points = smooth(polar(points), 4)
    last = len(points) - 1
    up = Vector((0, 0, 1))
    for i, q in enumerate(points):
        f = i / last
        p, n = car.on(NOSE, q)
        n = Vector((n.x, n.y, 0)).normalized()
        e = reach * (.06 + .94 * math.sin(math.pi / 2 * min(1, f * 1.15)))
        curl = lift * min(1, f * 1.6) ** 1.5
        rows.append([p - n * .012 - up * .003, p + n * e * .60 - up * .003, p + n * (e - .006) + up * curl * .20, p + n * e + up * curl, p + n * (e - .0045) + up * (curl + .001), p + n * (e - .011) + up * (curl * .20 + .005), p + n * e * .60 + up * .003, p - n * .012 + up * .003])
    car.put("gloss", *outward(*sweep(rows)), angle=40, mirror=True)
    chain = [car.on(NOSE, q) for q in points]
    car.put("gloss", *strip([(p + Vector((0, 0, .010)), n) for p, n in chain], .018, .006, .0018), angle=40, mirror=True)


def headlamps(car):
    for u, v in ((.34, .47), (.63, .48)):
        p, n = car.on(NOSE, HEAD.at(u, v))
        aim = Vector((n.x * .55, 1, n.z * .1)).normalized()
        m = facing(p - n * .036, aim) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
        r = .0265
        car.put("gloss", *outward_lathe([(-.034, r * 1.15), (.016, r * 1.15), (.017, r * 1.09), (.004, r * 1.03)], 28, m), angle=40, mirror=True)
        car.put("metal", *outward_lathe([(.004, r * 1.03), (.0080, r * .99), (.0072, r * .87), (-.004, r * .83)], 28, m), angle=40, mirror=True)
        car.put("gloss", *outward_lathe([(-.004, r * .83), (-.009, r * .72), (-.009, r * .60)], 28, m), angle=60, mirror=True)
        car.put("lamp", *outward_lathe([(-.009, r * .62), (-.001, r * .57), (.0045, r * .34), (.0060, 0)], 24, m), angle=60, mirror=True)
    rail = HEAD.rail(.03, .955, .0095, "upper", 24)
    parts.light(car, HEAD, rail, lambda f: .0105 * (.55 + .45 * min(1, f * 4)), .008, .012, raw=True)
    step = [HEAD.at(.05 + .90 * i / 10, .10) for i in range(11)]
    stroke(car, NOSE, step, .010, .034, .040, "gloss", steps=1)
    for i in range(3):
        parts.light(car, HEAD, [(.845 + .034 * i, .16), (.860 + .034 * i, .56)], .0070, sink=.020, steps=2)


def lamps(car):
    for x, z in LAMPS:
        p, n = car.on(REAR, (x, z))
        m = facing(p - n * .010, n) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
        car.put("dark", *outward_lathe([(-.026, .0688), (.0105, .0688), (.0120, .0670), (.0105, .0625), (-.004, .0615)], 30, m), angle=40, mirror=True)
        car.put("tail", *outward_lathe([(-.018, .0600), (-.002, .0595), (0, .0575), (0, .0510), (-.002, .0490), (-.018, .0485)], 30, m), angle=40, mirror=True)
        car.put("ruby", *outward_lathe([(-.022, .0480), (-.010, .0450), (-.007, .0410), (-.007, .0250), (-.011, .0215), (-.022, .0210)], 20, m), angle=40, mirror=True)
        car.put("metal", *outward_lathe([(-.020, .0205), (-.008, .0200), (-.007, .0185), (-.012, .0165)], 18, m), angle=40, mirror=True)
        car.put("tail", *outward_lathe([(-.014, .0160), (-.008, .0120), (-.006, 0)], 14, m), angle=50, mirror=True)
        for i in range(10):
            a = math.tau * (i + .5) / 10
            q = [Matrix.Rotation(a, 4, "X") @ Vector((-.0050 + d, y * w, .0330 + h * t)) for d, w, t in ((-.004, .0030, .0085), (.0012, .0022, .0075)) for y, h in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            v, f = outward(q, [[4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]])
            car.put("tail", [m @ k for k in v], f, 30, mirror=True)


def cage(car):
    top = lambda x, y, d=.050: car.under(x, y, 2.0, d)
    r = .0215
    hoop = [Vector((.560, -.420, .62)), Vector((.552, -.420, .92)), Vector((.490, -.420, 1.06)), Vector((.410, -.420, top(.41, -.42))), Vector((.20, -.420, top(.20, -.42))), Vector((0, -.420, top(0, -.42)))]
    line = [Vector(p) for p in smooth([tuple(p) for p in hoop], 4)]
    car.put("metal", *tube(line + [Vector((-p.x, p.y, p.z)) for p in line[-2::-1]], r, 8), angle=60)
    car.put("metal", *tube([Vector((-.545, -.425, .905)), Vector((.545, -.425, .905))], r * .85, 8), angle=60)
    car.put("metal", *tube([Vector((-.530, -.432, .66)), Vector((.455, -.432, 1.085))], r * .85, 8), angle=60, mirror=True)
    pillar = [(.425, -.420, top(.425, -.42)), (.445, -.200, top(.445, -.20, .055)), (.470, -.010, top(.47, -.01, .060)), (.540, .180, top(.54, .18, .065)), (.606, .370, .890), (.620, .395, .62)]
    parts.tubes(car, [pillar, [(.44, -.44, 1.070), (.45, -.75, .985), (.47, -1.10, .860)], [(.560, -.410, .925), (.585, 0, .905), (.610, .385, .880)], [(.560, -.410, .62), (.585, 0, .77), (.610, .385, .880)]], r * .9, "metal", 8)
    car.put("metal", *tube([Vector((-.40, -.450, 1.070)), Vector((.44, -1.040, .880))], r * .8, 8), angle=60, mirror=True)


def strap(car, frame, x, z, forward):
    p, n = car.on(frame, (x, z))
    s = 1 if forward else -1
    o = Vector((x, p.y - s * .012, z))
    car.put("metal", *block((.050, .030, .012), o + Vector((0, s * .006, .004)), bevel=.003), angle=30)
    car.put("metal", *tube([o + Vector((-.022, s * .018, -.004)), o + Vector((.022, s * .018, -.004))], .0055, 8), angle=60)
    loop = [(.018, .004), (.030, -.006), (.038, -.034), (.036, -.070), (.026, -.088), (.014, -.078), (.012, -.046), (.012, -.014), (.010, 0)]
    pts = smooth(loop, 4)
    rows = []
    for i, (a, b) in enumerate(pts):
        c, d = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        t = Vector((0, s * (d[0] - c[0]), d[1] - c[1])).normalized()
        q = Vector((0, -t.z, t.y)) * .0015
        k = o + Vector((0, s * a, b))
        rows.append([k + q + Vector((-.0125, 0, 0)), k + q + Vector((.0125, 0, 0)), k - q + Vector((.0125, 0, 0)), k - q + Vector((-.0125, 0, 0))])
    car.put("accent", *outward(*sweep(rows)), angle=40)


def aero(car):
    y, z, half, chord = -1.900, 1.300, .840, .275
    parts.wing(car, y, z, half, chord, .025, .008, 0, posts=(), plate=None, look="gloss", angle=9)
    shape = [(.060, .026, .030), (-.215, .062, .030), (-.225, -.020, .020), (-.165, -.044, .030), (-.150, -.130, .030), (-.010, -.122, .040), (.050, -.050, .040)]
    tip = rounded(shape, .02, 4)
    m, v = len(tip), []
    for dx, k in ((-.004, .0025), (-.002, 0), (.002, 0), (.004, .0025)):
        v += [Vector((half + dx, y + a, z + b)) for a, b in (inset(tip, k) if k else tip)]
    f = [[r * m + (i + 1) % m, r * m + i, (r + 1) * m + i, (r + 1) * m + (i + 1) % m] for r in range(3) for i in range(m)]
    car.put("gloss", *outward(v, f + [list(range(m)), [3 * m + i for i in range(m)][::-1]]), angle=28, mirror=True)
    x = .345
    base = car.on(TOP, (x, -1.655), -.004)[0]
    line = smooth([(base.y, base.z), (-1.650, 1.070), (-1.682, 1.215), (-1.752, 1.326), (-1.848, 1.372), (-1.945, 1.350)], 5)
    rows = []
    for i, (a, b) in enumerate(line):
        f = i / (len(line) - 1)
        c, d = line[max(i - 1, 0)], line[min(i + 1, len(line) - 1)]
        t = Vector((0, d[0] - c[0], d[1] - c[1])).normalized()
        k = .054 - .032 * min(1, f * 1.5) ** .8
        w = .0062 - .0016 * f
        rows.append([Vector((x + u * w, a, b)) + Vector((0, -t.z, t.y)) * (k * c) for c, u in ((-1, 0), (-.84, 1), (.84, 1), (1, 0), (.84, -1), (-.84, -1))])
    car.put("gloss", *outward(*sweep(rows)), angle=40, mirror=True)
    end = line[-1]
    car.put("gloss", *block((.042, .078, .007), (x, end[0] + .006, end[1] - .018), Matrix.Rotation(math.radians(-9), 3, "X"), bevel=.002), angle=30, mirror=True)
    n = car.on(TOP, (x, -1.655))[1]
    pad = facing(base + n * .006, n)
    corners = [(-.034, -.066), (.034, -.066), (.034, .066), (-.034, .066)]
    v = [pad @ Vector((a * k, b * k, h)) for h, k in ((-.006, 1), (.002, 1), (.0038, .94)) for a, b in corners]
    car.put("gloss", *outward(v, [[r * 4 + i, r * 4 + (i + 1) % 4, r * 4 + 4 + (i + 1) % 4, r * 4 + 4 + i] for r in range(2) for i in range(4)] + [[8, 9, 10, 11]]), angle=30, mirror=True)
    for a, b in ((-.022, -.050), (.022, -.050), (.022, .050), (-.022, .050)):
        c = pad @ Matrix.Translation((a, b, .0038)) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
        car.put("metal", *outward_lathe([(0, .0060), (.0030, .0056), (.0036, 0)], 6, c), angle=40, mirror=True)
    a = math.radians(9)
    rows = []
    for u in (-1, 0, 1):
        o = Vector((u * (half - .006), y - .010 * abs(u) ** 2.2 - .93 * chord * math.cos(a) - .0052 * math.sin(a), z + .93 * chord * math.sin(a) + .0052 * math.cos(a)))
        rows.append([o + Vector((0, d * math.cos(a), -d * math.sin(a) + h)) for d, h in ((-.003, -.001), (-.003, .0016), (.003, .0024), (.003, -.001))])
    car.put("accent", *outward(*sweep(rows)), angle=30)
    plane(car, [(40.0, .232), (44, .243), (49, .266), (54.6, .306)], .084, .022)
    plane(car, [(43.4, .372), (46.5, .381), (50.5, .398), (54.8, .426)], .074, .020)


def splitter(car):
    plan = car.plan(.170, True, 25)
    last = len(plan) - 1
    rows = []
    for i, (p, n) in enumerate(plan):
        k = min(1, (1 - i / last) / .06) ** .5
        x, top = car.skin.hem(p.y)
        o = Vector((p.x, p.y, 0)) - n * .014
        out = .092 * k - .004
        rows.append([o + n * a + Vector((0, 0, b)) for a, b in ((out - .002, .072), (out, .078), (out - .003, .086), (-.030, .088), (-.045, top + .008), (-.090, top + .008), (-.220, .087), (-.220, .072))])
    car.put("gloss", *outward(*sweep(rows)), angle=40, mirror=True)
    fence = []
    for i in range(7):
        f = i / 6
        q, m = plan[last - 7 + i]
        e = Vector((q.x, q.y, 0)) - m * .014 + m * .084 * min(1, (1 - (last - 7 + i) / last) / .06) ** .5
        high = .086 + .058 * min(1, f * 1.4) ** 1.3
        fence.append([e + m * a + Vector((0, 0, b)) for a, b in ((-.0025, .078), (.0025, .078), (.0025, high), (-.0025, high))])
    car.put("gloss", *outward(*sweep(fence)), angle=40, mirror=True)
    for x in (.26, .54):
        p, n = car.on(FRONT, (x, .150))
        a, b = p + n * .004, Vector((x, p.y + .058, .092))
        parts.tubes(car, [[a, b]], .0048, "metal", 6)
        for q in (a, b):
            car.put("metal", *block((.016, .018, .018), q, bevel=.003), angle=30, mirror=True)


def pins(car):
    for q in ((.482, 1.720), (.482, .800)):
        p, n = car.on(HOOD, q)
        m = facing(p, n) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
        car.put("metal", *outward_lathe([(-.002, .021), (.0015, .021), (.0025, .019), (.0025, .009), (.007, .0075), (.007, 0)], 14, m), angle=35, mirror=True)


def brake_duct(car):
    q = polar([(35.4, .318)])[0]
    p, n = car.on(NOSE, q)
    aim = Vector((n.x * .45, 1, 0)).normalized()
    m = facing(p - n * .040, aim) @ Matrix.Rotation(-math.pi / 2, 4, "Y")
    car.put("dark", *outward_lathe([(-.045, .046), (.002, .046)], 24, m), angle=40, mirror=True)
    car.put("metal", *outward_lathe([(.002, .0470), (.006, .0455), (.006, .0415), (.001, .0395)], 28, m), angle=40, mirror=True)
    car.put("dark", *outward_lathe([(.001, .0396), (-.040, .034)], 24, m), angle=40, mirror=True)
    car.put("dark", *outward_lathe([(-.040, .037), (-.044, 0)], 20, m), angle=40, mirror=True)


def dress(car):
    undertray(car, .640, [(-1.250, .096), (-1.480, .110), (-1.690, .165), (-1.700, .170, .755), (-1.820, .270, .755), (-1.900, .400, .755), (-1.925, .510, .755)])
    headlamps(car)
    lamps(car)
    rivets(car)
    aero(car)
    splitter(car)
    brake_duct(car)
    cage(car)
    pins(car)
    strap(car, FRONT, -.395, .236, True)
    strap(car, REAR, -.470, .560, False)
    honeycomb(car, FRONT, GRILLE, .050, .040)
    honeycomb(car, FRONT, UPPER, .040, .036)
    parts.louvres(car, NOSE, DUCT, 2, 12, .050, .008, .010, tilt=12)
    parts.louvres(car, NOSE, DUCT, 2, 12, .004, .005, .0085, "metal", tilt=12)
    parts.louvres(car, HOOD, EXTRACT, 4, -10, .034, .007, .004, "paint", tilt=32)
    parts.louvres(car, HOOD, FENDER, 5, 0, .040, .007, .002, tilt=36)
    parts.louvres(car, WING, VENT, 5, 0, .062, .010, .006, "paint", tilt=35)
    honeycomb(car, WING, VENT, .046, .060)
    honeycomb(car, WING, SCOOP, .042, .046)
    parts.louvres(car, WING, SCOOP, 1, 84, .050, .008, .012, tilt=10)
    honeycomb(car, WING, EXIT, .034, .020)
    parts.scoop(car, -.130, .230, .32, .052, "gloss")
    venturi(car, (0, .150, .300, .450, .600), (.500, .500, .500, .440, .470))
    parts.skirt(car, .078, .060, .014, depth=.09, look="gloss", ends=.06)
    parts.exhaust(car, .668, .412, .056, "round", stick=.030)
    parts.plate(car, .829, (.36, .090), .012)
    parts.badge(car, FRONT, (0, .575), .030, "slash", look="metal")
    p, n = car.on(REAR, (0, .586))
    for look, size, lift in (("gloss", (.090, .020, .050), .012), ("stop", (.070, .008, .030), .021)):
        car.put(look, *block(size, (0, p.y - lift, .586), bevel=.004), 40)
    parts.mirror(car, .330, .880, .150, .062, (.190, .110, .105), "block", .030, look="gloss")
    parts.wipers(car, spans=((-.30, .46),), gap=.040)
    parts.cabin(car, (.31, -.18), wheel_x=-.31, dash=.25, insert="accent")
    finish(car, {"dark": 75, "gloss": 32, "accent": 25, "metal": 30})


def forged(w, count=10):
    o = w.outer
    step = .024
    rim = w.rim - .0165
    face = lambda f: w.dish + (o - step - .004 - w.dish) * f ** 1.5
    start = .060
    half = math.pi / count
    split = .40
    mid = start + (rim - start) * split
    bend = lambda f: half * rim * f / (mid + (rim - mid) * f)
    w.spokes(count, [(0, .024), (.5, .017), (1, .0185)], lambda f: face(f * split), .026, start=start, end=mid + .004, bevel=.0022, stations=(0, .35, .7, 1.0))
    for s in (1, -1):
        w.spokes(count, [(0, .0105), (.6, .0115), (1, .020)], lambda f: face(split + (1 - split) * f), .024, turn=lambda f: s * bend(f), start=mid - .003, end=rim, bevel=.0022, stations=(0, .25, .5, .75, 1.0))
    d = w.dish
    w.ring("spokes", [(d - .040, .078), (d - .010, .074), (d - .001, .064), (d + .001, .046), (d - .002, .042)], 32, 30)
    v = []
    for i in range(24):
        a = math.tau * i / 24
        k = .0405 if i % 4 < 2 else .0350
        for x, r in ((d - .006, k), (d + .016, k), (d + .019, k - .003), (d + .019, .0250)):
            v.append((x, r * math.cos(a), r * math.sin(a)))
    f = [[4 * i + k, 4 * ((i + 1) % 24) + k, 4 * ((i + 1) % 24) + k + 1, 4 * i + k + 1] for i in range(24) for k in range(3)]
    w.put("accent", v, f, 25)
    w.ring("machined", [(d + .019, .0250), (d + .0195, .0205), (d + .004, .0190), (d + .004, 0)], 20, 30)
    w.barrel(step)
    for shell in w.parts.values():
        weld(shell, 22)


WHEELS = {"design": forged, "tyre": "cup", "rim": .775, "dish": .070, "width": .255, "poke": .014, "caliper": (168, 12), "rear": {"width": .295, "dish": .096, "poke": .021}}
