# Movement Foundation v1: report

**Date:** 2026-12-02
**Branch:** `proto/movement-foundation-v1`, stacked on `proto/core-round` (draft PR #23, left unchanged).
**Status:** built and Studio-tested; STOPPED for owner + ChatGPT review. Nothing merged, published or integrated.

**All values are provisional.** None is an approved default.

**Scale:** 1 m = 3.4896 studs (Neto basis). The test avatar is the Studio default R15, 5.99 studs tall including accessories.

## 1. What was built

### Base
- **Stacking.** The branch stacks on PR #23 at c946bdf and also includes the three owner-requested movement-test commits (local branch `proto/core-round-movetest`):
  - d6907e8: the slide body follows the slide direction;
  - 2c3cdc7: wall-run entry rise;
  - 422f42f: Super Dash survives obstacles and can reverse.
- **PR #22 (wrist hacking)** was not imported. No ForceR6; the rig stays R15.
- **Isolation.** Everything new runs only when the movement yard sets `Workspace.WORLD_EXE_MoveFoundation` (as well as the Core Round gate). In the Core Round test yard the PR #23 client and server behave as before; see §9.

### Shared (`ReplicatedStorage/WORLD_EXE/CoreRound/`)
- **`MoveKits`**
  - Three classes: Light, Medium and Heavy.
  - A loadout is 1 weapon + 1 ability + 2 gadgets.
  - Two starter presets per class, validated so classes never mix.
  - Weapons and gadgets are placeholders; there is no combat.
  - Abilities:
    - `grapple`: Light;
    - `superdash`: Light and Medium, experimental;
    - `dash`: Medium and Heavy.
  - General traversal is not part of any kit.
- **`CoreConfig`** gains these groups:
  - `ClassLight`, `ClassMedium`, `ClassHeavy`;
  - `Found` (switches, coyote time, jump buffer, air control);
  - `Vault`, `Grapple`, `FCam`;
  - grapple speed caps in `Net`.
  - All values are live-tunable through `CoreTune_<Group>_<Key>`.

### Server (`ServerScriptService/.../CoreRound/MoveFoundation`, wired into `CoreRound.server`)
- **Class records.** The server keeps the authoritative class and preset and publishes `MF_Class`, `MF_Preset`, `MF_Ability` and `MF_GrappleReadyAt`.
- **Ability eligibility comes from the server's record**, never from what the client claims:
  - grapple;
  - `dash` (Dash or Super Dash);
  - `super` (Super Dash only).
- **Grapple validation:**
  - alive and not stunned;
  - not already active;
  - cooldown (server time);
  - range, with slack for latency and speed;
  - the server's own line-of-sight ray must reach the claimed anchor within 2 studs;
  - anchor surface: not facing down, anchored, collidable, and not `MF_NoGrapple`.
- **Grapple lifetime.**
  - The character attribute `MF_GrapplePt` drives every client's cable.
  - It is cleared on release, on a timeout (MaxSeconds + 0.75 s), on death, respawn or class change, and on disconnect.
- **Speed monitor.** It applies the grapple caps (84) during a validated grapple and for 1 s after it.
- **Requests.**
  - `mf_vault`: a logged report, bounded by the class's maximum height.
  - `mf_gadget`: checks eligibility for the slot.
  - `mf_dev`: whitelisted comparison switches, yard only.
  - Disc, charge and shield requests are refused in the yard.
- **`MF_Traverse` collision group** is registered (it does not collide with Default). It is used only while a cleared vault or mantle path runs.

### Client (`StarterPlayerScripts/.../CoreRound/`)
- **`MoveFoundationClient`** is the entry point. In the yard it replaces the Core Round client, so there is no disc or shield.
- **`MoveInput`** is the single input map; see §5.
- **`Locomotion`:**
  - class profile taken from the server's attributes;
  - walk, sprint and crouch-walk, with an acceleration ramp and deceleration;
  - air-control limiter;
  - coyote time;
  - jump buffer;
  - ladder climb speed;
  - class jump height.
  - It feeds `Movement`, which stays the only writer of `WalkSpeed`.
- **`Vault`:** vault and mantle, plus auto-mantle; see §3.
- **`Grapple`:** the Light ability, plus cable rendering for every player; see §4.
- **`CameraMode`:** first- and third-person dev toggle. **`Aim`** has no shoulder offset or wall push in first person.
- **`DevPanel`:**
  - class and preset buttons;
  - comparison switches;
  - live readout (class, ability readiness, speed, vertical speed, speed cap, state, view, fps);
  - the input map.

### Reused from Core Round, unchanged in behaviour
- slide and Power Slide Jump;
- wall-run v2;
- Dash and Super Dash;
- Poses animation;
- SpeedFx;
- FOV.

### Small hooks in Core Round files (defaults keep the Core Round behaviour)
- `Movement.SetProviders`: a base-speed provider and a Super Dash gate.
- `Slide` dep `runSpeed`, which falls back to `Move.RunSpeed`.
- `Aim.FirstPerson`, and no auto-turn while on a ladder.
- `CoreRoundClient` returns early in the movement yard.

## 2. Velocity and camera ownership
- **`MoveState` owner** at any moment:
  - nil: the Humanoid is running;
  - `slide`, `dash`, `super`;
  - `wallrun2`, `walljump2`;
  - `vault`, `grapple`.
- **Forced claims** (vault, grapple) end the previous owner cleanly through its existing hand-over path.
- **Camera writers:**
  - the Roblox camera module (position);
  - Aim (CameraOffset, then roll after the camera update);
  - Movement (FOV).
- CameraMode only switches modes.

## 3. Vault and mantle (new)
- **Trigger:**
  - a jump press in front of an obstacle;
  - or auto-mantle while airborne and pushing forward. It checks every frame: measured, a throttled check let the Humanoid's own step-up snap the root about 2.3 studs onto a 9-stud ledge first.
- **Detection:**
  - forward rays find the face;
  - a downward ray, started in open air, finds the top: h = top − feet;
  - a ceiling ray checks above the start position;
  - a body box checks clearance over the edge at the path's peak;
  - for a mantle, a stand box on top and a floor under it;
  - for a vault, the obstacle's far edge within VaultDepth and a clear landing box.
  - When any check fails nothing happens, so you get a normal jump or nothing at all.
- **Motion:**
  - a scripted path with an eased rise and a delayed forward move (rise, then over or onto);
  - the root moves continuously every frame;
  - exit velocity: vault keeps entry speed (14 → class sprint); mantle exits at 12.
  - **Measured: maximum 0.92 studs per 60 Hz frame.** The first version jumped 1.8–1.9 studs in one frame, because physics pushed the legs out of the edge. That was fixed with the `MF_Traverse` collision group, applied only to a pre-cleared path.
  - The camera follows the root; there is no camera snap.
- **Durations measured:**
  - vault: 0.36 s;
  - mantle: 0.45–0.55 s (0.28 + 0.04 × h).

## 4. Grapple (Light)
- **Aim and anchor:**
  - camera crosshair, hitscan to 125 studs (about 36 m);
  - client checks: surface, underside, and line of sight from the chest.
- **A miss fails gracefully:** a 0.15 s red tick, a deny sound, only a 0.4 s retry block, and no cooldown spent.
- **Pull:**
  - LinearVelocity with finite force (mass × 3500);
  - ramps to 62 studs/s at 160 studs/s²;
  - 14 studs/s of sideways steering;
  - capped at 72.
- **Release:**
  - Q again (cancel);
  - jump (a hop of at least 18 up);
  - arrive within 4.5 studs: a pop of at least 26 up onto a top surface or ledge lip, and the speed into a wall is removed;
  - cable cut (checked every 0.1 s);
  - head-on obstacle;
  - ceiling ahead (no upward release);
  - 2.2 s;
  - death, respawn, unequip, or server rejection.
- **Momentum is kept on release,** capped at 72 horizontal and 70 vertical, and handed to Movement's carry.
- **Cooldown:** 5 s, timed on the server.

## 5. Input map (no conflicts)
| Action | Keyboard / mouse | Gamepad | Touch |
|---|---|---|---|
| Sprint | hold Left Shift | L3 (toggle) | SPRINT (toggle) |
| Crouch / Slide | hold C | hold B | SLIDE (toggle) |
| Jump / Vault / Mantle | Space | A | jump |
| Ability (equipped) | Q | X | ABILITY |
| Gadget 1 / 2 (placeholders) | E / F | LB / RB | G1 / G2 |
| Camera 1P / 3P (dev) | V | D-pad up | – |
| Dev panel | F4 | D-pad down | – |
| Free cursor | Left Alt | – | – |

- **Q runs the equipped ability only.** Measured: with the grapple equipped, a real Q press grappled and never dashed.
- Left Ctrl is not used, because Ctrl+A and Ctrl+D are Studio shortcuts in test windows.
- Roblox shift-lock is disabled in the yard, because Left Shift sprints.
- Fire and aim (MB1 / MB2, R2 / L2) are unbound: there is no combat.

## 6. Comparison switches (dev panel, server-set)
| Switch | Values |
|---|---|
| Equal speed | all classes use Medium |
| Fast sprint baseline | L 42 / M 38 / H 34 instead of 36 / 33 / 29 |
| Auto-sprint | on / off |
| Air control | class limit, or Roblox default |
| Wall-run | `WallRun2.Mode` 2 / 0 |
| Power Slide Jump | 1 / 0 |
| Auto-mantle | on / off |

Super Dash is the equipped ability in Light B and Medium B.

## 7. Movement yard
- **Place:** `C:\WORLD.EXE-Art\CoreRound\MoveYard\place\WorldEXE_CoreRound_MoveYard_v1.rbxlx`.
- **Build:** native parts only, 312 parts, from `tools/studio/coreround/mf_20_build_yard.luau`.
- **Zones:**

| Zone | Contents |
|---|---|
| A | speed lane, 300 studs with markers |
| B | slopes 10°, 20°, 30° with platforms and ladders |
| C | standard stair (rise 1, run 1.6, 13 = one storey) and headroom gates 6 / 6.5 / 7 / 8 |
| D | vault walls 1–5; mantle blocks 4–10; jump-mantle ledges 8–14 |
| E | 3-storey building: storey 13; windows with sill 3, 7 tall; balconies with 3.5 railings; two interior stair flights; ladder shaft; exterior ladder; roof with 3-high parapet; combat-sized ground floor (46 × 34) with cover |
| F | rooftop gap run at height 26, gaps 8 / 14 / 20 / 26 / 32 |
| G | grapple tower 70 tall with a gallery at 45; overhang (underside test); recessed target at 20; no-grapple glass panel; reach rings 25–125 |

- **Screenshots:** `MoveYard\evidence\` (Y01 overview, Y02 building, Y03 slopes, stairs, rooftops and overhang).

## 8. Measurements (Studio, real keyboard input unless marked)
Studs and studs/s, at 60 Hz physics in an unfocused Studio window. Rendering there is throttled to about 15 fps (L-0136), so camera timing is judged per render frame.

**Speeds and jumps**

| | Light | Medium | Heavy |
|---|---|---|---|
| Walk | 17.0 | 15.0 | 13.0 |
| Sprint | 36.0 | 33.0 (also in 1P) | 29.0 |
| Time to sprint | ~0.15 s | — | — |
| Jump height | 7.51 | 6.91 | 6.30 |
| Sprint-jump flat distance | 19.8 (air 0.55 s) | 17.6 (1P) | not measured; estimate ~14.3 |
| Ladder climb | 15.0 (exactly Climb) | 13 (config) | 11 (config) |

- Light reaches walk and sprint in about 0.15 s. **Stopping is instant** (the Humanoid's own ground stop; there is no deceleration on release).
- **Stairs** (rise 1, run 1.6): Light keeps its full 36 sprint and climbs one storey (13 studs) in about 0.65 s.

**Traversal**

| Test | Result |
|---|---|
| Coyote jump | fired 0.068 s after walking off a roof edge |
| Jump buffer | press about 0.1 s before landing → jumped on touchdown |
| Air control on / off | release W just after a sprint-jump: landing speed 18.6 vs 7.4 |
| Vault | 4.0 wall, 0.36 s, exit 14, maximum step 0.92 studs/frame, collision group restored |
| Standing mantle (Light) | 6.0 block, 0.52 s |
| Jump + auto-mantle reach | Light 12 ✓ (14 ✗); Medium 10 ✓ (12 ✗); Heavy 10 ✓ (h 4.75 of 4.8) and 8 ✓ |
| Slide | entry 52 from 36 |
| Power Slide Jump | launch 79.9 up, rise 17.0 |
| Wall-run on the building wall | entry 36 → 41, runs end at window edges |
| Light B Super Dash | dash 27.7 + Super Dash 71.2 |
| Medium A dash | 27.7; the second press does not become a Super Dash |
| First person | `LockFirstPerson`, camera 0.56 from the head, head hidden, no offset; same sprint speed as third person |

**Grapple**

| Test | Result |
|---|---|
| Real Q press, wall anchor 25 studs | peak 62, arrived in 0.55 s |
| Rooftop to rooftop (top surface), 80 studs | 1.47 s, peak 62.5, pop onto the roof (test op `GrappleDir`) |

**Frame rate (client loaded to about 30 Hz)**

| Test | 60 Hz | 30 Hz |
|---|---|---|
| Sprint | 36.0 | 36.0 |
| Jump height | 7.51 | 7.51 |
| Sprint-jump distance | 19.8 | 20.85 (one 34 ms sample) |
| Vault | 0.36 s | 0.38 s |
| Grapple | 1.47 s, peak 62.5 | 1.50 s, peak 62.2 |

A key tap shorter than one frame can be dropped at low frame rates. That is engine input sampling.

**Server**

- No speed or vertical violations were logged in any solo test; only the test teleports were logged.

## 9. Security, multiplayer and regression results

### Forged and invalid requests (solo, and from a second client)
Every case was refused with the right reason:

| Request | Refused with |
|---|---|
| Anchor through geometry | `los` |
| Roof underside | `underside` (also refused locally) |
| Out of range | `range` |
| Malformed or NaN | `bad` |
| Dash with the grapple equipped | `ineligible` |
| Super Dash as Heavy | `ineligible` |
| Grapple as Medium or Heavy | `ineligible` |
| Gadget slot 3 | `slot` |
| Non-whitelisted dev key | `dev_key` |
| Invalid preset | `invalid_loadout` |
| Repeat during cooldown | `cooldown` |
| No-grapple glass (real Q) | `surface` miss, no cooldown spent |

**Spam:** 60 valid grapple requests in about 1 s gave 1 accepted and 59 refused as `active`.

### Two clients (owner-started Server + 2 Clients, players redacted as A and B)
- **Replication:** B saw A's anchor attribute 36 ms after A activated (server time) and drew the cable 66 ms after that.
- **Latency** (about 224 ms round trip on A): the server accepted the grapple at +0.15 s, and B drew the cable at about +0.22 s. A's own pull starts at once because it is predicted. Nothing was rejected.
- **Death mid-pull:** B's cable was gone within 0.09 s (attribute) and 0.15 s (beam), with no leftover cables.
- **Disconnect mid-grapple** (server kick): the server logged `grapple_end:left` and dropped the player's state.
- **Consoles:** no errors on the server or the clients.
- **Network shaping** was reset to 0 on all three processes afterwards.

### Cleanup (solo)
- **Class change mid-pull** (unequip): released with no constraints or cables left; owner nil.
- **Death mid-pull:** cleared on the server and the client; the respawned character is clean (owner nil, class kept, jump height re-applied).

### Regression
On a copy of the final PR #23 place (b7206d06…, the original untouched), with this branch's code:
- the Core Round client runs and the Foundation client stays inert;
- `WalkSpeed` is 36;
- Dash then Super Dash works;
- the real-key slide entry is 52 from 36, the same as before.

## 10. Not tested
- **Physical gamepad and touch devices:**
  - bindings exist and gamepad key codes reach the same actions;
  - touch buttons are laid out;
  - neither was tested on real hardware.
- **Low frame rates below about 30 Hz,** and real frame rates (the Studio window was throttled).
- **More than two clients.**
- **Heavy sprint-jump distance** (estimated only).
- **Medium and Heavy climb speeds** (config only; Light measured).
- **Crouch:**
  - a speed and camera drop only;
  - no crouch pose;
  - no smaller collider, so you cannot fit under low gaps;
  - the slide pose is visual only (R15 collision parts stay the same height).
- **Vault and mantle animation:** vault reuses the Power Slide Jump tuck pose; mantle has no pose.

## 11. Unresolved decisions (owner)
1. **Class profile numbers** (walk, sprint, accel, jump, air, climb, mantle scale): all provisional.
   - Light sprint 36 matches the Core Round run (36).
   - Is Heavy at 29 too slow?
2. **Standard vs fast sprint baseline.**
3. **Instant stop vs a deceleration on release.** A release deceleration needs a velocity writer on the ground.
4. **Mantle reach.** Standing L 6.9 / M 6.0 / H 4.8; with jump about L 12–13 / M 10–11 / H 10. Too generous for map control?
5. **Auto-mantle on by default?** Hold-forward ledge grabs vs press-only.
6. **Grapple:**
   - range 125 and cooldown 5 s;
   - pull 62;
   - whether to allow anchors on moving parts (currently anchored only);
   - whether the cooldown should start on release instead of activation.
7. **Abilities and items:**
   - Super Dash stays experimental (Light B and Medium B);
   - does the plain Dash stay general, or remain a Medium / Heavy ability?
   - Heavy has no distinct ability yet (Dash in both presets).
8. ~~Class change resets the grapple cooldown.~~ **Fixed in the review follow-up (§15):** cooldowns and charges now belong to the player and survive class and preset changes.
9. **Crouch.** Real low-profile movement (collider and pose) or not.
10. **Wall-run on or off for the new map.** The building windows split wall-runs into short segments.
11. **First person:** the local body is fully hidden (no arms or viewmodel yet).

## 12. Map Traversal Handoff (for the Blackwater Abbey session; this report does not edit that map)
Studs (m in brackets, 1 m = 3.4896 studs). These are measured on the default R15 avatar, which is 5.99 studs tall.

### Movement speeds

| | Walk | Sprint | Climb | Typical arrival speed |
|---|---|---|---|---|
| Light | 17.8 (5.1 m/s, FINALS) | 23.0 (6.6, FINALS) | 15 | slide 33; Super Dash 70; grapple 62 |
| Medium | 16.4 (4.7, estimate) | 22.0 (6.3, estimate) | 13 | slide 32 |
| Heavy | 15.2 (4.35, FINALS) | 20.9 (6.0, FINALS) | 11 | slide 31 |

- **Cross-map time at sprint:** Medium covers 1,000 studs (287 m) in about 45 s (THE FINALS pace).

### Jumps and gaps
- **Jump height:** L 7.5 / M 6.9 / H 6.3 studs (2.15 / 1.98 / 1.80 m).
- **Flat sprint-jump distance (measured):** L 12.6 / M 11.7 / H 10.4 studs (3.6 / 3.4 / 3.0 m).
- **Gap design:**

| Gap (studs) | Who can cross |
|---|---|
| ≤ 10 (2.9 m) | every class |
| 11 | Light and Medium |
| 12 | Light only |
| ≥ 13 (3.7 m) | Power Slide Jump, Super Dash or grapple (Power Slide Jump forward speed after the FINALS-matched slide is about 22 studs/s) |

### Vault and mantle
- **Steps** under 1.3 studs (0.37 m) are auto-stepped.
- **Vault** over thin obstacles 1.3–4.2 studs high (0.37–1.2 m), at most 4 deep. Railings 3.5 work.
  - Needs about **6.5 studs (1.9 m) clear above the obstacle top** at the edge. Windows with sill 3 and 7 tall (top 10) work.
  - Needs about **2.6 studs of clear floor** beyond.
- **Standing mantle:** ledge top up to L 6.9 / M 6.0 / H 4.8 above the feet.
- **Jump + mantle:** up to L 12 / M 10 / H 10 (Heavy marginal).
- **Ledges above 12 need** a ladder, stairs or the grapple.
- **Mantle needs a standing area on top:** at least 1.8 wide × 1.5 deep, and about 6 studs (1.7 m) headroom.

### Stairs, doors and storeys
- **Stairs** with rise 1 and run 1.6 (0.29 / 0.46 m) are climbed at full sprint.
- **Door and corridor headroom:**
  - at least 6 studs (1.72 m) to walk through;
  - **7–8 studs (2.0–2.3 m) recommended,** because a jump under 6 is capped by the lintel.
- **Storey height** 13 studs (3.7 m) worked with every stair and ladder in the yard.
- **Ladders:** TrussPart, 2 × 2; the exit at the top is clean. A 3-high parapet above the ladder top is mantled.

### Grapple
- **Reach** 200 studs (57 m) from the chest (owner change, §16; was 125). A full-length pull takes about 3.1–3.4 s.
- **Valid anchors:** anchored, collidable surfaces that face sideways or up, with a clear line from the player.
- **Roof undersides and down-facing faces are never valid.** Mark glass or decoration with `MF_NoGrapple`.
- **Ledge lips and roof tops** give a pop onto the surface.
- **Recessed targets** (a niche with a floor) work.

### Landing clearance
- **Grapple arrival:** keep at least 5 studs open around the anchor (the release distance is 4.5).
- **Slide:** a full slide on flat ground runs about 2.5 s and 52–57 studs (Light: entry 33 → about 12). A Power Slide Jump needs about 25 studs of straight run.

## 13. Reproduce
1. Create a place file named with `CoreRound`, for example `WorldEXE_CoreRound_MoveYard_v1.rbxlx`. A single Workspace item is enough; write it UTF-8 without a BOM. Open it in Studio.
2. From the repo root, run `node tools/studio/coreround/cr_serve.js`.
3. In Studio's Edit command bar (or MCP), run `cr_10_sync_code.luau`, then `mf_20_build_yard.luau`:
   ```lua
   loadstring(HttpService:GetAsync("http://127.0.0.1:8791/tools/cr_10_sync_code.luau"))()
   loadstring(HttpService:GetAsync("http://127.0.0.1:8791/tools/mf_20_build_yard.luau"))()
   ```
4. Save, then verify with `node tools/studio/coreround/cr_40_verify_saved.js <place>`. Result: 33/33, no extra scripts.
5. **Test hooks (Studio only):**
   - client `PlayerScripts.MoveFoundationClientTest`: `State`, `Logs`, `Ability`, `GrappleDir`, `Release`, `Vault`, `Sprint`, `Crouch`, `Camera`, `Class`, `Dev`, `Send`, `Readout`, `Reduced`, `AimLock`;
   - server `ServerStorage.MoveFoundationTest` (`Stats`);
   - server `CoreRoundTest` (`Log`).

## 14. Files and hashes
- **Place (after the owner tuning, §16, FINALS-matched speeds + camera / speed effects):**
  - `WorldEXE_CoreRound_MoveYard_v1.rbxlx`, SHA-256 `bacf9596bf8508a86068dd9790d4f8a7ba5731c333b85b9085fcae32ed28a495` (33/33 scripts, no extras);
  - identical backup `MoveYard\backups\06_camera_speedfx_2026-12-02.rbxlx`.
- **Earlier backups, still verifying:**
  - `05_finals_speeds_2026-12-02.rbxlx` (`f266dc16…`);
  - `04_walk_middle_2026-12-02.rbxlx` (`a980bc33…`);
  - `03_walk_ctrl_grapple_2026-12-02.rbxlx` (`3e9a5f1c…`);
  - `02_review_followup_2026-12-02.rbxlx` (`f07a4f50…`);
  - `01_solo_tested_2026-12-02.rbxlx` (`8e1a0bba…`).
- **Manifest:** `MoveYard\MANIFEST_SHA256.txt`.
- **Owner guide:** `docs/prototypes/MOVEMENT_FOUNDATION_V1_OWNER_PLAYTEST.md`; a copy is in `MoveYard\OWNER_PLAYTEST_GUIDE.md`.
- **Protected-items check:** 9/9 OK.

## 15. Review follow-up (2026-12-02): accepted for owner play-testing only
Movement Foundation v1 is accepted for owner play-testing, not for production integration. Changes:

1. **`mf_dev` is limited to the Studio test host.**
   - The host is the first player of a Studio play session: solo Play = you; Server + Clients = Player1.
   - It is refused outright outside Studio (`RunService:IsStudio()`).
   - If the host leaves, nobody inherits it.
   - Others get `not_authorized`, and the server logs `dev_denied`.
   - The panel greys out the shared switches for non-hosts. Class and preset switching (per player) stays available to everyone in the yard.
2. **Cooldowns cannot be bypassed by class or preset changes.**
   - The grapple cooldown (`readyAt`) and Dash / Super Dash charges (CoreMove) are kept per player.
   - Measured: grapple used, then Light → B → A, then 2.38 s still left and a retry refused (`cooldown`). Super Dash, then a switch to Medium B: 0 charges, and the next press refused (`no_charge`).
   - Switching stays instant in the yard.
   - **Rule for any match implementation:** loadout changes only at spawn or respawn. `mf_class` (and `mf_dev`) are yard-only requests and must not exist in a match build.
3. **The panel moved to the top right** (Roblox's menu and chat are in the top left) and shows a Left Alt cursor hint.
4. **Owner guide** with controls and a 7-step test order.
5. **Opening the place gives the playable yard directly:**
   - Play spawns you as Light A on the spawn pad, panel open.
   - No `CoreTune_` overrides are saved, so every switch starts at its default.

### Vault / mantle replication
**Solo Play, real input.** The server samples exactly the replicated position stream other clients receive.
- **Server view of a 4.0 vault:** 101 samples, at most 1.16 studs per 60 Hz frame (client view: 0.92), peak and end the same as the client's (end z 54.05 vs 54.1).
- **Collision group:** `MF_Traverse` is set on the owning client only. The server and other clients keep Default; the property does not replicate. Physics for the character belongs to its owner, so this is the intended effect.
  - Possible side effect: during the 0.3–0.6 s path, another player's character may still collide with the vaulter on that player's screen. Not tested.
- **Interruption — death mid-mantle:** the dying body is in `MF_Traverse` / Physics. The respawned character is all Default, with owner nil, no active vault and Running.
- **Interruption — grapple fired mid-vault:** the vault hands over, every part is back in Default, and the vault log reads `handover`.
  - In this run the server rejected that grapple (`los`). It checks line of sight from its slightly delayed view of a fast-moving character. The client released cleanly.
  - Grapples fired from fast traversal may be rejected more often than from a run. Open item.
- **No replication defect found;** nothing was changed for it.
- **Not verified:** the second-client observer view of a vault or mantle. The owner chose to skip the second Server + 2 Clients session; the first two-client session covered the grapple only.

### Server authority: known limitation (vault and mantle are NOT exploit-resistant)
- Vault and mantle motion is **client-authoritative**:
  - the owning client moves its character (Roblox's default network ownership);
  - the server only receives an `mf_vault` report and checks the reported height against the class maximum (log only);
  - the general monitor **logs** speed, vertical-speed and displacement violations but **does not enforce** them (no rubber-banding, no kick).
- A modified client could therefore move the character in ways the prototype cannot stop, for example climbing higher than the class maximum or skipping the path.
- Production needs **server-side validation:**
  - a server re-check of the ledge geometry at the reported position;
  - expected path bounds;
  - enforcement (correction or rejection).
- This is deferred until after owner feedback.

## 16. Owner tuning after the first play-test (2026-12-02)
1. **Base movement nerfed so sprint matters.**
   - Walk: Light 17 → 13, Medium 15 → 12, Heavy 13 → 10.5. Sprint is unchanged at 36 / 33 / 29.
   - Sprint is now about 2.8× walk (was about 2.1×).
   - Walk is below the slide's minimum start speed (16), so **slides start only from a sprint.** Before, Light could slide from a walk.
   - Crouch-walk follows: 6.5 / 6 / 5.25.
   - Measured with real keys: walk 13.0 / 12.0 / 10.5, sprint 36.0 / 33.0 / 29.0.
2. **Left Ctrl is an alternate slide key** (C and gamepad B still work). Measured: Shift+W then Left Ctrl gave a slide entering at 52 from 36. No duplicated objects afterwards.
   - **Studio-only caution:** in Studio test windows, Ctrl+A and Ctrl+D are Studio's Select All and Duplicate shortcuts (seen in Core Round Step 1D). Sliding with Ctrl while strafing with A or D can duplicate the current selection in that test window.
   - This does not happen in the Roblox player. In Studio, C is the safe slide key.
3. **Grapple range 125 → 200 studs (36 → 57 m).**
   - MaxSeconds 2.2 → 4.0, so a full-length pull is not cut off.
   - The server range check follows the same setting.
   - Measured: 188-stud anchor on the tower, accepted by the server, 3.12 s pull, peak 62.1, released at the wall, no monitor violations.
   - The yard's reach rings now go to 200.
4. **Walk raised again after the second play-test** (owner: "the general walk is too slow"): Light 13 → **15**, Medium 12 → **14**, Heavy 10.5 → **12.5**.
   - Sprint is unchanged, so it is now about 2.4× walk (it was 2.1× originally).
   - Walk is still below the slide start speed (16), so slides still need a sprint.
   - Crouch-walk follows: 7.5 / 7 / 6.25.
   - Values confirmed in the synced config; not re-measured in Play, because the Play session was stopped before the walk run. The same ramp code measured exact walk speeds before.
5. **Run, sprint and slide matched to THE FINALS** (owner: maps will be of similar scale).
   - Source: official THE FINALS 12.00 patch notes (2026-10-20, reachthefinals.com/patchnotes/12-00), forward speeds:
     - Light: run 5.1 m/s, sprint 6.6 m/s;
     - Heavy: run 4.35 m/s, sprint 6.0 m/s.
   - **Medium has no official number** (not in 12.00, 12.4.0 or 12.5.0). It is an estimate between Light and Heavy: run 4.7 m/s, sprint 6.3 m/s.
   - Converted at 3.4896 studs/m. Measured with real keys:

     | Class | Run | Sprint |
     |---|---|---|
     | Light | 17.8 | 23.0 |
     | Medium | 16.4 | 22.0 |
     | Heavy | 15.2 | 20.9 |

   - Sprint is now about 1.3–1.4× run, as in THE FINALS.
   - **Slide:** THE FINALS publishes no slide numbers, so the Core Round slide was scaled by the sprint factor (0.64):
     - entry = sprint + 10;
     - max 37, friction 8.3, slope 48;
     - start only above 19.5, so running + C only crouches (measured: no slide from a run).
     - These values apply in the movement yard only (`CoreConfig.FoundationOverrides`); the Core Round yard keeps its own.
     - Measured entry: L 33.0 / M 32.0 / H 30.9; flat slide 2.5 s, 52–57 studs.
   - **Dev panel "Fast sprint"** now switches to the earlier WORLD.EXE pace (sprint 36 / 33 / 29) for comparison.
   - **Measured sprint-jump distance:** L 12.6 / M 11.7 / H 10.4 studs. The handoff gap table is updated.
   - **Not changed** (outside the request): wall-run speeds, Dash / Super Dash, grapple pull 62, climb, jump heights, vault / mantle.
     - Note: wall-run (target 38) and the grapple are now well above sprint speed.
   - **Map impact:** Blackwater Abbey v2 timings assumed 10.3 m/s. At THE FINALS pace (6.0–6.6 m/s), crossing it takes about 1.6× longer (about 45–65 s spawn to spawn).
6. **Camera and speed effects tuned instead of raw speed** (owner: FINALS-matched speeds felt slow; the speeds stay THE FINALS'). Movement yard only; the Core Round yard keeps its own values.
   - **Base FOV** 70 → 74. Roblox FieldOfView is vertical.
   - **Speed FOV** is now measured from the class *run* speed: +0.6° per stud/s above run, capped at +10°, eased.
     - Before, it was measured from the current speed cap, so sprinting added nothing.
     - Measured, Light: run 74.0°, sprint 77.1°, slide 84.3°.
   - **Speed streaks** start at 19 studs/s (was 40, never reached at FINALS speeds) and reach full strength at 34 (was 75). Opacity 0.55 → 0.4, because they now show during every sprint.
   - **Third-person camera** is closer: zoom 11 → 9. Measured 9.2 studs from the head on spawn and again after toggling first person.
     - Fixed along the way: the zoom setting never applied, because only the minimum was clamped and the default 12.5 zoom stayed in place.
   - **First person** keeps the same FOV and streak rules.

## 17. Grappling Hook v2 (2026-12-02)
The Light grapple was rebuilt per the owner directive and its input correction:
- tap to fire / tap to detach;
- a visible three-pronged hook that extends, grips and retracts;
- a cable-tension reel-in with swinging;
- momentum-keeping release;
- server validation against the recorded fire line, which also fixes the mid-vault rejection.

Full report, measurements and tunables: `docs/prototypes/GRAPPLE_V2.md`.

Current place SHA-256: `e0a68a52c9f69f142dd3997bebe708c818a6adc9e8f52c2d56127851f0b67e89` (backup 07).
