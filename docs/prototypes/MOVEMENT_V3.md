# Movement Foundation v3 — THE FINALS-style jump and slide revision

Date: 2026-12-04. Branch `proto/movement-v3` (on top of `proto/class-combat-v1`). Status: **milestone closed 2026-12-04. Owner play-tested and is satisfied with the first-person feel for now; settings frozen (section 12). Stopped at the weapon-integration approval gate (section 13).**

Scale used throughout: 3.4896 studs per metre. Workspace gravity is unchanged (196.2).

Labels: PASSED / FAILED / LIMITED / NOT TESTED. All numbers below come from scripted input in a solo Studio Play session at 60 fps unless stated. Scripted input cannot judge feel; feel is the owner's call.

## 1. What changed

| Area | Old (A, kept for comparison only) | New (B, default) |
|---|---|---|
| Normal jump | apex 7.5 studs, 0.55 s in the air, full gravity | apex 4.1 studs (1.18 m), 0.82 s in the air, same for all classes |
| How the jump is shaped | Humanoid jump at Workspace gravity | a per-character upward force during an ordinary jump or fall gives an effective gravity of 45.4 studs/s²; Workspace gravity untouched |
| Slide start | fixed boost to 33 studs/s | needs 85 % of class sprint speed; adds 15 % of sprint once per 1.5 s, capped at 115 % of sprint |
| Slide length (Light, flat) | 2.83 s, 59.9 studs | 1.37 s, 24.8 studs |
| Slide below start speed | slide anyway | crouch |
| Slope | fixed profile | friction 12 plus slope acceleration 45 × sin(slope); cap 160 % of sprint |
| Jump during a slide | Power Slide Jump: launch 79.9 studs/s up, rise 17.0 studs | ordinary jump (apex 4.1); the slide's horizontal speed is carried unchanged to the landing |
| Power Slide Jump | active | **removed** from Movement Foundation and Class Combat paths |
| Low ceilings | head did not collide (standing collider 4.7 studs) | head collider added (standing 5.7); slide / crouch collider 4.4; cannot stand up or jump without headroom |
| A / B switch | — | Dev panel: "A: old movement (compare)" (Studio host only) |

Owner instruction during the work (2026-12-04): "you should be able to jump during a slide and carry your momentum". Implemented: the speed at the jump is held for the whole jump (`Slide3.JumpCarryDecay = 0`) and decays on the ground afterwards. Nothing is added, so chained slide-jumps do not build speed.

Unchanged: walk and sprint speeds, grapple and exit carry B (0.7 s), wall-run, wall-jump, dash and Super Dash, vault and mantle, Jump Pad, Shockwave, Rampage, class kits. Ability arcs (grapple release, Jump Pad, wall-jump, any impulse) originally kept full gravity until landing; superseded by the owner rule of 2026-12-11 (see "Base gravity at all times" at the end): every fall uses the jump gravity once the ability lets go.

## 2. Reference table

| Item | Value | Evidence class |
|---|---|---|
| Light sprint speed | 6.6 m/s = 23.0 studs/s | Official |
| Heavy sprint speed | 6.0 m/s = 20.9 studs/s | Official |
| Medium sprint speed | 22.0 studs/s | Estimate (between the two) |
| Slide needs sprint-level speed; patch 10.3.0 slightly lowered the speed needed | qualitative | Official patch note |
| Short delay between slides; slopes sustain a slide; slide-jump keeps momentum; landing slide needs speed | qualitative | Community, not measured |
| Jump height | 4.1 studs (1.18 m) | **Estimate** |
| Jump airtime | 0.85 s target | **Estimate** |
| Slide boost 15 %, friction 12 | — | **Estimate** |

No published jump height, airtime or slide distance was found. The owner clips on file were SHA-256 verified against the vault register (table below) but contain no controlled jump or slide tests, and motion tracking could not separate jumps from mouse movement. **The jump and slide numbers are therefore estimates, not measurements.** They are live-tunable in the Dev panel. A short Practice Range calibration clip per class (standing jump and sprint jump beside a wall, flat slide from a marked line) would let them be measured.

| Clip | SHA-256 (first 8) | Register match | Used for |
|---|---|---|---|
| Practice range | 43609c2d | yes | checked, no calibrated jump / slide |
| Match M1–M4 | c07749ab, 58ac2cfe, 6d2eb428, 22fb10ad | yes | checked, no calibrated jump / slide |
| Tutorials | 97169864, 1d1fe8f5 | yes | checked |
| Grapple | 67827cfa | yes | checked |

