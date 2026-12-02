"""WORLD.EXE Studio Lobby v1 - export the ACCEPTED v5e Blender lobby to Roblox part records (no meshes, no uploads).

Run (read-only, the .blend is never saved):
  blender -b -Y C:/WORLD.EXE-Art/Blender/ApartmentLobby/blend/Bedroom_v5e_master.blend \
          --python export_lobby_v1.py -- <out_dir>

Conversion rules (each one counted in the summary so a rebuild reproduces it):
  R1 cuboid objects / cuboid islands of merged meshes -> Part (oriented, exact size)
  R2 straight cylinders (equal radii, >= 8 sides)     -> Part Shape=Cylinder
  R3 planar rectangular faces                          -> thin plate Part behind the face
  R4 any other face                                    -> triangulated, each triangle -> 2 WedgeParts behind the face
  R5 textured decal planes (posters, screens, signs)   -> plate + 'decal' record (image, UV rect) for a SurfaceGui
  R6 Neto, VR coils, cameras, lights, empties          -> not converted; exported as reference data
Axes: Roblox = S * (bx, bz, -by), S = 3.4896 studs per metre (owner scale basis, Neto 1.61 m = 5.62 studs).
"""
import bpy, bmesh, json, math, os, sys
from mathutils import Vector, Matrix

S = 3.4896
OUT = sys.argv[sys.argv.index("--") + 1]
os.makedirs(OUT, exist_ok=True)
T = 0.05            # plate / wedge thickness, studs
SKIP_COLL = {"Neto", "Camera", "Lighting", "Animation"}
DECAL_MATS = ("PSX_Poster", "PSX_WS_screen", "PSX_Lightbox", "PSX_City_Signs", "PSX_City_Ring", "PSX_Skyline", "PSX_Screen")


def R(v):            # Blender world vector -> Roblox studs
    return Vector((v.x * S, v.z * S, -v.y * S))


def Rd(v):           # direction (no scale)
    return Vector((v.x, v.z, -v.y))


def rnd(v, k=4):
    return [round(x, k) for x in v]


def cf(pos, X, Y, Z):
    return rnd(pos) + rnd(X, 5) + rnd(Y, 5) + rnd(Z, 5)


def coll_of(o):
    return o.users_collection[0].name if o.users_collection else ""


# ---------------- materials ----------------
MATS = {}
for m in bpy.data.materials:
    if not m.use_nodes:
        continue
    d = {"img": [], "scale": 1.0, "tint": None, "emis": None, "emis_str": 0.0, "rough": 0.5, "metal": 0.0}
    for n in m.node_tree.nodes:
        if n.bl_idname == "ShaderNodeTexImage" and n.image:
            d["img"].append(n.image.name)
        if n.bl_idname == "ShaderNodeMapping":
            d["scale"] = round(n.inputs["Scale"].default_value[0], 4)
        if n.bl_idname == "ShaderNodeMix" and getattr(n, "data_type", "") == "RGBA" and n.blend_type == "MULTIPLY":
            for k in ("B", "A"):
                sk = n.inputs.get(k) if hasattr(n.inputs, "get") else None
                for s_ in n.inputs:
                    if s_.name == k and s_.type == "RGBA" and not s_.is_linked:
                        d["tint"] = rnd(s_.default_value[:3], 3)
        if n.bl_idname == "ShaderNodeBsdfPrincipled":
            d["rough"] = round(n.inputs["Roughness"].default_value, 2)
            d["metal"] = round(n.inputs["Metallic"].default_value, 2)
            d["emis_str"] = round(n.inputs["Emission Strength"].default_value, 2)
            if not n.inputs["Emission Color"].is_linked:
                d["emis"] = rnd(n.inputs["Emission Color"].default_value[:3], 3)
            if not n.inputs["Base Color"].is_linked:
                d["base"] = rnd(n.inputs["Base Color"].default_value[:3], 3)
    MATS[m.name] = d

