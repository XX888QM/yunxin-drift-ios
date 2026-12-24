import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from prepare_surface_graphs import Graph, distance, document, upside


def unlit(g, color, opacity=None, cut=None, added=False):
    extra = {}
    if opacity is not None:
        extra["opacity"] = opacity
    if cut is not None:
        extra["opacityThreshold"] = cut
    g.output = g.node("ND_realitykit_unlit_surfaceshader", [("out", "token")], color=color, applyPostProcessToneMap=("boolean", True),
                      hasPremultipliedAlpha=("boolean", added), **extra)


def colour(g, x, y, z):
    return g.node("ND_combine3_color3", [("out", "color3")], in1=x, in2=y, in3=z)


def dot(g, a, b):
    return g.node("ND_dotproduct_vector3", [("out", "float")], in1=a, in2=b)


def power(g, a, b):
    return g.node("ND_power_float", [("out", "float")], in1=a, in2=("float", b))


def least(g, a, b):
    return g.node("ND_min_float", [("out", "float")], in1=a, in2=b if isinstance(b, type(a)) else ("float", b))


def most(g, a, b):
    return g.node("ND_max_float", [("out", "float")], in1=a, in2=b if isinstance(b, type(a)) else ("float", b))


def fraction(g, a):
    return a - g.one("floor", a)


def clock(g):
    return g.node("ND_time_float", [("out", "float")])


def level(g, file, uv, lod, kind="color3"):
    return g.node("ND_RealityKitTexture2DLOD_" + kind, [("out", kind)], file=file, texcoord=uv, lod=lod, no_flip_v=("boolean", True),
                  u_wrap_mode=("string", "clamp_to_edge"), v_wrap_mode=("string", "clamp_to_edge"), mag_filter=("string", "linear"),
                  min_filter=("string", "linear"), mip_filter=("string", "linear"))


def nearest(g, file, uv, kind="vector4", mip="linear"):
    return g.node("ND_RealityKitTexture2D_" + kind, [("out", kind)], file=file, texcoord=uv, no_flip_v=("boolean", True),
                  u_wrap_mode=("string", "repeat"), v_wrap_mode=("string", "repeat"), mag_filter=("string", "nearest"),
                  min_filter=("string", "linear"), mip_filter=("string", mip), max_anisotropy=("integer", 4))


class Scene:
    def __init__(self, g):
        self.g = g
        self.glow = g.param("Glow", "asset", "")
        self.origin = g.param("Origin", "vector2", (0, 0))
        self.span = g.param("Span", "vector2", (0.001, 0.001))
        self.ambient = g.param("Ambient", "color3", (0.02, 0.025, 0.05))
        self.place = g.position()
        self.x, self.y, self.z = g.split(self.place)
        self.normal = g.normal()
        self.nx, self.ny, self.nz = g.split(self.normal)

    def light(self, reach):
        g = self.g
        spot = g.join(self.x + self.nx * reach, self.z + self.nz * reach)
        r, gr, b, h = g.split(g.texture(self.glow, upside(g, (spot - self.origin) * self.span), kind="vector4", wrap="clamp_to_edge", anisotropy=1))
        above = most(g, self.y - h * 32.0, 0.0) * 0.17
        fade = g.node("ND_divide_float", [("out", "float")], in1=("float", 1.0), in2=above * above + 1.0)
        return colour(g, r * r, gr * gr, b * b) * (fade * 5.0)

    def ray(self):
        g = self.g
        gap = self.place - g.node("ND_realitykit_cameraposition_vector3", [("out", "vector3")])
        return gap

    def shine(self, gap, far, mirror):
        g = self.g
        look = gap / far
        facing = dot(g, look, self.normal)
        fresnel = power(g, g.clamp(1 + facing, 0.0, 1.0), 4.0)
        tx = self.nz
        tz = self.nx * -1
        lx, ly, lz = g.split(look)
        slide = lx * tx + lz * tz
        out = most(g, facing * -1, 0.10)
        along = self.x * tx + self.z * tz
        u = (along + slide / out * 26.0) * 0.0156
        v = (self.y + ly / out * 26.0) * 0.0286
        picture = g.texture(mirror, g.join(u, g.clamp(v, 0.01, 0.99)), anisotropy=1)
        return picture, fresnel


