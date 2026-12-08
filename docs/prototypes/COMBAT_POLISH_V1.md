# Combat Polish v1 — checkpoint report

Date 2026-12-07 · Branch `proto/combat-polish-v1` (from `proto/fp-animation-v1` `aea4d2c`, PR #30) · Session 1.
Directive: Parallel Production and Gameplay Polish, "Session 1 — Combat, weapons and UI".

Labels: PASSED / FAILED / LIMITED / NOT TESTED. **All input in this report was scripted.** Nothing here says how the
game feels; that is the owner play-test (`COMBAT_POLISH_V1_OWNER_PLAYTEST.md`).

**No authoritative value changed.** `ClassKit`, `CCWeapons`, `CCKit`, `ClassCombat`, `CCHit`, `CoreConfig`, movement and
every server module are byte-identical to PR #30. No uploads, no merges, nothing published.

## 1. What was built

| Item | File | What it is |
|---|---|---|
| Effects / sound hook layer | `CombatFx.luau` | One interface between combat code and presentation: 33 named hooks, `Emit`, `Override`, `Listen`. Proposal for Session 4 in `COMBAT_FX_HOOKS.md`. |
| Placeholder presentation | `CombatFxDefault.luau` | The v1 placeholder effects and sounds, moved out of `CCClient` unchanged, one handler per hook. |
| Combat HUD | `CombatHud.luau` | Health, two teammate plates, weapon and ammo, three ability tiles, crosshair, hit marker, damage total, damage direction, status, kill feed. |
| Objective HUD | `CombatHud.luau` | Four team scores ranked with the top-two EXTRACT line, simulation stability, objective tracker (vaults, cores, uplinks), world markers, call-outs, result screen. |
| Scripted HUD feed | `MatchProto.server.luau` | Plays 16 named "beats" into a replicated state so the HUD can be seen in every situation. **Not a match, no rules.** Runs only when `Workspace.WORLD_EXE_MatchProto` is true. |
| `CCClient` | edited | No longer draws effects or HUD itself: it emits hooks and feeds the HUD. Weapon, recoil, ability and gadget logic untouched. |
| Demo and measurement helper | `tools/studio/coreround/cp_30_demo.luau` | Scripted weapon and kit runs with the HUD on, the feed run, and a frame-time / memory / instance sampler. |

## 2. Combat HUD: what changed for readability

| Element | Before (Class Combat v1) | Now |
|---|---|---|
| Ability tiles | Three 118×46 text boxes, name and seconds | Square tiles with key cap, short glyph, state colour, cooldown cover that drains, seconds, stock pips. Four states: **ready** (white), **active** (amber, pulsing), **cooldown** (grey, number), **blocked** (purple while disrupted). |
| Ready cue | none | Tile flashes once and the `ability_ready` hook fires (placeholder chime) when a cooldown ends or stock returns. |
| Context text | none | Rampage shows `Q: SLAM` during the charge; detonators show `2 SET · HOLD`; mines show `1 ARMED`; a used-up gadget shows the regen seconds. |
| Refused use | deny sound on some paths | `ability_deny` hook on every refusal, including a gadget pressed while on cooldown. |
| Hit marker | Text ("HEAD 38") above the crosshair | Four-tick marker on the crosshair: white body, yellow head, red and larger for an elimination, purple for disrupted / resisted / immune. |
| Damage number | the last hit only | Running total on **one** target; restarts on a new target, after an elimination, or after 1 s. Can be switched off (`HudOpt damageNumbers`). |
| Damage taken | red screen flash | Flash scaled by damage plus a **direction bar** that points at the source (up to four at once). |
| Health | bar and text | Large number, bar turns red under 30 %, a trailing "ghost" shows what was just lost. |
| Ammo | `22 / 32` | Large count, amber under 25 %, red under 10 %, `LOW AMMO · R` / `EMPTY · R`, reload bar. `ui_low_ammo` hook once per magazine. |
| Teammates | none | Two plates: class, health bar, DOWN / DISRUPTED. |
| Names | account names in the kill feed | **No account name is ever drawn**: YOU, MATE 2, OPERATOR, TEAM n. |
| Scaling | fixed pixels | Scales with viewport height (0.7 to 1.3). |

Icons: the tiles use short text glyphs (HOOK, WAVE, RAM, STUN, DET, PAD, TRACK, MINE, RPG). Real icons are image
assets and need an upload approval; none requested here.

## 3. Objective HUD against the owner's decision records

Source: Gameplay Vision 2026-11-25 (vault note `02-Design/Gameplay-Vision-2026-11-25.md`, correction pass `d90ad41`),
Class Combat v1 §6 (team format), Movement v3 (frozen). The superseded fragment-extraction rules are not used anywhere.

| HUD element | Decision record says | What the HUD does | Values |
|---|---|---|---|
| Four team chips, three members | Confirmed: four teams of three | Four chips; own team marked; two teammate plates | none needed |
| Ranking with a line under second place | Confirmed: top two teams by score extract | Chips sort by score; "TOP TWO EXTRACT" line | none needed |
| Tie at the line | **Open** (tie-breaking) | Shows `TIE AT THE LINE (RULE OPEN)` and `TIE (RULE OPEN)` on the result screen. It does not pick a winner. | — |
| Score numbers | Confirmed: uploads give team score. **Open:** how much | Plain number | TEMP 1,000 per upload |
| Vault rows (LOCKED / OPENING / OPEN / EMPTY) | Confirmed: teams open vaults. **Open:** count, availability, return | Two vaults in the feed | TEMP 4 s open time |
| Core rows (CARRIED / DROPPED), carry prompt | Confirmed: teams carry energy cores | Carrier team, own-carry prompt, moving world marker | none |
| Uplink rows (UPLOADING / CONTESTED / COMPLETE) | Confirmed: deposit at uplinks; rivals contest and steal. **Open:** upload time, contest and steal rules | Progress bar in the owning team's colour; contested flashes; a steal changes the owner and keeps the progress **in this feed only** | TEMP 10 s upload |
| Simulation stability bar and phases | Confirmed: simulation collapse ends the match. **Open:** how instability progresses and when | Bar plus phase word; a countdown only when the feed provides one, labelled "(test)" | TEMP 20 s countdown |
| Result screen | Confirmed: top two extract, bottom two lose. **Open:** separate extraction sequence | EXTRACTED / LOST per team | none |
| Respawn / revive / team wipe | **Open** | Not drawn. Teammate plate shows DOWN at zero health only. | — |

The screen carries `PROTOTYPE HUD FEED · TEMPORARY TEST VALUES · NO MATCH RULES` whenever the feed is on. Every
temporary number is a `TEMP_*` constant at the top of `MatchProto.server.luau` and is used by nothing else.

## 4. Combat evaluation: three weapons, three abilities, six gadgets

Observed in this pass (scripted, solo) plus the open findings carried from earlier checkpoints. "Candidate" = an A/B
option for the owner; nothing is applied.

### Weapons

| | Kestrel (Light SMG) | Sextant (Medium AR) | Bastion (Heavy LMG) |
|---|---|---|---|
| Fire, ammo, auto-reload at empty | PASSED (32 → 0 → 32) | PASSED (20) | PASSED (70) |
| Hit confirm at 25 studs, hip | PASSED (18 of 32 confirmed, one elimination) | PASSED | PASSED |
| Recoil | Shipped set A is about 1.5 to 3 times smaller than the owner's reference clip (finding of 2026-12-03). | same | same |
| Aim after a controlled spray | Set A drags the aim 1.5 to 3.5° below the target on recovery; set D leaves 0.1 to 0.6°. | same | same |
| ADS | 0.10 s, FOV 62 | 0.12 s, FOV 54 | 0.22 s, FOV 58; the weapon covers about 75 to 80 % of the central box |
| Reload | 1.35 s; now has start and end cues | 1.3 s | 3.2 s |
| First-person handling | hands stay on through fire, reload, gadgets (PASSED at checkpoint A; re-seen here) | same | same; belt has no feed motion |
| Hit feedback | new marker, totals, low-ammo cue: PASSED | PASSED | PASSED |
| Destruction | bullets do 0 to weak walls and floors by design | same | broke a barricade in one 2.6 s burst (26 rounds fired): PASSED |

### Specializations

| | Observed | Open issue | Candidate |
|---|---|---|---|
| Grappling Hook (Light) | Tile shows READY / ATTACHED / seconds. Grapple itself not re-run in this pass: NOT TESTED here (unchanged code). | — | — |
| Shockwave (Medium) | WINDUP shown as active, then 15 s cooldown with seconds; wave hit the lane dummy for 10; second press gives the deny cue: PASSED | Prop impulse was lowered after v1 and never re-measured. Glitch is off. | none new |
| Rampage (Heavy) | CHARGE active with `Q: SLAM`; slam from the charge; 16 s cooldown; broke a weak wall: PASSED | Owner asked (v1.2a) for slam knockback to use the same height band as slam damage: recommended then, **not applied**. | C2 below |

### Gadgets

| | Observed | Open issue |
|---|---|---|
| Stun Gun | DISRUPTED marker, 18 s cooldown, deny cue while cooling: PASSED | Damage immunity on / off is an owner decision (v1 §6). |
| Remote Detonators | `1 SET · HOLD`, hold detonates, stock pips, self-damage direction bar: PASSED | — |
| Jump Pad | PLACED, cooldown, launch cue at the predicted moment: PASSED | Height (22 studs) is an owner decision (v1 §6). |
| Tracking Grenade | pulse, three targets revealed, cooldown: PASSED | Reveal through walls: wanted? (v1 §5). |
| Explosive Mine | `1 ARMED`, stock pips: PASSED. Trigger on a walking target: NOT TESTED here. | Damage 125 vs reference 145 (v1 §6). |
| RPG | launch, blast, cooldown: PASSED. One rocket left a 300-HP weak wall standing (expected: 132 damage). | The rocket and every thrown gadget take effect at the **start** of the hand clip. |

### A/B candidates prepared or proposed

| Id | Candidate | State | Touches authoritative values? |
|---|---|---|---|
| C1 | Recoil sets A (shipped) / B / C / D ("ref", matched to the owner's clip), per weapon | **Built**: G panel in Studio | No. Client recoil only; server spread unchanged. Adopting one is an owner decision. |
| C2 | Slam knockback limited to the slam damage height band | Proposed, **not built** | Yes (server knockback rule). Needs approval before I build the switch. |
| C3 | ADS time per weapon | **Built**: `tune_ads` (Studio host only) | Yes while switched on; default untouched. |
| C4 | Gadget and RPG effect at the release point of the hand clip instead of the start | Proposed, **not built** | Yes (adds a delay before the server acts). Needs approval. |
| C5 | Damage numbers on / off | **Built**: `HudOpt damageNumbers` | No. |
| C6 | View-model composition A / B / C | **Built**: key B | No. |

## 5. Results (solo Studio Play, scripted input, one client)

| Check | Result |
|---|---|
| HUD builds, no console errors in a full session (three classes, feed run) | PASSED after one fix (marker clamp on a 1-pixel viewport at start-up) |
| 28 of 33 hooks seen firing in a trace | PASSED; the other five NOT TESTED (see `COMBAT_FX_HOOKS.md`) |
| Placeholder look and sound unchanged after the move behind hooks | LIMITED: same code paths, compared by reading and by the clips; not compared frame by frame |
| Ability tiles: ready / active / cooldown / empty states for all nine items | PASSED; **blocked** NOT TESTED (needs a second player to disrupt me) |
| Ready cue fires once per cooldown | PASSED (seen in trace); low-ammo cue once per magazine: PASSED after a fix |
| Objective feed: all 16 beats change tracker, scores, call-outs, markers as intended | PASSED |
| Ranking reorders; tie at the line shown as open | PASSED |
| World markers clamp to screen edges | LIMITED (seen in stills and the clip; not measured) |
| Two or more clients, real teammates, real rival actions | **NOT TESTED** (needs the owner's approval for a multi-client session) |
| Authoritative modules unchanged | PASSED (`git diff aea4d2c -- src/ReplicatedStorage src/ServerScriptService` shows only the new `MatchProto.server.luau`) |

## 6. Performance (Studio, solo, 1264×624 viewport)

| Measure | Idle | Scripted combat (Heavy: fire, reload, RPG, mine, Rampage, slam; feed running) |
|---|---|---|
| HUD instances (`CC_Hud`) | 194 | 194 (nothing is created per frame) |
| Live effect parts | 0 | 15 |
| Workspace instances | 2,736 | 2,765 |
| Heartbeat step | 0.73 ms | 0.78 ms |
| Physics step | 0.32 ms | 0.24 ms |
| Total memory (Studio process tag) | 2,472 MB | 2,474 MB |
| Frame time | see below | see below |

**Frame time, measured in the saved Combat Polish place with Studio in the foreground (owner's OK, 2026-12-07), solo:**

| Run | Frames | Mean | Median | 95th | 99th | Worst |
|---|---|---|---|---|---|---|
| Idle, Heavy, 6 s | 368 | 16.67 ms (60 fps) | 16.65 | 19.13 | 20.32 | 21.95 ms |
| Heavy: fire, reload, RPG, mine, Rampage, slam, 16 s | 966 | 16.67 ms (60 fps) | 16.47 | 19.01 | 19.73 | 21.15 ms |
| Light: fire, reload, stun, charges + objective feed, 22 s (while recording) | 1,330 | 16.67 ms (60 fps) | 16.66 | 19.05 | 19.67 | 21.66 ms |

PASSED for this machine: the frame rate sat on the 60 fps cap in all three runs, with no frame over 22 ms. Because the
cap hides the headroom, this shows "no visible cost", not how much is spare. Multi-client, a full 12-player match and
low-end devices: NOT TESTED. (The earlier background runs throttled to 15 fps and are not valid.)

## 7. Evidence

Folder `C:\WORLD.EXE-Art\CoreRound\CombatPolish\evidence\`.

| File | Content |
|---|---|
| `video\CP_VIDEO_01_light_kestrel_weapon_and_kit.mp4` | Light: hip burst, ADS burst, empty and reload; Stun Gun, two charges, detonate, deny cue |
| `video\CP_VIDEO_02_medium_sextant_weapon_and_kit.mp4` | Medium: same weapon run; Shockwave, Tracking Grenade, Jump Pad, deny cue |
| `video\CP_VIDEO_03_heavy_bastion_weapon_and_kit.mp4` | Heavy: same weapon run; RPG, Mine, Rampage charge and slam |
| `video\CP_VIDEO_04a_objective_hud_vault_core_uplink.mp4` | Objective HUD: vault, core, upload, contest, steal, rival score |
| `video\CP_VIDEO_04b_objective_hud_collapse_and_result.mp4` | Own upload, score change, unstable, critical countdown, collapse, result screen |
| `video\CP_VIDEO_05_heavy_destruction_interactions.mp4` | Bastion on a barricade, RPG and Rampage on a weak wall |
| `video\CP_VIDEO_06_light_combat_with_objective_feed_foreground.mp4` | Foreground, 30 fps: Light weapon and kit with the objective feed running |
| `video\CP_VIDEO_07_medium_weapon_and_kit_foreground.mp4` | Foreground, 30 fps: Medium weapon and kit |
| `video\CP_VIDEO_08_heavy_weapon_and_kit_foreground.mp4` | Foreground, 30 fps: Heavy weapon and kit |
| `stills\CP_01…`, `CP_02…` | First-person HUD with hit marker; result screen with a tie at the line |

**All clips are real Play sessions with scripted input, at most 30 s each.** Clips 01 to 05 were recorded in the
background at about 10 frames per second. Clips 06 to 08 were recorded in the foreground in the saved place and are
30 frames per second, which is what the Studio capture tool writes; there is no 60 fps recording. They show order,
states and read-outs. Scripted input cannot show feel.

## 8. Character scale and hitbox comparison, independent of cosmetics

Prepared earlier today and unchanged: `C:\WORLD.EXE-Art\Characters\ModularFoundation_v1\S1_engineering\mcf_v2\`
`HITBOX_CALIBRATION_PACKAGE_2026-12-07\`. A cosmetics-free extract (bare body, head and hair only, both scales) is in
`COSMETICS_INDEPENDENT_COMPARISON.md` in that folder. Nothing is implemented. It will be re-run on Session 3's next
bodies (base layer only) when they arrive.

## 9. Not done, and why

- **Place: DONE 2026-12-07 (owner's OK).** `CombatPolish\place\WorldEXE_CoreRound_CombatPolish_v1.rbxlx` now holds
  this branch's code (58 files synced, no mismatches) and `Workspace.WORLD_EXE_MatchProto = true`. SHA-256
  `046365f4…b71a`; backup `CombatPolish_01_code_synced_046365f4_2026-12-07.rbxlx`. Test helpers are not in the file.
- **60 fps recording:** not available from the Studio capture tool (30 fps). A screen recorder would be needed.
- **Sound and VFX integration with Session 4:** interface proposed, not yet answered.
- **Abbey integration** (spawn and objective marker conventions with Session 2): not started; nothing to integrate yet.
- **Rig and deformation checks on Session 3's revised bodies:** waiting for the bodies.
- Candidates C2 and C4 are not built because they change server behaviour.

## 10. Reproduce

`node tools/studio/coreround/cr_serve.js`; in Studio (Edit) run `cr_10_sync_code.luau` with HTTP on for the call only;
set `Workspace.WORLD_EXE_MatchProto = true`; inject `wi_30_test_harness.luau` as `ReplicatedStorage.WI_TestHarness` and
`cp_30_demo.luau` as `ReplicatedStorage.CP_Demo`; Play; `local P = require(game.ReplicatedStorage.CP_Demo)`;
`P.Setup("Light")`, `P.Weapon()`, `P.Kit()`, `P.Feed(2.3)`, `P.Perf(12, fn)`. Feed keys in Studio: `[` next beat,
`]` run, `\` reset. Remove both helpers before saving.
