import math
import tempfile
from collections import defaultdict
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.geometry import tessellate_polygon


class Shell:
    def __init__(self):
        self.v, self.n, self.f = [], [], []

    def add(self, verts, normals, faces, mirror=False):
        verts, normals = [Vector(p) for p in verts], [Vector(p) for p in normals]
        kept = []
        for f in faces:
            area = sum(((verts[a] - verts[f[0]]).cross(verts[b] - verts[f[0]]) for a, b in zip(f[1:], f[2:])), Vector())
            if area.length > 2e-10:
                kept.append(f if area.dot(sum((normals[i] for i in f), Vector())) >= 0 else f[::-1])
        faces = kept
        for side in ((1, -1) if mirror else (1,)):
            start = len(self.v)
            self.v += [(side * p[0], p[1], p[2]) for p in verts]
            self.n += [(side * p[0], p[1], p[2]) for p in normals]
            for f in faces:
                ids = [start + i for i in f]
                self.f.append(ids if side > 0 else ids[::-1])
        return self

    def solid(self, verts, faces, angle=35, mirror=False):
        self.add(*shade(verts, faces, angle), mirror=mirror)
        return self

    def triangles(self):
        return sum(len(f) - 2 for f in self.f)


def shade(verts, faces, angle=35):
    verts = [Vector(v) for v in verts]
    faces = [list(f) for f in faces]
    face_normals = []
    around = defaultdict(list)
    for i, f in enumerate(faces):
        n = Vector()
        for a, b in zip(f, f[1:] + f[:1]):
            n += verts[a].cross(verts[b])
        face_normals.append(n)
        for v in f:
            around[v].append(i)
    limit = math.cos(math.radians(angle))
    unit = [n.normalized() if n.length > 1e-14 else Vector((0, 0, 1)) for n in face_normals]
    out_v, out_n, out_f, seen = [], [], [], {}
    for i, f in enumerate(faces):
        ids = []
        for v in f:
            total = Vector()
            for j in around[v]:
                if unit[i].dot(unit[j]) >= limit:
                    total += face_normals[j]
            n = total.normalized() if total.length > 1e-14 else unit[i]
            key = (v, round(n.x, 3), round(n.y, 3), round(n.z, 3))
            if key not in seen:
                seen[key] = len(out_v)
                out_v.append(verts[v])
                out_n.append(n)
            ids.append(seen[key])
        out_f.append(ids)
    return out_v, out_n, out_f


def from_bmesh(bm, matrix=None, recalc=True):
    if matrix is not None:
        bmesh.ops.transform(bm, matrix=matrix, verts=bm.verts[:])
    if recalc:
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.verts.index_update()
    verts = [v.co.copy() for v in bm.verts]
    faces = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return verts, faces


def block(size, centre=(0, 0, 0), rotation=None, bevel=0.0, segments=1, taper=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        if taper:
            k = taper(v.co)
            v.co.x, v.co.y = v.co.x * k[0], v.co.y * k[1]
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    if bevel:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=segments, affect="EDGES", profile=0.6)
    m = Matrix.Translation(centre) @ (rotation.to_4x4() if rotation else Matrix.Identity(4))
    return from_bmesh(bm, m)


def lathe(profile, segments, axis="x", closed=False, matrix=None, phase=0.0):
    verts, faces = [], []
    n = len(profile)
    for i in range(segments):
        a = math.tau * i / segments + phase
        for u, r in profile:
            p = (u, r * math.cos(a), r * math.sin(a))
            verts.append(Vector(p) if axis == "x" else Vector((p[1], -u, p[2])) if axis == "-y" else Vector((p[1], u, -p[2])))
    if matrix is not None:
        verts = [matrix @ v for v in verts]
    for i in range(segments):
        j = (i + 1) % segments
        for k in range(n if closed else n - 1):
            l = (k + 1) % n
            f = [i * n + k, i * n + l, j * n + l, j * n + k]
            g = []
            for v in f:
                if all((verts[v] - verts[w]).length > 1e-7 for w in g):
                    g.append(v)
            if len(g) > 2:
                faces.append(g)
    return verts, faces


