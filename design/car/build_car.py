"""Builds Maya's 3D car in Blender: python-only, so the model is reviewable and repeatable.

    Blender --background --factory-startup --python design/car/build_car.py -- OUT.usdz [PREVIEW_DIR]

Writes OUT.usdz and, beside it, OUT.json: where each sensor and controller is and the path of
each cable, which the app draws over the model.

A stylised Octavia III, drawn from its general proportions. It is not a CAD model and nothing
in it was measured on the car. Units are metres; x runs from the nose to the tail, y to the
car's left, z up. Object names are the contract with the app (`CarSensor.code`):
body, glass, trim, wheel.*, part.*, unit.*, sensor.*, and wire.*.
"""
import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:]
OUT = Path(argv[0])
PREVIEW = Path(argv[1]) if len(argv) > 1 else None

FRONT_AXLE, REAR_AXLE, TRACK, WHEEL_R = 0.90, 3.586, 0.775, 0.325

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def material(name, rgb, alpha=1.0, metallic=0.0, rough=0.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Alpha"].default_value = alpha
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    return m


MAT = {
    "body": material("body", (0.16, 0.14, 0.12), 1, 0.6, 0.3),
    "glass": material("glass", (0.02, 0.02, 0.025), 1, 0.2, 0.08),
    "trim": material("trim", (0.75, 0.72, 0.66), 1, 0.9, 0.3),
    "tyre": material("tyre", (0.015, 0.015, 0.015), 1, 0, 0.8),
    "rim": material("rim", (0.5, 0.49, 0.46), 1, 1, 0.3),
    "part": material("part", (0.35, 0.33, 0.3), 1, 0.7, 0.45),
    "unit": material("unit", (0.1, 0.1, 0.1), 1, 0.2, 0.5),
    "sensor": material("sensor", (0.83, 0.55, 0.12), 1, 0, 0.4),
    "wire": material("wire", (0.83, 0.69, 0.22), 1, 0, 0.5),
}


def add(name, mesh, mat):
    ob = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(ob)
    if mat and not mesh.materials:
        mesh.materials.append(MAT[mat])
    return ob


def lerp_table(table, x):
    """Smooth (monotone cubic) interpolation of [(x, value)...]."""
    if x <= table[0][0]:
        return table[0][1]
    if x >= table[-1][0]:
        return table[-1][1]
    n = len(table)
    d = [(table[i + 1][1] - table[i][1]) / (table[i + 1][0] - table[i][0]) for i in range(n - 1)]
    m = [d[0]] + [0 if d[i - 1] * d[i] <= 0 else 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]) for i in range(1, n - 1)] + [d[-1]]
    for i in range(n - 1):
        x0, y0 = table[i]
        x1, y1 = table[i + 1]
        if x0 <= x <= x1:
            h = x1 - x0
            t = (x - x0) / h
            return ((2 * t**3 - 3 * t**2 + 1) * y0 + (t**3 - 2 * t**2 + t) * h * m[i]
                    + (-2 * t**3 + 3 * t**2) * y1 + (t**3 - t**2) * h * m[i + 1])


# ---------------------------------------------------------------- body

# Side view, by x. Heights in metres.
TOP = [(0.0, 0.70), (0.10, 0.76), (0.35, 0.86), (0.70, 0.935), (1.05, 0.985), (1.30, 1.02), (1.62, 1.205),
       (1.98, 1.385), (2.25, 1.44), (2.60, 1.461), (3.00, 1.445), (3.35, 1.395), (3.62, 1.325), (3.95, 1.205),
       (4.24, 1.095), (4.42, 1.062), (4.60, 1.045), (4.67, 1.00)]
BELT = [(0.0, 0.66), (0.10, 0.72), (0.35, 0.80), (0.70, 0.865), (1.05, 0.90), (1.30, 0.925), (2.60, 0.955), (3.60, 0.985),
        (4.24, 1.01), (4.60, 0.99), (4.67, 0.95)]
BOTTOM = [(0.0, 0.235), (0.25, 0.185), (0.90, 0.175), (3.60, 0.185), (4.30, 0.22), (4.67, 0.31)]
# Half width of the body side, and of the roof rail.
WIDTH = [(0.0, 0.70), (0.12, 0.80), (0.35, 0.868), (0.90, 0.905), (2.30, 0.900), (3.50, 0.907), (4.20, 0.875),
         (4.55, 0.82), (4.67, 0.74)]
RAIL = [(1.30, 0.735), (1.62, 0.675), (1.98, 0.615), (2.60, 0.595), (3.35, 0.575), (3.62, 0.575), (3.95, 0.60),
        (4.24, 0.65), (4.42, 0.68)]
STATIONS = [0.0, 0.10, 0.35, 0.70, 1.05, 1.30, 1.62, 1.98, 2.25, 2.60, 3.00, 3.35, 3.62, 3.95, 4.24, 4.42, 4.60, 4.67]
ROWS = 11


