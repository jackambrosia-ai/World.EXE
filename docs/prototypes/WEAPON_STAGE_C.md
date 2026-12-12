# Weapon Stage C: equipment layers and sights (S1, 2026-12-10)

Isolated prototype. No gameplay value changed; `ClassKit` stays authoritative. No uploads.

## What's in it
- **`Equipment.luau`:** the four layers per item.
  - gameplay = a key into `ClassKit`;
  - visual = base set, material slots, texture and full-model variants;
  - custom = sights and slots;
  - owner = reserved ids only, with basic aiming items `free`.
- **Full-model variants:** each carries its own sockets. `validateVariant` checks the required sockets, the aim line and the muzzle axis.
- **`WeaponSockets.luau`:** PMX, HK416, M249 and RPG-7 sockets, generated from S4's Stage A files by `tools/studio/coreround/wc_10_gen_sockets.js`. The conversion is re-checked on generation.
- **`FPWeaponView`:**
  - Resolves the model through `Equipment.Resolve`.
  - Until the new meshes are imported (upload-gated) it uses the Integration v1 stand-in that presents the same gameplay key: Kestrel = SMG, Sextant = AR, Bastion = LMG.
  - Optic fitting: iron parts are hidden, and the sight parts are welded at `SightMount`.
  - ADS aim point = `SightMount + SightAim`; eye distance = `EyeRelief`.
- **Red dot (`reddot_01`):** native placeholder parts.
  - The reticle is drawn where the camera centre ray crosses the lens plane, and only inside the lens window. That is a red dot at infinity: it never shows off the shot line.
  - Colour and brightness come from player attributes (`WX_Sight_<id>`, `WX_ReticleColour`, `WX_ReticleBright`). They are client-only and not persisted.

## Studio check (solo, 2026-12-10, Studio throttled to 15 fps in the background)
Test place: `C:\WORLD.EXE-Art\CoreRound\WeaponStageC\place\WorldEXE_CoreRound_WeaponStageC.rbxlx`.

| Check | Result |
|---|---|
| Red dot on the SMG stand-in: iron parts hidden, optic fitted | PASSED |
| Reticle on the shot line, ADS idle / strafing / 27-round burst / ADS out (284 frames) | PASSED: max 0.020° (target 0.1°) |
| Lens window moves with the weapon (visual recoil, sway) | Up to 1.07° off-axis; the dot was never clipped |
| Reticle colour change (red → green) | PASSED, live rebuild |
| Switch back to iron sights | PASSED: irons visible, optic removed |
| ADS FOV iron vs red dot | 62.0 / 62.0; shots use the camera ray, and no gameplay module reads the sight |
| Saved file verified from disk (`cr_40_verify_saved.js`) | 60/60 scripts, no extras |

## Not done (needs the upload gate or later)
- The four new models in first and third person.
- Material checks.
- RPG loaded/unloaded states and ladder aim view (the `ammoParts` hook is reserved).
- Red dot on the HK416 and M249. The Sextant stand-in has a built-in optic and the Bastion no rail, so the interface is reused only once the real models are in.

## Stage C part 2: the four real guns (2026-12-10)

**Uploads.**
- 48 private assets: 4 Model containers and 44 meshes, no images. Owner approval in S1's session: "Yes, upload 48".
- Log: `C:\WORLD.EXE-Art\CoreRound\WeaponStageC\UPLOAD_LOG_STAGE_C.md`.
- An earlier try at the meshes-only path (EditableMesh → CreateAssetAsync) created 0 assets. Studio said the API is "not available yet".

**Assembly.**
- `tools/studio/coreround/wc_30_gen_model_data.js` generates `WeaponModelDataC.luau` from S4's `<KEY>_parts_sockets.json`.
- Each container is loaded once in Edit and turned 180° about Y (the importer turns these files). The result is `ReplicatedStorage.WeaponModels.PMX / HK416 / M249 / RPG7`:
  - Body = S4's anchor part; pivot = GripR;
  - Welds;
  - Attachments from S4's sockets, plus derived hand aliases (MagWell, MagGrip, ShoulderRef);
  - colours and materials from MATERIAL_TABLE_S1;
  - `HideWithOptic` on the iron parts; `Ammo` on the RPG warhead.
