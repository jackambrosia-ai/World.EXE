# Session 4 interfaces v2: destruction contract (S2) + hook API (S1), 2026-12-07

**Status:** v2.1, CLOSED 2026-12-07 (S1 accepted 2556895; S2 applied). Session 2 accepted B; Session 1 accepted A and the group rules, and its 2 fixes and 3 requests are applied (S4 commit after b9700db). It replaces `dfx-interfaces-S4-PROPOSAL.md`.
- It folds in Session 2's acceptance with 3 changes, Session 1's acceptance with 6 changes, and Session 1's group-HP rules.
- It is implemented only on S4's branch `proto/destruction-fx-v1`, in S4's isolated place. No S1 or S2 module or place was edited.
- **Group HP pooling is a proposed gameplay rule and needs owner approval** (see B4).

---

## B. Destructible tagging and reset contract (S2 ↔ S4, with S1 owning the numbers)

### B1. The breakable unit is a group

A **group** is one authored destructible element, such as a wall bay or a floor bay.

| Where | Name | Who writes it | Values / meaning |
|---|---|---|---|
| group container (Model or Folder), e.g. `BWA_Map.Destructibles.D01` | `DFX_Group` | S2 | Unique id (`D01`..`D16`). |
| same | `CC_Kind` | S2 suggests it; S1 confirms it with the numbers | `weak_wall`, `door`, `barricade`, `floor`, `cover`. Every member shares this one kind. |
| same | `DFX_Material` | S2 | `stone`, `concrete`, `wood`, `glass` or `metal`, or `main+secondary` (e.g. `stone+wood`). The first is the group's main material (sound, dust). |
| same | `DFX_Style` | S2 (optional) | `physical` (default), `corruption` or `simulation`. |
| same | `DFX_Desc`, `DFX_Alt` | S2 | Free text: what the group is, and which ordinary routes stay open when it opens or closes. Code does not read them; the validator requires `DFX_Alt`. |
| every **intact member** BasePart, i.e. any BasePart in the container that is not inside a stage folder | tag `CC_Breakable` | **S1, at integration, only on owner-approved groups** | S4 may tag groups in its own place for presentation tests; those are marked `DFX_TestOnly = true`. |
| same | `DFX_Material` (optional) | S2 | Overrides the material for that member (e.g. a glass pane in a wood frame). Without it, the member's own `Material` is used if it is one of the group's materials. Otherwise the group's main material is used. |
| same | `DFX_Order` (optional) | S2 | Sequence for `CollapseGroup`; without it, members go top-down. |
| child Folder of the container `DFX_Damaged` (optional) | | S2 | Authored damaged-stage parts. They are shown with their authored collision only while the group is damaged. **Default: they REPLACE the intact members**, which are hidden (collision and query off) while damaged. **A direct hit on a damaged-stage part damages the group** (`D.Damage`/`D.IsBreakable` resolve it), so a damaged door or cover is never immune. |
| same container | `DFX_DamagedMode = "overlay"` (optional) | S2 | Use this when the damaged folder only adds detail ON the intact members (crack panels, splinters). The members then stay visible and hittable. |
| child Folder of the container `DFX_Broken` (optional) | | S2 | Authored collapsed-stage parts (S2's `Collapsed`). Shown only while the group is broken. |
| permanent structure and **all imported meshes** | `DFX_Anchor = true` | S2 | Never breakable. The validator fails if an anchor is tagged `CC_Breakable` or sits inside a group. |
| loose dressing and cover | `DFX_Prop = true` | S2 | Never holds anything up. Not breakable in v1, but may become breakable later as a one-part group, with no map change. |

**Authoring rules for stage parts (closed with Session 1, 2026-12-07):**
1. **Damaged-stage parts in a group container must be authored queryable (`CanQuery = true`).** Otherwise shots pass through the replacement geometry.
2. **Stage folders directly on a single part (no group container) are not resolved to the part,** so part-level stage parts must be authored non-queryable (`CanQuery = false`). Nothing uses that form today.

**S2 action from v2.1:** done. S2 checked its 5 damaged stages (D01, D02, D03, D05, D09); all are full replacements, so none needs overlay. The original request: check each of the 8 groups that have a `DFX_Damaged` folder.
- If the folder is full replacement geometry for the bay (the `Intact` / `DFX_Damaged` / `DFX_Broken` layout suggests this), nothing to do.
- If it only adds pieces on top of the intact members, set `DFX_DamagedMode = "overlay"` on that container.

Renames for S2:
- `Destruct_Id` → `DFX_Group`
- `Destruct_Material` → `DFX_Material` (same `main+secondary` form)
- `Destruct_Desc` / `Destruct_Alt` → `DFX_Desc` / `DFX_Alt`
- stage folders `Damaged` → `DFX_Damaged` and `Collapsed` → `DFX_Broken`. `Intact` parts stay directly in the container; a folder named `Intact` is also fine.
- `Destruct_Role` → `DFX_Anchor` / `DFX_Prop`. A destructible is simply "inside a group".
- `BWA_Destructible` tag → not needed.
- `Destruct_Stage` → read-only `CC_State` on the container (`intact` / `damaged` / `broken`), written by the server.

A single BasePart with `CC_Breakable` and no `DFX_Group` keeps today's per-part behaviour (the yard). In that case the stage folders are children of the part, as in v1.

### B2. Server authority
- Only `CCDestruct` changes group state and stage collision during a round.
- S2's `MapState` preview switch is an edit-time and test tool only. If it is ever used live, it must call `CCDestruct.Resnapshot(container)` afterwards.
- The server mirrors `CC_State`, `CC_HpNow` and `CC_Hp` on the container, on every member and on every damaged-stage part, so existing S1 checks (`CCDestruct.Broken(part)`, `CC_State` / `CC_Kind` on a hit part) keep working unchanged. This happens only for groups with tagged members: an untagged group never looks breakable.
- `CC_State` values: `intact`, `damaged`, `broken`, and **`collapsing`**. `collapsing` marks members waiting their turn inside a `CollapseGroup` sequence: the group is already spent (no further damage), and they disappear in order.
- **`CollapseGroup` bypasses health.** It is an authoring and test tool. **Nothing in a round calls it** until the owner approves a trigger. `D.Reset()` stops any pending sequence (reset counter).
- A missing or unknown `CC_Kind` on a group logs a warning (`[CCDestruct] group … using weak_wall`). There is no silent fallback.
- With `WORLD_EXE_DFX` off, the legacy `cc_break` / `cc_crack` payloads carry `group` and `quiet` (true for every member after the first), so S1's placeholder can play once per group.
- `CCDestruct.Init()` registers every `DFX_Group` container at server start, tagged or not. It snapshots and hides the stage folders while all stages are in Workspace. `Map_SelfState` must be `false` before the server starts.

### B3. Reset uses ONE snapshot: the server snapshot (S2's `O_*` attributes are dropped)
- At registration, CCDestruct records:
  - each member's Transparency, Color, Material, CanCollide, CanQuery, CanTouch and CastShadow;
  - every descendant Decal and Texture Transparency, and the Enabled state of SurfaceGuis, Lights, ParticleEmitters, Beams and Trails;
  - the authored values of every stage-folder part.
- `Reset()` writes that snapshot back and hides the stage folders. **No part is ever destroyed or re-created**, so decals, textures and attributes survive.
- `Verify()` returns every property that differs (an empty list means an exact restore). Measured: 0 mismatches.
- Why the server snapshot: one source of truth that the map cannot drift from. It also covers decals, lights and Color/Material, which `O_*` did not, and adds no attributes to S2's parts.

### B4. Group HP, a PROPOSED GAMEPLAY RULE (owner approval needed; Session 1 reviews the diff)
1. Each `DFX_Group` has one HP pool equal to its kind's existing `ClassKit.Breakable.Hp`: weak_wall 300, door 160, barricade 120, floor 260, cover 220. A hit on any member damages the pool. Damaged (≤ 50 %) and broken apply to the whole group in one server step.
2. One `Area` or `Box` hit counts **once per group**, using the nearest member's distance for falloff.
3. No new numbers: `CC_Hp` is ignored for groups, and resistances and timing are unchanged. Whether 300 HP suits a whole wall bay is for the owner to judge by play-testing.

### B5. Client debris
Client debris is cosmetic only: never collidable, queryable or touchable, and never replicated. It is parented under `Fx.Folder()` (see A6).

---

## A. Hook API (S4 → S1), v2 with Session 1's 6 changes

S1 calls these from its `CombatFx` bridge at integration. S4 edits none of S1's modules and takes no dependency on S1's branch.

| # | S1 change | v2 |
|---|---|---|
| 1 | Keep `Fx.Sound` and every name | `Fx.Sound(name, at?, pitch?)` signature is unchanged. All 17 names keep working: throw, empty, reload, kill, hit_head, hit_body, zap, deny, charge_max, shockwave, rampage, boom, boom_small, pulse, beep, pad, block. Names without a new sound fall back to the old placeholder. `Fx.Play`, `Fx.Burst`, `Fx.Ring`, `Fx.Shards`, `Fx.Afterimage` and `Fx.Folder()` stay. |
| 2 | Impact opts | `DFX.Impact(pos, normal?, hitPart?, weapon?, opts?)`, with `opts = {own: boolean?, kind: "world"\|"body"\|"head"\|"muzzle_blocked", material: string?}`.<br>• `body`/`head`: no surface mark or chips. Hit sounds stay with `hit_confirm`.<br>• `muzzle_blocked`: a small puff, no mark.<br>• Others' impacts (`own = false`) are quieter.<br>• Without `hitPart`, the material is found by a short raycast. |
| 3 | No camera movement | `DFX.Explosion(pos, radius, kind?)` never moves the camera. It calls `DFX.OnShake(fn)` listeners with `(amount, pos)`, where amount is capped at `ShakeCap` 0.35 and scaled by quality. S1 forwards that to its own capped shake. The collapse creak and slab landing use the same request. Unknown `kind` falls back to `grenade`. |
| 4 | Break / Crack entry points | `DFX.Break(info)` and `DFX.Crack(info)`, where `info = {part, pos, cf, size, color, kind, cat, material}` (the `destruct_break` / `destruct_crack` payload). They are idempotent: when the server already sent `dfx_state` for that part, the second call does nothing. |
| 5 | One quality source | `DFX.Quality()` returns `"High" \| "Medium" \| "Low" \| "Minimal"`, and `DFX.QualityTier()` returns `"high" \| "low"`. `DFX.QualityChanged` is an RBXScriptSignal with `(name)`, also mirrored as the LocalPlayer attribute `DFX_Quality`. `SetQuality` also sets `Fx.Reduced` for Low/Minimal, so the old Reduced Effects switch follows. |
| 6 | Debris under `Fx.Folder()` | All DFX parts (debris, remnants, cracks, scorches, emit host) live in `Fx.Folder().DFX`, so S1's raycast exclusion covers them. Sound attachments sit on `workspace.Terrain` (Attachments, not parts). |

Unchanged: namespaced Sfx ids, `Sfx.Play(id, at?, opts?)`. `CC_Breakable` / `CC_Kind` stay S1 gameplay data. The CCDestruct reset fixes do not change break HP, resistance or timing.

Answers to S1's questions:
1. **Material:** `destruct_break` should pass the part's `DFX_Material` attribute when present. `DFX.Break` reads it from the part anyway.
2. **Server events:** client hooks with `own = false` are enough.
3. **Weapon fire:** one-shot per `weapon_fire` for now. Tails are baked into each shot.
4. **Hooks to add later:** surface footsteps, grapple fire and attach, and bullet whiz.
