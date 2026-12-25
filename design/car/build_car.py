"""Builds Maya's 3D car in Blender: python-only, so the model is reviewable and repeatable.

    Blender --background --factory-startup --python design/car/build_car.py -- OUT.usdz [PREVIEW_DIR]

Writes OUT.usdz and, beside it, OUT.json: where each sensor and controller is and the path of
each cable, which the app draws over the model.

An Octavia III liftback as built from 2017 to 2020, with the Laurin & Klement wheels. Its outlines were
read off photographs and scaled to the published length, width, height and wheelbase. It is not a CAD
model and nothing in it was measured on the owner's car. Units are metres; x runs from the nose to the tail, y to the
car's left, z up. Object names are the contract with the app (`CarSensor.code`):
body, glass, dark, lamp, light, seam, trim, well, wheel.*, rim.*, part.*, unit.*, sensor.*, and wire.*.
"""
import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np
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
    "body": material("body", (0.30, 0.28, 0.25), 1, 0.5, 0.32),
    "glass": material("glass", (0.02, 0.02, 0.025), 1, 0.2, 0.08),
    "trim": material("trim", (0.75, 0.72, 0.66), 1, 0.9, 0.3),
    "dark": material("dark", (0.012, 0.012, 0.013), 1, 0.1, 0.45),
    "seam": material("seam", (0.01, 0.01, 0.01), 1, 0, 0.6),
    "lamp": material("lamp", (0.06, 0.06, 0.065), 1, 0.3, 0.08),
    "light": material("light", (0.85, 0.84, 0.80), 1, 0.1, 0.25),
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

# The shell is where five surfaces meet: the top, the side, the nose, the tail and the floor.
# Each is a table read off photographs of a 2017 to 2020 Octavia liftback, scaled to its published
# length, width, height and wheelbase. Metres; x from the nose, y from the middle, z from the road.

def curve(points, ease=0.0):
    """A table as a function. `ease` rounds its corners off over about that distance."""
    xs = np.linspace(points[0][0], points[-1][0], 1600)
    ys = np.array([lerp_table(points, x) for x in xs])
    if ease:
        k = max(1, int(ease / (xs[1] - xs[0])))
        for _ in range(3):
            ys = np.convolve(np.pad(ys, k, mode="edge"), np.ones(2 * k + 1) / (2 * k + 1), mode="valid")
    return lambda v: np.interp(v, xs, ys)


TOP = curve([(-0.30, 0.655), (0.0, 0.715), (0.10, 0.765), (0.36, 0.858), (0.66, 0.925), (0.92, 0.968), (1.15, 0.995), (1.30, 1.055),
             (1.685, 1.243), (1.94, 1.358), (2.13, 1.415), (2.37, 1.448), (2.72, 1.461), (3.10, 1.446), (3.47, 1.395),
             (3.82, 1.278), (4.10, 1.160), (4.27, 1.098), (4.46, 1.072), (4.60, 1.062), (4.90, 1.02)], 0.03)
CROWN = curve([(0.0, 0.10), (0.5, 0.155), (1.1, 0.13), (1.5, 0.11), (2.0, 0.12), (3.2, 0.12), (3.9, 0.10), (4.3, 0.06), (4.7, 0.07)])
SCREEN = curve([(0.6, 0.0), (1.1, 0.27), (1.6, 0.27), (2.1, 0.10), (3.2, -0.05), (3.7, -0.20), (4.3, -0.20), (4.6, 0.0)])
WIDTH = curve([(0.0, 0.80), (0.35, 0.858), (0.90, 0.893), (1.5, 0.896), (2.4, 0.905), (3.58, 0.907), (4.1, 0.885), (4.4, 0.855), (4.7, 0.81)])
SHOULDER = curve([(0.0, 0.735), (0.53, 0.772), (1.4, 0.838), (2.5, 0.868), (3.5, 0.895), (4.27, 0.925), (4.7, 0.935)])
BELT = curve([(0.0, 0.86), (1.1, 0.885), (1.41, 0.905), (2.47, 0.952), (3.42, 0.985), (4.3, 1.02), (4.7, 1.03)])
SIDE = curve([(0.0, -0.070), (0.10, -0.030), (0.27, -0.004), (0.335, -0.016), (0.65, -0.017), (0.88, -0.010), (1.0, 0.0)])
NOSE = curve([(0.10, 0.10), (0.18, 0.035), (0.215, 0.0), (0.25, 0.012), (0.40, 0.014), (0.45, 0.004), (0.52, 0.012), (0.62, 0.032), (0.72, 0.066), (0.80, 0.12), (1.5, 0.75)], 0.012)
NOSE_PLAN = curve([(-0.10, 0.003), (0.0, 0.0), (0.10, 0.003), (0.20, 0.014), (0.35, 0.045), (0.45, 0.082), (0.55, 0.142), (0.65, 0.228), (0.74, 0.335), (0.82, 0.465), (0.90, 0.66), (1.2, 1.6)])
TAIL = curve([(0.10, 4.45), (0.24, 4.56), (0.31, 4.635), (0.42, 4.668), (0.55, 4.670), (0.615, 4.655), (0.640, 4.612), (0.74, 4.602), (0.82, 4.575),
              (0.93, 4.560), (1.03, 4.585), (1.06, 4.590), (1.5, 4.55)], 0.006)
