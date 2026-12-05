# Weapon Integration v1

Date: 2026-12-05. Branch `proto/weapon-integration-v1` (on `proto/movement-v3`, draft PR #28, 6089ac9).
Status: **integration and initial first-person presentation complete; STOPPED for owner + ChatGPT review.**

All tests below are **scripted** (Studio Play, one client, test hooks). They are objective checks, not a statement about
how anything feels. Owner play-testing has not happened yet: see `WEAPON_INTEGRATION_V1_OWNER_PLAYTEST.md`.

## 1. What changed

- The finished v2 weapons from Session 3 (`handoff_final_v2_2026-12-04`) are in the class combat prototype:
  **Kestrel** (Light, SMG), **Sextant** (Medium, AR), **Bastion** (Heavy, LMG).
- The native-part proxy is replaced by `FPWeaponView` (finished models + first-person arms). The proxy is kept as
  `CCViewModelProxy` and can be switched back for comparison (`CCViewModel.Tune.proxy = 1`).
- `CCViewModel` is now a facade with the same API as before (`Shot / Reset / Start / Muzzle / Coverage / State / Tune`),
  so `CCClient` and the gunplay lab are unchanged apart from one added dependency (reload progress) and two test hooks.
- **Not changed:** every server script, `ClassKit` (damage, fire rates, magazines, reload times, recoil numbers, class
  restrictions), `CoreConfig` (Movement v3 settings). `git diff 6089ac9 -- src/ServerScriptService ClassKit CoreConfig`
  is empty.

| File | Role |
|---|---|
| `src/ReplicatedStorage/.../WeaponModelData.luau` | Geometry facts generated from the handoff manifest (attachments, part centres, pivots) |
| `src/ReplicatedStorage/.../WeaponAssets.luau` | Asset ids (models, images) |
| `src/StarterPlayerScripts/.../FPWeaponView.luau` | First-person weapon + arms (new) |
| `src/StarterPlayerScripts/.../CCViewModel.luau` | Facade (new content) |
| `src/StarterPlayerScripts/.../CCViewModelProxy.luau` | Old proxy (renamed, gated) |
| `src/StarterPlayerScripts/.../CCClient.luau` | + `reload` dependency, + `VMSet` / `VMCoverage` test hooks |
| `tools/studio/coreround/wi_05 / wi_10 / wi_20 / wi_30` | Upload prep, data generator, assembly, test harness |

## 2. Import inventory

Uploads were made to the owner's account through Roblox Open Cloud from the owner's private cloud place, then inserted
by id into the local integration place. Log: `C:\WORLD.EXE-Art\CoreRound\WeapInt\evidence\upload_log.md`.

**Authorization and count.** The directive names a 55-asset allowance (34 meshes + 21 images). An Open Cloud model
upload also creates one Model container per weapon, so the real total is 58. The owner approved that in this session
in their own words ("Approve 58"). **Created so far: 57** = 3 model containers + 34 meshes + 20 images. **Remaining: 1**
(the Kestrel colour map, held: see section 8). No asset was uploaded twice. The textures embedded in the GLB files were
stripped before the model uploads so Roblox could not create duplicate images.

| Weapon | Model container | Meshes | Images |
|---|---|---|---|
| Kestrel | 134779103055519 | 12 | 6 of 7 |
| Sextant | 71939537253069 | 11 | 7 |
| Bastion | 136370902578796 | 11 | 7 |

Mesh ids:

- **Kestrel:** Barrel 130241602602499, Body 83358488609015, ChargingHandle 111622247863385, FrontSight 105131082891155,
  Handguard 140704179219221, Hardware 119767171080171, Mag 73449973963558, Rail 118912371372240,
  RailSeat 81359771686700, RearSight 99436167497509, Stock 112614665211344, Trigger 83269970147916
- **Sextant:** Barrel 105585715169264, Body 108549530133931, ChargingHandle 121631506674837, Handguard 136171000900802,
  Hardware 113481480731263, Mag 95306804618849, Rail 91810214609378, Sight 110106947807600, SightDot 111325356561842,
  Stock 79248644454943, Trigger 107040006629808
- **Bastion:** Barrel 93013689166523, Belt 131011299441559, Body 75856583299417, Box 128730413169859,
  BoxLid 131635202681773, CarryHandle 91443692836470, FeedTray 89807349233432, FrontSight 75473064774441,
  Hardware 72125727192944, RearSight 135627225066392, Trigger 120587272249943

Image ids (PBR set = Body / Mag or Box / Trigger; Parts set = everything else, no normal map by design):

| Weapon | Set | Colour | Normal | Roughness | Metalness |
|---|---|---|---|---|---|
| Kestrel | PBR | **held** | 86816478302987 | 98841082064595 | 127049016107308 |
| Kestrel | Parts | 138088258428512 | — | 135615477105914 | 109607069777553 |
| Sextant | PBR | 75128811633953 | 110560765428323 | 100551139982682 | 86985234869929 |
| Sextant | Parts | 86006885071112 | — | 132783063267512 | 116239807891678 |
| Bastion | PBR | 114790398867612 | 87378103449335 | 128178528512150 | 99160155888509 |
| Bastion | Parts | 136648883146381 | — | 120108162804681 | 140259795486247 |

Note: Roblox's text filter shows the nine Sextant asset display names as `####` in the inventory. Cosmetic; ids work.

## 3. Assembly and attachment verification

`wi_20_assemble_weapon.luau` rebuilds each weapon from the inserted parts and checks every part against the handoff.

| Weapon | Parts | Triangles | Size (W × H × L, studs) | Max position error | Max size error | Result |
|---|---|---|---|---|---|---|
| Kestrel | 12 | 11,712 | 0.224 × 0.818 × 2.007 | 0.0001 | 0.0001 | **PASSED** |
| Sextant | 11 | 11,685 | 0.228 × 1.013 × 3.071 | 0.0002 | 0.0010 | **PASSED** |
| Bastion | 11 | 15,404 | 0.557 × 1.071 × 3.629 | 0.0003 | 0.0001 | **PASSED** |

- **Orientation finding:** the Roblox importer already turns the glTF 180° about Y. The inserted parts share the weapon
  frame directly (+X right, +Y up, −Z muzzle, origin GripR), scale 1. The handoff's "turn the pivot 180°" step must
  **not** be applied.
- The importer drops the empty nodes, so the ten attachments per weapon are created from the handoff's coordinates
  (`WeaponModelData`), not estimated from mesh bounds.
- Moving parts are separate and jointed at the handoff pivots: Trigger, Mag, ChargingHandle (Kestrel, Sextant); Trigger,
  Box, BoxLid, Belt (Bastion). Static parts are welded.
- DoubleSided, Precise render fidelity and Box collision fidelity are set per the manifest. All parts are non-colliding,
  not queried, not touched, cast no shadow.
- Assembled models: `ReplicatedStorage.WeaponModels`. Untouched inserted originals: `ServerStorage.WeaponImports`.

## 4. First-person presentation

- **ADS:** the `AimSight` attachment is placed on the view axis at the handoff's eye distance (Kestrel 0.78, Sextant
  1.10, Bastion 0.80 studs), sight line level.
