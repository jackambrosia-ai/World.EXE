# Class Combat v1.3: Gunplay Lab (Phase A, first-person gunplay)

**Status:** Phase A built and measured, 2026-12-03. **Stopped at the owner feedback checkpoint.** No weapon tuning is locked or changed.

**Scope:** owner directive "COMBAT FEEL & FIRST-PERSON EXPERIENCE", Phase A only. Phases B (abilities) and C (first-person animation framework) have not started.

**Baseline:** the SMG, AR and LMG values from v1.2a (commit `5a2aa06`). Saved place `eea4179b…`, script parity 43/43, verified before any change.

**Saved checkpoint (code `89de9d0`):** place `WorldEXE_CoreRound_ClassCombat_v1.rbxlx` SHA-256 `1c28713623877818141909bb84643bd6f15fd3341ff8fe1b812bdf340fff5953`, script parity 44/44 PASSED, HttpEnabled false. Backup `ClassCombat_08_v13_phaseA_1c287136_2026-12-03.rbxlx` (same hash). Backup 07 is the untouched v1.3 start copy of `eea4179b…`.

## 1. What changed

All changes are Studio test tools. No damage, fire rate, magazine, reload, spread, falloff, ability or movement value changed.

| File | Change |
|---|---|
| `CCGunLab.luau` (new, client, Studio only) | **G** opens the Gunplay Lab panel. Left Alt frees the mouse to click it. Details below. |
| `CCViewModel.luau` | Adds `VM.Tune`: proxy size, hip pose, and kick / roll multipliers. Defaults equal v1.2a. Adds `VM.Coverage()`, the share of the screen the proxy covers. |
| `CCClient.luau` | Read-only lab hooks (`LabHook`, `LabState`, `RecoilClear`). ADS time comes from `ClassKit.AdsSeconds`. |
| `ClassKit.luau` | `AdsSeconds(def)`: the table value, unless the Studio-only attribute `CC_TuneAds_<id>` overrides it. |
| `CCWeapons.luau` (server) | ADS-accuracy timing uses `ClassKit.AdsSeconds`, so client and server ADS times never disagree during A/B tests. |
| `ClassCombat.luau` (server) | Adds the dev op `cc_dev tune_ads`. Studio test host only (existing `DevAuthorized` check); range 0.05–0.5 s. |
| `CoreDummies.luau` (server) | Lab dummies can carry `CR_MovePattern`: `strafe` (deterministic direction changes every 0.35–1.25 s), `hop` or `circle`. Existing dummies are unchanged. |
| `MoveFoundationClient.client.luau` | Starts `CCGunLab` in Studio only. Adds the `Lab` test op. |
| `tools/studio/coreround/cc_30_build_gunlab.luau` (new) | Builds the lab. Edit mode, native parts only, idempotent, refuses a non-empty site. |

The Gunplay Lab panel offers:
- Live A/B tuning: camera recoil (climb, horizontal, kick, first shot, auto-recovery, recovery speed and delay, kick return, ADS and hip scales), ADS time, ADS FOV, ADS mouse sensitivity (1:1 or FOV-matched), and the weapon model (kick, roll, size, hip pose).
- Presets: **A shipped** (v1.2a), **B learnable** and **C snappy**.
- **Print**: copies the current values.
- Spray-wall impact dots.
- Stats: shots, hits, accuracy, head hits, damage, eliminations, time to eliminate, and per-spray net camera drift.

## 2. The lab

`Workspace.CC_GunLab` sits south of the Class Test Yard. Its ground spans x 560..1040, z 640..960; the site was checked empty before building. The yellow pad at the Class Test Yard arrival says **TO GUNPLAY LAB**, and the blue pad in the lab returns you.

| Zone | Contents |
|---|---|
| RANGE | Stationary Light / Medium / Heavy dummies at 10, 25, 50, 75, 100 and 150 studs |
| MOVERS | Moving dummies (speed in studs/s): ADAD strafe at 20 studs (18), cross at 35 (26), hop at 50 (16, 7 studs high), strafe at 70 (22), fast cross at 100 (36), circle at 85 (20) |
| HEIGHT | Platforms 12 / 24 / 45 high with dummies; a strafing Light on a 24-high catwalk; a 16-high balcony to shoot down at ground dummies |
| SPRAY | Recoil walls with degree grids: NEAR at 28.65 studs (1 square = 2°) and FAR at 57.3 studs (1 square = 1°) |
| ROUTE | Green strip: sprint, vault boxes (3 and 5 high), slide hill, wall-run walls, 12-high catwalk with 10 and 16 gaps, down-ramp, low cover |

The lab has 472 parts and 25 dummies.

## 3. How the tests were run, and their limits