Two newer files in the owner's capture folder are not in the register and were not reviewed. Frames stay private and are not in the repository.

## 3. Results per class (B)

| Measure | Light | Medium | Heavy |
|---|---|---|---|
| Sprint speed (studs/s) | 23.0 | 22.0 | 20.9 |
| Standing jump apex (studs) | 4.06 | 4.06 | 4.06 |
| Standing jump airtime (s) | 0.82 | 0.81 | 0.82 |
| Sprint jump distance (studs) | 19.6 | 18.7 | 17.4 |
| Slide entry speed | 26.45 | 25.30 | 24.03 |
| Flat slide time (s) | 1.37 | 1.28 | 1.18 |
| Flat slide distance (studs) | 24.8 | 22.3 | 19.8 |
| Slide end speed | 9.8 | 9.9 | 9.9 |
| Sprint recovery after slide (s) | 0.33 | 0.33 | 0.32 |
| Slide-jump: speed at jump → at landing | 25.1 → 25.1 | 23.9 → 23.9 | 22.7 → 22.7 |
| Slide-jump apex / distance | 4.06 / 20.1 | 4.06 / 19.1 | 4.06 / 18.0 |
| Speed 0.5 s after landing | 23.0 | 22.0 | 20.9 |
| 8 chained slide-jumps, top speed | 26.3 | 25.1 | 23.9 |
| Slide spam (0.2 s gap, 6 s) average speed | 22.0 | 20.8 | 19.8 |
| Jump then slide on landing | slides, 25.3 studs | slides, 22.7 | slides, 19.8 |
| Downhill 15°: time / distance / bottom speed | 3.87 s / 81 / 21.7 | 3.92 / 78 / 20.2 | 4.02 / 76 / 18.6 |
| Downhill 25°: peak speed / flat run-out | 30.3 / 34 | 29.3 / 32 | 28.2 / 29 |
| Uphill 15°: time / rise | 0.87 s / 2.3 | 0.83 / 2.0 | 0.78 / 1.6 |

Summary: PASSED. Jump height is the same for the three classes (an estimate; per-class values exist as tunables). Chained slide-jumps top out at 115 % of sprint and spamming slide is slower than sprinting.

Other checks (Light):

| Check | Result | Label |
|---|---|---|
| Slide passes a 4.8-stud beam; crouch passes | yes | PASSED |
| Standing sprint at a 4.8 beam | blocked | PASSED |
| Standing sprint at a 5.2 beam | squeezes under with a 0.7-stud dip (was blocked in one earlier run) | LIMITED |
| Standing at a 6.0 beam | passes | PASSED |
| 30-stud tunnel at 5.0: stays low when slide is released or stops, jump blocked, stands up outside | yes | PASSED |
| Slide head-on into a wall | ends "blocked", rise 0.13 studs | PASSED |
| Slide into an angled wall | ended "slow" before a clean deflection was captured | LIMITED |
| Ledge reach, jump only | 3, 4, 5 reached; 6 and up not | PASSED |
| Ledge reach, jump plus mantle | 6, 8, 10 reached; 7 and 12 not (inconsistent) | LIMITED |
| Drop from deck holding slide | landing slide did not start in the scripted run (jump-then-slide did) | LIMITED |
| Lower frame rate (about 48 fps, throttled) | apex 4.06, slide 24.1 studs, carry 24.8 → 24.8, chain top 26.2 | PASSED |
| 30 fps and below | — | NOT TESTED |
| Grapple fire, pull, release; full gravity after release | works, fall speed as before (superseded 2026-12-11: base gravity after release) | PASSED |
| Grapple exit carry B horizontal speed | code untouched | NOT TESTED this pass |
| Dash, Super Dash, wall-run, wall-jump, Jump Pad, Shockwave, Rampage with the new jump | code untouched | NOT TESTED this pass |
| First-person eye height | standing 4.87, crouch / slide 3.77 studs | PASSED (measured) |
| Camera and slide feel | — | NOT TESTED (owner) |
| Two-client check | needs the owner to start Server + 2 Clients | NOT TESTED |

## 4. Old versus new (Light)

| Measure | A (old) | B (new) |
|---|---|---|
| Sprint jump apex | 7.51 studs | 4.06 |
| Sprint jump airtime | 0.55 s | 0.83 |
| Sprint jump distance | 13.0 studs | 19.6 |
| Slide entry speed | 33.0 | 26.45 |
| Slide time / distance | 2.83 s / 59.9 | 1.37 s / 24.8 |
| Jump out of a slide | Power Slide Jump, rise 17.0 studs (Movement Foundation v1 record) | ordinary jump, 4.06 studs, speed carried |