- **Hip:** a per-weapon offset from the ADS position, lower right with a small inward yaw and cant.
- **Recoil:** the same spring model and the same `ClassKit` `recoil.model` numbers as the proxy. It turns the weapon
  about the grip at the hip and about the sight when aiming, so the sight stays on the aim point.
- **Movement layers** read only `MoveEvents`: sprint pose, slide cant, air offset, landing dip, walk bob, look sway
  (heavier weapons trail more). Nothing here moves the character or the camera.
- **Muzzle effects** use the real `Muzzle` attachment through the existing `VM.Muzzle()` path.
- **Part motion:** trigger pull; magazine (or box + lid) drops and returns during the server's reload window; the
  Bastion belt rattles inside the handoff envelope (+0.006 Y, ±0.004 Z) and is hidden while the box is off.
- **View-model lens (new, needs your eye):** the world camera is 74° vertical. At that angle a true-size weapon looks
  small and steeply foreshortened. The first-person copy is therefore widened and heightened ×1.35 while its length and
  eye distance stay true, which gives the picture a separate ~58° weapon camera would. `FPWeaponView.Lens`; 1 = true
  size. First person only.
- **Sextant reticle:** the supplied 0.024-stud dot covered a head at 25 studs once bloomed. The first-person copy draws
  it at 0.009 studs (centre unchanged). `FPWeaponView.DotSize`.

### Arms foundation

- The local character's own R15 arm parts are **cloned** (no new assets), local only, non-colliding, not queried.
- Two-bone solve from a camera-space shoulder to the right hand at `GripR` and the left hand at `GripL`; during a reload
  the left hand follows the magazine / box.