- Firing, ADS and movement used **real input**: Studio MCP mouse buttons and held keys (W, D, LeftShift, C, Space).
- **Mouse movement cannot be injected.** The cursor is locked to the centre and every injected mouse delta read as 0, so no test here has human aiming.
- Aiming was therefore either **scripted** (fixed, no correction) or **modelled**. The aim model turns the camera toward the target before the camera update, as mouse input does. It:
  - sees the aim error 0.15 s late;
  - corrects at 6× that error per second, capped at 240 °/s;
  - from the moving-target runs on, also matches the target's angular speed.
- The model is for **comparing presets and weapons only**. It is not a human, and none of its numbers says how a gun feels.
- The game ran at 60 fps (measured in game) in every run below, with the Studio window in front. With the window in the background it dropped to about 15 fps, and those runs were repeated.
- **Labels:** PASSED = verified. LIMITED = measured, but the method limits what it shows. NOT TESTED = needs the owner.

## 4. Objective results

### 4.1 Lab and tools: PASSED
- The panel opens with G and shows the shipped values. Presets apply, and the ADS time override reaches the server attribute.
- Movers move (strafe, hop and circle checked in play). Dummies respawn.
- Real left mouse button fires, and held keys move the character.
- FOV-matched ADS sensitivity sets mouse sensitivity in ADS to 0.80 (SMG), 0.68 (AR) and 0.74 (LMG), and restores 1.0 on release. Its effect on a real mouse is NOT TESTED.

### 4.2 Spray pattern, no correction (NEAR wall, preset A)
Net camera drift from the first to the last shot. Residual = how much remains 1.5 s after the spray.

| Weapon | Mode | Rounds | Up ° | Right ° | Residual up ° |
|---|---|---|---|---|---|
| SMG | ADS | 32 | 3.28 | 0.04 (peak side 0.76) | 1.01 |
| SMG | hip | 32 | 4.10 | 0.05 | 1.26 |
| AR | ADS | 20 | 6.71 | 2.84 | 1.72 |
| AR | hip | 20 | 8.41 | 3.54 | 2.61 |
| LMG | ADS | 70 | 5.67 | 0.83 | 1.96 |
| LMG | hip | 70 | 7.95 | 1.16 | 3.10 |

- The AR's ADS spray matches the owner's footage it was built from (about 6.9° up and 2.9° right over 20 rounds): **PASSED**.
- The residual with preset B is 2.34 (SMG), 4.82 (AR) and 3.91 (LMG); with preset C it is 0.17 (SMG) and 0.89 (AR).

### 4.3 Spray with modelled correction (ADS, aim at the centre cross)

| Weapon | Preset | RMS aim error during spray ° | Aim left **below** the target 1.5 s after release ° |
|---|---|---|---|
| SMG | A shipped | 0.48 | 2.44 |
| SMG | B learnable | 0.48 | 1.10 |
| SMG | C snappy | 0.51 | 3.28 |
| AR | A shipped | 0.73 | 5.07 (2.39 in a 15-round run) |
| AR | B learnable | 0.95 | 2.72 |
| AR | C snappy | 0.75 | 6.02 |
| LMG | A shipped | 0.21 | 3.79 |
| LMG | B learnable | 0.20 | 1.84 |
| LMG | C snappy | 0.20 | 5.41 |

**Main objective finding:**
- When the climb is corrected, the automatic recovery that follows **pulls the aim below the target**: 2.4–5.1° with the shipped values.
- In an Apex-style "learn and pull down" model this is the classic cause of the player fighting the gun.
- Preset B (less auto-recovery) halves it. Preset C makes it worse.
- How it feels has to be judged by the owner (NOT TESTED).

### 4.4 Single shot (first-shot kick and settle)
Camera pitch above the start, in degrees.

| Weapon | Hip peak | ADS peak | ADS at 0.3 s | ADS at 1.0 s |
|---|---|---|---|---|
| SMG | 0.20 | 0.15 | 0.04 | 0.04 |
| AR | 0.53 | 0.41 | 0.10 | 0.10 |
| LMG | 0.66 | 0.47 | 0.34 | 0.11 |

The LMG settles slowly on purpose (kick return 12), which reads as weight. The SMG is the lightest.

### 4.5 ADS, sight alignment, and how much of the screen the gun covers

| Weapon | ADS in (s) | ADS out (s) | Sight centre offset | ADS FOV | Screen covered: hip | Screen covered: ADS | Central box covered, ADS |
|---|---|---|---|---|---|---|---|
| SMG | 0.08 | 0.02 | 0 px | 62 | 0.8 % | 0.8 % | 14 % |
| AR | 0.12 | 0.04 | 0 px | 54 | 0.9 % | 1.6 % | 21 % |
| LMG | 0.22 | 0.11 | 0 px | 58 | 1.6 % | 2.6 % | 23 % |