def sweep(sections, closed_path=False, caps=True):
    verts, faces = [], []
    m = len(sections[0])
    for s in sections:
        verts += [Vector(p) for p in s]
    count = len(sections)
    for i in range(count if closed_path else count - 1):
        j = (i + 1) % count
        for k in range(m):
            l = (k + 1) % m
            faces.append([i * m + k, i * m + l, j * m + l, j * m + k])
    if caps and not closed_path:
        faces.append(list(range(m))[::-1])
        faces.append([(count - 1) * m + k for k in range(m)])
    return verts, faces


def outward(verts, faces):
    volume = 0
    for f in faces:
        for i in range(1, len(f) - 1):
            volume += verts[f[0]].dot(verts[f[i]].cross(verts[f[i + 1]]))
    return (verts, faces) if volume > 0 else (verts, [f[::-1] for f in faces])


def strip(points, width, depth, crown=0.0, lift=0.0, ends=1.0):
    sections = []
    count = len(points)
    for i, (p, n) in enumerate(points):
        t = (points[min(i + 1, count - 1)][0] - points[max(i - 1, 0)][0]).normalized()
        n = (n - t * n.dot(t)).normalized()
        s = t.cross(n)
        w = width(i / (count - 1)) if callable(width) else width
        o = p + n * lift
        c = min(w * 0.28, depth * 0.5)
        sections.append([o + s * (w / 2) - n * depth, o + s * (w / 2) - n * c, o + s * (w / 2 - c) + n * crown,
                         o - s * (w / 2 - c) + n * crown, o - s * (w / 2) - n * c, o - s * (w / 2) - n * depth])
    return outward(*sweep(sections))


def blade(points, chord, height, up, tilt=0.0):
    sections = []
    count = len(points)
    for i, (p, n) in enumerate(points):
        t = (points[min(i + 1, count - 1)][0] - points[max(i - 1, 0)][0]).normalized()
        f = (n - t * n.dot(t)).normalized()
        u = up - t * up.dot(t) - f * up.dot(f)
        u.normalize()
        a, b = math.cos(tilt), math.sin(tilt)
        f, u = f * a + u * b, u * a - f * b
        k = height / 2
        sections.append([p + f * 0.0, p - f * chord * .12 + u * k * .8, p - f * chord * .4 + u * k, p - f * chord + u * k * .35,
                         p - f * chord - u * k * .35, p - f * chord * .4 - u * k, p - f * chord * .12 - u * k * .8])
    return outward(*sweep(sections))


def tube(points, radius, sides=8, closed=False, squash=1.0):
    sections = []
    count = len(points)
    up = None
    for i, p in enumerate(points):
        a = points[(i - 1) % count] if closed else points[max(i - 1, 0)]
        b = points[(i + 1) % count] if closed else points[min(i + 1, count - 1)]
        t = (b - a).normalized()
        ref = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
        if up is None:
            up = (ref - t * ref.dot(t)).normalized()
        else:
            up = (up - t * up.dot(t)).normalized()
        s = t.cross(up)
        r = radius(i / max(1, count - 1)) if callable(radius) else radius
        sections.append([p + s * (r * math.cos(math.tau * k / sides)) + up * (r * squash * math.sin(math.tau * k / sides))
                         for k in range(sides)])
    return outward(*sweep(sections, closed_path=closed))


def letters(text, size, depth, matrix, spacing=1.0):
    curve = bpy.data.curves.new("t", "FONT")
    curve.body = text
    curve.size = size
    curve.extrude = depth
    curve.space_character = spacing
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.resolution_u = 2
    ob = bpy.data.objects.new("t", curve)
    bpy.context.collection.objects.link(ob)
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), depsgraph=dg)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
    bpy.data.objects.remove(ob)
    return from_bmesh(bm, matrix)