- Separate from third person and from all server logic. Every pose number sits in `FPWeaponView.Pose` / `.Arm` so an
  animator can replace it later.
- The test avatar is the blocky default rig (arms about 1 stud thick, far too big next to a 0.22-stud-wide weapon), so
  the clones are resized to human proportions at the project scale.

## 5. Scripted verification (one client, Studio)

| Check | Kestrel (Light) | Sextant (Medium) | Bastion (Heavy) |
|---|---|---|---|
| Weapon for the class (server attribute) | smg **PASSED** | ar **PASSED** | lmg **PASSED** |
| Shown standing / walking | **PASSED** (17.8 studs/s) | **PASSED** (16.4) | **PASSED** (15.2) |
| Sprint pose reached | **PASSED** (23.0) | **PASSED** (22.0) | **PASSED** (20.9) |
| Sprint jump: apex / air time, weapon shown | 4.06 / 0.80 s **PASSED** | 4.06 / 0.80 s **PASSED** | 4.06 / 0.80 s **PASSED** |
| Slide pose reached | **PASSED** | **PASSED** | **PASSED** |
| Slide-jump keeps speed (before → in air) | 22.5 → 22.3 **PASSED** | 21.1 → 20.9 **PASSED** | 19.8 → 19.6 **PASSED** |
| Hip fire at a 25-stud dummy: shots / server damage | 8 / 157 **PASSED** | 7 / 175 **PASSED** | 8 / 144 **PASSED** |
| ADS fire: shots / server damage | 8 / 150 **PASSED** | 7 / 175 **PASSED** | 8 / 160 **PASSED** |
| ADS sight on the aim point at rest | 0 px **PASSED** | 0 px **PASSED** | 0 px **PASSED** |
| Largest sight drift while firing in ADS | 1.3 px | 1.8 px | 9.3 px (LMG sway, by design) |
| Sustained fire, server ammo | 32 → 1 in 2.0 s **PASSED** | 20 → 1 **PASSED** | 54 → 23 in 3 s **PASSED** |
| Reload: time / ammo restored | 1.40 s / 32 **PASSED** | 1.37 s / 20 **PASSED** | 3.26 s / 70 **PASSED** |
| Reload motion (mag or box drops, belt hidden) | **PASSED** | **PASSED** | **PASSED** |
| Class switching Light → Medium → Heavy → Light | **PASSED** | **PASSED** | **PASSED** |

- Jump apex and air time match Movement v3 (4.1 studs / 0.82 s): movement is unchanged.
- Damage is written by the server only. Shot counts are the server's ammo attribute. Per-shot values match `ClassKit`
  (18 / 25 / 20 body, head multipliers on some SMG shots; the Bastion hip burst lost part of one shot to the hip cone).
- First-person parts: 0 of 31 collide, are queried, are touched or cast shadows. A ray through the weapon does not hit
  it. The server holds no first-person instance.
- Wall-run, wall-jump, dash, grapple, Jump Pad, Shockwave and Rampage with the weapon up: **NOT TESTED**.
- Two clients: **NOT TESTED** (needs explicit owner approval).
- Feel, readability in a fight, comfort of the poses: **NOT TESTED** (owner play-test).

Observation, not caused by this work: with the trigger held to empty, the server keeps 1 round (client fired 32, server
counted 31 for the SMG; same for the AR). The firing code is untouched; noted for the gunplay pass.

## 6. Performance (Studio, desktop, 1264 × 624 viewport, firing lane)

Proxy and finished model switched back and forth twice per class, 2.5 s samples.

| Class | Triangles proxy → finished | Draw calls proxy → finished | Frame time proxy → finished | Screen covered (hip) |
|---|---|---|---|---|
| Light / Kestrel | 2,160 → 14,600 (+12,450) | 25 → 41 (+16) | 16.68 → 16.67 ms | 0.9 % → 15.2 % |
| Medium / Sextant | 2,180 → 14,490 (+12,310) | 23 → 38 (+15) | 16.66 → 16.66 ms | 1.2 % → 12.2 % |
| Heavy / Bastion | 2,130 → 18,270 (+16,140) | 23 → 38 (+15) | 16.67 → 16.67 ms | 2.1 % → 20.6 % |

- Frame time is **capped at 60 fps in both modes**, so this shows only that the weapon does not drop the test machine
  below 60. It is not a measure of headroom. p95 19.0 ms in both modes.
- Memory: Roblox's mesh and texture memory tags did not move between modes (2.98 MB / 36.99 MB); total client memory
  varied by ±1 MB, inside noise. **LIMITED**: the tags do not isolate the weapon.
