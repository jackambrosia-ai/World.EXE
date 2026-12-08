# Destruction playtest: structure tuning baseline and A/B candidates v1

Session 1, 2026-12-08. **Nothing here is approved balance.** The baseline is Class Combat v1, unchanged. The
candidates are temporary and only work in the destruction test facility. The owner chooses after play-testing.

**Status of the numbers below: calculated from the tables in `ClassKit` and the server code. A sample was then
measured in Studio Play with the real tools (section 6). The measured values agree with the tables; area damage lands
a few points lower because a stuck charge or a mine sits a short distance from the surface.**

## 1. How the baseline is preserved

- `ClassKit.luau` is not edited. It is the baseline and it is byte-identical to PR #33.
- The structure numbers that were literals in the server code (for example "detonator damage × 2.6 against
  structures") are now read through `CombatTuning`, whose `baseline` preset returns exactly those literals.
- A preset is only honoured when the place sets `Workspace.WORLD_EXE_TuneLab = true`. In every other place the answer
  is always the baseline.
- The active preset is `Workspace.CC_TunePreset`. Structure multipliers apply on the next use; no reset is needed. `CombatTuning.Diff()` lists every value the active preset changes.
- Scope: how weapons, abilities and gadgets act on **structures**. Player damage, recoil, cooldowns, movement and hit
  volumes are not part of any preset.

## 2. Baseline: what each tool does to each kind of structure

Structure health: weak wall 300, door 160, barricade 120, floor 260, cover 220. With Session 4's group rule (proposed,
not approved) a whole bay shares one pool of the same size.

Damage at contact, after the kind's resistance. Area damage falls to 30 % at the edge of the blast.

| Tool | Weak wall (300) | Door (160) | Barricade (120) | Floor (260) | Cover (220) |
|---|---|---|---|---|---|
| Remote Detonator, one charge | 299, **1 short** | 448, breaks | 448, breaks | 299, breaks if placed within about 2.4 studs | 299, breaks within about 5 studs |
| Explosive Mine | 250, no | 375, breaks | 375, breaks | 250, **10 short** | 250, breaks within about 1.7 studs |
| RPG, direct hit on the structure | 396 + blast, breaks | 660, breaks | 660, breaks | 330, breaks | 495, breaks |
| RPG, blast only (hit something nearby) | up to 264, no | up to 440, breaks when close | up to 440, breaks | up to 220, no | up to 330, breaks when close |
| Rampage charge | breaks | breaks | breaks | **no effect** | breaks |
| Rampage slam | up to 160, no | 160, breaks only at the centre | up to 240, breaks within about 5 studs | up to 400, breaks directly under | up to 160, no |
| Shockwave | **no effect** | 144, **16 short** | 180, breaks | **no effect** | 60, no (4 uses) |

Bullets, shots to break a fresh structure (magazine size in brackets):

| Weapon | Weak wall | Door | Barricade | Floor | Cover |
|---|---|---|---|---|---|
| Kestrel SMG (32) | no effect | 36 shots, 2.4 s, more than one magazine | 17 shots, 1.1 s | no effect | 62 shots, two magazines |
| Sextant AR (20) | no effect | 26 shots, more than one magazine | 12 shots, 1.4 s | no effect | 44 shots, three magazines |
| Bastion LMG (70) | no effect | 32 shots, 3.2 s | 15 shots, 1.5 s | no effect | 55 shots, 5.5 s |

### What stands out in the baseline

1. **Three near misses.** One detonator leaves a weak wall on 1 health. A mine leaves the floor under it on 10. One
   Shockwave leaves a door on 16. To a player each looks like the tool failed.
2. **Light has one way through a weak wall** (two detonators, the whole stock) and none through a floor except a
   well-placed single charge. Medium has **no way** through a weak wall or a floor. Heavy opens everything.
3. Bullets matter only against barricades. Doors need more than a magazine for the SMG and the AR.
4. Rampage breaks every wall kind in one touch, at any health. Structure health does not matter to it.

## 3. Candidates

