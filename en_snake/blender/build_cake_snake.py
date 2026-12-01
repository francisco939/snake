"""Build and render a cake-style snake based on the user's reference image.

Run (quick preview):
  & 'D:\Apps\blender\blender.exe' --background --factory-startup \
    --python 'd:\code\snake\en_snake\blender\build_cake_snake.py' -- --quick

Final:
  ... --python ... -- --final

Outputs:
  d:\code\snake\cake_snake.blend
  d:\code\snake\en_snake\assets\cake_snake_hero.png
  d:\code\snake\en_snake\assets\cake_snake_head.png
  d:\code\snake\en_snake\assets\cake_snake_top.png
"""

import bpy
import math
import os
import random
import sys
from mathutils import Matrix, Vector

ROOT = r"d:\code\snake"
OUT = os.path.join(ROOT, "en_snake", "assets")
os.makedirs(OUT, exist_ok=True)

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
BLOCKS = "--blocks" in ARGV
QUICK = "--quick" in ARGV
BASE = "cake_snake_blocks" if BLOCKS else "cake_snake"
BLEND_OUT = os.path.join(ROOT, BASE + ".blend")
RES = 640 if QUICK else 1100
SAMPLES = 24 if QUICK else 128
random.seed(23)

# ---------------------------------------------------------------------------
# scene / collections
# ---------------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.name = "SC_CakeSnakeBlocks" if BLOCKS else "SC_CakeSnake"
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.film_transparent = False
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "None"
scene.view_settings.exposure = 0.0
scene.render.resolution_percentage = 100
scene.render.threads_mode = "AUTO"

COL_BODY = bpy.data.collections.new("COL_CakeBody")
COL_HEAD = bpy.data.collections.new("COL_CakeHead")
COL_DECOR = bpy.data.collections.new("COL_CakeDecor")
COL_STAGE = bpy.data.collections.new("COL_CakeStage")
for c in (COL_BODY, COL_HEAD, COL_DECOR, COL_STAGE):
    scene.collection.children.link(c)


def link(obj, coll):
    for old in list(obj.users_collection):
        old.objects.unlink(obj)
    coll.objects.link(obj)
    return obj


# ---------------------------------------------------------------------------
# materials
# ---------------------------------------------------------------------------
def set_in(bsdf, names, value):
    for n in names:
        if n in bsdf.inputs:
            bsdf.inputs[n].default_value = value
            return True
    return False


