import sys


class Ref:
    def __init__(self, graph, path, kind):
        self.graph, self.path, self.kind = graph, path, kind
    def __mul__(self, other): return self.graph.math("multiply", self, other)
    def __rmul__(self, other): return self.graph.math("multiply", self, other)
    def __add__(self, other): return self.graph.math("add", self, other)
    def __radd__(self, other): return self.graph.math("add", self, other)
    def __sub__(self, other): return self.graph.math("subtract", self, other)
    def __rsub__(self, other): return self.graph.math("subtract", self.graph.constant(other, self.kind), self)
    def __truediv__(self, other): return self.graph.math("divide", self, other)

USD = {"float": "float", "vector2": "float2", "vector3": "float3", "vector4": "float4", "color3": "color3f", "color4": "color4f", "asset": "asset",
       "string": "string", "integer": "int", "boolean": "bool", "token": "token"}

def literal(value, kind):
    if isinstance(value, bool): return "1" if value else "0"
    if kind in ("string", "token"): return '"%s"' % value
    if kind == "asset": return "@%s@" % value
    if isinstance(value, (tuple, list)): return "(" + ", ".join("%g" % v for v in value) + ")"
    return "%g" % value

class Graph:
    def __init__(self, name):
        self.name, self.nodes, self.params, self.count = name, [], [], 0

    def param(self, name, kind, default):
        self.params.append((name, kind, default))
        return Ref(self, "</Root/%s.inputs:%s>" % (self.name, name), kind)

    def node(self, info, outputs, **inputs):
        self.count += 1
        label = "N%d" % self.count
        lines = ['        def Shader "%s"' % label, "        {", '            uniform token info:id = "%s"' % info]
        for key, value in inputs.items():
            key = key.rstrip("_")
            if isinstance(value, Ref):
                lines.append("            %s inputs:%s.connect = %s" % (USD[value.kind], key, value.path))
            else:
                kind, raw = value
                lines.append("            %s inputs:%s = %s" % (USD[kind], key, literal(raw, kind)))
        refs = []
        for out, kind in outputs:
            lines.append("            %s outputs:%s" % (USD[kind], out))
            refs.append(Ref(self, "</Root/%s/%s.outputs:%s>" % (self.name, label, out), kind))
        lines.append("        }")
        self.nodes.append("\n".join(lines))
        return refs[0] if len(refs) == 1 else refs

    def constant(self, value, kind):
        return self.node("ND_constant_" + kind, [("out", kind)], value=(kind, value if kind == "float" else ([value] * int(kind[-1]) if not isinstance(value, (list, tuple)) else value)))

    def math(self, op, a, b):
        if isinstance(b, Ref) and b.kind == "float" and a.kind != "float":
            return self.node("ND_%s_%sFA" % (op, a.kind), [("out", a.kind)], in1=a, in2=b)
        if isinstance(b, Ref) and a.kind == "float" and b.kind != "float":
            return self.math(op, b, a)
        if not isinstance(b, Ref):
            if a.kind != "float" and not isinstance(b, (list, tuple)):
                return self.node("ND_%s_%sFA" % (op, a.kind), [("out", a.kind)], in1=a, in2=("float", b))
            return self.node("ND_%s_%s" % (op, a.kind), [("out", a.kind)], in1=a, in2=(a.kind, b))
        return self.node("ND_%s_%s" % (op, a.kind), [("out", a.kind)], in1=a, in2=b)

    def wrap(self, value, kind):
        return value if isinstance(value, Ref) else (kind, value)

    def mix(self, background, foreground, amount):
        kind = background.kind if isinstance(background, Ref) else foreground.kind
        return self.node("ND_mix_" + kind, [("out", kind)], fg=self.wrap(foreground, kind), bg=self.wrap(background, kind), mix=self.wrap(amount, "float"))

    def step(self, value, low, high):
        return self.node("ND_smoothstep_float", [("out", "float")], in_=value, low=self.wrap(low, "float"), high=self.wrap(high, "float"))

    def clamp(self, value, low=0, high=1):
        return self.node("ND_clamp_float", [("out", "float")], in_=value, low=("float", low), high=("float", high))

    def one(self, op, value):
        return self.node("ND_%s_%s" % (op, value.kind), [("out", value.kind)], in_=value)

    def split(self, value):
        size = int(value.kind[-1])
        names = ["outx", "outy", "outz", "outw"] if value.kind.startswith("vector") else ["outr", "outg", "outb", "outa"]
        return self.node("ND_separate%d_%s" % (size, value.kind), [(n, "float") for n in names[:size]], in_=value)

    def join(self, *parts, kind="vector"):
        size = len(parts)
        return self.node("ND_combine%d_%s%d" % (size, kind, size), [("out", "%s%d" % (kind, size))],
                         **{"in%d" % (i + 1): self.wrap(p, "float") for i, p in enumerate(parts)})

    def uv(self, index=0):
        return self.node("ND_texcoord_vector2", [("out", "vector2")], index=("integer", index))

    def position(self, space="world"):
        return self.node("ND_position_vector3", [("out", "vector3")], space=("string", space))

    def normal(self, space="world"):
        return self.node("ND_normal_vector3", [("out", "vector3")], space=("string", space))

    def texture(self, file, uv, kind="color3", wrap="repeat", anisotropy=8):
        if kind == "vector3":
            return self.join(*self.split(self.texture(file, uv, "vector4", wrap, anisotropy))[:3])
        return self.node("ND_RealityKitTexture2D_" + kind, [("out", kind)], file=file, texcoord=uv, no_flip_v=("boolean", True),
                         u_wrap_mode=("string", wrap), v_wrap_mode=("string", wrap), mag_filter=("string", "linear"), min_filter=("string", "linear"),
                         mip_filter=("string", "linear"), max_anisotropy=("integer", anisotropy))

    def surface(self, **inputs):
        kinds = {"baseColor": "color3", "emissiveColor": "color3", "normal": "vector3"}
        self.output = self.node("ND_realitykit_pbr_surfaceshader", [("out", "token")],
                                **{k: self.wrap(v, kinds.get(k, "float")) for k, v in inputs.items()})

    def bend(self, offset, **more):
        self.vertex = self.node("ND_realitykit_geometrymodifier_vertexshader", [("out", "token")], modelPositionOffset=offset, **more)

    def text(self):
        head = ['    def Material "%s"' % self.name, "    {"]
        for name, kind, default in self.params:
            head.append("        %s inputs:%s = %s" % (USD[kind], name, literal(default, kind)))
        head.append("        token outputs:mtlx:surface.connect = %s" % self.output.path)
        if hasattr(self, "vertex"):
            head.append("        token outputs:realitykit:vertex.connect = %s" % self.vertex.path)
        return "\n".join(head) + "\n" + "\n".join(self.nodes) + "\n    }"

