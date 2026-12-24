import math
import sys

from prepare_surface_graphs import Graph, compass, distance, document

SODIUM = (1.0, 0.50, 0.17)
TEAL = (0.30, 0.78, 1.0)


def colour(g, x, y, z):
    return g.node("ND_combine3_color3", [("out", "color3")], in1=x, in2=y, in3=z)


def camera(g):
    return g.node("ND_realitykit_cameraposition_vector3", [("out", "vector3")])


def clock(g):
    return g.node("ND_time_float", [("out", "float")])


def dot(g, a, b):
    return g.node("ND_dotproduct_vector3", [("out", "float")], in1=a, in2=b)


def most(g, a, b):
    return g.node("ND_max_float", [("out", "float")], in1=a, in2=g.wrap(b, "float"))


def least(g, a, b):
    return g.node("ND_min_float", [("out", "float")], in1=a, in2=g.wrap(b, "float"))


def over(g, a, b):
    return g.node("ND_divide_float", [("out", "float")], in1=g.wrap(a, "float"), in2=b)


def relief(g, sample, strength):
    r, green, _ = g.split(sample)
    return g.join((r - 0.5) * 2 * strength, (green - 0.5) * 2 * strength, 1.0)


def lamps(g, code):
    lamp = g.param("Lamp", "color3", SODIUM)
    cool = g.param("Cool", "color3", TEAL)
    power = g.param("Power", "float", 3.0)
    share = (code - 0.02) * 2.1277 - 1
    return lamp * (g.clamp(share) * power) + cool * (g.clamp(share * -1) * power)


def shine(g, color, opacity, premultiplied=True):
    g.output = g.node("ND_realitykit_unlit_surfaceshader", [("out", "token")], color=color, opacity=opacity,
                      applyPostProcessToneMap=("boolean", True), hasPremultipliedAlpha=("boolean", premultiplied))


def steel():
    g = Graph("HarborSteel")
    palette, grime = g.param("Palette", "asset", ""), g.param("Grime", "asset", "")
    code, open_ = g.split(g.uv(1))
    index = g.one("floor", code)
    light = lamps(g, code - index)
    column = (index + 0.5) * (1.0 / 64)
    paint = g.texture(palette, g.join(column, 0.8333), kind="vector4", wrap="clamp_to_edge", anisotropy=1)
    trait = g.texture(palette, g.join(column, 0.5), kind="vector4", wrap="clamp_to_edge", anisotropy=1)
    pr, pg, pb, _ = g.split(paint)
    age, blink, _, _ = g.split(g.texture(palette, g.join(column, 0.1667), kind="vector4", wrap="clamp_to_edge", anisotropy=1))
    rough, metal, glow, _ = g.split(trait)
    x, y, z = compass(g)
    spark = g.step(glow, 0.80, 0.90)
    beat = g.step(g.one("sin", clock(g) * (spark * 1.7 + 4.2) + (x * 0.61 + z * 0.83) * (spark * 9.0 + 0.1)), spark * 1.08 - 0.1, spark * 0.49 + 0.5) * 0.95 + 0.05
    base = colour(g, pr * pr, pg * pg, pb * pb)
    speck, _, noise = g.split(g.texture(grime, g.uv(0) * 0.71, kind="vector3", anisotropy=4))
    _, drip, _ = g.split(g.texture(grime, g.join((x + z) * 0.27, y * 0.16), kind="vector3", anisotropy=4))
    streak = g.step(drip, 0.62, 0.92) * age
    worn = g.clamp(speck * age * 0.55)
    skin = g.mix(base * (noise * 0.30 + 0.84), (0.085, 0.036, 0.016), g.clamp(worn + streak * 0.42))
    g.surface(baseColor=skin * open_, roughness=g.clamp(rough + (1 - metal) * g.step(rough, 0.30, 0.44) * 0.30 + (noise - 0.5) * 0.10 + worn * 0.2, 0.05, 1), metallic=metal * (1 - worn), specular=0.15,
              emissiveColor=skin * light + base * (glow * glow * 40.0 * g.mix(1.0, beat, blink)))
    return g


def sheet():
    g = Graph("HarborSheet")
    face, bumps, light, grime = (g.param(n, "asset", "") for n in ("Face", "Relief", "Light", "Grime"))
    lit = g.param("Lit", "float", 0.0)
    depth = g.param("Depth", "float", 1.0)
    vary = g.param("Vary", "float", 0.4)
    gloss = g.param("Gloss", "float", 0.2)
    dull = g.param("Dull", "float", 0.0)
    code, open_ = g.split(g.uv(1))
    x, y, z = compass(g)
    noise = g.split(g.texture(grime, g.join((x + z) * 0.021, y * 0.037 + z * 0.011), kind="vector3", anisotropy=1))[2]
    raw = g.texture(bumps, g.uv(0), kind="vector3", anisotropy=4)
    fade = distance(g) * 0.022
    calm = depth / (fade * fade + 1)
    skin = g.texture(face, g.uv(0), anisotropy=8) * (1 + (noise - 0.5) * vary)
    g.surface(baseColor=skin * open_, roughness=g.clamp(g.split(raw)[2] + dull), metallic=0.0, specular=gloss, normal=relief(g, raw, calm),
              emissiveColor=skin * lamps(g, code) + g.texture(light, g.uv(0), anisotropy=4) * lit)
    return g


