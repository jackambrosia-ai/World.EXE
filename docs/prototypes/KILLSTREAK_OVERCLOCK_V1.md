# Killstreak & Overclock v1

Status: built, solo-tested in Studio, **stopped at the owner + ChatGPT review gate** (2026-12-16).
Branch `proto/killstreak-overclock-v1` (on top of Combat Dev build 21, `014cbb8`). Not merged, not published, no uploads.

## What it is

Six enemy-player eliminations in a row without dying switches Overclock on. It stays until you die or the round is
reset. Everyone gets three small buffs, and each class's main ability gets a stronger form.

| | Without Overclock | With Overclock |
|---|---|---|
| Everyone | — | ground speed +10%, jump height +15%, 5% damage resistance |
| Light | one grapple (Q) | **Dual Grapple**: a second, independent hook on **T** (pad: D-pad right). Either hook can latch a surface or an enemy. An enemy is reeled toward you and carries your speed when let go |
| Medium | Shockwave (Q) | **Gravity Lock**: the blast suspends enemies it catches. Aim at one and press Q to grab it, it follows your aim, Q again throws it. The rest drop after 1.5 s |
| Heavy | Rampage (Q) | **Seismic Leap**: tap Q is still Rampage. Hold Q to charge, release to leap. Q in the air crashes down for one radial hit |

Weapon damage, max health, fire rate and reload are unchanged. Death, class change, kit change and yard reset remove
Overclock and the streak at once.

## Where things live

| File | Role |
|---|---|
| `ReplicatedStorage/.../ClassKit.luau` | all numbers: `Overclock`, `OcGrapple`, `GravityLock`, `SeismicLeap` (also in the Tuning Lab, tab "Overclock") |
| `ServerScriptService/.../CCOverclock.luau` (new) | the rules: streak, activation, validation, tethers, suspension, leap, impact, cleanup |
| `StarterPlayerScripts/.../OCClient.luau` (new) | input, local movement of the caster, victim-side forced movement, effects |
| `StarterPlayerScripts/.../OverclockHud.luau` (new) | six-segment bar, "OVERCLOCK" banner, state line |
| `StarterPlayerScripts/.../OCAfterimage.luau` (new) | the Overclock look: the original Super Dash afterimages |
| `ClassCombat`, `CCKit`, `MoveFoundation`, `CoreDummies`, `Locomotion`, `Grapple`, `CCClient`, `MoveFoundationClient`, `DevPanel` | small hooks only |

Old behaviour back: set `Overclock.Kills` to a number nobody reaches (Tuning Lab), or set any buff multiplier to 1 / 0.

### Main tunables (defaults)

- `Overclock`: Kills 6, SpeedMult 1.10, JumpApexMult 1.15, DamageResist 0.05
- `OcGrapple`: Cooldown2 6 s, EnemySeconds 1.6, EnemyReel 34, EnemyTransfer 0.9, EnemyMaxSpeed 90, EnemyImmune 2.5 s
- `GravityLock`: Suspend 1.5 s, HoldMax 1.5 s, HoldDistance 15, ThrowSpeed 64, Stun 0.5 s, Immune 4 s
- `OcAfterimage`: Pool 16, Life 0.65 s, MinInterval 0.042 s (all three from the original), Spacing 2.5 studs per copy, MinSpeed 3, MaxActive 24
- `SeismicLeap`: ChargeSeconds 1.0, MaxApex 30, MaxDistance 62, Cooldown 14 s, Radius 14, Damage 110 (30 at the edge), CrashSpeed 120

## Overclock look (owner addendum 2026-12-16)

"when someone is in overclock mode, I want them to have the same visual after effect from the original super dash"

The first build's thin outline is gone. Overclocked players now leave the original Super Dash afterimages: the
full-detail tinted copies from the wrist-hacking prototype's super-speed (commits `bbd4bee`, `d4dc165`), ported
unchanged in look: copies of the character in its current pose with clothes, hair, accessories and held weapon,
cyan → green → violet tint, held nearly solid then faded fast over 0.65 s, pool of 16 per character.