def section(x):
    """Half of the outline at x: from the middle of the floor, round the side, to the roof."""
    top, belt, low = lerp_table(TOP, x), lerp_table(BELT, x), lerp_table(BOTTOM, x)
    w = lerp_table(WIDTH, x)
    cabin = 1.30 < x < 4.42
    rail = lerp_table(RAIL, x) if 1.30 <= x <= 4.42 else w * 0.83
    side = belt - low
    pts = [
        (0.0, low), (w * 0.86, low), (w * 0.975, low + side * 0.10), (w * 0.995, low + side * 0.36),
        (w * 1.0, low + side * 0.66), (w * 0.985, low + side * 0.86), (w * 0.93, belt),
    ]
    if cabin:
        rail_z = top - 0.045 - 0.02 * min(1, max(0, (top - belt) / 0.4))
        rail_z = max(rail_z, belt + 0.012)
        pts += [((w * 0.93 + rail) / 2 + 0.018, (belt + rail_z) / 2), (rail, rail_z), (rail * 0.62, top - 0.010), (0.0, top)]
    else:
        pts += [(w * 0.87, belt + (top - belt) * 0.42), (w * 0.74, belt + (top - belt) * 0.74),
                (w * 0.45, belt + (top - belt) * 0.93), (0.0, top)]
    return pts


def plan_bend(x, y):
    """The nose and tail curve back toward the corners, seen from above."""
    a = abs(y) / 0.9
    front = 0.30 * a**2.6 * max(0, 1 - x / 1.1) ** 1.5
    rear = -0.24 * a**2.8 * max(0, (x - 3.7) / 0.97) ** 1.4
    screen = 0.16 * a**2 * math.exp(-((x - 1.45) / 0.34) ** 2) - 0.10 * a**2 * math.exp(-((x - 4.0) / 0.30) ** 2)
    return x + front + rear + screen


def build_body():
    bm = bmesh.new()
    crease = bm.edges.layers.float.new("crease_edge")
    grid = {}
    for i, x in enumerate(STATIONS):
        for j, (y, z) in enumerate(section(x)):
            for s in ((1,) if y == 0 else (1, -1)):
                grid[i, j, s] = bm.verts.new((plan_bend(x, y), y * s, z))
            if y == 0:
                grid[i, j, -1] = grid[i, j, 1]

    def face(vs, mat):
        vs = list(dict.fromkeys(vs))
        if len(vs) >= 3:
            f = bm.faces.new(vs)
            f.material_index = mat
            f.smooth = True

    n = len(STATIONS)
    for i in range(n - 1):
        mid = (STATIONS[i] + STATIONS[i + 1]) / 2
        for j in range(ROWS - 1):
            glass = (
                (j in (6, 7) and 1.62 < mid < 3.95)              # side windows
                or (j in (8, 9) and (1.30 < mid < 1.98 or 3.62 < mid < 4.24))  # windscreen, rear window
            )
            for s in (1, -1):
                q = [grid[i, j, s], grid[i + 1, j, s], grid[i + 1, j + 1, s], grid[i, j + 1, s]]
                face(q if s == 1 else q[::-1], 1 if glass else 0)
    # Caps: the front and rear faces, as rows across the car.
    for i, flip in ((0, False), (n - 1, True)):
        ring = [grid[i, j, 1] for j in range(ROWS)]
        left = [grid[i, j, -1] for j in range(ROWS)]
        for a in range(1, ROWS - 2):
            q = [ring[a], ring[a + 1], left[a + 1], left[a]]
            face(q[::-1] if flip else q, 0)
        for a, b, c in ((ring[0], ring[1], left[1]), (ring[ROWS - 1], left[ROWS - 2], ring[ROWS - 2])):
            face([a, b, c] if not flip else [a, c, b], 0)

    def set_crease(j, value, lo, hi):
        for i in range(n - 1):
            if lo <= STATIONS[i] and STATIONS[i + 1] <= hi:
                for s in (1, -1):
                    e = bm.edges.get((grid[i, j, s], grid[i + 1, j, s]))
                    if e:
                        e[crease] = value

    set_crease(6, 0.75, 1.05, 4.6)   # window line
    set_crease(5, 0.35, 0.1, 4.6)    # shoulder
    set_crease(4, 0.55, 0.35, 4.6)   # character line
    set_crease(8, 0.45, 1.3, 4.3)    # roof rail
    set_crease(1, 0.5, 0.1, 4.6)
    for i, v in ((5, 0.6), (15, 0.7), (16, 0.6)):  # screen base, boot edge
        for j in range(6, ROWS - 1):
            for s in (1, -1):
                e = bm.edges.get((grid[i, j, s], grid[i, j + 1, s]))
                if e:
                    e[crease] = v
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("shell")
    bm.to_mesh(me)
    me.materials.append(MAT["body"])
    me.materials.append(MAT["glass"])
    ob = add("shell", me, None)
    sub = ob.modifiers.new("sub", "SUBSURF")
    sub.levels = sub.render_levels = 3
    return ob


