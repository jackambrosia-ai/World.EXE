# Three-Class Combat Prototype v1

Date: 2026-12-02 · Branch `proto/class-combat-v1` (from `proto/movement-foundation-v1` 322b4e1) · Status: **STOPPED for owner + ChatGPT review**

> **v1.1 (2026-12-02, same day): weapon recoil fidelity + focused corrections. See section 8 at the end.** Current place SHA-256 `f24060546374801f32578314450f6b94d832636075264bbc7e74bb5bb07a0296` (43 / 43 scripts). Sections 1–7 describe v1 and are kept as the record.

Place: `C:\WORLD.EXE-Art\CoreRound\ClassCombat\place\WorldEXE_CoreRound_ClassCombat_v1.rbxlx`
SHA-256 `642df23021828dbaf56ab657248496971281cb9a50a4987ebecb46904f9ccbe9`. Script parity check (`cr_40_verify_saved.js`): 42 / 42 OK, no extra scripts.

Backups (never overwritten):
- `backup\ClassCombat_00_start_from_MoveYard_7283810f_2026-12-02.rbxlx`: starting copy of the MoveYard place.
- `backup\ClassCombat_01_v1_solo_tested_2026-12-02.rbxlx`: the place right after the solo test run (`d36ab52e…`).
- `backup\ClassCombat_02_v1_final_2026-12-02.rbxlx`: same file as the saved place (`642df230…`). It adds the F4 **Reset yard** and **Reduced FX** buttons; the teleport pad and both buttons were checked in Play.

Untouched:
- MoveYard place (still `7283810f…`).
- Combat Lab.
- Blackwater Abbey, the lobby, production places and PR #23.
- Protected-files check: 9 / 9 OK.

## 1. What was built

| Kit | Weapon | Specialization (Q) | Gadget 1 (E) | Gadget 2 (F) |
|---|---|---|---|---|
| Light | SMG | Grappling Hook (v2.4 variant B, **unchanged**) | Stun Gun | Remote Detonators |
| Medium | AR (the Combat Lab carbine, copied value for value) | Shockwave | Jump Pad | Tracking Grenade |
| Heavy | LMG | Rampage (charge + slam) | Explosive Mine | RPG |

Each kit has exactly one weapon, one spec and two gadgets, with no third slot. The kits are a new preset **K** per class. Presets A and B are unchanged and still selectable from the F4 panel. The prototype only runs when `Workspace.WORLD_EXE_ClassCombat = true`.

### Shared frameworks (one system each, not one script per item)

| File | Role |
|---|---|
| `ReplicatedStorage/…/ClassKit.luau` | All tuning: health, kits, weapons, spec / gadget numbers, explosion and breakable rules. Single source of truth. |
| `ReplicatedStorage/…/CCHit.luau` | The hit model (head sphere + upper capsule + leg capsule, slide-aware), ported from the Combat Lab. Used by every weapon and blast line test. |
| `ServerScriptService/…/ClassCombat.luau` | Actor registry (players + dummies), health / regen, damage, eliminations, disruption, knockback, explosions, team-only reveals, request routing + rate bucket, lifecycle cleanup (death, respawn, class change, leave), teleport pads. |
| `ServerScriptService/…/CCWeapons.luau` | Server-authoritative shooting: ammo, reload token, cadence + rate caps, origin check, view-time rewind, server spread / bloom, muzzle line check, falloff, headshots, breakable damage, shot log. |
| `ServerScriptService/…/CCKit.luau` | Every spec and gadget, the placed / thrown / projectile objects, cooldowns, stocks and regen, cleanup. |
| `ServerScriptService/…/CCDestruct.luau` | Controlled destruction: tagged breakables (`CC_Breakable`, `CC_Kind`) with intact / damaged / broken states, per-category resistances, deterministic break and reset, client-only debris under a budget. |
| `StarterPlayerScripts/…/CCClient.luau` | Weapon input, recoil (Combat Lab method), ADS, reload, kit input, HUD, hit markers, kill feed, reveal / status highlights, all effects, Reduced Effects, Studio test hooks. |

Movement ownership stays single-writer. `Movement.luau` is still the only velocity / WalkSpeed / FOV writer:
- Rampage uses `Movement.ExternalBurst`.
- Knockback, jump pad and slam use `Movement.Impulse`.
- ADS FOV uses the `adsFov` hook.
- The server opens speed-monitor windows for these.

Disruption (Stun Gun) is separate from the Core Round stun. It blocks fire, spec and gadgets but not movement. It also blocks the grapple through MoveFoundation's server check.

### Class Test Yard (`tools/studio/coreround/cc_20_build_class_yard.luau`, idempotent)

The yard is east of the MoveYard, on ground x 520..1080, with 39 dummies and 130 breakables. The MoveYard is not modified: only one teleport pad is added beside its spawn.

Zones:
- **L (shooting lanes):** 25 / 70 / 150 studs, with a Light, Medium and Heavy dummy plus a mover at each range, a 26-high target rooftop and a firing rooftop.
- **S (Shockwave course):** dummy fan at 8 / 16 / 24, loose crates, a weak wall and a barricade.
- **J (Jump Pad area):** ledges 20 / 35 / 50 and a height pole.
- **R (Rampage course):** 150-stud lane with a weak wall, barricade, dummies and an unbreakable stop wall; slam pit with a 16-high platform and a 6-high ledge dummy.
- **B (destructible building):** two storeys with weak walls, doors, window barricades, 16 floor panels, cover panels, exterior stairs and dummies on both floors.
- **T (tracking enclosure):** walled room, inner walls, hidden and patrolling dummies.
- **M (mine / detonator zone):** corridor with chokepoints, patrols and a door.
- **V (viewpoints):** three 40-high towers and named camera markers in `ClassYard.Views`.

## 2. Provisional balance matrix

All numbers are provisional and live in `ClassKit.luau`.