def facade():
    g = Graph("Facade")
    walls, mask, rooms, mirror, palette = (g.param(n, "asset", "") for n in ("Walls", "Mask", "Rooms", "Mirror", "Palette"))
    grid = g.param("Grid", "float", 8.0)
    columns = g.param("Columns", "float", 8.0)
    tile = g.param("Tile", "vector2", (0.125, 0.16667))
    top = g.param("Top", "float", 0.0)
    room = g.param("Room", "vector3", (3.2, 3.2, 5.0))
    detail = g.param("Detail", "float", 0.077)
    shine = g.param("Shine", "float", 0.5)
    glowing = g.param("Power", "float", 2.0)
    sink = g.param("Sink", "float", 0.0)
    scene = Scene(g)
    uv = g.uv(0)
    seed, hue = g.split(g.uv(1))
    base = g.texture(walls, uv, anisotropy=6)
    glass, lit, gloss = g.split(g.texture(mask, uv, kind="vector3", anisotropy=4))
    paint = g.texture(palette, g.join(hue, 0.5), wrap="clamp_to_edge", anisotropy=1)
    gap = scene.ray()
    far = g.node("ND_magnitude_vector3", [("out", "float")], in_=gap)
    vx, vy, vz = g.split(gap)
    rw, rh, rd = g.split(room)
    cell = uv * grid
    cu, cv = g.split(cell)
    px = g.clamp(fraction(g, cu), 0.01, 0.99) * 2.0 - 1.0
    py = g.clamp(fraction(g, cv), 0.01, 0.99) * 2.0 - 1.0
    dx = (vx * scene.nz - vz * scene.nx) / rw
    dy = vy / rh
    dz = most(g, (vx * scene.nx + vy * scene.ny + vz * scene.nz) * -1, 0.001) / rd
    tiny = 0.00001
    ax = most(g, g.one("absval", dx), tiny)
    ay = most(g, g.one("absval", dy), tiny)
    kx = (1 - px * g.one("sign", dx)) / ax
    ky = (1 - py * g.one("sign", dy)) / ay
    kz = g.node("ND_divide_float", [("out", "float")], in1=("float", 2.0), in2=dz)
    k = least(g, least(g, kx, ky), kz)
    hx = px + dx * k
    hy = py + dy * k
    deep = g.clamp(dz * k * 0.5)
    shrink = g.node("ND_divide_float", [("out", "float")], in1=("float", 0.5), in2=deep + 1.0)
    ru = g.clamp(hx * shrink + 0.5, 0.012, 0.988)
    rv = g.clamp(hy * shrink + 0.5, 0.012, 0.988)
    index = g.one("floor", seed)
    bright = seed - index
    row = g.one("floor", index / columns)
    column = index - row * columns
    tw, th = g.split(tile)
    where = g.join((column + ru) * tw, 1 - top - (row + 1 - rv) * th)
    lod = g.clamp(g.one("ln", far * detail + 0.2) * 1.44, 0.0, 5.0)
    inside = level(g, rooms, where, lod)
    inside = inside * inside * 0.5 + inside * 0.5
    under = 1 - rv
    dim = (deep * -0.35 + 1.0) * (1 - sink * under * under)
    indoors = inside * (bright * bright * dim) * glowing
    lamp = scene.light(1.6)
    wall = base * paint
    outside = wall * (scene.ambient * (scene.ny * 0.3 + 1.0) + lamp)
    picture, fresnel = scene.shine(gap, far, mirror)
    body = g.mix(outside, indoors, glass) + base * lit * 2.6
    sheen = (glass * 0.95 + gloss * 0.5) * (fresnel * 0.90 + 0.14) * shine
    unlit(g, body * (1 - glass * fresnel * 0.55) + picture * picture * sheen)
    return g


