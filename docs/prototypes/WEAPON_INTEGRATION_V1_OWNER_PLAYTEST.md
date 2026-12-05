# Weapon Integration v1 — owner play-test guide

About 10 minutes. One player, Studio.

## Open

1. Open `C:\WORLD.EXE-Art\CoreRound\WeapInt\place\WorldEXE_CoreRound_WeapInt_v1.rbxlx` in Roblox Studio.
2. Press Play.
3. Press **F4** for the dev panel. Click a class (**Light / Medium / Heavy**) and **Preset K** (the weapon kit).
4. Press **V** for first person. Press F4 again to hide the panel.

Controls: LMB fire, RMB aim, R reload, Shift sprint, C slide, Space jump.

## What to look at (each class)

| # | Do | Look for |
|---|---|---|
| 1 | Stand still, look around | Does the gun sit naturally at lower right? Too big, too small, too close? |
| 2 | Hold RMB | Sight lands on the crosshair point. Is the sight picture usable? |
| 3 | Fire from the hip, then aimed | Kick looks right on the real model; flash comes from the muzzle |
| 4 | Hold fire to empty, press R | Magazine (or Bastion box) drops and returns; nothing clips badly |
| 5 | Sprint, jump, slide, slide-jump | Gun lowers on sprint, cants on slide, comes back cleanly |
| 6 | Switch class | Correct gun appears: Kestrel / Sextant / Bastion |

The firing lanes with dummies are at the Class Test Yard **L** pads.

## Questions for you

1. **Size:** the guns are drawn 1.35× wider and taller than true size so they read well with the wide camera. Keep,
   bigger, or smaller?
2. **Hip position** per gun: good, or move it (up / down / in / out)?
3. **Sextant red dot** size: good, smaller, larger?
4. **Bastion** fills a lot of the screen when aiming. Acceptable for a heavy gun?
5. **Arms:** they are block arms without fingers, only a starting point. Hide them until animation work, or keep?
6. **Kestrel colour texture:** it has a blurred logo-like mark. Upload as is, or have it painted out first? (The Kestrel
   body is grey until this is decided.)

## Known, not worth reporting

- Reload is a placeholder motion; charging handles do not move.
- No weapon is shown in third person.
- The Bastion belt does not feed, it only shakes.

## Compare with the old proxy

The old proxy view is still in the code (`Tune.proxy = 1`) but has no button yet. Ask if you want a switch on the dev
panel for a side-by-side look.