def apply_all(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.clear()
    ob.data = me
    return ob


def cylinder(name, r, depth, at, axis="y", mat="part", seg=48, bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=depth)
    if bevel:
        bmesh.ops.bevel(bm, geom=[e for e in bm.edges if len(e.link_faces) == 2 and any(len(f.verts) > 4 for f in e.link_faces)],
                        offset=bevel, segments=3, profile=0.5, affect="EDGES")
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    for p in me.polygons:
        p.use_smooth = True
    ob = add(name, me, mat)
    ob.rotation_euler = {"x": (0, math.pi / 2, 0), "y": (math.pi / 2, 0, 0), "z": (0, 0, 0)}[axis]
    ob.location = at
    return ob


def box(name, size, at, mat="part", bevel=0.02, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    if bevel:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=3, profile=0.5, affect="EDGES", clamp_overlap=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    for p in me.polygons:
        p.use_smooth = True
    ob = add(name, me, mat)
    ob.location = at
    ob.rotation_euler = rot
    return ob


def tube(name, points, r, mat, smooth=True, res=6):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = 1 if r < 0.006 else 3
    cu.resolution_u = res
    cu.use_fill_caps = True
    if smooth:
        sp = cu.splines.new("NURBS")
        sp.points.add(len(points) - 1)
        for p, c in zip(sp.points, points):
            p.co = (*c, 1)
        sp.order_u = 3
        sp.use_endpoint_u = True
    else:
        sp = cu.splines.new("POLY")
        sp.points.add(len(points) - 1)
        for p, c in zip(sp.points, points):
            p.co = (*c, 1)
    tmp = bpy.data.objects.new(name, cu)
    scene.collection.objects.link(tmp)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(dg))
    bpy.data.objects.remove(tmp)
    me.materials.clear()
    for p in me.polygons:
        p.use_smooth = True
    return add(name, me, mat)


def join(name, obs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obs[0].name = name
    obs[0].data.name = name
    return obs[0]


shell = apply_all(build_body())

# Wheel arches, cut from the finished surface.
for x in (FRONT_AXLE, REAR_AXLE):
    for s in (1, -1):
        cut = cylinder("cut", WHEEL_R + 0.045, 0.46, (x, s * 0.82, WHEEL_R + 0.012), seg=64)
        bpy.context.view_layer.update()
        mod = shell.modifiers.new("arch", "BOOLEAN")
        mod.operation, mod.object, mod.solver = "DIFFERENCE", cut, "EXACT"
        apply_all(shell)
        bpy.data.objects.remove(cut)


def split_by_material(ob):
    """body and glass as separate objects, so the app can treat them separately."""
    out = {}
    def kind(f):
        """The inside of a wheel arch is its own part, so the see-through car leaves it out."""
        c = f.calc_center_median()
        for x in (FRONT_AXLE, REAR_AXLE):
            r = math.hypot(c.x - x, c.z - WHEEL_R - 0.012)
            if r < WHEEL_R + 0.043 or (r < WHEEL_R + 0.047 and abs(f.normal.y) < 0.02):
                if abs(c.y) < 0.6 or abs(f.normal.y) < 0.02:
                    return "well"
        return "glass" if f.material_index == 1 else "body"

    for name in ("body", "glass", "well"):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.normal_update()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if kind(f) != name], context="FACES")
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        out[name] = add(name, me, "glass" if name == "glass" else "body")
    return out


BVH = BVHTree.FromObject(shell, bpy.context.evaluated_depsgraph_get())
skins = split_by_material(shell)
bpy.data.objects.remove(shell)


# ---------------------------------------------------------------- lines on the body

def project(points, view, off=0.0015, step=0.02):
    """Projects a drawn polyline onto the body. `view`: 'side' (x, z), 'front'/'rear' (y, z), 'top' (x, y)."""
    dense = []
    for a, b in zip(points, points[1:]):
        k = max(1, int(math.dist(a, b) / step))
        dense += [tuple(a[c] + (b[c] - a[c]) * t / k for c in (0, 1)) for t in range(k)]
    dense.append(points[-1])
    runs, run = [], []
    for u, v in dense:
        origin, direction = {
            "side": (Vector((u, 3, v)), Vector((0, -1, 0))),
            "front": (Vector((-3, u, v)), Vector((1, 0, 0))),
            "rear": (Vector((8, u, v)), Vector((-1, 0, 0))),
            "top": (Vector((u, v, 4)), Vector((0, 0, -1))),
        }[view]
        hit, normal, _, _ = BVH.ray_cast(origin, direction)
        if hit is None:
            if len(run) > 1:
                runs.append(run)
            run = []
            continue
        run.append(tuple(hit - direction * off))
    if len(run) > 1:
        runs.append(run)
    return runs


