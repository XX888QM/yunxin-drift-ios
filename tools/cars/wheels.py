import math

from mathutils import Matrix, Vector

from mesh import Shell, dedupe, lathe, outward, sweep

LOOK = {"tyre": "rubber", "spokes": "rim", "machined": "face", "disc": "steel", "detail": "dark", "caliper": "caliper", "accent": "accent"}


def lerp(keys, f):
    for (a, *u), (b, *v) in zip(keys, keys[1:]):
        if f <= b:
            k = (f - a) / (b - a)
            k = k * k * (3 - 2 * k)
            return [p + (q - p) * k for p, q in zip(u, v)] if len(u) > 1 else u[0] + (v[0] - u[0]) * k
    return keys[-1][1] if len(keys[-1]) == 2 else list(keys[-1][1:])


class Hub:
    def __init__(self, style, radius, half, side, front):
        self.style, self.radius, self.half, self.side, self.front = style, radius, half, side, front
        self.rim = radius * style.get("rim", .775)
        self.outer = half * .93
        self.dish = self.outer - style.get("dish", .055)
        self.parts = {}

    def put(self, name, verts, faces, angle=35):
        s = self.side
        v = [Vector((s * p[0], p[1], p[2])) for p in verts]
        self.parts.setdefault(name, Shell()).solid(v, faces if s > 0 else [f[::-1] for f in faces], angle)

    def ring(self, name, profile, segments, angle=35, closed=False):
        verts, faces = lathe(profile, segments, closed=closed)
        self.put(name, verts, [f[::-1] for f in faces], angle)

    def spokes(self, count, width, face, depth, turn=0.0, start=.058, end=None, phase=0.0, bevel=.0045, groove=0.0, slant=0.0,
               top="machined", flank="spokes", across=1, stations=(0, .10, .28, .50, .72, .88, .96, 1.0)):
        end = end or self.rim - .0065
        call = lambda k, f: k(f) if callable(k) else lerp(k, f) if isinstance(k, (list, tuple)) else k
        for i in range(count):
            base = math.tau * (i + .5) / count + phase
            rows = []
            for f in stations:
                r = start + (end - start) * f
                w, x, deep = call(width, f) / 2, call(face, f), call(depth, f)
                ch = min(bevel, w * .42)
                a = base + call(turn, f)
                line = [(-w * 1.04, x - deep), (-w, x - ch), (-w + ch, x)]
                if groove:
                    g = max(.0015, (w - ch) * .62)
                    line += [(-g, x), (-g * .72, x - groove), (g * .72, x - groove), (g, x)]
                line += [((w - ch) * (2 * k / across - 1), x) for k in range(1, across)]
                line += [(w - ch, x), (w, x - ch), (w * 1.04, x - deep)]
                rows.append([Vector((xx + slant * t, r * math.cos(a + t / r), r * math.sin(a + t / r))) for t, xx in line])
            m = len(rows[0]) - 1
            flat = {2, m - 3} if groove else set(range(2, 2 + across))
            for name, spans in ((top, flat), (flank, set(range(m)) - flat)):
                v, fs = [], []
                for k in spans:
                    b = len(v)
                    for row in rows:
                        v += [row[k], row[k + 1]]
                    fs += [[b + 2 * q, b + 2 * q + 2, b + 2 * q + 3, b + 2 * q + 1] for q in range(len(rows) - 1)]
                self.put(name, *dedupe(v, fs), angle=32)

    def barrel(self, step=0.0, lip="machined"):
        o, r = self.outer, self.rim
        self.ring(lip, [(o - .012, r + .002), (o - .003, r + .0035), (o, r + .001), (o - .0005, r - .0065), (o - .003, r - .009)], 72, 30)
        if step:
            self.ring(lip, [(o - .003, r - .009), (o - step * .5, r - .012), (o - step, r - .015), (o - step - .001, r - .024)], 60, 30)
            self.ring("spokes", [(o - step - .001, r - .024), (o - step - .02, r - .028), (-self.half * .86, r - .022), (-self.half * .87, r)], 44, 40)
        else:
            self.ring("spokes", [(o - .003, r - .009), (o - .014, r - .012), (o - .030, r - .020), (.02, r - .026), (-self.half * .86, r - .020), (-self.half * .87, r)], 48, 40)

    def centre(self, bolts=5, size=.062, cap="spokes"):
        d = self.dish
        self.ring("spokes", [(d - .040, size + .018), (d - .010, size + .015), (d - .002, size + .006), (d, size), (d, .037), (d - .004, .034)], 40, 30)
        self.ring("machined", [(d - .004, .034), (d + .006, .0325), (d + .009, .029), (d + .009, .0245), (d + .0075, .023)], 32, 30)
        self.ring(cap, [(d + .0075, .023), (d + .0085, .012), (d + .009, 0)], 32, 40)
        for i in range(bolts):
            a = math.tau * i / bolts + math.pi / 10
            c = Matrix.Translation((0, (size - .012) * math.cos(a), (size - .012) * math.sin(a)))
            v, f = lathe([(d + .0005, .0118), (d + .0005, .0085)], 10, matrix=c)
            self.put("detail", v, [k[::-1] for k in f])
            v, f = lathe([(d - .004, .0076), (d + .0055, .0076), (d + .008, .0060), (d + .008, 0)], 6, matrix=c)
            self.put("machined", v, [k[::-1] for k in f], 25)

    def studs(self, name, count, r, x, size=.0050, height=.0045):
        for i in range(count):
            a = math.tau * (i + .5) / count
            c = Matrix.Translation((0, r * math.cos(a), r * math.sin(a)))
            v, f = lathe([(x - .001, size), (x + height * .7, size), (x + height, size * .7), (x + height, 0)], 6, matrix=c)
            self.put(name, v, [k[::-1] for k in f], 25)


