# Weapon Stage C: equipment layers and sights (S1, 2026-12-10)

Isolated prototype. No gameplay value changed; `ClassKit` stays authoritative. No uploads.

## What's in it
- **`Equipment.luau`:** the four layers per item.
  - gameplay = a key into `ClassKit`;
  - visual = base set, material slots, texture and full-model variants;
  - custom = sights and slots;
  - owner = reserved ids only, with basic aiming items `free`.
- **Full-model variants:** each carries its own sockets. `validateVariant` checks the required sockets, the aim line and the muzzle axis.
- **`WeaponSockets.luau`:** PMX, HK416, M249 and RPG-7 sockets, generated from S4's Stage A files by `tools/studio/coreround/wc_10_gen_sockets.js`. The conversion is re-checked on generation.
- **`FPWeaponView`:**
  - Resolves the model through `Equipment.Resolve`.
  - Until the new meshes are imported (upload-gated) it uses the Integration v1 stand-in that presents the same gameplay key: Kestrel = SMG, Sextant = AR, Bastion = LMG.
  - Optic fitting: iron parts are hidden, and the sight parts are welded at `SightMount`.
  - ADS aim point = `SightMount + SightAim`; eye distance = `EyeRelief`.
- **Red dot (`reddot_01`):** native placeholder parts.
  - The reticle is drawn where the camera centre ray crosses the lens plane, and only inside the lens window. That is a red dot at infinity: it never shows off the shot line.
  - Colour and brightness come from player attributes (`WX_Sight_<id>`, `WX_ReticleColour`, `WX_ReticleBright`). They are client-only and not persisted.

## Studio check (solo, 2026-12-10, Studio throttled to 15 fps in the background)
Test place: `C:\WORLD.EXE-Art\CoreRound\WeaponStageC\place\WorldEXE_CoreRound_WeaponStageC.rbxlx`.

| Check | Result |
|---|---|
| Red dot on the SMG stand-in: iron parts hidden, optic fitted | PASSED |
| Reticle on the shot line, ADS idle / strafing / 27-round burst / ADS out (284 frames) | PASSED: max 0.020° (target 0.1°) |
| Lens window moves with the weapon (visual recoil, sway) | Up to 1.07° off-axis; the dot was never clipped |
| Reticle colour change (red → green) | PASSED, live rebuild |
| Switch back to iron sights | PASSED: irons visible, optic removed |
| ADS FOV iron vs red dot | 62.0 / 62.0; shots use the camera ray, and no gameplay module reads the sight |
| Saved file verified from disk (`cr_40_verify_saved.js`) | 60/60 scripts, no extras |

## Not done (needs the upload gate or later)
- The four new models in first and third person.
- Material checks.
- RPG loaded/unloaded states and ladder aim view (the `ammoParts` hook is reserved).
- Red dot on the HK416 and M249. The Sextant stand-in has a built-in optic and the Bastion no rail, so the interface is reused only once the real models are in.
