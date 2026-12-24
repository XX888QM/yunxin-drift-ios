import math

import parts
from designs import trio_kit as kit
from surface import Arch
from trim import FRONT, REAR, SIDE, TOP, Flat, Lens, Radial, full, inset, joined, pane, pocket, polar, rounded, seam, skin, smooth

FRONT_F = (0, .20, .38, .50, .66, .81, .92, 1)
REAR_F = (0, .20, .40, .54, .70, .83, .925, 1)
FRONT_ARCH = Arch((1.46, .350), .384, flare=0, drop=.10)
REAR_ARCH = Arch((-1.34, .360), .394, flare=0)


def DETAIL(x, y, z):
    if z < .20:
        return 1.2
    if z > .98 and -1.35 < y < .25:
        return .32
    if y < -1.3:
        return .13
    if y > .3 and z > .68 and x < .84:
        return .12
    return .15


YS = (1.72, 1.46, 1.00, .50, 0, -.45, -.92, -1.34, -1.74)
XS = (.872, .892, .880, .858, .846, .854, .896, .930, .892)
ZS = (.744, .802, .812, .800, .792, .800, .836, .858, .820)
LOW = (.157, .155, .152, .150, .150, .150, .160, .206, .234)
IN = lambda a, b, c: (a, a, a * .55 + b * .45, b, b, b, b * .40 + c * .60, c, c)

BODY = {
    "stations": [1.82, 1.64, 1.46, 1.28, 1.10, .91, .71, .50, .28, .05, -.18, -.42, -.66, -.90, -1.13, -1.36, -1.56, -1.74, -1.87],
    "cabin": (.05, -1.74),
    "arches": [FRONT_ARCH, REAR_ARCH],
    "side": kit.flank(YS, XS, ZS, LOW, [
        (0, 0), (.065, IN(.015, .012, .016)), (.155, IN(.025, .021, .028)), ((.285, .285, .285, .285, .29, .295, .30, .30, .30), IN(.030, .026, .035)),
        (.42, IN(.031, .006, .036)), (.58, IN(.030, -.011, .034)), (.755, IN(.028, .004, .030)), (.895, IN(.024, .019, .022)),
        (1, IN(.006, .010, .002)), (1.02, IN(-.058, -.054, -.066))]),
    "nose": {
        "columns": FRONT_F,
        "bow": (2.15, 1.6),
        "rows": [
            (2.130, .640, .716, .810, 1.940),
            (2.226, .592, .678, .838, 1.950),
            (2.272, .538, .616, .856, 1.954),
            (2.294, .474, .545, .866, 1.956),
            (2.304, .406, .472, .871, 1.956),
            (2.302, .338, .392, .872, 1.954),
            (2.288, .272, .310, .869, 1.952),
            (2.262, .210, .228, .862, 1.948),
            (2.214, .160, .160, .838, 1.936),
            (2.136, .146, .144, .770, 1.900),
        ],
    },
    "tail": {
        "columns": REAR_F,
        "bow": (2.5, 1.9),
        "rows": [
            (-2.318, .850, .782, .712, -2.034),
            (-2.326, .832, .756, .734, -2.040),
            (-2.288, .770, .706, .756, -2.036),
            (-2.284, .700, .648, .772, -2.036),
            (-2.300, .622, .584, .783, -2.040),
            (-2.318, .545, .512, .788, -2.044),
            (-2.284, .462, .444, .784, -2.038),
            (-2.226, .372, .366, .772, -2.022),
            (-2.146, .290, .288, .746, -1.998),
            (-2.074, .278, .276, .686, -1.970),
        ],
    },
    "top": [
        {"hood": [(1.90, 0, .732), (1.60, 0, .804), (1.25, 0, .857), (.85, 0, .892), (.52, 0, .910), (.36, 0, .918)],
         "deck": [(-1.95, 0, .990), (-2.13, 0, .927)]},
        {"hood": [(1.90, .165, .726), (1.60, .180, .797), (1.25, .192, .850), (.85, .200, .886), (.52, .206, .905), (.35, .210, .914)],
         "deck": [(-1.95, .130, .989), (-2.13, .136, .926)]},
        {"hood": [(1.90, .310, .720), (1.60, .336, .789), (1.25, .355, .841), (.85, .368, .878), (.52, .378, .899), (.32, .384, .910)],
         "deck": [(-1.93, .262, .978), (-2.12, .274, .915)]},
        {"hood": [(1.90, .415, .710), (1.60, .444, .774), (1.25, .464, .825), (.85, .478, .864), (.52, .488, .888), (.29, .496, .902)],
         "deck": [(-1.90, .352, .965), (-2.11, .370, .898)]},
        {"hood": [(1.90, .550, .714), (1.60, .584, .776), (1.25, .604, .814), (.85, .612, .846), (.52, .614, .872), (.24, .618, .892)],
         "deck": [(-1.85, .434, .949), (-2.09, .474, .876)]},
        [(1.88, .672, .738), (1.58, .712, .806), (1.25, .728, .836), (.85, .730, .852), (.45, .728, .868), (.12, .728, .880), (-.30, .726, .890),
         (-.76, .702, .908), (-1.20, .638, .930), (-1.52, .568, .938), (-1.76, .522, .928), (-1.96, .560, .882)],
        [(1.88, .768, .748), (1.58, .806, .820), (1.25, .812, .842), (.85, .804, .846), (.45, .796, .844), (.12, .792, .843), (-.30, .792, .848),
         (-.76, .808, .870), (-1.20, .816, .898), (-1.52, .774, .895), (-1.76, .722, .871), (-1.93, .682, .838)],
    ],
    "cowl": (.33, .15, 2.0),
    "deck": (-1.92, -1.76, 2.0),
    "roof": {
        "rail": [(-.46, .530, 1.124), (-.69, .550, 1.150), (-.92, .544, 1.150), (-1.16, .510, 1.118), (-1.40, .456, 1.054)],
        "spine": [(-.35, 1.166), (-.60, 1.202), (-.85, 1.211), (-1.11, 1.189), (-1.36, 1.140)],
        "arc": 2.1, "bow": 2.1,
    },
    "glass": {"front": (.05, .34, .68, .93), "rear": (.06, .35, .70, .94), "front_bulge": .014, "rear_bulge": .016, "side_bulge": .014},
    "sculpt": [kit.flush(FRONT_ARCH, .920, .150, ahead=.014, behind=.010), kit.flush(REAR_ARCH, .966, .170, ahead=.012, behind=.018)],
    "creases": [
        ("side", 3, [(-1.10, 0), (-.60, 1.8), (.7, 2.4), (.95, 1.4), (1.15, 0)]),
        ("side", 0, [(-2.1, 1.8), (-1.5, 1.2), (-.9, 0)]),
        ("tail", 0, [(0, 2.8), (.8, 2.6), (1, 2.0)]),
        ("tail", 1, [(0, 2.4), (.8, 2.0), (1, 1.0)]),
        ("tail", 5, [(0, 2.4), (.7, 2.0), (1, 0)]),
        ("top", 0, [(2.0, .4), (1.7, 1.2), (.7, 1.2), (.34, .5)]),
    ],
}