def block(name="Block", moving=False):
    g = Graph(name)
    sheet, mirror = (g.param(n, "asset", "") for n in ("Sheet", "Mirror"))
    scene = Scene(g)
    uv = g.uv(0)
    gloss, shining = g.split(g.uv(1))
    base = g.texture(sheet, uv, anisotropy=4)
    gap = scene.ray()
    far = g.node("ND_magnitude_vector3", [("out", "float")], in_=gap)
    lamp = scene.light(0.7)
    shade = scene.ny * 0.28 + 0.80
    picture, fresnel = scene.shine(gap, far, mirror)
    if moving:
        flash = g.step(fraction(g, clock(g) * 0.85 + gloss), 0.84, 0.88)
        shining = shining * g.mix(1.0, flash, g.step(gloss, 2.8, 2.9))
        gloss = gloss * (1 - g.step(gloss, 2.8, 2.9))
    color = base * (scene.ambient * (scene.ny * 0.5 + 1.0) + lamp * shade) + base * shining
    unlit(g, color + picture * (gloss * (fresnel * 0.8 + 0.06)))
    if moving:
        path = g.param("Path", "vector3", (100, 0, 0))
        period = g.param("Period", "float", 10.0)
        begin = g.param("Begin", "float", 0.0)
        g.bend(path * fraction(g, clock(g) / period + begin))
    return g


def neon():
    g = Graph("Neon")
    sheet = g.param("Sheet", "asset", "")
    glowing = g.param("Power", "float", 2.0)
    mood, bright = g.split(g.uv(1))
    seed = fraction(g, mood)
    c = g.texture(sheet, g.uv(0), anisotropy=6)
    r, gr, b = g.split(c)
    top = most(g, most(g, r, gr), b)
    now = clock(g)
    wobble = g.one("sin", now * 31.0 + seed * 57.0) * g.one("sin", now * 7.3 + seed * 91.0) * g.one("sin", now * 1.7 + seed * 13.0)
    show = g.step(mood, 0.98, 1.0)
    broken = g.step(seed, 0.90, 0.91) * (1 - show)
    pulse = g.one("sin", now * 2.4 + seed * 40.0) * 0.5 + 0.5
    breathing = g.step(seed, 0.70, 0.71) * (1 - broken) * (1 - show)
    hum = 1 - broken * g.step(wobble, 0.16, 0.2) * 0.85 - breathing * pulse * 0.45
    cu, cv = g.split(g.uv(0) * 4.0)
    dx, dy = fraction(g, cu) - 0.5, fraction(g, cv) - 0.5
    ring = g.node("ND_magnitude_vector2", [("out", "float")], in_=g.join(dx, dy))
    swell = power(g, g.one("sin", ring * 19.0 - now * 2.3 + seed * 6.0) * 0.5 + 0.5, 3.0)
    hum = hum * g.mix(1.0, swell * 0.62 + 0.70, show)
    unlit(g, c * (top * top * glowing + 0.35) * (bright * hum))
    return g


def screen():
    g = Graph("Screen")
    sheet = g.param("Sheet", "asset", "")
    glowing = g.param("Power", "float", 2.0)
    u, v = g.split(g.uv(0))
    speed, dots = g.split(g.uv(1))
    now = clock(g)
    c = g.texture(sheet, g.join(u + now * speed, v), anisotropy=4)
    far = distance(g)
    px = fraction(g, u * dots) - 0.5
    py = fraction(g, v * dots) - 0.5
    pixel = 1 - g.step(px * px + py * py, 0.10, 0.22)
    near = g.clamp(1.25 - far * dots * 0.00016)
    beam = g.one("sin", v * 80.0 - now * 5.0) * 0.06 + 0.97
    calm = g.mix(g.step(far, 9.0, 38.0) * 0.66 + 0.34, 1.0, g.step(dots, 80.0, 90.0))
    unlit(g, c * (g.mix(0.72, pixel * 1.5, near) * beam) * (glowing * calm))
    return g


