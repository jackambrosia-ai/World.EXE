"""Studio Lobby v1 - dedicated SKYLINE scene for the window backdrop (owner 2026-12-02: the window should look ACROSS
the skyline - eye level with the towers, more sky, horizon in the middle). The v5e city is a narrow wedge built for one
frustum, so a wide skyline is built here instead, with the v5e city materials, world, colour management and compositor.

  blender -b -Y Bedroom_v5e_master.blend --python build_skyline_backdrop.py -- <out.png> <out.blend> [width] [seed]

v5e is opened only as a template: everything is deleted, the skyline is built, and the result is saved to a NEW
.blend (v5e is never written). Seeded, so a rebuild is identical.
Layout (metres; the picture is a backdrop, so scale is free): camera at height CAM_H looking +Y, 90 deg horizontal,
2:1 frame (matches the Roblox card). Five rows of towers from ~140 m to ~2.6 km spanning the full width, landmark
towers with lit crowns, glyph signs and a ring emblem on the nearer rows, street-glow grid below the horizon.
"""
import bpy, bmesh, math, random, sys
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
OUT_PNG, OUT_BLEND = args[0], args[1]
W = int(args[2]) if len(args) > 2 else 2048
SEED = int(args[3]) if len(args) > 3 else 1207
CAM_H = 95.0          # eye above the near rooftops: near rows sit below the horizon, more sky
FOG_K = 0.0022          # v5e used 0.006 (city within ~700 m); thinner so the far rows fade gradually
rng = random.Random(SEED)

# ---------------- keep the v5e look, drop its content ----------------
M = {n: bpy.data.materials.get(n) for n in ("PSX_City_Facade_Sparse", "PSX_City_Signs_Far", "PSX_City_Ring_Emblem",
                                            "City_Tower_Crown", "City_Tower_Stripe", "PSX_City_Street_Glow",
                                            "City_Panel_Cyan", "City_Panel_Amber", "LED_Red")}
for n, m in M.items():
    assert m is not None, "missing v5e material " + n
    m.use_fake_user = True
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
for c in list(bpy.data.collections):
    bpy.data.collections.remove(c)
sc = bpy.context.scene
# thinner distance fog on the city materials (the Camera Data -> multiply(-k) node from v5e add_distance_fog)
for m in M.values():
    if not m.use_nodes:
        continue
    for nd in m.node_tree.nodes:
        if nd.bl_idname == "ShaderNodeMath" and nd.operation == "MULTIPLY" and abs(nd.inputs[1].default_value + 0.006) < 1e-4:
            nd.inputs[1].default_value = -FOG_K
        if nd.bl_idname == "ShaderNodeMath" and nd.operation == "MULTIPLY" and abs(nd.inputs[1].default_value + 0.0045) < 1e-4:
            nd.inputs[1].default_value = -FOG_K
col = bpy.data.collections.new("Skyline"); sc.collection.children.link(col)


def mesh_obj(name, bm, mat):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); col.objects.link(o)
    o.data.materials.append(mat)
    return o


def uv_box(o):
    """world-metre box projection, like v5e uv_world (the facade material's mapping scale expects metres)."""
    bm = bmesh.new(); bm.from_mesh(o.data)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        n = f.normal; ax = max(range(3), key=lambda i: abs(n[i]))
        for l in f.loops:
            p = o.matrix_world @ l.vert.co
            if ax == 0: u, v = (p.y if n.x > 0 else -p.y), p.z
            elif ax == 1: u, v = (-p.x if n.y > 0 else p.x), p.z
            else: u, v = p.x, p.y
            l[uv].uv = (u, v)
    bm.to_mesh(o.data); bm.free()


def box(name, cx, cy, z0, sx, sy, sz, mat, uv=True):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((cx + v.co.x * sx, cy + v.co.y * sy, z0 + (v.co.z + 0.5) * sz))
    o = mesh_obj(name, bm, mat)
    if uv: uv_box(o)
    return o