# ---------------- geometry ----------------
parts, decals, counts, objects = [], [], {"R1": 0, "R1i": 0, "R2": 0, "R3": 0, "R4": 0, "R5": 0, "R6": 0}, {}


def add(cls, name, group, mat, pos, X, Y, Z, size, extra=None):
    rec = {"c": cls, "n": name, "g": group, "m": mat, "cf": cf(pos, X, Y, Z), "s": rnd(size)}
    if extra:
        rec.update(extra)
    parts.append(rec)


def is_rect(pts):
    if len(pts) != 4:
        return False
    for i in range(4):
        a, b, c = pts[i - 1], pts[i], pts[(i + 1) % 4]
        e1, e2 = (a - b), (c - b)
        if e1.length < 1e-5 or e2.length < 1e-5:
            return False
        if abs(e1.normalized().dot(e2.normalized())) > 0.012:
            return False
    n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
    return abs((pts[3] - pts[0]).dot(n.normalized())) < 1e-3


def plate(name, group, mat, pts, n):
    """R3: rectangle (Roblox-space points, outward normal n) -> thin part behind the face."""
    e1 = pts[1] - pts[0]; e2 = pts[3] - pts[0]
    X = e1.normalized(); Y = n.normalized(); Z = X.cross(Y)
    if Z.dot(e2) < 0:
        X = -X; Z = X.cross(Y)
    c = (pts[0] + pts[1] + pts[2] + pts[3]) / 4   # centred on the surface: Blender normals are not reliable (double-sided)
    add("Part", name, group, mat, c, X, Y, Z, (e1.length, T, e2.length))


def tri(name, group, mat, a, b, c, n):
    """R4: triangle -> two right-angle WedgeParts (behind the face)."""
    edges = [(a, b, c), (b, c, a), (c, a, b)]
    p, q, o = max(edges, key=lambda e: (e[0] - e[1]).length)
    pq = q - p
    L = pq.length
    if L < 1e-5:
        return
    t = max(0.0, min(1.0, (o - p).dot(pq) / (L * L)))
    f = p + pq * t
    h = (o - f).length
    if h < 1e-5:
        return
    for end in (p, q):
        d = (end - f).length
        if d < 1e-4:
            continue
        Y = (o - f).normalized(); Z = (f - end).normalized(); X = Y.cross(Z)
        cen = (o + end) / 2   # centred on the surface (see plate)
        add("WedgePart", name, group, mat, cen, X, Y, Z, (T, h, d))


def mat_of(o, idx):
    if not o.material_slots:
        return ""
    idx = min(idx, len(o.material_slots) - 1)
    m = o.material_slots[idx].material
    return m.name if m else ""


def cuboid_from_verts(vs, axes=None):
    """vs: 8 Roblox-space points of a box -> (center, X, Y, Z, size) or None.
    axes: the 3 edge vectors at one corner (from the mesh edges) - deterministic; else nearest-neighbour guess."""
    c = sum(vs, Vector()) / 8
    if axes:
        a, b, cc = axes
        if min(a.length, b.length, cc.length) < 1e-5:
            return None
        if max(abs(a.normalized().dot(b.normalized())), abs(a.normalized().dot(cc.normalized())), abs(b.normalized().dot(cc.normalized()))) > 0.01:
            return None
    else:
        p0 = vs[0]
        ds = sorted([(v - p0) for v in vs[1:]], key=lambda d: (round(d.length, 6), round(d.x, 6), round(d.y, 6), round(d.z, 6)))
        a, b = ds[0], ds[1]
        if a.length < 1e-5 or b.length < 1e-5 or abs(a.normalized().dot(b.normalized())) > 0.01:
            return None
        cands = [d for d in ds if abs(d.normalized().dot(a.normalized())) < 0.01 and abs(d.normalized().dot(b.normalized())) < 0.01]
        if not cands:
            return None
        cc = min(cands, key=lambda d: d.length)
    X, Y, Z = a.normalized(), b.normalized(), cc.normalized()
    if X.cross(Y).dot(Z) < 0:
        Z = -Z
    ex = [max(abs((v - c).dot(ax)) for v in vs) * 2 for ax in (X, Y, Z)]
    for v in vs:   # every vertex must be a corner
        for ax, e in zip((X, Y, Z), ex):
            if abs(abs((v - c).dot(ax)) - e / 2) > 1e-3:
                return None
    return c, X, Y, Z, ex