def simple_mat(name, color, rough=0.5, metallic=0.0, subsurface=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metallic
    if subsurface > 0.0:
        set_in(b, ["Subsurface Weight", "Subsurface"], subsurface)
    m.diffuse_color = (*color, 1.0)
    return m


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


M_CREAM = simple_mat("MAT-Cream", hex_rgb("FFF0D6"), 0.42, 0.0, 0.02)
M_CAKE_BOTTOM = simple_mat("MAT-CakeBottom", hex_rgb("D9A85E"), 0.65)
M_GREEN = simple_mat("MAT-Matcha", hex_rgb("5E9D4D"), 0.6)
M_STRAWBERRY = simple_mat("MAT-Strawberry", hex_rgb("C9233D"), 0.45)
M_CHERRY = simple_mat("MAT-Cherry", hex_rgb("B5122A"), 0.32)
M_BLUEBERRY = simple_mat("MAT-Blueberry", hex_rgb("4B5A9A"), 0.38)
M_STEM = simple_mat("MAT-Stem", hex_rgb("5B3A22"), 0.6)
M_LEAF = simple_mat("MAT-Leaf", hex_rgb("4E8B3A"), 0.55)
M_HEAD = simple_mat("MAT-FondantHead", hex_rgb("F6E7D6"), 0.42, 0.0, 0.04)
M_EYE = simple_mat("MAT-Eye", hex_rgb("030303"), 0.04, 0.0, 0.0)
M_EYE_RIM = simple_mat("MAT-EyeRim", hex_rgb("2E1A11"), 0.35)
M_HIGHLIGHT = simple_mat("MAT-EyeHighlight", (1.0, 1.0, 1.0), 0.12)
M_BLUSH = simple_mat("MAT-Blush", hex_rgb("EE98A4"), 0.6)
M_MOUTH = simple_mat("MAT-Mouth", hex_rgb("5A2028"), 0.5)
M_TONGUE = simple_mat("MAT-Tongue", hex_rgb("F06B8A"), 0.35)
M_BOARD = simple_mat("MAT-Board", hex_rgb("EAD7B8"), 0.7)
M_GROUND = simple_mat("MAT-Ground", hex_rgb("F2E6D2"), 0.72)

SPRINKLE_COLORS = ["FFD45A", "63C8F0", "EF6C8F", "7ED9A8", "B99BFF", "FFFFFF"]
M_SPRINKLES = [simple_mat(f"MAT-Sprinkle-{i}", hex_rgb(c), 0.4) for i, c in enumerate(SPRINKLE_COLORS)]


def layer_mat():
    m = bpy.data.materials.get("MAT-CakeLayers") or bpy.data.materials.new("MAT-CakeLayers")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    tex = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    noise = nt.nodes.new("ShaderNodeTexNoise")
    bump = nt.nodes.new("ShaderNodeBump")
    nt.links.new(tex.outputs["Object"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Object"], noise.inputs["Vector"])
    noise.inputs["Scale"].default_value = 26.0
    noise.inputs["Detail"].default_value = 6.0
    nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
    bump.inputs["Strength"].default_value = 0.24
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = 0.58
    # vertical cake bands (body height ~0.9, object z 0..0.92)
    stops = [
        (0.00, "D9A85E"),
        (0.06, "5E9D4D"),
        (0.34, "5E9D4D"),
        (0.38, "F6E2C4"),
        (0.50, "F6E2C4"),
        (0.54, "5E9D4D"),
        (0.78, "5E9D4D"),
        (0.82, "F6E2C4"),
        (0.96, "F6E2C4"),
        (1.00, "F6E2C4"),
    ]
    els = ramp.color_ramp.elements
    while len(els) > 1:
        els.remove(els[-1])
    els[0].position = stops[0][0]
    els[0].color = (*hex_rgb(stops[0][1]), 1.0)
    for pos, col in stops[1:]:
        e = els.new(pos)
        e.color = (*hex_rgb(col), 1.0)
    m.diffuse_color = (*hex_rgb("D9C08E"), 1.0)
    return m


M_LAYERS = layer_mat()


# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------
def smooth(obj):
    if obj.type == "MESH":
        for p in obj.data.polygons:
            p.use_smooth = True


def add_uv_sphere(name, loc, scale, mat, parent=None, segments=48, rings=24):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=1.0, location=loc)
    o = bpy.context.object
    o.name = name
    o.scale = scale
    o.data.materials.append(mat)
    smooth(o)
    if parent:
        o.parent = parent
        o.matrix_parent_inverse = Matrix.Identity(4)
    return o


def add_cylinder(name, loc, radius, depth, mat, vertices=32, parent=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc)
    o = bpy.context.object
    o.name = name
    o.data.materials.append(mat)
    if parent:
        o.parent = parent
        o.matrix_parent_inverse = Matrix.Identity(4)
    return o


def add_cone(name, loc, r1, r2, depth, mat, vertices=24, parent=None):
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=r1, radius2=r2, depth=depth, location=loc)
    o = bpy.context.object
    o.name = name
    o.data.materials.append(mat)
    smooth(o)
    if parent:
        o.parent = parent
        o.matrix_parent_inverse = Matrix.Identity(4)
    return o


def look_at(obj, target):
    d = Vector(target) - obj.location
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


# ---------------------------------------------------------------------------
# body: swept C-ring cake
# ---------------------------------------------------------------------------
BODY_A = 0.68
BODY_B = 0.60
BODY_Z = 0.48
START_DEG = 338.0
END_DEG = 22.0
ARC_DEG = 316.0


def arc_t(angle_deg):
    return (START_DEG - angle_deg) / ARC_DEG


def arc_radius(t):
    return 1.98 + 0.08 * t


def build_body():
    n_path = 180
    n_prof = 40
    prof = []
    for i in range(n_prof):
        a = 2.0 * math.pi * i / n_prof
        c = math.cos(a)
        s = math.sin(a)
        u = BODY_A * math.copysign(abs(c) ** 0.5, c)
        v = BODY_B * math.copysign(abs(s) ** 0.5, s)
        prof.append((u, v))

    verts = []
    faces = []
    face_mats = []
    for i in range(n_path + 1):
        t = i / n_path
        ang = math.radians(START_DEG - ARC_DEG * t)
        r = arc_radius(t)
        center = Vector((r * math.cos(ang), r * math.sin(ang), BODY_Z))
        normal = Vector((math.cos(ang), math.sin(ang), 0.0))
        # taper the tail end
        taper = 1.0
        if t > 0.86:
            k = min(1.0, (t - 0.86) / 0.14)
            taper = 1.0 - 0.62 * (k * k * (3.0 - 2.0 * k))
        for (u, v) in prof:
            verts.append(center + normal * (u * taper) + Vector((0.0, 0.0, v * taper)))

    for i in range(n_path):
        for j in range(n_prof):
            j2 = (j + 1) % n_prof
            a = i * n_prof + j
            b = i * n_prof + j2
            c = (i + 1) * n_prof + j2
            d = (i + 1) * n_prof + j
            faces.append((a, b, c, d))
            v_avg = (prof[j][1] + prof[j2][1]) * 0.5
            if v_avg > 0.34:
                face_mats.append(1)      # cream top
            elif v_avg < -0.34:
                face_mats.append(2)      # cake bottom
            else:
                face_mats.append(0)      # layered side

    # caps
    head_center_idx = len(verts)
    verts.append(Vector((arc_radius(0.0) * math.cos(math.radians(START_DEG)),
                         arc_radius(0.0) * math.sin(math.radians(START_DEG)),
                         BODY_Z)))
    for j in range(n_prof):
        j2 = (j + 1) % n_prof
        faces.append((head_center_idx, j2, j))
        face_mats.append(0)
    tail_center_idx = len(verts)
    t1 = 1.0
    ang1 = math.radians(END_DEG)
    verts.append(Vector((arc_radius(t1) * math.cos(ang1), arc_radius(t1) * math.sin(ang1), BODY_Z)))
    base = n_path * n_prof
    for j in range(n_prof):
        j2 = (j + 1) % n_prof
        faces.append((tail_center_idx, base + j, base + j2))
        face_mats.append(0)

    mesh = bpy.data.meshes.new("GEO-CakeSnakeBody")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new("GEO-CakeSnakeBody", mesh)
    COL_BODY.objects.link(obj)
    obj.data.materials.append(M_LAYERS)
    obj.data.materials.append(M_CREAM)
    obj.data.materials.append(M_CAKE_BOTTOM)
    for p, mi in zip(obj.data.polygons, face_mats):
        p.material_index = mi
        p.use_smooth = True
    return obj


body = None if BLOCKS else build_body()

# ---------------------------------------------------------------------------
# block body: discrete cake bites with no connecting ribbon
# ---------------------------------------------------------------------------
BLOCK_COUNT = 14
BLOCK_W = 0.68
BLOCK_D = 0.76
BLOCK_H = 0.93
BLOCK_BASE_Z = -0.005
BLOCK_RING_OFFSET = 0.10


def add_cake_block(name, center, rot_z, size, bevel=0.10):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=center)
    o = bpy.context.object
    o.name = name
    o.rotation_euler = (0.0, 0.0, rot_z)
    o.scale = size
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    mod = o.modifiers.new("BEV", "BEVEL")
    mod.width = bevel
    mod.segments = 4
    mod.limit_method = "NONE"
    bpy.ops.object.modifier_apply(modifier=mod.name)
    # bake the transform so Object-Z matches world Z for the layered cake material
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.data.materials.append(M_LAYERS)
    o.data.materials.append(M_CREAM)
    o.data.materials.append(M_CAKE_BOTTOM)
    for p in o.data.polygons:
        if p.normal.z > 0.62:
            p.material_index = 1
        elif p.normal.z < -0.62:
            p.material_index = 2
        else:
            p.material_index = 0
    try:
        bpy.ops.object.shade_auto_smooth(angle=math.radians(38))
    except Exception:
        smooth(o)
    link(o, COL_BODY)
    return o


