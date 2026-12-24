import sys

from prepare_surface_graphs import Graph, compass, distance, document


def eye(graph):
    return graph.node("ND_realitykit_cameraposition_vector3", [("out", "vector3")])


def unit(graph, value):
    return graph.node("ND_normalize_vector3", [("out", "vector3")], in_=value)


def dot(graph, a, b):
    return graph.node("ND_dotproduct_vector3", [("out", "float")], in1=a, in2=b)


def power(graph, value, amount):
    return graph.node("ND_power_float", [("out", "float")], in1=value, in2=graph.wrap(amount, "float"))


def largest(graph, a, b):
    return graph.node("ND_max_float", [("out", "float")], in1=a, in2=graph.wrap(b, "float"))


def unlit(graph, color, opacity=None):
    graph.output = graph.node("ND_realitykit_unlit_surfaceshader", [("out", "token")], color=color, opacity=graph.wrap(1.0 if opacity is None else opacity, "float"),
                              applyPostProcessToneMap=("boolean", True), hasPremultipliedAlpha=("boolean", False))


def dome():
    g = Graph("Dome")
    sky = g.param("Sky", "asset", "")
    band = g.param("Band", "asset", "")
    gain = g.param("Gain", "float", 1.0)
    sun = g.param("Sun", "vector3", (0.75, 0.16, -0.63))
    disc = g.param("Disc", "color3", (9.0, 6.6, 3.6))
    way = unit(g, g.position() - eye(g))
    _, rise, _ = g.split(way)
    stored = g.mix(g.texture(band, g.uv(1), wrap="clamp_to_edge", anisotropy=1), g.texture(sky, g.uv(0), wrap="clamp_to_edge", anisotropy=1), g.step(rise, 0.30, 0.355))
    r, gr, b = g.split(stored)
    peak = largest(g, largest(g, r, gr), b) / 0.32
    open_ = g.node("ND_divide_float", [("out", "float")], in1=("float", 1.0), in2=largest(g, 1 - peak * 0.16, 0.05))
    gap = g.node("ND_magnitude_vector3", [("out", "float")], in_=way - sun)
    unlit(g, stored * (open_ * gain * 3.125) + disc * (1 - g.step(gap, 0.0112, 0.0142)))
    g.bend(eye(g))
    return g


class Water:
    def __init__(self, g):
        self.g = g
        waves = g.param("Waves", "asset", "")
        self.sun = g.param("Sun", "vector3", (0.75, 0.16, -0.63))
        self.glint = g.param("Glint", "color3", (6.6, 3.8, 1.6))
        self.high = g.param("High", "color3", (0.150, 0.235, 0.370))
        self.cool = g.param("Cool", "color3", (0.56, 0.41, 0.42))
        self.warm = g.param("Warm", "color3", (1.55, 0.84, 0.38))
        self.x, _, self.z = compass(g)
        self.far = distance(g)
        self.clock = g.node("ND_time_float", [("out", "float")])
        x, z, clock = self.x, self.z, self.clock
        def drift(u, v, scale, du, dv, anisotropy=6):
            return g.split(g.texture(waves, g.join(u * scale + clock * du, v * scale + clock * dv), kind="vector3", anisotropy=anisotropy))
        self.a = drift(x, z, 0.0137, 0.0042, 0.0026)
        self.b = drift(z, x, 0.051, -0.0098, 0.0076)
        self.c = drift(x, z, 0.19, 0.027, -0.021, 2)
        self.wash = g.one("sin", clock * 0.62 + (self.a[2] + self.b[2]) * 3.2 + x * 0.045 + z * 0.038) * 0.115 + 0.135
        self.look = unit(g, eye(g) - g.position())

    def lean(self, calm):
        g, close = self.g, 1 - self.g.step(self.far, 10, 90)
        across = ((self.a[0] - 0.5) * 0.52 + (self.b[1] - 0.5) * 0.60 + (self.c[0] - 0.5) * close * 0.55) * calm
        down = ((self.a[1] - 0.5) * 0.52 + (self.b[0] - 0.5) * 0.60 + (self.c[1] - 0.5) * close * 0.55) * calm
        return across, down

    def mirror(self, across, down, tilt):
        g = self.g
        lx, ly, lz = g.split(self.look)
        face = unit(g, g.join(lx * tilt - across, 1.0, lz * tilt - down))
        facing = g.clamp(dot(g, face, self.look), 0.02, 1)
        bent = face * (facing * 2) - self.look
        bx, by, bz = g.split(bent)
        sx, _, sz = g.split(self.sun)
        toward = g.clamp((bx * sx + bz * sz) * 0.5 + 0.5)
        low = g.mix(self.cool, self.warm, power(g, toward, 5.0))
        return g.mix(low, self.high, g.step(by, 0.03, 0.52)), power(g, 1 - facing, 5.0) * 0.98 + 0.02

    def path(self, across, down, spread):
        g = self.g
        hx, hy, hz = g.split(self.look + self.sun)
        sx, sz = hx / hy - across * 0.6, hz / hy - down * 0.6
        envelope = g.one("exp", (sx * sx + sz * sz) * (-0.5 / (spread * spread)))
        far = g.step(self.far, 120, 420)
        grain = g.mix(self.c[2] * 0.55 + self.b[0] * 0.45, self.b[2] * 0.5 + self.a[0] * 0.5, far)
        return g.step(envelope * 0.86 + grain * 0.62, 0.74, 0.98) * (envelope * 0.86 + 0.14) + envelope * envelope * 0.16