Changed only where a permanent state needs it: one copy per 2.5 studs travelled (so the rate follows speed, never
faster than the original's 0.042 s), none when standing still, none of yourself in first person, at most 24 alive
at once, pool rebuilt when the character's parts change, off in Reduced FX. Presentation only: the Super Dash
mechanic itself is not restored or touched.

Note on "original": the later Core Round Super Dash used simpler neon block copies in team colour
(`Fx.Afterimage`). The prototype version was chosen because the addendum asks for pose, appearance and cosmetics,
which only that one reproduces. Say so if the block version was meant; it is a small swap.

## Rules the server enforces

- Streak counts only eliminations of enemy **players**, once per victim life, and only while the killer is alive.
  Dummies, teammates, self-eliminations and assists do not count. The victim's reset is applied before the killer's
  credit, so two players who kill each other at the same moment both end at zero.
- Every ability request is checked on the server: class, Overclock active, alive, cooldown, range, line of sight,
  target state. Targets get a short immunity after a tether or a Gravity Lock so they cannot be chained.
- All forced speeds are capped. Everything is removed on death of either side, class change, leave and yard reset.
- Studio-only test switches sit behind the existing dev authorization.

## Owner playtest guide (solo, about 10 minutes)

Open `C:\WORLD.EXE-Art\CoreRound\KillstreakOverclock\place\WorldEXE_CoreRound_Overclock.rbxlx` and press Play.
F4 opens the dev panel (Left Alt frees the mouse). The new row has four buttons:

- **Streak +1** adds one elimination. **Overclock** jumps straight to 6. **Clear streak** removes it.
- **Dummies count: off/on** lets yard dummies count as eliminations (Studio only), so you can earn it by shooting.

1. Bar: press Streak +1 a few times. The bar under the crosshair fills (e.g. 4/6).
2. Activation: press it to 6. "OVERCLOCK" banner, sound, bar turns prismatic. When you move you leave the Super Dash afterimages; standing still leaves none.
3. Light: Q and T are two separate hooks. Try T on a dummy (it is pulled to you), T on a wall, Q on a wall then T
   on a dummy, and both on walls.
4. Medium: Q near the Shockwave dummies. Caught dummies float. Aim at one, Q to grab, move your aim, Q to throw.
5. Heavy: tap Q (Rampage as before). Hold Q about a second and release (leap). Leap again and press Q in the air
   over the slam dummies (crash).
6. Reset: die, change class or press "Reset yard". The bar goes back to 0/6 and everything is normal again.

Things worth your opinion: bar position and size, how strong the enemy pull feels, Gravity Lock hold time,
leap height and distance, crash damage (110 centre, 30 edge).

## Test report (solo Studio, scripted input, 2026-12-16)

| Area | Check | Result |
|---|---|---|
| Streak | dummy kill does not count; 5 kills = 5/6; hit on a dead target gives nothing; 6th activates; 7th changes nothing | PASS |
| Streak | teammate cannot be damaged, no credit; self-elimination: no credit, streak and Overclock removed | PASS |
| Streak | duplicate victim, dead killer (unit test with stand-in victims) | PASS |
| Streak | class change and yard reset clear streak and Overclock | PASS |
| Buffs | sprint 23.0 → 25.3 studs/s (+10%) | PASS |
| Buffs | jump apex 4.06 → 4.69 studs (+15.5%), gravity unchanged | PASS |
| Buffs | 100 damage arrives as 95 | PASS |
| Light | without Overclock: T does nothing, Q does not latch enemies | PASS |
| Light | T on an enemy: reeled 38 studs in ~1.1 s, released near, 6 s cooldown | PASS |
| Light | momentum: enemy 30 studs/s when I stand, 46 when I move away at 20 | PASS |
| Light | T on a surface alone; Q + T on surfaces together (peak 72, capped); cooldowns independent | PASS |
| Light | surface on Q stays attached while T pulls an enemy | PASS |
| Light | re-latch immunity; enemy behind a wall cannot be latched (hook takes the wall) | PASS |
| Light | target dies while tethered: tether ends, cooldown starts; caster dies: tether removed | PASS |
| Medium | without Overclock: plain Shockwave, nothing suspended | PASS |
| Medium | blast suspends; grab; held enemy follows aim; throw; unselected drop at 1.5 s; hold ends by itself at 1.5 s | PASS |
| Medium | stun after impact 0.5 s, 4 s immunity | PASS |
| Medium | held target dies / Medium dies during the field: all released, nothing left over | PASS |
| Heavy | without Overclock: holding Q is Rampage, no leap | PASS |
| Heavy | full charge: apex 29.9, distance 63.5, 2.28 s in the air (targets 30 / 62); short tap-hold 9.7 / 19.8; half 19.4 / 41 | PASS |
| Heavy | ordinary landing among dummies: no damage | PASS |
| Heavy | crash: one impact, 2 dummies hit, 84 and 60 damage by distance, both knocked back, 14 s cooldown | PASS |
| Heavy | weapon fires during the leap, not during the crash, again after landing | PASS |
| Heavy | dies mid-leap: state cleared; dies during the crash: no impact | PASS |
| Victim side | local player suspended (cannot walk, 0.00 studs), dragged to the hold point, pulled by a cable, all released cleanly (simulated on the solo player) | PASS |
| HUD | bar 4/6, banner, prismatic bar, two grapple pips, state lines, back to 0/6 after death | PASS (seen at an 814×495 viewport only) |
| Afterimages | none without Overclock; none standing still; 7.3 copies/s at 20 studs/s (one per ~2.7 studs), at most 6 alive; stop at once when Overclock is cleared; no copies of yourself in first person; copies cannot be bumped into; frame time unchanged (16.7 ms) | PASS |
| Performance | frame time 16.7 ms before, idle and during a tether; no leftover highlights, beams or parts after 4 cycles; server lists empty | PASS |
| Saved place | 68 of 68 scripts match the branch | PASS |
| Light / Medium | line of sight lost **during** a tether or a hold (release after the grace time) | NOT TESTED (code present) |
| Heavy | leap into a wall or ceiling; crash onto breakables | NOT TESTED (code present) |
| Input | gamepad (D-pad right), touch | NOT TESTED |
| HUD | 1080p and ADS overlap check by eye | NOT TESTED |
| Afterimages | another player's afterimages seen from a second client; rebuild after a weapon or cosmetic swap; Medium and Heavy bodies (same code, only Light was run) | NOT TESTED |
| Multiplayer | everything below | NOT TESTED |

### Multiplayer checklist (needs two or more players; for a later batched session)

1. Real kills raise the bar; assists and teammate kills do not.
2. Two players kill each other at the same moment: both at 0/6.
3. A player on 5/6 leaves and rejoins: 0/6.
4. Opponents see the afterimages, both cables, floating enemies and the leap.
5. Light pulls a real player: the pulled player keeps control afterwards, cannot be re-latched for 2.5 s.
6. Medium holds a real player: it cannot shoot through walls, drops on lost sight, 0.5 s stun on impact.
7. Heavy crash on real players: damage once, never lethal from full health, knockback outward.
8. Any of the above when either side dies, changes class or disconnects in the middle.

## Evidence

`C:\WORLD.EXE-Art\CoreRound\KillstreakOverclock\`

- `place\WorldEXE_CoreRound_Overclock.rbxlx` sha256 `bcb50f6e67a92131942180453aa3816bf85ac677c5d2bc6ed56d7d0bd852b4aa`
- `backup\00_base_combatdev_21.rbxlx` `48308b9b…782a2` (start), `01_overclock_v1.rbxlx` `5bd65201…0c3f1`, `02_overclock_v1_devpanel.rbxlx` `3ab1b8b9…a98f6c`, `03_overclock_v1_afterimages.rbxlx` (same as the place)
- `captures\overclock_afterimages_running.jpg` (current look)
- `captures\hud_1_before_4of6.jpg`, `hud_2_overclock_active.jpg`, `hud_3_after_death.jpg`
- `captures\clip_light_dual_grapple.mp4`, `clip_medium_gravity_lock.mp4`, `clip_heavy_seismic_leap.mp4` (scripted input, third-person camera). `hud_2` and the three clips were taken before the visual addendum and still show the first outline look

## Findings worth keeping

- A jump launched above about 20 studs/s loses no gravity in the Humanoid's first Jumping step, so a +15% apex
  multiplier measured +24%. The first step is now corrected by hand.
- The server's view of a client-simulated character trails the client: floor material and velocity were still
  "standing" 0.3 s into a leap, and the position once snapped back to the launch point. Landing is now decided from
  position and the server's own rays, and never in the first 0.6 s.
- A cloned character that keeps its Humanoid (needed for Shirt / Pants to draw) has its torso parts forced
  collidable, even with CanCollide off: the runner got stuck on its own afterimages. The copies now sit in a
  collision group that touches nothing.
- Studio now refuses HTTP to `127.0.0.1`; `localhost` works (sync script updated).