The Power Slide Jump was not re-triggered by the scripted jump in this pass; its figure is the recorded v1 value.

## 5. Server validation

- Slide start is accepted only above half of the v3 start speed for the class.
- Speed caps in v3: slide 40, run 42 studs/s. Vertical cap for an ordinary jump 26 studs/s (measured launch 19.5); wall-run and wall-jump keep their existing cap inside their window; vault has its own cap for 1.2 s after an accepted vault.
- The Power Jump allowance (`VerticalCapPower`, `PowerJumpWindow`) is used only when the legacy model A is selected (Studio host).
- During all runs above, including 8-hop chains, spam and the throttled run, the server log showed no speed or vertical violations and no errors. PASSED (solo). Two-client: NOT TESTED.

## 6. Removed Power Slide Jump dependencies

Out of the active path: `PowerJump`, `PowerJumpUp`, `PowerJumpConvert`, `PowerJumpMaxUp`, `PowerJumpKeep`, `PowerJumpHoldSeconds`, the slide-path `JumpBoost`, `onPowerJump`, the Dev panel switch `Slide_PowerJump`, and the server's `VerticalCapPower` / `PowerJumpWindow` allowance. They remain only in `SlideLegacy.luau` (model A and the older Core Round yard) and in the old config group, marked legacy. Earlier checkpoints, places and backups are untouched. The vault pose still reuses the old tuck pose.

## 7. Files

- New: `Slide.luau` (v3), `Low.luau` (low stance, head collider, headroom), `MoveEvents.luau` (movement state and events for future weapon and first-person animation), `tools/studio/coreround/mv3_20_build_course.luau`, `mv3_30_test_harness.luau`.
- Renamed: old `Slide.luau` → `SlideLegacy.luau`.
- Changed: `CoreConfig`, `Locomotion`, `Movement`, `Aim`, `DevPanel`, `MoveFoundationClient`, `CoreRoundClient` (require only), server `MoveFoundation`, `CoreRound.server`.

Test course: `Workspace.MV3_Course` (200 parts) beside the Class Yard, reached by teleport pads: sprint and slide lane, jump-distance lane, 15° and 25° ramps, beams at 4.8 / 5.2 / 6.0 and a 5.0 tunnel, head-on and angled walls, ledges 2–12 studs, drop decks, wall-run wall, grapple tower, cover.

## 8. Checkpoint

| Item | Value |
|---|---|
| Place | `C:\WORLD.EXE-Art\CoreRound\MoveV3\place\WorldEXE_CoreRound_MoveV3.rbxlx` |
| Place SHA-256 | `51e81c99922a8ef49ec3db8893103db9d996ee6c5c0a91266120f188910c0672` |
| Backup | `MoveV3\backup\MoveV3_01_v3_jump_slide_2026-12-04.rbxlx` (same hash); start copy `MoveV3_00_…` kept |
| Script parity | 47 / 47, no extra scripts, test harness not in the place |
| HttpEnabled | false |
| Protected-files check | 9 / 9 OK |
| Class Combat and Move Yard places | unchanged (d90098b2…, 7283810f…) |
| Video | `MoveV3\evidence\MV3_VIDEO_01_first_person_B_then_A.mp4` (first person, scripted input, B then A; not reviewed frame by frame) |

## 9. Map-route implications (handoff, no map changes made)

- Ordinary jump reaches about 4 studs (was 7.5). Jump-only steps should be 4 studs or lower; 5 was reached in the test but leave margin.
- Jump plus mantle reached 6, 8 and 10 studs but was inconsistent at 7; treat anything above 6 as unconfirmed until the owner play-test.
- Any route that needed a Power Slide Jump (up to about 17 studs of rise, the "13 studs and above" row of the v1 traversal table) now needs a grapple, Jump Pad, wall-run, stairs or a ramp. This applies to the earlier city concepts and to Blackwater Abbey routes planned on the old envelope.
- Gaps: a sprint jump covers about 17–20 studs flat (Heavy–Light); a slide-jump about 18–20.
- Flat slides are about 20–25 studs, not 52–57. Downhill slides hold speed (15°) or gain it (25°, up to about 30 studs/s).
- Openings: 4.6 studs or lower for slide / crouch only, 6.0 or higher to walk through. Avoid 4.8–5.9: a standing player may or may not squeeze under.
- The old traversal envelopes in `MOVEMENT_FOUNDATION_V1.md` are provisional until the owner confirms the v3 numbers.

## 10. Open decisions for the owner

