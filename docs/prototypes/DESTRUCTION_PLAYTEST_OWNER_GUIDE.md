# Destruction and class kit playtest: owner guide (combat part)

Session 1, 2026-12-08. Session 4's part is `DESTRUCTION_FACILITY_V1.md`: the areas, the reset and inspect controls, the
collapse tests and the performance results.

**Place:** Session 4's `WorldEXE_CoreRound_DestructionFacility_v1.rbxlx`. Press Play (solo).

Nothing here is approved balance. Every switch below is a temporary comparison. Your answers decide what stays.

## 1. Pick a class

Use the "Class" row of the test panel (F8, on the left). Each class has its fixed kit:

| Class | Weapon | Ability (Q) | Gadget 1 | Gadget 2 |
|---|---|---|---|---|
| Light | Kestrel SMG | Grappling Hook | Stun Gun | Remote Detonators: tap to place, hold to detonate |
| Medium | Sextant AR | Shockwave | Jump Pad | Tracking Grenade |
| Heavy | Bastion LMG | Rampage (charge, then slam) | Explosive Mine | RPG |

The HUD is the one from Combat Polish v1, unchanged except for one addition (section 3).

## 2. What to try, in about 15 minutes

Travel from the hub pads. Reset the area between tries so each one starts on fresh structures.

| Area | Use it for |
|---|---|
| A1 Materials | How each material reacts to each weapon |
| A2 Breaching | Walls, doors, barricaded windows: the detonator, RPG, Shockwave and Rampage tries below |
| A3 Floors & vertical | Mines, slams and RPGs on floors |
| A4 Firing range | Bullets on structures at distance |
| A5 Combat building | Everything together in a furnished building |
| A6 Controlled collapse | Session 4's manual collapse tests; no kit needed |

1. **Heavy.** Fire one RPG at a weak wall, then one at a floor from below. Charge through a wall with Rampage. Slam on
   an upper floor. Place a mine on a floor and lure a dummy onto it.
2. **Light.** Stick one detonator on a weak wall and detonate it. Then try two. Try a door and a barricade. Shoot a
   door with the SMG.
3. **Medium.** Shockwave a door, a barricade and a weak wall. Shoot a barricade with the AR.
4. **Everyone.** Shoot a weak wall or a floor: bullets do nothing to them on the baseline.

## 3. New on the HUD: structure hits

- A light hit marker with a running number shows damage you do to a structure with bullets.
- **NO EFFECT** shows when the structure ignores that weapon completely (for example bullets on a weak wall).

Question: is this useful, or is it noise?

## 4. Tuning comparisons

Set these on the test panel ("Combat tuning" row). A change resets the whole facility.

| Preset | What changes | Try |
|---|---|---|
| A Baseline | Nothing. Class Combat v1 values | First |
| B Near-miss fix | One detonator opens a weak wall (baseline leaves it on about 4 of 300 health). One mine opens the floor under it (baseline leaves about 14 of 260). One Shockwave opens a door (baseline leaves 16 of 160) | Light detonator on a wall, Heavy mine on a floor, Medium Shockwave on a door |
| C Bullets chip walls | Weak walls take 15 % of bullet damage. About 100 LMG rounds open a fresh one | Any weapon on a weak wall |

Tougher or softer structures overall: use Session 4's durability presets (Fragile, Baseline, Sturdy).

**What the baseline looks like today**

- Heavy opens every kind of structure.
- Light opens a weak wall only with both detonators.
- Medium cannot open a weak wall or a floor at all.
- Bullets only matter against barricades, doors and cover.

Questions:

1. Should one detonator open a weak wall, or is "both charges" right?
2. Should Medium have any way through a wall or a floor?
3. Should bullets damage walls at all?
4. Does Rampage breaking any wall in one touch feel right?

## 5. Presentation comparisons

- **Effects preset** (facility panel): "DFX full" and "DFX reduced" show Session 4's impacts, explosions and sounds
  for real weapon and gadget use. "Legacy" shows the old placeholders. Each shot or blast is shown once, by one system
  only.
- **Release sync** (toggle, off by default): gadget hand animations start at the moment of release, so the thrown or
  placed object leaves the hand on time. Without it the object appears about 0.1 to 0.4 s before the hand gets there.
  Presentation only. Question: better, or does it look cut off?
- Recoil sets (G panel) and view-model size (B key) are unchanged from earlier milestones. Recoil set A stays the
  default.

## 6. Known limits

- Gadgets still use the temporary hand props, and the world objects are about four times the size of what the hand
  holds. Final gadget models wait for your references. Requirements are in
  `GADGET_PRESENTATION_REQUIREMENTS_V1.md`.
- Shockwave and Rampage have no body animation yet.
- All checks so far used scripted input with one player. They say nothing about feel.
- The combat checks were run on the Class Test Yard structures, not yet inside the six facility areas.
- Not tested: two or more players, the slam against structures, group health pools with real weapons.