def multi(w, count=10):
    o = w.outer
    face = lambda f: w.dish + (o - .010 - w.dish) * f ** 1.75
    w.spokes(count, lambda f: .033 - .012 * math.sin(math.pi * min(1, f * 1.08)) + .022 * max(0, f - .72) ** 1.3 / .28 ** 1.3, face, lambda f: .030 - .006 * f)
    w.centre()
    w.barrel()


def turbine(w, count=15):
    o = w.outer
    face = lambda f: w.dish + (o - .010 - w.dish) * f ** 1.5
    w.spokes(count, lambda f: .017 + .020 * f ** 1.2, face, lambda f: .026 - .004 * f, turn=lambda f: .52 * f ** 1.3 * (-w.side), slant=.30 * w.side, bevel=.003)
    w.centre(bolts=5, size=.066)
    w.barrel()


def lattice(w, count=10):
    o = w.outer
    face = lambda f: w.dish + (o - .014 - w.dish) * f ** 1.6
    half = math.pi / count
    split = .36
    w.spokes(count, lambda f: .020 - .004 * f, lambda f: face(f * split), .026, end=.058 + (w.rim - .0645) * split, bevel=.0035, stations=(0, .3, .7, 1.0))
    for sign in (1, -1):
        w.spokes(count, lambda f: .0135 + .006 * max(0, f - .7) / .3, lambda f: face(split + (1 - split) * f), .022, turn=lambda f: sign * half * f ** .92,
                 start=.058 + (w.rim - .0645) * split - .006, bevel=.003, stations=(0, .2, .45, .7, .9, 1.0))
    w.centre(size=.060)
    w.barrel()
    w.studs("machined", count, w.rim - .017, o - .016, .0038, .004)


def split5(w, count=5):
    o = w.outer
    face = lambda f: w.dish + (o - .010 - w.dish) * f ** 1.7
    for sign in (1, -1):
        w.spokes(count, [(0, .034), (.5, .026), (.85, .029), (1, .046)], face, lambda f: .034 - .008 * f, turn=lambda f: sign * (.205 + .030 * f), groove=.0035)
    w.spokes(count, [(0, .075), (1, .040)], lambda f: w.dish - .006 - .010 * f, .02, end=.105, top="spokes", stations=(0, .5, 1))
    w.centre(size=.068)
    w.barrel()


def deepdish(w, count=6):
    step = w.style.get("step", .052)
    x = w.outer - step - .004
    w.dish = x - .020
    w.spokes(count, [(0, .050), (.5, .040), (1, .066)], lambda f: w.dish + .016 * f ** 1.4, lambda f: .030 - .008 * f, end=w.rim - .022, bevel=.006, groove=.004)
    w.centre(size=.066)
    w.barrel(step)
    w.studs("machined", count * 5, w.rim - .0185, w.outer - step - .001, .0036, .0036)