def build_block_body():
    out = []
    n = BLOCK_COUNT
    for i in range(n):
        t = 0.03 + 0.94 * i / (n - 1)
        ang = math.radians(START_DEG - ARC_DEG * t)
        r = arc_radius(t) + BLOCK_RING_OFFSET
        k = i / (n - 1)
        taper = 1.0
        if k > 0.75:
            taper = 1.0 - 0.45 * ((k - 0.75) / 0.25) ** 1.3
        h = BLOCK_H * (0.55 + 0.45 * taper)
        center = Vector((r * math.cos(ang), r * math.sin(ang), BLOCK_BASE_Z + h * 0.5))
        rot_z = ang - math.pi * 0.5
        add_cake_block(f"GEO-CakeBlock-{i:02d}", center, rot_z,
                       (BLOCK_W * taper, BLOCK_D * taper, h))
        out.append({
            "top": Vector((center.x, center.y, BLOCK_BASE_Z + h)),
            "rot": rot_z,
            "taper": taper,
        })
    return out


blocks = build_block_body() if BLOCKS else []

# a thin cream line at the body top, to read as frosting edge
cream_ribbon = None


# ---------------------------------------------------------------------------
# cream swirls and fruit
# ---------------------------------------------------------------------------
def make_swirl_mesh():
    cu = bpy.data.curves.new("CURVE-CreamSwirl", "CURVE")
    cu.dimensions = "3D"
    cu.resolution_u = 12
    cu.bevel_depth = 0.15
    cu.bevel_resolution = 3
    cu.use_fill_caps = True
    sp = cu.splines.new("POLY")
    n = 46
    sp.points.add(n - 1)
    for i in range(n):
        t = i / (n - 1)
        a = t * math.pi * 2.0 * 2.35
        r = 0.30 * (1.0 - 0.72 * t)
        z = t * 0.52
        sp.points[i].co = (r * math.cos(a), r * math.sin(a), z, 1.0)
    obj = bpy.data.objects.new("GEO-CreamSwirlBase", cu)
    COL_DECOR.objects.link(obj)
    cu.materials.append(M_CREAM)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.object
    obj.name = "GEO-CreamSwirl"
    smooth(obj)
    return obj