1. Jump height and airtime are estimates. Keep 4.1 studs / 0.82 s, or send a calibration clip to measure.
2. Same jump height for all classes, or lower for Heavy.
3. Slide boost (15 %), length and the 1.5 s boost delay.
4. Slide-jump carry: held fully in the air now; a small air decay is available as a tunable.
5. ~~Ability arcs stay on full gravity (snappier than the ordinary jump). Keep or align.~~ DECIDED by the owner 2026-12-11: align (base gravity at all times).
6. Head collider: standing clearance is now the visible 5.7 studs.

## 11. Owner play-test checklist

Open the MoveV3 place, press Play, take the pad to the movement course. The Dev panel switch "A: old movement (compare)" flips between old and new.

1. Standing jump and sprint jump, each class: height and hang time compared with THE FINALS.
2. Sprint, then slide on the flat lane: length, slowdown, standing back up.
3. Slide, jump during the slide: speed should carry through the jump. Chain several.
4. Jump, hold slide in the air: slide on landing.
5. Slide down and up both ramps.
6. Slide under the beams and through the tunnel; try to stand and jump inside.
7. Slide into the walls.
8. Grapple, wall-run, wall-jump, dash, Jump Pad, Shockwave, Rampage: anything that feels different from before.
9. Camera in first person during jump, landing and slide.
10. Two-client check when convenient (Server + 2 Clients).

## 12. Milestone close (2026-12-04)

- **Owner play-test:** done. The owner is satisfied with the first-person feel for now. Further mechanical tuning waits for integrated combat play-testing. No further movement tuning pass is planned or started.
- **Settings frozen** at the values in commit c06765f: `Jump3` (height 4.1 for Light / Medium / Heavy, airtime 0.85), `Slide3` (start 85 % of sprint, boost 15 %, cap 115 %, boost delay 1.5 s, friction 12, slope 45, max 160 %, jump carry decay 0), default `Found.MoveModel = 3`. The owner's acceptance is of the feel; the numbers remain estimates against THE FINALS, not measurements.
- **Power Slide Jump:** confirmed out of active gameplay. A source search for the Power Jump names finds them only in: `SlideLegacy.luau` (old model A and the older Core Round yard), the legacy `Slide` config group, the legacy-only server allowance (used when the model is not 3), the model-A hook in `MoveFoundationClient`, and the tuck pose that the vault reuses. With the default model 3 none of them runs. Model A can be selected only by the Studio host from the Dev panel.
- **Per-class specification:** section 3 (results for Light, Medium, Heavy), section 9 (traversal numbers for maps). Shared with Session 2 (Environments) and Session 4 (Architecture) through the shared notes file `movement-v3-map-handoff.md`.
- **Place and backups re-verified at close:** place SHA-256 `51e81c99…0672`, backup `MoveV3_01` identical, start copy `MoveV3_00` = Class Combat place `d90098b2…`, script parity 47 / 47, no extra scripts, HttpEnabled false.

Remaining limitations (carried forward, not blocking):

| Item | State |
|---|---|
| Jump and slide numbers versus THE FINALS | Estimates; a calibration clip would allow measurement |
| Two-client check | NOT TESTED |
| 30 fps and below | NOT TESTED |
| Dash, Super Dash, wall-run, wall-jump, Jump Pad, Shockwave, Rampage with the new jump | NOT TESTED by script (code untouched) |
| Grapple exit carry B horizontal speed | NOT re-measured (code untouched) |
| Standing player at a 5.2-stud opening | LIMITED: squeezes under; keep openings out of the 4.8–5.9 band |
| Mantle reach above 6 studs | LIMITED: inconsistent at 7 |
| Landing slide after walking off a deck while holding slide | LIMITED: did not start in the scripted run |
| Slide into an angled wall | LIMITED: not captured cleanly |
| Ability arcs use full gravity, ordinary jump uses the lighter one | DECIDED 2026-12-11 (owner rule): base gravity at all times |
| Crouch / slide third-person pose versus the 4.4-stud low collider | Not reviewed |
| Vault pose reuses the old Power Jump tuck | Open art item |

## 13. Next: weapon integration (approval gate, nothing started)

Planned order after approval: integrate Kestrel (Light), Sextant (Medium) and Bastion (Heavy), then first-person animations, gunplay refinement, ability tuning.

What is ready on the movement side:
- `MoveEvents` gives weapon and first-person animation code one place to read movement state (`grounded`, `airborne`, `sliding`, `crouching`, `sprinting`, `speed`, `vy`, `slideSpeed`, `airTime`, `low`) and events (`jump`, `land`, `slide_start`, `slide_end`, `crouch`, `impulse`).
- First-person eye height: standing 4.87 studs, crouch / slide 3.77.
- The three weapon slots already exist in `ClassKit.Weapons` with first-person proxy models; the finished models replace the proxies.