bpy.context.scene.frame_set(1)   # parked VR headset, idle pose
for o in bpy.data.objects:
    g = coll_of(o)
    if g in SKIP_COLL or o.type not in ("MESH",) or o.hide_render:
        if o.type in ("MESH", "CURVE") and g not in ("Camera", "Lighting"):
            counts["R6"] += 1
        continue
    if o.name.startswith("VR_Coil"):
        counts["R6"] += 1
        continue
    me = o.data
    mw = o.matrix_world
    objects[o.name] = {"g": g, "mats": [mat_of(o, i) for i in range(max(1, len(o.material_slots)))]}
    m0 = mat_of(o, 0)
    # R5 textured decal plane (posters / screens / signs): single quad
    if len(me.polygons) == 1 and len(me.vertices) == 4 and m0.startswith(DECAL_MATS):
        poly = me.polygons[0]
        pts = [R(mw @ me.vertices[i].co) for i in poly.vertices]
        uvl = me.uv_layers.active.data if me.uv_layers.active else None
        uvs = [tuple(uvl[li].uv) for li in poly.loop_indices] if uvl else [(0, 0), (1, 0), (1, 1), (0, 1)]
        n = Rd((mw.to_3x3() @ poly.normal)).normalized()
        # image axes: U direction = from uv-min-u corner to uv-max-u along an edge
        k0 = min(range(4), key=lambda i: (uvs[i][0] + uvs[i][1]))
        best_u = max(range(4), key=lambda i: uvs[i][0] - uvs[i][1])
        best_v = max(range(4), key=lambda i: uvs[i][1] - uvs[i][0])
        U = pts[best_u] - pts[k0]; V = pts[best_v] - pts[k0]
        us = [u for u, v in uvs]; vs_ = [v for u, v in uvs]
        cen = sum(pts, Vector()) / 4
        decals.append({"n": o.name, "g": g, "m": m0, "c": rnd(cen), "u": rnd(U.normalized(), 5), "v": rnd(V.normalized(), 5),
                       "nrm": rnd(n, 5), "w": round(U.length, 4), "h": round(V.length, 4),
                       "uv": [round(min(us), 4), round(min(vs_), 4), round(max(us), 4), round(max(vs_), 4)]})
        counts["R5"] += 1
        continue
    # R1 whole-object cuboid
    if len(me.vertices) == 8 and len(me.polygons) == 6:
        cb = cuboid_from_verts([R(mw @ v.co) for v in me.vertices])
        if cb:
            c, X, Y, Z, ex = cb
            add("Part", o.name, g, m0, c, X, Y, Z, ex)
            counts["R1"] += 1
            continue
    # R2 straight cylinder made by create_cone (2 caps of n verts, equal radii)
    nv = len(me.vertices)
    if nv >= 16 and nv % 2 == 0 and len(me.polygons) == nv // 2 + 2:
        ws = [mw @ v.co for v in me.vertices]
        loc = mw.to_3x3()
        ax = (loc @ Vector((0, 0, 1))).normalized()
        cen = sum(ws, Vector()) / nv
        hs = [(w - cen).dot(ax) for w in ws]
        rs = [((w - cen) - ax * h).length for w, h in zip(ws, hs)]
        top = [r for r, h in zip(rs, hs) if h > 0]; bot = [r for r, h in zip(rs, hs) if h <= 0]
        # every vertex on one radius (a prism with the same vertex/face counts must NOT pass)
        if top and bot and abs(max(top) - max(bot)) < 1e-3 and (max(rs) - min(rs)) < 0.02 * max(rs):
            r = max(rs); h = max(hs) - min(hs)
            X = Rd(ax).normalized()
            up = Vector((0, 1, 0)) if abs(X.y) < 0.9 else Vector((1, 0, 0))
            Z = X.cross(up).normalized(); Y = Z.cross(X)
            add("Part", o.name, g, m0, R(cen), X, Y, Z, (h * S, 2 * r * S, 2 * r * S), {"shape": "Cylinder"})
            counts["R2"] += 1
            continue
    # merged meshes: split islands, cuboid islands -> R1i, the rest -> faces
    bm = bmesh.new(); bm.from_mesh(me); bm.transform(mw)
    bm.normal_update()   # transform() leaves face normals in object space (wrong for rotated parents, e.g. Pod_Root)
    if mw.determinant() < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces); bm.normal_update()
    bm.verts.ensure_lookup_table(); bm.faces.ensure_lookup_table()
    seen = set()
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        stack, isl = [f0], []
        seen.add(f0.index)
        while stack:
            f = stack.pop(); isl.append(f)
            for e in f.edges:
                for lf in e.link_faces:
                    if lf.index not in seen:
                        seen.add(lf.index); stack.append(lf)
        iv = sorted({v for f in isl for v in f.verts}, key=lambda v: v.index)
        if len(iv) == 8 and len(isl) == 6 and len(iv[0].link_edges) == 3:
            v0 = iv[0]
            axes = [R(e.other_vert(v0).co) - R(v0.co) for e in v0.link_edges]
            cb = cuboid_from_verts([R(v.co) for v in iv], axes)
            if cb:
                c, X, Y, Z, ex = cb
                add("Part", o.name, g, mat_of(o, isl[0].material_index), c, X, Y, Z, ex)
                counts["R1i"] += 1
                continue
        for f in isl:
            pts = [R(v.co) for v in f.verts]
            n = Rd(f.normal).normalized()
            mname = mat_of(o, f.material_index)
            if is_rect(pts):
                plate(o.name, g, mname, pts, n); counts["R3"] += 1
            else:
                # ear-clip via a temporary bmesh copy of this face. normal_update() is REQUIRED: a fresh face has a
                # zero normal, polyfill then projects on the wrong axis and fills concave gaps (it closed the open
                # foot end of the C-pod with a wall; owner spotted it 2026-12-02).
                tb = bmesh.new()
                tvs = [tb.verts.new(v.co) for v in f.verts]
                tf = tb.faces.new(tvs)
                tb.normal_update()
                pieces = [tf]
                # R12 (owner 2026-12-02: "remove the back strip"): at the pod's FOOT end, drop the thin back-wall strip
                # of the C cap between the bed surface and the start of the canopy curve, so the bed's end is open to
                # the desk. Cut the cap at z = 0.45 m and 1.32 m and discard the middle band.
                if o.name == "Pod_C_Section" and len(f.verts) > 4 and f.calc_center_median().x > 2.0:
                    geom = tb.verts[:] + tb.edges[:] + tb.faces[:]
                    for zc in (0.45, 1.32):
                        r_ = bmesh.ops.bisect_plane(tb, geom=geom, plane_co=Vector((0, 0, zc)), plane_no=Vector((0, 0, 1)))
                        geom = tb.verts[:] + tb.edges[:] + tb.faces[:]
                    tb.normal_update()
                    drop = [fc for fc in tb.faces if 0.45 + 1e-4 < fc.calc_center_median().z < 1.32 - 1e-4]
                    counts["R12"] = counts.get("R12", 0) + len(drop)
                    bmesh.ops.delete(tb, geom=drop, context="FACES_ONLY")
                    pieces = list(tb.faces)
                res = bmesh.ops.triangulate(tb, faces=pieces, quad_method="BEAUTY", ngon_method="EAR_CLIP")
                for t in res["faces"]:
                    a, b, c = [R(v.co) for v in t.verts]
                    tri(o.name, g, mname, a, b, c, n); counts["R4"] += 1
                tb.free()
    bm.free()