TAIL_PLAN = curve([(-0.10, 0.0015), (0.0, 0.0), (0.10, 0.0015), (0.30, 0.014), (0.50, 0.050), (0.62, 0.092), (0.72, 0.152), (0.80, 0.235), (0.86, 0.345), (0.91, 0.52), (1.2, 1.6)])
FLOOR = curve([(0.0, 0.205), (0.35, 0.175), (3.9, 0.175), (4.35, 0.215), (4.67, 0.285)])
ARCH_R = 0.352
ARCH_Z = WHEEL_R + 0.004


def bonnet_edge(x):
    return np.interp(x, [0.0, 0.25, 1.2], [0.30, 0.40, 0.60])


def top_z(x, y):
    y = np.abs(y)
    x = x - SCREEN(x) * y**2
    raised = 0.011 / (1 + np.exp((y - bonnet_edge(x)) / 0.010)) * np.clip((1.20 - x) / 0.25, 0, 1) * np.clip((x - 0.05) / 0.2, 0, 1)
    return TOP(x) - CROWN(x) * y**2 + raised


def side_y(x, z):
    shoulder, belt, wide = SHOULDER(x), BELT(x), WIDTH(x)
    low = SIDE((z - 0.175) / (shoulder - 0.175))
    span = belt - shoulder
    v = np.clip((z - shoulder) / span, 0, 1)
    high = -0.045 * v**1.25
    up = np.maximum(z - belt, 0)
    cabin = -0.010 * np.clip(up / 0.012, 0, 1) - 0.44 * up - 0.34 * up**2
    out = wide + np.where(z < shoulder, low, high + cabin)
    for ax in (FRONT_AXLE, REAR_AXLE):  # a lip round each wheel
        r = np.hypot(x - ax, z - ARCH_Z)
        out = out + 0.011 * np.exp(-((np.maximum(r, ARCH_R + 0.014) - ARCH_R - 0.014) / 0.060) ** 2)
    return out


def nose_x(y, z):
    return NOSE(z) + NOSE_PLAN(np.abs(y))


def tail_x(y, z):
    return TAIL(z) - TAIL_PLAN(np.abs(y))


def soft_max(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.maximum(a, b) + h * h * k * 0.25


def slope(f, a, b, e=0.004):
    return np.sqrt(1 + ((f(a + e, b) - f(a - e, b)) / (2 * e)) ** 2 + ((f(a, b + e) - f(a, b - e)) / (2 * e)) ** 2)


def outside(p):
    """How far a point is outside the shell: below zero is inside."""
    x, y, z = p[..., 0], np.abs(p[..., 1]), p[..., 2]
    top = (z - top_z(x, y)) / slope(top_z, x, y)
    side = (y - side_y(x, z)) / slope(side_y, x, z)
    nose = (nose_x(y, z) - x) / slope(nose_x, y, z)
    tail = (x - tail_x(y, z)) / slope(tail_x, y, z)
    d = soft_max(top, side, np.interp(x, [0.2, 1.2, 1.7, 3.6, 4.2], [0.05, 0.05, 0.085, 0.085, 0.045]))
    d = soft_max(d, nose, 0.035)
    d = soft_max(d, tail, 0.022)
    return soft_max(d, FLOOR(x) - z, 0.05)


def normals_at(p, e=0.003):
    n = np.stack([outside(p + np.eye(3)[c] * e) - outside(p - np.eye(3)[c] * e) for c in range(3)], -1)
    return n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)


