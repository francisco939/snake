"""Render transparent toy assets for the English sentence-chunk snake design mockup.

Run:
  & 'D:\Apps\blender\blender.exe' --background --factory-startup \
    --python 'd:\code\snake\en_snake\blender\render_mockup_assets.py'

Outputs:
  en_snake/game/assets/snake_head.png
  en_snake/game/assets/cupcake_pink.png
  en_snake/game/assets/cupcake_mint.png
  en_snake/game/assets/cupcake_lemon.png
"""

import bpy
import math
import os
import random
from mathutils import Vector

ROOT = r"d:\code\snake"
BLEND = os.path.join(ROOT, "snake_game.blend")
OUT = os.path.join(ROOT, "en_snake", "game", "assets")
os.makedirs(OUT, exist_ok=True)

RES = 768
SAMPLES = 28


def setup_scene(scene, res=RES, samples=SAMPLES):
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x = res
    scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    scene.render.threads_mode = "AUTO"


def new_world(scene, color=(0.92, 0.93, 0.96, 1.0), strength=0.55):
    w = bpy.data.worlds.get("W_Mock")
    if w is None:
        w = bpy.data.worlds.new("W_Mock")
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = color
    bg.inputs[1].default_value = strength
    scene.world = w


def look_at(obj, target):
    d = Vector(target) - obj.location
    obj.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def add_area(scene, name, loc, energy, size, color=(1.0, 1.0, 1.0), target=(0, 0, 0)):
    data = bpy.data.lights.new(name, type="AREA")
    data.energy = energy
    data.shape = "DISK"
    data.size = size
    data.color = color
    obj = bpy.data.objects.new(name, data)
    scene.collection.objects.link(obj)
    obj.location = loc
    look_at(obj, target)
    return obj


def make_mat(name, color, rough=0.5):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.38
    m.diffuse_color = (*color, 1.0)
    return m


def smooth(obj):
    for p in obj.data.polygons:
        p.use_smooth = True


# ---------------------------------------------------------------------------
# 1. Isolated snake head from the existing toy-snake scene
# ---------------------------------------------------------------------------
bpy.ops.wm.open_mainfile(filepath=BLEND)
scene = bpy.context.scene
setup_scene(scene, RES, SAMPLES)
new_world(scene)

for coll_name in ("COL_Environment", "COL_Cameras"):
    coll = bpy.data.collections.get(coll_name)
    if coll:
        for o in coll.all_objects:
            if o is None:
                continue
            o.hide_render = True
        coll.hide_render = True

head = bpy.data.objects.get("CTRL_Head")
if head is None:
    raise RuntimeError("CTRL_Head not found in snake_game.blend")

keep = set([head] + list(head.children_recursive))
for o in list(bpy.data.objects):
    if o is None or o == head or o in keep:
        continue
    if o.name.startswith("SM_") or o.name.startswith("CTRL_"):
        o.hide_render = True

hc = head.matrix_world.translation.copy()
q = head.matrix_world.to_quaternion()
snout = (q @ Vector((0, 1, 0))).normalized()
right = (q @ Vector((1, 0, 0))).normalized()
up = (q @ Vector((0, 0, 1))).normalized()