| Id | Button | What changes | Why it is worth trying |
|---|---|---|---|
| `baseline` | A Baseline | Nothing | The reference |
| `near_miss` | B Near-miss fix | Detonator structure multiplier 2.6 → 3.0; mine 2 → 2.2; door resistance to Shockwave 1.2 → 1.35 | One use finishes what it now misses by a hair. Smallest possible change |
| `bullets_chip` | C Bullets chip walls | Weak walls take 15 % of bullet damage (was none) | Gives every class a slow way through a wall; about 100 LMG rounds for a fresh one |

Tougher or softer structures overall are not presets here. Session 4 owns that switch as the facility durability presets (Fragile × 0.5, Baseline, Sturdy × 2), so there is one control for it.

Resistance changes (the door part of B, and all of C) act because `CCDestruct` reads resistance through `CombatTuning.Breakable()` at damage time (Session 4, commit `eac9bf9`).

Each preset is a single switch, so comparisons stay clean. They are not meant to be combined.

Not offered as candidates, on purpose: changes to player damage, blast radius against players, cooldowns or stock.
Those belong to a combat balance pass, and the directive asks only for destruction tuning here.

## 4. Other A/B switches in the facility

| Switch | What | Status |
|---|---|---|
| Recoil sets A to D (G panel) | From the gunplay lab | Unchanged; A stays the default |
| View-model size A / B / C (key B) | From FP Animation v1 | Unchanged |
| Release sync (`CC_FpReleaseSync`) | Presentation only: gadget clips start at their release pose | Built, off by default. See `GADGET_PRESENTATION_REQUIREMENTS_V1.md` |
| Group pools against per-part health | Session 4's proposed rule | Session 4's control |

## 5. To confirm in the facility before the owner plays

- Every cell in the two tables, by firing the real tool at a fresh structure of each kind.
- An earlier recording (Combat Polish v1, clip 05) showed one RPG leaving a 300-health weak wall standing, where the
  table says a direct hit breaks it. Find out which is right: the rocket may have gone off against something else
  first.
- Whether a detonator stuck to a wall really measures as contact (the table assumes it does).
- Group pools: that one blast across several pieces of one bay counts once.
- That switching preset and resetting changes the pools, and that `baseline` after a candidate restores every number.

## 6. Measured in Studio Play, 2026-12-08

Place: Session 1's Combat Polish copy with the shared-branch code synced in (not saved), Class Test Yard structures,
per-part health, one player, scripted input. Session 4's facility was not yet available. Scripted input says nothing
about feel.

| Check | Result | Label |
|---|---|---|
| Remote Detonator stuck to a fresh weak wall, baseline | Wall left on 4.2 of 300 (calculated: 1) | PASSED, near miss confirmed |
| Same, candidate B | Wall breaks | PASSED |
| Explosive Mine on a floor tile, enemy trigger, baseline | Tile left on 14.4 of 260 (calculated: 10) | PASSED, near miss confirmed |
| Same, candidate B | Tile breaks | PASSED |
| Shockwave on a fresh door, baseline | Door left on 16.0 of 160, as calculated | PASSED, near miss confirmed |
| Same, candidate B | Door breaks | PASSED |
| LMG on a weak wall, candidate C | 21 shots did 63 damage (3.0 per shot; 100 shots for a fresh wall); HUD total 63 | PASSED |
| RPG direct hit on a fresh weak wall | Breaks in one rocket | PASSED. The earlier clip 05 result was not reproduced |
| Rampage charge through a weak wall | Wall breaks, charge continues | PASSED |
| LMG on a weak wall | 12 shots, no damage, HUD shows NO EFFECT | PASSED |
| AR on a door | 6.25 per shot; HUD marker total 19 after 3 shots (18.75) | PASSED |
| LMG on cover | 20 damage from a 1 s burst of 10 shots | PASSED (not every shot hit the cover) |
| Preset switch back to `baseline` | `CombatTuning.Diff()` empty, wall health as before | PASSED |
| Stun Gun on a barricade | No structure damage | PASSED |
| SMG on a fresh barricade | Broke in about 1.3 s (table: 17 shots, 1.1 s; background Studio runs at 15 fps) | PASSED |
| Slam against structures | Not run | NOT TESTED |
| The same checks inside the six facility areas | Not run: needs a Studio window on the facility place | NOT TESTED |
| Group pools (one blast across one bay counts once) | Not run: the yard has no groups | NOT TESTED, facility only |
