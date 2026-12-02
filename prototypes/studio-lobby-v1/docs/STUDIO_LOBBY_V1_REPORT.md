# WORLD.EXE — Studio Lobby v1 (isolated prototype) — 2026-12-02

Directive: "STUDIO LOBBY v1: IMPLEMENTATION AUTHORIZED".
- Built from the owner-accepted Blender lobby `Bedroom_v5e_master.blend` (SHA-256 `835433fa…`, unchanged after the work).
- Isolated local place; nothing published, merged, purchased or generated.
- **Status: STOPPED for owner + ChatGPT review.** No production integration.

## 1. Deliverables
| # | Deliverable | Where |
|---|---|---|
| 1 | Isolated Studio place | `C:\WORLD.EXE-Art\Studio\BedroomLobby\place\WorldEXE_Lobby_v1.rbxlx` — SHA-256 `569ee11bfe8688d85460d35417019afddee3ba5b15804bcc4fdabd96c7688a27` |
| 2 | Backups + hashes | `backup\` (`00_empty` f35f69c3…, `01_env` 07b54c3e…, `02_complete` db2b52e3…, `03_final` 569ee11b… = the place); `MANIFEST_SHA256.txt` |
| 3 | Source + notes | branch `lobby/studio-lobby-v1` → `prototypes/studio-lobby-v1/` (`tools/`, `src/`, `docs/`) |
| 4 | Private asset inventory | §4 and `data\asset_ids.json` |
| 5 | Studio vs v5e screenshots | `evidence\screens\C01..C03_*_FINAL.jpg` + `S01..S21` |
| 6 | Owner-adjustable camera | `Workspace.Lobby.LobbyCameraMarker` + `LobbyCamera` / `LobbyCameraTools` (§5) |
| 7 | Three-tab UI | `ReplicatedStorage.LobbyShared.LobbyUI` (§6) |
| 8 | Simulated VR match entry | `LobbyClient` + `VRDeploy` (§7) |
| 9 | Desktop / mobile results | §8 |
| 10 | Performance | §9 (raw: `evidence\perf_play_2026-12-02.json`) |
| 11 | Remaining issues + integration | §10, §11 |

## 2. Isolation and integrity
- **New place.** The place was created from an empty `.rbxlx` and is not a copy of any WORLD.EXE place.
- **Protected places.** 9/9 OK before and after the work (`evidence\protected_hashes_at_start.txt`).
- **Combat Lab.** The place file is byte-identical to its start hash (`3BA45697…`). It was open in another Studio window at the start and was never touched by this work; that window closed during the session.
- **v5e source.** `835433fa…` before and after. The exporter opens the file read-only and never saves it.
- **Saved place reopened from the file in a second Studio window** (lesson L-0002):
  - 888 parts and 1,008 wedges present;
  - camera marker present with FieldOfView 51.5;
  - headset rig present with its pivot;
  - scripts and the 15 MaterialVariants present;
  - **all 13 referenced asset IDs resolve** (`AssetFetchStatus.Success`).
- **No Rojo.** Workflow: local Node server (127.0.0.1:8794) → Studio MCP `HttpService:GetAsync` → builder module.

## 3. Translation pipeline (reproducible)
Scale: **1 m = 3.4896 studs** (owner basis; Neto 1.61 m). Axes: Roblox = S·(x, z, −y) (L-0162).

1. **Export.** `tools/export_lobby_v1.py` runs in headless Blender on v5e and writes `data/lobby_v1_geom.json` (deterministic: two runs, identical hash `006c2f6a…`) and `lobby_v1_ref.json` (cameras, lights, VR and pose reference).
2. **Textures.** `tools/prepare_textures.ps1` and `tools/make_facade_dense.ps1` build the upload set.
3. **Build.** `src/ServerStorage/LobbyTools/LobbyBuilder.luau` builds the place (`run("all")`, about 10 s). The steps are setup, chunk×6, decals, city, atmos, lights, runtime, fixtures and vr. Every Studio-side correction is a named rule in the builder.

| Rule | What | Count |
|---|---|---|
| R1 / R1i | cuboid object or cuboid island of a merged mesh → oriented Part (edges taken from the mesh, deterministic) | 83 / 279 |
| R2 | straight cylinder (one radius, ≥ 8 sides) → Cylinder Part | 10 |
| R3 | planar rectangle face → thin plate, **centred on the surface** (Blender normals are unreliable on double-sided meshes) | 300 |
| R4 | other faces → ear-clipped triangles → 2 WedgeParts each | 504 tris (1,008 wedges) |
| R5 / R5b | posters, screens, lightbox, signs → plate + SurfaceGui with an atlas slice; faced toward the lobby camera; 0.036 studs off the wall | 30 |
| R6 | not converted (rebuilt live instead): Neto, VR coils, cameras, lights | 15 |
| R7 / R7b | city facades → lit-window SurfaceGuis on camera-facing sides, using the *dense* facade (the v5e sparse facade averages to black at 200–600 studs) | 208 |
| R8 | window pane: SmoothPlastic, transparency 0.93, plus a rain Texture. **Not Glass**: Roblox hides SurfaceGuis behind Glass, which blacked out the city. | 1 |
| R9 | VR rig: exported parts split into Mount (43) and Headset (153) + pivot (= v5e `VR_Headset` at frame 1); 2 × 84 pooled coil segments; link overlay; visor light | — |
| R10 | fixtures: `LobbyCameraMarker` (created once; **a rebuild never overwrites the owner's framing**), hidden player hold + spawn, walk spawn, `LobbyEvents.Command` | — |
| R11 | runtime install from the repo sources + the Neto data modules | — |

**MeshParts vs native Parts.** No meshes were uploaded. The C-pod is an extruded C-section (a prism). Its curved transitions are flat faces in v5e too (PSX low-poly), so the native plate + wedge conversion reproduces the shape exactly. MeshPart uploads would have added no fidelity.

Totals:
- 1,896 parts in `Workspace.Lobby`: 888 Parts and 1,008 WedgeParts.
- 15 MaterialVariants.
- 12 lights (v5e had 19).

## 4. Private asset inventory (owner-authorised; uploaded through Studio MCP `upload_image` by the signed-in owner account; all original procedural WORLD.EXE textures)
| Key | Asset ID | Source | Use |
|---|---|---|---|
| tile_concrete_soft | rbxassetid://123197735375106 | concrete_soft.png ×2 nearest | walls, pod, floor, ceiling (4 variants, tinted) |
| tile_fabric_cushion | rbxassetid://125371605444710 | fabric_cushion.png ×4 | blanket |
| tile_quilt_tufted | rbxassetid://132691437371628 | quilt_tufted.png ×4 | mattress |
| tile_bedding | rbxassetid://89314599878667 | bedding.png ×4 | pillows |
| tile_plastic_dark | rbxassetid://109080075261439 | plastic_dark.png ×4 | desk, plastics |
| tile_metal_black | rbxassetid://101411818765496 | metal_black.png ×4 | metal, dark-teal metal |
| tile_metal_olive | rbxassetid://93894073362432 | metal_olive.png ×4 | olive metal, clamps |
| tile_metal_scuffed | rbxassetid://78440046942000 | metal_scuffed.png ×4 | scuffed metal |
| tile_metal_teal | rbxassetid://103831101377507 | metal_teal.png ×4 | teal metal |
| atlas_decals | rbxassetid://121709455976671 | 1024 atlas: posters, lightbox, screens, signs, ring | all R5 decals |
| city_skyline_lit | rbxassetid://99031691415889 | skyline_cold + emission | far skyline card |
| city_facade_dense | rbxassetid://80351622606630 | new seeded facade (`make_facade_dense.ps1`) | city windows |
| glass_rain | rbxassetid://111799712586974 | glass_rain.png | window rain |

- **Superseded (uploaded, unused):**
  - `74697597214940`: first atlas, which had an overlapping layout;
  - `90790172005978`: the v5e sparse facade, which turns black at distance.
- **File hashes:** `textures\upload_sha256.txt`.
- **Import problems found and fixed:** atlas overlap, sparse facade, Glass hiding SurfaceGuis.

## 5. Owner-adjustable lobby camera
- **The marker.** `Workspace.Lobby.LobbyCameraMarker` is an invisible part. **Move or rotate it with the normal Studio tools.** The camera looks out of its Front face (−Z).
  - Attribute `FieldOfView`: vertical degrees, default **51.5** (= v5e 21 mm at 16:9).
  - The view is read **every frame**, so marker edits apply live, even during a play test (tested).
- **Runtime module.** `ReplicatedStorage.LobbyShared.LobbyCamera`:
  - `Activate()` saves the player's camera.
  - `Deactivate()` restores Custom, the humanoid subject and FOV 70 (tested).
- **Studio helpers.** `ServerStorage.LobbyTools.LobbyCameraTools`, run from the command bar:
  ```lua
  local T = require(game.ServerStorage.LobbyTools.LobbyCameraTools)
  T.Preview()        -- Studio view = exact lobby camera (CFrame + FOV)
  T.EndPreview()     -- restore the Studio FOV
  T.SnapToView()     -- move the marker to the current Studio view (T.SnapToView(true) also copies the FOV)
  T.SetFOV(48)
  ```
  The place is saved with the Studio view on the lobby camera.
- **Aspect note.** Vertical FOV is fixed; wider screens (phones) see more at the sides.
- **Test key.** In Studio play only, F8 switches between the lobby camera and the player's camera.

## 6. Lobby UI (`LobbyUI`, ScreenGui `WorldExeLobbyUI`)
- **Top bar.**
  - `WORLD.EXE_` logo.
  - Tabs: **HOME | ITEM SHOP | BUILD / KIT**.
  - Player card showing **callsign "OPERATOR" + level only** (never the account name, per the project rule).
- **HOME.** A bottom-right cluster, clear of the bed, the canopy screen and the desk:
  - CHALLENGES / PROGRESSION / NEWS chips with placeholder cards;
  - SQUAD 1/3 READY;
  - **PLAY / ENTER MATCH**;
  - the queue panel: timer, CANCEL, and a "SIMULATE MATCH FOUND (TEST)" link.
- **ITEM SHOP.** Categories (headsets, jackets, trails), 6 placeholder cards each, select-to-preview. "Prototype: no purchases, no Robux, no inventory changes." No MarketplaceService calls exist.
- **BUILD / KIT.** Four slots (primary, secondary, gadget, headset mod) with < > to cycle options. Local only; nothing is saved or read by gameplay.
- **Overlays.** MATCH FOUND / LINKING banner, fade, ENTERING WORLD.EXE loading bar, "prototype ends here" + RETURN TO LOBBY.
- **Hidden core UI.** Chat (TextChatService window and input off), player list, backpack, health and emotes are hidden in the lobby.

## 7. Match entry and VR deployment
- **Matchmaking is separate from deployment.** `play()` → placeholder QUEUE (4 s) → `matchReady()` (local simulated event; a future real matchmaker would call this) → MATCH_FOUND (0.9 s) → DEPLOYING (3.6 s) → hold 0.5 s → fade → LOADING (2.6 s) → ENDED → `reset()` retracts the headset in 1.6 s and restores HOME.
- **One progress value drives everything.** `VRDeploy:SetProgress(p)` sets all of the following deterministically:
  - headset path: parked → unlatch → hover above the face → settle on the head;
  - both coils: pooled helix segments between the mount fairleads and the headset sockets, tapered at the ends;
  - the character pose blend (`NetoRig` FK, idle → VR);
  - the status LED (amber → cyan);
  - the visor slit, plate glow and light;
  - the "LINK" overlay on the middle monitor.
- **Worn pose.** The headset sits relative to Neto's head using v5e frame 112, lowered 0.12 studs after the play-test close-up. From the front and side, the visor covers the eyes and nothing visibly clips.
- **Neto (display only).** Neto is built on the client at run time from the **unchanged 2026-11-25 data of the owner-approved Neto Studio test** (EditableMesh + EditableImage):
  - **no new export from Blender, no upload, no asset ID**;
  - credit "Neto model created by @evanciao";
  - **local prototype only: this place must never be published or shared.**
  - The pose is fitted to the v5e points: pelvis, neck, head top, ankles and toe within 0.10–0.46 studs, hands about 0.35–0.58.
  - The legs clear the desk by 0.11 studs in every pose.

## 8. Tests (actual Studio play tests on the client)
| Area | Test | Result |
|---|---|---|
| Environment | Scale and orientation (Roblox Z = −Blender Y; marker = CAM_01 to 1e-4) | pass |
| Environment | C-pod, desk, window, city; no missing or inverted geometry (after R3/R5b/R8 fixes) | pass (see §10) |
| Environment | Export determinism (two runs) | identical hash |
| Camera | Marker move + 10° rotate → camera follows next frame | pass (distance 0, look dot 1.00000) |
| Camera | FOV attribute 40 → 40; restored to 51.5 | pass |
| Camera | Player camera and back: Custom + humanoid subject + FOV 70, then marker | pass (a first run restored "Fixed"; fixed) |
| UI | All three tabs, by command and **by real mouse clicks** (KIT tab + PRIMARY "next") | pass |
| UI | PLAY → QUEUE; CANCEL → HOME, still HOME 5 s later (no stale match) | pass |
| UI | Spam PLAY / match-ready twice → one clean sequence | pass |
| UI | Simulated phone 844×390 (compact): tabs, PLAY 279×92 px; shop grid scrolls (overflowed before the fix) | pass |
| VR | Match-ready → deploy → worn → loading → end → reset to the exact parked position (11.6902, 5.5834, −3.8420) | pass |
| VR | Headset and coils stay attached through the whole path; no cord detachment seen | pass |
| VR | No per-frame allocation: lobby descendants 2,421 before = 2,421 after a full cycle | pass |
| Integrity | Protected places 9/9, Combat Lab and v5e unchanged; reopen from file; 13/13 assets resolve | pass |

## 9. Performance (Studio play client, quality forced to 21)
- **Draw calls:** 263 (265 while deploying).
- **Scene triangles:** about 35.6k, Neto included.
- **Render CPU:** 5.9 ms.
- **Memory:**
  - textures 47.8 MB;
  - GUI 35.1 MB (238 SurfaceGuis: decals + city);
  - MeshParts 2.9 MB (Neto);
  - parts 2.3 MB.
- **Instances:** 888 parts, 1,008 wedges, 15 MeshParts, 74 neon parts, 1 transparent part (the window), 12 lights.
- **VR update:** `SetProgress` costs 1.49 ms per call in throttled Studio. It runs only during the 3.6 s deployment and the 1.6 s retract; nothing runs per frame at idle except the camera bind.
- **FPS.** Unfocused Studio is throttled to about 15 fps, so FPS was **not** measured (L-0136). It needs a focused desktop run and a real phone.
- **Graphics quality.** Quality levels 1 and 4 stay readable (flat-lit; the far city windows drop out at level 1). The first frames after joining are dark before lighting resolves, so the client starts behind black and fades in.

## 10. Visual comparison with v5e (C01–C03) and remaining differences
**Matches:**
- composition from the marker, with the desk as the focal point;
- the C-pod silhouette with the inclined landscape screen;
- the bed and the desk overlap;
- teal / cyan / amber palette;
- posters;
- Neto feet-up in the chair;
- the parked headset in front of the window;
- the city with signs and lit windows;
- the worn headset with coils.

**Remaining differences (honest):**
- Overall the room is a little darker and more contrasty than the AgX render. The canopy top face reads black, and the floor pool is weaker.
- City: less fine sparkle; windows are chunkier (the dense facade, by design for distance); the haze varies with the view.
- Coils are 6-segment-per-turn zig-zags (PSX) rather than smooth helices.
- The visor glow is a little stronger than v5e.
- Textures are slightly softer: MaterialVariants are bilinear. The decals use Pixelated resampling.
- Neto's hands are about 0.4 studs off the v5e pose. Her look is the runtime mesh with flattened normals (as in the Neto test).
- The Studio viewport is 2:1, so the screenshots show more at the sides than the 16:9 render.

## 11. Issues found and fixed in this milestone
1. **Cylinder test.** It took the C-pod prism for a cylinder. Now an equal-radius check is required.
2. **Stale normals.** `bmesh.transform` left object-space normals, so plates on the rotated pod were wrong. Fixed with `normal_update`.
3. **Plate offset.** Plates offset along unreliable normals covered the posters. Plates are now centred, and decals sit 0.036 studs out.
4. **Export determinism.** Island cuboid detection depended on set order. It now uses the mesh edges.
5. **Atlas overlap.** The first atlas overlapped (chart over the pulp poster). It was re-laid out and re-uploaded.
6. **Glass.** Glass hid the whole city (rule R8).
7. **Sparse facade.** The v5e facade averaged to black at distance, so a dense facade replaces it (R7b).
8. **Window light.** A window-sized SurfaceLight flared the pier beside the window, so it became a spotlight 2.2 studs inside.
9. **UIScale.** UIScale also shrank the full-screen root, so the root is now sized 1/scale.
10. **Camera restore.** It restored the transient "Fixed" type, so it now always restores Custom.
11. **Headset height.** The headset rode on the forehead and was lowered 0.12.
12. **Compact shop.** The grid overflowed on a phone, so it is now a ScrollingFrame.
13. **Queue text.** The queue footnote overlapped the test link.
14. **VR builder step.** It wasn't re-runnable on its own and wiped the rig, so it now returns the parts first.
15. **Module caching.** The MCP `require` cached old module code. The tooling now requires a fresh clone.

## 12. Future integration requirements (not done; need owner approval)
- **Matchmaking.** Replace the local queue with a real one and call `matchReady()` on a confirmed match. Then hand off to TeleportService / round start after `ENDED`. Gate deployment on a server-confirmed match.
- **Neto.** Decide Neto's licensing for any published build: the current runtime-mesh approach is local-only. The alternative is the owner's own skin.
- **Shop and loadout.** These need real data: a cosmetics catalogue, purchases and a loadout service. All are absent by design.
- **Performance.** Measure FPS on focused desktop and phone runs. Consider bulk-moving the coil and headset parts (`workspace:BulkMoveTo`) and cutting the city SurfaceGuis (merge faces or use far cards).
- **Real devices.** Test the layout on real phones and tablets: only a simulated 844×390 viewport was tested. Check the 3D framing at 19.5:9.
- **Lighting.** Optionally tune toward v5e: canopy top face, floor pool and a finer city.

## 13. Change after review: open the bed's foot end (owner, 2026-12-02)
Owner request: "could you remove the wall between the bed and the desk".

**Diagnosis.** The wall was a conversion bug, not v5e geometry.
- The exporter filled each many-sided face as a fresh face **without computing its normal first**, so Blender's polygon fill projected on the wrong axis.
- As a result, the C-pod's foot cap filled the whole open hollow of the C. In Blender, rays through that hollow hit nothing.
- **Fix:** call `normal_update()` before triangulating. Total: 1,672 records (R4 = 502).

**Owner's choice: remove only the back strip** (marked screenshot S22).
- New rule **R12**: the pod's foot cap is cut at z 0.45 m and 1.32 m, and the thin back-wall band between them is dropped.
- The canopy end and the sloped pod-screen block are unchanged.

**Result.** From the lobby camera, the bed now runs straight into the desk.
- The desk underglow and the full monitor bank show, as in v5e (C04, S23, S25).
- **Place:** SHA-256 `9572350f5b3e9a9a1f3c49d68049495e90a69a0b5723f787dfe1716a8ad8541a`. **Backup:** `04_open_foot`.
- Export deterministic on two runs. Protected places 9/9 OK. v5e unchanged.

## 14. Change after review: city backdrop image (owner idea, 2026-12-02)
Owner: "replace the outside city view with a better looking png that would be less demanding on performance".

**Render.** `tools/render_city_backdrop.py` renders the v5e **ExteriorCity collection alone** from CAM_01's position. The frame is level, aimed at the window centre (yaw 16.9°), 90° horizontal, 2:1, 2048×1024, Eevee 128 samples, with the v5e world and compositor. The .blend is read-only and unchanged (`835433fa`).

**Grade and upload.** `tools/make_backdrop_tiles.ps1` applies gamma 1.8, which darkens the sky and facades to the through-the-window look while lit windows and signs stay bright. It splits the image into two 1024² tiles, uploaded privately:
- `city_backdrop_L` = rbxassetid://79936649195113
- `city_backdrop_R` = rbxassetid://115833552211790

**Builder rule R13** (`M.CITY_MODE = "backdrop"`; "3d" restores the part city):
- The ExteriorCity parts, city decals and facade SurfaceGuis are skipped.
- A card of two unlit SurfaceGui tiles, 800 × 400 studs, sits 400 studs from the camera position, perpendicular to the render direction. From the camera it lines up with the old city: the signs and panels land in the same places.
- Atmosphere density is 0, because the haze is baked into the picture.

**Moved-camera check.** With the marker moved 1.5 studs and turned 12°, the window was still fully covered and looked natural (S27). The card covers ±45° × ±26.6° around the window direction.

**Performance** (same Studio play setup):
| Measure | 3D city | Backdrop |
|---|---|---|
| Draw calls | 263 | **51** |
| Render CPU | ~5.9 ms | **~2.6 ms** |
| Parts | 888 | 569 (+1,000 wedges in the room) |
| Lobby SurfaceGuis | 238 | 11 |
| Texture memory | 47.8 MB | 58.8 MB (+2 × 1024² images; this session also still held the old city textures) |
| GUI memory | — | ~36.6 MB (mostly the two 1024² canvases) |

**Look.** The finer windows and the v5e signage now come straight from the Blender render (C05, C06).

**Limits:**
- The city has no real parallax for large camera moves. Re-render if the window direction changes a lot: the yaw and FOV are parameters.
- The window glass and rain layer still sit in front.

- **Place:** SHA-256 `08271455746e39845647a94a808865588bdcc04182c8100a7d78c5dd1a5b1063`. **Backup:** `05_city_backdrop`.

## 15. Change after review: a skyline view across the city (owner, 2026-12-02)
Owner: "the current view of the city isn't very good". The owner picked **"Wrong viewpoint"**, then **"Across the skyline"**: eye level with the towers, more sky, horizon in the middle.

**Finding.** The v5e city is a narrow wedge built for one frustum. Five test viewpoints showed it as a small floating cluster from anywhere else (`textures/source/viewpoints/viewpoints_sheet.jpg`), so moving the camera could not fix it.

**New dedicated skyline scene:** `tools/build_skyline_backdrop.py` writes `blend/SkylineBackdrop_v1.blend`.
- **Built from v5e safely.** v5e is opened as a template only; its city materials, world, colour management and compositor are kept, and the result is saved under a new name. v5e is unchanged (`835433fa`).
- **Seeded.** Seed 1207, so a rebuild is identical.
- **Contents:**
  - 5 rows of towers from 150 m to 2.7 km across the full width, plus 753 low "city fabric" blocks with street gaps;
  - 3 landmark towers with lit crowns, neon stripes and beacons, and the ring emblem;
  - 20 glyph signs (v5e sign atlas) and neon edge strips. The blank glowing boxes are gone.
- **Distance fog** is thinned from k 0.006 to 0.0022, so the far rows fade gradually.
- **Eye and framing.** The eye is at 95 m. Near rows stay below eye level, so you look over them. Tower tops stay within about 8° above eye level, because the lobby window only shows ±11° vertically. The landmarks sit inside the window's yaw range.
- **Output.** 2048×1024 render, graded γ 1.8, two tiles, shown on the same R13 card (no geometry change in Roblox). See S30 for the full picture with the window area marked.

**Uploads (private):**
- **Final:** L `rbxassetid://102847996719668`, R `rbxassetid://121708709704288`.
- **Superseded, unused:**
  - first skyline (crowns above the window): 124095109346083 / 87767978103246;
  - v5e wedge render: 79936649195113 / 115833552211790.

**Moderation note.** Freshly uploaded images render black (blank placeholder) for a few minutes while Roblox reviews them, even though `IsLoaded` is true. A tile uploaded about 5 minutes earlier showed correctly. The moderation state can't be queried: the Open Cloud scope `asset:read` is not granted to the MCP.

**Verified in Play** after the review delay (S31, C07). **Place:** SHA-256 `06ff256d94c43663cea027023870a2781dba2a7fa4982c2b3726425f74afd17f`. **Backup:** `06_skyline`. Protected places 9/9 OK.
