# Gunplay reference: owner clip of uncontrolled recoil (2026-12-03)

**Status:** reference measured. **No tuning changed.** This is input for the Phase A owner feedback checkpoint ([GUNPLAY_LAB_PHASE_A.md](GUNPLAY_LAB_PHASE_A.md)).

## Reference verification

| ID | File | SHA-256 | Segments inspected | Result |
|---|---|---|---|---|
| VS-20261203-owner-finals-recoil | owner capture "THE FINALS 2026-12-03 22-33-37.mp4" (1920×1080, 29.97 fps, 2:44); private copy in `ClassCombat\evidence\v13\refs\finals_recoil\` (outside the repo) | `1ff99416acf81c736ad8dc23a5b69c49ef4336636ff92493ce97ec96bf62bf12` (original = copy) | every frame tracked; frame sheets for XP-54 0:10–0:40, FCAR 1:21–1:45, M60 1:53–2:40; HUD weapon/ammo crops | PASSED |

According to the owner, the mouse was not moved during the sprays. Frames stay private and none are committed. The HUD shows the owner's in-game name, so frames must not be shared without blacking it out.

## Method

1. Every frame is decoded with headless Blender. Camera motion between frames is measured by phase correlation on three blocks of the upper screen (left, centre-top, right), and the median is taken. This excludes the gun, the sight and most of the muzzle flash.
2. **Pixels to degrees, hip fire:** eight large turns were compared with the HUD compass, which has 33.1 px per 15°. The result is 11.9 px/deg, about a 109° horizontal FOV.
3. **Pixels to degrees, ADS:**
   - XP-54: two clean hip-to-ADS transitions measured 1.54× and 1.58× zoom, giving 18.6 px/deg. A small regression against the compass gave 17.7.
   - FCAR: no clean transition was available, so the XP-54 zoom is assumed (LIMITED).
   - M60: 21.3 px/deg from a 6-point compass regression (LIMITED).
4. Firing windows are taken from the HUD ammo counter.
   - XP-54: 34 → 0 in about 2.3 s, so about 880 rpm.
   - FCAR: 20 rounds in about 2.4 s, so about 480 rpm.
   - M60: 70 → 25 in 4.7 s, so about 570 rpm.

## Results (ADS wall sprays, camera aim, up / right in degrees)

| Weapon | Repeats | 0.5 s | 1.0 s | Peak (time) | Right drift | After release |
|---|---|---|---|---|---|---|
| XP-54 (our SMG) | 3 full mags | 6.0–6.7 | 9.3–9.8 | **10.5–11.0** (plateau from about 1.3 s, round 20) | **4.7–6.6** right, mostly from 0.5 to 1.4 s | returns to the start point in about 0.5 s |
| FCAR (our AR) | 2 full mags (nearly identical) | 4.8–5.5 | 8.4–8.9 | **10.4–10.6** (steep to about 1.4 s, then slow) | **3.0–3.4** right | returns to the start point in about 0.4 s |
| M60 (our LMG) | 1 long burst (45 rounds) + taps | 4.3 | 5.4 | **9.6–9.9** at 4.6 s (fast first 5°, then a slow creep) | **3.5–4.9** right, mostly in the first 0.3 s | **no** return; stays up |

The shape is the same for all three. The climb is steepest at the start, then flattens into a plateau, and the right drift settles early. With the XP-54 and FCAR the camera **returns fully** to the start point within about half a second of releasing the trigger. The M60 does not return.

## Compared with ours (Phase A, ADS, no correction, preset A)

| Weapon | Ours: up / right | Reference: up / right | Reading |
|---|---|---|---|
| SMG | 3.28 / 0.04 | 10.5–11 / 5–6 | ours is about 3× too small and has almost no horizontal drift |
| AR | 6.71 / 2.84 | about 10.5 / 3.2 | right drift matches; climb is about 1.5× too small (LIMITED: FCAR zoom assumed) |
| LMG | 5.67 / 0.83 | about 9.8 / 4.3 | about 1.7× too small; reference drift is mostly an early jump to the right |

These are camera-aim numbers. Spread and bullet holes were not measured. The FINALS values depend on the owner's FOV and ADS settings, which were converted using the calibration above, so treat them as about ±15 %.

## Not tested / limits

- Corrected sprays are NOT TESTED; the clip shows no recoil control. The Phase A finding (auto-recovery dragging the aim below the target after a corrected spray) therefore cannot be checked against this clip.
- The FCAR and M60 ADS zoom are LIMITED (see Method).
- Hip-fire sprays were not measured; the hip segments include deliberate turns.
- This is one session from one player. The game's recoil may vary by version.

## Possible changes (NOT applied, owner decision)

1. Scale the vertical pattern: SMG climb about 3×, AR about 1.5×, LMG about 1.7×. Front-load the climb so it plateaus after about 60 % of the magazine (SMG/AR), or after the first second (LMG).
2. Add horizontal drift to the SMG pattern, about 5° right by round 20.
3. Recovery after release for SMG/AR: return the full climb in about 0.4–0.5 s. Check this with the owner against the Phase A "aim below target after a corrected spray" finding before changing it, because full recovery after a corrected spray is what causes that drop. The M60 would keep its climb (no return).
