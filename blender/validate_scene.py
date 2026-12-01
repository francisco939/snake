"""Validate the generated snake scene and write validation.json."""
import bpy
import bmesh
import json
import os

ROOT = r"D:\code\snake"
BLEND = os.path.join(ROOT, "snake_game.blend")
bpy.ops.wm.open_mainfile(filepath=BLEND)
scene = bpy.context.scene
dg = bpy.context.evaluated_depsgraph_get()

report = {
    "blender": bpy.app.version_string,
    "file": BLEND,
    "collections": [c.name for c in bpy.data.collections],
    "objects": {},
    "totals": {},
    "body": {},
    "textures": {},
    "images": {},
    "files": {},
}

tri_total = 0
vert_total = 0
for obj in bpy.data.objects:
    if obj.type != "MESH":
        continue
    ev = obj.evaluated_get(dg)
    me = ev.to_mesh()
    me.calc_loop_triangles()
    tris = len(me.loop_triangles)
    verts = len(me.vertices)
    tri_total += tris
    vert_total += verts
    report["objects"][obj.name] = {
        "verts": verts,
        "tris": tris,
        "materials": [m.name if m else None for m in obj.data.materials],
        "modifiers": [m.type for m in obj.modifiers],
    }
    ev.to_mesh_clear()

report["totals"] = {
    "mesh_objects": len([o for o in bpy.data.objects if o.type == "MESH"]),
    "vertices": vert_total,
    "triangles": tri_total,
    "materials": len(bpy.data.materials),
    "images": len(bpy.data.images),
}

body = bpy.data.objects.get("SM_SnakeBody")
if body:
    me = body.data
    bm = bmesh.new()
    bm.from_mesh(me)
    non_manifold = sum(1 for e in bm.edges if not e.is_manifold)
    boundary = sum(1 for e in bm.edges if e.is_boundary)
    loose = sum(1 for v in bm.verts if not v.link_edges)
    bm.free()
    report["body"] = {
        "verts": len(me.vertices),
        "polys": len(me.polygons),
        "uv_layers": [uv.name for uv in me.uv_layers],
        "non_manifold_edges": non_manifold,
        "boundary_edges": boundary,
        "loose_verts": loose,
        "materials": [m.name if m else None for m in me.materials],
        "parent": body.parent.name if body.parent else None,
        "scale": [round(v, 4) for v in body.scale],
    }

for img in bpy.data.images:
    if img.name.startswith("TEX_"):
        report["textures"][img.name] = {
            "size": list(img.size),
            "packed": img.packed_file is not None,
            "colorspace": img.colorspace_settings.name,
        }

for path in [
    BLEND,
    os.path.join(ROOT, "snake_game.glb"),
    os.path.join(ROOT, "renders", "hero.png"),
    os.path.join(ROOT, "renders", "closeup.png"),
    os.path.join(ROOT, "renders", "top.png"),
    os.path.join(ROOT, "renders", "glb_preview.png"),
    os.path.join(ROOT, "textures", "snake_body.png"),
    os.path.join(ROOT, "textures", "board_checker.png"),
]:
    report["files"][path] = os.path.getsize(path) if os.path.exists(path) else None

out = os.path.join(ROOT, "validation.json")
with open(out, "w", encoding="utf-8") as f:
    json.dump(report, f, ensure_ascii=False, indent=2)

print("VALIDATION", json.dumps({k: report[k] for k in ("totals", "body", "textures", "files")}, ensure_ascii=False, indent=2))
print("WROTE", out)