- `Equipment.Resolve` now prefers the real model, and the stand-ins remain as fallback.

**Real RPG prop.** `FPRig` uses `WeaponModels.RPG7` as the `rpg` hand prop when it exists. The launch tip is unchanged. The warhead hides from the clip's `prop.fire` time (0.2, visual only).

| # | Test | Result |
|---|---|---|
| C10 | Assembly vs S4 data, 44 parts | PASS: position error ≤ 0.0001, size error ≤ 0.0001, pivot (0,0,0), look −Z on all 4 |
| C11–13 | Materials, bright / dark, before (uniform #222326 Metal) / after (S4 table) | Stills C10–C13. After reads as separate parts in both lights; before is a silhouette |
| C14 | RPG ladder sight line (eye 1.0 behind AimSight) | Still C14: rear ladder and front post line up |
| C15 | RPG unloaded state (Ammo parts hidden) | Still C15: PASS |
| C20 | PMX, red dot, ADS | Real model; 2 irons hidden; 5 sight parts; reticle max 0.020° over 60 frames; FOV 62 |
| C21 | HK416, red dot, ADS + 12-round burst | Reticle max 0.020°; FOV 54; ADS cone 0.02 unchanged |
| C22 | M249, red dot, ADS | Reticle max 0.000°; FOV 58. The M249 rear sight is part of its body mesh and stays visible under the optic (no separate iron part) |
| C23 | RPG in hand (F) | Real model shown; loaded at 0.10 s, unloaded from 0.30 s, prop gone by 0.81 s |
| — | Console | No runtime errors (one error came from my own test call, which had a wrong argument) |

**Shot equivalence.** The sights are visual only and never touch the shooting code. Shots stay on the camera ray, and the reticle sits within 0.020° of that ray.

**Open, by eye (not tuned; no balance values touched):**
- Left-hand placement on the HK416 and M249 uses derived sockets. In stills C21 and C22 the hand sits slightly off the handguard.
- The RPG mount was tuned for the old 2.7-stud primitive. The real tube is 4.66 studs long, so it fills the view during the clip.
- Magazine reload animation: the real models have no "Mag" part under that name, so the mag does not move during reload.
- Third person: the prototype has no third-person weapon display, so third-person positioning could not be checked.
- `eyeBehindAimSight` copies the stand-in values.
| C10b / C13b | S4 colour retune v2 (Color by class, Material unchanged), bright / dark | Stills C10b, C13b: bodies read dark grey with part separation, not silhouettes; no chrome look in bright |

## Stage C fixes (owner: "Yes, fix them", 2026-12-10)

No uploads were made, and no balance values changed: ClassKit is untouched, and reload, ADS and fire use the same durations and values. Everything below is visual only.

**1. Left hand on the handguard.**
- I measured each handguard by raycast at GripL. GripL sits 0.02 studs below the handguard on every gun. Half-widths: HK416 0.061, M249 0.095, PMX 0.073.
- I added per-model offsets to FPAnimConfig `supportL` (`wc_31_hands.json` → `WeaponModelDataC.hands`): HK416 (+0.03, +0.05, 0) and M249 (+0.06, +0.06, 0). FPWeaponView applies them only to the real models.
- Result:
  - HK416: the thumb is over the top and the fingers wrap the guard (C31).
  - M249: the hand parts centre on (0.03, 0.11, −1.21) against GripL (0, 0.12, −1.19). At the hip the ammo box hides the hand; it shows when aimed (C33).

**2. RPG re-seated.**
- The real RPG-7 now sits on the right shoulder in camera space (`FPRig.RPG_SHOULDER` = (0.5, −0.42, −1.5) for the rear ladder sight).
- It points straight along the view, so the ladder sight line stays parallel to the camera ray. The tube stays low and right, and the centre of the view is clear (C35).
- The left-hand `tube` socket was moved under the tube. Only the RPG clip uses it.
- Client effects now start at the real tube's Muzzle; the server launch is unchanged.
- Loaded/unloaded state is unchanged: the warhead hides from 0.30 s after the shot.

**3. Moving parts on reload.**
- Generated joint groups: Mag (PMX, HK416, pivot = AmmoSocket), ChargingHandle (HK416, M249, and the PMX bolt), Box and Belt (M249).
- The largest part in each group gets a Motor6D named after the FPAnimConfig track; the other parts weld to it and move and hide with it.
- FPWeaponView now keeps joint rotation, which the 180°-turned Stage C parts need. It is a no-op for the v2 models.
- Measured:
  - HK416 magazine drops 1.38 studs, is hidden from 0.52 to 0.72 s, and returns to its seat exactly (end offset 0.000). The brass stays locked to it (deviation 0.0000) (C32).
  - M249 box drops 1.50 studs, is hidden from 1.30 to 1.63 s, and returns exactly. The belt hides from 0.57 s (C34).
- The RPG warhead state is described under fix 2.

**4. Third-person equipped weapon.**
- New `ThirdPersonWeapon.client.luau` puts each player's class weapon, the resolved real model, on their character.
- The prototype's third-person rig has no weapon-hold arm pose, so the gun is slung flat and diagonal across the back, muzzle up over the left shoulder. It is client-side only, with no collision or queries, and massless.
- It is hidden for the local player in first person (LTM 1 measured).
- Positioning: PMX, HK416 and M249 all clear the back by 0.03 studs. Muzzles in torso space: PMX (−0.82, 0.84), HK416 (−1.10, 1.20), M249 (−1.19, 1.43) (C36, C38).

**Regression.** PMX red dot max 0.020°, FOV 62. Console clean. Place verified 62/62 from file (B13D825E…), backup 04.

**Still open:**
- A real third-person hold (gun in the hands) needs a weapon-hold pose in Poses, which is not in this prototype.
- The RPG has no separate aim (ADS) view; the shoulder seat keeps the sight line parallel only.

## ADS and sight corrections (owner directive, Priority 2, 2026-12-11)

Owner bug: right-click during a reload zoomed the camera although the gun could not aim.
Cause: the client kept one `ads` flag that was set straight from the mouse button. The FOV hook
read it, while the view model and server refused ADS during the reload, so the two disagreed.

### 1. One ADS state (CCClient, CCWeapons)
- `adsHeld` is the button. `ads` is the effective state: held AND not blocked (no weapon, dead,
  reloading, equipping). `refreshAds()` runs on input and every frame. It sends `cc_ads` only
  when the effective state changes. FOV, the view-model ease, recoil scale, HUD spread and the
  server all read `ads`.
- R (or an empty-mag trigger) drops ADS in the same frame, through a short client-side pending
  reload that clears if the server refuses. Death or respawn clears the button. A class or weapon
  switch blocks ADS for the equip time.
- Server: `reload()` clears `w.ads`. `cc_ads on` is refused while reloading or equipping.
- Tested on PMX, HK416 and M249 (client and server sampled every frame):

| Case | Result |
|---|---|
| Aim, then R | Drops at once; no zoom during the reload; resumes after |
| Press during the reload | No zoom; aims on reload end |
| Release during the reload | Stays at hip |
| Switch class mid-reload | No ADS until the new gun's equip ends |
| Death and respawn | ADS off; FOV back to hip |

### 2. Sights (per model, `wc_31_hands.json` `ads`, emitted into WeaponModelDataC)
- Red-dot bug: the optic was mirrored onto the eye. `wToBody` ignored the turned body's pivot
  rotation, which put the lens 0.21 studs from the eye instead of 1.15. Now
  `body.PivotOffset * CFrame.new(lens(p))`.
- New per-gun knobs:
  - `eye`: iron eye distance.
  - `drop`: the view line sits this far above AimSight, so the front post tip is on the aim point.
  - `rearFade`: the rear peep fades to ghosted while aiming.
  - `dotEye`: red-dot eye distance; a wider window.
  - `adsKick`: ADS scale of the view-model jolt only.
- Dot size is 0.8°.
- Occlusion measured by rays from the eye, at 35 studs from the 70 m lane dummy. "r1.5" is the
  share of a 1.5° circle round the aim point covered by gun or hands; "up" is its upper half.

| Gun | Iron before | Iron after (still / 1 s burst, upper half avg) | Red dot (still / burst) |
|---|---|---|---|
| PMX | r1.5 100% | 31% (up 0%) / up 5% | 0% / 0%, dot 0.02° off the camera ray |
| HK416 | r1.5 100% | 31% (up 0%) / up 8% | 0% / 0%, dot 0.00° off the ray |
| M249 | r1.5 77% (up 51%) | 19% (up 0%) / up 0% | 0% / 3%, dot 0.02° off the ray |

- RPG (own presentation): with ADS held during the F clip, the launcher comes to the eye. The
  ladder line sits 0.06 studs above the rear leaf, 0.9 studs ahead of the eye, and is parallel
  to the camera ray (0.00°). The tube hand follows it. r1.5 went from about 50% to 2%.
  Mechanics are unchanged.

### 3. Firing
- Server shot log during the bursts:
  - Shot counts match the client.
  - ADS cone is unchanged (PMX 0.30°, HK416 0.02°, M249 0.00°).
  - Hits land on the aimed dummy until recoil climb carries the line off it.
  - The camera climb is unchanged (PMX 1.68°, HK416 4.6°, M249 2.25°), because the tests do not
    pull down.
- No balance values changed: damage, fire rate, mag, reload, spread and camera recoil are all
  untouched.

Stills: `WeaponStageC/evidence/S1_F00..F07`. Place 90EA24CA…, backup `05_ads_sights.rbxlx`.

## ADS review corrections (ChatGPT review, 2026-12-11)

The ADS state and reload blocking were provisionally accepted. This round has four fixes and
no balance changes.

- **Red dot readable on bright and dark backgrounds.**
  - The core is near-opaque neon (transparency 0.2 at normal brightness, was 0.45).
  - A thin dark rim (2× the core, transparency 0.15) sits wholly behind it.
  - The core is still 0.8° and 0.00° off the camera ray.
  - Stills: G01 (sky), G02 (black wall).
- **Less optic housing.** The placeholder hood is now a thin, short frame round a wider lens.
  - Opening ±0.066 × 0.146; window radius 0.06; was a 0.12-deep tube round 0.106 × 0.118.
  - The 3° circle is now 0% blocked (was 7–17%).
  - The 6° circle: PMX and HK416 42% (was 51%); M249 33% (was 50%).
- **M249 overlapping iron (no uploads).** Its sights are part of body meshes.
  - Red dot: a 0.1-stud optic riser (`ads.riser`, an extra native part) drops the front post to
    the bottom edge of the window, as on PMX and HK416. Still G03.
  - Irons: `ads.fadeParts` ghosts the top-cover mesh (which holds the rear sight) at 0.6 while
    aiming. The 3° circle went from 26% to 14%, the 6° from 33% to 20%; the front post is still
    the aim point. Stills G04 (before) and G05 (after).
- **RPG presentation matches firing.**
  - The RPG7's sights sit 0.0625 left of the tube line. The AimSight attachment is on the tube
    line, so the old aimed view put the sight off-centre while the rocket went to the centre
    (still G06).
  - The rear leaf is solid and taller than the front post, so the view now runs over the centre
    of the leaf top (`RPG_SIGHT` in FPRig).
  - Measured at 35 studs: the rocket landed 0.00 studs from the aim point (G07).
  - The server launches on the key press, and the rocket is on screen about 0.03 s later. The
    tube now shows empty from its first frame (clip `fire` 0.05, was 0.2).
  - Gameplay is unchanged.

Place 8E813ABF…, backup `06_review_sights.rbxlx`. Stills: `evidence/S1_G01..G07`.
