import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import prepare_alpine_trees as plants

WORK, WIDTH, SAMPLES = plants.WORK, int(sys.argv[sys.argv.index("--") + 3]), int(sys.argv[sys.argv.index("--") + 2])
SUN = np.array([-0.85, -0.53, 0.32])
SUN /= np.linalg.norm(SUN)
SUNS = {"": SUN, "_side": np.array([-0.30, -0.954, 0.32]) / 1.05}
EYE = (0.0, -15.0, 26.0)
LAYERS = {"near": (238, 640, -9.0, 18.0), "far": (238, 9000, -13.0, 32.0)}
CELL, SIDE = 4.0, 2048


def noise(x, y, size, octaves, seed):
    rng = np.random.default_rng(seed)
    total = np.zeros_like(x)
    for octave in range(octaves):
        table = rng.random((256, 256))
        u, v = np.mod(x / size * 2 ** octave, 256), np.mod(y / size * 2 ** octave, 256)
        c, r = u.astype(int), v.astype(int)
        d, e = (c + 1) % 256, (r + 1) % 256
        s, t = u - c, v - r
        s, t = s * s * (3 - 2 * s), t * t * (3 - 2 * t)
        total += (table[r, c] * (1 - s) * (1 - t) + table[r, d] * s * (1 - t) + table[e, c] * (1 - s) * t + table[e, d] * s * t - 0.5) * 0.5 ** octave
    return total


def land(name, inner, outer):
    height, snow, bare = np.load(f"{WORK}/form.npy")
    axis = (np.arange(SIDE) + 0.5 - SIDE / 2) * CELL
    x, y = np.meshgrid(axis, axis)
    points = np.stack([x, y, height], -1).reshape(-1, 3)
    box = np.maximum(np.maximum(-223.4 - x, x - 223.4), np.maximum(-199.5 - y, y - 199.5))
    index = np.arange(SIDE * SIDE).reshape(SIDE, SIDE)
    keep = (box[:-1, :-1] > inner) & (box[:-1, :-1] <= outer)
    faces = np.stack([index[:-1, :-1], index[:-1, 1:], index[1:, 1:], index[1:, :-1]], -1)[keep]
    mesh = bpy.data.meshes.new(name)
    mesh.vertices.add(len(points))
    mesh.vertices.foreach_set("co", points.ravel())
    mesh.loops.add(faces.size)
    mesh.loops.foreach_set("vertex_index", faces.ravel())
    mesh.polygons.add(len(faces))
    mesh.polygons.foreach_set("loop_start", np.arange(len(faces)) * 4)
    mesh.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    for title, field in (("snow", snow), ("bare", bare)):
        mesh.attributes.new(title, "FLOAT", "POINT").data.foreach_set("value", field.astype(np.float32).ravel())
    mesh.update(calc_edges=True)
    thing = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(thing)
    return thing, height, box