def tower():
    g = Graph("Tower")
    lights = g.param("Lights", "asset", "")
    glowing = g.param("Power", "float", 1.0)
    ambient = g.param("Ambient", "color3", (0.02, 0.025, 0.05))
    low = g.param("Low", "color3", (0.16, 0.06, 0.10))
    high = g.param("High", "color3", (0.045, 0.030, 0.075))
    u, v = g.split(g.uv(0))
    look, crown = g.split(g.uv(1))
    style = g.one("floor", look)
    warm = look - style
    r, gr, b, a = g.split(nearest(g, lights, g.join(u, v) * 0.0078125))
    fu, fv = fraction(g, u), fraction(g, v)
    far = distance(g)
    soft = g.clamp(far * 0.0005 + 0.03, 0.03, 0.24)
    wide = g.step(style, 0.5, 1.5) * 0.09 + 0.40
    tall = g.step(style, 1.5, 2.5) * 0.10 + 0.30
    pane = (1 - g.step(g.one("absval", fu - 0.5), wide - soft, wide + soft)) * (1 - g.step(g.one("absval", fv - 0.5), tall - soft, tall + soft))
    on = g.step(a, warm * -0.42 + 0.88, warm * -0.42 + 0.95)
    post = g.step(g.one("absval", fu - 0.5), 0.015, 0.045)
    inside = (fv * 0.75 + 0.35) * (post * 0.65 + 0.35)
    glow = colour(g, r * r, gr * gr, b * b) * (on * pane * inside) * glowing
    x, y, z = g.split(g.position())
    rise = g.step(y, 0.0, 120.0)
    wall = ambient * ((1.3 - rise * 0.9) * (1 - pane * 0.55))
    stripe = 1 - g.step(g.one("absval", fv - 0.03), 0.02, 0.06)
    air = g.step(far, 60.0, 760.0) * (0.86 - rise * 0.34)
    unlit(g, g.mix(wall + glow + colour(g, crown * 0.30, crown * 0.75, crown) * stripe, g.mix(low, high, rise), air))
    return g


def canopy():
    g = Graph("Canopy")
    atlas = g.param("Atlas", "asset", "")
    tint = g.param("Tint", "color3", (1, 1, 1))
    cut = g.param("Cut", "float", 0.42)
    sway = g.param("Sway", "float", 0.03)
    scene = Scene(g)
    weight, depth = g.split(g.uv(1))
    r, gr, b, alpha = g.split(g.texture(atlas, g.uv(0), kind="vector4", anisotropy=4))
    far = distance(g)
    base = colour(g, r, gr, b) * tint * (depth * 0.7 + 0.3)
    unlit(g, base * (scene.ambient * 1.4 + scene.light(0.0)), g.clamp(alpha * (g.clamp(far * 0.006, 0, 1.1) + 1.0)), cut)
    wave = clock(g) * 1.5 + scene.x * 0.4 + scene.z * 0.3
    swing = g.one("sin", wave) + g.one("sin", wave * 2.3) * 0.4
    g.bend(g.join(swing * sway * weight, 0.0, swing * sway * weight * 0.6))
    return g


def steam():
    g = Graph("Steam")
    noise = g.param("Noise", "asset", "")
    color = g.param("Color", "color3", (0.5, 0.55, 0.6))
    scene = Scene(g)
    u, v = g.split(g.uv(0))
    seed, strength = g.split(g.uv(1))
    now = clock(g)
    one = g.split(g.texture(noise, g.join(u * 0.35 + seed + v * 0.1, v * 0.30 - now * 0.11 + seed), kind="vector3", anisotropy=1))[0]
    two = g.split(g.texture(noise, g.join(u * 0.8 - seed, v * 0.62 - now * 0.23), kind="vector3", anisotropy=1))[0]
    side = 1 - g.one("absval", u - 0.5) * 2.0
    body = g.step(one * 0.62 + two * 0.5, 0.42, 0.85) * g.step(side, 0.0, 0.75) * g.step(v, 0.0, 0.12) * (1 - g.step(v, 0.35, 1.0))
    near = g.step(distance(g), 3.0, 9.0)
    unlit(g, color * (scene.ambient * 2.0 + scene.light(0.0)), g.clamp(body * strength * near))
    return g