def offroad(w, count=8):
    o = w.outer
    w.dish = o - .034
    w.spokes(count, [(0, .046), (.45, .043), (.8, .060), (1, .098)], lambda f: w.dish + .010 * math.sin(math.pi * f) + .008 * f, .034, end=w.rim - .020, bevel=.007, top="spokes")
    w.ring("spokes", [(o - .020, w.rim - .016), (o - .022, w.rim - .038), (o - .024, w.rim - .044), (o - .040, w.rim - .046)], 56, 30)
    w.ring("machined", [(o - .016, w.rim + .006), (o + .001, w.rim + .006), (o + .003, w.rim + .003), (o + .003, w.rim - .017), (o, w.rim - .020), (o - .022, w.rim - .021)], 72, 30)
    w.ring("spokes", [(o - .022, w.rim - .021), (.02, w.rim - .030), (-w.half * .86, w.rim - .020), (-w.half * .87, w.rim)], 44, 40)
    w.studs("detail", 20, w.rim - .006, o + .0028, .0062, .0045)
    w.centre(bolts=6, size=.070)


def monoblock(w, count=7):
    o = w.outer
    face = lambda f: w.dish + (o - .010 - w.dish) * f ** 1.3
    pitch = lambda f: math.tau * (.058 + (w.rim - .0645) * f) / count
    w.spokes(count, lambda f: pitch(f) * (1.0 - .36 * math.sin(math.pi * min(1, max(0, (f - .25) / .75)) * .92) ** .8), face, .022, bevel=.004, across=6, stations=(0, .15, .28, .42, .58, .74, .88, 1.0))
    w.centre(size=.060)
    w.barrel()


def star(w, count=5):
    o = w.outer
    face = lambda f: w.dish + (o - .010 - w.dish) * f ** 2.0
    w.spokes(count, [(0, .070), (.35, .050), (.75, .058), (1, .092)], face, lambda f: .040 - .012 * f, bevel=.009, groove=.006)
    w.centre(size=.068)
    w.barrel()


DESIGNS = {"multi": multi, "turbine": turbine, "mesh": lattice, "split5": split5, "deepdish": deepdish, "offroad": offroad, "monoblock": monoblock, "star": star}


def road_tyre(w):
    h, r, rim = w.half, w.radius, w.rim
    g = .0065
    tread = []
    for u in (-.45, 0, .45):
        tread += [(h * u - .0065, r), (h * u, r - g), (h * u + .0065, r)]
    s = r - rim
    w.ring("tyre", [(-h * .84, rim - .004), (-h, rim + s * .44), (-h * .95, r - s * .27), (-h * .80, r - .0015)] + tread + [
        (h * .80, r - .0012), (h * .90, r - s * .11), (h * .965, r - s * .29), (h * .987, r - s * .45), (h, r - s * .52),
        (h * 1.003, rim + s * .40), (h * .995, rim + s * .38), (h, rim + s * .29), (h * .985, rim + s * .19),
        (h * .95, rim + .007), (h * .84, rim - .006)], 56, 50)
    v, f = [], []
    for i in range(44):
        a = math.tau * i / 44
        b = len(v)
        for da, u, lift in ((0, .60, 0), (.030, .60, 0), (.044, .80, -.0010), (.050, .895, -.0080), (.037, .895, -.0080), (.022, .80, -.0010)):
            v.append((h * u, (r + lift) * math.cos(a + da), (r + lift) * math.sin(a + da)))
        f += [[b, b + 1, b + 2, b + 5], [b + 5, b + 2, b + 3, b + 4]]
    w.put("detail", v, f, 20)