def document(graphs):
    quads = []
    for i, g in enumerate(graphs):
        quads.append('''    def Mesh "Swatch_%s" (
        prepend apiSchemas = ["MaterialBindingAPI"]
    )
    {
        int[] faceVertexCounts = [3]
        int[] faceVertexIndices = [0, 1, 2]
        point3f[] points = [(0, 0, 0), (1, 0, 0), (0, 1, 0)]
        normal3f[] normals = [(0, 0, 1), (0, 0, 1), (0, 0, 1)] (
            interpolation = "vertex"
        )
        texCoord2f[] primvars:st = [(0, 0), (1, 0), (0, 1)] (
            interpolation = "vertex"
        )
        rel material:binding = </Root/%s>
    }''' % (g.name, g.name))
    return '#usda 1.0\n(\n    defaultPrim = "Root"\n    metersPerUnit = 1\n    upAxis = "Y"\n)\n\ndef Xform "Root"\n{\n' + "\n".join(g.text() for g in graphs) + "\n" + "\n".join(quads) + "\n}\n"


def compass(graph):
    x, y, z = graph.split(graph.position())
    return x, y, z


def distance(graph):
    gap = graph.position() - graph.node("ND_realitykit_cameraposition_vector3", [("out", "vector3")])
    return graph.node("ND_magnitude_vector3", [("out", "float")], in_=gap)


def upside(graph, uv):
    u, v = graph.split(uv)
    return graph.join(u, 1 - v)


def bump(graph, sample, strength):
    r, g, _ = graph.split(sample)
    return graph.join((r - 0.5) * 2 * strength, (0.5 - g) * 2 * strength, 1.0)


def shaded(graph, base, light, shade):
    baked = graph.param("Baked", "float", 0.0)
    sky = graph.param("Skylight", "color3", (0, 0, 0))
    sunlit = light * light
    return sunlit, base * graph.mix(shade * (1 - baked), (1.0, 1.0, 1.0), sunlit), base * shade * sky * (1 - sunlit)