def plane_xz(name, cx, y, cz, w, h, mat, uvrect):
    """vertical plane facing -Y (toward the camera) with a UV sub-rect (u0, v0, u1, v1)."""
    bm = bmesh.new()
    vs = [bm.verts.new((cx - w / 2, y, cz - h / 2)), bm.verts.new((cx + w / 2, y, cz - h / 2)),
          bm.verts.new((cx + w / 2, y, cz + h / 2)), bm.verts.new((cx - w / 2, y, cz + h / 2))]
    f = bm.faces.new(vs)
    uvl = bm.loops.layers.uv.verify()
    u0, v0, u1, v1 = uvrect
    for l, uvv in zip(f.loops, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]):
        l[uvl].uv = uvv
    return mesh_obj(name, bm, mat)


# ---------------- rows of towers ----------------
ROWS = [  # (d0, d1, count, w0, w1, h0, h1)
    # heights chosen so tops stay <= ~8 deg above the 95 m eye: the lobby window only shows +-11 deg vertically
    (150, 260, 10, 18, 34, 20, 60),      # near rows stay below the eye: you look OVER them across the skyline
    (300, 480, 24, 26, 50, 30, 88),
    (520, 850, 38, 34, 70, 45, 138),
    (950, 1600, 56, 40, 95, 45, 165),
    (1800, 2700, 76, 60, 130, 30, 150),
]
towers = []
for ri, (d0, d1, n, w0, w1, h0, h1) in enumerate(ROWS):
    half = d1 * 1.15                      # visible half-width at this depth (90 deg) + margin
    xs = sorted(rng.uniform(-half, half) for _ in range(n))
    for i, x in enumerate(xs):
        y = rng.uniform(d0, d1)
        w = rng.uniform(w0, w1); dpt = w * rng.uniform(0.7, 1.3)
        h = rng.uniform(h0, h1) * (1.0 + 0.15 * math.exp(-(x / (half * 0.45)) ** 2))   # taller toward the centre
        o = box("Tower_%d_%02d" % (ri, i), x, y, 0, w, dpt, h, M["PSX_City_Facade_Sparse"])
        towers.append((ri, x, y, w, dpt, h))
        if h > 120 and rng.random() < 0.35:        # stepped setback crown
            box("Setback_%d_%02d" % (ri, i), x, y, h, w * 0.62, dpt * 0.62, h * rng.uniform(0.12, 0.25), M["PSX_City_Facade_Sparse"])
# landmarks: three tall towers in rows 1-2 near the centre, with lit crown edges and vertical neon stripes
# landmarks inside the window (yaw -9, +4, +12 deg from the frame centre), tops 7-9 deg above the eye
for k, (x, y, w, h) in enumerate([(-95, 600, 48, 178), (45, 650, 54, 198), (115, 540, 42, 168)]):
    box("Landmark_%d" % k, x, y, 0, w, w, h, M["PSX_City_Facade_Sparse"])
    t = 1.4
    for (cx, cy, sx, sy) in [(x, y - w / 2, w, t), (x, y + w / 2, w, t), (x - w / 2, y, t, w), (x + w / 2, y, t, w)]:
        box("Crown_%d" % k, cx, cy, h - 1.0, sx, sy, 1.2, M["City_Tower_Crown"], uv=False)
    for s in (-0.3, 0.3):
        box("Stripe_%d" % k, x + s * w, y - w / 2 - 0.3, h * 0.15, 0.9, 0.6, h * 0.8, M["City_Tower_Stripe"], uv=False)
    box("Beacon_%d" % k, x, y, h + 2, 2.2, 2.2, 2.2, M["LED_Red"], uv=False)
plane_xz("Ring_Emblem", 45, 650 - 28, 178, 24, 24, M["PSX_City_Ring_Emblem"], (0, 0, 1, 1))
# glyph signs (signs atlas = 4x4 cells) on camera-facing faces of the nearer rows; vertical banners and wide boards
near = [t for t in towers if t[0] <= 1 and t[5] > 40]
rng.shuffle(near)
for i, (ri, x, y, w, dpt, h) in enumerate(near[:20]):
    cu, cv = rng.randrange(4), rng.randrange(4)
    tall = rng.random() < 0.55
    sw = w * (0.35 if tall else 0.7); sh = sw * (2.0 if tall else 0.5)
    if tall:   # a banner: use a 1x2 strip of cells
        cv = min(cv, 2); rect = (cu * 0.25, cv * 0.25, cu * 0.25 + 0.25, cv * 0.25 + 0.5)
    else:      # a wide board: 2x1 cells
        cu = min(cu, 2); rect = (cu * 0.25, cv * 0.25, cu * 0.25 + 0.5, cv * 0.25 + 0.25)
    cz = rng.uniform(h * 0.35, max(h * 0.4, h - sh * 0.6))
    plane_xz("Sign_%02d" % i, x + rng.uniform(-w * 0.2, w * 0.2), y - dpt / 2 - 0.4, cz, sw, sh, M["PSX_City_Signs_Far"], rect)
