import sys

import prepare_surface_graphs
from prepare_surface_graphs import Graph, bump, compass, distance, document, shaded, tarmac, upside

ROCK, SOIL, GRAVEL = (0.213, 0.092, 0.035), (0.394, 0.202, 0.115), (0.234, 0.216, 0.184)


def clock(g):
    return g.node("ND_time_float", [("out", "float")])


def eye(g):
    return g.node("ND_realitykit_cameraposition_vector3", [("out", "vector3")])


def dot(g, a, b):
    return g.node("ND_dotproduct_vector3", [("out", "float")], in1=a, in2=b)


def unit(g, value):
    return g.node("ND_normalize_vector3", [("out", "vector3")], in_=value)


def larger(g, a, b):
    return g.node("ND_max_float", [("out", "float")], in1=a, in2=g.wrap(b, "float"))


def unlit(g, color, opacity):
    g.output = g.node("ND_realitykit_unlit_surfaceshader", [("out", "token")], color=color, opacity=opacity,
                      applyPostProcessToneMap=("boolean", True), hasPremultipliedAlpha=("boolean", False))


def cliff():
    g = Graph("Cliff")
    photo, relief, strata, macro, sand = (g.param(n, "asset", "") for n in ("Photo", "Relief", "Strata", "Macro", "Sand"))
    sand_tint = g.param("SandTint", "color3", (1, 1, 1))
    shade = g.param("Shade", "color3", (0.8, 0.92, 1.2))
    warm = g.param("Warm", "color3", (1.0, 0.5, 0.28))
    fill = g.param("Fill", "color3", (0, 0, 0))
    varnish = g.param("Varnish", "color3", (0.40, 0.27, 0.27))
    scale = g.param("Scale", "float", 0.14)
    depth = g.param("Depth", "float", 1.0)
    dust = g.param("Dust", "float", 0.8)
    x, y, z = compass(g)
    nx, ny, nz = g.split(g.normal())
    ax, az = g.one("absval", nx), g.one("absval", nz)
    turn = g.step(ax / (ax + az + 0.001), 0.36, 0.64)
    sway = g.split(g.texture(macro, g.join((x - z) * 0.017, y * 0.021), kind="vector3", anisotropy=1))[0]
    drop = y * -1 + (sway - 0.5) * 2.6
    flat_z, flat_x = g.join(x, drop) * scale, g.join(z + 3.7, drop) * scale
    near = g.mix(g.texture(photo, flat_z, anisotropy=4), g.texture(photo, flat_x, anisotropy=4), turn)
    near = g.mix(near, ROCK, g.step(distance(g) * scale, 10.0, 48.0) * 0.72)
    red, luma, _ = g.split(near)
    rz, gz, wz = g.split(g.texture(relief, flat_z, kind="vector3", anisotropy=2))
    rx, gx, wx = g.split(g.texture(relief, flat_x, kind="vector3", anisotropy=2))
    along = x * 0.83 + z * 0.56 + (sway - 0.5) * 1.8
    blotch, _, streak = g.split(g.texture(macro, g.join(along * 0.019, drop * 0.0052), kind="vector3", anisotropy=2))
    gain, sky = g.split(g.uv(0))
    bounce, bed = g.split(g.uv(1))
    level = bed + (luma - 0.12) * 1.5 + (blotch - 0.5) * 0.9
    band = g.texture(strata, g.join((x + z) * 0.012 + blotch * 0.2, level * -0.00625 + 0.8125), anisotropy=2)
    grit = g.join(red * 1.35 + luma * 1.65 + 0.42, red * 1.05 + luma * 2.3 + 0.42, red * 0.9 + luma * 2.6 + 0.42, kind="color")
    base = band * grit
    wall = 1 - g.step(g.one("absval", ny), 0.35, 0.75)
    stain = g.step(streak * 0.62 + blotch * 0.62, 0.56, 0.98) * wall
    base = g.mix(base, base * varnish, stain * 0.55)
    settled = g.step(ny + (luma - 0.12) * 0.9 + (blotch - 0.5) * 0.35, 0.40, 0.76) * dust
    soil = g.mix(g.texture(sand, g.join(x, z) * 0.18, anisotropy=2), SOIL, g.step(distance(g), 26.0, 130.0) * 0.86) * sand_tint
    base = g.mix(base, soil, settled)
    base = base * (sky * 0.42 + 0.58)
    lit = base * g.mix(shade, (1.0, 1.0, 1.0), gain) * gain
    level_size = g.one("sqrt", nx * nx + nz * nz + 0.0001)
    push_x, push_z = (rz - 0.5) * (1 - turn) * 2, (rx - 0.5) * turn * 2
    push_y = (g.mix(gz, gx, turn) - 0.5) * 2
    calm = depth * (1 - settled * 0.7) * (1 - g.step(distance(g), 60.0, 420.0) * 0.55)
    normal = g.join((push_x * nz - push_z * nx) / level_size * calm, push_y * level_size * calm, 1.0)
    rough = g.mix(g.mix(wz, wx, turn) * 0.25 + 0.72, 0.95, settled)
    g.surface(baseColor=lit, roughness=rough, metallic=0.0, normal=normal, ambientOcclusion=sky, emissiveColor=base * (warm * bounce + fill * sky), specular=0.28)
    return g