def tarmac():
    g = Graph("Tarmac")
    diff, norm, macro = (g.param(n, "asset", "") for n in ("Detail", "Relief", "Macro"))
    atlas = g.param("Lap", "asset", "")
    tint = g.param("Tint", "color3", (1, 1, 1))
    dust = g.param("Dust", "color3", (0.3, 0.27, 0.22))
    shade = g.param("Shade", "color3", (0.4, 0.44, 0.55))
    lamp = g.param("Lamp", "color3", (1, 0.7, 0.4))
    paint = g.param("Paint", "color3", (0.74, 0.74, 0.72))
    centre = g.param("CentrePaint", "color3", (0.74, 0.74, 0.72))
    wet = g.param("Wet", "float", 0.0)
    dash = g.param("Dash", "float", 1.0)
    edge = g.param("Edge", "float", 7.2)
    matte = g.param("Matte", "float", 0.0)
    gloss = g.param("Gloss", "float", 0.16)
    x, _, z = compass(g)
    lateral, along = g.split(g.uv(0))
    side = g.one("absval", lateral)
    far = distance(g)
    spot = g.join(x, z)
    near = g.texture(diff, spot * 0.42, anisotropy=4)
    luma = g.split(near)[1]
    wide = g.split(g.texture(diff, g.join(z * 0.071, x * -0.071), anisotropy=1))[1]
    relief = g.texture(norm, spot * 0.42, kind="vector3", anisotropy=2)
    blotch, crack, streak = g.split(g.texture(macro, g.join(lateral * 0.047, along * 0.0215), kind="vector3", anisotropy=2))
    region = g.split(g.texture(macro, spot * 0.0083, kind="vector3", anisotropy=1))[0]
    light, rubber, patch, pool = g.split(g.texture(atlas, upside(g, g.uv(1)), kind="vector4", wrap="clamp_to_edge", anisotropy=2))
    tone = (blotch * 0.34 + 0.83) * (region * 0.36 + 0.82) * (wide * 1.6 + 0.76) * (streak * 0.16 + 0.92)
    tone = tone * (1 - patch * 0.30) * (1 - crack * 0.42)
    base = near * tint * tone
    rough = g.split(relief)[2]
    worn = g.clamp(rubber * (streak * 0.5 + 0.72))
    base = g.mix(base, (0.017, 0.0165, 0.017), worn * 0.74)
    rough = g.mix(rough, 0.52, worn * 0.6)
    verge = g.step(side + (luma - 0.15) * 1.5 + (blotch - 0.5) * 1.5, 7.55, 9.0)
    base = g.mix(base, dust * (luma * 2.4 + 0.62), verge * 0.82)
    width = far * 0.0011 + 0.006
    line = 1 - g.step(g.one("absval", side - edge) - 0.075, width * -1, width)
    beat = g.node("ND_modulo_float", [("out", "float")], in1=along + 3.0, in2=("float", 9.0))
    spread = g.clamp(far * far * 0.00045 + 0.02, 0, 9)
    bar = 1 - g.step(g.one("absval", beat - 4.5) - 1.5, spread * -1, spread)
    bar = g.mix(bar, 0.34, g.step(spread, 1.5, 4.0))
    middle = (1 - g.step(side - 0.062, width * -1, width)) * bar * dash
    wear = g.step(luma * 1.1 + blotch * 0.55 - worn * 0.30, 0.10, 0.36)
    base = g.mix(base, paint, line * wear * 0.92)
    base = g.mix(base, centre, middle * wear * 0.92)
    rough = g.mix(rough, 0.62, g.clamp(line + middle) * wear)
    puddle = g.step(region * 0.6 + blotch * 0.55 + patch * 0.1, 0.60, 0.72) * wet
    base = base * (1 - wet * 0.25) * (1 - puddle * 0.12)
    rough = g.mix(g.mix(rough, rough * 0.62, wet), 0.10, puddle)
    sunlit, lit, glow = shaded(g, base, light, shade)
    normal = bump(g, relief, 1.0)
    normal = g.mix(normal, (0.0, 0.0, 1.0), puddle * 0.92)
    shine = g.mix(g.clamp(wet * 0.5 + 0.03), 0.5, sunlit)
    g.surface(baseColor=lit, roughness=g.mix(rough, rough * 0.28 + 0.72, matte), metallic=0.0, normal=normal, emissiveColor=base * lamp * (pool * 1.6) + glow, specular=g.mix(shine, gloss, matte))
    return g


