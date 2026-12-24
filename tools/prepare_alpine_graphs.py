import sys

from prepare_surface_graphs import Graph, compass, distance, document


def leaf(name="Leaf", shaped=False):
    g = Graph(name)
    atlas = g.param("Atlas", "asset", "")
    tint = g.param("Tint", "color3", (1, 1, 1))
    through = g.param("Through", "color3", (0, 0, 0))
    beam = g.param("Beam", "color3", (2.4, 2.1, 1.7))
    above = g.param("Above", "color3", (0.5, 0.6, 0.8))
    below = g.param("Below", "color3", (0.2, 0.2, 0.15))
    sun = g.param("Sun", "vector3", (0.4, 0.7, 0.3))
    cut = g.param("Cut", "float", 0.4)
    sway = g.param("Sway", "float", 0.0)
    pace = g.param("Pace", "float", 1.4)
    grow = g.param("Grow", "float", 0.006)

    def dot(a, b):
        return g.node("ND_dotproduct_vector3", [("out", "float")], in1=a, in2=b)

    weight, depth = g.split(g.uv(1))
    r, gr, b, alpha = g.split(g.texture(atlas, g.uv(0), kind="vector4", anisotropy=4))
    x, y, z = compass(g)
    vary = g.one("sin", x * 0.071 + z * 0.043) * 0.5 + g.one("sin", x * 0.031 - z * 0.057 + 1.7) * 0.5
    tone = vary * 0.0 + 1.0
    normal = g.normal()
    far = distance(g)
    ray = g.node("ND_normalize_vector3", [("out", "vector3")], in_=g.position() - g.node("ND_realitykit_cameraposition_vector3", [("out", "vector3")]))
    if shaped:
        shape = g.param("Shape", "asset", "")
        px, py, pz = g.split(normal)
        run = g.one("sqrt", px * px + pz * pz + 0.0001)
        lean = py / run
        tone = g.one("sin", lean * 23.0) * 0.20 + 1.0
        vary = vary * 0.4 + lean * 1.5
        px, pz = px / run, pz / run
        u, v = g.split(g.uv(0))
        sx, sy, sz = g.split(g.texture(shape, g.join(u, v * 2.0 - 1.0), kind="vector3", anisotropy=2))
        sx, sy, sz = sx * 2.0 - 1.0, sy * 2.0 - 1.0, sz * 2.0 - 1.0
        rx, _, rz = g.split(ray)
        away = g.clamp((rx * pz - rz * px) * 6.0, -1, 1) * sz
        normal = g.node("ND_normalize_vector3", [("out", "vector3")], in_=g.join(px * sx - pz * away, sy, pz * sx + px * away))
    hue = g.node("ND_combine3_color3", [("out", "color3")], in1=vary * 0.20 + 1.0, in2=vary * 0.05 + 1.0, in3=1.0 - vary * 0.16)
    color = g.node("ND_combine3_color3", [("out", "color3")], in1=r, in2=gr, in3=b) * tint * hue * tone * (depth * 0.72 + 0.28)
    front = g.clamp(0.5 - dot(ray, normal) * 1.6)
    lit = dot(normal, sun) if shaped else dot(normal, sun) * (front * 2.0 - 1.0)
    direct = g.clamp(lit * 0.68 + 0.32)
    glow = g.clamp(dot(ray, sun) * 0.8 + 0.2)
    sky = g.mix(below, above, g.split(normal)[1] * 0.5 + 0.5)
    shine = color * (beam * (direct * direct) + sky + beam * through * (glow * glow))
    opacity = g.clamp(alpha * (g.clamp(far * grow, 0, 1.0) + 1.0))
    g.output = g.node("ND_realitykit_unlit_surfaceshader", [("out", "token")], color=shine, opacity=opacity, opacityThreshold=cut,
                      applyPostProcessToneMap=("boolean", True), hasPremultipliedAlpha=("boolean", False))
    phase = g.node("ND_time_float", [("out", "float")]) * pace + x * 0.23 + z * 0.19
    wave = g.one("sin", phase) + g.one("sin", phase * 2.3 + x) * 0.4
    g.bend(g.join(wave * sway * weight, weight * 0.0, wave * sway * weight * 0.6))
    return g