def water():
    g = Graph("Water")
    mirror, noise = (g.param(n, "asset", "") for n in ("Mirror", "Noise"))
    bank = g.param("Bank", "float", 150.0)
    scene = Scene(g)
    now = clock(g)
    one = g.split(g.texture(noise, g.join(scene.x * 0.021 + now * 0.012, scene.z * 0.052 - now * 0.016), kind="vector3", anisotropy=2))[0]
    two = g.split(g.texture(noise, g.join(scene.x * 0.083 - now * 0.021, scene.z * 0.19 + now * 0.014), kind="vector3", anisotropy=2))[0]
    wave = (one - 0.5) + (two - 0.5) * 0.6
    gap = scene.ray()
    far = g.node("ND_magnitude_vector3", [("out", "float")], in_=gap)
    lx, ly, lz = g.split(gap / far)
    travel = most(g, (scene.z * -1 + bank) / most(g, lz, 0.05), 0.0)
    u = (scene.x + lx * travel) * 0.0156 + wave * 0.05
    v = ly * travel * -0.0286 + wave * 0.55 + 0.06
    seen = g.texture(mirror, g.join(u, g.clamp(v, 0.01, 0.99)), anisotropy=1)
    fresnel = power(g, g.clamp(ly + 1.0), 3.0)
    lamp = scene.light(0.0)
    unlit(g, seen * (fresnel * 1.5 + 0.10) + scene.ambient * 0.35 + lamp * 0.02)
    return g


def sheen():
    g = Graph("Sheen")
    mirror, noise = (g.param(n, "asset", "") for n in ("Mirror", "Noise"))
    lamp = g.param("Lamp", "color3", (1.0, 0.6, 0.3))
    gap = g.param("Gap", "float", 32.0)
    first = g.param("First", "float", 0.35)
    glowing = g.param("Power", "float", 1.0)
    lateral, along = g.split(g.uv(0))
    wall, lit = g.split(g.uv(1))
    x, y, z = g.split(g.position())
    rx, ry, rz = g.split(g.normal())
    ray = g.position() - g.node("ND_realitykit_cameraposition_vector3", [("out", "vector3")])
    far = g.node("ND_magnitude_vector3", [("out", "float")], in_=ray)
    lx, ly, lz = g.split(ray / far)
    now = clock(g)
    pool = g.split(g.texture(noise, g.join(x * 0.036, z * 0.036), kind="vector3", anisotropy=1))[0]
    chop = g.split(g.texture(noise, g.join(x * 0.41 + now * 0.05, z * 0.41 - now * 0.04), kind="vector3", anisotropy=2))
    calm = g.node("ND_divide_float", [("out", "float")], in1=("float", 0.080), in2=far * 0.035 + 1.0)
    nx, nz = (chop[0] - 0.5) * calm, (chop[2] - 0.5) * calm
    cx, cz = x * 1.7, z * 1.7
    kx, kz = g.one("floor", cx), g.one("floor", cz)
    fx, fz = cx - kx - 0.5, cz - kz - 0.5
    seed = fraction(g, g.one("sin", kx * 12.9898 + kz * 78.233) * 437.585)
    age = fraction(g, now * 1.15 + seed)
    d = most(g, g.node("ND_magnitude_vector2", [("out", "float")], in_=g.join(fx, fz)), 0.02)
    crest = d - age * 0.44
    hoop = (1 - g.step(g.one("absval", crest), 0.0, 0.085)) * g.one("sin", crest * 62.0) * (1 - age) * (1 - g.step(far, 9.0, 24.0))
    nx, nz = nx + fx / d * hoop * 0.16, nz + fz / d * hoop * 0.16
    facing = lx * nx + ly + lz * nz
    ox, oy, oz = lx - facing * nx * 2.0, ly - facing * 2.0, lz - facing * nz * 2.0
    oy = most(g, oy, 0.012)
    side = ox * rx + oz * rz
    ahead = oz * rx - ox * rz
    way = g.one("sign", side)
    reach = least(g, (wall - way * lateral) / most(g, g.one("absval", side), 0.05), 130.0)
    u = (along + ahead * reach) * 0.0156 + way * 0.31
    v = oy * reach * 0.0286 + 0.012
    seen = [level(g, mirror, g.join(fraction(g, u), g.clamp(v * k, 0.012, 0.985)), g.clamp(reach * 0.012, 0.0, 2.0)) for k in (0.72, 1.0, 1.36)]
    street = seen[0] * 0.34 + seen[1] * 0.40 + seen[2] * 0.26
    fly = g.node("ND_divide_float", [("out", "float")], in1=("float", 8.1), in2=oy)
    where = (along + ahead * fly) / gap - first
    slot = g.one("floor", where + 0.5)
    odd = (slot * 0.5 - g.one("floor", slot * 0.5)) * 4.0
    off = lateral + side * fly - (1 - odd) * 6.6
    broad = fly * 0.030 + 0.42
    line = off / broad
    drift = g.one("absval", where - slot)
    streak = g.node("ND_divide_float", [("out", "float")], in1=("float", 1.0), in2=line * line * line * line * 1.4 + line * line * 1.6 + 1.0) * (1 - g.step(drift, 0.04, 0.47))
    streak = streak * lit * (1 - g.step(fly, 70.0, 170.0))
    fresnel = power(g, g.clamp(facing + 1.0), 4.0) * 0.94 + 0.045
    film = g.step(pool, 0.36, 0.60) * 0.62 + 0.38
    fade = 1 - g.step(far, 34.0, 120.0) * 0.75
    body = (street * street * 1.5 + street * 0.35) * glowing + lamp * streak
    unlit(g, body * (fresnel * film * fade), g.clamp(film * 0.0), added=True)
    return g