def sea():
    g = Graph("Sea")
    w = Water(g)
    deep = g.param("Deep", "color3", (0.008, 0.062, 0.082))
    clear = g.param("Clear", "color3", (0.022, 0.150, 0.142))
    sand = g.param("Sand", "color3", (0.260, 0.185, 0.110))
    foam = g.param("Foam", "color3", (0.98, 0.78, 0.62))
    depth, _ = g.split(g.uv(1))
    calm = g.step(depth, 0.02, 1.6) * 0.85 + 0.15
    across, down = w.lean(calm)
    sky, shine = w.mirror(across, down, g.step(w.far, 20, 420) * 0.15 + 0.10)
    body = g.mix(clear, deep, g.step(depth + (w.a[2] - 0.5) * 0.9, 0.35, 3.0))
    body = body + clear * (g.step(w.b[2] * 0.5 + w.a[2] * 0.6, 0.45, 0.95) * 0.20)
    body = g.mix(sand, body, g.step(depth, 0.0, 0.70))
    lace = w.b[2] * 0.55 + w.a[2] * 0.45
    roll = g.node("ND_modulo_float", [("out", "float")], in1=depth * 0.92 + w.clock * 0.095 + (w.a[2] - 0.5) * 0.75 + 40.0, in2=("float", 1.0))
    crest = g.step(roll, 0.56, 0.90) * (1 - g.step(roll, 0.93, 1.0))
    surf = crest * (1 - g.step(depth, 0.9, 2.3)) * g.step(depth, 0.05, 0.25) * g.step(lace + crest * 0.24, 0.40, 0.60)
    curl = g.step(roll, 0.84, 0.93) * (1 - g.step(roll, 0.95, 1.0)) * (1 - g.step(depth, 1.2, 2.5)) * g.step(depth, 0.06, 0.3)
    trail = (1 - g.step(depth, 0.10, 1.25)) * g.step(lace, 0.46, 0.64) * 0.70
    caps = g.step(w.a[2] * 0.6 + w.b[2] * 0.4, 0.80, 0.92) * g.step(depth, 1.8, 3.2) * (1 - g.step(w.far, 60, 320)) * 0.34
    white = g.clamp(surf * 0.95 + curl * 0.75 + trail + caps)
    color = g.mix(body, sky, g.clamp(shine * 0.92)) + w.glint * (w.path(across, down, 0.33) * (1 - white * 0.8) * g.step(depth, 0.05, 0.8))
    unlit(g, g.mix(color, foam * (w.c[2] * 0.25 + 0.80), white))
    return g


def shore():
    g = Graph("Shore")
    w = Water(g)
    damp = g.param("Damp", "color3", (0.100, 0.062, 0.036))
    foam = g.param("Foam", "color3", (1.02, 0.82, 0.66))
    rise, fade = g.split(g.uv(1))
    lace = w.b[2] * 0.5 + w.c[2] * 0.5
    sky, shine = w.mirror(g.constant(0.0, "float"), g.constant(0.0, "float"), 0.02)
    edge = rise - w.wash
    film = 1 - g.step(edge, -0.03, 0.02)
    lip = (1 - g.step(g.one("absval", edge + 0.01), 0.006, 0.050)) * g.step(lace, 0.16, 0.34)
    froth = film * g.step(lace, 0.42, 0.60) * 0.8
    wet = 1 - g.step(rise + (w.b[2] - 0.4) * 0.16, 0.26, 0.60)
    white = g.clamp(lip + froth)
    glossy = 1 - g.step(rise, 0.16, 0.46)
    color = g.mix(damp, sky, g.clamp(shine * (glossy * 0.70 + 0.12) + film * 0.16))
    color = color + w.glint * (w.path(g.constant(0.0, "float"), g.constant(0.0, "float"), 0.16) * glossy * 0.5)
    unlit(g, g.mix(color, foam, white), g.clamp(g.clamp(wet * 0.80 + film * 0.12) + white) * fade)
    return g