def lake():
    g = Graph("Lake")
    ripple = g.param("Ripple", "asset", "")
    mirror = g.param("Mirror", "asset", "")
    deep = g.param("Deep", "color3", (0.01, 0.05, 0.06))
    shoal = g.param("Shoal", "color3", (0.05, 0.22, 0.20))
    bed = g.param("Bed", "color3", (0.20, 0.18, 0.14))
    bright = g.param("Bright", "float", 1.0)
    rough = g.param("Rough", "float", 0.16)
    x, _, z = compass(g)
    shore, _ = g.split(g.uv(1))
    clock = g.node("ND_time_float", [("out", "float")])
    one = g.split(g.texture(ripple, g.join(x * 0.094 + clock * 0.013, z * 0.094 + clock * 0.008), kind="vector4", anisotropy=4))
    two = g.split(g.texture(ripple, g.join(x * 0.027 - clock * 0.004, z * 0.031 + clock * 0.005), kind="vector4", anisotropy=4))
    wide = g.split(g.texture(ripple, g.join(x * 0.0071 + clock * 0.0006, z * 0.0093), kind="vector4", anisotropy=1))
    far = distance(g)
    gust = g.step(wide[0], 0.40, 0.62)
    calm = g.clamp(1.0 - far * 0.0016, 0.30, 1.0) * (gust * 0.8 + 0.45)
    nx = ((one[0] - 0.5) + (two[0] - 0.5)) * rough * calm
    nz = ((one[1] - 0.5) + (two[1] - 0.5)) * rough * calm
    ray = g.node("ND_normalize_vector3", [("out", "vector3")], in_=g.position() - g.node("ND_realitykit_cameraposition_vector3", [("out", "vector3")]))
    vx, vy, vz = g.split(ray)
    dot = vx * nx + vy + vz * nz
    rx, ry, rz = vx - dot * nx * 2.0, g.one("absval", vy - dot * 2.0), vz - dot * nz * 2.0
    turn = g.node("ND_atan2_float", [("out", "float")], iny=rx, inx=rz)
    flat = g.one("sqrt", rx * rx + rz * rz)
    rise = g.node("ND_atan2_float", [("out", "float")], iny=ry, inx=flat)
    seen = g.texture(mirror, g.join(turn * 0.15915494 + 0.5, g.clamp(rise * 1.2732395, 0.004, 0.99)), anisotropy=1)
    lean = g.clamp(1.0 + vy)
    square = lean * lean
    fresnel = g.clamp(square * square * 0.90 + 0.04) * (1.0 - g.step(shore, 0.86, 1.0) * 0.8)
    body = g.mix(deep, shoal, g.step(shore + (two[0] - 0.5) * 0.10, 0.22, 0.74))
    body = g.mix(body, bed, g.step(shore + (one[0] - 0.5) * 0.18, 0.66, 0.98))
    g.surface(baseColor=body * (1.0 - fresnel), roughness=0.20, metallic=0.0, specular=0.25, normal=g.join(nx * 2.0, nz * 2.0, 1.0), emissiveColor=seen * fresnel * bright)
    return g


def mist():
    g = Graph("Mist")
    mark = g.param("Mark", "asset", "")
    cool = g.param("Cool", "color3", (0.5, 0.6, 0.8))
    warm = g.param("Warm", "color3", (1.0, 0.8, 0.6))
    sun = g.param("Sun", "vector3", (0.4, 0.7, 0.3))
    power = g.param("Power", "float", 0.5)
    eye = g.node("ND_realitykit_cameraposition_vector3", [("out", "vector3")])
    u, v = g.split(g.uv(0))
    wide, tall = g.split(g.uv(1))
    x, y, z = compass(g)
    ray = g.node("ND_normalize_vector3", [("out", "vector3")], in_=g.position() - eye)
    glow = g.clamp(g.node("ND_dotproduct_vector3", [("out", "float")], in1=ray, in2=sun))
    clock = g.node("ND_time_float", [("out", "float")])
    ink = g.split(g.texture(mark, g.join(x * 0.0085 + z * 0.0085 + clock * 0.0016, y * 0.021 + clock * 0.0007), kind="vector4", anisotropy=1))[0]
    side, rise = u * 2.0 - 1.0, v * 2.0 - 1.0
    round_ = g.clamp(1.0 - (side * side + rise * rise))
    cover = round_ * round_ * (g.step(ink, 0.22, 0.80) * 0.8 + 0.2) * g.step(distance(g), 45, 150)
    g.output = g.node("ND_realitykit_unlit_surfaceshader", [("out", "token")], color=g.mix(cool, warm, glow * glow), opacity=g.clamp(cover * power),
                      applyPostProcessToneMap=("boolean", True), hasPremultipliedAlpha=("boolean", False))
    ex, _, ez = g.split(eye - g.position())
    run = g.one("sqrt", ex * ex + ez * ez + 0.01)
    g.bend(g.join(ez / run * side * wide, rise * tall, ex / run * side * wide * -1.0))
    return g


def dome():
    g = Graph("Dome")
    sky = g.param("Sky", "asset", "")
    stored = g.texture(sky, g.uv(0), wrap="clamp_to_edge", anisotropy=1) * 2.0
    r, gr, b = g.split(stored)
    peak = g.node("ND_max_float", [("out", "float")], in1=g.node("ND_max_float", [("out", "float")], in1=r, in2=gr), in2=b)
    wide = g.node("ND_divide_float", [("out", "float")], in1=("float", 1.0), in2=1.0 - peak * 0.245)
    g.output = g.node("ND_realitykit_unlit_surfaceshader", [("out", "token")], color=stored * wide, opacity=("float", 1.0),
                      applyPostProcessToneMap=("boolean", True), hasPremultipliedAlpha=("boolean", False))
    g.bend(g.node("ND_realitykit_cameraposition_vector3", [("out", "vector3")]))
    return g


if __name__ == "__main__":
    open(sys.argv[1], "w").write(document([leaf(), leaf("Tree", True), lake(), mist(), dome()]))
