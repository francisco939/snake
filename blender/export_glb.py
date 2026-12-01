"""Export a self-contained GLB with a baked checkerboard top.

The .blend keeps the procedural checker for rendering; glTF cannot carry
Blender's checker node, so this export pass bakes a 9x9 checker image and
planar UVs onto SM_Board_Top, swaps the body texture to an sRGB copy, converts
curves to meshes, and exports the selected scene objects.
"""
import bpy
import numpy as np
import os

ROOT = r"D:\code\snake"
BLEND = os.path.join(ROOT, "snake_game.blend")
GLB = os.path.join(ROOT, "snake_game.glb")
bpy.ops.wm.open_mainfile(filepath=BLEND)

# --- board checker image ----------------------------------------------------
def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

def hex_srgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i+2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float32)

def hex_lin(h):
    return np.array([srgb_to_linear(float(c)) for c in hex_srgb(h)], dtype=np.float32)

PAL_A = "#C2DCA9"
PAL_B = "#F8E9C7"
GRID = "#7FA46B"
W = H = 1024
cells = 9
yy, xx = np.mgrid[0:H, 0:W]
ix = np.minimum(cells - 1, (xx * cells // W).astype(np.int32))
iy = np.minimum(cells - 1, (yy * cells // H).astype(np.int32))
mask = ((ix + iy) % 2 == 0)
arr = np.zeros((H, W, 4), dtype=np.float32)
arr[..., :3] = np.where(mask[..., None], hex_srgb(PAL_A), hex_srgb(PAL_B))
arr[..., 3] = 1.0
checker_img = bpy.data.images.new("TEX_Board_Checker", W, H, alpha=False)
checker_img.colorspace_settings.name = "sRGB"
checker_img.pixels.foreach_set(arr.astype(np.float32).ravel())
checker_img.filepath_raw = os.path.join(ROOT, "textures", "board_checker.png")
checker_img.file_format = "PNG"
checker_img.save()
checker_img.pack()

board = bpy.data.objects["SM_Board_Top"]
me = board.data
if not me.uv_layers:
    me.uv_layers.new(name="UVMap")
uv = me.uv_layers[0]
for poly in me.polygons:
    for li in poly.loop_indices:
        co = me.vertices[me.loops[li].vertex_index].co
        uv.data[li].uv = ((co.x + 4.5) / 9.0, (co.y + 4.5) / 9.0)

board_mat = bpy.data.materials.new("MAT_Board_Checker_GLTF")
board_mat.use_nodes = True
nt = board_mat.node_tree
bsdf = nt.nodes.get("Principled BSDF")
bsdf.inputs["Roughness"].default_value = 0.62
tex = nt.nodes.new("ShaderNodeTexImage")
tex.image = checker_img
uvn = nt.nodes.new("ShaderNodeUVMap")
uvn.uv_map = "UVMap"
nt.links.new(uvn.outputs["UV"], tex.inputs["Vector"])
nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
board.data.materials.clear()
board.data.materials.append(board_mat)

# --- body skin as sRGB for glTF --------------------------------------------
body_tex = bpy.data.images.get("TEX_SnakeBody")
if body_tex:
    w, h = body_tex.size
    px = np.array(body_tex.pixels[:], dtype=np.float32).reshape(h, w, 4)
    rgb = np.clip(px[..., :3], 0.0, 1.0)
    srgb_px = np.where(rgb <= 0.0031308, rgb * 12.92,
                       1.055 * np.power(rgb, 1.0 / 2.4) - 0.055)
    out = np.dstack([np.clip(srgb_px, 0, 1), np.ones((h, w, 1), dtype=np.float32)])
    img = bpy.data.images.new("TEX_SnakeBody_sRGB", width=w, height=h, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.pixels.foreach_set(out.astype(np.float32).ravel())
    img.filepath_raw = os.path.join(ROOT, "textures", "snake_body_srgb.png")
    img.file_format = "PNG"
    img.save()
    img.pack()
    for mat in bpy.data.materials:
        for node in mat.node_tree.nodes if mat.use_nodes else []:
            if node.type == "TEX_IMAGE" and node.image == body_tex:
                node.image = img

# --- curves -> meshes, selection, export ------------------------------------
for obj in list(bpy.data.objects):
    if obj.type == "CURVE":
        for sel in bpy.context.selected_objects:
            sel.select_set(False)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.convert(target="MESH")

bpy.ops.object.select_all(action="DESELECT")
COL_SNAKE = bpy.data.collections["COL_Snake"]
COL_ENV = bpy.data.collections["COL_Environment"]
count = 0
for coll in (COL_SNAKE, COL_ENV):
    for obj in coll.all_objects:
        if obj.name == "SM_Backdrop":
            continue
        if obj.type in {"MESH", "EMPTY"}:
            obj.select_set(True)
            count += 1
bpy.context.view_layer.objects.active = bpy.data.objects["SM_SnakeBody"]

bpy.ops.export_scene.gltf(
    filepath=GLB,
    export_format="GLB",
    use_selection=True,
    export_apply=True,
    export_cameras=False,
    export_lights=False,
    export_yup=True,
    export_image_format="AUTO",
)
print("EXPORTED", GLB, os.path.getsize(GLB), "objects", count)
