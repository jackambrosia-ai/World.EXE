# First-Person Animation Foundation v1 — checkpoint A report

Date: 2026-12-05 · Branch `proto/fp-animation-v1` (on `proto/weapon-integration-v1`, PR #29, `01634b8`) · Status: **STOPPED
for owner and ChatGPT review.** No gunplay tuning, balancing, gadget production or multiplayer work was done.

Labels: PASSED / FAILED / LIMITED / NOT TESTED. All input in this report was **scripted**; nothing here says how the
game feels. That is for the owner play-test (section 11).

## 1. What this is

A reusable first-person animation system for the three finished weapons, with new articulated arms and hands, a clip
and state system, and presentation hooks for every ability and gadget. Movement v3, weapon balance, hit detection,
damage and ammo are untouched: the system only reads `MoveEvents`, the ADS weight and the server's reload progress.

| Item | Value |
|---|---|
| Start point | Weapon Integration v1, place `46929b38…8cb5` (verified before work, kept unchanged) |
| Animation place | `C:\WORLD.EXE-Art\CoreRound\FPAnim\place\WorldEXE_CoreRound_FPAnim_v1.rbxlx` |
| Place SHA-256 | `54f08253dece3abd218d5406b001e9ba3af15c4466176ed76445326522b07eee` (current: Kestrel colour map + cosmetic slots, section 15). Earlier saves: `56baf65e…e345` (Kestrel map), `5190d062…6ede` (first checkpoint) |
| Script parity | 54 / 54 files match the branch; no extra scripts; `HttpEnabled` false; test helpers removed |
| Backups | `FPAnim\backup\FPAnim_00_start_from_WeapInt_46929b38_2026-12-05.rbxlx` (rollback), `FPAnim_01_checkpointA_5190d062_2026-12-05.rbxlx`, `FPAnim_02_checkpointA_kestrel58_56baf65e_2026-12-05.rbxlx`, `FPAnim_03_checkpointA_cosmetic_slots_54f08253_2026-12-05.rbxlx` (current) |
| Protected files | 9 / 10 unchanged (the tenth is the known v37 assembly line, as in every earlier checkpoint) |
| New permanent uploads | **1: the corrected Kestrel colour map, weapon asset 58 of 58** (section 6). Nothing else. |

## 2. Architecture

Four client modules, one direction of dependency. Nothing in them creates Instances per frame.

| Module | Role |
|---|---|
| `FPAnimConfig` | **Data only.** Hand skeleton and finger poses, sockets, per-weapon configuration, keyframe clips, interruption rules, composition presets, class arm styles. A new weapon, gadget or ability is a new entry here — there are no per-weapon scripts. |
| `FPAnimator` | **Logic only.** State machine and clip sampler. No Instances, no camera, no movement. |
| `FPRig` | The arms: about 100 native parts per class style, built once, moved with one `BulkMoveTo` per frame. Also the local gadget proxy props (built on first use). |
| `FPWeaponView` | Draws the result: base pose → locomotion → clips → recoil → weapon joints → hand sockets → two-bone arm solve. Same public API as Integration v1 plus `Preset`, `Present`, `Cost`. |

Small patches: `CCViewModel` (pass-through), `CCClient` (calls `Present` when an ability or gadget is used; key **B**
cycles composition presets), `FPHand` (the grapple hand follows the new left hand while the grapple clip plays).

**State model** (three independent axes, all reported by the `VMState` test hook):

- locomotion: idle · walk · sprint · crouch · slide · air — from `MoveEvents` only
- aim: hip · ADS — from the existing ADS weight
- action: none · equip · unequip · gadget · ability — one at a time
- reload is a separate layer driven by the **server's** reload progress, so it can never finish early or late

**Layers, bottom to top:** base hip/ADS pose → procedural locomotion (bob, look sway, turn lag, sprint/slide/crouch
poses, jump/fall/land) → reload clip → action clip → recoil springs.

**Interruption rules** (in `FPAnimConfig.Rules` and `FireCancels`): every clip is additive and starts and ends at zero.
A replaced clip fades out (0.12 s; 0.06 s when firing takes over) while the new one fades in (0.09 s), so an
interruption at any time cannot snap. Firing cancels gadget clips after 0.15 s; a gadget or ability mutes the reload
layer without stopping the server reload; held clips (Rampage charge, grapple) wait on a named condition with an 8 s
watchdog so they cannot stick.

**Reset:** death, respawn, class change, weapon change, third person, missing kit and camera replacement all go through
one hard reset (nothing fades, nothing is left), followed by the equip clip when the weapon returns.

**Separation:** cosmetic only. Authoritative geometry, hit detection, damage, ammo and cooldowns are not read from or
written by any of these modules. Reduced motion (existing setting) scales bob, sway and recoil presentation to 35 %.

## 3. Rig and hands

**Existing assets evaluated**

| Asset | Finding |
|---|---|
| Integration v1 placeholder arms (two blocks per arm) | Replaced. No wrist, fingers or grip. |
| Neto character base (purchased) | Good proportions and an R15 skeleton, but using its arms in first person needs a new skinned arm mesh uploaded. Not authorized, so not used. Proportions were used as the reference for the new hand. |
| `FPHand` grapple hand | Kept for the rope and hook; now driven by the new left hand during the grapple clip. |
| Roblox animation assets (`Animation`, `KeyframeSequence`) | Not used. They need permanent uploads and cannot be driven by server reload progress or blended per frame with procedural layers. Clips are plain data sampled at run time. |

**What was built (no uploads):** a palm, four fingers and a thumb with three bones each and rounded joints, a tapered
forearm, elbow, upper arm and cuff, per class style (Light slim / Medium standard / Heavy larger with a forearm plate).
Finger poses are data (`grip`, `trigger`, `support`, `mag`, `hook`, `hold`, `press`, `open`, …) and blend between
keys. Each weapon has its own right-hand grip, support hand, magazine hand and charging-hand anchors, so the hands
stay on the weapon through recoil, reload and ADS. Hands are solved at true scale in the weapon's frame and passed
through the same lens as the weapon, so they stay attached at every preset.

**Appearance is not tied to an outfit or a class** (owner addendum, section 15): the rig is a body plus independent
glove, sleeve and arm-accessory slots.

**Limitations (honest):** the arms are built from primitive parts. They read as gloved, armoured hands, not as
production art: joints are visible spheres, there is no skin deformation, and they cost many triangles (section 9). A
skinned mesh would look better and cost less; that needs new permanent assets (section 13).

## 4. Weapon configurations

| Weapon | Handling | Reload | Notes |
|---|---|---|---|
| **Kestrel** (Light) | Lightest bob and lag, fastest equip (0.34 s) and settle | Fast magazine swap with a wrist roll and a short charging pull (0.09 studs) | Iron sights centre on the aim point in ADS (0.0, −0.4 px). Corrected colour map applied to receiver, magazine and trigger (section 6). |
| **Sextant** (Medium) | Balanced; steadiest ADS | Deliberate magazine swap, charging-handle pull 0.11 studs | Holo window clear in ADS (0.0, +0.2 px). Session 3 ran its clipping gate on these exact handle poses: stock clear; the only contact is 0.002 studs under the top rail at every travel (not visible). No asset change needed. |
| **Bastion** (Heavy) | Heaviest lag and inertia, slowest equip (0.62 s) | Distinct: weapon rolls out, box swap, cover slap; 3.2 s, server-timed | ADS eye distance raised from 0.8 to 1.0, which cuts centre-screen cover from 90 % to about 75–80 % of the central box without any geometry change. Further relief would need a geometry request to Session 3; **not requested**. |

**Bastion belt:** real feed motion was evaluated and is not practical with the single belt mesh inside the handoff's
tested envelope; the belt keeps the clamped cosmetic sway and is hidden during the box swap. A segmented belt would be
a new asset (section 13). No weapon was reconstructed.

## 5. Viewmodel composition (the ×1.35 lens)

The ×1.35 lens from Integration v1 is no longer fixed. Three presets, switchable in game with **B**:

| Preset | Lens | Meaning |
|---|---|---|
| A | 1.00 | True proportions, no distortion |
| **B (default)** | 1.15 | Mild; proposed |
| C | 1.35 | Integration v1 look |

Screen cover, measured from part bounding boxes (an upper bound; includes arms). "Centre" is the share of a central
box that is covered.

| Weapon | A hip / centre | B hip / centre | C hip / centre | A ADS | B ADS | C ADS |
|---|---|---|---|---|---|---|
| Kestrel | 15.4 % / 0 | 14.1 % / 0 | 17.4 % / 0 | 11.5 % | 11.9 % | 12.3 % |
| Sextant | 10.5 % / 0 | 10.8 % / 0 | 13.3 % / 0 | 12.2 % | 11.7 % | 13.0 % |
| Bastion | 18.5 % / 10 % | 18.8 % / 10 % | 22.1 % / 10 % | 28.9 % | 29.7 % | 30.1 % |

B is the default only so there is something to look at; **the choice is the owner's.** Stills for all nine hip views
are in the evidence folder. Authoritative geometry and hit detection are identical in all three.

## 6. Kestrel colour map (asset 58 of 58) — **DONE** (added after the first checkpoint save)

- Session 3's corrected file: `kestrel_colour_1024.png`, SHA-256 `e512bb43…f8e7`, 1024², verified against their
  delivery note and reviewed locally before upload.
- Uploaded once on 2026-12-05 after the owner enabled the asset permissions; private image on the owner's account,
  moderation **Approved**. Weapon assets are now **58 of 58**; no further weapon uploads are authorized.
- `WeaponAssets.Kestrel.PBR.ColorMap` set; the assembled `WeaponModels.Kestrel` updated in place on the three parts
  that use the main texture set (**Body, Magazine, Trigger**; the other nine parts use the small parts set and were
  already textured). The import container is no longer in the place, so the assembly script was not re-run; the same
  three properties it would set were set directly.
- Verified in Play: the first-person copy carries the new map on all three parts and renders textured
  (`stillsFP_19_Kestrel_colour_map_applied_reload_left_side.jpg`). Place re-saved, 54 / 54 parity.
- **The stills FP_13–FP_18 and the nine clips were recorded before the upload and show the old grey receiver.** They
  were not re-recorded.
- Earlier attempts were refused by Studio (folder not approved, then asset permission not granted); neither block was
  worked around. The permission only took effect in a Studio window the owner had saved to Roblox as a private place
  named "FPAnim"; the upload call was made through that window. That cloud place is the owner's and was not edited or
  saved by me; the checkpoint remains the local file.
- Still open: Session 3 reports the mark is also embossed in the **normal map already uploaded**, so a faint relief can
  remain at close range under raking light. Their corrected normal map would be a 59th asset; listed in section 13.

## 7. Ability and gadget presentation

Every ability and gadget now has a first-person presentation through one call, `VM.Present(kind, id)`; ids map to
clips in `FPAnimConfig.Present`. Props are temporary local proxies made of native parts.

| Class | Item | Clip | Proxy |
|---|---|---|---|
| Light | Grappling Hook | throw, hold while attached, release | existing rope / hook hand |
| Light | Stun Gun | draw, aim, fire, stow | stun gun proxy |
| Light | Remote Detonators | toss charge / press detonator | charge and detonator proxies |
| Medium | Shockwave | palm push | none (existing effect) |
| Medium | Jump Pad | toss | pad proxy |
| Medium | Tracking Grenade | overarm throw | grenade proxy |
| Heavy | Rampage | brace and hold while charging, slam | none (existing effect) |
| Heavy | Explosive Mine | place | mine proxy |
| Heavy | RPG | shoulder, fire, stow | tube proxy |

All return to the weapon with the hands back on their sockets. **Known limitation:** the server applies gadgets and
the RPG instantly, so the effect happens at the start of the clip rather than at its release point. Aligning them is a
gameplay timing change and was left alone.

## 8. Regression (single client, scripted input, after the final code sync)

| Check | Result |
|---|---|
| Equip on spawn, all three classes | PASSED |
| Hip fire: ammo falls on the server (Light 32→24, Medium 20→11, Heavy 70→58) | PASSED |
| ADS sight alignment at rest: Kestrel (0.0, −0.4) px, Sextant (0.0, +0.2), Bastion (0.0, +0.4) | PASSED |
| Sustained fire (Heavy 2.5 s, 25 rounds; sight stays within 9 px of centre) | PASSED |
| Server-authoritative damage: lane dummy health (written only by the server) falls when hit | PASSED |
| Reload completes to full (32 / 20 / 70) at the server's time | PASSED |
| Fire during reload does not fire (Heavy: ammo unchanged) | PASSED |
| Reload interrupted by a gadget: gadget clip plays, reload still completes | PASSED |
| Gadget clip cancelled by firing (ends as "cancel", weapon ready) | PASSED |
| Walk, sprint, jump, land, crouch, slide, slide-jump states and poses | PASSED |
| Grappling Hook: clip holds while attached, releases cleanly | PASSED |
| Shockwave, Jump Pad toss, Tracking Grenade, Mine, RPG, Rampage charge then slam | PASSED |
| Weapon ↔ gadget ↔ weapon (fire straight after each) | PASSED |
| Class switch during a reload | PASSED (new weapon, no reload state carried over) |
| Death during gadget + ADS, then respawn | PASSED (everything hidden, nothing left in the camera) |
| Camera replaced at run time | PASSED (rebuilt on the new camera, equip plays, old camera left clean) |
| First person ↔ third person | PASSED (nothing drawn in 3P; equip on return) |
| View model never collides, is never hit by queries or touch (116 parts checked) | PASSED |
| Reduced motion | LIMITED (factor applied in code and toggles; not separately measured in this final pass) |
| Dash, wall-run with the weapon up | NOT TESTED in this pass (the view reads only `MoveEvents`; no code path specific to them) |
| Using a placed Jump Pad with the weapon up | NOT TESTED in this pass (pad use measured separately for the envelope note) |
| Console errors during all of the above | none |
| **Multiplayer (two or more clients)** | **NOT TESTED** — needs the owner; not requested |

Observation carried over, recorded only: the one-round ammo difference at empty from Integration v1 is unchanged.

## 9. Performance (Studio, desktop, 1274 × 635, firing lane, preset B)

"Weapon only" hides the new arms, which is the nearest equivalent to Integration v1 without its placeholder blocks.

| Class | Scene triangles: weapon only → with arms | Draw calls | View script per frame: weapon only → arms idle → sprint + fire | Frame time |
|---|---|---|---|---|
| Light | 13,700 → 30,300 | 37 → 37 | 0.09 → 0.34 → 0.34 ms | 16.7 ms (capped) |
| Medium | 13,800 → 26,000 | 36 → 38 | 0.12 → 0.41 → 0.49 ms | 16.7 ms (capped) |
| Heavy | 17,500 → 38,200 | 34 → 39 | 0.09 → 0.36 → 0.35 ms | 16.7 ms (capped) |

- **The arms are expensive in triangles:** +12,000 to +21,000, because rounded primitive parts are dense. Draw calls
  barely move (they batch). A skinned mesh pair would be roughly 3,000–4,000 triangles.
- Script cost is about +0.25 to +0.4 ms per frame (hand and arm solve, ~100 part transforms in one bulk call).
- Frame time is capped at 60 fps in every case, p95 19–20 ms; this shows no drop on the test machine, not headroom.
- Lowest Studio graphics level: same triangle delta (primitives have no LOD at this distance), still 60 fps.
- Memory: mesh tag unchanged (3.04 MB); total moved by less than 0.02 MB. LIMITED: the tags do not isolate the rig.
- **Low frame rate (emulated by burning CPU each frame):** at about 30 and 20 fps the system stays stable and returns
  to rest; the recoil presentation reads weaker (sampled peak kick roughly halves at 30 fps). LIMITED: emulation, and
  peaks are sampled per frame. Recoil presentation is not yet frame-rate independent — a known item for the gunplay
  pass, not changed here.
- **No Instances are created per frame.** Rig and props are built once.
- **Mobile and low-end hardware: NOT TESTED.** No claim is made.

## 10. Evidence

Folder `C:\WORLD.EXE-Art\CoreRound\FPAnim\evidence\`.

**Before:** Integration v1 stills `C:\WORLD.EXE-Art\CoreRound\WeapInt\evidence\WI_02…WI_07` (hip and ADS per weapon).

**After (stills, `stills\`):** `FP_01–03` Bastion presets A/B/C hip, `FP_04` ADS, `FP_05` reload, `FP_06` RPG proxy;
`FP_07–09` Sextant A/B/C, `FP_10` ADS, `FP_11` reload, `FP_12` tracking grenade; `FP_13–15` Kestrel A/B/C, `FP_16` ADS,
`FP_17` reload, `FP_18` stun gun; `FP_19` Kestrel with the corrected colour map; `FP_20` cosmetic slots mixed (Heavy
body, fingerless gloves, short sleeve, no plate); `FP_21` Neto-proportioned body variant on the Sextant.

**Footage (scripted input, uninterrupted, HUD on, panels hidden):**

| File | Content | Length | Encoded |
|---|---|---|---|
| `FP_VIDEO_01_light_kestrel_idle_fire_ads_reload.mp4` | idle, look sweep, hip fire, ADS, sustained fire, reload | 12.1 s | 121 frames, 10.0 fps |
| `FP_VIDEO_02_light_kestrel_movement.mp4` | walk, sprint, jump, land, slide, slide-jump, crouch | 10.0 s | 10.1 fps |
| `FP_VIDEO_03_light_gadgets_grapple.mp4` | stun gun, detonator charge, grapple, detonate, fire | 10.9 s | 10.0 fps |
| `FP_VIDEO_04_medium_sextant_idle_fire_ads_reload.mp4` | as 01 | 12.1 s | 9.9 fps |
| `FP_VIDEO_05_medium_sextant_movement.mp4` | as 02 | 10.0 s | 10.0 fps |
| `FP_VIDEO_06_medium_shockwave_gadgets.mp4` | shockwave, tracking grenade, jump pad, fire | 9.0 s | 10.2 fps |
| `FP_VIDEO_07_heavy_bastion_idle_fire_ads_reload.mp4` | as 01 | 14.0 s | 10.0 fps |
| `FP_VIDEO_08_heavy_bastion_movement.mp4` | as 02 | 10.6 s | 9.9 fps |
| `FP_VIDEO_09_heavy_gadgets_rampage.mp4` | mine, RPG, Rampage charge and slam, fire | 9.7 s | 10.0 fps |

**The 60 fps target was not met: LIMITED.** The game ran at 60 fps during capture (measured 59.8), but Studio's
capture tool encodes about 10 frames per second and drops the rest (44–69 dropped frames per clip, 1264 × 624). The
machine has no other recorder or video tool installed. The clips show poses, order and transitions; they **cannot**
show smoothness or timing. Real 60 fps footage needs either the owner's own recording or approval to install a
recorder (section 13). I have not reviewed the clips frame by frame for the same reason; the states in them were
checked through the test hooks while they were recorded.

## 11. Owner play-test guide (about 10 minutes, solo)

Open the animation place, press Play, pick a class on the dev panel (F4), preset K.

1. **Stand still and look around** quickly and slowly. Does the weapon lag and settle in a way you like? Do the hands
   look attached?
2. **Press B** to cycle composition A → B → C at hip and in ADS, for each weapon. Which one do you want? Is the Bastion
   too big in ADS in all of them?
3. **Fire** short bursts and a full magazine, hip and ADS. Do the hands stay on the weapon?
4. **Reload** each weapon. Is each one distinct and readable? Start a reload and throw a gadget, or switch class.
5. **Move:** walk, sprint, jump, land, crouch, slide, slide-jump. Anything that pops or feels detached?
6. **Use every ability and gadget** (Q, E, F). Does the hand leave and return cleanly? Fire immediately afterwards.
7. **Hands:** are the primitive hands acceptable as a foundation until a mesh pair is approved, or should that be the
   next request?
8. Turn on **Reduced FX** and repeat step 1 and 3.

Anything that feels wrong is useful even without a cause.

## 12. Known limitations

- Arms are primitive parts: visible joints, no deformation, high triangle count.
- Gadget and RPG effects happen at the start of their clips (server applies them instantly).
- Recoil presentation weakens at low frame rates.
- Bastion still covers much of the centre in ADS; belt has no real feed motion.
- Kestrel stills FP_13–18 and all clips pre-date the colour map and show a grey receiver; a faint embossed mark may remain (normal map).
- Footage is about 10 fps.
- Third person shows no weapon or arms (unchanged from Integration v1).
- Multiplayer, mobile, low-end: not tested.

## 13. Itemized request for new permanent assets and tools — **nothing here is authorized; proposals only**

| # | Item | Permanent ids | Why |
|---|---|---|---|
| 1 | ~~Kestrel corrected colour map~~ | done (58 of 58) | — |
| 2 | Kestrel corrected normal map (Session 3 holds it) | 1 new (a 59th) or replace the existing one | Removes the faint embossed mark |
| 3 | Skinned first-person arm pair (one mesh, mirrored) with colour, normal and roughness maps | 4 | Production-quality hands; about −10,000 to −17,000 triangles versus the primitive rig |
| 4 | Segmented Bastion belt (Session 3 to model) | 1–2 | Real feed motion |
| 5 | Gadget models to replace the seven proxies | 7+ (later, with the gadget production phase) | Not needed for this foundation |
| 6 | A screen recorder or video tool on the machine (no asset ids) | 0 | Real 60 fps review footage |

Animation uploads are **not** requested: the clip system needs none.

## 14. Reproduce

`node tools/studio/coreround/cr_serve.js`, then in Studio (Edit) run `cr_10_sync_code.luau` with HTTP enabled for the
call only; inject `wi_30_test_harness.luau` as `ReplicatedStorage.WI_TestHarness` and `fp_10_debug.luau` as
`ReplicatedStorage.FP_Dbg`; Play; `local D = require(game.ReplicatedStorage.FP_Dbg); D.Setup("Light")`. `D.DemoA/B/C`
are the recorded sequences; `D.Clip` and `D.Reload` freeze a clip at a time for stills. Remove both helpers before
saving and verify with `node tools/studio/coreround/cr_40_verify_saved.js <place>`.

## 15. Character Art Direction and Modular Customization addendum (owner, 2026-12-05)

Owner text: `C:\WORLD.EXE-Art\Coordination\ADDENDUM_CHARACTER_ART_2026-12-05.md`. Split agreed with Session 3: they
evaluated the Neto asset, licence and outfit; this session covers the first-person rig, animation architecture and
this consolidated section. Their full findings: `C:\WORLD.EXE-Art\Characters\Neto_Eval_2026-12-05\NETO_ASSET_EVALUATION.md`
(with measurements, part-coloured renders and weapon grip sections). **No production cosmetics, no uploads, no ForgeGUI
credits, no inventory, persistence or monetization.** Everything below is evaluation, a small architecture change
inside the authorized milestone, and a recommendation.

### 15.1 Neto as the visual benchmark (Session 3's evaluation, summarised)

| Aspect | Finding |
|---|---|
| Proportions | 1.61 m with hair, about 6.2 heads; legs 57 % of height; narrow shoulders and hips; slim torso. Stylised, youthful, elongated. Not blocky. |
| Face | Painted sprite planes (eyes, pupils, brows, mouth) with alternates in the source — a cheap, readable expression system worth keeping as an idea. |
| Geometry, silhouette | About 350 triangles. Identity comes from silhouette: ear spikes and fringe, cropped off-shoulder top, bell sleeves, flared trousers. |
| Hands and feet | **No hand mesh at all**; simple wedge shoes under the flares. Nothing usable for first person, gloves or footwear. |
| Materials | One 256 px hand-painted atlas, nearest-filtered, no PBR. |
| Balance | Firmly stylised low-poly with pixel-art texture. |

**Licence (re-read from `LICENSE.txt` by both sessions):** all rights reserved; personal and commercial use allowed
with credit; redistribution, resale, sublicensing or claiming authorship of the asset "or minorly modified versions" is
prohibited; a substantially different original work belongs to its maker. Reading (not legal advice): Neto may appear
in the game with credit, but cutting her mesh into separately obtainable cosmetic pieces, or uploading those pieces as
assets, is too close to redistributing minorly modified versions. The README also says the design is inspired by a
third-party character. **Recommendation: Neto is the benchmark; every base body and cosmetic piece is an original
equivalent** — which the addendum already allows for.

**Owner decision needed — art-direction conflict.** The 4 Dec direction is optimised realism and the weapons are
realistic PBR models of 12–15k triangles; Neto is 350 triangles with pixel textures. Suggested reading: take her
*proportions, silhouette-first costume design, graphic face and fashion identity*; do not take her triangle budget,
pixel textures or missing hands. Build characters at a fidelity that sits beside the weapons (order of 8–15k
triangles, PBR), stylised rather than photoreal.

### 15.2 First-person rig against Neto's proportions (measured)

Scale 3.4896 studs per metre. Neto figures from bone positions in her bind pose.

| Measure | Neto | This rig (Medium) | Note |
|---|---|---|---|
| Upper arm | 0.18 m (0.64 studs) | 0.30 m (1.05 studs) | Hers is very short; only the forearm and hand are seen in first person |
| Forearm | 0.21 m (0.74 studs) | 0.26 m (0.92 studs) | Rig is about 25 % longer |
| Hand | bone only, 0.078 m; no mesh | 0.21 m wrist to fingertip, palm 0.086 m wide | Nothing to compare; an adult hand for her 1.5 m body would be about 0.16 m |
| Arm thickness | sleeve bells, no arm surface | wrist 0.062 m, elbow 0.089 m | Rig reads as an adult in gloves and kit |

**Assessment:** the current arms are adult, slightly large and kit-heavy; they follow realistic proportions, not
Neto's slim stylised ones. As a benchmark she supports slimmer forearms, smaller hands and less armour. She cannot be a
source for hands. A test body at 0.8 scale (her forearm ratio) runs every grip, ADS, reload and ability clip unchanged
(`FP_21`; ADS sight still within 0.4 px, reload completes), so proportions are a data choice, not an animation
rewrite. Which proportions to adopt waits on the owner decision above; the class defaults were **not** changed.

Session 3's own estimate of a Neto-proportioned hand (section 9 of their file; an **estimate** from standard hand
ratios on her 0.078 m hand bone, since she has no hand) is a palm 0.25 studs wide and 0.27 long, hand 0.49 studs
(0.14 m), fingers 0.05–0.066 studs thick. Against that, this rig's palm is about 20 % wider and 25 % longer and its
fingers 10–35 % thicker; a uniform 0.8 scale matches, which is the test body above. Her sleeve also runs 0.042 m past
the wrist as a bell over the back of the hand, which is why the first-person sleeve rule in 15.4 is needed.

Session 3 also measured grip cross-sections for future production hands: Kestrel 127 mm and Sextant 132 mm around the
pistol grip, handguards 173–185 mm (Bastion grip needs a re-slice). A 0.16 m hand closes on all of them.

### 15.3 What changed in the rig (inside this milestone)

The hands and arms were previously coloured per class in one table, which fused them to an outfit. Now:

- `FPAnimConfig.Bodies` — the body: scale (class silhouette) and skin. Further body variants (masculine, feminine,
  other base characters) are more entries on the **same bones and hand layout**.
- `FPAnimConfig.Cosmetics` — three independent slots: **gloves** (full, fingerless or none; knuckle plate; cuff),
  **sleeve** (how far it covers the arm, bulk), **arm accessory** (for example the Heavy forearm plate).
- `FPAnimConfig.DefaultLoadout` — the three class looks, unchanged on screen, now expressed as slot choices.
- `VM.Cosmetics({ body?, gloves?, sleeve?, arm? })` — the single entry point a future customization system calls.

Poses, grips, sockets, clips and the arm solve never read these tables, so by construction a cosmetic cannot change
finger articulation, grips, wrist alignment, reloads, ability clips or movement animation. The entries are temporary
local looks made of native parts (class defaults plus bare, fingerless and short-sleeve examples to prove mixing).

| Check (single client, scripted) | Result |
|---|---|
| Class defaults look and count as before (100 / 100 / 102 parts) | PASSED |
| Heavy body + fingerless gloves + short sleeve + no plate: grip, ADS (0.0, +0.4 px), RPG clip and return | PASSED (`FP_20`) |
| Neto-proportioned body, bare hands, short sleeve on the Sextant: ADS, fire, reload to 20, Shockwave clip | PASSED (`FP_21`) |
| Script parity after the change | 54 / 54 |
| Third person reflects the same cosmetics | NOT BUILT (third person shows no arms or weapon yet) |
| Equipped pieces read from a player's saved loadout | NOT BUILT (no inventory or persistence, by instruction) |

### 15.4 Requirements the animation side places on future characters

1. **One skeleton convention.** Same bone names, joint axes and rest pose for every body (Light, Medium, Heavy,
   masculine, feminine). Bodies differ in bone lengths within a tolerance and in mesh. Animation is then authored once
   and adjusted per body by data, as the 0.8-scale test shows.
2. **Real articulated hands on the base body**: three bones per finger and thumb, matching the current hand layout, so
   first person and third person share one hand and gloves are a layer over it.
3. **First-person arms are the base body's arms** from just above the elbow, with the player's glove, sleeve and wrist
   pieces layered on. Each such piece needs a first-person variant or flag.
4. **Sleeve rule for first person:** sleeves end at or before the wrist crease. Neto's bell sleeves are the test case:
   at her proportions they would cover the hand, the grip and the Sextant sight line, so flared sleeves need a
   rolled-back or tapered first-person form. Decide this in the art spec, not at animation time.
5. **Glove rule:** gloves may change surface and add thickness up to a small allowance (proposed 6 % of finger
   diameter); they may not change finger length or joint positions.
6. **Named sockets** shared by all bodies (Session 3's list: head, face, ears, neck, back, waist, wrists, ankles) plus
   the weapon sockets already used here (right grip, support, magazine, charging hand).
7. **Cosmetics never touch gameplay:** no collision, query or touch; never read by hit volumes, movement or combat;
   drawn silhouette kept inside the envelope recorded for Neto Base v1 so it does not mislead about the hitbox.
8. **Rendering:** a triangle and material cap per slot, hidden body regions under covering pieces, and a lower-detail
   third-person form. The current primitive arms (12–21k triangles) are far over any sensible cap and are a stand-in.

### 15.5 Recommendation — future **Modular Character Foundation** milestone (each step needs owner approval)

1. **Owner decisions first:** the Neto-versus-optimised-realism reading (15.1); original equivalents rather than
   extracted Neto assets; which arm and hand proportions the base characters use.
2. **Base body specification** (local, no uploads): proportions from Neto's measurements, hand spec, skeleton and
   socket list, body regions, slot and layer schema, first-person sleeve and glove rules.
3. **Two original Medium base bodies**, one feminine and one masculine, on the shared skeleton, with articulated
   hands. Validate in this first-person system and in third person locally before any upload.
4. **Replace the primitive first-person arms** with the base body's arms and one glove and sleeve set (this is item 3
   of section 13; the asset count is set in that step's proposal).
5. **A small original Neto-inspired test collection** (hair, top, flared lower, shoes, gloves), run through a clipping
   gate over a fixed pose library, and mixed with one non-matching piece.
6. **Then, each separately approved:** Light and Heavy silhouette study, third-person weapons and arms, an upload
   proposal with exact counts, and only after that inventory, persistence or anything monetized.

Session 3's asset-side framework (layers, hidden regions, clipping gate, per-player budget) is in their file and is
consistent with the list above.