def facing(p, n, up=Vector((0, 0, 1))):
    n = n.normalized()
    x = up.cross(n).normalized()
    y = n.cross(x)
    m = Matrix((x, y, n)).transposed().to_4x4()
    m.translation = p
    return m


def outward_lathe(profile, segments, matrix=None):
    verts, faces = lathe(profile, segments, matrix=matrix)
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in verts]
    for f in faces:
        bm.faces.new([vs[i] for i in f])
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-6)
    axis = (matrix.to_3x3() @ Vector((1, 0, 0))) if matrix is not None else Vector((1, 0, 0))
    bm.normal_update()
    tip = max(bm.faces, key=lambda f: f.calc_center_median().dot(axis) + 0.2 * abs(f.normal.dot(axis)))
    if tip.normal.dot(axis) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    return from_bmesh(bm, recalc=False)


def dedupe(verts, faces):
    seen, out, remap = {}, [], []
    for v in verts:
        key = (round(v.x, 6), round(v.y, 6), round(v.z, 6))
        if key not in seen:
            seen[key] = len(out)
            out.append(v)
        remap.append(seen[key])
    return out, [[remap[i] for i in f] for f in faces]


PALETTE = {
    "paint": dict(color=(.62, .02, .03), metallic=.55, roughness=.26, coat=1.0),
    "glass": dict(color=(.012, .019, .026), roughness=.05, coat=1.0, opacity=.78),
    "gloss": dict(color=(.006, .0065, .008), roughness=.12),
    "dark": dict(color=(.015, .0155, .017), metallic=1.0, roughness=.66),
    "metal": dict(color=(.42, .43, .46), metallic=1.0, roughness=.22),
    "rim": dict(color=(.045, .047, .052), metallic=.85, roughness=.30, coat=.5),
    "face": dict(color=(.56, .57, .59), metallic=1.0, roughness=.20, coat=.3),
    "steel": dict(color=(.30, .30, .31), metallic=1.0, roughness=.32),
    "caliper": dict(color=(.95, .62, .05), metallic=.1, roughness=.28, coat=.8),
    "rubber": dict(color=(.010, .0103, .011), roughness=.72),
    "cover": dict(color=(.55, .60, .66), roughness=.04, opacity=.05),
    "optics": dict(color=(.055, .08, .11), metallic=.32, roughness=.11, coat=1.0),
    "ruby": dict(color=(.39, .012, .018), metallic=.32, roughness=.11, coat=1.0),
    "lamp": dict(color=(.85, .94, 1.0), roughness=.1, emission=(3.4, 4.0, 4.6)),
    "tail": dict(color=(.9, .01, .02), roughness=.15, emission=(3.2, .03, .05)),
    "bore": dict(color=(.004, .004, .005), metallic=1.0, roughness=.9),
}

NODES = {
    "paint": "Body_paint", "glass": "Cabin_glass", "ruby": "Trim_tail_lens", "optics": "Trim_optics", "lamp": "BodyHeadlights",
    "tail": "BodyTaillights", "stop": "BodyCenterStop", "gloss": "Trim_gloss", "dark": "Trim_dark_trim", "metal": "Trim_metal",
    "cover": "Trim_lamp_cover", "bore_l": "Exhaust_bore_L", "bore_r": "Exhaust_bore_R",
}
LOOKS = {"stop": "tail", "bore_l": "bore", "bore_r": "bore"}


def write_usdz(path, nodes, wheels, palette):
    from pxr import Sdf, UsdUtils
    path = Path(path)
    with tempfile.TemporaryDirectory(dir=path.parent) as folder:
        crate = str(Path(folder) / path.with_suffix(".usdc").name)
        _write_stage(crate, nodes, wheels, palette)
        bundle = Path(folder) / "bundle.usdz"
        if not UsdUtils.CreateNewUsdzPackage(Sdf.AssetPath(crate), str(bundle)):
            raise RuntimeError("Packaging failed")
        bundle.replace(path)