# ---------------- reference data ----------------
sc = bpy.context.scene
ref = {"scale": S, "cameras": {}, "lights": [], "vr": {}, "neto": {}}
for o in bpy.data.objects:
    if o.type == "CAMERA":
        m = o.matrix_world
        X = Rd(m.to_3x3() @ Vector((1, 0, 0))); Y = Rd(m.to_3x3() @ Vector((0, 1, 0))); Z = Rd(m.to_3x3() @ Vector((0, 0, 1)))
        lens = o.data.lens
        vfov = math.degrees(2 * math.atan((36.0 * 9 / 16) / 2 / lens))
        ref["cameras"][o.name] = {"cf": cf(R(m.translation), X, Y, Z), "lens": lens, "vfov": round(vfov, 2)}
    if o.type == "LIGHT":
        L = o.data
        ref["lights"].append({"n": o.name, "t": L.type, "p": rnd(R(o.matrix_world.translation)),
                              "dir": rnd(Rd(o.matrix_world.to_3x3() @ Vector((0, 0, -1))).normalized(), 4),
                              "col": rnd(L.color, 3), "e": round(L.energy, 2)})
rig = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
hs = next((o for o in bpy.data.objects if o.name == "VR_Headset"), None)
for fr in (1, 112):
    sc.frame_set(fr)
    d = {}
    if rig:
        for b in ("DEF-spine.006", "DEF-spine.005", "DEF-spine", "DEF-foot.L", "DEF-foot.R", "DEF-hand.L", "DEF-hand.R"):
            pb = rig.pose.bones.get(b)
            if pb:
                d[b] = {"head": rnd(R(rig.matrix_world @ pb.head)), "tail": rnd(R(rig.matrix_world @ pb.tail))}
    if hs:
        m = hs.matrix_world
        d["VR_Headset"] = cf(R(m.translation), Rd(m.to_3x3() @ Vector((1, 0, 0))).normalized(),
                             Rd(m.to_3x3() @ Vector((0, 1, 0))).normalized(), Rd(m.to_3x3() @ Vector((0, 0, 1))).normalized())
    for nm in ("VR_Spool_0", "VR_Spool_2", "VR_Fairlead_0", "VR_Fairlead_2", "VR_Socket_0", "VR_Socket_2"):
        ob = bpy.data.objects.get(nm)
        if ob:
            d[nm] = rnd(R(ob.matrix_world.translation))
    ref["neto" if False else "vr"]["f%d" % fr] = d
