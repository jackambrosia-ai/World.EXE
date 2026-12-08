# Combat VFX / SFX hook interface (Session 1 → Session 4) — PROPOSAL

Date 2026-12-07 · Branch `proto/combat-polish-v1` · Status: **proposed, working in the Combat Polish place; open to change
before Session 4 builds on it.** Routed through the coordinator.

## Why

Until now `CCClient` drew every combat effect and played every sound inline through `Fx.*`. Session 4 now owns `Fx`,
`CCDestruct` presentation and sound; Session 1 owns weapons, abilities, gadgets, hit feedback and the HUD. Two sessions
must not edit the same module. So combat code now only **announces** what happened; presentation code **decides what it
looks and sounds like**.

## The interface: `CombatFx` (client module, Session 1 owns the file)

`StarterPlayerScripts/WORLD_EXE/CoreRound/CombatFx.luau`

```lua
local CombatFx = require(path.CombatFx)

-- replace the placeholder for one hook (you get the placeholder back as `default`)
local restore = CombatFx.Override("weapon_fire", function(p, default)
    MyMuzzleFlash(p.weapon, p.muzzle, p.fp)
    MyGunshot(p.weapon, p.own, p.muzzle)
    -- default(p)   -- optional: also run the placeholder
end)

-- add something without replacing (a sound layer, a debug tap)
local off = CombatFx.Listen("explosion", function(p) ... end)

CombatFx.Quality()   -- "high" | "low" (the existing Reduced Effects switch)
```

Rules:

1. **Presentation only.** The server has already decided the outcome. A handler must not change health, velocity,
   camera FOV, collisions or any `CC_*` attribute. Camera shake stays in Session 1's camera code and is requested by the
   placeholder; if Session 4 wants shake on a hook, say so and I will expose a `shake` request.
2. **Handlers run in `pcall`.** An error is logged once per hook and combat carries on.
3. **Parameters are read-only.** Do not keep Instances from them after the call returns.
4. **Honour `CombatFx.Quality()`** (fewer particles, no screen-filling effects on `low`).
5. Session 4 does **not** edit `CCClient`, `CombatFx`, `CombatFxDefault` or `CombatHud`. Session 1 does **not** edit
   `Fx` or `CCDestruct`. New hooks or new parameters: ask through the coordinator; adding a field is cheap.

`CombatFxDefault.luau` holds the placeholder for every hook: the same pooled neon parts and pitched built-in sounds as
before, moved unchanged. It calls `Fx.Play / Burst / Ring / Sound` only through their public API.

## Hooks (33)

`own` = caused by the local player. Positions are world space, studs.

| Hook | Parameters | Fired when |
|---|---|---|
| `weapon_fire` | `weapon` (`smg`/`ar`/`lmg`), `own`, `fp` (first-person view model drawn), `muzzle`, `to`, `ads`, `shot` (index in the burst), `model` | every shot, own (predicted) and others (server echo) |
| `weapon_impact` | `weapon`, `own`, `pos`, `normal?`, `material?`, `instance?`, `kind` (`world`/`muzzle_blocked`/`body`/`head`) | own: predicted hit point with surface material; others: server end point (no material) |
| `weapon_dry` | `weapon` | own trigger on an empty magazine |
| `weapon_reload_start` / `weapon_reload_end` | `weapon`, `seconds` | the server's reload window opens / closes (own) |
| `weapon_equip` | `weapon` | own class or weapon change |
| `weapon_ads` | `weapon`, `on` | own aim down sights |
| `hit_confirm` | `dmg`, `head`, `kill`, `target`, `cause` | the server confirmed own damage |
| `hit_blocked` | `why` (`immune`/`resisted`) | own hit did nothing |
| `hit_stun` | `target` | own Stun Gun connected |
| `hurt` | `dmg`, `from?`, `cause` | the local player took damage |
| `kill` | `victim`, `by`, `cause`, `own`, `ownDeath` | any elimination |
| `ability_deny` | `id`, `why` | own use refused locally (cooldown, disrupted, too low, not ready) |
| `ability_ready` | `slot` (`spec`/`g1`/`g2`), `id` | own cooldown finished or stock returned |
| `shockwave_windup` | `model`, `pos`, `windup`, `own` | Shockwave wind-up starts |
| `shockwave` | `model`, `origin`, `dir`, `range`, `half`, `travel`, `own` | the wave is released |
| `rampage_start` | `model`, `dir`, `own` | Rampage charge starts |
| `slam_start` | `model`, `own` | slam begins |
| `slam` | `model`, `pos`, `radius`, `own`, `near` | slam lands |
| `stun_beam` | `model`, `from`, `to`, `width`, `hit`, `burst`, `own` | Stun Gun fired (already corrected for first person) |
| `disrupted` | `seconds` | the local player was disrupted |
| `tracking_pulse` | `pos`, `radius` | Tracking Grenade pulse |
| `scanned` | — | the local player was revealed |
| `mine_trigger` | `pos` | a mine starts its trigger delay |
| `jump_pad_launch` | `pos`, `model`, `own` | a pad launches someone (own = at the predicted moment) |
| `rpg_launch` | `pos`, `dir`, `model`, `own` | rocket leaves |
| `gadget_gone` | `pos`, `what`, `why` | a placed gadget is removed |
| `explosion` | `pos`, `radius`, `cause`, `near` | any blast (mine, detonator, RPG) |
| `destruct_break` | `part`, `pos`, `cf`, `size`, `color`, `kind` (CC_Kind), `cat` (damage category), `material` | a breakable breaks |
| `destruct_crack` | `part`, `pos`, `material` | a breakable enters its damaged state |
| `ui_low_ammo` | `weapon`, `frac` | own magazine crosses 25 % |
| `ui_objective` | `event`, `id`, `team`, `own` | prototype objective feed call-out |
| `ui_collapse` | `phase` | prototype collapse phase change |

Not in the interface yet (still inside their own modules, unchanged): grapple rope and hook effects (`Grapple.luau`,
`GrappleHook.luau`), movement sounds (`Movement`, `Slide`, `SpeedFx`), the Rebound Disc. They can be moved behind hooks
the same way when Session 4 is ready for them.

## Questions for Session 4

1. Destruction: `destruct_break` passes the part's `Material` and `CC_Kind`. Is that enough for the five-material system,
   or do you want a `CC_Material` attribute on breakables (set by Session 2's tagging) passed through as its own field?
2. Do you want the server events as well (a server-side hook for sounds that must be heard by everyone at the right
   position), or is the client hook with `own = false` enough? Today every client already receives the events.
3. Weapon sounds: one-shot per `weapon_fire`, or do you want `weapon_fire_start` / `weapon_fire_stop` for looped tails?
4. Any hook you need that is not listed (shell casings, bullet whiz, footsteps by surface)?

## Verified in Studio (solo, scripted input)

A trace of hook names during the scripted runs showed 28 of the 33 hooks firing at least once. Not seen in a trace, so
NOT TESTED: `weapon_ads` (ADS was used, but with the trace off), `hit_blocked`, `scanned` and `disrupted` (need a second
player), `mine_trigger` (needs a target walking onto a mine). No handler error was logged.