def ground():
    g = Graph("Ground")
    base_diff, base_norm, verge_diff, rock_diff, accent_diff, macro, plan = (
        g.param(n, "asset", "") for n in ("BaseDiff", "BaseRelief", "VergeDiff", "RockDiff", "AccentDiff", "Macro", "Plan"))
    base_tint = g.param("BaseTint", "color3", (1, 1, 1))
    dry_tint = g.param("DryTint", "color3", (1, 1, 1))
    verge_tint = g.param("VergeTint", "color3", (1, 1, 1))
    rock_tint = g.param("RockTint", "color3", (1, 1, 1))
    accent_tint = g.param("AccentTint", "color3", (1, 1, 1))
    shade = g.param("Shade", "color3", (0.4, 0.44, 0.55))
    lamp = g.param("Lamp", "color3", (1, 0.7, 0.4))
    base_scale = g.param("BaseScale", "float", 0.33)
    accent_scale = g.param("AccentScale", "float", 0.25)
    rock_scale = g.param("RockScale", "float", 0.12)
    rock_low = g.param("RockLow", "float", 0.70)
    rock_high = g.param("RockHigh", "float", 0.84)
    origin = g.param("Origin", "vector2", (0, 0))
    span = g.param("Span", "vector2", (0.001, 0.001))
    wet = g.param("Wet", "float", 0.0)
    x, y, z = compass(g)
    spot = g.join(x, z)
    blotch, crack, streak = g.split(g.texture(macro, spot * 0.0137, kind="vector3", anisotropy=1))
    light, verge, accent, pool = g.split(g.texture(plan, upside(g, (spot - origin) * span), kind="vector4", wrap="clamp_to_edge", anisotropy=1))
    base = g.texture(base_diff, spot * base_scale, anisotropy=2)
    relief = g.texture(base_norm, spot * base_scale, kind="vector3", anisotropy=1)
    base = base * g.mix(base_tint, dry_tint, g.step(blotch, 0.34, 0.68)) * (streak * 0.34 + 0.83)
    sand = g.texture(accent_diff, spot * accent_scale, anisotropy=2) * accent_tint * (blotch * 0.5 + 0.75)
    accent_mask = g.step(accent + (blotch - 0.5) * 0.45, 0.36, 0.62)
    base = g.mix(base, sand, accent_mask)
    gravel = g.texture(verge_diff, spot * 0.55, anisotropy=2)
    verge_mask = g.step(verge + (g.split(gravel)[1] - 0.22) * 1.2 + (blotch - 0.5) * 0.95 + (streak - 0.5) * 0.4, 0.38, 0.62)
    base = g.mix(base, gravel * verge_tint * (blotch * 0.45 + 0.68), verge_mask)
    lean, steep, turn = g.split(g.normal())
    rock_mask = 1 - g.step(steep + (blotch - 0.5) * 0.14, rock_low, rock_high)
    lean, turn = g.one("absval", lean), g.one("absval", turn)
    face = g.step(lean / (lean + turn + 0.001), 0.36, 0.64)
    rock = g.mix(g.texture(rock_diff, g.join(x * rock_scale, y * rock_scale * 1.25), anisotropy=2), g.texture(rock_diff, g.join(z * rock_scale, y * rock_scale * 1.25), anisotropy=2), face) * rock_tint * (streak * 0.4 + 0.8)
    base = g.mix(base, rock, rock_mask)
    rough = g.split(relief)[2]
    base = base * (1 - wet * 0.35)
    rough = g.mix(rough, rough * 0.5, wet)
    normal = g.mix(bump(g, relief, 0.85), (0.0, 0.0, 1.0), g.clamp(rock_mask + accent_mask * 0.6))
    sunlit, lit, glow = shaded(g, base, light, shade)
    g.surface(baseColor=lit, roughness=rough, metallic=0.0, normal=normal,
              emissiveColor=base * lamp * pool + glow, specular=g.mix(g.clamp(wet * 0.35 + 0.03), g.clamp(wet * 0.5 + 0.10), sunlit))
    return g