def sign():
    g = Graph("HarborSign")
    face = g.param("Face", "asset", "")
    power, open_ = g.split(g.uv(1))
    r, green, b, alpha = g.split(g.texture(face, g.uv(0), kind="vector4", wrap="clamp_to_edge", anisotropy=8))
    ink = colour(g, r, green, b)
    solid = g.clamp(alpha * (g.clamp(distance(g) * 0.004, 0, 0.8) + 1.0))
    g.surface(baseColor=ink * open_, roughness=0.55, metallic=0.0, specular=0.2, opacity=solid, opacityThreshold=0.5, emissiveColor=ink * power)
    return g


def water():
    g = Graph("HarborWater")
    bumps, city = g.param("Relief", "asset", ""), g.param("City", "asset", "")
    deep = g.param("Deep", "color3", (0.004, 0.014, 0.018))
    centre = g.param("Centre", "vector2", (0, 0))
    radius = g.param("Radius", "float", 760.0)
    shift = g.param("Shift", "float", 0.31)
    gain = g.param("Gain", "float", 2.0)
    chop = g.param("Chop", "float", 0.35)
    x, _, z = compass(g)
    now = clock(g)
    a = g.split(g.texture(bumps, g.join(x * 0.031 + now * 0.011, z * 0.031 + now * 0.007), kind="vector3", anisotropy=4))
    b = g.split(g.texture(bumps, g.join(z * 0.083 - now * 0.021, x * -0.083 + now * 0.013), kind="vector3", anisotropy=4))
    c = g.split(g.texture(bumps, g.join(x * 0.0071 - now * 0.002, z * 0.0071), kind="vector3", anisotropy=4))
    eye = camera(g)
    rx, ry, rz = g.split(g.position() - eye)
    flat = g.one("sqrt", rx * rx + rz * rz + 0.01)
    calm = chop / (flat * 0.012 + 1)
    tx = (a[0] - 0.5) + (b[1] - 0.5) * 0.7 + (c[0] - 0.5) * 1.3
    ty = (a[1] - 0.5) - (b[0] - 0.5) * 0.7 + (c[1] - 0.5) * 1.3
    normal = g.node("ND_normalize_vector3", [("out", "vector3")], in_=g.join(tx * 2 * calm, ty * 2 * calm, 1.0))
    ex, _, ez = g.split(eye)
    cx, cz = g.split(centre)
    ox, oz = ex - cx, ez - cz
    dx, dz = rx / flat, rz / flat
    lean = ox * dx + oz * dz
    reach = g.one("sqrt", most(g, lean * lean - (ox * ox + oz * oz) + radius * radius, 1.0)) - lean
    angle = g.node("ND_atan2_float", [("out", "float")], iny=ox + dx * reach, inx=oz + dz * reach)
    rise = ry * -1 / flat * reach
    ripple = over(g, 9.0, flat * 0.02 + 1)
    wobble = tx * 0.010 * over(g, 1.0, flat * 0.004 + 1)
    spot = g.join(angle * (5 / (2 * math.pi)) + shift + wobble, g.clamp((rise + ty * ripple * 5) * (1 / 180.0), 0.004, 0.996))
    glow = g.node("ND_RealityKitTexture2D_color3", [("out", "color3")], file=city, texcoord=spot, no_flip_v=("boolean", True), u_wrap_mode=("string", "repeat"),
                  v_wrap_mode=("string", "clamp_to_edge"), mag_filter=("string", "linear"), min_filter=("string", "linear"), mip_filter=("string", "linear"),
                  max_anisotropy=("integer", 1))
    broken = g.step(a[2] * 0.55 + b[2] * 0.45 + tx * 0.35, 0.34, 0.70) * 1.25 + 0.20
    film = c[2] * 7.0 + a[2] * 1.6
    slick = g.step(c[1] * 0.6 + c[0] * 0.4, 0.55, 0.66) * over(g, 0.030, flat * flat * 0.0004 + 1)
    hue = [g.one("sin", film * 3.0 + phase) * 0.5 + 0.5 for phase in (0.0, 2.1, 4.2)]
    g.surface(baseColor=deep * (c[2] * 0.8 + 0.6), roughness=g.clamp(0.06 + flat * 0.00035, 0, 0.22), metallic=0.0, specular=1.0, normal=normal,
              emissiveColor=glow * (gain * broken) + colour(g, *hue) * slick)
    return g