| | Light | Medium | Heavy |
|---|---|---|---|
| Health | 175 | 250 | 325 |
| Regen | 7 s delay, 40 / s | same | same |
| Weapon | SMG: 18 dmg (head ×1.35), 900 RPM, 32 mag, 1.35 s reload, falloff 25→70 (to 50 %) | AR: 25 dmg (head ×1.5 = 37.5), 500 RPM, 20 mag, 1.3 s reload, falloff 70→160 (to 70 %), ADS spread 0.02°, ADS FOV 54 | LMG: 20 dmg (head ×1.4), 600 RPM, 70 mag, 3.2 s reload, falloff 50→140 (to 65 %), spin-in 2.4°→1.2° |
| Spec | Grapple v2.4 B (4–7.5 s from detach) | Shockwave: 15 s cd, 0.25 s wind-up, 26-stud 50° cone + 7-stud self radius, 10 dmg, push 62 out / 34 up, Glitch **off** | Rampage: 16 s cd; charge 44 studs/s for 1.6 s (35 dmg + push aside); slam from ≥4 high: 60→20 dmg in 13 studs, grounded targets only |
| Gadget 1 | Stun Gun: 18 s cd, 55 range, 2 s disrupt + 2 s damage immunity, 5 s re-disrupt immunity | Jump Pad: 18 s cd, 30 s life, 150 HP, launch 92 up (≈22-stud rise), horizontal capped at 40 | Explosive Mine: 2 stock (20 s regen), 1.5 s arm, 0.4 s trigger warning, 125 dmg in 10, spacing 7 |
| Gadget 2 | Remote Detonators: 2 stock (22 s regen), tap to place / hold to detonate, 115 dmg in 13, self ×0.5 | Tracking Grenade: 22 s cd, 4 pulses every 1.6 s, 24 radius, reveal 2 s, **thrower's team only** | RPG: 12 s cd, 150 studs/s, 110 + 25 direct, 12 radius, self ×0.5 |

Guards against the risks the directive named:
- **Stun Gun + Shockwave lockout chain:** Shockwave Glitch is off. Any disruption gives 5 s re-disrupt immunity. The Stun Gun target is also damage-immune while disrupted, so a stun is a disarm, not a free kill.
- **Instant kills from mines / RPG:** the highest single blast (Mine 125) is below Light's 175. Explosive damage within 0.6 s is capped at 160 total (`Explosion.ChainCap`), so two charges or a mine plus an RPG cannot one-shot a full-health Light.
- **Unbounded acceleration:**
  - Shockwave and explosions use one capped knock: 0.8 s knock immunity, max knock 55.
  - Jump Pad keeps 60 % of horizontal speed, capped at 40, with a 0.9 s reuse delay.
  - Speed-monitor windows are opened by the server, not the client.

### References

Patch notes were fetched 2026-12-02. They are inspiration only; nothing was copied.
- 12.0 (2026-10-20):
  - Light 150→175 (regen delay 7→8 s); Heavy 350→325.
  - XP-54 ammo 36→34; M60 580→600 RPM.
  - Grapple 4–7.5 s cooldown.
  - Charge 'N' Slam slam damage only hits near-ground targets.
  - Explosive Mine 120→145.
- 12.3 (2026-11-11/12): Shockwave building damage 3000→1000, cooldown 12→15 s, Glitch 2→1 s. Dev note: it "can feel very spammy".
- FAQ: Nullifier is a non-lethal stun gun. Loadout is 1 spec, 1 weapon, 3 gadgets.

Our differences:
- 2 gadgets, by owner decision.
- Medium at 250 (no reference number found).
- Mine at 125, not 145, because of the no-instant-kill rule.
- Glitch off, because of the lockout rule.

## 3. Results (solo, Studio Play, 1 player)

| Test | Result | Measured |
|---|---|---|
| SMG body hits at 25 | **PASSED** | 7 shots, all BODY, 18 dmg each (Medium dummy 250 → 124) |
| Fire cadence | **PASSED** after a fix | Frame-rounded 554 RPM (LMG) before; exact 600.1 RPM after the cadence accumulator |
| AR = Combat Lab carbine | **PASSED** | 3 ADS headshots at 25 = 38 each (37.5), Light dummy 175 → 63; ADS FOV 54 |
| Headshot detection (SMG hip) | LIMITED | Hip spread (1.6°) scattered the test shot to BODY; headshots were verified with the AR and seen on the LMG (17 / 36) |
| LMG spin-in | **PASSED** after a fix | Before: cone stayed 2.4° (recovery cancelled it between shots). After: 2.4 → 2.15 → 1.9 → 1.65 → 1.39 → 1.2° over ~25 shots; 30 / 40 hits at 70 |
| Reload | **PASSED** | LMG emptied 70 → auto-reload → 70 |
| Stun Gun | **PASSED** | DISRUPTED marker; follow-up shots showed IMMUNE; cooldown 18 s in the HUD; the 2 s duration was checked in code but the client-read remaining time was skewed by test timing (LIMITED) |
| Remote Detonators | **PASSED** | Placed 2, held to detonate: Light 175→110, Medium 250→128 (two charges), Heavy 325→260; self at ~10 studs 175→134 (×0.5) |
| Shockwave | **PASSED** | Cone + self radius hit 7 dummies for 10; the 70° wide dummy was not hit; dummies pushed 13–20 studs; cooldown shown |
| Shockwave props | **FAILED → tuned** | 3-stud crates flew ~100 studs at PropImpulse 140; lowered to 60 (not re-measured) |
| Jump Pad | **PASSED** | Placed, armed, launch vy 88.7, feet rise ≈22 studs (reaches the 20 ledge, not 35) |
| Tracking Grenade | **PASSED** | Thrown at 30° into the enclosure, landed inside, revealed 2 dummies from the first pulse, team-only highlights |
| Rampage charge | **PASSED** after 2 fixes | Before: stopped dead on the first dummy with no damage. Fix 1 (client): characters no longer end the charge. Fix 2 (server): hits push the target aside out of the lane. After: full 1.6 s, 62 studs, weak wall broken, first dummy 35 dmg. The course was moved inside the 62-stud reach (not re-run) |
| Rampage slam | **PASSED** | From the 16 platform: dummy 8 away −35, 12 away −24, 13.6 away (outside 13) untouched; the 6-high ledge case was NOT TESTED |
| Explosive Mine | **PASSED** | Armed, second mine within 7 refused, trigger warning 0.38 s, 95 dmg to the dummy, no owner damage |
| RPG vs building | **PASSED** | One rocket broke a weak-wall bay and the barricade above it and damaged a third panel; cooldown refusal shown |
| Breakable reset | **PASSED** | `Reset` restored all 130 to intact |
| Grapple v2.4 B regression | **PASSED** | Fired at the 35 ledge: extending → attached, pulled to y≈33, cooldown ≈4 s after detach, HUD synced |
| Sprint / slide regression | **PASSED** | Sprint 21.3 / 21.9 / 20.8 (Light / Medium / Heavy) vs WalkSpeed 23 / 22 / 20.9; slide peaks 32.6 / 21.6 / 30.5 |
| Unexplained speed dip | LIMITED | One-sample dip to 3.9 studs/s during scripted sprints near x 1050; it also happens on preset A, so not from this prototype |
| Dash, vault, wall-run regression | NOT TESTED | Modules unchanged; K presets have no dash |
| Multiplayer (hit registration under latency, reveal privacy across teams, knock on a real 2nd player, grapple 2-client) | **NOT TESTED** | Deferred; needs the owner to start Server + 2 Clients and approve |
| Teleport pads | **PASSED** | MoveYard green pad → class yard arrival (800, 3.5, 234) |
| Console | **PASSED** | No errors after the nil-Humanoid guard fix |

