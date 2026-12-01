"""Gluttonous Snake — a stylized Snake-game diorama for Blender 5.2.

Run headless:
  blender --background --factory-startup --python build_snake.py -- preview
  blender --background --factory-startup --python build_snake.py -- final

Creates:
  snake_game.blend
  renders/hero.png, closeup.png, top.png
  snake_game.glb
"""
import bpy
import bmesh
import math
import os
import sys
import random
import numpy as np
from mathutils import Vector, Matrix, Quaternion, Euler

# ----------------------------------------------------------------------------
# Configuration
# ----------------------------------------------------------------------------
ROOT = r"D:\code\snake"
RENDER_DIR = os.path.join(ROOT, "renders")
BLEND_PATH = os.path.join(ROOT, "snake_game.blend")
GLB_PATH = os.path.join(ROOT, "snake_game.glb")
QUALITY = "preview"
if "--" in sys.argv:
    tail = sys.argv[sys.argv.index("--") + 1:]
    if tail:
        QUALITY = tail[0]

if QUALITY == "final":
    RES = 1600
    SAMPLES = 64
else:
    RES = 720
    SAMPLES = 24

random.seed(7)
os.makedirs(RENDER_DIR, exist_ok=True)

# ----------------------------------------------------------------------------
# Palette (sRGB hex) and small helpers
# ----------------------------------------------------------------------------
def srgb(hex_code):
    h = hex_code.lstrip("#")
    vals = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    def to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return tuple(to_lin(c) for c in vals)

PAL = {
    "snake_a": "#3E9E58",
    "snake_b": "#378F4E",
    "snake_dark": "#1E6138",
    "belly": "#F2D98A",
    "eye_white": "#FFF7E6",
    "iris": "#F0A32E",
    "pupil": "#15120F",
    "mouth": "#4A1F1A",
    "tongue": "#E8505B",
    "tile_a": "#C2DCA9",
    "tile_b": "#F8E9C7",
    "line": "#7FA46B",
    "board": "#DEB277",
    "board_dark": "#245145",
    "ground": "#D6BE9D",
    "apple": "#D63A2F",
    "apple_dark": "#A92A22",
    "flesh": "#F7E6B0",
    "stem": "#6B4A2F",
    "leaf": "#4F8C3A",
    "grass": "#5E9E4A",
    "daisy": "#FFF4DE",
    "spot": "#2A6B43",
}

def lerp(a, b, t):
    return a + (b - a) * t

def smoothstep(edge0, edge1, x):
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)

def rgbsafe(c, alpha=1.0):
    return (c[0], c[1], c[2], alpha)

# ----------------------------------------------------------------------------
# Scene / object utilities
# ----------------------------------------------------------------------------
def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.02
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 8
    scene.cycles.diffuse_bounces = 4
    scene.cycles.glossy_bounces = 4
    scene.cycles.transmission_bounces = 4
    scene.cycles.transparent_max_bounces = 6
    scene.render.resolution_x = RES
    scene.render.resolution_y = RES
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"
    try:
        scene.view_settings.look = "None"
    except Exception:
        pass
    scene.view_settings.exposure = 0.0
    scene.render.threads_mode = "AUTO"
    return scene

SCENE = reset_scene()

def new_collection(name, parent=None):
    coll = bpy.data.collections.new(name)
    (parent or SCENE.collection).children.link(coll)
    return coll

COL_SNAKE = new_collection("COL_Snake")
COL_ENV = new_collection("COL_Environment")
COL_LIGHTS = new_collection("COL_Lights")
COL_CAMS = new_collection("COL_Cameras")

def move_to(obj, coll):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    coll.objects.link(obj)

def deselect():
    for o in bpy.context.selected_objects:
        o.select_set(False)

def make_active(obj):
    deselect()
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

def apply_mod(obj, mod_name):
    make_active(obj)
    with bpy.context.temp_override(object=obj, active_object=obj,
                                   selected_objects=[obj],
                                   selected_editable_objects=[obj]):
        bpy.ops.object.modifier_apply(modifier=mod_name)

def shade_smooth(obj):
    if obj.type == "MESH":
        for p in obj.data.polygons:
            p.use_smooth = True

def add_bevel(obj, width=0.1, segments=4, angle=0.6):
    m = obj.modifiers.new("Bevel", "BEVEL")
    m.width = width
    m.segments = segments
    m.limit_method = "ANGLE"
    m.angle_limit = angle
    return m

def add_subsurf(obj, levels=1, render=2):
    m = obj.modifiers.new("Subdivision", "SUBSURF")
    m.levels = levels
    m.render_levels = render
    return m

def uv_sphere(name, radius=1.0, segments=32, rings=16, coll=COL_ENV):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings,
                                         radius=radius, location=(0, 0, 0))
    obj = bpy.context.object
    obj.name = name
    move_to(obj, coll)
    shade_smooth(obj)
    return obj

def rounded_cube(name, size, bevel=0.15, segments=5, coll=COL_ENV):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 0))
    obj = bpy.context.object
    obj.name = name
    obj.scale = (size[0] * 0.5, size[1] * 0.5, size[2] * 0.5)
    make_active(obj)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    m = add_bevel(obj, bevel, segments)
    apply_mod(obj, m.name)
    move_to(obj, coll)
    return obj

