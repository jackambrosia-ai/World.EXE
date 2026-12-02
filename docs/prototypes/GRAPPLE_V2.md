# Grappling Hook v2: report (Movement Foundation v1, draft PR #26)

**Date:** 2026-12-02. Built per the owner's "GRAPPLING HOOK v2" directive and its **input correction** (tap to fire, tap again to detach). **STOPPED for owner + ChatGPT review.**

- **Scope:** the Light-class grapple only.
- **Not touched:** other abilities, classes and movement systems (except a vault / mantle hand-over rule, see §3); the Core Round yard; PR #23; Blackwater Abbey; the lobby.
- **Assets:** none uploaded and none paid for. The hook head is built from native parts at runtime.

## 1. What changed
| | v1 | v2 |
|---|---|---|
| Input | Q fires (hitscan), Q again cancels | **Tap Q:** fire. **Tap Q while extending:** cancel. **Tap Q while attached:** detach. Gamepad X and the touch ABILITY button use the same tap logic (one ability action). Jump while attached detaches with a small hop. |
| Hook | invisible; instant anchor | **Three-pronged head** that flies out from the right hand at 420 studs/s with the cable trailing. Every frame's travelled segment is collision-checked. |
| Attach | at once | The head stops at the impact point, turns into the surface, splays its three claws (120° apart, tips hooked inward) and the cable goes taut. |
| Pull | LinearVelocity straight at the anchor | **Cable-tension reel-in** (see §2); you are not driven to a coordinate. |
| Swing | none (sideways drift only) | WASD + camera steer **across** the cable: swing, approach angle, release height. |
| Near the anchor | auto-release at 4.5 studs | **No auto-release.** The reel eases to zero; there is an arrival goal on top surfaces and ledge lips, and an auto-detach once you are standing ("landed"). |
| Release | capped velocity + pop of 26 | **Velocity kept** (only capped at 72), then normal air control. A small assist (≥ 14 up) applies only within 9 studs of a top surface or lip. |
| Detach visual | cable vanished | The head folds and retracts to the hand at 320 studs/s; the player moves independently. |
| Cooldown | 5 s from activation | **5 s from a successful attach.** A miss, cancel or invalid surface costs only 0.4 s. |
| Other players | cable from an attribute | Head, cable, flight, attach and retraction are all drawn from server attributes. |

**States:** `idle → extending → attached → retracting → idle`, with explicit transitions. Every interruption (miss, cancel, unequip, death, respawn, server rejection, hand-over, time) has its own cleanup path.

## 2. Pull and swing model (`Grapple.luau`, `stepAttached`)
While attached, the Humanoid is in the Physics state and kept upright, facing the camera yaw. Each PreSimulation step:

1. **Partial gravity:** the engine applies full gravity, and part of it is given back, so the player feels GravityScale 0.3 of it.
2. **Reel-in:** speed **along** the cable ramps to PullSpeed 62 at PullAccel 320 studs/s².
   - Within 7 studs it eases to zero at the hold distance (2.8; 0.5 when there is an arrival goal).
   - Speed above the target is braked, so the player is never slammed into the surface.
3. **Steering:** camera-relative WASD (forward follows the camera pitch) adds SteerAccel 60 **across** the cable.
4. **Damping:** speed across the cable is damped at 0.35 per second, so swings stay smooth without violent oscillation.
5. **Wall and ceiling guard** (a whole-body cast along the motion):
   - speed into geometry is removed;
   - **edge lift:** a ledge no more than 4.5 studs above the feet is cleared upward instead of stopping dead.
6. **Cap:** total speed at most MaxSpeed 72.

**Arrival goal:**
- An anchor on a top surface aims the reel at a standing point on it.
- A wall anchor with a ledge lip within about 5 studs above aims it at a point just over the lip.
- A wall anchor with no reachable lip holds below the anchor until you detach or time runs out.

