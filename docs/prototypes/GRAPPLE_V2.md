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

## 9. v2.2: focused corrections, security hardening, multiplayer preparation (2026-12-02)
- **Scope:**
  - the v2.1 design and tunings are unchanged: Range 200, ExtendSpeed 420, PullSpeed 62, MaxSpeed 72, attached 4 s, cooldown 4–7.5 s, miss 0.4;
  - the cooldown curve is our linear reading of "4 s to 7.5 s by active time", **not an official formula**.
- **Not done (out of scope):** no rebalancing, no cable wrapping, no networking rewrite.
- **Status keys:** PASSED / FAILED / LIMITED / NOT TESTED.
- **Test basis:** every result below is solo Studio (one client + server); none of it is two-client evidence.

### 9.1 Root causes and fixes
| # | Issue (reproduced before the fix) | Root cause | Fix |
|---|---|---|---|
| A1a | A forged end with `n = 0` **ended the live attachment n = 1 after 0.05 s**. | `mf_grapple_end` ignored `n` and always cleared the shot and the grapple. | An end now affects only the shot or attachment with the **same n**; anything else is logged `grapple_end_ignored`, with no reply and no state change. |
| A1b | An end for the previous `n = 1` **cancelled the newer shot n = 50**. | Same as A1a. | Same as A1a. |
| A1c | A duplicate attach for the active `n = 2` gave a server `reject active`, and the **client detached**. | The attach refusal path cleared any shot and replied with a reject; the client's `OnReject` ignored `n`. | A duplicate attach for the active n is ignored silently. A mismatched or old n gets `no_shot` **without touching the newer shot**. The client acts on a refusal only if its n is the current one. |
| A1d | Fire accepted `n = 50`, then `n = 2` (no order check). | Any number, or a non-number coerced to 0, was accepted. | Fire n must be an integer from 1 to below 2^31 and **larger than every accepted fire** (`bad_seq` / `stale_seq`). |
| A2 | The server never ended an attachment by itself, except the 4.75 s timeout. | No lifecycle checks in `Update`. | The server ends it on `anchor_gone`, `dead`, `stunned`, `ineligible` (class change), `leash` (root more than Range + 20 from the anchor) or `timeout`. The client follows a server-side end (`server_end`) once the server has confirmed the attachment. |
| B | Observers drew a moving prop's anchor at its **attach point** (static world attribute). The loose-prop slack (part size / 2 + speed × latency) was unbounded for big or fast parts, and the client-named part was trusted. | Only `MF_GrapplePt` was replicated. The slack scaled with part size and speed. | See 9.2. |
| C | The no-input over-the-rim arrival went **8.1–8.9 studs past the goal** (west / south / east rims). An anchor within about 1.6 studs of the rim got **no goal** (hung until the timeout). | The reel eased only inside NearDistance (7), but stopping from 62 studs/s needs about 8.6 studs. Sideways carry from the rim waypoint was only lightly damped (0.35 / s). The rim probe stepped *outside* the slab. | In the final goal stage the reel follows a braking profile, reel ≤ √(2 × `GoalBrake` 220 × distance left). With **no steering input** within `GoalSettleDistance` 10, the sideways speed is damped at `GoalSettleDamp` 6 / s; steering keeps the normal damping. The rim probe may step back inside the slab. |
| — | Test hook `Release` called a removed function. | Left over from v1. | It taps (detaches or cancels). Studio-only. |

### 9.2 Moving-prop anchor sync (B)
- **Server anchor:**
  - The server stores the **server-confirmed part**: the one its *own* ray hit.
  - It also stores the point and normal **in that part's local space**.
- **Replication:**
  - An **ObjectValue** `MF_HookPart` under the character, plus attributes `MF_HookLocalPt` / `MF_HookLocalN`.
  - `MF_GrapplePt` / `MF_HookNormal` stay as the world-space fallback.
  - No per-frame remotes.
- **Loose-prop attach validation:**
  - The client's part is only a hint.
  - The point must lie within (speed capped at `LooseMaxSpeed` 60) × latency + tolerance of the part's actual **box**.
  - The prop must have been on the fired line: its distance from the line must be at most (capped speed × time since the fire) + tolerance.
  - The prop must be in range, and the server's own ray from the fire origin must hit it.
  - The owner's part-local contact is used, **clamped into the part's box**. Measured: re-deriving it from the world point put observers up to 1.9 studs off on a spinning cube.