def dome():
    g = Graph("Dome")
    picture = g.param("Picture", "asset", "")
    gain = g.param("Gain", "float", 1.0)
    stored = g.texture(picture, g.uv(0), wrap="clamp_to_edge", anisotropy=1)
    r, gr, b = g.split(stored)
    peak = larger(g, larger(g, r, gr), b)
    room = larger(g, 1 - peak * 0.85, 0.06)
    unlit(g, stored * (gain / room), ("float", 1.0))
    g.bend(eye(g))
    return g


class Matte(Graph):
    def surface(self, **inputs):
        inputs["roughness"] = inputs["roughness"] * 0.28 + 0.72
        inputs["specular"] = self.param("Shine", "float", 0.2)
        super().surface(**inputs)


def highway():
    prepare_surface_graphs.Graph = Matte
    g = tarmac()
    prepare_surface_graphs.Graph = Graph
    return g


def land():
    g = Graph("Land")
    soil_diff, soil_norm, gravel_diff, dune_diff, macro, plan = (g.param(n, "asset", "") for n in ("Soil", "SoilRelief", "Gravel", "Dune", "Macro", "Plan"))
    soil_tint = g.param("SoilTint", "color3", (1, 1, 1))
    dry_tint = g.param("DryTint", "color3", (1, 1, 1))
    gravel_tint = g.param("GravelTint", "color3", (1, 1, 1))
    dune_tint = g.param("DuneTint", "color3", (1, 1, 1))
    dune_mean = g.param("DuneMean", "color3", (0.5, 0.3, 0.15))
    chip_tint = g.param("ChipTint", "color3", (0.3, 0.3, 0.3))
    fill = g.param("Fill", "color3", (0, 0, 0))
    shade = g.param("Shade", "color3", (0.4, 0.44, 0.55))
    soil_scale = g.param("SoilScale", "float", 0.33)
    dune_scale = g.param("DuneScale", "float", 0.125)
    origin = g.param("Origin", "vector2", (0, 0))
    span = g.param("Span", "vector2", (0.001, 0.001))
    x, _, z = compass(g)
    spot = g.join(x, z)
    far = distance(g)
    blotch, crack, streak = g.split(g.texture(macro, spot * 0.0137, kind="vector3", anisotropy=1))
    light, verge, accent, old = g.split(g.texture(plan, upside(g, (spot - origin) * span), kind="vector4", wrap="clamp_to_edge", anisotropy=1))
    base = g.mix(g.texture(soil_diff, spot * soil_scale, anisotropy=2), SOIL, g.step(far, 40.0, 190.0) * 0.6)
    relief = g.texture(soil_norm, spot * soil_scale, kind="vector3", anisotropy=1)
    base = base * g.mix(soil_tint, dry_tint, g.step(blotch, 0.34, 0.68)) * (streak * 0.34 + 0.83)
    fine = g.mix(g.texture(dune_diff, spot * dune_scale, anisotropy=4), dune_mean, g.step(far, 26.0, 150.0) * 0.82)
    wide = g.split(g.texture(dune_diff, spot * (dune_scale * 0.155), anisotropy=2))[0]
    sand = fine * dune_tint * (wide * 0.95 + 0.49) * (blotch * 0.36 + 0.82)
    dune_mask = g.step(accent + (blotch - 0.5) * 0.45, 0.34, 0.66)
    base = g.mix(base, sand, dune_mask)
    stones = g.texture(gravel_diff, spot * 0.55, anisotropy=2)
    grit = g.split(stones)[1]
    gravel = g.mix(stones, GRAVEL, 0.45)
    gravel_mask = g.step(verge + (grit - 0.22) * 0.5 + (blotch - 0.5) * 0.95 + (streak - 0.5) * 0.4, 0.38, 0.62)
    base = g.mix(base, gravel * gravel_tint * (blotch * 0.45 + 0.68), gravel_mask)
    chip = chip_tint * (grit * 0.9 + 0.62) * (streak * 0.5 + 0.75) * (1 - crack * 0.6)
    old_mask = g.step(old + (blotch - 0.5) * 0.55 + (streak - 0.5) * 0.35, 0.34, 0.50)
    base = g.mix(base, chip, old_mask * 0.93)
    normal = g.mix(bump(g, relief, 0.85), (0.0, 0.0, 1.0), g.clamp(dune_mask * 0.8 + old_mask))
    _, lit, glow = shaded(g, base, light, shade)
    g.surface(baseColor=lit, roughness=g.split(relief)[2], metallic=0.0, normal=normal, specular=0.12,
              emissiveColor=base * fill * dune_mask + glow)
    return g