What integration needs and this session has not done:
- The weapon handoff (`C:\WORLD.EXE-Art\Weapons\ForgeGUI_v1\handoff_final_v2_2026-12-04`) is **not imported and not uploaded**. Bringing the meshes and textures into Studio is an asset upload and needs the owner's explicit approval.
- Points to settle at integration: the files are in the file frame (muzzle +Z, a 180° turn about Y from the weapon frame); origin is GripR; 1 unit = 1 stud; the hierarchy is flat with ten `ATT_*` points per gun; the example assembly script in the handoff is untested.
- Integration should land on a new branch on top of `proto/movement-v3`, in a new backed-up copy of the MoveV3 place.

**Stopped here.** No uploads, no merges, no imports.

## Grapple exit gravity fix (owner bug report, 2026-12-11)

Owner: "for some reason gravity hits harder after using a grapple, fix this". This settles open item 5 above for the grapple only: once the cable lets go, Locomotion clears the "external launch" mark, so the exit fall uses the ordinary jump gravity. Jump Pad, wall-jump, knockback, vault exit and dash still use full gravity until landing. No tuned values changed.

Measured solo in Abbey Expansion v1.2 (Workspace.Gravity 196.2; vertical acceleration while airborne, linear fit, studs/s²):

| Case | Before fix | After fix |
|---|---|---|
| Ordinary jump, before grapple (Light / Medium / Heavy) | 45.4 / 45.3 / 45.4 | same |
| Fall, before grapple (all three classes) | 45.4 | same |
| Light grapple exit (release after 0.15 s attached) | 199.2, assist off | 45.4, assist on (also 0.4 s and 0.9 s holds) |
| Jump and fall after landing | 45.4 | 45.4 |

Medium and Heavy have no grapple (dash), so only their jump/fall numbers apply. The grapple's own partial gravity while attached (GravityScale 0.3) is unchanged.

## Base gravity at all times (OWNER RULE, 2026-12-11)

Owner: "learn that the gravity applied to base movement should apply at all times even after bounce pad and in this case the grapple". This replaces the grapple-only fix above and closes open item 5.

Rule: the base-movement (jump) gravity applies whenever no ability owns the character's velocity. While an ability owns it, the ability keeps its own physics (grapple on-cable GravityScale 0.3, wall-run wall gravity, dash, vault, wall-jump carry). The moment it lets go, the fall uses the jump gravity again. Nothing leaves the player on full Workspace gravity until landing. Code: `Locomotion` `ordinary()` no longer checks the external-launch mark; the mark now only stops the ordinary-jump launch speed from being written over an ability's own launch. No tuned values changed.

Measured solo in Abbey Expansion V1_2c (client-side test floor, wall, vault fence and jump pad at Y 600; knockback sent by the server as `cc_knock` v = (25, 45, 0)). Fall acceleration in studs/s² after the ability lets go:

| After | Light before / after | Medium before / after | Heavy before / after |
|---|---|---|---|
| Ordinary jump (reference) | 45.4 / 45.4 | 45.3 / 45.4 | 45.4 / 45.4 |
| Plain fall (reference) | 45.4 / 45.5 | 45.5 / 45.4 | 45.4 / 45.5 |
| Jump pad | 196.3 / 45.4 | 196.2 / 45.4 | 196.5 / 45.4 |
| Knockback | 195.9 / 45.4 | 196.0 / 45.4 | 196.2 / 45.4 |
| Wall-run exit | 196.5 / 45.3 | 194.9 / 45.5 | 199.3 / 45.7 |
| Wall-jump (after the carry ends) | 195.7 / 45.3 | 195.9 / 45.7 | 196.3 / 45.7 |
| Vault exit | 196.2 / 45.5 | 196.5 / 45.4 | 196.1 / 45.3 |
| Dash (Medium, Heavy) | - | 195.2 / 45.3 | 196.6 / 45.5 |
| Grapple (Light) | 199.2 (before 4dea566) / 45.4 | - | - |

Consequence to review (launch speeds unchanged, gravity about 4.3 x lighter): launched arcs are much higher and longer. Jump pad apex went from 20.8 to 92.5 studs above the pad, knockback (45 up) from 5.0 to 22.2 studs. Wall-jump, grapple jump-off and the Heavy slam drive change the same way. If the owner wants the old heights back under the new gravity, that is a tuning change (e.g. Jump Pad `LaunchUp`), not done here.