def cast(origin, direction, far=2.2):
    lo, hi = np.zeros(origin.shape[:-1]), np.full(origin.shape[:-1], far)
    for _ in range(26):
        mid = (lo + hi) / 2
        inside = outside(origin + direction * mid[..., None]) < 0
        lo, hi = np.where(inside, mid, lo), np.where(inside, hi, mid)
    return origin + direction * lo[..., None]


def build_shell():
    """Rays from a line down the middle of the car out to the shell, so the mesh follows the body evenly."""
    a, b, z0 = 0.95, 3.75, 0.60
    turns = 40
    xs = np.concatenate([np.full(turns, a), np.linspace(a, b, 104), np.full(turns, b)])
    phi = np.concatenate([-np.pi / 2 * np.linspace(1, 1 / turns, turns), np.zeros(104), np.pi / 2 * np.linspace(1 / turns, 1, turns)])
    # Rows gather on the shoulder and the window line, so both stay crisp.
    marks = []
    for x in np.clip(xs, a, b):
        t = math.atan2(SHOULDER(x) - z0, WIDTH(x))
        w = math.atan2(BELT(x) - z0, WIDTH(x) - 0.045)
        marks.append(np.concatenate([np.linspace(-np.pi / 2, -0.55, 9)[:-1], np.linspace(-0.55, t, 34)[:-1], np.linspace(t, w, 6)[:-1],
                                     np.linspace(w, np.pi / 2, 44)]))
    th = np.array(marks)
    ring = np.stack([np.sin(phi)[:, None] * np.ones_like(th), np.cos(phi)[:, None] * np.cos(th), np.cos(phi)[:, None] * np.sin(th)], -1)
    origin = np.zeros_like(ring)
    origin[..., 0], origin[..., 2] = xs[:, None], z0
    grid = cast(origin, ring)
    n, m = th.shape
    bm = bmesh.new()
    pole = {0: bm.verts.new(grid[0, m // 2] * [1, 0, 1]), n - 1: bm.verts.new(grid[-1, m // 2] * [1, 0, 1])}
    vert = {}
    for i in range(1, n - 1):
        for j in range(m):
            for s in (1, -1):
                if j in (0, m - 1) and s == -1:
                    vert[i, j, s] = vert[i, j, 1]
                else:
                    x, y, z = grid[i, j]
                    vert[i, j, s] = bm.verts.new((x, 0 if j in (0, m - 1) else y * s, z))
    for i in range(n - 1):
        for j in range(m - 1):
            for s in (1, -1):
                q = [vert.get((u, v, s), pole.get(u)) for u, v in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))]
                q = list(dict.fromkeys(q))
                if len(q) > 2:
                    bm.faces.new(q)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("shell")
    bm.to_mesh(me)
    return add("shell", me, "body")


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


shell = build_shell()
BVH = BVHTree.FromObject(shell, bpy.context.evaluated_depsgraph_get())

# Wheel arches, cut from the finished surface.
for x in (FRONT_AXLE, REAR_AXLE):
    for s in (1, -1):
        cut = cylinder("cut", ARCH_R, 0.46, (x, s * 0.82, ARCH_Z), seg=72)
        bpy.context.view_layer.update()
        mod = shell.modifiers.new("arch", "BOOLEAN")
        mod.operation, mod.object, mod.solver = "DIFFERENCE", cut, "EXACT"
        apply_all(shell)
        bpy.data.objects.remove(cut)


# ---------------------------------------------------------------- panels cut out of the shell

def clip(poly, a, b):
    """The part of a polygon to the left of the line from a to b."""
    def side(p):
        return (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])
    out = []
    for p, q in zip(poly, poly[1:] + poly[:1]):
        sp, sq = side(p), side(q)
        if sp >= 0:
            out.append(p)
        if sp * sq < 0:
            t = sp / (sp - sq)
            out.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return out