swirl_template = make_swirl_mesh()
swirl_template.hide_render = True
swirl_template.hide_viewport = True


def add_swirl(angle_deg, scale=1.0, z_extra=0.0):
    t = arc_t(angle_deg)
    r = arc_radius(t)
    ang = math.radians(angle_deg)
    loc = Vector((r * math.cos(ang), r * math.sin(ang), BODY_Z + BODY_B + z_extra))
    o = swirl_template.copy()
    o.data = swirl_template.data.copy()
    o.name = f"GEO-CreamSwirl-{angle_deg:.0f}"
    o.hide_render = False
    o.hide_viewport = False
    o.location = loc
    o.scale = (scale, scale, scale)
    o.rotation_euler = (0.0, 0.0, random.uniform(0.0, math.pi * 2.0))
    COL_DECOR.objects.link(o)
    # anchor dollop
    dollop = add_uv_sphere(f"GEO-SwirlBase-{angle_deg:.0f}", loc, (0.35 * scale, 0.35 * scale, 0.11 * scale), M_CREAM)
    link(dollop, COL_DECOR)
    return o


def add_block_swirl(pos, scale):
    o = swirl_template.copy()
    o.data = swirl_template.data.copy()
    o.name = "GEO-BlockCreamSwirl"
    o.hide_render = False
    o.hide_viewport = False
    o.location = pos
    o.scale = (scale, scale, scale)
    o.rotation_euler = (0.0, 0.0, random.uniform(0.0, math.pi * 2.0))
    COL_DECOR.objects.link(o)
    base = add_uv_sphere("GEO-BlockSwirlBase", pos, (0.28 * scale, 0.28 * scale, 0.09 * scale), M_CREAM)
    link(base, COL_DECOR)
    return o


def add_strawberry(loc, scale=1.0, rot_z=0.0):
    root = Vector(loc)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=40, ring_count=20, radius=1.0, location=root)
    o = bpy.context.object
    o.name = "GEO-Strawberry"
    o.scale = (0.22 * scale, 0.22 * scale, 0.26 * scale)
    o.rotation_euler = (0.0, 0.0, rot_z)
    o.data.materials.append(M_STRAWBERRY)
    smooth(o)
    link(o, COL_DECOR)
    # seeds
    for k in range(10):
        a = random.uniform(0, math.pi * 2)
        h = random.uniform(-0.75, 0.65)
        rr = math.sqrt(max(0.0, 1.0 - h * h))
        p = root + Vector((math.cos(a) * rr * 0.22 * scale, math.sin(a) * rr * 0.22 * scale, h * 0.26 * scale))
        add_uv_sphere("GEO-StrawberrySeed", p, (0.012, 0.012, 0.02), simple_mat("MAT-Seed", hex_rgb("FFD98A"), 0.55), segments=12, rings=6)
    # leaves
    for k in range(5):
        a = math.pi * 2 * k / 5 + 0.3
        p = root + Vector((math.cos(a) * 0.10 * scale, math.sin(a) * 0.10 * scale, 0.23 * scale))
        bpy.ops.mesh.primitive_cone_add(vertices=5, radius1=0.09 * scale, radius2=0.0,
                                        depth=0.02 * scale, location=p)
        leaf = bpy.context.object
        leaf.name = "GEO-StrawberryLeaf"
        leaf.rotation_euler = (0.0, math.radians(90), a)
        leaf.data.materials.append(M_LEAF)
        link(leaf, COL_DECOR)
    add_cylinder("GEO-StrawberryStem", root + Vector((0, 0, 0.28 * scale)),
                 0.018 * scale, 0.14 * scale, M_STEM, vertices=12)