HOOD = Flat(0, 1, 2, .600, 1.00)
DECK = Flat(0, 1, 2, .802, 1.12)
NOSE = Radial(.30, 1.46, 1, .40, 1.06, .10, .82)
NOSE.reach = .018
TAIL = Radial(.25, -1.55, -1, .34, .98, .18, .86)
TAIL.reach = .018


def oval(a, b, z, power=2.5, count=28):
    out = []
    for i in range(count + 1):
        t = math.pi / 2 - math.pi * i / count
        c, s = abs(math.cos(t)), abs(math.sin(t))
        k = (c ** power + s ** power) ** (-1 / power)
        out.append((a * k * c if 0 < i < count else 0, z + b * k * math.sin(t)))
    return full(out)


def leaf(front, back):
    return joined([smooth(front, 6), smooth(back, 6)], (.006, .006))


def band(rows, thick, radius):
    low = smooth(polar([(a, z - thick / 2) for a, z in rows]), 6)
    high = smooth(polar([(a, z + thick / 2) for a, z in rows]), 6)
    return Lens(TAIL, low, high, radius)


HEAD = Lens(NOSE, smooth(polar([(23.0, .578), (28, .567), (34, .569), (41, .586), (49, .616), (58, .660), (68.5, .738)]), 8),
            smooth(polar([(23.0, .588), (28, .620), (34, .648), (41, .674), (49, .700), (58, .724), (69.0, .748)]), 8), .014)