def inset(poly, d):
    """The polygon drawn d further in. Works whichever way round it runs."""
    area = sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(poly, poly[1:] + poly[:1]))
    turn = 1 if area > 0 else -1
    edges = []
    for p, q in zip(poly, poly[1:] + poly[:1]):
        k = d * turn / math.dist(p, q)
        n = (-(q[1] - p[1]) * k, (q[0] - p[0]) * k)
        edges.append(((p[0] + n[0], p[1] + n[1]), (q[0] - p[0], q[1] - p[1])))
    out = []
    for (p, u), (q, v) in zip(edges[-1:] + edges[:-1], edges):
        cross = u[0] * v[1] - u[1] * v[0]
        if abs(cross) < 1e-9:
            out.append(q)
            continue
        t = ((q[0] - p[0]) * v[1] - (q[1] - p[1]) * v[0]) / cross
        out.append((p[0] + u[0] * t, p[1] + u[1] * t))
    return out


def contains(poly, p):
    inside = False
    for (x0, y0), (x1, y1) in zip(poly, poly[1:] + poly[:1]):
        if (y0 > p[1]) != (y1 > p[1]) and p[0] < (x1 - x0) * (p[1] - y0) / (y1 - y0) + x0:
            inside = not inside
    return inside


def across(half):
    """A shape drawn on the car's left as (y, z), closed over the middle."""
    return half + [(-y, z) for y, z in reversed(half) if y > 0]


# view: which two axes the shape is drawn in, the axis it is cut along, and the faces it may touch.
VIEWS = {
    "left": ((0, 2), 1, lambda c, n: c.y > 0.3 and n.y > 0.1),
    "right": ((0, 2), 1, lambda c, n: c.y < -0.3 and n.y < -0.1),
    "front": ((1, 2), 0, lambda c, n: c.x < 0.8 and n.x < -0.02),
    "rear": ((1, 2), 0, lambda c, n: c.x > 4.0 and n.x > 0.02),
    "top": ((0, 1), 2, lambda c, n: c.z > 0.9 and n.z > 0.15),
}

# Side windows: the outline with its chrome, and the panes inside it.
WINDOW_TOP = [(1.405, 0.917), (1.55, 1.015), (1.715, 1.122), (1.88, 1.210), (2.04, 1.276), (2.20, 1.314), (2.368, 1.340), (2.55, 1.354),
              (2.776, 1.356), (2.98, 1.346), (3.184, 1.320), (3.33, 1.282), (3.47, 1.222), (3.565, 1.144)]
WINDOWS = [(1.405, 0.917), (2.47, 0.967), (3.40, 0.998), (3.485, 1.030)] + [
    (float(x), lerp_table(WINDOW_TOP, x)) for x in np.linspace(3.565, 1.50, 22)]
PANE = inset(WINDOWS, 0.017)
PANES = [
    clip(PANE, (2.470, 0.9), (2.500, 1.4)),
    clip(clip(PANE, (2.560, 1.4), (2.530, 0.9)), (3.165, 0.9), (3.215, 1.4)),
    clip(PANE, (3.240, 1.4), (3.190, 0.9)),
]
SCREEN_FRONT = [(1.185, 0), (1.21, 0.30), (1.27, 0.55), (1.335, 0.705), (1.42, 0.725), (1.72, 0.640), (2.00, 0.560), (2.03, 0.50), (2.005, 0.25), (2.0, 0)]
SCREEN_REAR = [(3.53, 0), (3.52, 0.25), (3.49, 0.47), (3.52, 0.525), (3.85, 0.585), (4.12, 0.635), (4.19, 0.61), (4.245, 0.40), (4.268, 0)]
GRILLE = [(0, 0.702), (0.055, 0.707), (0.115, 0.742), (0.405, 0.732), (0.425, 0.715), (0.350, 0.548), (0.325, 0.532), (0, 0.522)]
LAMP_IN = [(0.452, 0.730), (0.578, 0.742), (0.522, 0.634), (0.378, 0.566)]
LAMP_OUT = [(0.596, 0.744), (0.832, 0.774), (0.800, 0.640), (0.542, 0.634)]
INTAKE = [(0, 0.395), (0.50, 0.402), (0.755, 0.420), (0.735, 0.300), (0.60, 0.262), (0, 0.250)]
FOG = [(0.505, 0.392), (0.745, 0.408), (0.735, 0.345), (0.555, 0.338)]
TAIL_LAMP = [(0.545, 0.922), (0.838, 0.940), (0.812, 0.738), (0.520, 0.742)]
REFLECTOR = [(0.49, 0.385), (0.775, 0.412), (0.765, 0.380), (0.49, 0.355)]
DIFFUSER = [(0, 0.335), (0.49, 0.335), (0.62, 0.262), (0.60, 0.20), (0, 0.20)]


