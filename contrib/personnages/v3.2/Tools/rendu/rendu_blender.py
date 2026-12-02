"""Rendu Cycles (CPU, sans écran) d'OBJ texturés — APERÇUS. Usage :
blender -b -P rendu_blender.py -- job.json
job.json : {"out": "...png", "objs": [{"path": "...obj"}], "res": [w, h], "yaw": deg, "elev": deg, "water": bool, "samples": n}"""
import bpy, sys, json, math, os
from mathutils import Vector

job = json.load(open(sys.argv[sys.argv.index("--") + 1]))
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = job.get("samples", 48)
sc.cycles.use_denoising = True
sc.render.resolution_x, sc.render.resolution_y = job.get("res", [640, 800]); sc.render.film_transparent = False
sc.view_settings.view_transform = "Standard"
world = bpy.data.worlds.new("w"); sc.world = world; world.use_nodes = True
bg = world.node_tree.nodes["Background"]; bg.inputs[0].default_value = (0.78, 0.88, 1.0, 1); bg.inputs[1].default_value = 0.9

mats = {}
def material(img_path, translucent):
    key = (img_path, translucent)
    if key in mats: return mats[key]
    m = bpy.data.materials.new("m"); m.use_nodes = True
    nt = m.node_tree; p = nt.nodes["Principled BSDF"]
    tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = bpy.data.images.load(img_path); tex.interpolation = "Linear"
    nt.links.new(tex.outputs["Color"], p.inputs["Base Color"])
    p.inputs["Roughness"].default_value = 0.65
    if translucent:
        nt.links.new(tex.outputs["Alpha"], p.inputs["Alpha"]); p.inputs["Roughness"].default_value = 0.15
        p.inputs["Transmission Weight"].default_value = 0.6
        m.blend_method = "BLEND"
    mats[key] = m; return m

objs = []
for o in job["objs"]:
    before = set(bpy.data.objects)
    bpy.ops.wm.obj_import(filepath=o["path"], forward_axis="NEGATIVE_Z", up_axis="Y")
    new = [x for x in bpy.data.objects if x not in before]
    d = os.path.dirname(o["path"])
    for ob in new:
        for slot in ob.material_slots:
            nm = slot.material.name if slot.material else "atlas"
            if o.get("maps"):
                key = next((k for k in o["maps"] if nm.startswith(k)), None)
                if key: slot.material = material(os.path.join(d, o["maps"][key]), key in o.get("translucent", [])); continue
            atlas = o.get("atlas") or [f for f in os.listdir(d) if f.endswith("_atlas.png") and os.path.basename(o["path"]).split("_")[0].split(".")[0] in f][0]
            slot.material = material(os.path.join(d, atlas), nm.startswith("translucide"))
        for poly in ob.data.polygons: poly.use_smooth = True
    objs += new

# cadrage
mn = Vector((1e9, 1e9, 1e9)); mx = Vector((-1e9, -1e9, -1e9))
for ob in objs:
    for c in ob.bound_box:
        w = ob.matrix_world @ Vector(c); mn = Vector(map(min, mn, w)); mx = Vector(map(max, mx, w))
ctr = (mn + mx) / 2; size = (mx - mn).length
if job.get("target"): ctr = Vector(job["target"]); size = job.get("size", size)
yaw = math.radians(job.get("yaw", 25)); elev = math.radians(job.get("elev", 12))
dist = size * job.get("dist", 1.25)
cam_pos = Vector(job["cam"]) if job.get("cam") else ctr + Vector((math.sin(yaw) * math.cos(elev), -math.cos(yaw) * math.cos(elev), math.sin(elev))) * dist
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.location = cam_pos; cam.data.lens = job.get("lens", 50); cam.data.clip_end = 500
cam.rotation_euler = (ctr - cam_pos).to_track_quat("-Z", "Y").to_euler()
# lumières
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 2.3; sun.data.angle = math.radians(8)
sun.rotation_euler = (math.radians(50), 0, math.radians(30)); sc.collection.objects.link(sun)
fill = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "AREA")); fill.data.energy = size * size * 60 * job.get("fill", 1.0); fill.data.size = size
fill.location = ctr + Vector((-size, -size, size * 0.6)); fill.rotation_euler = (ctr - fill.location).to_track_quat("-Z", "Y").to_euler()
sc.collection.objects.link(fill)
# sol (sable) ou eau
if job.get("no_ground"):
    sc.render.filepath = job["out"]; bpy.ops.render.render(write_still=True); sys.exit(0)
bpy.ops.mesh.primitive_plane_add(size=size * 8, location=(ctr.x, ctr.y, mn.z - 0.002))
plane = bpy.context.active_object
pm = bpy.data.materials.new("sol"); pm.use_nodes = True; pp = pm.node_tree.nodes["Principled BSDF"]
if job.get("water"):
    pp.inputs["Base Color"].default_value = (0.12, 0.45, 0.6, 1); pp.inputs["Roughness"].default_value = 0.08
    if job.get("water_tex"):
        t = pm.node_tree.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(job["water_tex"])
        mp = pm.node_tree.nodes.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (6, 6, 6)
        tc = pm.node_tree.nodes.new("ShaderNodeTexCoord"); pm.node_tree.links.new(tc.outputs["UV"], mp.inputs[0]); pm.node_tree.links.new(mp.outputs[0], t.inputs[0])
        mix = pm.node_tree.nodes.new("ShaderNodeMixRGB"); mix.inputs[0].default_value = 0.55; mix.inputs[1].default_value = (0.1, 0.42, 0.58, 1)
        pm.node_tree.links.new(t.outputs[0], mix.inputs[2]); pm.node_tree.links.new(mix.outputs[0], pp.inputs["Base Color"])
else:
    pp.inputs["Base Color"].default_value = (0.80, 0.70, 0.52, 1); pp.inputs["Roughness"].default_value = 0.9
plane.data.materials.append(pm)
sc.render.filepath = job["out"]
bpy.ops.render.render(write_still=True)