def beam():
    g = Graph("HarborBeam")
    cloud = g.param("Cloud", "asset", "")
    around, down = g.split(g.uv(0))
    power, cool = g.split(g.uv(1))
    x, y, z = compass(g)
    now = clock(g)
    gap = g.position() - camera(g)
    far = g.node("ND_magnitude_vector3", [("out", "float")], in_=gap)
    facing = g.one("absval", dot(g, gap, g.normal())) / far
    soft = g.clamp(facing * 1.06 - 0.04)
    soft = soft * soft * (soft * 0.6 + 0.4)
    mist = g.split(g.texture(cloud, g.join((x - z) * 0.0062 + now * 0.006, y * 0.0105 - now * 0.003), kind="vector3", anisotropy=1))[2]
    wisp = g.split(g.texture(cloud, g.join((x + z) * 0.0150 - now * 0.010, y * 0.0220 + now * 0.005), kind="vector3", anisotropy=1))[2]
    left = g.clamp(1 - down)
    fall = left * left * 0.75 + left * 0.25
    share = soft * fall * (mist * 0.62 + wisp * 0.34 + 0.46) * g.clamp((far - 4) * 0.06) * power
    share = g.clamp(share, 0, 1)
    sweep = g.param("Sweep", "float", 0.0)
    level = g.split(g.position())[1]
    phase = cool * 6.2832
    g.bend(g.join(g.one("sin", now * 0.31 + phase) * level * sweep, 0.0, g.one("sin", now * 0.23 + phase * 1.7 + 1.1) * level * sweep))
    tone = g.mix(g.node("ND_constant_color3", [("out", "color3")], value=("color3", (1.0, 0.50, 0.17))), g.node("ND_constant_color3", [("out", "color3")], value=("color3", (0.34, 0.80, 1.0))), cool)
    shine(g, tone * share, share * 0.25)
    return g


def glint():
    g = Graph("HarborGlint")
    bumps = g.param("Relief", "asset", "")
    across, along = g.split(g.uv(0))
    kind, tall = g.split(g.uv(1))
    foot = g.position()
    px, py, pz = g.split(foot)
    ex, ey, ez = g.split(camera(g))
    gx, gz = ex - px, ez - pz
    span = g.one("sqrt", gx * gx + gz * gz + 0.01)
    level = most(g, ey - py, 0.5)
    mirror = span * tall / (tall + level)
    run = least(g, mirror * 1.30 + 5.0, span * 0.93) * along
    wide = (across - 0.5) * ((span - run) * 0.034 + 0.35)
    dx, dz = gx / span, gz / span
    g.bend(g.join(dx * run + dz * wide, along * 0.02, dz * run - dx * wide))
    x, _, z = compass(g)
    now = clock(g)
    a = g.split(g.texture(bumps, g.join(x * 0.071 + now * 0.019, z * 0.071 + now * 0.013), kind="vector3", anisotropy=2))
    b = g.split(g.texture(bumps, g.join(z * 0.19 - now * 0.037, x * -0.19 + now * 0.029), kind="vector3", anisotropy=2))
    chop = (a[2] + b[2]) * 0.5
    edge = g.one("absval", across - 0.5) * 2 + (chop - 0.5) * 1.5 + (a[0] - 0.5) * 0.8
    core = 1 - g.step(edge, 0.10, 0.86)
    ends = g.step(along, 0.0, 0.22) * (1 - g.step(along, 0.52, 1.0))
    share = core * ends * (g.step(chop, 0.32, 0.62) * 0.75 + 0.25)
    index = g.one("floor", kind)
    power = (kind - index) * 4.0
    first = 1 - g.step(g.one("absval", index), 0.4, 0.6)
    second = 1 - g.step(g.one("absval", index - 1), 0.4, 0.6)
    third = 1 - g.step(g.one("absval", index - 2), 0.4, 0.6)
    fourth = g.clamp(1 - first - second - third)
    tone = colour(g, first + second * 0.32 + third + fourth * 0.05, first * 0.50 + second * 0.80 + third * 0.05 + fourth, first * 0.17 + second + third * 0.03 + fourth * 0.4)
    share = share * power
    shine(g, tone * share, g.clamp(share * 0.3))
    return g


def sky():
    g = Graph("HarborSky")
    picture = g.param("Picture", "asset", "")
    color = g.texture(picture, g.uv(0), wrap="clamp_to_edge", anisotropy=1)
    g.output = g.node("ND_realitykit_unlit_surfaceshader", [("out", "token")], color=color, opacity=("float", 1.0),
                      applyPostProcessToneMap=("boolean", False), hasPremultipliedAlpha=("boolean", False))
    g.bend(camera(g))
    return g


if __name__ == "__main__":
    open(sys.argv[1], "w").write(document([steel(), sheet(), sign(), water(), beam(), glint(), sky()]))