def leaf():
    g = Graph("Leaf")
    atlas = g.param("Atlas", "asset", "")
    tint = g.param("Tint", "color3", (1, 1, 1))
    through = g.param("Through", "color3", (0, 0, 0))
    sun = g.param("Sun", "vector3", (0.4, 0.7, 0.3))
    cut = g.param("Cut", "float", 0.4)
    sway = g.param("Sway", "float", 0.0)
    pace = g.param("Pace", "float", 1.6)
    weight, depth = g.split(g.uv(1))
    r, gr, b, alpha = g.split(g.texture(atlas, g.uv(0), kind="vector4", wrap="clamp_to_edge", anisotropy=4))
    color = g.join(r, gr, b, kind="color") * tint * (depth * 0.62 + 0.38)
    facing = g.clamp(dot(g, unit(g, g.position() - eye(g)), sun))
    glow = g.step(facing, 0.35, 1.0) * depth * depth
    g.surface(baseColor=color * (1 - g.step(facing, 0.0, 0.70) * 0.60), roughness=1.0, metallic=0.0, specular=0.0, opacity=alpha, opacityThreshold=cut,
              emissiveColor=color * through * glow)
    x, _, z = compass(g)
    phase = clock(g) * pace + x * 0.37 + z * 0.29
    wave = (g.one("sin", phase) + g.one("sin", phase * 2.3 + x) * 0.4) * sway * weight
    g.bend(g.join(wave, 0.0, wave * 0.6))
    return g


def weed():
    g = Graph("Weed")
    atlas = g.param("Atlas", "asset", "")
    tint = g.param("Tint", "color3", (1, 1, 1))
    path = g.param("Path", "vector3", (0, 0, 40))
    period = g.param("Period", "float", 20.0)
    begin = g.param("Begin", "float", 0.0)
    radius = g.param("Radius", "float", 0.5)
    middle = g.param("Middle", "vector3", (0, 0, 0))
    r, gr, b, alpha = g.split(g.texture(atlas, g.uv(0), kind="vector4", wrap="clamp_to_edge"))
    straw = g.join(r, gr, b, kind="color") * tint
    g.surface(baseColor=straw * 0.7, roughness=1.0, metallic=0.0, specular=0.0, opacity=alpha, opacityThreshold=0.4, emissiveColor=straw * 0.42)
    turn = clock(g) / period + begin
    share = turn - g.one("floor", turn)
    run = g.node("ND_magnitude_vector3", [("out", "float")], in_=path)
    way = path / run
    arm = g.position() - middle
    axis = g.node("ND_crossproduct_vector3", [("out", "vector3")], in1=("vector3", (0, 1, 0)), in2=way)
    angle = share * run / radius
    c, s = g.one("cos", angle), g.one("sin", angle)
    rolled = arm * c + g.node("ND_crossproduct_vector3", [("out", "vector3")], in1=axis, in2=arm) * s + axis * dot(g, axis, arm) * (1 - c)
    hop = g.one("absval", g.one("sin", share * run * 0.62)) * (g.one("sin", share * run * 0.11) * 0.28 + 0.34)
    size = g.step(share, 0.0, 0.03) * (1 - g.step(share, 0.97, 1.0))
    g.bend(rolled * size - arm + path * share + g.join(0.0, hop, 0.0))
    return g