## 4. Strengths

- One framework, one tuning table, one hit model. Adding an item is a table entry plus a handler.
- Everything that matters is server-side: hits, ammo, cooldowns, gadget objects, blasts, destruction, reveals and status. The client only predicts presentation.
- No second velocity writer. Rampage, knockback, pads and slam all go through Movement, so grapple, slide and dash ownership is intact.
- Controlled destruction is deterministic and resettable. Debris is client-only and budgeted (60 pieces).
- The lockout and one-shot risks have explicit, numeric guards.

## 5. Weaknesses / open issues

- **No visible weapon models.** Muzzle effects come from the chest; first-person arms do not hold a gun.
- Placeholder sounds (pitched built-in files) and simple neon effects.
- Bullets do not rewind breakables (structure state is current-time).
- Explosion line-of-sight uses one ray to the nearest body point, so thin cover can block a blast completely.
- Reveal goes through walls by design (sonar-style). Is that wanted?
- A class change refills health. Mid-fight class switching should be gated in a real round.
- The Shockwave prop impulse and the moved Rampage course were changed after the run and not re-measured.
- Studio frame rate during the MCP tests was about 15 fps. Timing numbers are server-log based where possible.
- Dummy diagnostic labels (Core Round's meter / stuns text) overlap at range. Max distance was reduced to 35.

## 6. Open decisions for the owner

1. **Team structure (resolved in v1.1, documentation only).** The owner-approved 2026-11-25 gameplay vision is current: **four teams of three**, vault / core / uplink cash-out, guardians not primary. The older "four teams of two, fragments, guardians" text came from the v1 directive and is superseded. Nothing in this prototype builds teams or round objectives.
2. Stun Gun damage immunity (on now) vs no immunity (`DamageImmuneSeconds = 0`).
3. Shockwave Glitch: off (now) or 1 s like the reference.
4. Jump Pad height: about 22 studs reaches one storey plus a ledge. Should it reach the second storey (≈35)?
5. Mine damage 125 vs the reference 145, which conflicts with the no-instant-kill rule against Light.

## 7. Files changed

- **New:** ClassKit, CCHit, ClassCombat, CCWeapons, CCKit, CCDestruct, CCClient, `cc_20_build_class_yard.luau`, this doc, `CLASS_COMBAT_V1_OWNER_TEST.md`.
- **Edited (additive, gated):**
  - CoreConfig: gate.
  - MoveKits: items + preset K.
  - MoveFoundation: default preset K when gated.
  - DevPanel: K button.
  - CoreRound.server: hooks, routing, update, speed window.
  - Movement: combat hooks, ExternalBurst, Impulse.
  - Fx: sounds, `Fx.Play`.
  - MoveInput: gadget release events.
  - MoveFoundationClient: CCClient wiring.

Grapple, slide and dash tuning was not changed.

---

## 8. v1.1: weapon recoil fidelity and focused corrections (2026-12-02)

Status: **STOPPED for owner + ChatGPT review.** Draft PR #27 stays draft. Nothing merged. Solo Studio Play only; no multiplayer.

### 8.1 Place, parity, backups

| Item | Value |
|---|---|
| Place | `C:\WORLD.EXE-Art\CoreRound\ClassCombat\place\WorldEXE_CoreRound_ClassCombat_v1.rbxlx` (file name kept) |
| SHA-256 (saved bytes) | `f24060546374801f32578314450f6b94d832636075264bbc7e74bb5bb07a0296`, 5,242,524 bytes |
| Script parity (`cr_40_verify_saved.js` on the saved file) | **43 / 43 OK**, no extra scripts (new: `CCViewModel`) |
| Old v1 checkpoint | `backup\ClassCombat_03_v11_start_642df230_2026-12-02.rbxlx` = v1 (`642df230…`, same as backup 02) |
| New v1.1 checkpoint | `backup\ClassCombat_04_v11_final_f2406054_2026-12-02.rbxlx` (`f2406054…`) |
| Leftover test objects / `CoreTune_*` attributes in the saved file | none |
| Protected-files check | 9 / 9 OK |

### 8.2 Reference footage (intake verification)

Owner handoff ZIP `WORLD_EXE_ClassCombat_v11_Claude_Handoff.zip`. All five files matched the ZIP's `SHA256SUMS.txt`. The videos are new intake (not in the vault register). Private copies and frame sheets are kept in `C:\WORLD.EXE-Art\Knowledge-Intake\20261202-combat-v11-weapon-footage\`; no frames are in the repo or the vault.

| File | SHA-256 | Match | Format |
|---|---|---|---|
| `Light_XP54_Grapple_Nullifier_Breach.mp4` | `2941d6070004dca28315f9c02c8d423bf0b49e16b24f4553cf7862cf5d2d2c92` | OK | 1280×720, 60 fps container (≈30 unique fps; the 240 fps source is not claimed), 106.9 s |
| `Medium_FCAR_Shockwave_JumpPad_Sonar.mp4` | `96d10443d2db4151569b4a37388f3244eed1ddff202ed404b9b1f60b93704b8c` | OK | 1280×720 / 60, 69.4 s |
| `Heavy_M60_ChargeSlam_Mine_RPG.mp4` | `4066d459cd304bd9418185e436268445297afaec8a5bcd1b4c858626dd5cb4d3` | OK | 1280×720 / 60, 116.0 s |
| `CLAUDE_DIRECTIVE.md` | `29ecd749c18ab20cafdd6a782c2fa7f8b753164e72d95489daa5d31939b7b5ba` | OK | |
| `READ_ME_FIRST.md` | `36130b6265ff1b2ebbefd53e956f7c296072da4cd20ab2022492fbd838fb0d72` | OK | |

Method:
- Headless Blender frame sheets (1 fps overview, 0.1 s dense windows).
- Phase-correlation camera tracking on the left/right screen strips (away from the sight and HUD).

The tracked motion is the **camera = recoil + the player's mouse correction together**. These cannot be separated, so no exact recoil numbers are claimed. Pixel figures are relative only, because the in-game FOV and zoom are unknown.

| Weapon | What can be seen (measured where marked) | What cannot be isolated |
|---|---|---|
| XP-54 (scope) | Small quick jitter of the scope housing per shot that settles almost at once; the aim stays on the dummy. Track (low confidence, plain backdrop): the camera moves down ~35 px and right ~25 px over a 1.5 s burst = the player pulling down against a small climb. | True climb rate; hip pattern |
| FCAR (holo) | The red dot stays on the chest; the sight housing dips and returns each shot (weapon-model kick); the aim point barely climbs. Track unreliable on white walls. | Any numeric pattern (already covered by the owner's own Lab wall spray, 2026-11-30) |
| M60 (iron) | **Measured (good track):** first shot +7 px, then a steady near-linear climb of ~3–5 px per unique frame (~85 px/s, ~170 px in 2.5 s) with only a small sideways drift (< 20 px, under 1/8 of the climb), then levelling (compensation or end of burst). The slow side-to-side **sway is the weapon in the frame**, not the aim. | Climb in degrees; stabilisation vs. player compensation |

Main finding: in all three, most of the visible "recoil" is the **gun model moving** (kick, dip, sway) while the aim point moves little. v1 had no first-person gun, so that cue was missing entirely.

### 8.3 Recoil engine changes (`CCClient.luau`, `ClassKit.luau`, new `CCViewModel.luau`)

The v1 port of the Combat Lab recoil had dropped four Lab features: firstShot scale, the overlay cap (`max`), the Lab yaw kick (v1 used `kick × 0.3`), and the per-weapon recover fraction (v1 used a fixed 0.75). It also used a fixed airborne scale of 1.2 where the Lab used 1.0. v1.1 restores them as per-weapon fields.

Recoil now has four separate parts, each configured per weapon in `ClassKit` `recoil`:

| Part | Fields | Notes |
|---|---|---|
| **Kick** (transient spring) | `kick`, `yawKick`, `firstShot`, `max`, `returnRate` | Critically damped, sub-stepped at 240 Hz → frame-rate independent |
| **Persistent displacement** (climb pattern) | `pattern`, `hipScale`, `adsScale`, `patternReset`, `airScale` | Applied once per shot before the camera update |
| **Recovery** | `recover` (fraction), `recoverRate`, `recoverDelay`, `owedCap` | Pulls back part of the climb after the pause |
| **Spread** | `ClassKit` `spread` | Server-side, **unchanged** |

Engineering rules:
- **No snaps.** Respawn and weapon/class change call `recoilClear()`: they take the current kick out of the camera once and reset climb, recovery, pattern index and the gun-proxy springs.
- **Server authority unchanged.** The client recoil only moves the camera; the server still validates origin and cadence and applies spread and damage.
- **One writer each.** No new velocity or FOV writer.

**Temporary first-person weapon proxy (`CCViewModel.luau`).**
- Three native-part silhouettes: SMG ring scope, AR holo window with a dot, LMG iron sight.
- First person only. Parented to the camera; moves only its own parts, after the camera update.
- Per-weapon `recoil.model`: back / up / side / roll springs, plus a slow sway for the LMG while firing.
- The hip crosshair hides while aiming down the proxy sight.
- It is a test proxy, not a production model. It is hidden when a weapon has no `model` table (that is how v1 is reproduced in A/B).

### 8.4 Per-weapon parameter diff and reasons

| Weapon | Field | v1 | v1.1 | Reason |
|---|---|---|---|---|
| SMG | yaw pattern | square zig-zag ±0.07 every 2 shots | smooth deterministic wander (two slow sines, about ±0.6°) + 0.012 right bias | Directive: avoid artificial left/right oscillation and random chaos |
| SMG | climb | 0.16 ×6 then 0.12 | 0.13 ×5 then 0.10 | Small quick climb, controllable mobile bursts (XP-54: small jitter, aim holds) |
| SMG | kick / yawKick / firstShot / max | 0.08 / (kick × 0.3) / – / – | 0.07 / 0.03 / 0.6 / 1.6 | Small responsive first shot, no excessive shake |
| SMG | recover / recoverRate / delay | 0.75 / 6 / 0.15 | 0.7 / 8 / 0.12 | Fast reset between bursts |
| SMG, AR, LMG | airborne scale | 1.2 | 1.0 | Lab value |
| AR | pattern, kick, returnRate, recover rate / delay, ADS / hip scale | Lab | **unchanged** | Preserve the owner-measured Lab carbine |
| AR | firstShot / max / yawKick / recover | missing / missing / 0.036 / 0.75 | 0.4 / 2.5 / 0.024 / 0.75 | Restores the Lab AlphaFeel values the v1 port dropped |
| LMG | climb | 0.22 ×10 then 0.10 (linear ~1°/s for the whole belt) | 0.30 ×4, 0.15 ×8, then 0.055 | Heavy initial response, then controllable sustained fire |
| LMG | yaw | `sin(i/6) × 0.12` per shot (synthetic sine) | 0.03 right ×12, then 0.008 | The footage shows under 1/8 sideways drift; the sway moved to the gun proxy (directive: no synthetic sinusoidal sway unless justified) |
| LMG | kick / firstShot / max / returnRate | 0.18 / – / – / 16 | 0.11 / 2.4 / 2.2 / 12 | Big first kick, heavier and slower spring |
| LMG | recover / recoverRate / delay / owedCap | 0.75 / 5 / 0.25 / 6 | 0.65 / 3.5 / 0.35 / 8 | Slow, weighty recovery without leaving several degrees behind |
| All | `model` (gun proxy) | none | SMG back 0.045, up 1.1°, roll 0.9°; AR back 0.07, up 1.8°, roll 1.1°; LMG back 0.1, up 1.4°, roll 0.6° + sway 0.025 at 0.4 Hz | The cue the footage shows |

Unchanged: damage, RPM, magazine, reload, spread and spin-in (LMG 2.4°→1.2°), ADS FOV and times.

### 8.5 Measured spray and recovery (matched A/B)

Harness:
- Same build. v1 is reproduced exactly by swapping the v1 recoil tables in (`CC Recoil` test op); the engine's defaults reproduce the v1 behaviour.
- Same spot (800, 5, 200), camera level, aim held fixed, full magazine, reload before each run.
- Camera pitch/yaw sampled every frame after the camera update.
- Degrees: +up, +right.
- first5 = offset at the 5th shot.
- centroid / disp = mean and RMS spread of the aim offset during the spray.
- rec x = offset x seconds after the last shot.
- Studio ran at **15 fps** for these runs; see 8.6 for the frame-rate check.

| Run | first5 up / right | peak climb | yaw range | centroid up / right | disp | at last shot | rec 0.25 | rec 0.5 | rec 1.0 |
|---|---|---|---|---|---|---|---|---|---|
| SMG v1 ADS | 1.12 / −0.06 | 4.11 | −0.06…0.08 | 2.30 / 0.00 | 1.10 | 4.09 | 2.88 | 1.68 | 1.02 |
| SMG v1.1 ADS | 0.78 / 0.30 | **3.38** | −0.50…0.74 (smooth) | 1.82 / 0.12 | 0.99 | 3.36 | 1.22 | **1.01** | 1.01 |
| SMG v1 hip | 1.26 / −0.01 | 5.16 | −0.09…0.10 | 2.83 / 0.00 | 1.43 | 5.16 | 3.90 | 2.30 | 1.28 |
| SMG v1.1 hip | 1.11 / 0.45 | 4.24 | −0.62…0.93 | 2.29 / 0.15 | 1.24 | 4.20 | 2.05 | 1.26 | 1.26 |
| SMG ADS moving, v1 → v1.1 | 0.99 → 0.78 | 4.11 → 3.38 | as still | 2.24 → 1.82 | 1.14 → 0.99 | | | | |
| AR v1 ADS | 2.47 / 0.61 | 6.94 | 0…2.87 | 4.34 / 1.88 | 2.26 | 6.91 | 5.96 | 4.09 | 1.72 |
| AR v1.1 ADS | 2.47 / 0.60 | 6.94 | 0…2.87 | 4.30 / 1.86 | 2.27 | 6.91 | 5.48 | 4.09 | 1.72 |
| AR hip, v1 → v1.1 | 3.97 → 3.12 (sampling phase) | 8.75 → 8.75 | 0…3.59 | 5.59 → 5.50 | 2.75 → 2.74 | 8.67 | 7.21 | 5.35 → 5.81 | 2.61 |
| LMG v1 ADS | 1.20 / 0.30 | 8.41 | 0…1.46 | 4.81 / 0.77 | 2.19 | 8.32 | 7.54 | 6.53 | 3.87 (rest 2.20) |
| LMG v1.1 ADS | 1.68 / 0.17 | **5.76** | 0.07…0.83 | 3.73 / 0.53 | **1.29** | 5.72 | 5.61 | 4.89 | 3.02 (rest 1.96) |
| LMG v1 hip | 1.71 / 0.41 | 11.78 | 0…2.04 | 6.79 / 1.09 | 3.05 | 11.66 | 10.82 | 9.81 | 7.14 (rest 5.48) |
| LMG v1.1 hip | 2.35 / 0.24 | **8.03** | 0.10…1.16 | 5.29 / 0.75 | **1.77** | 8.03 | 7.86 | 6.89 | 5.26 (rest **2.74**) |

Reading:
- **SMG:** lower peak, the zig-zag is replaced by a smooth wander, and it recovers to its rest offset within 0.5 s (v1 ≈ 1 s).
- **AR:** view path identical to v1 / Lab (6.9° up, 2.9° right over 20 rounds). It now has a visible model kick.
- **LMG:** a stronger first-shot response (first5 1.68 vs 1.20), then a much flatter sustained spray. Dispersion falls 40 %, the hip rest offset halves, and recovery stays slow.
- Moving made no difference in either version (only airborne scales recoil).

### 8.6 Frame-rate, drift and snap checks

| Check | Result | Measured |
|---|---|---|
| Reduced frame rate (forced ~9 fps vs 15 fps, same runs) | **PASSED** | Peak / rest: AR 6.92 / 1.72 vs 6.96 / 1.72; SMG 3.36 / 1.01 vs 3.38 / 1.01; LMG 5.70 / 1.96 vs 5.76 / 1.96. No drift (identical rest offsets). |
| 60 vs ~30 Hz | LIMITED | Studio drops to 15 fps whenever its window is not focused, so 60 fps could not be held for the recoil runs; 15 vs 9 fps was used instead. |
| ADS cancel / reload / class switch mid-spray | **PASSED** | Largest per-frame camera step within 0.3 s after the event is at or below the normal firing step (AR: 0.40 / 0.48 / 0.04° vs 1.28°; LMG ADS cancel 0.51 vs 0.57°; SMG reload 0.54° = the normal 8°/s recovery at 15 fps) |
| Respawn mid-spray | **PASSED** | Recoil state cleared (owed 0, kick 0, pattern 0); the only camera change is Roblox's normal respawn camera |
| Console | **PASSED** | No errors or warnings in any run |

### 8.7 Corrections and regression

| # | Test | Result | Measured |
|---|---|---|---|
| 1–3 | SMG / AR / LMG before vs after | **PASSED** | Table 8.5; clips in 8.8 |
| 4 | Server shot / damage | **PASSED** | Server shot log: SMG 18 body / 24.3 head; AR and LMG unchanged; all damage server-side |
| 5 | Cadence (server timestamps, full magazine) | **PASSED** | SMG 32 shots 893 RPM (900; −0.8 % frame quantisation at 15 fps); AR 20 shots 499.2 (500); LMG 70 shots 598.6 (600) |
| 5 | Reload (request → refill) | **PASSED** | SMG 1.37 s (1.35), AR 1.32 s (1.3), LMG 3.22 s (3.2); auto-reload on empty refilled all three |
| 6 | Grapple v2.4 B | **PASSED** | Attached, pulled up, released; cooldown 6.6 s from detach (within the 4–7.5 s B range); HUD showed the same. The no-grapple glass correctly refused two aim lines. |
| 7 | Shockwave props (PropImpulse 60) | **PASSED, bounded** | Crates of mass 0.7 / 5.6 / 18.9 / 81 / 87.5 (sizes 1, 2, 3, 3 dense, 5) all moved **24.0 studs** and stopped (v1 at 140: ~100). The push is a fixed velocity change, so mass does not matter (owner decision, 8.10). |
| 8a | Rampage, relocated course, from the start line | **FAILED → fixed → PASSED** | Before: the charge stalled ~0.2 s on each dummy (pushing until the server's knock moved it), reach 55 studs, barricade not reached. Fix (client, local only): a body hit during the charge stops colliding for 0.6 s, then is restored. After: reach **62.5 studs**, no stalls, Charge_30 and Charge_50 hit for 35 each, weak wall and barricade broken, Charge_100 (reach marker) untouched, ended by duration. Collision restored on every dummy afterwards. |
| 8b | Rampage end collision | **PASSED** | Started 42 studs from the unbreakable wall: hit Charge_100 on the way, stopped at the wall after 0.93 s (root z 69.7, wall face 68), speed 0, normal Running state, server `rampage_end` logged |
| 8c | Elevated slam | **FAILED → fixed → PASSED** | Defect: the band compared the target ROOT with the slammer's FEET with +3 on both sides, so targets up to 10.5 studs below passed. A slam on the 6-high ledge damaged the two ground dummies under it (24, 34). Fix: feet vs feet, symmetric 4.5 band. After: the ledge slam hits only the ledge dummy (52); a ground slam hits the three ground dummies (55 / 42 / 23 by distance) and not the ledge dummy. |
| 8c | Slam knockback | Checked, not changed | Knockback uses line of sight only, no height band: a ground slam pushed the ledge dummy 6 above (no damage). Owner decision, 8.10. |
| 9 | Launch speed window | **FAILED (v1 code) → fixed → PASSED** | Each launch is its own window; the monitor allows the largest cap among windows still open; each cap ends at its own expiry. (1) single 60/50 for 1 s: open, gone after 1.1 s. (2) 90/80 then an overlapping 40/30: 90/80, then 40/30 after the strong one expires, then none. (3) 35/25 after a 95/90 expired: 35/25 only. (4) back to normal caps. Normal caps not loosened. |
| 10 | Dash / vault / wall-run | **PASSED** | Dash (preset A Medium / Heavy): ~26-stud dash on top of the walk. Vault walls 3 and 3.5: vaulted and crossed. Wall-run on the tower: wallrun2 entered at 17.8, 16 studs along, rose 5.5, exited at the edge. |
| 11 | Stun Gun (server timestamps) | **PASSED** | Server `disrupt` at t₀; disruption and immunity both off 2.03 s later (0.05 s sampling); the client's remaining time hits zero exactly at t₀ + 2.000. No clock skew: the v1 "LIMITED" was test timing, nothing to correct. |
| D | SMG headshot (hitbox vs spread) | **PASSED** | Same fixed aim at the head of a 25-stud dummy: ADS (0.3° cone) 12 / 12 HEAD at 24.3; hip (1.6° cone) 9 HEAD, 2 BODY, 1 miss. The v1 body result was spread. No hitbox change. |
| F | ~3.9 studs/s sprint dip | LIMITED (documented, not changed) | Repeatable only under scripted input: with `Humanoid:Move` from a test script, `MoveDirection` reads 0 on every 4th frame (15 Hz), and speed dips to 0.7–5 then recovers. It also happens with Roblox's default controls disabled, on one flat ground part, with WalkSpeed steady at 23. No project code calls `Humanoid:Move` or the control module. It looks like a test-harness artefact; real keyboard input cannot be tested through MCP. Global movement not changed (directive). |
| G | HUD | **PASSED** | Hip crosshair hidden while aiming down the proxy sight (it overlapped the sight). No stale status in the stun test. The v1 dummy-label overlap at range is unchanged. |
| — | Multiplayer | **NOT TESTED** | Owner-deferred: PvP hit registration, team-only reveals across teams, knockback on another player, grapple two-client. |

### 8.8 Before / after firing clips

Each clip shows: v1 recoil first (no gun proxy), then v1.1 (gun proxy).
- Same spot and the same aim, ADS.
- Recorded with Studio's capture at 15 fps.
- The capture is a centre crop of the viewport, the same for both halves.

The on-screen label did not appear in the capture.

| Clip | SHA-256 |
|---|---|
| `C:\WORLD.EXE-Art\CoreRound\ClassCombat\evidence\v11\v11_SMG_before_after.mp4` (2.2 s sprays) | `cc60067c55ad53a4950dd2aac3b9c1a90acc7a62895560d59f11b51710fcbb06` |
| `…\v11_AR_before_after.mp4` (full 20 rounds) | `b028f00be8839a6014592e72b9020f3617c0b567c265514e4d0a387e74382dcd` |
| `…\v11_LMG_before_after.mp4` (3.5 s sprays) | `33e0ae59066705a0d8fdfba4cf5cc4859cc1cd16a59464ea0dc4d4d73e79662e` |

### 8.9 Short technical / visual review

- The biggest gain is the gun proxy. It carries the per-shot jolt the footage shows, so the view itself can stay calmer. It is crude: grey blocks, no hands, no muzzle position, and the LMG receiver fills the lower centre in ADS.
- SMG wander is deterministic (the same every spray) and smooth. Whether ±0.6° sideways is right is a feel call.
- AR view recoil is intentionally identical to the Lab. Only the proxy kick is new.
- LMG first-shot kick in the *view* is still small (≈0.2° spring). The "heavy" first response comes mostly from the early climb steps and the proxy kick. Raising `firstShot` is a one-number change if more is wanted.

### 8.10 Unresolved / owner decisions

1. Shockwave props move the same distance regardless of mass (fixed velocity change, 24 studs at 60). Keep, or scale by mass?
2. Slam knockback has no height band (line of sight only). Should targets outside the damage band still be pushed?
3. Gun proxy size and pose (temporary). Is the ADS sight size right; should the hip pose sit lower?
4. SMG sideways wander amount; LMG first-kick strength.
5. 60 fps recoil runs could not be held in Studio (15 fps when unfocused). The 15 vs 9 fps check passed.
6. Sprint dip: a manual keyboard sprint by the owner would confirm it is harness-only.
7. Multiplayer session still needs the owner's approval.

### 8.11 Files changed in v1.1

- **New:** `StarterPlayerScripts/…/CCViewModel.luau` (temporary FP weapon proxy).
- **ClassKit:** SMG / AR / LMG `recoil` tables (see 8.4).
- **CCClient:**
  - recoil engine fields, `recoilClear` on respawn and weapon change;
  - proxy wiring;
  - crosshair hide in ADS;
  - Rampage local pass-through;
  - test ops `Recoil` and State `kickP` / `kickY` / `vm`.
- **ClassCombat:**
  - launch speed windows (`launches` list, `OpenLaunch`, `LaunchCaps`, `SpeedWindow`);
  - test op `Launch`.
- **CCKit:** slam grounded band (feet vs feet).

Grapple, slide, dash, damage, HP, RPM, magazines, stun 2 s / immunity, Glitch off, Jump Pad height, Mine 125 and explosive caps were not changed.

## 9. v1.2: comprehensive gameplay testing and recorded visual review (2026-12-02)

Status: **STOPPED for owner + ChatGPT review.** Draft PR #27 stays draft. Nothing merged.

### 9.1 What was done

- **Recordings.** All three classes were recorded in Studio Play (solo):
  - weapons, specializations, gadgets, recoil and movement interactions;
  - five H.264 videos: VIDEO_01 Light, 02 Medium, 03 Heavy, 04 Recoil comparison, 05 Ability interactions.
- **Multiplayer.** VIDEO_06 is deferred to the end on owner instruction. See the evidence package.
- **Evidence package.** `WORLD_EXE_ClassCombat_v12_VisualReview/` (outside the repo):
  - README_FIRST.md, TEST_RESULTS.md, RECOIL_COMPARISON.md;
  - the videos and SHA256SUMS.txt.

### 9.2 Defects fixed (presentation / timing only; no balance values touched)

| # | Defect (reproduced, recorded before + after) | Fix | File |
|---|---|---|---|
| 1 | First-person muzzle flash spawned at the third-person gun (at the camera), covering about half the screen each shot | Flash and tracer start at the FP proxy's barrel tip, scaled to the proxy | `CCClient.luau`, `CCViewModel.luau` (`VM.Muzzle`) |
| 2 | Airborne slam pressed about 0.1 s after stepping off a ledge was refused by the server (`too_low`: the replicated position still read grounded) | The server re-checks up to 4 × 0.05 s before refusing; the same airborne + height rule decides | `CCKit.luau` (`rampage`, slam branch) |
| 3 | Dying while ADS + firing kept the ADS zoom, the held trigger and the FP proxy on screen for the whole respawn wait | On `Humanoid.Died`: trigger off, ADS off, recoil cleared; the proxy is hidden while dead | `CCClient.luau`, `CCViewModel.luau` |

### 9.3 Known issues 1–9: outcome

| # | Issue | Outcome |
|---|---|---|
| 1 | Shockwave pushes crates equally | Confirmed as written. A fixed +60 st/s change: a 6-stud crate (mass 76) and a 1.5-stud crate (mass 1) both moved about 22.5 studs. Owner decision; not changed. |
| 2 | Slam knockback across elevations | Damage band works: the ledge dummy took no damage. Knockback still has no height band (8c). Owner decision; not changed. |
| 3 | Stun damage-immunity communication | Works as designed: IMMUNE markers during the 2 s window, then damage lands. Owner decision. |
| 4 | Jump Pad ~22-stud rise | Confirmed: peak root y 25.0. The 20-stud ledge is reachable; 35 and 50 are not. Tuning; not changed. |
| 5 | SMG horizontal wander | About 1.25° slow deterministic wander in a 1.8 s ADS spray (v1: 0.15°). Owner decision. |
| 6 | LMG first-shot kick | 5-shot ADS burst climbs 1.52°; a 3 s spray climbs 3.56° (v1: 4.41°). Owner decision. |
| 7 | Proxy gun obscuring targets | Visible in VIDEO_04. Temporary proxy; noted for the final models. |
| 8 | Manual sprint dip | Not reproduced with real key events (W + LeftShift through Studio input): 22.0 st/s held for 241 frames, minimum 21.6. The v1.1 dip was a scripted-input artefact. |
| 9 | Leftovers after switch / reload / death / respawn | Switch and reload: clean. Death: defect 3 above, fixed. Respawn: clean. |

### 9.4 Place, parity, backups

| Item | Value |
|---|---|
| Place | `C:\WORLD.EXE-Art\CoreRound\ClassCombat\place\WorldEXE_CoreRound_ClassCombat_v1.rbxlx` |
| SHA-256 | `9094d48a64e1df4e39a12e0db5026c1fc43352293cfd280d34f9c624bf6f1a03`, 5,244,580 bytes |
| Script parity (`cr_40_verify_saved.js`) | **43 / 43 OK**, no extra scripts |
| v1.1 checkpoint (kept) | `backup\ClassCombat_04_v11_final_f2406054_2026-12-02.rbxlx` |
| New v1.2 checkpoint | `backup\ClassCombat_05_v12_visualreview_9094d48a_2026-12-02.rbxlx` |
| Test fixtures / `CoreTune_*` attributes in the saved file | none (recording helpers lived only in the Play session) |
| Protected-files check | 9 / 9 OK |

Grapple, slide, dash, damage, HP, RPM, magazines, recoil tables, cooldowns and all ability tuning were not changed.

### 9.5 Multiplayer verification (local Studio Server + 2 Clients, VIDEO_06)

The owner started the session. Teams (P1 Blue, P2 Red), a teleport helper and a server-truth overlay existed in that Play session only; nothing was saved and no code changed. Both clients ran at about 15 fps (server + 2 clients + edit Studio + OBS on one PC), so smoothness is LIMITED; results come from the server log and position trackers on the server and both clients.

| Test | Result | Evidence |
|---|---|---|
| PvP hits, body vs head | PASSED | AR at 25.4 studs: body 25, head 37.5 |
| Death + equipment cleanup | PASSED | Jump Pad removed on death; ADS / trigger / proxy cleared; clean respawn |
| Shockwave knockback replication | PASSED | 10 dmg; P2 displaced 12.22 studs on server, P2 client and P1 client |
| Stun Gun disrupt + immunity | PASSED | 6 hits logged IMMUNE, damage from +1.93 s; P2 Shockwave refused "disrupted", accepted at +2.11 s |
| Rampage vs player, 0.6 s pass-through vs wall | PASSED | One hit per target; P1 pinned at the wall: no passage (< 0.1 stud contact overlap); server and clients agree within 0.01 stud |
| Tracking Grenade team visibility | PASSED | Thrower 3-4 outlines; enemy 0 outlines + SCANNED warning; teammate 3 outlines |
| Grapple with two clients | PASSED | Same final position on the other client |
| Slam on a real player | NOT TESTED | Charge only |

## 10. v1.2a: focused safety, presentation and real-player slam closeout (2026-12-03)

Scope: owner-approved v1.2a directive. Code commit `b7fe6d3` (from `db321d8`). No damage, recoil, RPM, magazine, falloff, health, movement, cooldown, Stun Gun, Jump Pad, Mine or Shockwave values were changed. SlamMinHeight is unchanged (4).

### 10.1 Changes (`CCKit.luau`, `CCClient.luau`, `CCViewModel.luau`)

1. **Server-owned slam re-check.** The client's `payload.grace` is no longer read. A slam request refused only because the server does not yet see the player airborne starts a server-owned re-check (`a.k.slamRetry`): at most 4 checks, 0.05 s apart, inside a 0.25 s window. Each check re-validates: same kit session, still alive, not disrupted, still Rampage, not busy, off cooldown, airborne and high enough. It is cancelled (and the client gets a `slam_cancelled_<why>` refusal) by death, respawn, class change (`K.Cleanup`), disruption (`K.OnDisrupted`) or any newer ability / gadget request (`K.Handle`, "superseded"). Only one re-check can exist per player; no unbounded callbacks.
2. **Stun Gun first-person flare.** The `stun_beam` event now names its target. For the shooter in first person the beam starts at the proxy barrel tip (width 0.06) and the end burst is smaller (1.5). On the target's own screen the beam stops 3 studs short and no burst is drawn. Third-person observers are unchanged. Mechanics (2 s disrupt, 2 s immunity) unchanged.
3. **Proxy sights.** Thinner, wider sight frames; body / barrel / magazine moved lower; the LMG front post's tip sits just below the aim point. Sight centre, ADS pose and recoil motion unchanged (sight centre offset measured 0.0, 0.0 px for all three).

### 10.2 Solo validation (Studio Play)

| Test | Result | Label |
|---|---|---|
| Grounded slam requests with grace −1000, 1e9, "abc", a table, −0.5 + fake tries/expires | each: exactly 4 server checks, then `too_low` (24 scheduled / 24 ran); client fields ignored | PASSED |
| 50 requests in one burst | rate limiter dropped 30; of 20 reaching the slam code, 19 cancelled "superseded" (each refused); one pending re-check at a time; 4 checks ran; nothing pending after 1 s | PASSED |
| Class change during the window | cancelled after 2 checks, refusal sent | PASSED |
| Death during the window | cancelled after 1 check, no further checks ran | PASSED |
| Early ledge departure from the 16-stud platform: press at 0.03 / 0.1 / 0.2 s | accepted after 3 / 1 / 1 server checks; landed; hit 2 dummies each | PASSED |
| Press at 0.3 s (≈4 studs up) | refused by the client's own min-height check (SlamMinHeight unchanged) | PASSED (expected) |
| Sight obstruction, ADS, share of a 120 px box around the aim point covered | SMG 47 → 0 %, AR 36 → 10 %, LMG 57 → 33 % (aim point uncovered) | PASSED |
| Stun Gun shooter's first-person view | no large pink flare; small burst at the target | PASSED |

### 10.3 Real-player tests (local Studio Server + 2 Clients, VIDEO_08)

P1 Heavy slams from ~16 studs to a landing point 6 studs from P2 (Light, 175 HP). Expected damage at 6 studs: 20 + 40 × (1 − 6/13) = 41.5. Raised positions use a 4×4 test pad (not saved). Positions are root positions (root rests 3.4 above the feet).

| Test | P2 feet above landing | Server damage | Knockback (server log) | P2 start → final (server) | Client replication | Label |
|---|---|---|---|---|---|---|
| A same ground | 0 | 41.5 | out 35.4, up 40 | 936,3.4 → 942.8,3.4 (6.8) | P1 view and P2 own view: same final position, HP 133 | PASSED |
| B 6-stud ledge | 6.0 | none | out 35.4, up 40 | 936,9.4 → 943.1,3.4 — **knocked off the ledge** | both clients agree | PASSED (current rule) |
| C 4 studs up (inside 4.5) | 4.0 | 41.5 (2 of 2 runs) | out 35.4, up 40 | 936,7.4 → 943.1,3.4 | both agree | PASSED |
| D 5 studs up (just above 4.5) | 5.0 | 41.5 in run 1; none in runs 2 and 3 | out 35.4, up 40 | 936,8.4 → ~943,3.4 | see note 2 | LIMITED |
| E P2 walking across | 0 (moving, ~18 studs/s) | 33.2 at ~7.6 studs | out 30.6, up 40 | pushed out and up, then kept walking | both agree | PASSED |
| Slam re-check cancelled by Stun Gun | P1 sends a grounded slam; P2 stuns P1 0.1 s later | — | — | — | server: `slam_retry_cancelled why=disrupted tries=2`, refusal `slam_cancelled_disrupted` | PASSED |
| Stun Gun, target's view (P1's screen) | — | — | — | — | DISRUPTED on HUD, no flare over the view | PASSED |
| Stun Gun, shooter's view (P2's screen) | — | — | — | — | beam from the barrel, target tinted, no screen flare | PASSED |

Notes:
1. **The band edge is not exact.** The server takes the landing height from the slammer's root on the first server frame that reports a floor. Measured landing heights: −0.29, +0.04, −0.13, −0.12 (studs, vs ground 0); run 1 of D must have been ≥ +0.5. So a target 5 studs up is sometimes inside the 4.5 band. The effective edge moves by about 0.8 studs. Not changed (balance-adjacent).
2. **Server held P2 mid-air once.** After D run 1 the server kept P2 at y 12 for over 3 s while P2's own client showed P2 standing on the ground; it corrected as soon as P2 moved. P2's client was in the background at 15 fps. Likely a test-setup replication effect; LIMITED, not investigated further.
3. Frame rate: the client in front ran at 60 fps (both P1 and P2 measured when in front); the background client ran at ~15 fps.
4. Before test A, the server log showed LMG, RPG and mine inputs from P1 that the test script did not send (someone using P1's window). They happened before the recorded tests and did not affect the results (HP was reset before every test).

### 10.4 Recommendation (NOT applied)

Owner's preferred change: **make slam knockback use the same height band as slam damage** (`SlamGroundBand`, 4.5). Today B shows a target on a 6-stud ledge takes no damage but is still knocked off the ledge (out 35.4, up 40). With the change, B would have no damage and no knockback; A, C and E would be unchanged. Implementation would be one line in `CCKit.luau` (move `CC.Knock` inside `if grounded then`). It is a balance change, so it waits for explicit approval. If it is applied, consider measuring the landing height from a ground raycast instead of the root on the landing frame (note 1), so the edge is the same every time.

### 10.5 Place, parity, backups

- Place `WorldEXE_CoreRound_ClassCombat_v1.rbxlx` SHA-256 `eea4179ba45f26a08b63b2fa78f35054217fdcaeb002aefa83ee8f1016856e3f` (was `9094d48a…`), parity 43 / 43, no extra scripts.
- New backup `ClassCombat_06_v12a_eea4179b_2026-12-03.rbxlx`; backups 00–05 untouched.
- Multiplayer test helpers (teams, test pads, labels, trackers) lived only in the Play session and were not saved.