def mirrored(half):
    return [(y * -1, z) for y, z in half]


# (view, outline, kind). Later ones win, so a pane sits inside its frame.
CUTS = [("left", WINDOWS, "dark"), ("right", WINDOWS, "dark")]
CUTS += [(side, p, "glass") for p in PANES for side in ("left", "right")]
CUTS += [("top", s + [(x, -y) for x, y in reversed(s) if y], "glass") for s in (SCREEN_FRONT, SCREEN_REAR)]
CUTS += [("front", across(GRILLE), "grille"), ("front", across(INTAKE), "intake"), ("rear", across(DIFFUSER), "dark")]
for half, view, kind in ((LAMP_IN, "front", "lamp"), (LAMP_OUT, "front", "lamp"), (FOG, "front", "lamp"), (TAIL_LAMP, "rear", "lamp"), (REFLECTOR, "rear", "lamp")):
    CUTS += [(view, half, kind), (view, mirrored(half), kind)]
# Folds in the nose and tail. The mesh gets an edge along each side of one, so it stays straight.
FOLDS = [("rear", [(0, z), (0.30, z - 0.006), (0.55, z - 0.021), (0.72, z - 0.036), (0.84, z - 0.050)]) for z in (1.078, 1.064, 1.050, 1.034)]
FOLDS += [("rear", [(0, z), (0.90, z)]) for z in (0.655, 0.640, 0.628, 0.612, 0.310, 0.290)]
FOLDS += [("front", [(0, z), (0.88, z)]) for z in (0.265, 0.250, 0.232, 0.215, 0.198, 0.182)]
FOLDS += [("front", [(0, z), (0.42, z - 0.004), (0.80, z + 0.016)]) for z in (0.800, 0.782, 0.766, 0.750)]
KINDS = ["body", "well", "glass", "dark", "grille", "intake", "lamp"]


def cut_panels(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for f in bm.faces:
        f.material_index = 0
        c = f.calc_center_median()
        for x in (FRONT_AXLE, REAR_AXLE):
            if math.hypot(c.x - x, c.z - ARCH_Z) < ARCH_R + 0.001 and (abs(c.y) < 0.62 or abs(f.normal.y) < 0.05) and abs(outside(np.array(c))) > 0.004:
                f.material_index = 1
    def cut_along(view, p, q):
        (u, v), along, allowed = VIEWS[view]
        length = math.dist(p, q)
        d = ((q[0] - p[0]) / length, (q[1] - p[1]) / length)
        near = []
        for f in bm.faces:
            if f.material_index == 1:
                continue
            c = f.calc_center_median()
            w = (c[u] - p[0], c[v] - p[1])
            t = w[0] * d[0] + w[1] * d[1]
            if abs(w[0] * d[1] - w[1] * d[0]) < 0.05 and -0.05 < t < length + 0.05 and allowed(c, f.normal):
                near.append(f)
        geom = list({e for f in near for e in (*f.verts, *f.edges)}) + near
        co, no = [0.0] * 3, [0.0] * 3
        co[u], co[v], no[u], no[v] = p[0], p[1], -d[1], d[0]
        done = bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=co, plane_no=no)
        return [g for g in done["geom_cut"] if isinstance(g, bmesh.types.BMVert)]

    for view, path in FOLDS:
        for sign in (1, -1):
            for p, q in zip(path, path[1:]):
                new = cut_along(view, (p[0] * sign, p[1]), (q[0] * sign, q[1]))
                if new:  # a cut lands on the flat of a face: lift it back to the surface
                    at = np.array([v.co for v in new])
                    far = np.where(at[:, :1] < 2, 1.0, -1.0) * [[1, 0, 0]]
                    for v, c in zip(new, cast(at + far * 0.15, -far, 0.3)):
                        v.co = c
    for view, poly, kind in CUTS:
        (u, v), along, allowed = VIEWS[view]
        for p, q in zip(poly, poly[1:] + poly[:1]):
            cut_along(view, p, q)
        bm.normal_update()
        for f in bm.faces:
            c = f.calc_center_median()
            if f.material_index != 1 and allowed(c, f.normal) and contains(poly, (c[u], c[v])):
                f.material_index = KINDS.index(kind)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    return bm


