# Destruction, VFX and Sound v1 (Session 4 prototype)

Date: 2026-12-07. Branch `proto/destruction-fx-v1` (from PR #30 head `aea4d2c`). The place is an isolated local copy, `C:\WORLD.EXE-Art\DestructionFX\place\WorldEXE_CoreRound_DestructionFX_v1.rbxlx`.
Nothing was uploaded, published or merged, and no paid services were used. All testing was **solo Studio Play** (no multi-client session).

## 1. Review of CCDestruct and Fx (before)

| Area | Finding |
|---|---|
| State model | `CC_Breakable` + `CC_Kind`: intact, damaged (the server darkens Color, which replicates to everyone), broken (CanCollide, CanQuery and CanTouch off, Transparency 1). The model was sound, and the server stays authoritative. |
| Reset | It **did not restore the original state**: it forced CanQuery and CanTouch to true and decal Transparency to 0, and ignored Textures, lights, Material and CastShadow. A part authored with CanTouch=false or a 0.3 decal came back different. |
| Break visuals | CCClient `cc_break` spawned unanchored Concrete cubes for every material, with one "block" sound. There was no per-material identity, no budget and no quality setting. |
| Fx sounds | All sounds were pitch-shifted Roblox built-in `rbxasset://sounds/*` placeholders. Guns used the "throw" sound at a different pitch per weapon, and grapple used it too. |
| Cost risk | Several breaks in one frame spawned all their debris at once. There was no pooling. |

## 2. What was built

- **Server (`CCDestruct.luau`, rewritten; S4-owned).**
  - It takes a snapshot of every breakable at registration: Transparency, Color, Material, CanCollide, CanQuery, CanTouch and CastShadow, plus descendant Decal/Texture Transparency and SurfaceGui/Light/Particle/Beam/Trail Enabled.
  - `Reset()` restores that snapshot exactly. `Verify()` lists any mismatch, and gives **0 mismatches after reset** on all 48 bay breakables, including the five probe parts with non-default originals.
  - Optional authored `DFX_Damaged` / `DFX_Broken` folders are shown or hidden.
  - `CollapseGroup(group, cat, stagger, origin)` warns 0.45 s ahead (`dfx_collapse_warn`), then breaks the parts in order: `DFX_Order`, then top-down.
  - In DFX mode the server sends one `dfx_state` event per change (part, state, material, style, cause, origin, group) and **no longer changes visuals itself**. Collision and query stay on the server, and every visual is client-side. With the gate off, the legacy events and behaviour are unchanged.
- **Profiles (`DFXProfiles.luau`).** Five material profiles (stone, concrete, wood, glass, metal), each covering chunk size and count, fine debris, dust, sparks, remnant style, crack style and sound ids. Also a corruption palette, collapse sounds and four quality levels.
- **Client (`DFX/DFX.luau` + `DFXClient.client.luau`).**
  - Debris is pooled and anchored, with kinematic flight. It is never physics-simulated, so it cannot desync or block players. Particles come from pooled emitters using `Emit(n)`.
  - The event queue drains under a per-frame time budget, so a burst of events is spread over a few frames instead of spiking one.
  - Damaged state:
    - stone and concrete get random-walk cracks;
    - wood gets straight grain splits;
    - metal gets scratches and a dent with a lit rim;
    - glass gets a star crack with rings.
  - Broken state:
    - concrete gets jagged remnant edges with rebar;
    - wood gets plank stubs with splinters;
    - glass gets wedge shards;
    - metal gets bent flaps with a short hot tear line;
    - stone gets jagged edges.
  - Remnants are built only on edges that touch other collidable geometry, so freestanding walls leave no floating frames.
  - Bullet impacts leave material marks (cap 40) with dust, sparks, chips and a hit sound.
  - Explosions show a short neon core, a light, a ground ring, a capped scorch decal (12 max, 8 s fade), fire/smoke/spark bursts, capped shake, and a distant-boom variant beyond 160 studs.
- **Sound (`DFX/Sfx.luau`, `SfxBank.luau`).**
  - 64 ids and 145 original WAVs.
  - Variants rotate without immediate repeats.
  - Voices are limited per id and globally, sounds are distance-culled, and SoundGroups are set per category.
  - `Fx.Sound` routes to the new bank, so existing weapon and ability calls get new sounds without being edited. F7 switches old and new for A/B listening.
- **Test tools (Studio only).**
  - `DFXTest.server.luau`: Blast, Hit, Impact, Collapse, Reset, Verify and bench operations.
  - `tools/studio/coreround/dfx_20_build_bay.luau`: builds the test bay, which holds:
    - the five material panels, each with a reset probe;
    - corruption panels;
    - a physical balcony collapse;
    - a simulation-collapse crown;
    - a field of 24 walls.

## 3. Concepts shown

| Concept | Look | Where |
|---|---|---|
| Physical destruction | Material-true debris, dust, cracks and remnants. The collapse warning is dust trickle, a creak and a small shake; slabs fall in order, then break up where they land. | `DFX_01`, `DFX_02` |
| Reality corruption | The panel glitches into pixel-snapped voxel cubes, a few of them neon cyan or magenta, then reassembles in reverse on reset ("repair"). | `DFX_02` |
| Simulation collapse | A wireframe flashing red and cyan warns first; the blocks lift and drift off-axis, scan slices pass through them, then they dissolve into pixels. | `DFX_02`, `DFX_03` |

Shake is capped (`ShakeCap` 0.35), smoke is short-lived, and the scorch is small and light, following the brief ("clear, satisfying, no excessive shake or smoke").

## 4. Effects quality settings

| Level | Debris | Live pieces | Particles | Remnants | Cracks | Lights | Frame budget |
|---|---|---|---|---|---|---|---|
| High | 1.0 | 220 | full | up to 500 | yes | yes | 4.0 ms |
| Medium | 0.7 | 140 | reduced | up to 300 | yes | yes | 3.0 ms |
| Low | 0.4 | 70 | reduced | none | simple | no | 2.0 ms |
| Minimal | 0.15 | 25 | minimal | none | none | no | 1.2 ms |

F6 cycles through the levels in game. The levels are meant to become a player setting later; that menu belongs to S1's HUD and is not built here.

## 5. Scalability test (8 simultaneous RPG blasts, 24 walls broken at once)

| | High | Low | Minimal |
|---|---|---|---|
| Server `Area()` cost, all blasts | ~3 ms total | ~3 ms | ~3 ms |
| Server Heartbeat max | 19-26 ms | 19-26 ms | 56 ms (one frame, unexplained) |
| Client debris pieces | 189 | 49 | 24 |
| Client remnants | 100 | 0 | 0 |
| Particle emits | 426 | 90 | n/a |
| Client handler time | 32.5 ms spread over 8 frames, max 2.4 ms per frame | 27 ms over 12 frames | 39.5 ms over 24 frames |

- **Caveat 1: client frame times are not valid.** The Studio window was in the background, which caps it at about 15 fps. What was measured is the code's own time per frame, not the frame rate. A foreground, multi-client run is needed before any FPS claim. No mobile claim is made.
- **Caveat 2: fixed costs per event dominate.** These are about 0.2 ms per sound start and raycasts at about 0.05 ms each, which is why Minimal is not cheaper overall. Next step: pool Sound objects.
- The 56 ms server frame in the Minimal run needs a repeat before it is treated as real.

## 6. Sound

- Every sound is original procedural synthesis (`tools/audio/dfx_synth.py`). The per-file seed, generator, sha256 and licence are in `DFX_SOUND_SOURCES.md` and `C:\WORLD.EXE-Art\DestructionFX\audio\manifest.json`.
- No uploads. Sounds are auditioned only from a local Studio content folder.
- Audible A/B videos, recorded in game with game audio and captions saying which sound is OLD and which is NEW, are in `C:\WORLD.EXE-Art\DestructionFX\evidence\ab\`:
  - `AB_01_weapons_hits.mp4`: SMG, AR and LMG bursts; reload; hit, head and kill.
  - `AB_02_destruction_explosions.mp4`: the five material breaks; grenade and RPG.
  - `AB_03_abilities_movement.mp4`: shockwave, rampage, jump pad, detonator, stun, slide and land, grapple.
  - `AB_04_new_only_steps_objectives_ui.mp4`: footsteps for four surfaces, corruption, collapse, vault, core, uplink, collapse alert, UI. These had no placeholder before.
- Note: the corner status label in the A/B videos reads "SOUND: NEW" throughout. The big caption is the right label for each half.
- Mix note: the RPG explosion peaks at about 1.0 full scale in `AB_02`. Lower `exp_rpg` by about 2 dB in the next pass.

## 7. Contracts proposed (awaiting coordinator agreement)

The full text is in `side-session-notes/.../dfx-interfaces-S4-PROPOSAL.md`.

- **A. S1 ↔ S4 hook API.** Weapons and abilities keep calling `Fx.Sound` and `Fx.*`. S4 adds `DFX.Impact(pos, normal, material, weapon)` and `DFX.Explosion(pos, radius, kind)` for S1 to call, and S1's HUD files are not edited. No S1 module was changed in this prototype.
- **B. S2 ↔ S4 tagging and reset contract.**
  - Breakables carry `CC_Breakable` with `CC_Kind`, optional `DFX_Material` (otherwise derived from Material), `DFX_Style` (physical, corruption or simulation), `DFX_Group`/`DFX_Order` for collapses, and optional `DFX_Damaged`/`DFX_Broken` child folders.
  - The server snapshot covers everything S2 authors, so the Abbey's decals, lights and collision flags return exactly on reset.

## 8. Limitations and open items

- Solo Studio Play only. No 2+ client test, so replication of the `dfx_state` stream under load is unmeasured.
- Client frame rate not measured (window in the background). Mobile not assessed.
- Sounds play only in this Studio install (local content folder). A live game needs uploads, which need owner approval.
- The CCClient legacy break path is still in S1's file. In DFX mode it is bypassed by event gating, not removed.
- Lessons for the vault have not been written yet; lesson ids are needed from the coordinator.

## 9. Interfaces v2 (after S1 and S2 replied)

The contract is in `side-session-notes/.../dfx-interfaces-S4-v2.md` and has been sent to the coordinator.

**Implemented on this branch.** No S1 or S2 file or place was edited.
- **Groups (`DFX_Group`): a PROPOSED GAMEPLAY RULE that needs owner approval.**
  - A group has one HP pool equal to its kind's existing `ClassKit.Breakable.Hp`.
  - Damaged and broken apply to the whole group.
  - Area and Box hits count once per group.
  - Container stage folders `DFX_Damaged` / `DFX_Broken` hold the authored stage geometry.
  - `CC_State`, `CC_HpNow` and `CC_Hp` are mirrored on the container and every member.
  - A `main+secondary` group material is resolved per member.
- **Hook API changes for S1:**
  - `DFX.Impact` takes an `opts` argument (`own`, `kind`, `material`).
  - `DFX.Explosion` no longer moves the camera; it calls `DFX.OnShake` listeners instead.
  - New `DFX.Break` / `DFX.Crack` entry points, which do nothing on a repeat call.
  - One quality source: `DFX.Quality()`, `QualityTier()` and `QualityChanged`, plus the `DFX_Quality` attribute; `Fx.Reduced` follows it.
  - All DFX parts now live under `Fx.Folder().DFX`.

**Test-only bay row.** `tools/studio/coreround/dfx_21_group_test.luau` adds two groups laid out the way S2 will author them:
- T01: a wall bay of 3 stone blocks and a wood lintel, with a crack panel and a rubble heap as stage geometry;
- T02: a floor bay of 3 planks.

**Measured in solo Studio Play:**
- **Material per member:** the blocks resolve to stone and the lintel to wood.
- **One pool per hit:** a 60-point blast covering all four members takes 60 off the pool once; a rampage box takes 200 once.
- **Damaged stage:** at 40/300 the whole group is damaged and the crack panel shows.
- **Broken stage:**
  - every member is broken (no collision, hidden);
  - the rubble heap shows with its collision;
  - the crack panel is hidden again.
- **Collapse:** `CollapseGroup("T02")` breaks all 3 planks in sequence.
- **Reset:** `Verify()` = **0 mismatches**, and the stage parts are hidden again.
- **Client API:**
  - the debris folder is `Workspace.CoreRoundFx.DFX`;
  - an explosion moves the camera 0 studs and sends one shake request (0.17);
  - all 4 impact kinds and the no-part form run without error;
  - a repeated `Break` adds nothing;
  - quality Low gives tier "low", the signal fires and `Fx.Reduced` = true;
  - all 17 legacy `Fx.Sound` names run without error.
- **Group break on screen:** a group broken by the server shows on the client as 4 member breaks.

**After Session 2 accepted v2:**
- **Untagged containers are now handled.** CCDestruct registers every `DFX_Group` container at `Init()`, tagged or not, so a not-yet-approved group never shows overlapping authored stages.
  - Its stage folders are snapshotted while all stages are still in Workspace, then hidden.
  - Test: an untagged test group with `Intact` / `DFX_Damaged` / `DFX_Broken` folders:
    - its damaged and broken stages were hidden at start;
    - a 500-point blast did nothing to it;
    - Verify = 0.
- **Open items (not built):**
  - S2's Collapse preview also removes non-group anchors (bay 5 nave vault and roof meshes near D04). A server-driven version would need a separate map hook, not a group.
  - S2's `Map_SelfState` must be `false` before the server starts, so that no map script moves stage folders before `CCDestruct.Init()`.

**v2.1, after Session 1's review:**
- **Fix 1, stage hits:**
  - A `DFX_Damaged` stage now replaces the intact members by default; `DFX_DamagedMode = "overlay"` keeps them visible.
  - Direct hits and Box hits on damaged-stage parts count against the group.
  - Test on T04, a replacement door with 160 HP:
    - a 90 explosive hit on the intact door leaves 25 HP; the door hides and the splintered halves show with collision;
    - a 20 hit on a splintered half deals 30 and breaks the group;
    - after reset, a rampage box over the hidden door hits the stage once (-10);
    - hits on the broken-stage stub deal 0.
- **Fix 2, reset during collapse:** reset counter added. Test: Reset 0.7 s into a 3-plank collapse leaves all planks intact 2 s later.
- **Requests 3 to 5:**
  - contract text added: `CollapseGroup` is a tool only, and `collapsing` is a state;
  - an unknown `CC_Kind` logs a warning (seen in the console);
  - the legacy `cc_break` / `cc_crack` payloads carry `group` and `quiet`.
- Verify = 0 after every reset.

Contract (closed 2026-12-07): `docs/prototypes/DFX_INTERFACES_V2_1.md`. Two authoring rules added at closing: damaged-stage parts in a group container are authored `CanQuery = true`; stage parts directly on a single part are authored `CanQuery = false`.

## 10. Evidence

- Videos (game audio): `evidence/video/DFX_01_materials_damage_break.mp4`, `DFX_02_corruption_repair_collapse.mp4`, `DFX_03_impacts_explosions_quality_simcollapse.mp4`.
- Sheets: `evidence/sheet01_materials.jpg`, `sheet02_corruption_collapse.jpg`, `sheet03_impacts_explosions.jpg`.
- A/B audio: `evidence/ab/AB_01..04*.mp4`.
- City tools index: `C:\WORLD.EXE-Art\Coordination\CITY_ARCHITECTURE_TOOLS_INDEX_2026-12-07.md` and snapshot `Backups\CityArchitectureTools_snapshot_2026-12-07.zip`.