UPPER = [(4, .772), (14, .770), (25, .762), (40, .746), (57, .728), (77, .714)]
LOWER = [(30.5, .704), (40, .694), (54, .680), (69, .668)]
cutoff = lambda rows, a, b: [(a + (b - a) * i / 5, parts.trim.lerp1([r[0] for r in rows], [r[1] for r in rows], a + (b - a) * i / 5)) for i in range(6)]
CURVE = [(a / parts.trim.Radial.scale * 180 / math.pi, z) for a, z in smooth(polar(UPPER), 8)]
STROKE_IN = band(cutoff(CURVE, 5, 24.6), .019, .0070)
STROKE_OUT = band(cutoff(CURVE, 27.6, 76), .019, .0070)
ACCENT = band(LOWER, .015, .0060)
MOUTH = oval(.490, .095, .352)
VENT = joined([smooth([(.905, .738), (.960, .672), (1.000, .585), (1.022, .462)], 7), smooth([(1.022, .462), (.948, .548), (.908, .640), (.905, .738)], 7)], (.008, .008))
BASE = smooth([(0, .290), (.22, .274), (.44, .221), (.640, .138)], 6)
SCREEN = full(joined([BASE, smooth([(.640, .138), (.562, -.160), (.480, -.434)], 5), smooth([(.480, -.434), (.30, -.354), (0, -.328)], 6)], (.022, .030), False))
SIDEGLASS = joined([smooth([(.030, .905), (-.21, 1.000), (-.46, 1.092), (-.69, 1.124), (-.92, 1.124), (-1.16, 1.092), (-1.38, 1.036), (-1.640, .952)], 7),
                    smooth([(-1.640, .952), (-1.20, .950), (-.76, .930), (-.30, .911), (.030, .899)], 6)], (.030, .034))
HATCH = kit.closed([(0, -1.392), (.17, -1.396), (.300, -1.416), (.378, -1.468), (.402, -1.550), (.392, -1.650), (.350, -1.752), (.262, -1.832), (.135, -1.872), (0, -1.882)], 5)
DIFFUSER = rounded(full([(0, .428), (.330, .428, .05), (.430, .418, .05), (.600, .376, .05), (.640, .20), (0, .20)]), .02, 5)
PLATE = rounded(full([(0, .676), (.262, .676, .018), (.248, .568, .018), (0, .568)]), .016, 5)


def cuts():
    door = rounded([(.090, .885), (.098, .840, .05), (.160, .740, .12), (.176, .500, .3), (.146, .206, .06), (-.700, .214, .08), (-.800, .420, .4), (-.862, .640, .4), (-.880, .940)], .1, 7, closed=False)
    fuel = rounded([(-1.230, .815), (-1.230, .725), (-1.325, .725), (-1.325, .815)], .046, 7)
    clam = smooth([(.733, .100), (.748, .50), (.757, .95), (.757, 1.35), (.746, 1.65), (.724, 1.86), (.690, 2.01), (.655, 2.12)], 7)
    lead = [(x, .604 - .020 * (abs(x) / .60) ** 2) for x in [-.05 + .05 * i for i in range(14)]]
    lid = smooth([(.392, -1.660), (.452, -1.780), (.520, -1.920), (.556, -2.060), (.562, -2.140), (.562, -2.360)], 7)
    boot = rounded([(.562, .806), (.562, .600, .055), (.300, .555, .5), (-.05, .553)], .05, 7, closed=False)
    return [
        pocket("lamp", NOSE, HEAD.outline(), .052, "gloss", "gloss", cover=True),
        pocket("stroke_in", TAIL, STROKE_IN.outline(), .014, "gloss", "gloss", lip=.004),
        pocket("stroke_out", TAIL, STROKE_OUT.outline(), .014, "gloss", "gloss", lip=.004),
        pocket("accent", TAIL, ACCENT.outline(), .014, "gloss", "gloss", lip=.004),
        pocket("mouth", FRONT, MOUTH, .100, "dark", "dark", rim=("metal", .004)),
        skin("ring", FRONT, oval(.500, .107, .3495), "metal", .0024),
        pocket("vent", SIDE, VENT, .045, "gloss", "dark", lip=.016),
        pocket("diffuser", REAR, DIFFUSER, .090, "satin", "satin", rim=("gloss", .006)),
        pocket("plate", REAR, PLATE, .020, "paint", "paint"),
        pane("dlo", SIDE, SIDEGLASS, .012),
        pane("screen", TOP, SCREEN, .024),
        pane("hatch", TOP, HATCH, .015),
        pocket("cowl", TOP, full([(x, y + .036) for x, y in BASE] + BASE[::-1]), .010, "dark", "dark"),
        parts.flush_handle("handle", -.640, .752, .175, .021, .008),
        seam("door", SIDE, door, .0050, depth=.0004),
        seam("fuel", SIDE, fuel, .0040, True, side=1),
        seam("clam", HOOD, clam, .0045, depth=.0003),
        seam("lead", FRONT, lead, .0045, depth=.0008),
        seam("lid", DECK, lid, .0045, depth=.0003),
        seam("boot", REAR, boot, .0050, depth=.0004),
    ]