def shade(me, smooth=lambda p: True):
    """Normals from the drawn surface itself, so a cut never dents the reflection."""
    if not me.vertices:
        return
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    n = normals_at(co.reshape(-1, 3))
    loops = []
    for p in me.polygons:
        p.use_smooth = True
        loops += [tuple(n[v]) if smooth(p) else tuple(p.normal) for v in p.vertices]
    me.normals_split_custom_set(loops)


def panel(source, kind, name, mat, sink=(0, 0, 0), into=0.0):
    """One kind of panel as its own object, set back along `sink`, or `into` the body, with walls round it."""
    bm = source.copy()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != KINDS.index(kind)], context="FACES")
    edge = [e for e in bm.edges if len(e.link_faces) == 1]
    deep = any(sink)
    walls = [([v.co.copy() for v in e.verts]) for e in edge] if deep else []
    if into:
        n = normals_at(np.array([v.co for v in bm.verts]))
        for v, d in zip(bm.verts, n):
            v.co -= Vector(d) * into
    for v in bm.verts:
        v.co += Vector(sink)
    for f in bm.faces:
        f.material_index = 0
    for a, b in walls:
        bm.faces.new([bm.verts.new(p) for p in (a, b, b + Vector(sink), a + Vector(sink))]).material_index = 1
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    if kind != "well":
        shade(me, lambda p: p.material_index == 0)
    for p in me.polygons:
        p.material_index = 0
    return add(name, me, mat)


source = cut_panels(shell)
bpy.data.objects.remove(shell)
body = [panel(source, "body", "body", "body")]
panel(source, "well", "well", "dark")
panel(source, "glass", "glass", "glass", into=0.004)
dark = [panel(source, "dark", "dark", "dark", into=0.002), panel(source, "grille", "grille", "dark", (0.055, 0, 0)),
        panel(source, "intake", "intake", "dark", (0.045, 0, 0))]
panel(source, "lamp", "lamp", "lamp", into=0.003)
source.free()


# ---------------------------------------------------------------- lines on the body

def project(points, view, off=0.0, step=0.016):
    """Lays a drawn polyline on the body. `view`: 'side' (x, z), 'front'/'rear' (y, z), 'top' (x, y)."""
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
        if normal.dot(direction) > 0:
            normal = -normal
        run.append(tuple(hit + normal * off))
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


LINES = {"trim": [], "seam": [], "light": []}


def line(points, view, r=0.0022, mat="seam", mirror=True, corner=0.0, closed=False, off=0.0):
    pts = round_corners(points, corner, closed=closed) if corner else (points + points[:1] if closed else points)
    for run in project(pts, view, off or 0.0008):
        LINES[mat].append(tube("l", run, r, mat, smooth=False))
        if mirror:
            LINES[mat].append(tube("l", [(x, -y, z) for x, y, z in run], r, mat, smooth=False))