def _write_stage(crate, nodes, wheels, palette):
    from pxr import Gf, Sdf, Usd, UsdGeom, UsdShade, Vt
    stage = Usd.Stage.CreateNew(crate)
    UsdGeom.SetStageUpAxis(stage, UsdGeom.Tokens.y)
    UsdGeom.SetStageMetersPerUnit(stage, 1.0)
    root = UsdGeom.Xform.Define(stage, "/Vehicle")
    stage.SetDefaultPrim(root.GetPrim())
    looks = {}

    def look(name):
        if name in looks:
            return looks[name]
        spec = palette[name]
        m = UsdShade.Material.Define(stage, f"/Vehicle/Looks/{name}")
        s = UsdShade.Shader.Define(stage, f"/Vehicle/Looks/{name}/surface")
        s.CreateIdAttr("UsdPreviewSurface")
        c = lambda v: Gf.Vec3f(*v)
        s.CreateInput("diffuseColor", Sdf.ValueTypeNames.Color3f).Set(c(spec["color"]))
        s.CreateInput("emissiveColor", Sdf.ValueTypeNames.Color3f).Set(c(spec.get("emission", (0, 0, 0))))
        for key, field, base in (("metallic", "metallic", 0.0), ("roughness", "roughness", 0.5),
                                 ("clearcoat", "coat", 0.0), ("opacity", "opacity", 1.0)):
            s.CreateInput(key, Sdf.ValueTypeNames.Float).Set(float(spec.get(field, base)))
        s.CreateInput("clearcoatRoughness", Sdf.ValueTypeNames.Float).Set(0.04)
        s.CreateInput("ior", Sdf.ValueTypeNames.Float).Set(1.5)
        m.CreateSurfaceOutput().ConnectToSource(s.ConnectableAPI(), "surface")
        looks[name] = m
        return m

    turn = lambda p: Gf.Vec3f(-p[0], p[2], p[1])

    def split(shell):
        out = []
        for f in shell.f:
            if len(f) < 5:
                out.append(f)
                continue
            points = [Vector(shell.v[i]) for i in f]
            want = sum((a.cross(b) for a, b in zip(points, points[1:] + points[:1])), Vector())
            for t in tessellate_polygon([points]):
                n = (points[t[1]] - points[t[0]]).cross(points[t[2]] - points[t[0]])
                out.append([f[i] for i in (t if n.dot(want) >= 0 else t[::-1])])
        return out

    def mesh(prim, shell, material):
        faces = split(shell)
        g = UsdGeom.Mesh.Define(stage, prim)
        g.CreateSubdivisionSchemeAttr("none")
        g.CreatePointsAttr(Vt.Vec3fArray([turn(p) for p in shell.v]))
        g.CreateNormalsAttr(Vt.Vec3fArray([turn(p) for p in shell.n]))
        g.SetNormalsInterpolation("vertex")
        g.CreateFaceVertexCountsAttr(Vt.IntArray([len(f) for f in faces]))
        g.CreateFaceVertexIndicesAttr(Vt.IntArray([i for f in faces for i in f]))
        g.CreateExtentAttr(UsdGeom.PointBased.ComputeExtent(g.GetPointsAttr().Get()))
        UsdShade.MaterialBindingAPI.Apply(g.GetPrim()).Bind(look(material))

    for name, (material, shell) in nodes.items():
        if shell.f:
            mesh(f"/Vehicle/{name}", shell, material)
    for name, (hub, parts) in wheels.items():
        x = UsdGeom.Xform.Define(stage, f"/Vehicle/{name}")
        x.AddTranslateOp().Set(Gf.Vec3d(*turn(hub)))
        for part, (material, shell) in parts.items():
            mesh(f"/Vehicle/{name}/{name}_{part}", shell, material)
    stage.GetRootLayer().Save()