## 3. Server authority (`MoveFoundation.luau`)
- **`mf_grapple_fire {n, origin, dir}`** (new) checks, in the server's own records:
  - eligibility;
  - alive and not stunned;
  - no active shot or grapple;
  - ready (cooldown and miss cooldown);
  - fire origin within 8 studs (plus speed × latency) of the server's root.
  
  The shot is then recorded, and the attributes `MF_HookState = extending`, `MF_HookOrigin`, `MF_HookDir` and `MF_HookT0` are published.
- **`mf_grapple {n, point, normal}`** must match the recorded shot. The point must be:
  - within Range + 2 of the **recorded origin**;
  - within 2 studs of the **fired line**;
  - no sooner than the hook could travel there (distance / 420, + 2 × latency + 0.15 s);
  - confirmed by the **server's own ray along the fired line**;
  - on a valid surface (not facing down, anchored, collidable, not `MF_NoGrapple`).
  
  Only then does the full cooldown start, with `MF_HookState = attached`, `MF_GrapplePt` and `MF_HookNormal`.
- **Fix for the earlier vault / mantle line-of-sight rejection:** line of sight is now judged from the recorded fire origin, not from the server's latency-delayed current position. Measured: a grapple fired mid-vault was accepted.
- **`mf_grapple_end`:** a shot becomes a miss (0.4 s cooldown); a grapple ends; the state becomes retracting.
- **Server timeouts:**
  - a shot with no report after 200 / 420 + 0.6 s + 2 × latency counts as a miss;
  - an attach lasting longer than MaxSeconds + 0.75 s is cleared.
- **Death, respawn, class change and disconnect** clear everything.
- The speed monitor's grapple caps are unchanged (attached + 1 s).
- **Vault rule:** Vault / auto-mantle may now take over from an attached grapple (arriving at a ledge). This is the only change outside the grapple.

## 4. Measured (Studio, isolated movement yard)
Real Q presses unless marked "dir". Studs; 60 Hz physics; the Studio window was unfocused, so rendering was about 15 fps.

| Scenario | Result |
|---|---|
| **Ground to rooftop** (wall under the roof lip, 32 studs) | Extended in 0.08 s; landed on the roof automatically after 1.08–1.30 s; peak 72; max 1.29 studs per 60 Hz frame. |
| **Rooftop to rooftop**, no input (74 studs over 14- and 20-stud gaps) | Extended in 0.18 s; lifted over both roof edges; **landed on the far roof** after 1.92 s. |
| **Rooftop to rooftop + D steering, Q released at 0.95 s** | Release speed **72 kept** (not reset); the swing carried the player sideways off the roof row (control works). |
| **Mantle-8 block face** (from ground; "dir") | Over the lip and landed in 0.92 s (after the hold-distance fix). |
| **Q tap at 0.13 s** (cancel during extension) | Retracted; no pull; ready again after the 0.4 s miss cooldown. |
| **No-grapple glass / roof underside / open sky** | `surface` / `underside` miss at 32 / 27 studs; `range` miss at 200 studs after 0.48 s. All retract. |
| **Wall anchor 8 studs below a roof top** (no reachable lip), no input | Held steadily below the anchor (no slamming, no jitter), auto-detached at **4.02 s** (`time`). |
| **Holding A for 4.6 s on the tower** | Speed while attached capped at 72 (no accumulation). The gallery slab then cut the cable (`cut`); momentum kept. |
| **Class change while attached** | `unequip` detach, momentum kept, no hook / constraint / owner left. |
| **Death during extension / while attached / during retraction** | Clean: no visible hook, owner nil, server shot and grapple cleared. |
| **About 30 Hz client** ("dir") | Same shot: 0.92 s vs 1.02 s at 60 Hz; landed in both. |
| **Grapple fired mid-vault** ("dir") | **Accepted by the server** (was `los` in v1). |
| **About 460 ms simulated round trip** | Server accepted the attach; its hook state followed the client by about 0.1–0.2 s; detach after 0.53 s kept 42 studs/s. |
| **Forged / invalid** | Attach without a fire → `no_shot`. Forged far origin → `origin`. Off-line point → `off_line`. Instant far attach → `too_soon`. Point behind a wall → `los`. 40 fire spams → 1 shot + 39 `active`. Re-fire after an attach → `cooldown`. Legitimate attach accepted. No false rejections. |
| **Server monitor** | No speed or vertical violations in any run. |