def round_corners(pts, r=0.04, k=4, closed=False):
    out = []
    n = len(pts)
    for i, p in enumerate(pts):
        if not closed and i in (0, n - 1):
            out.append(p)
            continue
        a, b = pts[i - 1], pts[(i + 1) % n]
        def toward(q):
            d = math.dist(p, q)
            t = min(r, d / 2) / d
            return (p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t)
        s, e = toward(a), toward(b)
        for t in range(k + 1):
            t /= k
            out.append(tuple((1 - t) ** 2 * s[c] + 2 * t * (1 - t) * p[c] + t * t * e[c] for c in (0, 1)))
    if closed:
        out.append(out[0])
    return out


LINES = []


def line(points, view, r=0.0026, mirror=True, corner=0.04, closed=False):
    pts = round_corners(points, corner, closed=closed) if corner else (points + points[:1] if closed else points)
    for run in project(pts, view):
        LINES.append(tube("l", run, r, "trim", smooth=False))
        if mirror:
            LINES.append(tube("l", [(x, -y, z) for x, y, z in run], r, "trim", smooth=False))


# Doors.
line([(1.52, 0.90), (1.44, 0.72), (1.45, 0.34), (1.52, 0.27), (2.56, 0.27), (2.60, 0.36), (2.60, 0.94)], "side")
line([(2.60, 0.36), (2.66, 0.27), (3.10, 0.27), (3.24, 0.44), (3.42, 0.62), (3.52, 0.78), (3.54, 0.97)], "side")
line([(1.30, 0.235), (3.18, 0.235)], "side", corner=0)
# Handles, and the crease between the lights.
for x in (2.33, 3.27):
    line([(x, 0.80), (x + 0.20, 0.808), (x + 0.20, 0.782), (x, 0.774)], "side", corner=0.012, closed=True)
line([(0.62, 0.745), (4.42, 0.80)], "side", 0.0022, corner=0)
# Windows and pillars.
line([(1.66, 0.955), (3.70, 1.005), (3.90, 1.06), (3.60, 1.26), (3.20, 1.36), (2.60, 1.40), (2.10, 1.355), (1.66, 0.955)], "side", 0.0032)
line([(2.62, 0.975), (2.68, 1.395)], "side", 0.0045, corner=0)
line([(3.45, 1.00), (3.42, 1.31)], "side", corner=0)
# Wheel arches.
for ax in (FRONT_AXLE, REAR_AXLE):
    R = WHEEL_R + 0.052
    line([(ax + R * math.cos(a), WHEEL_R + 0.012 + R * math.sin(a)) for a in [math.radians(-14 + i * 208 / 40) for i in range(41)]],
         "side", 0.0032, corner=0)
# Bonnet, boot and fuel flap.
line([(0.14, 0.0), (0.16, 0.42), (0.34, 0.655), (0.80, 0.735), (1.24, 0.765)], "top", corner=0.12)
line([(0.30, 0.0), (0.42, 0.0)], "top", 0.0018, corner=0)
line([(0.30, 0.30), (0.75, 0.40), (1.20, 0.50)], "top", 0.0018)
line([(0.0, 0.86), (0.60, 0.86), (0.645, 0.78), (0.62, 0.62), (0.0, 0.60)], "rear", corner=0.03)
line([(3.72, 0.80), (3.88, 0.81), (3.88, 0.69), (3.72, 0.68)], "side", mirror=False, corner=0.03, closed=True)
# Grille and lights: the split headlamps of the 2017 facelift.
line([(0.0, 0.70), (0.40, 0.695), (0.435, 0.665), (0.37, 0.545), (0.0, 0.535)], "front", 0.005, corner=0.03)
for i in range(9):
    y = 0.03 + i * 0.042
    line([(y, 0.685), (y * 0.93, 0.55)], "front", 0.0018, corner=0)
line([(0.45, 0.690), (0.60, 0.695), (0.60, 0.600), (0.475, 0.590)], "front", 0.0035, corner=0.02, closed=True)
line([(0.625, 0.695), (0.80, 0.715), (0.80, 0.630), (0.625, 0.605)], "front", 0.0035, corner=0.02, closed=True)
line([(0.0, 0.42), (0.48, 0.42), (0.54, 0.31), (0.0, 0.30)], "front", corner=0.03)
line([(0.58, 0.44), (0.75, 0.46), (0.74, 0.36), (0.62, 0.35)], "front", corner=0.02, closed=True)
# Tail lamps: Skoda's C shape.
line([(0.50, 0.90), (0.80, 0.92), (0.78, 0.74), (0.68, 0.70), (0.67, 0.80), (0.50, 0.82)], "rear", 0.0045, corner=0.02, closed=True)
line([(0.0, 0.52), (0.72, 0.53)], "rear", corner=0)
line([(0.0, 0.40), (0.60, 0.41), (0.66, 0.36)], "rear", corner=0.03)