def card():
    g = Graph("Card")
    atlas = g.param("Atlas", "asset", "")
    tint = g.param("Tint", "color3", (1, 1, 1))
    through = g.param("Through", "color3", (0, 0, 0))
    sun = g.param("Sun", "vector3", (0.4, 0.7, 0.3))
    cut = g.param("Cut", "float", 0.4)
    sway = g.param("Sway", "float", 0.0)
    bob = g.param("Bob", "float", 0.0)
    pace = g.param("Pace", "float", 1.6)
    weight, depth = g.split(g.uv(1))
    sample = g.texture(atlas, g.uv(0), kind="vector4", anisotropy=4)
    r, gr, b, alpha = g.split(sample)
    color = g.node("ND_combine3_color3", [("out", "color3")], in1=r, in2=gr, in3=b) * tint * (depth * 0.62 + 0.38)
    far = distance(g)
    ray = g.position() - g.node("ND_realitykit_cameraposition_vector3", [("out", "vector3")])
    facing = g.node("ND_dotproduct_vector3", [("out", "float")], in1=g.node("ND_normalize_vector3", [("out", "vector3")], in_=ray), in2=sun)
    glow = g.clamp(facing * 0.75 + 0.25)
    opacity = g.clamp(alpha * (g.clamp(far * 0.006, 0, 1.1) + 1.0))
    g.surface(baseColor=color, roughness=0.86, metallic=0.0, specular=0.2, opacity=opacity, opacityThreshold=cut, emissiveColor=color * through * (glow * glow))
    x, y, z = compass(g)
    clock = g.node("ND_time_float", [("out", "float")])
    phase = clock * pace + x * 0.37 + z * 0.29
    wave = g.one("sin", phase) + g.one("sin", phase * 2.3 + x) * 0.4
    lift = g.one("absval", g.one("sin", clock * pace * 3.0 + depth * 40.0))
    offset = g.join(wave * sway * weight, lift * bob * weight, wave * sway * weight * 0.6)
    g.bend(offset)
    return g


def flow():
    g = Graph("Flow")
    mark = g.param("Mark", "asset", "")
    color = g.param("Color", "color3", (0.1, 0.62, 1))
    power = g.param("Power", "float", 1.0)
    pace = g.param("Pace", "float", 0.8)
    u, v = g.split(g.uv(0))
    clock = g.node("ND_time_float", [("out", "float")])
    ink = g.split(g.texture(mark, g.join(u, v - clock * pace), kind="vector4"))[3]
    fade = g.split(g.uv(1))[1]
    g.output = g.node("ND_realitykit_unlit_surfaceshader", [("out", "token")], color=color * power, opacity=g.clamp(ink * fade),
                      applyPostProcessToneMap=("boolean", True), hasPremultipliedAlpha=("boolean", False))
    return g


def ink():
    g = Graph("Ink")
    atlas = g.param("Atlas", "asset", "")
    plan = g.param("Plan", "asset", "")
    origin = g.param("Origin", "vector2", (0, 0))
    span = g.param("Span", "vector2", (0.001, 0.001))
    shade = g.param("Shade", "color3", (0.4, 0.44, 0.55))
    cut = g.param("Cut", "float", 0.45)
    x, _, z = compass(g)
    r, gr, b, alpha = g.split(g.texture(atlas, g.uv(0), kind="vector4", anisotropy=4))
    light = g.split(g.texture(plan, upside(g, (g.join(x, z) - origin) * span), kind="vector4", wrap="clamp_to_edge", anisotropy=1))[0]
    sunlit, lit, glow = shaded(g, g.join(r, gr, b, kind="color"), light, shade)
    g.surface(baseColor=lit, roughness=0.86, metallic=0.0, specular=sunlit * 0.17 + 0.03, emissiveColor=glow,
              opacity=g.clamp(alpha * (g.clamp(distance(g) * 0.006, 0, 1.1) + 1.0)), opacityThreshold=cut)
    return g


def veil():
    g = Graph("Veil")
    mask = g.param("Mask", "asset", "")
    origin = g.param("Origin", "vector2", (0, 0))
    span = g.param("Span", "vector2", (0.001, 0.001))
    slope = g.param("Slope", "vector2", (0, 0))
    sun = g.param("Sun", "vector3", (0, 1, 0))
    rise = g.param("Rise", "float", 0.0)

    def move(kind, value, start, end):
        return g.node("ND_transform%s_vector3" % kind, [("out", "vector3")], in_=g.wrap(value, "vector3"), fromspace=("string", start), tospace=("string", end))

    def dot(a, b):
        return g.node("ND_dotproduct_vector3", [("out", "float")], in1=a, in2=b)

    centre = move("point", (0, 0, 0), "object", "world")
    x, y, z = compass(g)
    spot = g.join(x, z) - slope * (y - g.split(centre)[1] + rise)
    cover = g.split(g.texture(mask, upside(g, (spot - origin) * span), kind="vector4", wrap="clamp_to_edge", anisotropy=1))[0]
    g.surface(baseColor=(0.0, 0.0, 0.0), roughness=1.0, metallic=0.0, specular=0.0, opacity=cover, opacityThreshold=0.5)
    arm = g.position() - centre
    flat = g.mix(arm * -1, sun * (dot(arm, sun) * -1), g.step(dot(g.normal(), sun), 0.0, 0.001))
    g.bend(move("vector", flat, "world", "object"))
    return g


if __name__ == "__main__":
    open(sys.argv[1], "w").write(document([tarmac(), ground(), card(), flow(), ink(), veil()]))