# ----------------------------------------------------------------------------
# Materials
# ----------------------------------------------------------------------------
def base_material(name, hex_color, roughness=0.5, metallic=0.0,
                  coat=0.0, coat_rough=0.2, sss=0.0, emission=None,
                  emission_strength=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.diffuse_color = rgbsafe(srgb(hex_color))
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    col = srgb(hex_color)
    bsdf.inputs["Base Color"].default_value = rgbsafe(col)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Coat Weight"].default_value = coat
    bsdf.inputs["Coat Roughness"].default_value = coat_rough
    if sss:
        bsdf.inputs["Subsurface Weight"].default_value = sss
        bsdf.inputs["Subsurface Radius"].default_value = (0.15, 0.06, 0.03)
        bsdf.inputs["Subsurface Scale"].default_value = 0.05
    if emission:
        bsdf.inputs["Emission Color"].default_value = rgbsafe(srgb(emission))
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat

def add_noise_bump(mat, scale=9.0, detail=3.0, strength=0.08, distance=0.02):
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.new("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = scale
    tex.inputs["Detail"].default_value = detail
    tex.inputs["Roughness"].default_value = 0.55
    coord = nt.nodes.new("ShaderNodeTexCoord")
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = strength
    bump.inputs["Distance"].default_value = distance
    nt.links.new(coord.outputs["Object"], tex.inputs["Vector"])
    nt.links.new(tex.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

MAT = {}
MAT["snake"] = base_material("MAT_SnakeSkin", PAL["snake_a"], roughness=0.44,
                            coat=0.10, coat_rough=0.26, sss=0.035)
MAT["snake_head"] = base_material("MAT_SnakeHead", PAL["snake_a"], roughness=0.44,
                                 coat=0.10, coat_rough=0.26, sss=0.035)
MAT["spot"] = base_material("MAT_DorsalMarkings", PAL["spot"], roughness=0.55, coat=0.0)
MAT["eye_white"] = base_material("MAT_EyeSclera", PAL["eye_white"], roughness=0.18, coat=0.35)
MAT["iris"] = base_material("MAT_Iris", PAL["iris"], roughness=0.22, coat=0.3)
MAT["pupil"] = base_material("MAT_Pupil", PAL["pupil"], roughness=0.1, coat=0.45)
MAT["highlight"] = base_material("MAT_EyeHighlight", "#FFFFFF", roughness=0.1,
                                emission="#FFFFFF", emission_strength=2.0)
MAT["mouth"] = base_material("MAT_Mouth", PAL["mouth"], roughness=0.55)
MAT["tongue"] = base_material("MAT_Tongue", PAL["tongue"], roughness=0.28, coat=0.3, sss=0.06)
MAT["board"] = base_material("MAT_BoardRim", PAL["board"], roughness=0.55)
MAT["board_dark"] = base_material("MAT_BoardUnder", PAL["board_dark"], roughness=0.45, coat=0.1)
MAT["ground"] = base_material("MAT_Ground", PAL["ground"], roughness=0.8)
MAT["line"] = base_material("MAT_GridLines", PAL["line"], roughness=0.65)
MAT["apple"] = base_material("MAT_Apple", PAL["apple"], roughness=0.26, coat=0.35, coat_rough=0.12)
MAT["apple_dark"] = base_material("MAT_AppleShadow", PAL["apple_dark"], roughness=0.4)
MAT["flesh"] = base_material("MAT_AppleFlesh", PAL["flesh"], roughness=0.5, sss=0.08)
add_noise_bump(MAT["flesh"], scale=34.0, detail=4.0, strength=0.18, distance=0.01)
MAT["stem"] = base_material("MAT_AppleStem", PAL["stem"], roughness=0.65)
MAT["leaf"] = base_material("MAT_AppleLeaf", PAL["leaf"], roughness=0.4, coat=0.15)
MAT["grass"] = base_material("MAT_Grass", PAL["grass"], roughness=0.55, coat=0.1)
MAT["daisy"] = base_material("MAT_Daisy", PAL["daisy"], roughness=0.5)
MAT["daisy_center"] = base_material("MAT_DaisyCenter", "#F2B632", roughness=0.5)

# Warm studio backdrop with a soft vertical gradient.
MAT["backdrop"] = base_material("MAT_Backdrop", "#E4CCAF", roughness=0.85)
bnt = MAT["backdrop"].node_tree
bbsdf = bnt.nodes.get("Principled BSDF")
bcoord = bnt.nodes.new("ShaderNodeTexCoord")
bsep = bnt.nodes.new("ShaderNodeSeparateXYZ")
bramp = bnt.nodes.new("ShaderNodeValToRGB")
bramp.color_ramp.elements[0].position = 0.01
bramp.color_ramp.elements[0].color = rgbsafe(srgb("#E6CFB2"))
bramp.color_ramp.elements[1].position = 0.42
bramp.color_ramp.elements[1].color = rgbsafe(srgb("#B99B7A"))
bnoise = bnt.nodes.new("ShaderNodeTexNoise")
bnoise.inputs["Scale"].default_value = 2.5
bnoise.inputs["Detail"].default_value = 3.0
bmix = bnt.nodes.new("ShaderNodeMixRGB")
bmix.blend_type = "MULTIPLY"
bmix.inputs["Fac"].default_value = 0.04
bnt.links.new(bcoord.outputs["Generated"], bsep.inputs["Vector"])
bnt.links.new(bsep.outputs["Z"], bramp.inputs["Fac"])
bnt.links.new(bcoord.outputs["Generated"], bnoise.inputs["Vector"])
bnt.links.new(bramp.outputs["Color"], bmix.inputs["Color1"])
bnt.links.new(bnoise.outputs["Color"], bmix.inputs["Color2"])
bnt.links.new(bmix.outputs["Color"], bbsdf.inputs["Base Color"])

def add_skin_bump(mat, scale=22.0, strength=0.18):
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    coord = nt.nodes.new("ShaderNodeTexCoord")
    # large soft wrinkles
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 9.0
    noise.inputs["Detail"].default_value = 4.0
    noise.inputs["Roughness"].default_value = 0.55
    # small polygonal scales
    vor = nt.nodes.new("ShaderNodeTexVoronoi")
    vor.feature = "DISTANCE_TO_EDGE"
    vor.inputs["Scale"].default_value = scale
    vor.inputs["Randomness"].default_value = 0.75
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.02
    ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    ramp.color_ramp.elements[1].position = 0.10
    ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    mix = nt.nodes.new("ShaderNodeMath")
    mix.operation = "ADD"
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = strength
    bump.inputs["Distance"].default_value = 0.012
    nt.links.new(coord.outputs["Object"], noise.inputs["Vector"])
    nt.links.new(coord.outputs["Object"], vor.inputs["Vector"])
    nt.links.new(vor.outputs["Distance"], ramp.inputs["Fac"])
    nt.links.new(noise.outputs["Fac"], mix.inputs[0])
    nt.links.new(ramp.outputs["Color"], mix.inputs[1])
    nt.links.new(mix.outputs["Value"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

def rgb01(hex_code):
    h = hex_code.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float32)

def lin_rgb(hex_code):
    return np.array(srgb(hex_code), dtype=np.float32)

def np_smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)

def make_body_texture():
    """Paint the snake skin in UV space: banded green back, butter belly,
    and soft leaf-shaped dorsal markings.  The UV seam sits on the belly."""
    W, H = 1024, 512
    u = (np.arange(W, dtype=np.float32) + 0.5) / W
    v = (np.arange(H, dtype=np.float32) + 0.5) / H
    U, V = np.meshgrid(u, v)
    band = (np.floor(V * 26.0).astype(np.int32) % 2)
    col = np.where(band[..., None] == 0,
                   lin_rgb(PAL["snake_a"]), lin_rgb(PAL["snake_b"])).astype(np.float32)
    # Belly runs along both edges of U (the seam).
    belly_dist = np.minimum(U, 1.0 - U)
    belly = 1.0 - np_smoothstep(0.085, 0.145, belly_dist)
    belly_col = lin_rgb(PAL["belly"])
    col = col * (1.0 - belly[..., None]) + belly_col * belly[..., None]
    # Belly scutes.
    scute = (np.mod(V * 58.0, 1.0) < 0.045) & (belly > 0.18)
    col[scute] *= 0.93
    # Dorsal markings are intentionally omitted: the Snake-game body reads
    # cleaner as a solid green segmented tube with a butter belly.
    # (PAL["spot"] is still used for the eye rims.)
    # Subtle organic mottling.
    mottle = 0.014 * np.sin(41.0 * U + 1.3) * np.sin(57.0 * V + 0.5)
    col = np.clip(col * (1.0 + mottle[..., None]), 0.0, 1.0)
    rgba = np.dstack([col, np.ones((H, W, 1), dtype=np.float32)])
    img = bpy.data.images.new("TEX_SnakeBody", width=W, height=H, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(rgba.astype(np.float32).ravel())
    tex_dir = os.path.join(ROOT, "textures")
    os.makedirs(tex_dir, exist_ok=True)
    path = os.path.join(tex_dir, "snake_body.png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    img.pack()
    print("TEXTURE", path)
    return img

BODY_TEX = make_body_texture()

# Body shader: hand-painted skin texture + subtle scale bump.
body_mat = MAT["snake"]
nt = body_mat.node_tree
bsdf = nt.nodes.get("Principled BSDF")
tex_node = nt.nodes.new("ShaderNodeTexImage")
tex_node.image = BODY_TEX
tex_node.interpolation = "Linear"
tex_node.extension = "REPEAT"
uv_node = nt.nodes.new("ShaderNodeUVMap")
uv_node.uv_map = "UVMap"
nt.links.new(uv_node.outputs["UV"], tex_node.inputs["Vector"])
nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
add_skin_bump(body_mat, scale=24.0, strength=0.16)
add_skin_bump(MAT["snake_head"], scale=30.0, strength=0.10)

# ----------------------------------------------------------------------------
# Board
# ----------------------------------------------------------------------------
def rounded_rect_verts(w, h, r, seg=10):
    pts = []
    corners = [(w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90),
               (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)]
    for cx, cy, a0 in corners:
        for i in range(seg + 1):
            a = math.radians(a0 + 90.0 * i / seg)
            pts.append(Vector((cx + r * math.cos(a), cy + r * math.sin(a), 0)))
    return pts

def rounded_plate(name, w, h, r, thickness=0.02, coll=COL_ENV):
    pts = rounded_rect_verts(w, h, r, 12)
    me = bpy.data.meshes.new(name + "_mesh")
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    bm.faces.new(vs)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    coll.objects.link(obj)
    sol = obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = thickness
    sol.offset = 0.0
    apply_mod(obj, sol.name)
    shade_smooth(obj)
    return obj

board_base = rounded_cube("SM_Board_Base", (10.0, 10.0, 0.55), bevel=0.36, segments=6, coll=COL_ENV)
board_base.location = (0, 0, -0.275)
board_base.data.materials.append(MAT["board"])

board_under = rounded_cube("SM_Board_Underlay", (10.24, 10.24, 0.14), bevel=0.22, segments=5, coll=COL_ENV)
board_under.location = (0, 0, -0.63)
board_under.data.materials.append(MAT["board_dark"])

checker = rounded_plate("SM_Board_Top", 9.0, 9.0, 0.16, thickness=0.03, coll=COL_ENV)
checker.location = (0, 0, 0.006)

# Chunky raised frame around the playfield.
def rounded_loop(w, h, r, seg=12):
    pts = rounded_rect_verts(w, h, r, seg)
    if (pts[0] - pts[-1]).length < 1e-6:
        pts = pts[:-1]
    return pts

def rounded_ring(name, outer, inner, thickness, coll=COL_ENV):
    po = rounded_loop(outer[0], outer[1], outer[2], 12)
    pi = rounded_loop(inner[0], inner[1], inner[2], 12)
    n = len(po)
    verts = [Vector((p.x, p.y, 0)) for p in po] + [Vector((p.x, p.y, 0)) for p in pi]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
    me = bpy.data.meshes.new(name + "_mesh")
    me.from_pydata(verts, [], faces)
    me.update()
    obj = bpy.data.objects.new(name, me)
    coll.objects.link(obj)
    sol = obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = thickness
    sol.offset = 0.0
    apply_mod(obj, sol.name)
    bev = add_bevel(obj, 0.025, 3)
    apply_mod(obj, bev.name)
    obj.data.materials.append(MAT["board"])
    return obj

board_ring = rounded_ring("SM_Board_Frame", (10.02, 10.02, 0.38), (9.04, 9.04, 0.20), 0.11)
board_ring.location = (0, 0, 0.055)

# Checker material, driven by object-space coordinates.
checker_mat = bpy.data.materials.new("MAT_Board_Checker")
checker_mat.use_nodes = True
c_nt = checker_mat.node_tree
c_bsdf = c_nt.nodes.get("Principled BSDF")
c_bsdf.inputs["Roughness"].default_value = 0.62
coord = c_nt.nodes.new("ShaderNodeTexCoord")
mapping = c_nt.nodes.new("ShaderNodeMapping")
mapping.inputs["Scale"].default_value = (1.0, 1.0, 1.0)
checker_tex = c_nt.nodes.new("ShaderNodeTexChecker")
checker_tex.inputs["Scale"].default_value = 1.0
checker_tex.inputs["Color1"].default_value = rgbsafe(srgb(PAL["tile_a"]))
checker_tex.inputs["Color2"].default_value = rgbsafe(srgb(PAL["tile_b"]))
c_nt.links.new(coord.outputs["Object"], mapping.inputs["Vector"])
c_nt.links.new(mapping.outputs["Vector"], checker_tex.inputs["Vector"])
c_nt.links.new(checker_tex.outputs["Color"], c_bsdf.inputs["Base Color"])
checker.data.materials.append(checker_mat)

# Thin raised grid lines give the board a tactile, toy-like surface.
grid_objs = []
for i in range(-4, 5):
    for axis in ("x", "y"):
        if axis == "x":
            obj = rounded_cube(f"SM_Grid_{axis}_{i}", (0.026, 8.96, 0.018), bevel=0.005, segments=2, coll=COL_ENV)
            obj.location = (i, 0, 0.036)
        else:
            obj = rounded_cube(f"SM_Grid_{axis}_{i}", (8.96, 0.026, 0.018), bevel=0.005, segments=2, coll=COL_ENV)
            obj.location = (0, i, 0.036)
        obj.data.materials.append(MAT["line"])
        grid_objs.append(obj)

# Merge grid lines into one tidy object.
deselect()
for o in grid_objs:
    o.select_set(True)
bpy.context.view_layer.objects.active = grid_objs[0]
bpy.ops.object.join()
grid = bpy.context.object
grid.name = "SM_Board_Grid"
move_to(grid, COL_ENV)
if grid.data.materials:
    pass

# ----------------------------------------------------------------------------
# Snake body — Catmull-Rom spline sampled by arc length
# ----------------------------------------------------------------------------
CTRL = [
    Vector((-3.85, 2.85, 0.08)),
    Vector((-2.45, 3.00, 0.12)),
    Vector((-0.45, 2.85, 0.18)),
    Vector((1.35, 2.35, 0.24)),
    Vector((2.80, 1.25, 0.30)),
    Vector((3.05, -0.30, 0.30)),
    Vector((2.05, -1.60, 0.30)),
    Vector((0.40, -2.25, 0.30)),
    Vector((-1.40, -2.05, 0.30)),
    Vector((-2.95, -0.90, 0.30)),
    Vector((-3.15, 0.55, 0.30)),
    Vector((-2.35, 1.75, 0.46)),
    Vector((-1.20, 2.25, 0.98)),
    Vector((0.05, 2.35, 1.58)),
    Vector((1.25, 1.95, 2.12)),
    Vector((2.25, 1.02, 2.46)),
]

def catmull_rom(points, per_seg=64):
    pts = [points[0] - (points[1] - points[0])] + list(points) + [points[-1] + (points[-1] - points[-2])]
    out = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for j in range(per_seg):
            t = j / per_seg
            t2, t3 = t * t, t * t * t
            p = 0.5 * ((2 * p1) + (-p0 + p2) * t +
                       (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 +
                       (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
            out.append(p)
    out.append(points[-1])
    return out

def resample_polyline(pts, n):
    lengths = [0.0]
    for i in range(1, len(pts)):
        lengths.append(lengths[-1] + (pts[i] - pts[i - 1]).length)
    total = lengths[-1]
    out = []
    j = 0
    for k in range(n):
        target = total * k / (n - 1)
        while j < len(lengths) - 2 and lengths[j + 1] < target:
            j += 1
        span = lengths[j + 1] - lengths[j]
        t = 0.0 if span == 0 else (target - lengths[j]) / span
        out.append(pts[j].lerp(pts[j + 1], t))
    return out, total

RAW = catmull_rom(CTRL, 56)
PATH, TOTAL_LEN = resample_polyline(RAW, 340)
NRING = 32

RADIUS_KEYS = [
    (0.000, 0.012),
    (0.012, 0.075),
    (0.035, 0.145),
    (0.080, 0.215),
    (0.150, 0.270),
    (0.260, 0.310),
    (0.420, 0.330),
    (0.580, 0.318),
    (0.700, 0.305),
    (0.800, 0.308),
    (0.880, 0.325),
    (0.950, 0.350),
    (1.000, 0.365),
]

def radius_at(s):
    for i in range(len(RADIUS_KEYS) - 1):
        s0, r0 = RADIUS_KEYS[i]
        s1, r1 = RADIUS_KEYS[i + 1]
        if s0 <= s <= s1:
            t = (s - s0) / (s1 - s0)
            t = t * t * (3 - 2 * t)
            return lerp(r0, r1, t)
    return RADIUS_KEYS[-1][1]

def build_body():
    pts = []
    tans = []
    n = len(PATH)
    for i in range(n):
        p = PATH[i]
        if i == 0:
            t = (PATH[1] - PATH[0]).normalized()
        elif i == n - 1:
            t = (PATH[-1] - PATH[-2]).normalized()
        else:
            t = (PATH[i + 1] - PATH[i - 1]).normalized()
        tans.append(t)
    # Keep the belly down: build frames from world up.
    up = Vector((0, 0, 1))
    frames = []
    for t in tans:
        nrm = (up - t * up.dot(t))
        if nrm.length < 1e-5:
            nrm = Vector((0, 1, 0)) - t * t.y
        nrm.normalize()
        binorm = t.cross(nrm).normalized()
        frames.append((nrm, binorm))

    verts = []
    faces = []
    radii = []
    for i, p in enumerate(PATH):
        s = i / (n - 1)
        r = radius_at(s)
        # gentle segment constrictions, aligned with the painted bands
        r *= 1.0 + 0.011 * math.cos(2.0 * math.pi * s * 26.0)
        radii.append(r)
        # seat the grounded part on the board, without letting the tail float
        p = p.copy()
        p.z = max(p.z, 0.012 + r * 0.92)
        nrm, binorm = frames[i]
        for k in range(NRING):
            a = math.pi + 2.0 * math.pi * k / NRING
            off = nrm * (math.cos(a) * r) + binorm * (math.sin(a) * r)
            verts.append(p + off)
    # quads
    for i in range(n - 1):
        for k in range(NRING):
            a = i * NRING + k
            b = i * NRING + (k + 1) % NRING
            c = (i + 1) * NRING + (k + 1) % NRING
            d = (i + 1) * NRING + k
            faces.append((a, b, c, d))
    # caps
    tail_center = len(verts)
    verts.append(PATH[0].copy())
    head_center = len(verts)
    p_end = PATH[-1].copy()
    p_end.z = max(p_end.z, 0.012 + radii[-1] * 0.92)
    verts.append(p_end)
    for k in range(NRING):
        a = k
        b = (k + 1) % NRING
        faces.append((tail_center, b, a))
        a2 = (n - 1) * NRING + k
        b2 = (n - 1) * NRING + (k + 1) % NRING
        faces.append((head_center, a2, b2))

    me = bpy.data.meshes.new("SM_SnakeBody_mesh")
    me.from_pydata(verts, [], faces)
    me.update()
    obj = bpy.data.objects.new("SM_SnakeBody", me)
    COL_SNAKE.objects.link(obj)
    for p in me.polygons:
        p.use_smooth = True

    # Cylindrical UVs, seam hidden along the belly.  UVs are per-loop so the
    # wrap face samples the texture across the seam correctly.
    uv_layer = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        if poly.loop_total == 4:
            ks = [me.loops[li].vertex_index % NRING for li in poly.loop_indices]
            wraps = (0 in ks and (NRING - 1) in ks)
            for li in poly.loop_indices:
                vi = me.loops[li].vertex_index
                if vi >= n * NRING:
                    uu, vv = 0.5, 0.0
                else:
                    k = vi % NRING
                    ring = vi // NRING
                    uu = k / NRING
                    if wraps and k == 0:
                        uu = 1.0
                    vv = ring / (n - 1)
                uv_layer.data[li].uv = (uu, vv)
        else:
            for li in poly.loop_indices:
                uv_layer.data[li].uv = (0.5, 0.0)

    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(MAT["snake"])
    add_subsurf(obj, 1, 2)
    return obj, radii

BODY, BODY_RADII = build_body()

def build_dorsal_ridge():
    n = len(PATH)
    verts = []
    faces = []
    for i, p in enumerate(PATH):
        s = i / (n - 1)
        r = radius_at(s) * (1.0 + 0.011 * math.cos(2.0 * math.pi * s * 26.0))
        p = p.copy()
        p.z = max(p.z, 0.012 + r * 0.92)
        if i == 0:
            t = (PATH[1] - PATH[0]).normalized()
        elif i == n - 1:
            t = (PATH[-1] - PATH[-2]).normalized()
        else:
            t = (PATH[i + 1] - PATH[i - 1]).normalized()
        nrm = (Vector((0, 0, 1)) - t * t.z).normalized()
        b = t.cross(nrm).normalized()
        width = max(0.012, 0.075 * smoothstep(0.02, 0.14, r))
        half = width * 0.5
        rr = math.sqrt(max(r * r - half * half, 0.0))
        base = p + nrm * (rr + 0.004)
        verts.append(base + b * half)
        verts.append(base - b * half)
    for i in range(n - 1):
        a = i * 2
        faces.append((a, a + 1, a + 3, a + 2))
    me = bpy.data.meshes.new("SM_DorsalRidge_mesh")
    me.from_pydata(verts, [], faces)
    me.update()
    obj = bpy.data.objects.new("SM_DorsalRidge", me)
    COL_SNAKE.objects.link(obj)
    shade_smooth(obj)
    sol = obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.008
    sol.offset = 0.0
    apply_mod(obj, sol.name)
    bev = add_bevel(obj, 0.004, 3)
    apply_mod(obj, bev.name)
    obj.data.materials.append(MAT["snake_head"])
    return obj

RIDGE = None  # The padded spine was too seam-like; the grooves carry the read.

# ----------------------------------------------------------------------------
# Head
# ----------------------------------------------------------------------------
HEAD_DIR = Vector((0.60, -0.77, -0.055)).normalized()
HEAD_BASE = PATH[-1].copy()
HEAD_BASE.z = max(HEAD_BASE.z, 0.012 + BODY_RADII[-1] * 0.92)
HEAD_CENTER = HEAD_BASE + HEAD_DIR * 0.55

head_ctrl = bpy.data.objects.new("CTRL_Head", None)
COL_SNAKE.objects.link(head_ctrl)
head_ctrl.empty_display_type = "SPHERE"
head_ctrl.empty_display_size = 0.5
head_ctrl.location = HEAD_CENTER
head_ctrl.rotation_mode = "QUATERNION"
head_ctrl.rotation_quaternion = HEAD_DIR.to_track_quat("Y", "Z")

def parent_to_head(obj):
    obj.parent = head_ctrl
    obj.matrix_parent_inverse = Matrix.Identity(4)
    return obj

HEAD = uv_sphere("SM_SnakeHead", 1.0, 64, 32, COL_SNAKE)
me = HEAD.data
for v in me.vertices:
    x, y, z = v.co
    t = (y + 1.0) * 0.5  # 0 back, 1 snout
    width = 0.60 * (0.83 + 0.26 * math.sin(math.pi * t) - 0.21 * t ** 3)
    height = 0.50 * (0.90 + 0.18 * math.sin(math.pi * t) - 0.30 * t ** 3)
    # jaw / chin: flatten the underside a little and give it a soft chin
    zz = z * height
    if zz < 0:
        zz *= 0.86
    zz -= 0.075 * t ** 2
    # push the lower front out into a soft muzzle
    front = smoothstep(0.40, 1.0, t)
    low = smoothstep(0.12, -0.20, zz)
    yy = y * 0.78 + 0.045 * t ** 2 + 0.105 * front * low
    xx = x * width * (1.0 + 0.07 * front * low)
    v.co = Vector((xx, yy, zz))
me.update()
shade_smooth(HEAD)
HEAD.data.materials.append(MAT["snake_head"])
add_subsurf(HEAD, 1, 2)
parent_to_head(HEAD)

# A soft brow ridge / cheek shape on each side adds friendly volume.
for side in (-1, 1):
    cheek = uv_sphere(f"SM_Cheek_{'L' if side < 0 else 'R'}", 1.0, 28, 16, COL_SNAKE)
    cheek.scale = (0.14, 0.18, 0.10)
    cheek.location = (side * 0.32, 0.30, -0.10)
    cheek.rotation_euler = (0, 0, side * 0.12)
    cheek.data.materials.append(MAT["snake_head"])
    parent_to_head(cheek)

# Smile line, wrapped onto the head surface.
def make_curve_object(name, pts, bevel=0.02, radii=None, mat=None, coll=COL_SNAKE,
                      resolution=12, fill_caps=True):
    cu = bpy.data.curves.new(name + "_curve", type="CURVE")
    cu.dimensions = "3D"
    cu.resolution_u = resolution
    cu.bevel_depth = bevel
    cu.bevel_resolution = 4
    cu.use_fill_caps = fill_caps
    sp = cu.splines.new("BEZIER")
    sp.bezier_points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        bp = sp.bezier_points[i]
        bp.co = p
        bp.handle_left_type = "AUTO"
        bp.handle_right_type = "AUTO"
        if radii:
            bp.radius = radii[i]
    obj = bpy.data.objects.new(name, cu)
    coll.objects.link(obj)
    if mat:
        cu.materials.append(mat)
    return obj

smile_pts = [
    Vector((-0.325, 0.720, -0.080)),
    Vector((-0.195, 0.820, -0.180)),
    Vector((0.000, 0.855, -0.210)),
    Vector((0.195, 0.820, -0.180)),
    Vector((0.325, 0.720, -0.080)),
]
smile = make_curve_object("SM_Smile", smile_pts, bevel=0.024,
                          radii=[0.35, 0.8, 1.0, 0.8, 0.35], mat=MAT["mouth"])
smile.location = (0, 0, 0)
parent_to_head(smile)
sw = smile.modifiers.new("Shrinkwrap", "SHRINKWRAP")
sw.target = HEAD
sw.wrap_method = "NEAREST_SURFACEPOINT"
sw.offset = 0.014

# Tongue: stem + two forks, slightly curled.
tongue_pts = [
    Vector((0.0, 0.80, -0.215)),
    Vector((0.0, 0.90, -0.275)),
    Vector((0.01, 1.04, -0.315)),
    Vector((0.02, 1.15, -0.305)),
]
tongue = make_curve_object("SM_Tongue", tongue_pts, bevel=0.032,
                           radii=[0.9, 0.75, 0.55, 0.35], mat=MAT["tongue"])
parent_to_head(tongue)
for side, name in ((-1, "L"), (1, "R")):
    fork = make_curve_object(f"SM_TongueFork_{name}", [
        Vector((0.02, 1.12, -0.305)),
        Vector((side * 0.060, 1.25, -0.320)),
        Vector((side * 0.120, 1.35, -0.340)),
    ], bevel=0.024, radii=[0.8, 0.55, 0.2], mat=MAT["tongue"])
    parent_to_head(fork)
    tip = uv_sphere(f"SM_TongueTip_{name}", 0.015, 12, 8, COL_SNAKE)
    tip.location = (side * 0.120, 1.35, -0.340)
    tip.data.materials.append(MAT["tongue"])
    parent_to_head(tip)

# Eyes
for side, name in ((-1, "L"), (1, "R")):
    eye_dir = Vector((side * 0.26, 0.95, 0.15)).normalized()
    eye_center = Vector((side * 0.350, 0.590, 0.180))
    eye_rot = eye_dir.to_track_quat("Z", "Y")

    sclera = uv_sphere(f"SM_Eye_{name}", 0.192, 48, 28, COL_SNAKE)
    sclera.location = eye_center
    sclera.data.materials.append(MAT["eye_white"])
    parent_to_head(sclera)

    iris = uv_sphere(f"SM_Iris_{name}", 1.0, 32, 18, COL_SNAKE)
    iris.scale = (0.118, 0.118, 0.045)
    iris.location = eye_center + eye_dir * 0.180
    iris.rotation_mode = "QUATERNION"
    iris.rotation_quaternion = eye_rot
    iris.data.materials.append(MAT["iris"])
    parent_to_head(iris)

    pupil = uv_sphere(f"SM_Pupil_{name}", 1.0, 28, 16, COL_SNAKE)
    pupil.scale = (0.055, 0.092, 0.027)
    pupil.location = eye_center + eye_dir * 0.199
    pupil.rotation_mode = "QUATERNION"
    pupil.rotation_quaternion = eye_rot
    pupil.data.materials.append(MAT["pupil"])
    parent_to_head(pupil)

    hl = uv_sphere(f"SM_EyeHighlight_{name}", 0.025, 16, 10, COL_SNAKE)
    hl.location = eye_center + eye_dir * 0.205 + Vector((-0.040 * side, 0.02, 0.058))
    hl.data.materials.append(MAT["highlight"])
    parent_to_head(hl)

    bpy.ops.mesh.primitive_torus_add(major_radius=0.187, minor_radius=0.014,
                                     major_segments=48, minor_segments=10,
                                     location=(0, 0, 0), rotation=(0, 0, 0))
    rim = bpy.context.object
    rim.name = f"SM_EyeRim_{name}"
    rim.location = eye_center + eye_dir * 0.008
    rim.rotation_mode = "QUATERNION"
    rim.rotation_quaternion = eye_rot
    rim.data.materials.append(MAT["spot"])
    shade_smooth(rim)
    parent_to_head(rim)

# Nostrils
for side, name in ((-1, "L"), (1, "R")):
    n = uv_sphere(f"SM_Nostril_{name}", 0.021, 16, 10, COL_SNAKE)
    n.scale = (1.0, 1.5, 0.55)
    n.location = (side * 0.100, 0.805, 0.055)
    n.data.materials.append(MAT["mouth"])
    parent_to_head(n)

# ----------------------------------------------------------------------------
# Apples
# ----------------------------------------------------------------------------
def make_apple(name, loc, size=1.0, bite=False):
    parts = []
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=32, radius=1.0, location=(0, 0, 0))
    apple = bpy.context.object
    apple.name = name
    move_to(apple, COL_ENV)
    me = apple.data
    for v in me.vertices:
        x, y, z = v.co
        # apple silhouette: slightly wider at the top, dimple at the crown
        theta = math.atan2(y, x)
        lobe = 1.0 + 0.018 * math.cos(5.0 * theta)
        x *= 0.62 * lobe
        y *= 0.62 * lobe
        z *= 0.58
        if z > 0.25:
            z -= 0.22 * math.exp(-(x * x + y * y) / 0.035)
        if z < -0.30:
            z += 0.06 * ((-z - 0.30) / 0.28)
        v.co = Vector((x, y, z))
    me.update()
    shade_smooth(apple)
    apple.data.materials.append(MAT["apple"])
    apple.data.materials.append(MAT["flesh"])

    if bite:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.31,
                                             location=(0.40, 0.28, 0.10))
        cutter = bpy.context.object
        cutter.name = name + "_BiteCutter"
        move_to(cutter, COL_ENV)
        cutter.data.materials.append(MAT["flesh"])
        bmod = apple.modifiers.new("Bite", "BOOLEAN")
        bmod.operation = "DIFFERENCE"
        bmod.object = cutter
        bmod.solver = "EXACT"
        try:
            bmod.material_mode = "TRANSFER"
        except Exception:
            pass
        apply_mod(apple, bmod.name)
        bpy.data.objects.remove(cutter, do_unlink=True)
        # Newly cut faces come through with the flesh material; make sure the
        # material slots are ordered predictably.
        if len(apple.data.materials) > 2:
            pass

    # Stem
    stem = make_curve_object(name + "_Stem", [
        Vector((0.0, 0.0, 0.42)),
        Vector((0.015, 0.01, 0.58)),
        Vector((0.05, 0.03, 0.72)),
    ], bevel=0.030, radii=[1.0, 0.8, 0.55], mat=MAT["stem"], coll=COL_ENV)
    # Leaf
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1.0, location=(0, 0, 0))
    leaf = bpy.context.object
    leaf.name = name + "_Leaf"
    move_to(leaf, COL_ENV)
    for v in leaf.data.vertices:
        x, y, z = v.co
        v.co = Vector((x * 0.22, y * 0.09, z * 0.018))
    leaf.data.update()
    shade_smooth(leaf)
    leaf.data.materials.append(MAT["leaf"])
    leaf.location = (0.13, 0.02, 0.63)
    leaf.rotation_euler = (0.25, -0.55, 0.7)

    for o in [apple, stem, leaf]:
        o.location = Vector(o.location) + Vector(loc)
        if o is not apple:
            o.location = Vector(o.location) + Vector(loc)
    # The loop above double-offsets non-apple parts; fix by absolute placement.
    # (stem/leaf were built near origin and then offset once too many times.)
    return apple, stem, leaf

# Build apples with explicit absolute placement to avoid compounding.
def make_apple_v2(name, loc, size=1.0, bite=False):
    parts = []
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=32, radius=1.0, location=(0, 0, 0))
    apple = bpy.context.object
    apple.name = name
    move_to(apple, COL_ENV)
    me = apple.data
    for v in me.vertices:
        x, y, z = v.co
        theta = math.atan2(y, x)
        lobe = 1.0 + 0.025 * math.cos(5.0 * theta)
        x *= 0.62 * lobe
        y *= 0.62 * lobe
        z *= 0.58
        if z > 0.25:
            z -= 0.26 * math.exp(-(x * x + y * y) / 0.035)
        if z < -0.30:
            z += 0.06 * ((-z - 0.30) / 0.28)
        taper = 1.0 + 0.05 * (z / 0.58)
        v.co = Vector((x * taper, y * taper, z))
    me.update()
    shade_smooth(apple)
    apple.data.materials.append(MAT["apple"])
    apple.data.materials.append(MAT["flesh"])
    apple.scale = (size, size, size)

    if bite:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.18,
                                             location=(0.46, -0.18, 0.26))
        cutter = bpy.context.object
        cutter.name = name + "_BiteCutter"
        move_to(cutter, COL_ENV)
        cutter.data.materials.append(MAT["flesh"])
        bmod = apple.modifiers.new("Bite", "BOOLEAN")
        bmod.operation = "DIFFERENCE"
        bmod.object = cutter
        bmod.solver = "EXACT"
        try:
            bmod.material_mode = "TRANSFER"
        except Exception:
            pass
        apply_mod(apple, bmod.name)
        bpy.data.objects.remove(cutter, do_unlink=True)
        # A couple of seeds make the bite read as fruit, not a hole.
        for i, (sx, sy, sz, rot) in enumerate([(0.43, -0.335, 0.255, 0.25),
                                               (0.46, -0.30, 0.165, -0.2)]):
            seed = uv_sphere(f"{name}_Seed_{i}", 1.0, 16, 10, COL_ENV)
            seed.scale = (0.016, 0.007, 0.030)
            seed.location = (sx, sy, sz)
            seed.rotation_euler = (rot, 0.1, 0.2)
            seed.data.materials.append(MAT["stem"])
            seed.parent = apple
            seed.matrix_parent_inverse = Matrix.Identity(4)

    stem = make_curve_object(name + "_Stem", [
        Vector((0.0, 0.0, 0.40)),
        Vector((0.015, 0.01, 0.56)),
        Vector((0.05, 0.03, 0.70)),
    ] , bevel=0.030, radii=[1.0, 0.8, 0.55], mat=MAT["stem"], coll=COL_ENV)

    # A proper pointed leaf, built flat and then tilted out from the stem.
    def make_leaf(obj_name, length, width):
        n = 14
        verts = []
        for i in range(n + 1):
            t = i / n
            x = t * length
            w = 0.5 * width * (math.sin(math.pi * t) ** 0.8 + 0.015)
            zc = 0.022 * (math.sin(math.pi * t) ** 0.7)
            verts.append(Vector((x, -w, 0.0)))
            verts.append(Vector((x, 0.0, zc)))
            verts.append(Vector((x, w, 0.0)))
        me = bpy.data.meshes.new(obj_name + "_mesh")
        faces = []
        for i in range(n):
            a = i * 3
            faces.append((a, a + 3, a + 4, a + 1))
            faces.append((a + 1, a + 4, a + 5, a + 2))
        me.from_pydata(verts, [], faces)
        me.update()
        obj = bpy.data.objects.new(obj_name, me)
        COL_ENV.objects.link(obj)
        sol = obj.modifiers.new("Solidify", "SOLIDIFY")
        sol.thickness = 0.009
        apply_mod(obj, sol.name)
        bev = add_bevel(obj, 0.003, 2)
        apply_mod(obj, bev.name)
        shade_smooth(obj)
        obj.data.materials.append(MAT["leaf"])
        return obj

    leaf = make_leaf(name + "_Leaf", 0.44, 0.23)
    leaf.rotation_euler = (0.35, 0.0, -0.90)
    leaf.location = (0.02, 0.00, 0.700)
    leaf2 = make_leaf(name + "_Leaf2", 0.30, 0.15)
    leaf2.rotation_euler = (0.20, 0.0, 0.55)
    leaf2.location = (-0.01, 0.02, 0.690)

    # Assemble in local space, then shift everything once into place.
    for o in [apple, stem, leaf, leaf2]:
        parts.append(o)
    for o in parts:
        o.location = Vector(o.location) * size
        o.location = Vector(o.location) + Vector(loc)
    if size != 1.0:
        for o in (stem, leaf, leaf2):
            o.scale = (o.scale.x * size, o.scale.y * size, o.scale.z * size)
    return apple, stem, leaf

APPLE1, STEM1, LEAF1 = make_apple_v2("SM_Apple_Hero", (2.55, -3.50, 0.62), size=1.0, bite=False)
APPLE2, STEM2, LEAF2 = make_apple_v2("SM_Apple_Small", (-3.40, -3.00, 0.44), size=0.72, bite=False)
APPLE3, STEM3, LEAF3 = make_apple_v2("SM_Apple_Back", (3.55, 2.95, 0.38), size=0.62, bite=False)

# ----------------------------------------------------------------------------
# Grass tufts + daisies around the board edge
# ----------------------------------------------------------------------------
def grass_tuft(name, loc, scale=1.0):
    parts = []
    for i in range(5):
        a = (i / 5.0) * math.pi * 2 + 0.4
        dx, dy = math.cos(a) * 0.09, math.sin(a) * 0.09
        h = (0.28 + 0.09 * math.sin(i * 1.7)) * scale
        pts = [
            Vector((dx * 0.4, dy * 0.4, 0.0)),
            Vector((dx * 0.8 + 0.04, dy * 0.8, h * 0.55)),
            Vector((dx * 1.2 + 0.06, dy * 1.2, h)),
        ]
        blade = make_curve_object(f"{name}_Blade_{i}", pts, bevel=0.020 * scale,
                                  radii=[1.0, 0.65, 0.06], mat=MAT["grass"], coll=COL_ENV,
                                  resolution=8)
        blade.location = (loc[0], loc[1], loc[2])
        parts.append(blade)
    return parts

for i, (x, y, sc) in enumerate([(-5.65, 3.90, 1.0), (5.55, 4.25, 1.2), (-5.55, -4.15, 0.85)]):
    grass_tuft(f"SM_GrassTuft_{i}", (x, y, -0.705), sc)

def daisy(name, loc, scale=1.0):
    parts = []
    stem = make_curve_object(name + "_Stem", [
        Vector((0, 0, 0)), Vector((0.02, 0.01, 0.25 * scale)), Vector((0.03, 0.02, 0.42 * scale))
    ], bevel=0.012 * scale, radii=[1.0, 0.8, 0.6], mat=MAT["grass"], coll=COL_ENV)
    stem.location = loc
    parts.append(stem)
    center = uv_sphere(name + "_Center", 0.035 * scale, 16, 10, COL_ENV)
    center.location = (loc[0] + 0.03 * scale, loc[1] + 0.02 * scale, loc[2] + 0.43 * scale)
    center.data.materials.append(MAT["daisy_center"])
    parts.append(center)
    for i in range(8):
        a = i / 8 * math.pi * 2
        petal = uv_sphere(f"{name}_Petal_{i}", 1.0, 16, 8, COL_ENV)
        petal.scale = (0.065 * scale, 0.032 * scale, 0.010 * scale)
        petal.location = (center.location.x + math.cos(a) * 0.075 * scale,
                          center.location.y + math.sin(a) * 0.075 * scale,
                          center.location.z)
        petal.rotation_euler = (0, 0, a)
        petal.data.materials.append(MAT["daisy"])
        parts.append(petal)
    return parts

daisy("SM_Daisy_0", (-5.60, -0.35, -0.705), 1.0)
daisy("SM_Daisy_1", (5.55, 1.20, -0.705), 0.8)

# ----------------------------------------------------------------------------
# Ground
# ----------------------------------------------------------------------------
# Seamless studio cyclorama: ground -> fillet -> wall behind the board.
# (The cyclorama itself supplies the ground, so there is no coplanar plane.)
def make_cyclorama(name, half_width=40.0, front=-35.0, radius=4.705,
                   center_y=6.0, center_z=4.0, wall_top=26.0):
    z0 = center_z - radius
    prof = [(-35.0, z0), (center_y, z0)]
    steps = 26
    for i in range(1, steps + 1):
        a = -math.pi / 2 + (math.pi / 2) * i / steps
        prof.append((center_y + radius * math.cos(a), center_z + radius * math.sin(a)))
    wall_y = center_y + radius
    prof.append((wall_y, wall_top))
    xs = [front * 0 + (-half_width + 2 * half_width * i / 20.0) for i in range(21)]
    verts = []
    for x in xs:
        for y, z in prof:
            verts.append(Vector((x, y, z)))
    nprof = len(prof)
    faces = []
    for i in range(len(xs) - 1):
        for j in range(nprof - 1):
            a = i * nprof + j
            b = (i + 1) * nprof + j
            c = (i + 1) * nprof + j + 1
            d = i * nprof + j + 1
            faces.append((a, b, c, d))
    me = bpy.data.meshes.new(name + "_mesh")
    me.from_pydata(verts, [], faces)
    me.update()
    obj = bpy.data.objects.new(name, me)
    COL_ENV.objects.link(obj)
    for p in me.polygons:
        p.use_smooth = True
    obj.data.materials.append(MAT["backdrop"])
    return obj

make_cyclorama("SM_Backdrop")

# ----------------------------------------------------------------------------
# Lighting
# ----------------------------------------------------------------------------
def area_light(name, loc, target, energy, size, color):
    bpy.ops.object.light_add(type="AREA", location=loc)
    light = bpy.context.object
    light.name = name
    light.data.energy = energy
    light.data.shape = "DISK"
    light.data.size = size
    light.data.color = srgb(color)
    move_to(light, COL_LIGHTS)
    empty = bpy.data.objects.new(name + "_Target", None)
    COL_LIGHTS.objects.link(empty)
    empty.location = target
    con = light.constraints.new("TRACK_TO")
    con.target = empty
    con.track_axis = "TRACK_NEGATIVE_Z"
    con.up_axis = "UP_Y"
    return light

area_light("LGT_Key", (5.4, -6.6, 9.2), (0.0, 0.3, 1.3), 1250, 4.2, "#FFF0D8")
area_light("LGT_Fill", (-7.4, -2.8, 5.2), (0.0, 0.0, 1.0), 190, 5.0, "#DCEBFF")
area_light("LGT_Rim", (1.0, 7.0, 7.2), (0.4, 0.2, 1.8), 900, 4.0, "#D8FFE4")
area_light("LGT_Top", (0.0, 0.2, 12.0), (0.0, 0.0, 0.8), 120, 7.0, "#FFF6E8")

world = bpy.data.worlds.new("World_Studio")
SCENE.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = rgbsafe(srgb("#E7D3B6"))
bg.inputs["Strength"].default_value = 0.15

# ----------------------------------------------------------------------------
# Camera
# ----------------------------------------------------------------------------
bpy.ops.object.camera_add(location=(9.1, -11.0, 8.3))
cam = bpy.context.object
cam.name = "CAM_Hero"
move_to(cam, COL_CAMS)
cam.data.lens = 40.0
cam.data.sensor_width = 36.0
cam.data.clip_end = 1500.0
cam.data.dof.use_dof = True
cam.data.dof.aperture_fstop = 6.3
SCENE.camera = cam

cam_target = bpy.data.objects.new("CTRL_CameraTarget", None)
COL_CAMS.objects.link(cam_target)
cam_target.location = (0.0, 0.0, 0.25)
con = cam.constraints.new("TRACK_TO")
con.target = cam_target
con.track_axis = "TRACK_NEGATIVE_Z"
con.up_axis = "UP_Y"
cam.data.dof.focus_object = head_ctrl

# ----------------------------------------------------------------------------
# Render helpers + hero render
# ----------------------------------------------------------------------------
def set_camera(location, target, lens=45.0, focus=None, fstop=7.1):
    cam.location = location
    cam_target.location = target
    cam.data.lens = lens
    cam.data.dof.aperture_fstop = fstop
    if focus:
        cam.data.dof.focus_object = focus
    else:
        cam.data.dof.focus_object = None
        cam.data.dof.focus_distance = (Vector(location) - Vector(target)).length

def render_to(path):
    SCENE.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDERED", path)

SCENE.cycles.samples = SAMPLES
bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)

set_camera((9.1, -11.0, 8.3), (0.0, 0.0, 0.25), lens=40.0, focus=head_ctrl, fstop=6.3)
render_to(os.path.join(RENDER_DIR, "hero_preview" if QUALITY != "final" else "hero.png"))

set_camera((5.5, -4.4, 3.85), (2.45, 0.55, 2.42), lens=100.0, focus=head_ctrl, fstop=4.5)
render_to(os.path.join(RENDER_DIR, "head_preview" if QUALITY != "final" else "closeup.png"))

set_camera((0.2, -0.2, 15.5), (0.0, 0.0, 0.0), lens=50.0, fstop=8.0)
cam.data.type = "ORTHO"
cam.data.ortho_scale = 12.0
render_to(os.path.join(RENDER_DIR, "top_preview" if QUALITY != "final" else "top.png"))
cam.data.type = "PERSP"

# Restore the hero camera for the saved scene.
set_camera((9.1, -11.0, 8.3), (0.0, 0.0, 0.25), lens=40.0, focus=head_ctrl, fstop=6.3)

if QUALITY == "final":
    # The working .blend keeps the render-space (linear) texture; the GLB gets
    # a standard sRGB-encoded base-colour texture.
    def make_srgb_copy(src):
        w, h = src.size
        px = np.array(src.pixels[:], dtype=np.float32).reshape(h, w, 4)
        rgb = px[..., :3]
        srgb_px = np.where(rgb <= 0.0031308, rgb * 12.92,
                           1.055 * np.power(np.clip(rgb, 0, None), 1.0 / 2.4) - 0.055)
        out = np.dstack([np.clip(srgb_px, 0, 1), np.ones((h, w, 1), dtype=np.float32)])
        img = bpy.data.images.new("TEX_SnakeBody_sRGB", width=w, height=h, alpha=False)
        img.colorspace_settings.name = "sRGB"
        img.pixels.foreach_set(out.astype(np.float32).ravel())
        img.filepath_raw = os.path.join(ROOT, "textures", "snake_body_srgb.png")
        img.file_format = "PNG"
        img.save()
        img.pack()
        return img

    export_img = make_srgb_copy(BODY_TEX)
    tex_node.image = export_img

    # glTF cannot carry Blender's checker node, so bake the board checker for
    # the export only.  The .blend keeps the procedural material.
    bw = bh = 1024
    cells = 9
    yy, xx = np.mgrid[0:bh, 0:bw]
    ix = np.minimum(cells - 1, (xx * cells // bw).astype(np.int32))
    iy = np.minimum(cells - 1, (yy * cells // bh).astype(np.int32))
    bmask = ((ix + iy) % 2 == 0)
    barr = np.zeros((bh, bw, 4), dtype=np.float32)
    barr[..., :3] = np.where(bmask[..., None], rgb01(PAL["tile_a"]), rgb01(PAL["tile_b"]))
    barr[..., 3] = 1.0
    board_img = bpy.data.images.new("TEX_Board_Checker", bw, bh, alpha=False)
    board_img.colorspace_settings.name = "sRGB"
    board_img.pixels.foreach_set(barr.astype(np.float32).ravel())
    board_img.filepath_raw = os.path.join(ROOT, "textures", "board_checker.png")
    board_img.file_format = "PNG"
    board_img.save()
    board_img.pack()

    board_obj = bpy.data.objects["SM_Board_Top"]
    bme = board_obj.data
    if not bme.uv_layers:
        bme.uv_layers.new(name="UVMap")
    buv = bme.uv_layers[0]
    for poly in bme.polygons:
        for li in poly.loop_indices:
            co = bme.vertices[bme.loops[li].vertex_index].co
            buv.data[li].uv = ((co.x + 4.5) / 9.0, (co.y + 4.5) / 9.0)
    board_mat = bpy.data.materials.new("MAT_Board_Checker_GLTF")
    board_mat.use_nodes = True
    bnt = board_mat.node_tree
    bbs = bnt.nodes.get("Principled BSDF")
    bbs.inputs["Roughness"].default_value = 0.62
    btex = bnt.nodes.new("ShaderNodeTexImage")
    btex.image = board_img
    buvn = bnt.nodes.new("ShaderNodeUVMap")
    buvn.uv_map = "UVMap"
    bnt.links.new(buvn.outputs["UV"], btex.inputs["Vector"])
    bnt.links.new(btex.outputs["Color"], bbs.inputs["Base Color"])
    board_obj.data.materials.clear()
    board_obj.data.materials.append(board_mat)

    # Curves convert cleanly for glTF.
    for o in list(bpy.data.objects):
        if o.type == "CURVE":
            make_active(o)
            bpy.ops.object.convert(target="MESH")

    bpy.ops.object.select_all(action="DESELECT")
    exported = 0
    for coll in (COL_SNAKE, COL_ENV):
        for o in coll.all_objects:
            if o.name == "SM_Backdrop":
                continue
            if o.type in {"MESH", "EMPTY"}:
                o.select_set(True)
                exported += 1
    bpy.context.view_layer.objects.active = BODY

    try:
        bpy.ops.export_scene.gltf(filepath=GLB_PATH, export_format="GLB",
                                  use_selection=True, export_apply=True,
                                  export_cameras=False, export_lights=False,
                                  export_yup=True, export_image_format="AUTO")
    except TypeError:
        bpy.ops.export_scene.gltf(filepath=GLB_PATH, export_format="GLB",
                                  use_selection=True, export_apply=True)
    print("EXPORTED_GLB", GLB_PATH, "objects", exported)
    print("DONE")
