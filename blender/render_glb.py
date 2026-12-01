import bpy, math
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=r"D:\code\snake\snake_game.glb")
print('imported objects', len(bpy.data.objects), 'images', [i.name for i in bpy.data.images])
# bbox
import mathutils
mn=mathutils.Vector((1e9,1e9,1e9)); mx=mathutils.Vector((-1e9,-1e9,-1e9))
for o in bpy.data.objects:
    if o.type=='MESH':
        for c in o.bound_box:
            w=o.matrix_world @ mathutils.Vector(c)
            mn.x=min(mn.x,w.x); mn.y=min(mn.y,w.y); mn.z=min(mn.z,w.z)
            mx.x=max(mx.x,w.x); mx.y=max(mx.y,w.y); mx.z=max(mx.z,w.z)
print('bbox', tuple(round(v,2) for v in mn), tuple(round(v,2) for v in mx))
# ground
bpy.ops.mesh.primitive_plane_add(size=200, location=(0,0,-0.71))
g=bpy.context.object
m=bpy.data.materials.new('g'); m.use_nodes=True; m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(0.5,0.4,0.3,1); g.data.materials.append(m)
# lights
for loc,energy,size in [((6,-7,9),1000,4),((-7,-3,5),250,5),((1,7,7),700,4)]:
    bpy.ops.object.light_add(type='AREA', location=loc); l=bpy.context.object; l.data.energy=energy; l.data.size=size
    d=(mathutils.Vector((0,0,0.5))-l.location).normalized(); l.rotation_euler=d.to_track_quat('-Z','Y').to_euler()
# world
w=bpy.data.worlds.new('w'); w.use_nodes=True; w.node_tree.nodes['Background'].inputs['Color'].default_value=(0.7,0.6,0.5,1); w.node_tree.nodes['Background'].inputs['Strength'].default_value=0.2; bpy.context.scene.world=w
# camera
bpy.ops.object.camera_add(location=(9,-11,8)); cam=bpy.context.object; cam.data.lens=40
d=(mathutils.Vector((0,0,0.5))-cam.location).normalized(); cam.rotation_euler=d.to_track_quat('-Z','Y').to_euler(); bpy.context.scene.camera=cam
s=bpy.context.scene; s.render.engine='CYCLES'; s.cycles.samples=24; s.cycles.use_denoising=True; s.render.resolution_x=640; s.render.resolution_y=640
s.view_settings.view_transform='Standard'; s.render.filepath=r'D:\code\snake\renders\glb_preview.png'; bpy.ops.render.render(write_still=True)