- **Observers:**
  - Reconstruct the anchor every frame from the part's CFrame.
  - If the point has not arrived yet (late or out-of-order replication), the head holds where the extension had it.
  - The anchor is removed together with the hook state on any end.
  - Characters stay non-grappleable.

### 9.3 Results (solo Studio; before / after where reproduced)
| Test | Result | Status |
|---|---|---|
| Stale end while attached | Before: ended n = 1 after 0.05 s. After: ignored; server and client stay attached. | PASSED |
| Late end after a newer fire | Before: cancelled n = 50. After: ignored; the new shot is still extending. | PASSED |
| Duplicate attach | Before: client detached. After: `grapple_dup` is logged; both stay attached. | PASSED |
| Old attach vs newer shot | `no_shot`; the newer shot is untouched. | PASSED |
| Malformed n (string, 1.5, missing, NaN, −3) | Logged and ignored; no state change. | PASSED |
| Replayed / lower fire n | `stale_seq` / `bad_seq`. | PASSED |
| Duplicate end after release | Ignored; the cooldown is unchanged. | PASSED |
| Unauthorized attach (no fire) | `no_shot`. | PASSED |
| Forged dynamic anchors | All refused: moving cube off the fired line (`off_line`), own character part (`los`), anchored wall named as loose (`range`), 60×2×60 loose part far away (`range`), point beside the part (`los`). | PASSED |
| Overhang no-input arrival (west / south / east) | Past the goal: before 8.1 / 8.9 / 8.3 studs, after **1.7 / 1.4 / 1.6**. Settled 1.4–1.7 studs from the goal. Horizontal speed at detach: before 23.5 / 8.4 / 26.8, after 1.4 / 0.6 / 2.1. Anchor 0.3 studs from the rim: now gets a goal and lands (1.7). | PASSED |
| Ground → roof (Roof1 lip) | Landed on the roof in 0.91–0.93 s (pre-fix tuning: 1.05 s). No mantle hand-over **in either version from this spot**: the probe returns `too_tall` / `step`, as it does pre-fix. | PASSED (mantle hand-over not re-shown) |
| Roof → roof, no input | Landed on the next roof in 0.86 s, peak 65 studs/s, 24 studs/s carried at landing. | PASSED |
| Hanging cube, moving + rotating | Server accepted it as loose. Observer reconstruction (from the replicated ObjectValue + local point, read on the owner client) stayed within **0.41 studs** of the owner's anchor (before the local-point fix: 1.93). Hung beneath it; `time` end at 4.07 s. | PASSED |
| Cube driven at ±80 studs/s | Stayed attached; the anchor stayed on the cube (≤ 2.3 studs from its centre); player speed ≤ 69. | PASSED |
| Cube destroyed while attached | Server `anchor_gone` in 0.017 s; ObjectValue removed; client `anchor_gone`. | PASSED |
| Manual release | Server `release`; cooldown 4.2 s left. | PASSED |
| Jump release | Injected Space did not reach `JumpRequest` in this session; both runs timed out at 4.0 s. The code path is unchanged since v2.1, where it passed. | LIMITED |
| Stun while attached | Server `stunned` 0.02 s after the stun; client `stunned`. | PASSED |
| Class change while attached | Server `class_change`; client `unequip`. Cooldown **kept** across Light → Medium → Light (2.8 s left; re-fire refused `cooldown`). | PASSED |
| Death while attached | Server `dead` in 0.02 s; client idle; no rope beams left enabled. | PASSED |
| Disconnect | `OnLeave` clears the state and the character is removed. Not exercised with a real disconnect. | NOT TESTED |
| Speed allowance abuse (forced 130 studs/s) | Logged as `speed_violation` inside the grapple window (cap 84) and outside it (cap 52). **Detection only, no correction.** | LIMITED |
| Remote visuals: extension, attach orientation, hand rope, moving anchor, sparks, retraction, no leftovers, late / out-of-order replication | Code paths are in place. Only the owner-side replica of the ObjectValue math was measured (above). | NOT TESTED (needs two clients) |

### 9.4 Security boundaries (A3) — what the server does and does not guarantee
- **Model:** the grapple is **not fully server-authoritative**. Character physics stay client-owned (Roblox default). The server judges:
  - fire: eligibility, cooldown, stun, alive, origin near the root, sequence;
  - attach: the recorded fire line, range, travel time, its own line of sight, surface, part;
  - lifetime: timeout, anchor, death, stun, class, leash.