def rock():
    g = Graph("Rock")
    diff = g.param("Diff", "asset", "")
    relief = g.param("Relief", "asset", "")
    macro = g.param("Macro", "asset", "")
    tint = g.param("Tint", "color3", (0.94, 0.90, 0.86))
    dusk = g.param("Dusk", "color3", (0.40, 0.41, 0.50))
    moss = g.param("Moss", "color3", (0.165, 0.135, 0.070))
    tide = g.param("Tide", "float", 0.0)
    vary, open_ = g.split(g.uv(1))
    x, y, z = compass(g)
    _, up, _ = g.split(g.normal())
    blotch, _, streak = g.split(g.texture(macro, g.join((x + z) * 0.021, y * 0.034), kind="vector3", anisotropy=1))
    near = g.texture(diff, g.uv(0), anisotropy=4)
    wide = g.split(g.texture(diff, g.uv(0) * 0.173, anisotropy=2))[1]
    bumps = g.texture(relief, g.uv(0), kind="vector3", anisotropy=2)
    broad = g.texture(relief, g.uv(0) * 0.173, kind="vector3", anisotropy=2)
    r, gr, cavity = g.split(bumps)
    br, bg, bc = g.split(broad)
    base = near * tint * (wide * 1.5 + 0.60) * (vary * 0.50 + 0.72) * (streak * 0.30 + 0.82) * (bc * 0.45 + 0.60)
    base = g.mix(base, moss * (cavity * 0.6 + 0.5), g.step(up + (blotch - 0.5) * 0.7, 0.66, 0.90) * 0.80)
    wet = 1 - g.step(y - tide + (blotch - 0.5) * 1.2, 0.55, 1.35)
    base = base * (1 - wet * 0.66)
    light = g.clamp(open_)
    g.surface(baseColor=base * g.mix(dusk, (1.0, 1.0, 1.0), light), roughness=g.mix(g.constant(0.92, "float"), 0.34, wet), metallic=0.0, specular=0.35,
              normal=g.join((r - 0.5) * 1.7 + (br - 0.5) * 1.0, (gr - 0.5) * 1.7 + (bg - 0.5) * 1.0, 1.0))
    return g


def leaf():
    g = Graph("Leaf")
    atlas = g.param("Atlas", "asset", "")
    tint = g.param("Tint", "color3", (1, 1, 1))
    through = g.param("Through", "color3", (0, 0, 0))
    sun = g.param("Sun", "vector3", (0.75, 0.16, -0.63))
    cut = g.param("Cut", "float", 0.4)
    sway = g.param("Sway", "float", 0.0)
    pace = g.param("Pace", "float", 1.6)
    weight, depth = g.split(g.uv(1))
    r, gr, b, alpha = g.split(g.texture(atlas, g.uv(0), kind="vector4", anisotropy=4))
    color = g.node("ND_combine3_color3", [("out", "color3")], in1=r, in2=gr, in3=b) * tint * (depth * 0.62 + 0.38)
    far = distance(g)
    glow = g.clamp(dot(g, unit(g, g.position() - eye(g)), sun) * 0.75 + 0.25)
    opacity = g.clamp(alpha * (g.clamp(far * 0.006, 0, 1.1) + 1.0))
    g.surface(baseColor=color, roughness=1.0, metallic=0.0, specular=0.0, opacity=opacity, opacityThreshold=cut, emissiveColor=color * through * (glow * glow))
    x, _, z = compass(g)
    clock = g.node("ND_time_float", [("out", "float")])
    phase = clock * pace + x * 0.37 + z * 0.29
    wave = (g.one("sin", phase) + g.one("sin", phase * 2.3 + x) * 0.4) * sway * weight
    g.bend(g.join(wave, 0.0, wave * 0.6), normal=unit(g, g.normal() + unit(g, eye(g) - g.position()) * 1.2))
    return g


def trim():
    g = Graph("Trim")
    diff = g.param("Diff", "asset", "")
    mask = g.param("Mask", "asset", "")
    palette = g.param("Palette", "asset", "")
    dusk = g.param("Dusk", "color3", (0.46, 0.50, 0.66))
    wash = g.param("Wash", "color3", (0.74, 0.735, 0.745))
    tone, light = g.split(g.uv(1))
    base = g.texture(diff, g.uv(0), wrap="clamp_to_edge", anisotropy=6)
    rough, coat, _ = g.split(g.texture(mask, g.uv(0), kind="vector3", wrap="clamp_to_edge", anisotropy=2))
    gloss = g.step(light, 1.02, 1.04)
    shade = g.clamp(light - gloss * 1.05)
    tint = g.texture(palette, g.join(tone, 0.5), wrap="clamp_to_edge", anisotropy=1)
    base = base * g.mix(g.constant((1.0, 1.0, 1.0), "color3"), tint, g.step(coat, 0.35, 0.65))
    rough = g.mix(rough, 0.20, gloss)
    g.surface(baseColor=base * wash * g.mix(dusk, (1.0, 1.0, 1.0), shade), roughness=rough, metallic=0.0, specular=0.5)
    return g


if __name__ == "__main__":
    open(sys.argv[1], "w").write(document([dome(), sea(), shore(), rock(), leaf(), trim()]))