def add_cherry(loc, scale=1.0):
    root = Vector(loc)
    add_uv_sphere("GEO-Cherry", root, (0.18 * scale, 0.18 * scale, 0.16 * scale), M_CHERRY)
    cu = bpy.data.curves.new("CURVE-CherryStem", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = 0.016 * scale
    cu.bevel_resolution = 2
    sp = cu.splines.new("POLY")
    sp.points.add(2)
    sp.points[0].co = (root.x, root.y, root.z + 0.14 * scale, 1.0)
    sp.points[1].co = (root.x + 0.04 * scale, root.y + 0.02 * scale, root.z + 0.36 * scale, 1.0)
    sp.points[2].co = (root.x + 0.12 * scale, root.y + 0.06 * scale, root.z + 0.48 * scale, 1.0)
    stem = bpy.data.objects.new("GEO-CherryStem", cu)
    COL_DECOR.objects.link(stem)
    cu.materials.append(M_STEM)
    add_uv_sphere("GEO-CherryLeaf", root + Vector((0.15 * scale, 0.07 * scale, 0.42 * scale)),
                  (0.08 * scale, 0.03 * scale, 0.05 * scale), M_LEAF)


def add_blueberry(loc, scale=1.0):
    root = Vector(loc)
    add_uv_sphere("GEO-Blueberry", root, (0.14 * scale, 0.14 * scale, 0.12 * scale), M_BLUEBERRY)
    add_uv_sphere("GEO-BlueberryCrown", root + Vector((0, 0, 0.10 * scale)),
                  (0.055 * scale, 0.055 * scale, 0.02 * scale),
                  simple_mat("MAT-BlueberryCrown", hex_rgb("2F3B6B"), 0.5), segments=16, rings=8)


if not BLOCKS:
    swirl_angles = [58, 104, 150, 196, 242, 288]
    for i, ad in enumerate(swirl_angles):
        add_swirl(ad, 0.95 + 0.08 * (i % 2), 0.0)

    # fruit placements on top of selected swirls
    for ad, kind in [(58, "cherry"), (104, "strawberry"), (150, "blueberry"),
                     (196, "blueberry"), (242, "strawberry"), (288, "cherry")]:
        t = arc_t(ad)
        r = arc_radius(t)
        ang = math.radians(ad)
        top = Vector((r * math.cos(ang), r * math.sin(ang), BODY_Z + BODY_B + 0.44))
        if kind == "cherry":
            add_cherry(top, 1.0)
        elif kind == "strawberry":
            add_strawberry(top, 1.1, random.uniform(0, math.pi * 2))
        else:
            add_blueberry(top, 1.0)
            add_blueberry(top + Vector((0.22, 0.06, -0.03)), 0.85)

    # extra blueberries around the top
    for ad, dx in [(128, 0.18), (215, -0.16), (268, 0.12), (322, -0.10)]:
        t = arc_t(ad)
        r = arc_radius(t)
        ang = math.radians(ad)
        p = Vector((r * math.cos(ang) + dx, r * math.sin(ang) + dx * 0.4, BODY_Z + BODY_B + 0.03))
        add_blueberry(p, 0.8)

    # sprinkles on the top ring
    for i in range(42):
        ad = random.uniform(30, 330)
        t = arc_t(ad)
        r = arc_radius(t) + random.uniform(-0.40, 0.40)
        ang = math.radians(ad)
        p = Vector((r * math.cos(ang), r * math.sin(ang), BODY_Z + BODY_B + 0.015))
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.017, depth=0.055, location=p)
        s = bpy.context.object
        s.name = "GEO-TopSprinkle"
        s.rotation_euler = (random.uniform(-1.2, 1.2), random.uniform(-1.2, 1.2), random.uniform(0, math.pi))
        s.data.materials.append(random.choice(M_SPRINKLES))
        link(s, COL_DECOR)

    # -----------------------------------------------------------------------
    # tail tip
    # -----------------------------------------------------------------------
    tail_ang = math.radians(END_DEG)
    tail_base = Vector((arc_radius(1.0) * math.cos(tail_ang), arc_radius(1.0) * math.sin(tail_ang), BODY_Z + 0.02))
    tail_dir = Vector((math.cos(tail_ang) * 0.3, math.sin(tail_ang) * 0.3, 1.0)).normalized()
    cone = add_cone("GEO-CreamTailTip", tail_base + tail_dir * 0.38, 0.16, 0.015, 0.85, M_CREAM, vertices=24)
    cone.rotation_euler = tail_dir.to_track_quat("Z", "Y").to_euler()
    link(cone, COL_BODY)
    add_uv_sphere("GEO-CreamTailBase", tail_base, (0.20, 0.20, 0.12), M_CREAM)
    link(bpy.context.object, COL_BODY)
else:
    # discrete cake bites: a cream swirl + fruit on a few blocks, sprinkles everywhere
    topping_kinds = {1: "strawberry", 4: "cherry", 7: "blueberry", 10: "strawberry"}
    for i, b in enumerate(blocks):
        top = b["top"]
        if i in topping_kinds:
            s = 0.62 if b["taper"] > 0.9 else 0.50
            add_block_swirl(top + Vector((0.0, 0.0, -0.015)), s)
            fp = top + Vector((0.0, 0.0, 0.44 * s))
            kind = topping_kinds[i]
            if kind == "cherry":
                add_cherry(fp, 0.55)
            elif kind == "strawberry":
                add_strawberry(fp, 0.62, random.uniform(0.0, math.pi * 2.0))
            else:
                add_blueberry(fp, 0.62)
                add_blueberry(fp + Vector((0.12, 0.03, -0.02)), 0.50)
        c = math.cos(b["rot"])
        sn = math.sin(b["rot"])
        for _ in range(5):
            lx = random.uniform(-0.20, 0.20) * b["taper"]
            ly = random.uniform(-0.23, 0.23) * b["taper"]
            p = top + Vector((lx * c - ly * sn, lx * sn + ly * c, 0.012))
            bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.014, depth=0.05, location=p)
            sp = bpy.context.object
            sp.name = "GEO-BlockSprinkle"
            sp.rotation_euler = (random.uniform(-1.2, 1.2), random.uniform(-1.2, 1.2), random.uniform(0, math.pi))
            sp.data.materials.append(random.choice(M_SPRINKLES))
            link(sp, COL_DECOR)