# Doors.
line([(1.385, 0.90), (1.352, 0.72), (1.375, 0.36), (1.42, 0.275), (2.36, 0.275), (2.415, 0.33), (2.465, 0.965)], "side", corner=0.05)
line([(2.415, 0.33), (2.45, 0.275), (3.07, 0.275), (3.17, 0.36), (3.26, 0.55), (3.42, 0.74), (3.52, 0.93), (3.565, 1.144)], "side", corner=0.07)
line([(1.30, 0.225), (3.18, 0.225)], "side")
# Bonnet, bumpers, tailgate, fuel flap.
line([(0.0, 0.757), (0.42, 0.752), (0.60, 0.752)], "front")
line([(0.44, 0.785), (0.70, 0.812), (1.00, 0.815), (1.28, 0.775)], "top", corner=0.1)
line([(0.45, 0.634), (0.60, 0.640)], "side")
line([(4.345, 0.735), (4.10, 0.712), (3.90, 0.655)], "side", corner=0.05)
line([(0.525, 0.742), (0.505, 0.668), (0.47, 0.655), (0.0, 0.648)], "rear", corner=0.03)
line([(4.455, 0.605), (4.30, 0.690), (4.10, 0.690), (3.75, 0.605), (3.46, 0.545), (3.44, 0.0)], "top", corner=0.06)
line([(3.76, 0.945), (3.93, 0.955), (3.93, 0.825), (3.76, 0.815)], "side", mirror=False, corner=0.03, closed=True)
line([(0.0, 0.545), (0.62, 0.550), (0.80, 0.560)], "rear")
line([(0.545, 0.922), (0.605, 1.035)], "rear")
# Number plate recess and the fold across the tailgate.
line([(0.0, 0.885), (0.545, 0.905)], "rear")
line([(0.0, 0.862), (0.27, 0.862), (0.285, 0.742), (0.0, 0.742)], "rear", corner=0.015)
# The bright line under and behind the side windows.
line([(1.405, 0.915), (2.47, 0.965), (3.40, 0.996), (3.487, 1.028), (3.568, 1.144)], "side", 0.0055, "trim", corner=0.03, off=0.002)
# Moulding low on the doors.
line([(1.40, 0.425), (3.10, 0.437)], "side", 0.0022)
# Grille: surround and upright bars.
line(GRILLE, "front", 0.0085, "trim", corner=0.018, off=0.002)
for i in range(9):
    y = 0.022 + i * 0.0435
    hi = np.interp(y, [p[0] for p in GRILLE[:4]], [p[1] for p in GRILLE[:4]]) - 0.012
    lo_y = y * 0.835
    for s in (1, -1):
        run = project([(s * y, hi), (s * lo_y, 0.532 + 0.03 * (y / 0.4) ** 3)], "front", off=-0.004)[0]
        fin = []
        for back in (0.0, 0.020):
            fin.append(tube("l", [(x + back, yy, z) for x, yy, z in run], 0.0040 - back * 0.05, "trim", smooth=False))
        LINES["trim"] += fin
# The bright strip through the lower intake.
line([(0.0, 0.322), (0.55, 0.328), (0.738, 0.340)], "front", 0.0065, "trim", off=0.002)
# Lamps: daytime strip, projectors, and the C at the back.
line(inset(LAMP_OUT, 0.016)[2:] + [], "front", 0.0065, "light", off=0.001)
line([(0.532, 0.655), (0.402, 0.592)], "front", 0.0045, "light", off=0.001)
inner = inset(LAMP_OUT, 0.034)
for left, right in ((0.04, 0.46), (0.54, 0.96)):
    def on(a, b, t):
        return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
    line([on(inner[0], inner[1], left), on(inner[0], inner[1], right), on(inner[3], inner[2], right), on(inner[3], inner[2], left)],
         "front", 0.0026, "light", closed=True, corner=0.010)
c = inset(TAIL_LAMP, 0.022)
line([c[0], c[1], c[2], c[3]], "rear", 0.0095, "light", corner=0.02, off=0.001)
c = inset(TAIL_LAMP, 0.058)
line([c[0], c[1], c[2], c[3]], "rear", 0.0055, "light", corner=0.012, off=0.001)
for half, view in ((LAMP_IN, "front"), (LAMP_OUT, "front"), (TAIL_LAMP, "rear"), (FOG, "front")):
    line(half, view, 0.0026, "seam", closed=True, corner=0.008)
line(across(INTAKE), "front", 0.0026, "seam", mirror=False, closed=True, corner=0.02)
line(REFLECTOR, "rear", 0.0022, "seam", closed=True, corner=0.006)
line(across(DIFFUSER), "rear", 0.0022, "seam", mirror=False)
for s in (SCREEN_FRONT, SCREEN_REAR):
    line(s, "top", 0.003, "seam")