- **Bounded:**
  - an attachment lasts at most 4.75 s;
  - it cannot start inside the cooldown (4–7.5 s from detach, kept across class change and respawn);
  - it cannot attach without a matching recorded fire;
  - it cannot be replayed.
- **Remaining limit 1:** while attached (and 1 s after), the grapple speed cap of 84 studs/s applies. A modified client can move up to 84 studs/s for at most about 5.75 s per cooldown cycle without a flag.
- **Remaining limit 2:** the speed monitor **logs** violations; it does not correct or kick. A match build needs server-side correction or reconciliation. That is a networking change, not done here.
- **Remaining limit 3:** a client can choose *where* along a valid fired line it attaches: it can stop early, within the tolerance of the server's ray. It cannot attach through geometry.
- **Remaining limit 4:** forging a high fire n locks out only that client's own later grapples, until it rejoins.

### 9.5 Two-client test plan (prepared; **not run, owner approval required**)
1. **Setup:**
   - Studio → Test → **Server + 2 Clients**, MoveYard place.
   - Both clients choose Light A; the PlayerList stays hidden in captures.
   - The owner starts the session; I only drive the clients and read the logs.
2. **Remote visuals:** from client B, watch client A:
   - ground → roof;
   - the overhang rim;
   - the moving cube;
   - a manual release.

   Check on B:
   - the extension speed and direction;
   - the head orientation on attach (pointing into the surface);
   - the rope from A's hand;
   - sparks on attach;
   - the moving anchor following the cube (distance from A's own anchor, logged on both);
   - retraction;
   - no hook left after release.
3. **Cleanup on B:**
   - A dies while attached;
   - A changes class while attached;
   - A leaves the game while attached.

   B must show no rope, head or sparks within 0.5 s.
4. **Late / out-of-order replication:**
   - Studio network settings, incoming replication lag of 0.2 s, then 0.5 s;
   - repeat step 2;
   - no flicker, no head snapping to the origin, no stuck hooks.
5. **Server lifecycle under latency:** with 0.2 s lag:
   - the stale-end / duplicate-attach checks from 9.3;
   - a server timeout;
   - destroying the cube while attached.
6. **Pass:** every item matches on both clients. Report PASSED / FAILED per item with captures.

### 9.6 Files, place, evidence
- **Code:**
  - `MoveFoundation.luau`: sequence rules, anchor part, lifecycle, bounded loose-prop slack;
  - `Grapple.luau`: braking + settle, rim probe, `OnReject(n)`, `server_end`, observer anchor reconstruction, sends the part-local point;
  - `MoveFoundationClient.client.luau`: passes the reject n; test hook `Release` fix;
  - `CoreConfig.luau`: `GoalBrake`, `GoalSettleDistance`, `GoalSettleDamp` (arrival); `LooseMaxSpeed`, `ServerLeashSlack` (security bounds).
- **Place:**
  - `WorldEXE_CoreRound_MoveYard_v1.rbxlx`, SHA-256 `aacc63d50d55bece959e60f5be894e3a252e7e6f1728c7079154c47b1a2e4f40`;
  - 35/35 scripts match the repo; no extra scripts;
  - no test attributes or harness left.
- **Backup:** `09_grapple_v22_2026-12-02.rbxlx`.
- **Clips:**
  - `evidence\G05_grapple_v22_thirdperson_rim_arrival.mp4`: under the overhang → over the rim → stands still on top;
  - `evidence\G06_grapple_v22_firstperson_moving_cube.mp4`: hand throw, striped rope to a moving, spinning cube, hanging beneath it.
- **Unresolved:**
  - two-client verification (9.5);
  - jump release by real key input;
  - a real disconnect;
  - speed correction (detection only);
  - the mantle hand-over from the Roof1 test spot (it lands instead, before and after).

## 10. v2.3: ground pulls and pull direction (owner request 2026-12-02)
- **Owner request:** "do the ground-pull fix here, and any direction pull fix to make it more accurate to the feel of the reference".
- **Reference:** owner clip `VS-20261202-owner-finals-grapple`, SHA `67827cfa…b6f6` re-verified. The frames stay private (the HUD shows an account name).
  - **About 33.0–36.4 s:** fired from height at the street ahead; sparks on the floor at about 33.3 s; yanked down and forward; skimming the street at speed by about 35 s, steering along the curb. **It never stops on the anchor.**
  - **About 38–40 s:** a floor anchor on a lower level; the slack rope lies on the floor; ends in a ledge-grab mantle.
- **Unchanged:** Range, speeds (PullSpeed 62, MaxSpeed 72), cooldown and rim arrival. The movement carry cap (37 studs/s in the yard) is shared with slides and is not changed.

### 10.1 Root causes and fixes
| Gap | Root cause | Fix |
|---|---|---|
| The yard's ground could not be grappled at all | Ground tagged `MF_NoGrapple` in v1 | Tag removed (builder + place). |
| A floor anchor was a **destination** | A top-surface anchor always became an arrival goal: v2.2 braking plus `landed` stopped you on it | **Ground anchor:** a top surface at most `GroundAnchorRise` 2 studs above your feet. No goal, no near-easing or braking. The cable lets go at `GroundThroughDistance` 5 studs (or once you are moving past it) with the speed kept (`through`). No landing-assist hop. |
| Downward pulls were floaty | GravityScale 0.3 applied whatever the cable direction | The reduced gravity fades to full gravity as the cable slopes down to `DownPullSlope` 0.5 (about 30°). Upward pulls are unchanged. |
| Little control along the floor | Steering across a nearly flat cable used the swing value (60) | Ground pulls steer with `GroundSteerAccel` 140. Air and wall pulls keep 60. |
| (test finding) Ledge-grab fired on a flat-ground pull | Not a grapple fault: the test lane started against the 6-stud Mantle6 block | Clear lanes used for the measurements. |

### 10.2 Measured (solo Studio, holding W unless noted; before = v2.2)
| Test | Before | After | Status |
|---|---|---|---|
| Roof edge → street 49 studs below | Ground in 0.8 s; **stopped on the anchor** (`landed`, 15 → walk 17.7 studs/s) | Pulled through in **0.6 s**, peak 74; 55 studs/s at release → 33 / 29 / 21 at +0.5 / 1 / 2 s; **58 studs past the anchor** | PASSED |
| Flat ground pull (anchor ~28 studs) | Not possible on the yard ground (no-grapple). Where it attached: `landed`, 26 → walk | Pulled through in 0.4 s; 65 at release → 33 / 29 / 21; 58 studs past | PASSED |
| Running (23) + flat pull (anchor ~50 studs) | — | 0.8 s; 71 at release; 63 studs past | PASSED |
| Flat pull holding W + D (steer) | — | Same speeds; curved off the line (45 studs past instead of 58) | PASSED |
| Flat pull, no input | — | Pulled through at 67; stops on release (standard walking control with no input, unchanged) | PASSED (by design) |
| Overhang rims, no input (regression) | 1.4–1.7 past the goal | 0.6 / 0.6 / 2.2 | PASSED |
| Ground → roof lip (regression) | Landed 0.91 s | No input: ledge-grab mantle hand-over at 0.6 s. Holding W: landed 0.9 s | PASSED |
| Roof → next roof (anchor on the next roof top) | Landed on it, 0.86 s | **Behaviour change:** a roof top level with your feet is now a ground anchor, so you are pulled through (0.6 s). With W you keep running (29 studs/s at +0.5 s) and can run off a small roof; with no input you stop at the anchor | PASSED; owner decision |
| Hanging cube | Hang beneath | Not re-run: loose parts are never ground anchors and that pull points upward (code path unchanged) | NOT TESTED (unchanged path) |
| Server | — | No speed / vertical violations and no rejects in any v2.3 run (the only flags are teleports from the test harness moving the character) | PASSED |
| Two clients | — | Not run (owner approval pending, §9.5) | NOT TESTED |

### 10.3 Open / owner decisions
- **Roof-level anchors: DECIDED (owner, 2026-12-02): "keep pull-through".** A roof top level with (or below) your feet is a ground anchor: you are pulled through it with your speed kept, and you choose where to stop.
- **Carry cap:** released speed drops to the shared 37 studs/s carry cap within about 0.5 s. A longer skim would need that shared cap changed; not done.
- **Not done:** rope draping on the floor (visual); ledge-grab hands (visual).
- **Clips:**
  - `G07_grapple_v23_thirdperson_roof_to_street_dive.mp4`: the third-person camera faced the character's front, so the dive reads poorly;
  - `G08_grapple_v23_firstperson_ground_pull_steer.mp4`: throw, rope, ground pull with a steer.
- **Place:** SHA-256 `f522718bfba1bfd434b7f91c3b2cae84bcb9e91013ddcc156b98854fd7d1fe1a`, 35/35 scripts match the repo, backup `10_grapple_v23_ground_pull_2026-12-02.rbxlx`.