sc.frame_set(1)
ref["vr"]["headset_parts"] = [o.name for o in bpy.data.objects if o.parent and o.parent.name == "VR_Headset"]
ref["vr"]["coil"] = {}
for o in bpy.data.objects:
    if o.name.startswith("VR_Coil") and o.type == "CURVE":
        ref["vr"]["coil"][o.name] = {"bevel": round(o.data.bevel_depth * S, 4), "parent": o.parent.name if o.parent else ""}
chair = bpy.data.objects.get("Chair_Root")
if chair:
    m = chair.matrix_world
    ref["neto"]["chair"] = cf(R(m.translation), Rd(m.to_3x3() @ Vector((1, 0, 0))), Rd(m.to_3x3() @ Vector((0, 1, 0))), Rd(m.to_3x3() @ Vector((0, 0, 1))))

json.dump({"parts": parts, "decals": decals, "materials": MATS, "objects": objects}, open(os.path.join(OUT, "lobby_v1_geom.json"), "w"))
json.dump(ref, open(os.path.join(OUT, "lobby_v1_ref.json"), "w"), indent=1)
groups = {}
for p in parts:
    groups[p["g"]] = groups.get(p["g"], 0) + 1
print("EXPORT_OK parts=%d decals=%d counts=%s groups=%s" % (len(parts), len(decals), json.dumps(counts), json.dumps(groups)))