# Handles, mirrors, badges, aerial.
extra = {"body": [], "dark": [], "trim": []}
for s in (1, -1):
    for x in (2.305, 3.225):
        z = float(SHOULDER(x)) - 0.045
        y = float(side_y(x, z))
        extra["body"].append(box("h", (0.205, 0.022, 0.030), (x, s * (y + 0.010), z), "body", 0.009))
        extra["dark"].append(box("h", (0.13, 0.006, 0.055), (x, s * y, z - 0.004), "dark", 0.003))
    m = box("m", (0.13, 0.195, 0.125), (1.735, s * 0.925, 0.990), "body", 0.045, (0, 0, s * -0.16))
    for v in m.data.vertices:  # tapered toward the tip and the nose
        t = (v.co.y * s + 0.0975) / 0.195
        k = 1 - 0.22 * t
        v.co.z = v.co.z * k + 0.012 * t
        v.co.x *= 1 - 0.18 * t
    extra["body"].append(m)
    extra["dark"].append(box("m", (0.075, 0.15, 0.030), (1.735, s * 0.885, 0.932), "dark", 0.012, (s * 0.2, 0, 0)))
for at, tilt in (((float(nose_x(0, 0.738)) + 0.004, 0, 0.738), -0.55), ((float(tail_x(0, 0.955)) + 0.005, 0, 0.955), -0.22)):
    b = cylinder("b", 0.038, 0.008, at, axis="x", bevel=0.003, mat="trim")
    b.rotation_euler[1] += -tilt
    extra["trim"].append(b)
fin = box("a", (0.13, 0.026, 0.060), (3.36, 0, float(top_z(3.36, 0.0)) + 0.018), "body", 0.006, (0, 0.14, 0))
for v in fin.data.vertices:  # swept back and thin at the top
    if v.co.z > 0:
        v.co.x, v.co.y = 0.040 + v.co.x * 0.30, v.co.y * 0.45
extra["body"].append(fin)
join("body", [*body, *extra["body"]])
join("dark", [*dark, *extra["dark"]])
join("trim", [*LINES["trim"], *extra["trim"]])
join("seam", LINES["seam"])
join("light", LINES["light"])


# ---------------------------------------------------------------- wheels and brakes

def rim(x, y, s):
    """The Laurin & Klement wheel: ten blades swept back from the hub."""
    parts = [cylinder("hub", 0.040, 0.03, (x, y + s * 0.080, WHEEL_R), bevel=0.008, mat="rim"),
             cylinder("hub", 0.072, 0.04, (x, y + s * 0.060, WHEEL_R), bevel=0.012, mat="rim")]
    for r, t, out in ((0.232, 0.010, 0.094), (0.222, 0.008, 0.080)):
        ring = [(x + r * math.cos(a), y + s * out, WHEEL_R + r * math.sin(a)) for a in [i * math.tau / 64 for i in range(65)]]
        parts.append(tube("r", ring, t, "rim", smooth=False))
    bm = bmesh.new()
    for k in range(10):
        base = k * math.tau / 10
        rows = []
        for i in range(9):
            t = i / 8
            r = 0.050 + t * 0.178
            lead = base + 0.06 + 0.26 * t**1.2
            half = (0.015 + 0.017 * t) / r
            edge = []
            for a, out in ((lead - half, 0.052), (lead + half * 0.55, 0.074), (lead + half, 0.088)):
                # Each blade tips from a high bright edge to a low one.
                edge.append(bm.verts.new((x + s * -1 * r * math.cos(a), y + s * (out + 0.010 * math.sin(math.pi * t * 0.5)), WHEEL_R + r * math.sin(a))))
            a = lead + half
            edge.append(bm.verts.new((x + s * -1 * r * math.cos(a), y + s * 0.045, WHEEL_R + r * math.sin(a))))
            rows.append(edge)
        for p, q in zip(rows, rows[1:]):
            for j in range(3):
                bm.faces.new((p[j], p[j + 1], q[j + 1], q[j]))
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.004)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("blades")
    bm.to_mesh(me)
    parts.append(add("blades", me, "rim"))
    return parts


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
        join(f"rim.{axle}.{side}", rim(x, y, s))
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
box("part.battery", (0.18, 0.26, 0.19), (0.66, 0.44, 0.66), bevel=0.012)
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
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.16, 0.16, 0.17, 1)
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
    for n in ("body", "glass", "well", "dark", "lamp"):
        bpy.data.objects[n].hide_render = True
    for name in ("front34", "top"):
        at = shots[name]
        co.location = at
        co.rotation_euler = (Vector((1.6, 0, 0.6)) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        cam.lens = 85
        scene.render.filepath = str(PREVIEW / f"inside-{name}.png")
        bpy.ops.render.render(write_still=True)
