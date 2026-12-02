# Movement Foundation v1: owner play-test guide

**Open:** `C:\WORLD.EXE-Art\CoreRound\MoveYard\place\WorldEXE_CoreRound_MoveYard_v1.rbxlx` in Studio, then press **Play**.
You spawn on the cyan pad in the movement yard, playing Light (grapple). The dev panel is in the top right.

## Controls
| Action | Key |
|---|---|
| Move | WASD + mouse |
| Sprint | hold **Left Shift** |
| Crouch / slide | hold **C** or **Left Ctrl** (sprint, then slide; walking only crouches) |
| Jump / vault / mantle | **Space** (in front of a wall or railing) |
| Ability (grapple, Super Dash or Dash) | **Q** (Super Dash = Q twice). Grapple: tap Q to fire, tap Q again to detach (or to cancel while the hook is still flying); steer and swing with WASD + camera |
| Camera first / third person | **V** |
| Dev panel show / hide | **F4** |
| Mouse cursor to click the panel | **Left Alt** (press again to aim) |
| Gadgets (placeholders) | E / F |

## Dev panel (no code edits)
- **Class:** Light / Medium / Heavy. **Preset** A / B:
  - Light A = Grapple;
  - Light B = Super Dash;
  - Medium A = Dash;
  - Medium B = Super Dash;
  - Heavy = Dash.
- **Switches:** Equal speed, Fast sprint, Auto-sprint, Air control, Wall-run, Power slide jump, Auto-mantle. A blue button means on.

## Suggested test order (about 10 minutes)
1. **Speed lane** (straight ahead):
   - sprint as Light, then Medium, then Heavy;
   - turn on **Fast sprint** and repeat;
   - press **V** and repeat in first person.
2. **Jump, slide and stairs** (slopes and stair to the right):
   - sprint, then C to slide down the slopes;
   - Space during a slide = Power Slide Jump;
   - turn **Power slide jump** off and compare;
   - run up the stair.
3. **Vault and mantle** (orange walls and grey blocks behind the spawn):
   - sprint at a low wall and press Space (vault);
   - jump at a block (mantle);
   - try the tall dark ledges with Space while holding W;
   - turn **Auto-mantle** off and compare.
4. **Ladders** (orange lattices behind the slope tops, on the building, and at the first rooftop): walk into one while holding W.
5. **Building** (ahead and to the left):
   - door, interior stairs, vault through a window, balcony railings;
   - ladder shaft to the roof, then over the parapet.
6. **Grapple** (Light A, aim with the crosshair, Q):
   - ground to rooftop (rooftop row, far behind the spawn; the tower is behind and to the right);
   - rooftop to rooftop across the gaps;
   - the grapple tower and gallery;
   - the overhang: its underside should refuse, its top should work;
   - the glass panel should refuse.
   - Tap Q to fire: the three-pronged hook flies out, grips and reels you in by itself; steer / swing with WASD and the camera.
   - Tap Q again to detach and keep your momentum (or to cancel a shot still in flight); Space detaches with a small hop.
   - Aim at a roof edge or top: you are pulled up and grab the ledge (mantle).
   - Aim at the underside of the overhang: you swing out past its rim and up onto it. Aim at the yellow hanging cube: you swing below it.
   - The cooldown matches a real match: 4 s after a short grapple, up to 7.5 s after a long one.
7. **Wall-run:** turn **Wall-run** on, sprint along the building wall and jump toward it. Turn it off and compare.

In Studio, prefer **C** for sliding: Ctrl+A / Ctrl+D are Studio shortcuts in test windows. Grapple reach is now 200 studs (blue rings near the tower show 25-200).

**Please note:** what feels too fast or slow per class, sprint standard vs fast, 1P vs 3P, vault and mantle feel and reach, grapple pull and momentum, auto-mantle preference, Power Slide Jump preference, and wall-run on or off.