def wire():
    g = Graph("Wire")
    color = g.param("Color", "color3", (0.03, 0.03, 0.035))
    thick = g.param("Thick", "float", 0.019)
    reach = g.param("Reach", "float", 300.0)
    side = g.split(g.uv(0))[0]
    span = distance(g) * 0.0008 + 0.008
    soft = 1 - side * side * side * side
    unlit(g, color * 1.0, g.clamp(g.clamp(thick / span) * soft * (1 - g.step(distance(g), reach * 0.65, reach))))
    ray = unit(g, g.position() - eye(g))
    across = unit(g, g.node("ND_crossproduct_vector3", [("out", "vector3")], in1=g.normal(), in2=ray))
    g.bend(across * (side * span))
    return g


def drift():
    g = Graph("Drift")
    mark = g.param("Mark", "asset", "")
    color = g.param("Color", "color3", (1, 0.7, 0.4))
    glow = g.param("Glow", "color3", (0.5, 0.35, 0.2))
    sun = g.param("Sun", "vector3", (0.4, 0.7, 0.3))
    power = g.param("Power", "float", 0.5)
    pace = g.param("Pace", "float", 5.0)
    across, along = g.split(g.uv(0))
    mask = g.split(g.uv(1))[1]
    time = clock(g)
    snakes = g.split(g.texture(mark, g.join(across * 0.055, (along - time * pace) * 0.021), kind="vector3"))[0]
    thin = g.split(g.texture(mark, g.join(across * 0.131 + 0.37, (along - time * pace * 1.45) * 0.043), kind="vector3"))[0]
    gust = g.split(g.texture(mark, g.join(across * 0.012, (along - time * pace * 0.8) * 0.010 + 0.21), kind="vector3"))[1]
    far = distance(g)
    ink = (snakes * 0.75 + thin * 0.45) * g.step(gust, 0.22, 0.72) * mask * power * (1 - g.step(far, 90.0, 230.0))
    facing = g.clamp(dot(g, unit(g, g.position() - eye(g)), sun))
    unlit(g, color + glow * (facing * facing), g.clamp(ink, 0, 0.8))
    return g


def haze():
    g = Graph("Haze")
    mark = g.param("Mark", "asset", "")
    color = g.param("Color", "color3", (1, 0.7, 0.4))
    glow = g.param("Glow", "color3", (0.5, 0.35, 0.2))
    sun = g.param("Sun", "vector3", (0.4, 0.7, 0.3))
    power = g.param("Power", "float", 0.4)
    flow = g.param("Flow", "vector2", (0.2, 0.0))
    near = g.param("Near", "float", 6.0)
    curl = g.param("Curl", "float", 0.0)
    u, v = g.split(g.uv(0))
    edge, mask = g.split(g.uv(1))
    time = clock(g)
    fx, fy = g.split(flow)
    one = g.split(g.texture(mark, g.join(u - fx * time, v - fy * time), kind="vector3", anisotropy=2))[1]
    two = g.split(g.texture(mark, g.join(u * 2.3 - fx * time * 1.7 + 0.4, v * 2.1 - fy * time * 1.6), kind="vector3", anisotropy=2))[1]
    rim = g.mix(1.0, g.one("absval", dot(g, unit(g, g.position() - eye(g)), g.normal())), edge)
    body = g.step(one * 0.68 + two * 0.42, 0.24, 0.86) * mask * rim * rim
    facing = g.clamp(dot(g, unit(g, g.position() - eye(g)), sun))
    unlit(g, color + glow * (facing * facing), g.clamp(body * power * g.step(distance(g), near, near * 3.0)))
    x, y, z = compass(g)
    wave = time * 0.9 + y * 0.21
    g.bend(g.join(g.one("sin", wave) * y * curl, 0.0, g.one("cos", wave * 0.83) * y * curl))
    return g


if __name__ == "__main__":
    open(sys.argv[1], "w").write(document([cliff(), dome(), highway(), land(), leaf(), weed(), wire(), drift(), haze()]))