def ground_skin():
    material = bpy.data.materials.new("ground")
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    new, link = tree.nodes.new, tree.links.new

    def value(op, a, b=None, c=None):
        node = new("ShaderNodeMath")
        node.operation = op
        for slot, item in enumerate((a, b, c)):
            if item is None:
                continue
            if isinstance(item, (int, float)):
                node.inputs[slot].default_value = item
            else:
                link(item, node.inputs[slot])
        return node.outputs[0]

    def step(item, low, high):
        node = new("ShaderNodeMapRange")
        node.interpolation_type = "SMOOTHSTEP"
        node.inputs["From Min"].default_value, node.inputs["From Max"].default_value = low, high
        link(item, node.inputs["Value"])
        return node.outputs[0]

    def rough(size, detail=8, distortion=0.0):
        node = new("ShaderNodeTexNoise")
        node.inputs["Scale"].default_value, node.inputs["Detail"].default_value, node.inputs["Distortion"].default_value = 1 / size, detail, distortion
        node.inputs["Roughness"].default_value = 0.62
        link(place.outputs["Position"], node.inputs["Vector"])
        return node.outputs[0]

    def mix(amount, one, two):
        node = new("ShaderNodeMix")
        node.data_type = "RGBA"
        slots = [s for s in node.inputs if s.type == "RGBA"]
        factor = next(s for s in node.inputs if s.type == "VALUE")
        link(amount, factor)
        for slot, item in zip(slots, (one, two)):
            if isinstance(item, tuple):
                slot.default_value = (*item, 1)
            else:
                link(item, slot)
        return next(s for s in node.outputs if s.type == "RGBA")

    place = new("ShaderNodeNewGeometry")
    lean = new("ShaderNodeSeparateXYZ")
    link(place.outputs["Normal"], lean.inputs[0])
    level = lean.outputs[2]
    fine, wide, huge = rough(9), rough(60), rough(420)
    meadow = mix(step(wide, 0.35, 0.65), (0.060, 0.098, 0.026), (0.150, 0.165, 0.052))
    meadow = mix(step(huge, 0.4, 0.62), meadow, (0.105, 0.150, 0.040))
    def field(name):
        node = new("ShaderNodeAttribute")
        node.attribute_name = name
        return node.outputs["Fac"]

    lay = new("ShaderNodeMapping")
    lay.inputs["Scale"].default_value, lay.inputs["Rotation"].default_value = (0.004, 0.004, 0.034), (0.10, 0.07, 0)
    link(place.outputs["Position"], lay.inputs["Vector"])
    beds = new("ShaderNodeTexNoise")
    beds.inputs["Scale"].default_value, beds.inputs["Detail"].default_value, beds.inputs["Roughness"].default_value = 1.0, 6, 0.6
    link(lay.outputs[0], beds.inputs["Vector"])
    stone = mix(step(beds.outputs[0], 0.36, 0.64), (0.105, 0.100, 0.100), (0.215, 0.202, 0.192))
    stone = mix(value("MULTIPLY", step(fine, 0.35, 0.7), 0.5), stone, (0.150, 0.142, 0.138))
    steep = value("ADD", level, value("MULTIPLY", value("SUBTRACT", fine, 0.5), 0.40))
    bare = value("MAXIMUM", value("SUBTRACT", 1, step(steep, 0.60, 0.74)), field("bare"))
    color = mix(bare, meadow, stone)
    white = step(value("ADD", field("snow"), value("MULTIPLY", value("SUBTRACT", rough(26, 5), 0.5), 0.55)), 0.36, 0.62)
    color = mix(white, color, (0.86, 0.87, 0.90))
    bump = new("ShaderNodeBump")
    bump.inputs["Distance"].default_value = 5
    link(value("SUBTRACT", 0.75, value("MULTIPLY", white, 0.60)), bump.inputs["Strength"])
    pull = new("ShaderNodeMapping")
    pull.inputs["Scale"].default_value = (0.055, 0.055, 0.012)
    link(place.outputs["Position"], pull.inputs["Vector"])
    ribs = new("ShaderNodeTexNoise")
    ribs.inputs["Scale"].default_value, ribs.inputs["Detail"].default_value, ribs.inputs["Roughness"].default_value = 1.0, 7, 0.62
    link(pull.outputs[0], ribs.inputs["Vector"])
    link(value("ADD", value("MULTIPLY", ribs.outputs[0], 5.0), value("ADD", value("MULTIPLY", fine, 0.7), value("MULTIPLY", wide, 2.5))), bump.inputs["Height"])
    skin = new("ShaderNodeBsdfDiffuse")
    link(color, skin.inputs["Color"])
    link(bump.outputs[0], skin.inputs["Normal"])
    clear, pick = new("ShaderNodeBsdfTransparent"), new("ShaderNodeMixShader")
    link(place.outputs["Backfacing"], pick.inputs[0])
    link(skin.outputs[0], pick.inputs[1])
    link(clear.outputs[0], pick.inputs[2])
    link(pick.outputs[0], new("ShaderNodeOutputMaterial").inputs["Surface"])
    return material


