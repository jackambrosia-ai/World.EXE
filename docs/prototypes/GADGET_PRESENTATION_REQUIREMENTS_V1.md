# Gadget and ability presentation: animation and attachment requirements v1

Session 1, 2026-12-08. Directive: Full Map Planning, Destruction Playtest and Parallel Production Refinement.

**This is a requirements document, not a design.** No gadget design is finalized here: the owner will send visual
references, and shapes, colours and details wait for them. Everything shown in game today is a local placeholder made
of native parts. Nothing was uploaded. No authoritative timing was changed.

Scale used throughout: 3.4896 studs per metre (the project scale). Sizes are true sizes, before the view-model lens.

## 1. What every physical gadget needs

| # | Requirement | Today |
|---|---|---|
| 1 | A recognizable original 3D model | Placeholder parts only (section 3) |
| 2 | First-person holding pose | Yes, through hand sockets and finger poses; placeholder prop in the left hand |
| 3 | Equip and stow animation | **Missing as separate motions.** One clip per gadget does take-out, use and return together |
| 4 | Use animation (press, aim, trigger) | Yes, placeholder quality |
| 5 | Place, throw or fire animation with a defined release point | Yes; release point now written down per clip (section 5) |
| 6 | World representation after release | Yes, server placeholder with an arming light; not the same shape as the hand prop |
| 7 | Sound and VFX | Placeholder sounds through the hook bus; Session 4's bank is now connected |
| 8 | Third-person representation | **Missing.** Other players see the effect and the world object, but no body motion and no held prop |

Shockwave and Rampage are **not** gadgets: they get expressive body and first-person animation and no invented device
(section 4).

## 2. The framework these requirements plug into (PR #30, unchanged)

- **Data only.** A gadget is one prop definition (`FPRig` prop table), one clip (`FPAnimConfig.Clips`) and one line
  in `FPAnimConfig.Present`. There is no per-gadget script.
- **Hands.** Left hand carries gadgets; the right hand keeps the weapon grip, and the weapon drops to a low ready and
  returns. The RPG is the exception: the weapon leaves the view completely.
- **Sockets.** Camera-space sockets already defined: `low`, `pouch`, `chest`, `push`, `throwBack`, `throwFwd`,
  `place`, `aimL`, `det`, `rope`, `tube`, `tubeLow`. Finger poses: `grip`, `trigger`, `support`, `hold`, `press`,
  `open`, `flat`, `fist`, `relaxed`, `hook`, `mag`.
- **Clip tracks.** Weapon offset, left and right hand keys (socket + finger pose), prop visibility window, hold
  condition, sound events. Every clip starts and ends at zero and cross-fades, so interruption cannot snap.
- **Rules that stay.** Firing cancels a gadget clip after 0.15 s. A running ability is not cut by a gadget. Death,
  respawn, class change and third person hard-reset everything.

### What a final gadget model must provide (for whoever models it)

| Item | Requirement |
|---|---|
| Origin | At the grip point: where the palm centre sits. Model forward = −Z, up = +Y, as the weapons |
| `Grip` attachment | Palm frame for the holding hand. Replaces today's hand-frame `mount` offset in the prop table |
| `Tip` attachment | Where the effect leaves (muzzle, probe, nozzle). Stun Gun and RPG use it today |
| `Thumb` or `Trigger` attachment | Where the pressing finger lands, for press and trigger poses |
| Moving parts | Separate named parts for anything that moves (RPG sight or cover, detonator switch cover, pad petals, mine arming flag), as the weapons' magazine and bolt |
| Deployed state | If the object changes shape when placed (Jump Pad, Mine), either a second mesh or the moving parts to do it |
| Size | True size at 3.4896 studs per metre; the lens (preset A, B, C) scales hands and gadget together |
| Budget | A gadget is on screen for under a second in the hand, then in the world for up to two minutes: keep the world version light. Target per gadget, to confirm with the art session: one mesh up to about 2,500 triangles, one 512 colour map |
| One model, three uses | The same model serves the first-person hand, the third-person hand and the world object, so a release never swaps shapes |

## 2a. Scale finding: the hand props and the world objects do not match