def wire(w, pairs=16):
    o = w.outer
    face = lambda f: w.dish + (o - .010 - w.dish) * f ** 1.6
    half = math.pi / pairs
    for sign in (1, -1):
        w.spokes(pairs, lambda f: .0100 + .0035 * f, face, lambda f: .024 - .008 * f, turn=lambda f: sign * half * (.62 - .50 * f), bevel=.0022, start=.050, stations=(0, .15, .35, .58, .80, 1.0))
    w.centre(size=.058)
    w.barrel()


def dress(car):
    parts.light(car, HEAD, HEAD.rail(.010, .985, .0085, "lower", 40), lambda f: .0100 * min(1, .5 + 3 * f) * (1 - .60 * max(0, f - .5) / .5), .0060, raw=True)
    for u, r in ((.285, .0235), (.470, .0215)):
        kit.eye(car, HEAD, u, .58, r, .026, .36)
    for i in range(9):
        u = .600 + .034 * i
        parts.light(car, HEAD, [(u, .26), (u + .012, .86)], .0032, sink=.024, depth=.020, look="metal", steps=1)
    for lens, wide in ((STROKE_IN, .0125), (STROKE_OUT, .0125), (ACCENT, .0095)):
        parts.light(car, lens, [(.012, .5), (.25, .5), (.5, .5), (.75, .5), (.988, .5)], wide * .88, .0052, .006, look="tail", steps=8)
    kit.veil(car, ["stroke_in", "stroke_out", "accent"], "smoke", .0004)
    lines = [.352 + .0205 * i for i in range(-4, 5)]
    parts.slats(car, FRONT, inset(MOUTH, .004), lines, .016, .0046, .003, "metal", -8)
    parts.badge(car, FRONT, (0, .500), .038, "wing")
    parts.badge(car, REAR, (0, .762), .032, "letters", look="gloss")
    parts.fin(car, SIDE, [(.936, .612), (.88, .6125), (.74, .6135), (.540, .6150), (.360, .6165)], .014, .0085, -.0045, "metal")
    parts.fin(car, SIDE, [(.930, .708), (.958, .640), (.985, .565), (1.004, .500)], .030, .010, .010, "paint")
    parts.skirt(car, .108, .004, .010)
    parts.diffuser(car, (.10, .22, .34), .420, .250)
    kit.flap(car, REAR_ARCH)
    kit.bulkhead(car, -1.70, -1.95, .925, half=.46)
    parts.grille(car, REAR, DIFFUSER, "bars", .024, sink=.060, width=.0050, holes=[(.470, .352, .075)])
    kit.pipe(car, .470, .350, .062, stick=.010, shape="oval", squash=.62)
    parts.plate(car, .622, (.44, .095))
    parts.stop(car, TOP, [(.015 * i, -2.300) for i in range(11)], .006)
    kit.mirror(car, -.030, .878, out=.110, lift=.078, size=(.190, .112, .098), rise=.08, foot=(.060, .022))
    parts.wipers(car, spans=((-.56, -.05), (.00, .50)), gap=.036)
    parts.cabin(car, (.345, -.74), wheel_x=-.345, dash=-.08)


LOOKS = {"caliper": dict(color=(.42, .015, .025)), "face": dict(color=(.60, .61, .63), roughness=.18), "metal": dict(color=(.46, .465, .48), roughness=.24),
         "smoke": dict(color=(.20, .004, .008), roughness=.32, opacity=.42),
         "satin": dict(color=(.040, .041, .044), metallic=.5, roughness=.42)}
WHEELS = {"design": wire, "rim": .785, "dish": .052, "width": .235, "poke": .007, "rear": {"width": .272, "dish": .066, "poke": .010}}