def forest(height, box, stock, count_of, inner, outer):
    rng = np.random.default_rng(5)
    count = 2_600_000
    x, y = rng.uniform(-3000, 3000, count), rng.uniform(-3000, 3000, count)
    c, r = ((x / CELL) + SIDE / 2).astype(int), ((y / CELL) + SIDE / 2).astype(int)
    z = height[r, c]
    gx = (height[r, np.minimum(c + 1, SIDE - 1)] - height[r, c - 1]) / (2 * CELL)
    gy = (height[np.minimum(r + 1, SIDE - 1), c] - height[r - 1, c]) / (2 * CELL)
    slope = np.hypot(gx, gy)
    patch = noise(x, y, 260, 4, 2)
    line = 190 + 110 * noise(x, y, 180, 3, 9)
    chance = np.clip((patch + 0.26) * 5, 0, 1) * np.clip((line - z) / 60, 0, 1) * np.clip((1.45 - slope) / 0.35, 0, 1) * np.clip((z - 1.5) / 5, 0, 1)
    good = (box[r, c] > inner + 6) & (box[r, c] <= outer) & (rng.random(count) < chance) & (np.hypot(x, y) < 3000)
    x, y, z = x[good], y[good], z[good]
    tall = rng.uniform(0.62, 1.22, len(x)) * np.clip((line[good] - z) / 150 + 0.35, 0.35, 1)
    print("trees", len(x))
    mesh = bpy.data.meshes.new("spots")
    mesh.vertices.add(len(x))
    mesh.vertices.foreach_set("co", np.stack([x, y, z - 0.4], -1).ravel())
    for name, kind, data in [("tall", "FLOAT", tall), ("turn", "FLOAT", rng.uniform(0, 6.28, len(x))), ("pick", "INT", rng.choice(count_of, len(x), p=[0.36, 0.30, 0.22, 0.12]))]:
        mesh.attributes.new(name, kind, "POINT").data.foreach_set("value", data.astype(np.float32 if kind == "FLOAT" else np.int32))
    spots = bpy.data.objects.new("forest", mesh)
    bpy.context.scene.collection.objects.link(spots)
    graph = bpy.data.node_groups.new("scatter", "GeometryNodeTree")
    graph.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    graph.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    new, link = graph.nodes.new, graph.links.new
    start, end = new("NodeGroupInput"), new("NodeGroupOutput")
    shelf = new("GeometryNodeCollectionInfo")
    shelf.inputs[0].default_value = stock
    shelf.inputs["Separate Children"].default_value = True
    shelf.inputs["Reset Children"].default_value = True
    put = new("GeometryNodeInstanceOnPoints")
    put.inputs["Pick Instance"].default_value = True

    def read(name, kind):
        node = new("GeometryNodeInputNamedAttribute")
        node.data_type = kind
        node.inputs[0].default_value = name
        return next(o for o in node.outputs if o.enabled and o.name == "Attribute")
    spin = new("ShaderNodeCombineXYZ")
    link(read("turn", "FLOAT"), spin.inputs[2])
    link(start.outputs[0], put.inputs["Points"])
    link(next(o for o in shelf.outputs), put.inputs["Instance"])
    link(read("pick", "INT"), put.inputs["Instance Index"])
    link(spin.outputs[0], put.inputs["Rotation"])
    link(read("tall", "FLOAT"), put.inputs["Scale"])
    link(put.outputs[0], end.inputs[0])
    spots.modifiers.new("scatter", "NODES").node_group = graph
    return spots


def flat_skin():
    material = bpy.data.materials.new("measure")
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    new, link = tree.nodes.new, tree.links.new
    place, eye, split, join, glow = (new(n) for n in ("ShaderNodeNewGeometry", "ShaderNodeCameraData", "ShaderNodeSeparateXYZ", "ShaderNodeCombineXYZ", "ShaderNodeEmission"))
    link(place.outputs["Position"], split.inputs[0])
    link(eye.outputs["View Distance"], join.inputs[0])
    link(split.outputs[2], join.inputs[1])
    link(join.outputs[0], glow.inputs["Color"])
    clear, pick = new("ShaderNodeBsdfTransparent"), new("ShaderNodeMixShader")
    link(place.outputs["Backfacing"], pick.inputs[0])
    link(glow.outputs[0], pick.inputs[1])
    link(clear.outputs[0], pick.inputs[2])
    link(pick.outputs[0], new("ShaderNodeOutputMaterial").inputs["Surface"])
    return material