# ---------------------------------------------------------------------------
# head
# ---------------------------------------------------------------------------
HEAD_ANG = math.radians(START_DEG)
HEAD_R = arc_radius(0.0)
HEAD_SCALE = 0.80 if BLOCKS else 0.84
HEAD_Z = 1.46 if BLOCKS else 1.48
head_pos = Vector((HEAD_R * math.cos(HEAD_ANG), HEAD_R * math.sin(HEAD_ANG), HEAD_Z))
head_pos += Vector((math.cos(HEAD_ANG), math.sin(HEAD_ANG), 0.0)) * 0.20
head_rot_z = math.radians(207.0)

head_root = bpy.data.objects.new("CTRL-CakeHead", None)
head_root.empty_display_type = "PLAIN_AXES"
head_root.empty_display_size = 0.3
head_root.location = head_pos
head_root.rotation_euler = (0.0, 0.0, head_rot_z)
head_root.scale = (HEAD_SCALE, HEAD_SCALE, HEAD_SCALE)
COL_HEAD.objects.link(head_root)

head = add_uv_sphere("GEO-CakeHead", (0, 0, 0), (1.02, 1.16, 0.72), M_HEAD, head_root, 64, 32)
# snout: a second cream ellipsoid that blends into the head
add_uv_sphere("GEO-CakeSnout", (0.0, 0.94, -0.12), (0.58, 0.48, 0.42), M_HEAD, head_root, 48, 24)
# cream collar under the chin so the head melts into the cake
add_uv_sphere("GEO-HeadCollar", (0.0, 0.42, -0.62), (0.52, 0.62, 0.16), M_CREAM, head_root, 48, 24)

# eyes + highlights (no oversized rim; a thin torus reads as an outline)
for sx in (-1, 1):
    eye_x = 0.40 * sx
    eye_y = 0.97
    eye_z = 0.24
    bpy.ops.mesh.primitive_torus_add(major_radius=0.242, minor_radius=0.018,
                                     major_segments=40, minor_segments=8,
                                     location=(eye_x, eye_y + 0.10, eye_z),
                                     rotation=(math.radians(90), 0.0, 0.0))
    rim = bpy.context.object
    rim.name = f"GEO-EyeRim-{sx}"
    rim.data.materials.append(M_EYE_RIM)
    rim.parent = head_root
    rim.matrix_parent_inverse = Matrix.Identity(4)
    add_uv_sphere(f"GEO-Eye-{sx}", (eye_x, eye_y + 0.11, eye_z), (0.235, 0.235, 0.235),
                  M_EYE, head_root, 40, 20)
    add_uv_sphere(f"GEO-EyeHi-{sx}", (eye_x - 0.07 * sx, eye_y + 0.31, eye_z + 0.10),
                  (0.055, 0.045, 0.055), M_HIGHLIGHT, head_root, 20, 10)
    add_uv_sphere(f"GEO-EyeHi2-{sx}", (eye_x + 0.09 * sx, eye_y + 0.315, eye_z - 0.055),
                  (0.022, 0.018, 0.022), M_HIGHLIGHT, head_root, 16, 8)

# blush: thin pink ovals sitting on the cheek surface
for sx in (-1, 1):
    b = add_uv_sphere(f"GEO-Blush-{sx}", (0.67 * sx, 0.86, -0.11), (0.045, 0.13, 0.095),
                      M_BLUSH, head_root, 24, 12)
    b.rotation_euler = (0.0, math.radians(12 * sx), 0.0)

# mouth: a shallow smile tube that follows the snout surface
SNOUT_C = Vector((0.0, 0.94, -0.12))
SNOUT_R = Vector((0.58, 0.48, 0.42))


def snout_front(x, z, extra=0.014):
    nx = x / SNOUT_R.x
    nz = (z - SNOUT_C.z) / SNOUT_R.z
    k = max(0.0, 1.0 - nx * nx - nz * nz)
    return Vector((x, SNOUT_C.y + SNOUT_R.y * math.sqrt(k) + extra, z))


cu = bpy.data.curves.new("CURVE-Mouth", "CURVE")
cu.dimensions = "3D"
cu.bevel_depth = 0.030
cu.bevel_resolution = 3
cu.use_fill_caps = True
sp = cu.splines.new("POLY")
sp.points.add(8)
for i, p in enumerate(sp.points):
    x = -0.28 + 0.56 * i / 8.0
    k = 1.0 - (x / 0.28) ** 2
    z = -0.18 - 0.085 * k
    p.co = (*snout_front(x, z), 1.0)