# Mirrors.
for s in (1, -1):
    m = box("m", (0.11, 0.20, 0.13), (1.66, s * 0.985, 0.985), "body", 0.04, (0, 0, s * -0.15))
    LINES.append(m)
mirrors = [o for o in LINES if o.data.materials[0].name == "body"]
LINES = [o for o in LINES if o not in mirrors]
join("body", [skins["body"], *mirrors])
join("trim", LINES)


# ---------------------------------------------------------------- wheels and brakes

for axle, x in (("front", FRONT_AXLE), ("rear", REAR_AXLE)):
    for side, s in (("left", 1), ("right", -1)):
        y = s * TRACK
        bm = bmesh.new()
        # Tyre: a rounded profile spun round the axle.
        prof = [(0.235, -0.095), (0.29, -0.108), (0.315, -0.09), (0.325, -0.05), (0.325, 0.05), (0.315, 0.09), (0.29, 0.108), (0.235, 0.095)]
        vs = [bm.verts.new((r, h, 0)) for r, h in prof]
        es = [bm.edges.new((a, b)) for a, b in zip(vs, vs[1:])]
        bmesh.ops.spin(bm, geom=vs + es, axis=(0, 1, 0), cent=(0, 0, 0), angle=2 * math.pi, steps=64, use_merge=True)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new("tyre")
        bm.to_mesh(me)
        for p in me.polygons:
            p.use_smooth = True
        tyre = add("tyre", me, "tyre")
        tyre.location = (x, y, WHEEL_R)
        join(f"wheel.{axle}.{side}", [tyre])
        spokes = [cylinder("hub", 0.062, 0.05, (x, y + s * 0.065, WHEEL_R), bevel=0.01, mat="rim")]
        ring = [(x + 0.225 * math.cos(a), y + s * 0.075, WHEEL_R + 0.225 * math.sin(a)) for a in [i * math.tau / 48 for i in range(49)]]
        spokes.append(tube("r", ring, 0.011, "rim", smooth=False))
        for k in range(5):
            for off in (-0.13, 0.13):
                a = math.pi / 2 + k * math.tau / 5
                spokes.append(tube("s", [
                    (x + 0.045 * math.cos(a), y + s * 0.082, WHEEL_R + 0.045 * math.sin(a)),
                    (x + 0.14 * math.cos(a + off * 0.8), y + s * 0.085, WHEEL_R + 0.14 * math.sin(a + off * 0.8)),
                    (x + 0.225 * math.cos(a + off * 1.5), y + s * 0.075, WHEEL_R + 0.225 * math.sin(a + off * 1.5)),
                ], 0.0095, "rim"))
        join(f"rim.{axle}.{side}", spokes)
        r = 0.156 if axle == "front" else 0.136
        disc = cylinder("disc", r, 0.022, (x, y - s * 0.03, WHEEL_R), bevel=0.003)
        caliper = box("cal", (0.07, 0.07, 0.15), (x + (0.12 if axle == "front" else -0.12) * r / 0.156, y - s * 0.03, WHEEL_R + 0.02), bevel=0.015)
        join(f"part.brake.{axle}.{side}", [disc, caliper])


# ---------------------------------------------------------------- the machinery

# Engine: transverse, in the nose on the car's right; gearbox beside it on the left.
ENGINE = (0.72, -0.20)
ex, ey = ENGINE
parts = [
    box("e", (0.30, 0.46, 0.30), (ex, ey, 0.46), bevel=0.02),                      # block
    box("e", (0.27, 0.48, 0.13), (ex + 0.02, ey, 0.675), bevel=0.025, rot=(0, 0.12, 0)),   # head
    box("e", (0.24, 0.42, 0.05), (ex + 0.03, ey, 0.765), bevel=0.02, rot=(0, 0.12, 0)),    # cover
    box("e", (0.26, 0.38, 0.09), (ex, ey, 0.275), bevel=0.03),                     # sump
    cylinder("e", 0.075, 0.03, (ex, ey - 0.25, 0.37), bevel=0.005),                # crank pulley
    cylinder("e", 0.05, 0.03, (ex - 0.16, ey - 0.25, 0.50), bevel=0.005),
]
for k in range(4):  # inlet runners, toward the front of the car
    y = ey - 0.165 + k * 0.11
    parts.append(tube("e", [(ex - 0.10, y, 0.66), (ex - 0.21, y, 0.68), (ex - 0.25, y, 0.60), (ex - 0.22, y, 0.52)], 0.021, "part"))
parts.append(cylinder("e", 0.05, 0.42, (ex - 0.235, ey, 0.53), bevel=0.02))
join("part.engine", parts)