def lug_tyre(w, tall=.012):
    count = w.style.get("lugs", 26)
    h, r, rim = w.half, w.radius - tall, w.rim
    s = r - rim
    w.ring("tyre", [(-h * .84, rim - .004), (-h, rim + s * .35), (-h * .97, r - s * .18), (-h * .84, r), (h * .84, r), (h * .95, r - s * .10), (h * .99, r - s * .30),
                    (h, r - s * .40), (h * 1.004, rim + s * .41), (h * .992, rim + s * .39), (h * .99, rim + s * .31), (h, rim + s * .29), (h * .98, rim + s * .16),
                    (h * .90, rim + .002), (h * .84, rim - .006)], 56, 50)

    def lug(a, u0, u1, da0, da1, skew, drop=0.0):
        v = []
        for lift, k in ((-.004, 1.0), (tall, .86)):
            for u, s in ((u0, 0), (u1, 0), (u1, 1), (u0, 1)):
                mu, md = (u0 + u1) / 2, (da0 + da1) / 2
                uu = mu + (u - mu) * k
                da = md + ((da1 if s else da0) - md) * k + skew * (u - mu)
                edge = drop * max(0, abs(uu) - .80) / .15
                rr = r + lift - edge * tall * 1.5
                v.append(Vector((h * uu, rr * math.cos(a + da), rr * math.sin(a + da))))
        f = [[4, 5, 6, 7]] + [[k, (k + 1) % 4, 4 + (k + 1) % 4, 4 + k] for k in range(4)]
        v, f = outward(v, f + [[3, 2, 1, 0]])
        w.put("tyre", v, [k if w.side > 0 else k for k in f][:-1] if len(f) == 6 else f, 25)

    step = math.tau / count
    for i in range(count):
        a = i * step
        long = .94 if i % 2 else 1.0
        lug(a, .56, .98 * long, 0, step * .62, .05, 1)
        lug(a + step * .5, -.98 * long, -.56, 0, step * .62, .05, 1)
        lug(a + step * .2, .06, .46, 0, step * .60, -.10)
        lug(a + step * .7, -.46, -.06, 0, step * .60, -.10)


TYRES = {"road": road_tyre, "lug": lug_tyre}


def brake(w):
    s = w.style
    rotor = w.rim * s.get("rotor", .70)
    x0 = min(-.010, w.dish - .056)
    w.ring("disc", [(x0 - .026, .075), (x0 - .026, rotor), (x0 - .017, rotor), (x0 - .016, rotor - .006), (x0 - .010, rotor - .006), (x0 - .009, rotor), (x0, rotor), (x0, .112)], 44, 25)
    w.ring("detail", [(x0, .112), (x0 + .003, .110), (x0 + .003, .100), (x0 + .024, .092), (x0 + .024, 0)], 28, 30)
    v, fs = [], []
    for j in range(16):
        for k in range(3):
            a = math.tau * (j + k * .30) / 16
            r = .126 + k * (rotor - .144) / 2
            b = len(v)
            for q in range(6):
                t = math.tau * q / 6
                v.append(Vector((x0 + .0006, r * math.cos(a) + .0042 * math.cos(t), r * math.sin(a) + .0042 * math.sin(t))))
            fs.append([b + q for q in range(6)])
    w.put("detail", v, fs)
    centre = math.radians(s.get("caliper", (168, 12))[0 if w.front else 1])
    span = math.radians(30 if w.front else 24)
    inner, outer = rotor - (.064 if w.front else .054), rotor + .013
    rows = []
    steps = 16
    for i in range(steps + 1):
        f = i / steps
        a = centre + (f - .5) * 2 * span
        e = min(1, min(f, 1 - f) * 6 + .45)
        waist = .0050 * math.exp(-((f - .5) / .10) ** 2)
        xo, xi = x0 + .012 + .022 * e - waist, x0 - .050 * e
        ri, ro = inner + .012 * (1 - e) + waist, outer - .012 * (1 - e) - waist * .6
        pts = [(xi, ri), (xi, ro - .006), (xi + .008, ro), (xo - .012, ro), (xo - .003, ro - .008), (xo, ro - .018), (xo, ri + .012), (xo - .005, ri + .002), (xo - .010, ri)]
        rows.append([Vector((x, r * math.cos(a), r * math.sin(a))) for x, r in pts])
    v, f = outward(*sweep(rows))
    w.put("caliper", v, f, 40)


def wheel(style, radius, half, side, front):
    w = Hub(style, radius, half, side, front)
    TYRES[style.get("tyre", "road")](w)
    design = style["design"]
    (DESIGNS[design] if isinstance(design, str) else design)(w, **({"count": style["count"]} if "count" in style else {}))
    brake(w)
    looks = {**LOOK, **style.get("looks", {})}
    return {name: (looks[name], shell) for name, shell in w.parts.items()}