mouth = bpy.data.objects.new("GEO-Mouth", cu)
COL_HEAD.objects.link(mouth)
cu.materials.append(M_MOUTH)
mouth.parent = head_root
mouth.matrix_parent_inverse = Matrix.Identity(4)

# tongue hangs from the middle of the smile
cu = bpy.data.curves.new("CURVE-Tongue", "CURVE")
cu.dimensions = "3D"
cu.bevel_depth = 0.050
cu.bevel_resolution = 3
cu.use_fill_caps = True
sp = cu.splines.new("NURBS")
sp.points.add(8)
sp.use_endpoint_u = True
sp.order_u = 3
for i, p in enumerate(sp.points):
    t = i / 8.0
    y = 1.405 + 0.185 * t
    z = -0.30 - 0.30 * (t ** 0.9)
    x = 0.014 * math.sin(math.pi * t)
    p.co = (x, y, z, 1.0)
tongue = bpy.data.objects.new("GEO-Tongue", cu)
COL_HEAD.objects.link(tongue)
cu.materials.append(M_TONGUE)
tongue.parent = head_root
tongue.matrix_parent_inverse = Matrix.Identity(4)
tongue.scale = (2.0, 1.0, 1.0)
for sx in (-1, 1):
    fcu = bpy.data.curves.new(f"CURVE-TongueFork-{sx}", "CURVE")
    fcu.dimensions = "3D"
    fcu.bevel_depth = 0.028
    fcu.bevel_resolution = 2
    fcu.use_fill_caps = True
    fsp = fcu.splines.new("POLY")
    fsp.points.add(2)
    fcoords = [(0.01, 1.575, -0.56), (0.045 * sx, 1.615, -0.62), (0.065 * sx, 1.645, -0.66)]
    for p, c in zip(fsp.points, fcoords):
        p.co = (*c, 1.0)
    fork = bpy.data.objects.new(f"GEO-TongueFork-{sx}", fcu)
    COL_HEAD.objects.link(fork)
    fcu.materials.append(M_TONGUE)
    fork.parent = head_root
    fork.matrix_parent_inverse = Matrix.Identity(4)
    fork.scale = (1.6, 1.0, 1.0)

# nostrils on the snout
for sx in (-1, 1):
    add_uv_sphere(f"GEO-Nostril-{sx}", (0.09 * sx, 1.395, 0.02), (0.022, 0.022, 0.016),
                  M_EYE_RIM, head_root, 16, 8)

# head sprinkles laid flat on the ellipsoid surface
head_scale = Vector((1.02, 1.16, 0.72))
for i in range(24):
    phi = random.uniform(0.12, 1.18)
    theta = random.uniform(0.0, math.pi * 2.0)
    unit = Vector((math.sin(phi) * math.cos(theta),
                   math.sin(phi) * math.sin(theta),
                   math.cos(phi)))
    local = Vector((unit.x * head_scale.x, unit.y * head_scale.y, unit.z * head_scale.z))
    normal = Vector((unit.x / head_scale.x, unit.y / head_scale.y, unit.z / head_scale.z)).normalized()
    local += normal * 0.012
    tangent = normal.cross(Vector((0.0, 0.0, 1.0)))
    if tangent.length < 0.1:
        tangent = normal.cross(Vector((0.0, 1.0, 0.0)))
    tangent.normalize()
    tangent = (tangent + normal.cross(tangent) * random.uniform(-0.5, 0.5)).normalized()
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.018, depth=0.062, location=local)
    s = bpy.context.object
    s.name = "GEO-HeadSprinkle"
    s.rotation_mode = "QUATERNION"
    s.rotation_quaternion = tangent.to_track_quat("Z", "Y")
    s.data.materials.append(random.choice(M_SPRINKLES))
    s.parent = head_root
    s.matrix_parent_inverse = Matrix.Identity(4)
    link(s, COL_HEAD)

# ---------------------------------------------------------------------------
# stage: board, ground, lights, cameras
# ---------------------------------------------------------------------------
bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=3.25, depth=0.08, location=(0, 0, -0.05))
board = bpy.context.object
board.name = "GEO-CakeBoard"
board.data.materials.append(M_BOARD)
link(board, COL_STAGE)