if __name__ == "__main__":
    scene = plants.setup()
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 3
    scene.cycles.transparent_max_bounces = 12
    world = scene.world.node_tree
    air = world.nodes.new("ShaderNodeTexSky")
    air.sky_type = "MULTIPLE_SCATTERING"
    air.sun_disc = False
    air.sun_elevation = math.asin(SUN[2])
    air.sun_rotation = math.atan2(SUN[0], SUN[1])
    air.altitude = 1800
    ground = world.nodes["Background"]
    for joint in list(ground.inputs["Strength"].links) + list(ground.inputs["Color"].links):
        world.links.remove(joint)
    world.links.new(air.outputs[0], ground.inputs["Color"])
    ground.inputs["Strength"].default_value = 0.11
    lamp = bpy.data.lights.new("sun", "SUN")
    lamp.energy, lamp.angle, lamp.color = 6.2, 0.009, (1.0, 0.76, 0.51)
    sun = bpy.data.objects.new("sun", lamp)
    from mathutils import Vector
    scene.collection.objects.link(sun)
    bark = plants.paint("bark", (0.085, 0.062, 0.048), (0.17, 0.135, 0.11), 0, 6)
    spruce = plants.paint("spruce", (0.066, 0.118, 0.052), (0.118, 0.178, 0.066), 0.2, 1.4)
    larch = plants.paint("larch", (0.150, 0.170, 0.048), (0.230, 0.230, 0.068), 0.3, 1.4)
    trees = [plants.conifer(f"t{i}", seed, 16.0, spread, kind, [bark, skin], thin=0.8, density=0.16) for i, (seed, spread, kind, skin) in
             enumerate([(3, 0.185, "spruce", spruce), (8, 0.15, "spruce", spruce), (21, 0.215, "spruce", spruce), (5, 0.2, "larch", larch)])]
    stock = bpy.data.collections.new("stock")
    for tree in trees:
        scene.collection.objects.unlink(tree)
        stock.objects.link(tree)
    skin, sets = ground_skin(), {}
    for name, (inner, outer, _, _) in LAYERS.items():
        thing, height, box = land(name, inner, outer)
        thing.data.materials.append(skin)
        sets[name] = [thing, forest(height, box, stock, len(trees), inner, outer)]
    lake = bpy.data.meshes.new("lake")
    lake.from_pydata([(-4e3, -4e3, -0.22), (4e3, -4e3, -0.22), (4e3, 4e3, -0.22), (-4e3, 4e3, -0.22)], [], [(0, 1, 2, 3)])
    water = bpy.data.materials.new("water")
    water.use_nodes = True
    skin = next(n for n in water.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    skin.inputs["Base Color"].default_value, skin.inputs["Roughness"].default_value = (0.012, 0.045, 0.055, 1), 0.06
    lake.materials.append(water)
    scene.collection.objects.link(bpy.data.objects.new("lake", lake))
    eye = bpy.data.cameras.new("ring")
    eye.type, eye.panorama_type = "PANO", "EQUIRECTANGULAR"
    eye.longitude_min, eye.longitude_max = -math.pi, math.pi
    eye.clip_end = 2e4
    camera = bpy.data.objects.new("ring", eye)
    camera.location, camera.rotation_euler = EYE, (math.pi / 2, 0, 0)
    scene.collection.objects.link(camera)
    scene.camera = camera
    measure, soft = flat_skin(), scene.cycles.pixel_filter_type
    for layer, (_, _, low, high) in LAYERS.items():
        eye.latitude_min, eye.latitude_max = math.radians(low), math.radians(high)
        size = (WIDTH, round(WIDTH * (high - low) / 360))
        scene.render.resolution_x, scene.render.resolution_y = size
        for name, things in sets.items():
            for thing in things:
                thing.hide_render = name != layer and layer == "far"
                thing.visible_camera = name == layer
        bpy.data.objects["lake"].hide_render = layer == "near"
        for suffix, override in [*((key, None) for key in SUNS), ("_depth", measure)]:
            sun.rotation_euler = Vector(SUNS.get(suffix, SUN)).to_track_quat("Z", "Y").to_euler()
            bpy.context.view_layer.material_override = override
            scene.cycles.samples, scene.cycles.use_denoising = (1, False) if override else (SAMPLES, True)
            scene.render.image_settings.color_depth = "32" if override else "16"
            scene.cycles.pixel_filter_type, scene.cycles.filter_width = ("BOX", 0.01) if override else (soft, 1.5)
            path = f"{WORK}/{layer}{suffix}"
            scene.render.filepath = path + ".exr"
            bpy.ops.render.render(write_still=True)
            image = bpy.data.images.load(path + ".exr")
            data = np.empty(size[0] * size[1] * 4, np.float32)
            image.pixels.foreach_get(data)
            np.save(path + ".npy", data.reshape(size[1], size[0], 4)[::-1].astype(np.float16 if not override else np.float32))
            os.remove(path + ".exr")
            print("made", layer, suffix)
