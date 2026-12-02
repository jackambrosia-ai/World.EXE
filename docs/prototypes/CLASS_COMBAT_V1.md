# Three-Class Combat Prototype v1

Date: 2026-12-02 · Branch `proto/class-combat-v1` (from `proto/movement-foundation-v1` 322b4e1) · Status: **STOPPED for owner + ChatGPT review**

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

1. **Team structure discrepancy.** The directive text says "four teams of two players, fragment collection, guardian encounters". The 2026-11-25 gameplay vision says 4 teams of **3**, vault / core / uplink cash-out, and guardians no longer primary. Nothing here depends on it. Which is current?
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