- Screen coverage is measured from part bounding boxes (an upper bound) and includes the arms.
- **Low-end and mobile: NOT TESTED.** No claim is made.
- **Third person:** nothing is drawn in other players' hands (same as before this work). The first-person models are
  not suitable: 11–15k triangles and 15 draw calls each per visible player. A separate low-detail version is needed; the
  handoff has none. Recommendation only, not built.

## 7. Evidence

`C:\WORLD.EXE-Art\CoreRound\WeapInt\evidence\`

| File | Content |
|---|---|
| `WI_01_three_weapons_right_side_studio.jpg` | Three assembled weapons in Studio |
| `WI_02_kestrel_hip.jpg`, `WI_03_kestrel_ads.jpg` | Kestrel first person |
| `WI_04_sextant_hip.jpg`, `WI_05_sextant_ads.jpg` | Sextant first person |
| `WI_06_bastion_hip.jpg`, `WI_07_bastion_ads.jpg` | Bastion first person |
| `WI_VIDEO_01_light_kestrel_scripted.mp4` | Scripted: hip burst, ADS burst, reload, walk, sprint, jump, slide, slide-jump |
| `WI_VIDEO_02_medium_sextant_scripted.mp4` | Same for Medium |
| `WI_VIDEO_03_heavy_bastion_scripted.mp4` | Same for Heavy |
| `upload_log.md` | Every upload with its id and moderation result |

The recordings are **scripted input**. The capture tool dropped frames (about 10 encoded frames per second); the game
ran at 60. The frames were not reviewed one by one (no video tool on this machine).

## 8. Known limitations and open items

1. **Kestrel colour map not uploaded.** The texture has a blurred logo-like mark baked in
   (`previews/kestrel/check_baked_mark.png` in the handoff). Held for the owner: upload as is, or have Session 3 paint
   it out first. Until then the Kestrel receiver, magazine and trigger render grey.
2. **Arms are a foundation, not a finished look.** Blocky, fingerless hands that enclose the grip; the right arm is
   mostly out of frame at the hip; the elbow line is a solve, not an animation. No inspect, equip or weapon-swap motion.
3. **Reload is a placeholder motion** (weapon dips and tilts, magazine or box drops and returns, left hand follows).
   Charging handles do not move.
4. **Bastion:** ADS covers about 31 % of the screen (bounding-box upper bound) and the carry handle sits just right of
   the rear sight. The belt is a static mesh that only rattles. Both are handoff limitations.
5. **Sextant:** the holo window is small at the recommended 1.10-stud eye distance. The charging handle has the
   handoff's 0.002-stud overlap; it does not move here.
6. **Kestrel / Bastion iron sights:** correct alignment, but thin at this resolution.
7. **View-model lens ×1.35** is a judgement call made from screenshots. It needs the owner's eye.
8. Parts-set meshes have no normal map (handoff design).
9. A stale-Humanoid bug exists in the old `MoveFoundationClientTest` "Jump" hook after a class change (test hook only;
   the harness works around it). Not fixed here: out of scope.
10. Studio pauses rendering when its window is fully covered by another window. With several sessions sharing one
    screen, each must bring its own Studio to the front before captures.

## 9. Checkpoint

| Item | Value |
|---|---|
| Place | `C:\WORLD.EXE-Art\CoreRound\WeapInt\place\WorldEXE_CoreRound_WeapInt_v1.rbxlx` |
| SHA-256 | `46929b38c50be6437a7606c69cada11953ed09126cfc83bdc8aa9b505f618cb5` |
| Script parity | 51 / 51 files match the repository, no extra scripts |
| HttpEnabled | false |
| Rollback backup | `WeapInt\backup\WeapInt_01_three_weapons_fp_view_2026-12-05.rbxlx` (same hash) |
| Start-state backup | `WeapInt\backup\WeapInt_00_start_from_MoveV3_51e81c99_2026-12-04.rbxlx` (51e81c99…, verified) |
| Protected files | 9 / 9 unchanged |
| Test harness in the place | none |

To roll back the look only: set `CCViewModel.Tune.proxy = 1` (old proxy). To roll back everything: open the
`WeapInt_00` backup or the Movement v3 place.

## 10. Next (not started, needs owner approval)

First-person animation, then gunplay, recoil and ability refinement, per the owner's stated order. Third-person weapon
models and low-end testing are separate decisions.
