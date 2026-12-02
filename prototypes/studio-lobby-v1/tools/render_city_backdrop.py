"""Studio Lobby v1: render the v5e exterior city ALONE from the lobby camera position as a backdrop image (owner idea
2026-12-02: replace the 3D city with a picture - same look, far cheaper). Read-only on the .blend (never saved).

  blender -b -Y Bedroom_v5e_master.blend --python render_city_backdrop.py -- <out.png> [yaw_deg] [hfov_deg] [width]

The camera sits at v5e CAM_01's position, levels out (pitch 0) and looks toward the window centre (yaw ~16.9 deg from +X).
A 90 deg horizontal / 2:1 frame covers the whole window with margin, so the owner can re-aim the lobby camera.
Roblox shows it on a card at distance L along the same direction, width 2L*tan(hfov/2), height width/2 (see the
builder's "backdrop" step) - from the camera position the picture lines up with where the 3D city was.
"""
import bpy, math, sys
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
OUT = args[0]
YAW = float(args[1]) if len(args) > 1 else 16.9
HFOV = float(args[2]) if len(args) > 2 else 90.0
W = int(args[3]) if len(args) > 3 else 2048
# viewpoint for the picture (owner 2026-12-02: "across the skyline" - eye level with the towers, more sky):
# RISE metres up, BACK metres back along the view, PITCH degrees (+ = up). The room camera does not move.
RISE = float(args[4]) if len(args) > 4 else 0.0
BACK = float(args[5]) if len(args) > 5 else 0.0
PITCH = float(args[6]) if len(args) > 6 else 0.0

sc = bpy.context.scene
src = bpy.data.objects["CAM_01_Lobby_Main"]
pos = src.matrix_world.translation.copy()

# only the exterior city renders: exclude every other collection from the view layer
vl = bpy.context.view_layer
def walk(lc):
    yield lc
    for c in lc.children:
        yield from walk(c)
for lc in walk(vl.layer_collection):
    if lc.collection.name not in ("ExteriorCity", sc.collection.name) and lc != vl.layer_collection:
        lc.exclude = True
for o in sc.collection.objects:          # loose objects in the scene root (none expected) stay hidden
    if o.type in ("MESH", "LIGHT"):
        o.hide_render = True

cam_data = bpy.data.cameras.new("BackdropCam")
cam_data.sensor_fit = "HORIZONTAL"
cam_data.sensor_width = 36.0
cam_data.lens = 18.0 / math.tan(math.radians(HFOV / 2))
cam_data.clip_end = 5000.0
cam = bpy.data.objects.new("BackdropCam", cam_data)
sc.collection.objects.link(cam)
flat = Vector((math.cos(math.radians(YAW)), math.sin(math.radians(YAW)), 0.0))
cam.location = pos - flat * BACK + Vector((0, 0, RISE))
d = Vector((flat.x * math.cos(math.radians(PITCH)), flat.y * math.cos(math.radians(PITCH)), math.sin(math.radians(PITCH))))
cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
sc.camera = cam
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = W, W // 2, 100
try:
    sc.render.image_settings.media_type = "IMAGE"
except Exception:
    pass
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGB"
try:
    sc.eevee.taa_render_samples = 128
except Exception:
    pass
sc.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("BACKDROP_OK %s yaw=%.2f hfov=%.1f pos=%s lens=%.3f" % (OUT, YAW, HFOV, tuple(round(v, 4) for v in pos), cam_data.lens))