The central box is the area within 10 % of the screen height of the aim point; the share covered is the sight frame around the aim point. The aim point itself is never covered: **PASSED**.

### 4.6 Static targets, modelled aim (Medium dummy, 250 HP)

| Weapon | Distance | Mode | Hits | Time to eliminate |
|---|---|---|---|---|
| SMG | 25 | ADS | 75 % (A, B), 71 % (C) | 1.32–1.39 s |
| AR | 50 | ADS | 100 % (A, B, C) | 1.12–1.14 s |
| LMG | 50 | ADS | 100 % (A, B, C) | 1.25–1.27 s |
| LMG | 100 | ADS | 100 % | 1.55 s |
| LMG | 25 | hip | 100 % | 1.27 s |

The presets do not change hit rates on still targets: recoil is small next to the target at these ranges.

### 4.7 Moving shooter (real keys, modelled aim)

| Weapon | Movement (avg speed, studs/s) | Target | Hits | Standing hits |
|---|---|---|---|---|
| SMG | ADS strafe D (17) | 25 | 52 % | 75 % |
| AR | ADS strafe D (16) | 50 | 79 % | 100 % |
| LMG | ADS strafe D (15) | 50 | 67 % | 100 % |
| SMG | sprint fwd, hip (22) | 100 | 25 % | – |
| AR | sprint fwd, hip (21) | 100 | 25 % | – |
| LMG | sprint fwd, hip (20) | 100 | 19–26 % | – |
| SMG | slide fwd, hip (23; entry 33, 54-stud slide) | 100 | 28 % | – |
| AR | slide fwd, hip (21) | 100 | 20–35 % | – |
| LMG | slide fwd, hip (19) | 100 | 23 % | – |
| SMG | jump, Space held (78 % airborne), hip | 25 | 19–41 % | – |
| AR | jump, hip | 50 | 15 % | – |
| LMG | jump, hip | 50 | 13 % | – |

- **LIMITED:** the jump numbers mostly measure the model failing to follow the camera's vertical bob (16° RMS), not the weapon.
- 100 studs is beyond the SMG's and AR's full-damage range; those runs test movement spread only.
- **Observations for the owner** (rules unchanged):
  - Sideways sprint is not a thing (Shift + D ran at walk speed).
  - Firing does not cancel a forward sprint.

### 4.8 Moving targets, modelled aim (SMG): LIMITED
- Hits: 19 % hip and 29 % ADS on the 20-stud ADAD strafer, 22 % on the 35-stud crosser, 9 % on the 70-stud strafer.
- The model's 0.15 s reaction costs up to about 10° at every direction change.
- These numbers say more about the model than the gun. Moving targets need the owner's own aim.

### 4.9 Switching and reload (server-confirmed)
- Time from a class switch to the first shot the server accepts: SMG 0.37–0.39 s, AR 0.47 s, LMG 0.70 s. That is the equip time (0.28 / 0.35 / 0.6) plus request time.
- Server reload windows: 1.31 / 1.28 / 3.16 s, matching the table (1.35 / 1.3 / 3.2).
- There is no in-class weapon switch (each class carries one gun), so "weapon switching" here means class switching.

## 5. Proposed tuning (NOT applied; for the owner's A/B)

These are candidates to try in the G panel, not changes.

| Setting | Shipped | Candidate | Why |
|---|---|---|---|
| Auto-recovery fraction | SMG 0.70, AR 0.75, LMG 0.65 | try 0.35–0.45 | Cuts the post-spray drop below the target (4.3) roughly in half. Keeps some settle for tap-fire. Learnable-pattern direction. |
| ADS mouse sensitivity | 1:1 | try FOV-matched | Same screen-space mouse speed when zoomed. The AR zooms most (54 FOV), so it changes most there. |
| AR horizontal pattern | 0.6 °/round on rounds 5–8 | keep | Matches the footage. Owner to judge whether the right-hand pull is readable. |
| LMG kick return | 12 | keep, or 14–16 if the first shot feels sluggish | Weight vs responsiveness. |

ADS times, FOVs, sight placement and proxy size are left as shipped: none of the measurements points to a problem.

## 6. Open items (owner)
1. Play each gun with your own mouse (guide: `GUNPLAY_LAB_OWNER_PLAYTEST.md`) and say per weapon: keep A, prefer B, or your own panel values (use **Print**).
2. Does the drop below the target after a corrected spray bother you? (Measured in 4.3.)
3. ADS sensitivity: 1:1 or FOV-matched?
4. Should firing keep a forward sprint going, or stop it?
5. Phase B (abilities) starts only after this feedback.