def rain():
    g = Graph("Rain")
    scene = Scene(g)
    u, v = g.split(g.uv(0))
    seed, high = g.split(g.uv(1))
    far = distance(g)
    slim = 1 - g.one("absval", u - 0.5) * 2.0
    body = g.step(slim, 0.0, 0.8) * g.step(v, 0.0, 0.25) * (1 - g.step(v, 0.55, 1.0))
    seen = g.step(far, 1.6, 4.5) * (1 - g.step(far, 34.0, 78.0))
    unlit(g, scene.ambient * 5.0 + scene.light(0.0) * 1.5 + (0.030, 0.036, 0.050), g.clamp(body * seen * 0.50))
    drop = fraction(g, clock(g) * 11.5 / high + seed) * high
    g.bend(g.join(drop * 0.055, drop * -1.0, drop * 0.03))
    return g


def people():
    g = Graph("People")
    atlas = g.param("Atlas", "asset", "")
    scene = Scene(g)
    own, _ = g.split(g.uv(1))
    r, gr, b, alpha = g.split(g.texture(atlas, g.uv(0), kind="vector4", anisotropy=4))
    far = distance(g)
    unlit(g, colour(g, r, gr, b) * (scene.ambient * 2.0 + scene.light(0.0) * 1.05 + own), g.clamp(alpha * (g.clamp(far * 0.006, 0, 0.6) + 1.0)), ("float", 0.5))
    return g


def beam():
    g = Graph("Beam")
    color = g.param("Color", "color3", (0.30, 0.34, 0.55))
    u, v = g.split(g.uv(0))
    seed, wide = g.split(g.uv(1))
    now = clock(g)
    core = 1 - g.one("absval", u - 0.5) * 2.0
    fade = g.step(core, 0.0, 1.0) * (1 - v) * (1 - v)
    unlit(g, color * fade, g.clamp(fade * 0.0), added=True)
    turn = now * 0.16 + seed * 6.28
    g.bend(g.join(g.one("sin", turn) * v * wide, 0.0, g.one("cos", turn * 0.7) * v * wide))
    return g


if __name__ == "__main__":
    open(sys.argv[1], "w").write(document([facade(), block(), block("Mover", True), neon(), screen(), tower(), canopy(), steam(), water(), sheen(), rain(), people(), beam()]))