cam_data = bpy.data.cameras.new("CAM_MockHead")
cam = bpy.data.objects.new("CAM_MockHead", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
cam.location = (5.5, -4.4, 3.85)
cam_data.lens = 100.0
cam_data.sensor_width = 36
cam_data.dof.use_dof = False
look_at(cam, (2.45, 0.55, 2.42))

scene.render.filepath = os.path.join(OUT, "snake_head.png")
bpy.ops.render.render(write_still=True)
print("RENDERED", scene.render.filepath)


# ---------------------------------------------------------------------------
# 2. Toy cupcakes for the food sprites
# ---------------------------------------------------------------------------
cup = bpy.data.scenes.new("SC_Cupcakes")
bpy.context.window.scene = cup
setup_scene(cup, RES, SAMPLES)
new_world(cup)

M_LINER = make_mat("M_Liner", (0.96, 0.62, 0.72), 0.55)
M_FROST = make_mat("M_Frosting", (1.0, 0.93, 0.80), 0.42)
M_CHERRY = make_mat("M_Cherry", (0.86, 0.12, 0.16), 0.30)
M_STEM = make_mat("M_Stem", (0.28, 0.45, 0.18), 0.55)
SPRINKLE_COLORS = [
    (1.0, 0.86, 0.30),
    (0.36, 0.78, 0.96),
    (0.94, 0.45, 0.62),
    (0.45, 0.86, 0.56),
    (0.70, 0.52, 0.96),
]
M_SPRINKLES = [make_mat(f"M_Sprinkle_{i}", c, 0.4) for i, c in enumerate(SPRINKLE_COLORS)]


def make_liner():
    segments = 32
    verts = []
    faces = []
    for i in range(segments):
        a = 2.0 * math.pi * i / segments
        r = 0.50 + 0.055 * math.sin(16.0 * a)
        verts.append((r * math.cos(a), r * math.sin(a), 0.0))
        verts.append((r * 1.02 * math.cos(a), r * 1.02 * math.sin(a), 0.68))
    for i in range(segments):
        j = (i + 1) % segments
        faces.append((2 * i, 2 * j, 2 * j + 1, 2 * i + 1))
    faces.append(tuple(range(0, 2 * segments, 2))[::-1])
    mesh = bpy.data.meshes.new("Cup_Liner")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new("Cup_Liner", mesh)
    cup.collection.objects.link(obj)
    obj.data.materials.append(M_LINER)
    for p in obj.data.polygons:
        p.use_smooth = False
    return obj


def add_sphere(name, loc, scale, material):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=1.0, location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    obj.data.materials.append(material)
    smooth(obj)
    return obj


make_liner()

bpy.ops.mesh.primitive_torus_add(major_radius=0.515, minor_radius=0.032,
                                 major_segments=48, minor_segments=12,
                                 location=(0.0, 0.0, 0.675))
rim = bpy.context.object
rim.name = "Cup_Rim"
rim.data.materials.append(M_LINER)
smooth(rim)

add_sphere("Frost_1", (0.0, 0.0, 0.82), (0.58, 0.58, 0.28), M_FROST)
add_sphere("Frost_2", (0.025, 0.02, 1.02), (0.47, 0.47, 0.24), M_FROST)
add_sphere("Frost_3", (-0.02, -0.015, 1.20), (0.34, 0.34, 0.21), M_FROST)
add_sphere("Frost_4", (0.01, 0.01, 1.34), (0.20, 0.20, 0.16), M_FROST)

for ring_z, ring_r in ((1.105, 0.405), (1.275, 0.255)):
    bpy.ops.mesh.primitive_torus_add(major_radius=ring_r, minor_radius=0.035,
                                     major_segments=48, minor_segments=10,
                                     location=(0.0, 0.0, ring_z))
    ring = bpy.context.object
    ring.name = f"Frost_Ridge_{ring_z}"
    ring.data.materials.append(M_FROST)
    smooth(ring)

bpy.ops.mesh.primitive_cone_add(vertices=32, radius1=0.115, radius2=0.035, depth=0.20,
                                location=(0.0, 0.0, 1.48))
tip = bpy.context.object
tip.name = "Frost_Tip"
tip.data.materials.append(M_FROST)
smooth(tip)

add_sphere("Cherry", (0.0, 0.0, 1.63), (0.125, 0.125, 0.12), M_CHERRY)

bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.018, depth=0.22,
                                    location=(0.035, 0.0, 1.80))
stem = bpy.context.object
stem.name = "Cherry_Stem"
stem.rotation_euler = (0.18, 0.12, 0.0)
stem.data.materials.append(M_STEM)

add_sphere("Cherry_Leaf", (0.105, 0.0, 1.76), (0.08, 0.03, 0.05), M_STEM)

random.seed(11)
for i in range(10):
    a = random.uniform(0.0, 2.0 * math.pi)
    r = random.uniform(0.08, 0.24)
    z = random.uniform(1.31, 1.40)
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.028, depth=0.10,
                                        location=(r * math.cos(a), r * math.sin(a), z))
    s = bpy.context.object
    s.name = f"Sprinkle_{i}"
    s.rotation_euler = (random.uniform(-1.2, 1.2), random.uniform(-1.2, 1.2),
                        random.uniform(0.0, math.pi))
    s.data.materials.append(random.choice(M_SPRINKLES))

# Camera + lights
cam_data = bpy.data.cameras.new("CAM_Cup")
cam = bpy.data.objects.new("CAM_Cup", cam_data)
cup.collection.objects.link(cam)
cup.camera = cam
cam.location = (2.15, -2.95, 3.45)
cam_data.lens = 66
cam_data.sensor_width = 36
look_at(cam, (0.0, 0.0, 0.80))

add_area(cup, "L_CupKey", (3.0, -3.4, 5.0), 280, 3.4, (1.0, 0.96, 0.90), (0, 0, 0.75))
add_area(cup, "L_CupFill", (-3.4, -1.6, 3.2), 90, 5.0, (0.86, 0.93, 1.0), (0, 0, 0.75))
add_area(cup, "L_CupRim", (0.4, 3.6, 4.2), 180, 3.2, (1.0, 0.94, 0.84), (0, 0, 0.75))

VARIANTS = [
    ("cupcake_pink.png", (0.95, 0.55, 0.66), (1.0, 0.88, 0.68)),
    ("cupcake_mint.png", (0.50, 0.86, 0.70), (1.0, 0.55, 0.66)),
    ("cupcake_lemon.png", (0.97, 0.78, 0.35), (0.55, 0.33, 0.22)),
]

for filename, liner_color, frost_color in VARIANTS:
    M_LINER.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*liner_color, 1.0)
    M_FROST.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*frost_color, 1.0)
    cup.render.filepath = os.path.join(OUT, filename)
    bpy.ops.render.render(write_still=True)
    print("RENDERED", cup.render.filepath)

print("DONE")