def add_backdrop():
    prof = []
    for i in range(9):
        prof.append((-12.0 + 14.0 * i / 8.0, -0.10))
    for i in range(1, 13):
        a = -math.pi * 0.5 + (math.pi * 0.5) * i / 12.0
        prof.append((2.0 + 4.0 * math.cos(a), 3.9 + 4.0 * math.sin(a)))
    for i in range(1, 6):
        prof.append((6.0, 3.9 + 5.1 * i / 5.0))
    verts = []
    faces = []
    for (y, z) in prof:
        verts.append((-9.0, y, z))
        verts.append((9.0, y, z))
    for i in range(len(prof) - 1):
        a = 2 * i
        b = 2 * i + 1
        c = 2 * (i + 1) + 1
        d = 2 * (i + 1)
        faces.append((a, b, c, d))
    mesh = bpy.data.meshes.new("GEO-BackdropMesh")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    o = bpy.data.objects.new("GEO-Backdrop", mesh)
    COL_STAGE.objects.link(o)
    o.data.materials.append(M_GROUND)
    return o


backdrop = add_backdrop()
backdrop.hide_render = True

bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -0.10))
ground = bpy.context.object
ground.name = "GEO-Ground"
ground.data.materials.append(M_GROUND)
link(ground, COL_STAGE)


def add_area(name, loc, energy, size, color=(1.0, 1.0, 1.0), target=(0, 0, 0.8)):
    data = bpy.data.lights.new(name, type="AREA")
    data.energy = energy
    data.shape = "DISK"
    data.size = size
    data.color = color
    o = bpy.data.objects.new(name, data)
    COL_STAGE.objects.link(o)
    o.location = loc
    look_at(o, target)
    return o


add_area("LGT-Key", (4.5, -6.0, 7.0), 480, 5.0, (1.0, 0.93, 0.84))
add_area("LGT-Fill", (-5.0, -3.0, 4.0), 170, 6.0, (0.82, 0.90, 1.0))
add_area("LGT-Rim", (0.0, 4.8, 5.5), 300, 4.0, (1.0, 0.95, 0.88))

world = bpy.data.worlds.new("W-Cake")
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
bg.inputs[0].default_value = (0.91, 0.84, 0.74, 1.0)
bg.inputs[1].default_value = 0.38
scene.world = world
scene.view_settings.exposure = -0.45

# cameras
cam_data = bpy.data.cameras.new("CAM-Hero")
cam = bpy.data.objects.new("CAM-Hero", cam_data)
COL_STAGE.objects.link(cam)
scene.camera = cam
cam.location = (7.2, -8.2, 5.0)
cam_data.lens = 62
cam_data.sensor_width = 36
look_at(cam, (0.0, 0.0, 0.9))

head_cam_data = bpy.data.cameras.new("CAM-Head")
head_cam = bpy.data.objects.new("CAM-Head", head_cam_data)
COL_STAGE.objects.link(head_cam)
head_cam.location = (4.7, -5.6, 3.6)
head_cam_data.lens = 74
head_cam_data.sensor_width = 36
look_at(head_cam, head_pos + Vector((0, -0.05, -0.06)))

top_cam_data = bpy.data.cameras.new("CAM-Top")
top_cam = bpy.data.objects.new("CAM-Top", top_cam_data)
COL_STAGE.objects.link(top_cam)
top_cam.location = (0.0, 0.0, 12.0)
top_cam_data.type = "ORTHO"
top_cam_data.ortho_scale = 7.8
# straight-down camera: keep the default orientation so +Y is up in frame
top_cam.rotation_euler = (0.0, 0.0, 0.0)

# ---------------------------------------------------------------------------
# save + renders
# ---------------------------------------------------------------------------
bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
print("SAVED", BLEND_OUT)


def render(path, res, camera, transparent=False):
    scene.camera = camera
    scene.render.resolution_x = res
    scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = transparent
    if transparent:
        scene.render.image_settings.color_mode = "RGBA"
    else:
        scene.render.image_settings.color_mode = "RGB"
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDERED", path)


render(os.path.join(OUT, BASE + "_hero.png"), RES, cam, transparent=False)

# head asset: keep only head parts + lights/cameras
HEAD_KEEP = (
    "CTRL-CakeHead", "GEO-CakeHead", "GEO-CakeSnout", "GEO-HeadCollar",
    "GEO-EyeRim", "GEO-Eye", "GEO-EyeHi", "GEO-Blush",
    "GEO-Mouth", "GEO-Tongue", "GEO-Nostril", "GEO-HeadSprinkle",
)
renderables = [o for o in bpy.data.objects if o.type in {"MESH", "CURVE"}]
for o in renderables:
    o.hide_render = not any(o.name.startswith(p) for p in HEAD_KEEP)
scene.render.film_transparent = True
render(os.path.join(OUT, BASE + "_head.png"), 768, head_cam, transparent=True)

# restore, top view: hide the stage so the ring reads as a clean cutout
for o in renderables:
    o.hide_render = False
swirl_template.hide_render = True
for stage_name in ("GEO-Ground", "GEO-Backdrop"):
    stage_obj = bpy.data.objects.get(stage_name)
    if stage_obj:
        stage_obj.hide_render = True
render(os.path.join(OUT, BASE + "_top.png"), 768, top_cam, transparent=True)

print("DONE")