turbo = [
    cylinder("t", 0.072, 0.055, (ex + 0.225, ey + 0.03, 0.63), bevel=0.018),
    cylinder("t", 0.062, 0.06, (ex + 0.225, ey - 0.075, 0.63), bevel=0.018),
    cylinder("t", 0.03, 0.12, (ex + 0.225, ey - 0.02, 0.63)),
    tube("t", [(ex + 0.225, ey - 0.10, 0.63), (ex + 0.23, ey - 0.27, 0.60), (ex + 0.10, ey - 0.42, 0.45), (ex - 0.30, ey - 0.42, 0.36), (0.36, -0.36, 0.38)], 0.028, "part"),
    tube("t", [(0.36, 0.34, 0.40), (0.42, 0.42, 0.52), (ex - 0.22, ey + 0.42, 0.60), (ex - 0.235, ey + 0.24, 0.53)], 0.028, "part"),
]
join("part.turbo", turbo)

gx, gy = ex + 0.01, 0.20
gear = [
    cylinder("g", 0.165, 0.13, (gx, gy - 0.10, 0.42), bevel=0.03),
    cylinder("g", 0.125, 0.26, (gx, gy + 0.08, 0.42), bevel=0.04),
    cylinder("g", 0.10, 0.20, (gx + 0.17, gy - 0.02, 0.33), bevel=0.03),
    box("g", (0.12, 0.24, 0.24), (gx - 0.17, gy + 0.06, 0.43), bevel=0.025),        # mechatronic
]
join("part.gearbox", gear)
for s, y0 in ((1, gy + 0.10), (-1, gy - 0.12)):
    tube(f"part.driveshaft.{'left' if s == 1 else 'right'}", [(gx + 0.17, y0, 0.33), (FRONT_AXLE, s * 0.70, WHEEL_R)], 0.016, "part", smooth=False)

join("part.radiator", [
    box("r", (0.035, 1.06, 0.40), (0.30, 0, 0.47), bevel=0.01),
    box("r", (0.03, 0.98, 0.34), (0.25, 0, 0.45), bevel=0.01),
    tube("r", [(0.31, -0.45, 0.62), (0.42, -0.42, 0.70), (0.55, 0.06, 0.70), (0.66, 0.07, 0.66)], 0.019, "part"),
    tube("r", [(0.31, 0.45, 0.31), (0.42, 0.40, 0.30), (0.50, 0.05, 0.34), (0.60, 0.0, 0.42)], 0.019, "part"),
])

cat = [
    cylinder("x", 0.068, 0.20, (ex + 0.33, ey + 0.02, 0.50), axis="z", bevel=0.03),
    tube("x", [(ex + 0.225, ey + 0.06, 0.63), (ex + 0.30, ey + 0.06, 0.66), (ex + 0.33, ey + 0.02, 0.60)], 0.034, "part"),
    tube("x", [(ex + 0.33, ey + 0.02, 0.41), (ex + 0.36, ey + 0.05, 0.27), (1.35, 0.0, 0.22), (2.60, 0.0, 0.22), (3.10, 0.05, 0.23),
               (3.55, 0.28, 0.33), (3.95, 0.38, 0.30)], 0.028, "part"),
    cylinder("x", 0.085, 0.42, (2.15, 0.0, 0.235), axis="x", bevel=0.04),
    box("x", (0.24, 0.62, 0.15), (4.12, 0.12, 0.33), bevel=0.05),
]
join("part.exhaust", cat)
box("part.tank", (0.46, 1.02, 0.20), (3.05, 0.0, 0.33), bevel=0.06)
box("part.battery", (0.18, 0.26, 0.19), (0.66, 0.60, 0.66), bevel=0.012)
join("part.seats", [
    o for x in (2.05, 2.95) for y in (0.36, -0.36) for o in (
        box("q", (0.48, 0.46, 0.13), (x, y, 0.45), bevel=0.05),
        box("q", (0.13, 0.44, 0.60), (x + 0.27, y, 0.76), bevel=0.05, rot=(0, 0.25, 0)),
        box("q", (0.08, 0.24, 0.15), (x + 0.375, y, 1.13), bevel=0.035, rot=(0, 0.2, 0)),
    )
])
wheel_ring = [(1.78 + 0.075 * math.sin(a) * 0.9, -0.36 + 0.18 * math.cos(a), 0.87 + 0.165 * math.sin(a)) for a in [i * math.tau / 40 for i in range(41)]]
join("part.cabin", [tube("c", wheel_ring, 0.013, "part", smooth=False), box("c", (0.22, 1.34, 0.17), (1.55, 0, 0.88), bevel=0.05)])


# ---------------------------------------------------------------- controllers, sensors and cables