**Footage** (local, `C:\WORLD.EXE-Art\CoreRound\MoveYard\evidence\`):
- `G01_grapple_v2_thirdperson_ground_to_roof.mp4`
- `G02_grapple_v2_firstperson_roof_to_roof.mp4`
- `G03_hook_head_attached_closeup.jpg`

**Fixes found while testing** (all re-tested):
1. A wall anchor under a roof lip parked the player under the edge → arrival goal plus auto-detach on landing.
2. GravityScale 0.55 sagged long pulls below the next roof edge → 0.3, plus the edge lift.
3. Holding 2.8 studs short of a ledge goal left the player hanging outside the face → hold 0.5 with a goal.
4. The hook head read as a small dark mark → 1.7× scale, lighter metal, thicker cable.
5. The landing assist fired on automatic "landed" detaches → excluded.

## 5. Not verified
- **Two-client visibility** of the projectile, attachment and retraction. The owner skipped the 2-client session.
  - The server-side state timeline that other clients draw from was verified solo (above).
  - The remote drawing code path runs only with a second player, so it has not run.
- **Real gamepad and touch hardware:** same action, not tested on devices.
- **Cable wrapping around corners:** not modelled. A cable blocked by geometry detaches (`cut`).
- **Moving anchors:** only anchored parts are valid.

## 6. Tunable values for owner testing (`CoreConfig.Tuning.Grapple`, live via `CoreTune_Grapple_<Key>`)
| Key | Value | Effect |
|---|---|---|
| Range | 200 | Maximum hook travel (studs) |
| ExtendSpeed | 420 | Hook flight speed |
| RetractSpeed | 320 | Hook return speed (visual) |
| PullSpeed | 62 | Maximum reel-in speed along the cable |
| PullAccel | 320 | Reel-in acceleration (initial pull strength) |
| GravityScale | 0.3 | Gravity felt while attached |
| SteerAccel | 60 | WASD swing / steering strength |
| SwingDamp | 0.35 | Swing damping per second |
| MaxSpeed | 72 | Speed cap while attached and at release |
| NearDistance / HoldDistance | 7 / 2.8 | Where the reel eases off / stops |
| AssistDistance / AssistUp | 9 / 14 | Landing assist at a top surface or lip |
| MaxSeconds | 4.0 | Attached time limit |
| CooldownMin / CooldownMax / MissCooldown | 4 / 7.5 / 0.4 | Real-match cooldown from detach (scales with attached time, v2.1) / miss |

## 7. Files
- **Client:**
  - `Grapple.luau` (rewritten);
  - `GrappleHook.luau` (new: head and cable visuals);
  - `Vault.luau` (grapple hand-over);
  - `MoveFoundationClient.client.luau` (fire rejects, state readout).
- **Server:** `MoveFoundation.luau` (fire / attach protocol, hook attributes, timeouts).
- **Config:** `CoreConfig.luau` (`Grapple` group).
- **Place:**
  - `C:\WORLD.EXE-Art\CoreRound\MoveYard\place\WorldEXE_CoreRound_MoveYard_v1.rbxlx`, SHA-256 `1760b11a632d493090bf3cd05b93e39b0c09c7187edfa01d8b55ab800c0a3067`. 34/34 scripts match the repo; no extra scripts; the temporary test module was removed before the save.
  - Identical backup `backups\07_grapple_v2_2026-12-02.rbxlx`. Backups 01–06 still verify. Manifest refreshed (18 files). Protected-items check 9/9 OK.

## 8. v2.1: fixes from the owner's THE FINALS grapple footage (2026-12-02)
- **Source:** the owner's recording `THE FINALS 2026-12-02 10-54-10.mp4`, SHA-256 `67827cfa…b6f6`.
  - Registered as `VS-20261202-owner-finals-grapple`, with lesson L-0203 (Draft).
  - Frames are private, because the HUD shows an account name.
- **Owner decision:** "All but confirm that cooldown was accurate to a real match".

| Fix | What changed | Measured (Studio, solo) |
|---|---|---|
| **Cooldown = real match** | Official THE FINALS 12.00 notes (2026-10-20; unchanged through 12.5.0): variable, from 4 s to 7.5 s depending on how long the grapple was active; one charge; the exact curve is not published. **The 0.9–1.7 s re-throws in the clip are a practice / event-arena effect, not a real match.** Now: counted from detach, 4 s + 3.5 s × (attached time / 4 s). | A 1.19 s attach left 5.04 s of cooldown (formula 5.04). |
| **Ceiling / overhang undersides** | Undersides can be grappled (`AllowUndersides = 1`). Two-stage arrival: swing **out past the rim** below the overhang, then up and back **over it**. With a ceiling right overhead there is no lift and a slight downward bias, so friction cannot pin you. Overlap hits at zero distance are ignored by the obstacle guard (that was the pin). | Overhang west edge: under → out past the rim → over → **landed on top** in 2.28 s. The arc overshoots by about 10 studs (tunable later). Overhang south edge: swung out and mantled onto the adjacent rooftop (0.72 s hand-over). |
| **Hanging / loose props** | Unanchored props are valid (`AllowLooseParts = 1`, never characters). The anchor rides on the part; the reel stops 6 studs short, so you hang and swing **below** it. **Server:** a moving prop that has left the fired line is accepted if the client names it and the server sees it within its size + speed reach. | Swinging cube on a rope: the server accepted it, the anchor followed (x 21 ↔ 36), the player swung beneath it (x 20 ↔ 45), and it auto-detached at 4.02 s. |
| **Ledge grab at arrival** | Near an arrival goal the grapple hands over to the mantle (`Vault.Try("grapple", dir)`, mantle detection reach + 2.5, because the cable holds you off the face). | Roof lip from the ground: mantle at 0.72 s, standing on the roof at 1.13 s. Before the fix the player overshot about 8 studs and dropped down. |
| **Living rope + sparks** | The rope is 8 striped yellow / black segments; it curls and waves while slack (flight, retraction) and is perfectly straight when taut. Sparks burst on impact and trickle from the anchor while attached (remote players too). | Visible in `evidence\G04_grapple_v21_firstperson_hand_rope.jpg` (taut striped rope, three-pronged head gripping, sparks). |
| **First-person throw** | `FPHand` (new): a minimal original glove + cuff + forearm in first person. It raises and throws on fire, holds while attached, then lowers; in first person the rope leaves this hand. Not a weapon viewmodel. | Visible in the same capture; the hand is gone after landing. |

- **Server:** no speed or vertical violations, and no false rejections in any v2.1 run.
- **Place:**
  - `WorldEXE_CoreRound_MoveYard_v1.rbxlx`, SHA-256 `79b36a8da1576385ed543078f5ea708f9266a7475f44fafa0877dcf85a913d32`. 35/35 scripts match the repo; no extra scripts.
  - Backup `08_grapple_reference_fixes_2026-12-02.rbxlx`. Backups 01–07 still verify.
  - The yard has a new hanging cube on a gantry (zone G).
- **Range is not changed:** the real grapple's maximum range is 25 m (about 87 studs, wiki); ours stays at the owner's 200 studs.
- **Not verified:**
  - two-client visibility of the rope, sparks and moving-prop anchors. Observers see a moving prop's anchor at its attach point, because only the attach point is replicated;
  - third-person footage of v2.1.

| AllowUndersides / AllowLooseParts / RimSearch (v2.1) | 1 / 1 / 14 | Ceiling grapples / loose props / how far the overhang rim is searched |