# a few neon edge strips (cyan / amber) on mid towers, instead of blank glowing boxes
mid = [t for t in towers if t[0] in (1, 2) and t[5] > 80]
rng.shuffle(mid)
for i, (ri, x, y, w, dpt, h) in enumerate(mid[:14]):
    mat = M["City_Panel_Cyan"] if i % 3 else M["City_Panel_Amber"]
    side = rng.choice((-0.5, 0.5))
    box("Edge_%02d" % i, x + side * w, y - dpt / 2 - 0.3, h * rng.uniform(0.2, 0.5), 0.8, 0.6, h * rng.uniform(0.3, 0.5), mat, uv=False)
# ground: dark plane + street-glow grid (visible below the horizon)
gm = bpy.data.materials.new("Skyline_Ground_Dark"); gm.use_nodes = True
bsdf = gm.node_tree.nodes.get("Principled BSDF"); bsdf.inputs["Base Color"].default_value = (0.008, 0.012, 0.014, 1); bsdf.inputs["Roughness"].default_value = 1.0
gp = box("Ground", 0, 1600, -1.0, 8000, 3600, 1.0, gm, uv=False)
for i in range(-12, 13):
    box("Street_X_%d" % i, i * 110.0, 1500, 0.05, 3.0, 3000, 0.3, M["PSX_City_Street_Glow"], uv=True)
for j in range(0, 22):
    box("Street_Y_%d" % j, 0, 120 + j * 120.0, 0.05, 6000, 3.0, 0.3, M["PSX_City_Street_Glow"], uv=True)

# city fabric: continuous low blocks under the towers (street gaps between), so the lower half reads as lit rooftops
# fading into the haze instead of empty ground. Bands get deeper with distance.
d = 170.0
nfab = 0
while d < 2700:
    step = max(55.0, d * 0.11)
    half = d * 1.15
    x = -half + rng.uniform(0, 20)
    while x < half:
        w = rng.uniform(18, 60) * (1 + d / 2500)
        hgt = rng.uniform(8, 48) * (1 + d / 3000)
        box("Fabric_%04d" % nfab, x + w / 2, d + rng.uniform(0, step * 0.6), 0, w, step * rng.uniform(0.45, 0.8), hgt, M["PSX_City_Facade_Sparse"])
        nfab += 1
        x += w + rng.uniform(8, 22)          # street
    d += step
gbsdf = gm.node_tree.nodes.get("Principled BSDF")
gbsdf.inputs["Base Color"].default_value = (0.03, 0.05, 0.06, 1)   # haze-dark, so street gaps are not pure black
gbsdf.inputs["Emission Color"].default_value = (0.045, 0.08, 0.09, 1)   # self-lit haze tone (the ground gets no light)
gbsdf.inputs["Emission Strength"].default_value = 1.0
print("FABRIC blocks=%d" % nfab)

# ---------------- camera + render ----------------
cd = bpy.data.cameras.new("SkylineCam"); cd.sensor_fit = "HORIZONTAL"; cd.sensor_width = 36.0
cd.lens = 18.0  # 90 deg horizontal
cd.clip_end = 6000.0
cam = bpy.data.objects.new("SkylineCam", cd); sc.collection.objects.link(cam)
cam.location = (0, 0, CAM_H)
cam.rotation_euler = Vector((0, 1, 0)).to_track_quat("-Z", "Y").to_euler()
sc.camera = cam
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = W, W // 2, 100
try:
    sc.render.image_settings.media_type = "IMAGE"
except Exception:
    pass
sc.render.image_settings.file_format = "PNG"; sc.render.image_settings.color_mode = "RGB"
try:
    sc.eevee.taa_render_samples = 128
except Exception:
    pass
sc.render.filepath = OUT_PNG
bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
bpy.ops.render.render(write_still=True)
print("SKYLINE_OK towers=%d signs=%d png=%s blend=%s" % (len(towers), min(20, len(near)), OUT_PNG, OUT_BLEND))