UNITS = {
    "unit.J623": ((0.10, 0.17, 0.12), (1.02, 0.42, 0.79)),
    "unit.J743": ((0.05, 0.16, 0.12), (gx - 0.245, gy + 0.06, 0.45)),
    "unit.J104": ((0.10, 0.12, 0.10), (1.10, -0.55, 0.66)),
    "unit.J533": ((0.09, 0.12, 0.035), (1.52, -0.30, 0.72)),
    "unit.J285": ((0.05, 0.30, 0.12), (1.60, -0.36, 0.96)),
    "unit.obd": ((0.04, 0.06, 0.03), (1.66, -0.55, 0.56)),
}
for name, (size, at) in UNITS.items():
    box(name, size, at, "unit", 0.01)

SENSORS = {
    "sensor.G28": (ex + 0.15, 0.06, 0.40),
    "sensor.G40": (ex + 0.02, ey + 0.25, 0.70),
    "sensor.G61": (ex - 0.16, ey + 0.02, 0.50),
    "sensor.G62": (ex + 0.05, ey + 0.26, 0.655),
    "sensor.G83": (0.33, 0.47, 0.33),
    "sensor.G71": (ex - 0.24, ey + 0.10, 0.585),
    "sensor.G31": (0.44, 0.38, 0.55),
    "sensor.G39": (ex + 0.25, ey + 0.03, 0.705),
    "sensor.G130": (ex + 0.38, ey + 0.05, 0.38),
    "sensor.G247": (ex - 0.14, ey - 0.15, 0.62),
    "sensor.G266": (ex, ey + 0.05, 0.225),
    "sensor.G182": (gx - 0.10, gy - 0.10, 0.56),
    "sensor.G617": (gx - 0.18, gy + 0.02, 0.56),
    "sensor.G270": (gx - 0.18, gy + 0.13, 0.33),
    "sensor.J367": (0.60, 0.53, 0.77),
    "sensor.G47": (FRONT_AXLE + 0.05, 0.665, WHEEL_R + 0.07),
    "sensor.G45": (FRONT_AXLE + 0.05, -0.665, WHEEL_R + 0.07),
    "sensor.G46": (REAR_AXLE - 0.05, 0.665, WHEEL_R + 0.07),
    "sensor.G44": (REAR_AXLE - 0.05, -0.665, WHEEL_R + 0.07),
}
for name, at in SENSORS.items():
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.017)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    for p in me.polygons:
        p.use_smooth = True
    add(name, me, "sensor").location = at


WIRES = {}


def spline(points, per=10):
    """The cable's centre line: the same clamped quadratic B-spline Blender drew."""
    n, k = len(points), min(3, len(points))
    knots = [0.0] * k + [float(i) for i in range(1, n - k + 1)] + [float(n - k + 1)] * k

    def basis(i, d, t):
        if d == 1:
            return 1.0 if knots[i] <= t < knots[i + 1] or (t == knots[-1] and knots[i] < knots[i + 1] == t) else 0.0
        a = knots[i + d - 1] - knots[i]
        b = knots[i + d] - knots[i + 1]
        return ((t - knots[i]) / a * basis(i, d - 1, t) if a else 0) + ((knots[i + d] - t) / b * basis(i + 1, d - 1, t) if b else 0)

    steps = per * (n - 1)
    out = []
    for s in range(steps + 1):
        t = knots[-1] * s / steps
        w = [basis(i, k, t) for i in range(n)]
        out.append(app_point([sum(w[i] * points[i][c] for i in range(n)) for c in range(3)]))
    return out


def app_point(p):
    """Blender's axes to the app's: y up, the nose toward -x."""
    return [round(p[0], 4), round(p[2], 4), round(-p[1], 4)]


def centre(name):
    return UNITS[name][1] if name in UNITS else SENSORS[name]


def wire(name, a, b, via=()):
    ob = tube(f"wire.{name}", [centre(a), *via, centre(b)], 0.006, "wire", res=8)
    WIRES[name] = {"from": a, "to": b, "path": spline([centre(a), *via, centre(b)])}


rail = (0.98, 0.10, 0.84)
for code in ("G28", "G40", "G61", "G62", "G71", "G39", "G130", "G247", "G266"):
    x, y, z = SENSORS[f"sensor.{code}"]
    lift = [(x, y, 0.80)] if z > 0.55 else [(x + 0.02, y, z + 0.12), (x + 0.04, y + 0.04, 0.80)]
    if code in ("G61", "G71", "G247"):
        lift = [(x - 0.05, y, z + 0.10), (x + 0.02, y + 0.03, 0.82)]
    wire(code, f"sensor.{code}", "unit.J623", [*lift, rail])