Measured from the placeholder definitions (client hand prop against the server's world object):

| Gadget | In the hand | In the world | Ratio |
|---|---|---|---|
| Detonator charge | 0.28 studs (8 cm) | 1.1 studs (32 cm) | ×3.9 |
| Tracking Grenade | 0.2 studs (6 cm) | 0.9 studs (26 cm) | ×4.5 |
| Explosive Mine | 0.42 studs (12 cm) | 1.6 studs (46 cm) | ×3.8 |
| Jump Pad | 0.5 studs (14 cm) | 6.8 studs across (1.95 m) | ×13.6 |
| Rocket / launcher | tube 2.7 studs (77 cm) | rocket 2.0 studs (57 cm) | fits |

An object grows about four times as it leaves the hand. The world sizes are **gameplay values** (placed gadgets have
health and can be shot, so their size is their target size) and are not changed here. The hand sizes are presentation.
A final model has to settle on one true size per gadget; that decision touches how easy a placed gadget is to shoot,
so it is the owner's. Until then the requirement is only: **one size per gadget, the same in the hand and in the
world**, except the Jump Pad, whose size change must be a visible unfold.

## 3. Per-gadget requirements

"Hand prop" sizes are today's placeholders. They were chosen to read on screen and are **not** proposals.

### Stun Gun (Light)

| Aspect | Requirement | Today |
|---|---|---|
| Model | A compact one-hand device with a clear emitter end | Block body, angled grip, violet strip; 0.36 studs long (10 cm), which is small for a hand |
| Hold | Off-hand pistol grip, index on trigger, at `aimL` | Yes |
| Equip / stow | Draw from the left hip, return | Folded into the use clip (0.7 s total) |
| Use | Snap aim, trigger, small kick | Yes; trigger at 0.11 s into the clip |
| Fire | Beam from `Tip` to the target | Yes, beam starts at the prop tip |
| World | None (nothing is left behind) | n/a |
| Sound / VFX | Charge click, discharge, hit crackle on the target | Placeholder zap; hooks `stun_beam`, `hit_stun`, `disrupted` |
| Third person | Left arm raise and point; device visible in the left hand | Missing |

### Remote Detonators (Light): the charge and the trigger are two objects

| Aspect | Requirement | Today |
|---|---|---|
| Model | (a) a flat adhesive charge, (b) a hand trigger | (a) small block with a red light, 0.28 studs (8 cm); (b) stick with a button and an aerial, 0.26 studs (7.5 cm) |
| Hold | Charge flat in the open palm; trigger in a fist, thumb on the button at `det` | Yes |
| Equip / stow | Charge from the chest; trigger from the belt | Folded into the clips |
| Use | Short press places a charge; hold detonates all | Yes (`g_toss`, `g_detonate`) |
| Place | Underhand toss onto a surface within 12 studs; the charge sticks with its base to the surface | Hand opens at 0.32 s; the server places at the key press |
| World | Same charge model, base on the surface normal, arming blink (0.6 s), armed light | Placeholder part with a light; the shape differs from the hand prop |
| Sound / VFX | Stick, arming beeps, press click, explosion | Placeholder; hooks `explosion`, `gadget_gone` |
| Third person | Underhand toss; thumb press with a raised fist | Missing |

### Jump Pad (Medium)

| Aspect | Requirement | Today |
|---|---|---|
| Model | A carried, folded form and a deployed form | Hand prop is a 0.5 stud disc (14 cm); the world pad is far larger (launch radius 3.4 studs). **The size jump must be explained by the model**: it unfolds, inflates or projects |
| Hold | Folded unit flat in the palm | Yes |
| Equip / stow | From the back or hip | Folded into the clip |
| Place | Underhand toss forward within 12 studs, lands flat, deploys over the 0.4 s arming time | Hand opens at 0.32 s; no deploy motion in the world |
| World | Deployed pad with a readable "ready" state and a launch pulse | Placeholder disc and ring |
| Sound / VFX | Deploy, idle hum, launch | Placeholder; hook `jump_pad_launch` |
| Third person | Underhand toss | Missing |

### Tracking Grenade (Medium)

| Aspect | Requirement | Today |
|---|---|---|
| Model | A throwable with a visible sensor band | 0.2 stud ball (6 cm) with a green band and a cap |
| Hold | Full-hand grip at `low`, then `throwBack` | Yes |
| Equip / stow | From the belt | Folded into the clip |
| Throw | Overarm, release at full extension | Hand opens at 0.35 s; the server launches at the key press |
| World | Same model in flight (75 studs/s, arcing), sticks where it lands, pulses 4 times | Placeholder; the pulse is a sphere effect |
| Sound / VFX | Pin or prime click, flight, stick, pulse, reveal cue for the scanned player | Placeholder; hooks `tracking_pulse`, `scanned` |
| Third person | Overarm throw | Missing |

### Explosive Mine (Heavy)

| Aspect | Requirement | Today |
|---|---|---|
| Model | A flat disc with a top light or flag showing armed | 0.42 stud disc (12 cm) with a red light |
| Hold | Two-finger-and-thumb carry, flat | Yes (`hold`, then `flat`) |
| Equip / stow | From the back plate or thigh | Folded into the clip |
| Place | Reach down and forward, press flat, hand lifts away | Hand presses at 0.41 s; the server places at the key press |
| World | Same model, base on the ground, 1.5 s arming blink, slow armed blink, fast trigger blink (0.4 s) | Placeholder with those three blink states |
| Sound / VFX | Set-down, arming, trigger beep, explosion | Placeholder; hooks `mine_trigger`, `explosion` |
| Third person | Crouch-reach place | Missing |

### RPG (Heavy)

| Aspect | Requirement | Today |
|---|---|---|
| Model | A shoulder launcher: tube, front and rear ends, grip, sight | Cylinder 2.7 studs long (77 cm) with grip and sight blocks |
| Hold | On the right shoulder; left hand under the tube at `tube`; right hand on the launcher grip | Left hand only. **The right hand stays with the stowed weapon**: a real two-hand launcher hold is a requirement |
| Equip / stow | The LMG leaves the view first; launcher comes up from `tubeLow`; reverse after firing | Yes, in one 1.1 s clip |
| Fire | Backblast behind, rocket leaves `Tip`, shoulder kick | Rocket spawns at the prop tip; kick at 0.22 s; no backblast |
| World | The rocket (separate small model) with a trail | Placeholder |
| Sound / VFX | Shoulder, launch, flight, explosion | Placeholder; hooks `rpg_launch`, `explosion` |
| Third person | Shoulder the launcher, recoil, lower; launcher visible | Missing |

### Grappling Hook (Light): already furthest along

The rope, the hook and the hand that holds the line exist (Movement Foundation, Grapple v2). Requirements still
open: a wrist or forearm launcher model for the hook to leave from, a stow state when idle, and the third-person
throw and hang poses.

## 4. Shockwave and Rampage: body and hands, no device

| Ability | Requirement | Today |
|---|---|---|
| **Shockwave** (Medium) | A full-arm palm strike. Wind-up reads in 0.25 s (the server's wind-up, unchanged): hand drawn to the chest, then driven forward with fingers spread. The view should lean into it. Third person: step and strike, whole upper body | Left palm push, placeholder; pose reaches full extension about 0.05 s after the wave leaves |
| **Rampage** charge (Heavy) | Weapon pulled across the chest, shoulder forward, head down; sustained while the charge runs; view shake that grows with speed. Third person: shoulder-first sprint | Weapon pulled in and held, light shake |
| **Rampage** slam | Weapon and both arms raised, then driven into the ground; a held impact frame; recovery. Third person: jump and overhead strike | Weapon up then down; the left hand does nothing |

Both need third-person body animation, which does not exist yet, and both need the left hand animated in first person
during the slam.

## 5. Release timing

The server applies every gadget **at the key press**. The hand reaches its release pose later. Measured from the
clip data:

| Clip | Used by | Release pose reached after | What the player sees now |
|---|---|---|---|
| `g_stun` | Stun Gun | 0.11 s | Beam appears before the arm is up |
| `g_rpg` | RPG | 0.22 s | Rocket leaves before the tube is on the shoulder |
| `g_detonate` | Detonator press | 0.29 s | Explosion before the thumb presses |
| `g_toss` | Jump Pad, Detonator charge | 0.32 s | Object is in the world while still in the hand |
| `g_throw` | Tracking Grenade | 0.35 s | Same |
| `g_place` | Explosive Mine | 0.41 s | Same |

Two candidates. Neither is approved.

| Id | What it does | Authority | Status |
|---|---|---|---|
| **R1 "release sync"** | Presentation only. The clip starts 0.05 s before its release pose, so hand and effect coincide. The take-out motion is lost; the return motion stays | None changed | **Built, off by default.** Switch: `Workspace.CC_FpReleaseSync = true`, honoured only in a tuning lab place |
| **R2 "release-timed"** | The server applies the gadget at the release point, so the full motion plays first. Adds 0.11 to 0.41 s between key press and effect, and needs rules for cancel, death and interruption during that window | **Changes authoritative action timing** | **Not built.** Needs separate owner approval |

R1 exists so the owner can feel what synchronised release looks like before deciding whether R2's delay is worth it.

## 6. Third person

Nothing exists. Requirements, in the order they block other work:

1. A decision on the body rig the game ships with (Session 3's bodies). Animations cannot be authored before it.
2. A named hand socket on that rig per hand (`RightGrip`, `LeftGrip`), matching the first-person `Grip` attachment, so
   one gadget model serves both views.
3. One third-person clip per item in sections 3 and 4, driven by the same event the first-person clip uses.
4. Replication: the server already tells every client when a gadget or ability is used. Third-person presentation
   listens to that. No new authority.

## 7. Hooks for sound and VFX (Session 4)

Existing hooks cover every effect moment listed above. Proposed additions, **not added yet**, to be agreed with
Session 4: `gadget_equip { id, own }`, `gadget_release { id, own, pos }`, `gadget_arm { id, pos }`. They would carry
the draw, release and arming sounds, which today are either missing or baked into clip events.

## 8. What I need from the owner and other sessions

- **Owner:** visual references per gadget; a yes or no on R2 after trying R1.
- **Session 3 or whoever models gadgets:** section 2's attachment list is the hand-over contract.
- **Session 4:** agreement on the three proposed hooks; sounds for draw, release and arming.