wire("G83", "sensor.G83", "unit.J623", [(0.36, 0.52, 0.55), (0.44, 0.50, 0.80), (0.85, 0.48, 0.84)])
wire("G31", "sensor.G31", "unit.J623", [(0.46, 0.44, 0.72), (0.60, 0.46, 0.84), (0.88, 0.44, 0.84)])
wire("G182", "sensor.G182", "unit.J743", [(gx - 0.16, gy - 0.08, 0.61), (gx - 0.24, gy, 0.57)])
wire("G617", "sensor.G617", "unit.J743", [(gx - 0.22, gy + 0.03, 0.54)])
wire("G270", "sensor.G270", "unit.J743", [(gx - 0.23, gy + 0.12, 0.36)])
wire("G47", "sensor.G47", "unit.J104", [(0.98, 0.58, 0.52), (1.16, 0.50, 0.70), (1.18, 0.0, 0.76), (1.16, -0.40, 0.72)])
wire("G45", "sensor.G45", "unit.J104", [(0.99, -0.60, 0.50), (1.06, -0.58, 0.60)])
wire("G46", "sensor.G46", "unit.J104", [(3.46, 0.62, 0.44), (3.20, 0.66, 0.25), (1.60, 0.66, 0.24), (1.28, 0.50, 0.45), (1.22, 0.0, 0.68), (1.17, -0.45, 0.70)])
wire("G44", "sensor.G44", "unit.J104", [(3.46, -0.62, 0.44), (3.20, -0.66, 0.25), (1.60, -0.66, 0.24), (1.28, -0.62, 0.45)])
wire("J367", "sensor.J367", "unit.J533", [(0.72, 0.52, 0.83), (1.10, 0.36, 0.86), (1.34, 0.0, 0.80), (1.46, -0.22, 0.74)])
wire("J623", "unit.J623", "unit.J533", [(1.16, 0.34, 0.84), (1.34, 0.05, 0.84), (1.46, -0.20, 0.76)])
wire("J743", "unit.J743", "unit.J533", [(gx - 0.27, gy + 0.10, 0.62), (0.70, 0.36, 0.84), (1.12, 0.24, 0.87), (1.34, 0.0, 0.86), (1.46, -0.22, 0.76)])
wire("J104", "unit.J104", "unit.J533", [(1.20, -0.50, 0.74), (1.36, -0.38, 0.78)])
wire("J285", "unit.J533", "unit.J285", [(1.54, -0.32, 0.82)])
wire("obd", "unit.J533", "unit.obd", [(1.55, -0.42, 0.66), (1.62, -0.52, 0.62)])

tris = sum(len(p.vertices) - 2 for o in scene.objects if o.type == "MESH" for p in o.data.polygons)
print(f"objects {len(scene.objects)} triangles {tris}")
OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.with_suffix(".json").write_text(json.dumps({
    "sensors": {k.removeprefix("sensor."): app_point(v) for k, v in SENSORS.items()},
    "units": {k.removeprefix("unit."): app_point(at) for k, (_, at) in UNITS.items()},
    "wires": {k: {"from": w["from"].split(".")[1], "to": w["to"].split(".")[1], "path": w["path"]} for k, w in WIRES.items()},
}, separators=(",", ":")) + "\n")
bpy.ops.wm.usd_export(filepath=str(OUT), export_materials=False, export_uvmaps=False, export_normals=True,
                      convert_orientation=True, export_global_up_selection="Y", export_global_forward_selection="NEGATIVE_Z")

# ---------------------------------------------------------------- previews

if PREVIEW:
    PREVIEW.mkdir(parents=True, exist_ok=True)
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.05, 0.055, 1)
    for at, power, size in (((1, 4, 4), 260, 4), ((5, -4, 3), 160, 3), ((-2, 0, 3), 120, 3), ((2.3, 0, 5), 160, 3)):
        l = bpy.data.lights.new("l", "AREA")
        l.energy, l.size = power, size
        o = bpy.data.objects.new("l", l)
        scene.collection.objects.link(o)
        o.location = at
        o.rotation_euler = (Vector((2.3, 0, 0.6)) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    cam = bpy.data.cameras.new("c")
    cam.lens = 60
    co = bpy.data.objects.new("c", cam)
    scene.collection.objects.link(co)
    scene.camera = co
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = 1200, 620
    shots = {"side": (2.33, 9.5, 0.9), "front34": (-4.2, 5.2, 2.0), "rear34": (9.2, 5.0, 2.2), "front": (-7, 0, 0.9), "top": (2.33, 0.01, 10.5)}
    for name, at in shots.items():
        co.location = at
        co.rotation_euler = (Vector((2.33, 0, 0.68)) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = str(PREVIEW / f"{name}.png")
        bpy.ops.render.render(write_still=True)
    for n in ("body", "glass", "well"):
        bpy.data.objects[n].hide_render = True
    for name in ("front34", "top"):
        at = shots[name]
        co.location = at
        co.rotation_euler = (Vector((1.6, 0, 0.6)) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        cam.lens = 85
        scene.render.filepath = str(PREVIEW / f"inside-{name}.png")
        bpy.ops.render.render(write_still=True)
