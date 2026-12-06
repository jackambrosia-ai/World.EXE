# Lobby Character Customization v1: completion report

Session 1 (Combat), with Session 3 support. 2026-12-06. Covers the original directive and the Completion Directive of the same date.

**Status: complete except for one measurement.** True frame times could not be measured because the Studio window was never in the foreground (throttled to 15 fps). Everything else in the Completion Directive is delivered. Stopped for owner and ChatGPT review.

Labels: PASSED, FAILED, LIMITED, NOT TESTED. All input was scripted in Studio Play unless stated. Nothing here is a claim about how it feels.

## 1. Where things are

| Item | Value |
|---|---|
| Base | draft PR #25, branch `lobby/studio-lobby-v1`, commit `042aa08` |
| Branch | `lobby/customization-v1`, draft PR World.EXE #31 (base `lobby/studio-lobby-v1`), code commit `25218f5` |
| Lobby place | `C:\WORLD.EXE-Art\Studio\LobbyCustomize\place\WorldEXE_Lobby_Customize_v1.rbxlx` |
| Lobby place SHA-256 (read from the file after saving) | `4c610b9b5e17ffe7a344b4f9f98acbd368c9926b1cf4e94b91beb776090ae59b` |
| Saved-file check | 23 of 23 source files found exactly once in the file, byte-equal after line-ending normalisation; `HttpEnabled` false; no test leftovers |
| Matching backup | `...\LobbyCustomize\backup\WorldEXE_Lobby_Customize_v1_02_complete_4c610b9b_2026-12-06.rbxlx` (same hash) |
| Rollback | `...\backup\WorldEXE_Lobby_Customize_v1_00_start_2026-12-06.rbxlx` = original lobby `06ff256d…fd17f`; `..._01_checkpoint_...` = status-report checkpoint `aeabc24c…` |
| Original lobby place | untouched, still `06ff256d…fd17f` |
| First-person test checkpoint | `...\LobbyCustomize\place\WorldEXE_FPAnim_CosmeticsTest_v1.rbxlx`, SHA-256 `9e787200885c6bda8fa37cf593365f0bfb583a57e4e09b2daedc80f37ef07ef8`; backup `..._01_9e787200_...` |
| Combat place it was copied from | untouched, still `54f08253…7eee` (PR #30, `aea4d2c`) |
| Uploads, credits, paid services, DataStore, publishing, merges | none |

## 2. What changed since the status report

1. **Standing and sitting are animated.** She leans forward, the chair swivels toward the room, she rises, steps to the open floor and settles into the inspection pose (1.5 s up, 1.3 s down). The camera moves with her from the lobby marker to the inspection view; there is no cut or fade. Subtle idle motion (breathing, small head movement) runs while standing.
2. **Framing is solved from the free screen area.** The camera fits the chosen span of the character (full body, upper body, face, arms and wrists) into the rectangle left free by the panels, on every layout. Portrait no longer puts her head under the top bar.
3. **Menu reads as a product menu.** Item cards have thumbnails built from the item's own local parts, colour variants are swatch buttons, the rail shows a cyan dot for a worn slot and an amber dot for a slot that differs from the applied outfit, the selected card is tagged EQUIPPED or PREVIEW, the header says "PREVIEW // … // not applied", the apply button counts unapplied changes, conflicts say what they replace, unavailable categories say why. The first-person arms card is closed by default and the developer hint is hidden on this tab.
4. **Nothing is hidden when she sits.** Belt, footwear and arm items stay on in the chair. Pieces that collided with her arms or thighs slide to a seated offset instead (section 4).
5. **All 31 pieces were checked** against her mesh in five poses with a fit checker, and corrected where needed.
6. **Real first-person rig demonstration** in a separate copy of the combat place (section 5).
7. **Data architecture** documented and covered by a 23-check self-test (section 6, `APPEARANCE_SCHEMA.md`).

## 3. Presentation, camera and menu (Completion Directive 2, 3, 7)

| Check | Result |
|---|---|
| Stand-up and sit-down transitions run, chair returns to its exact place | PASSED |
| Camera returns to the lobby marker exactly (position, direction, field of view 51.5) after every exit | PASSED |
| Four views: full body, upper body, face, arms / wrists; reset view | PASSED |
| Zoom is clamped between full body and face; face close-up limited to ±55° turn | PASSED |
| Character stays inside the free area in all 4 views × 4 layouts | PASSED for 13 of 16 by mesh bounding box; the other 3 (desktop full body, desktop face, 1024×600 face) exceed it by at most 19 px of bounding box (hair and flared trousers), with the visible body inside in the screenshots |
| Turning: torso centre drifts 8 to 20 px over a full turn (pose is not symmetric) | PASSED |
| Standard desktop 1455×761 | PASSED |
| Smaller desktop 1024×600 (simulated frame) | PASSED |
| Phone landscape 844×390 (simulated frame) | PASSED |
| Phone portrait 390×740 (simulated frame): head below the top bar, whole body in the preview | PASSED |
| Turning does not fight item scrolling | PASSED by construction: dragging only starts on the stage area, which is a separate element from the scrolling item grid. Touch on a device NOT TESTED |
| Roblox platform buttons (top left) | LIMITED: Studio captures do not show them. Only the logo sits in that corner; no menu control is placed there. Needs a device check |
| Real phone or tablet | NOT TESTED. Every mobile result above is a simulated frame inside the desktop window; it proves layout and framing arithmetic, not device rendering, touch or performance |

Lesson L-0003 (core chat can cover top-left UI in emulated layouts, Draft, low confidence) was applied as a caution: no interactive control is in the top-left chat area.

## 4. Cosmetic clipping (Completion Directive 4)

Method: `CosmeticFitCheck` samples her own mesh surface (triangle corners, edge midpoints, centres) in each pose and reports the deepest sample inside any piece and the smallest gap. It matches Session 3's checker on their pieces. Poses: standing inspection, rise (mid transition, seat weight 0.4), sit (transition start), seated lobby idle, VR deployment. A part buried wholly inside the body is not detected (same limit as Session 3's tool).

Corrections made:

| Item | Problem found | Fix |
|---|---|---|
| PACK // COURIER, ANTENNA // RELAY | rear pieces overlapped her hair by 0.06 to 0.07 studs | rear pieces moved back 0.07 / 0.10 |
| BELT // CARGO | right pouch hit the forearm when seated (0.07) | seated offset for the pouch |
| SLING // HIP PACK | pack hit thigh and forearm when seated (0.11) | seated offset for the pack |
| RIG // THIGH | pouch hit by the hand when seated (0.07) | seated offset for the pouch |
| BELT // UTILITY, RUNNER // SHELL, BAND // PULSE (Session 3) | up to 0.02 when seated | Session 3's seated offsets and shortened straps, taken from their updated piece file |

Results after the fixes (deepest overlap in studs, any of the five poses):

| Group | Items | Result |
|---|---|---|
| Session 3's 10 pieces | all | 0.000 standing; at most 0.018 in the other poses. PASSED |
| My pieces that sit on the surface | cans, halo, visors, shield, mask, vest, knee guards, thigh rig, both belts, hip pack, both back items | at most 0.041. PASSED |
| My pieces that enclose a limb by design | boots, runners, both gloves, both sleeves, cap, bracer, wrist terminal | 0.04 to 0.17 reported because the limb is inside the piece. Reviewed by eye: PASSED, no body surface shows through |
| Floating by design | HALO // UPLINK (0.26 above the head) | intended |

Mixed outfits (three sample outfits and two test mixes) were viewed standing, seated, mid transition and in VR deployment (screenshots CZ_01, CZ_08, CZ_09, CZ_10). No interference between pieces was seen.

**Visibility exceptions (complete list):**
1. Headwear and face accessories are taken off while the VR headset is on her head during deployment, and return afterwards. The headset occupies the same space.
2. RUNNER // SHELL: one inner side panel on the left shoe is hidden while seated (Session 3's `hide` flag; the foot rests against the chair base there). The rest of the shoe stays.

Belt, footwear and arm items are never hidden for sitting.

Limit: this is rigid-part fit on the temporary reference rig. No cloth deformation was attempted, as directed.

## 5. First-person rig compatibility (Completion Directive 5)

A copy of the PR #30 combat place was made as a separate local checkpoint. The lobby's appearance data modules were added to it as a fixture folder (`ReplicatedStorage.LobbyAppearanceFixture`). The branches were not merged and the original combat place was not changed.

Flow: lobby appearance text → `FirstPersonBridge` (decode, validate, map, check ids against the real `FPAnimConfig`) → real `VM.Cosmetics` on the real rig, with the AR equipped.

| Appearance text produced by the lobby | Real rig received | Result |
|---|---|---|
| no cosmetics | gloves none, sleeve none, arm none | bare hands. PASSED |
| `gloves=gloves.standard#1` | gloves light_std | full gloves. PASSED |
| `gloves=gloves.fingerless#1` | gloves fingerless | fingertips show skin. PASSED |
| `upper=upper.sleeves_flare#1` | sleeve light_std | long sleeve to the wrist. PASSED |
| `upper=upper.sleeves_crop#1` | sleeve short | sleeve to the elbow, bare forearm. PASSED |
| `arm_acc=arm_acc.bracer_ember#1` (and without it) | arm heavy_plate (none) | forearm plate on / off. PASSED |
| cap + flare sleeves #2 + standard gloves #2 + guard plate + belt | gloves medium_std, sleeve medium_std, arm heavy_plate | mixed. PASSED |
| mask + crop sleeves + fingerless + bracer + pack | gloves fingerless, sleeve short, arm heavy_plate | mixed. PASSED |
| vest + standard gloves #3 + BAND // PULSE + an unknown headwear id | gloves heavy_std, sleeve none, arm none; the unknown id reported and dropped | fallback. PASSED |

States exercised with cosmetics on: hip, hip fire (ammo 20 → 15), ADS, ADS fire, reload (server-driven reload confirmed mid-clip and ammo back to 20), sprint, Shockwave ability. No cosmetic changed a pose, grip or clip. View-model cost per frame was the same with and without cosmetics (about 0.7 to 0.8 ms in the throttled window).

The adapter's mirror of the rig's cosmetic ids matches the real configuration ("mirror: match").

Observations for review, not changed:
- In ADS the forearm plate is large in the lower left of the view. It does not reach the sight.
- First person shows the rig's own colours for a mapped id (for example the plate is always ember), not the lobby colourway, except where a colourway maps to its own id (standard gloves, flare sleeves).
- BAND // PULSE and TERMINAL // WRIST have no first-person form yet and fall back to nothing.

**What this proves and what it does not.** It proves data compatibility: the text the lobby produces is accepted, validated and shown by the real combat rig. It does not prove loadout transfer: nothing carries an appearance from the lobby place to another place, and that is not authorized in this milestone. The small arms card in the menu remains as an inspection aid and is labelled as a fixture.

## 6. Data architecture (Completion Directive 6)

See `APPEARANCE_SCHEMA.md`. In short: body, skin, item definitions, selected items, colours and presets are separate; class and loadout are not in the appearance at all; ids are stable; the format is versioned; preview, applied and presets are independent copies; unknown ids, bad colours, wrong-body items and conflicts are cleaned without breaking the character; a new body is catalog rows plus optional socket offsets.

Self-test in the saved place: **23 passed, 0 failed.**

## 7. Performance (Completion Directive 8)

**Frame time: NOT MEASURED (pending).** The Studio window stayed in the background for the whole session, where Studio caps rendering at 15 fps (every sample read 66 ms). Access to the foreground window was requested through the coordinator and no answer arrived. No fps figure is claimed. To finish this, bring the lobby Studio window to the front and ask for the measurement; it takes about a minute.

What could be measured in the throttled window (same session, same camera per row, quality level 21):

| State | Draw calls | Triangles | Workspace instances | Client memory | Render CPU |
|---|---|---|---|---|---|
| Lobby, seated, no cosmetics | 50 | 34,311 | 1,957 | 1,678 MB | 4.5 ms |
| Lobby, seated, full outfit (9 slots, 64 parts) | 55 | 36,541 | 2,021 | 1,679 MB | 4.1 ms |
| Customize, standing, no cosmetics | 44 | 29,159 | 1,957 | 1,678 MB | 4.3 ms |
| Customize, standing, full outfit | 49 | 31,411 | 2,021 | 1,678 MB | 6.5 ms |

- A full outfit costs about +5 draw calls, +2,200 triangles, +64 instances and under 1 MB. Render CPU readings at 15 fps are noisy and are not a comparison.
- Menu UI: 547 instances before the page is first opened, 622 after every category has been browsed, unchanged after three more passes.
- Script cost per frame while the view is open (timed over 2,000 calls): pose solve 13 microseconds, moving 64 cosmetic parts in one bulk call 30 microseconds.
- **Geometry recreation:** turning, zooming, changing view and browsing categories built 0 parts. Changing one colour rebuilt only that item (14 parts for a 14-part item). Selecting the same thing again built 0. Changing an item rebuilt only that slot.
- 4 animated, 15 instant and 8 mid-transition enter / exit cycles left instance counts identical (workspace 2,005, UI 547), chair parts in place, wall visibility restored, 0 input connections held.

The original lobby place was not run side by side in this pass. The baseline row is the customization place with no cosmetics and the menu closed. Nothing here says anything about mobile performance.

## 8. Final regression (Completion Directive 9)

Re-run on the rewritten transition code:

| Check | Result |
|---|---|
| Apply, cancel, reset | PASSED |
| Outfit slot save and load; load does not apply | PASSED |
| Conflict (full shield removes the cap), also inside stored text | PASSED |
| Repeated entry and exit (27 cycles of three kinds) | PASSED |
| Camera restored exactly | PASSED |
| Respawn while the view is open: one UI, one character, view keeps working, exit restores the camera | PASSED |
| Match ready during the stand-up transition with an unapplied change: within 2 frames the view is closed, the camera is at the marker, the draft is discarded, the applied outfit is kept | PASSED |
| VR deployment with a customized character | PASSED |
| Return to lobby: applied outfit still worn, head items back | PASSED |

Reused from the status report because that code did not change: every item and colourway produces visible parts (31 items, 77 colourways), ITEM SHOP / BUILD / HOME tabs, real mouse drag and wheel.

**Unapplied changes when match ready interrupts:** discarded; the last applied outfit is kept (the recommended behaviour).

During one test pass a few real mouse clicks landed in the Studio window and changed the draft outfit. Those tests were re-run from a clean state; the results above are from the clean runs.

## 9. Evidence

Review ZIP: `C:\WORLD.EXE-Art\Studio\LobbyCustomize\LobbyCustomization_v1_review_2026-12-06.zip` (reports, schema, screenshots, videos, hashes).

Lobby (`evidence\`): CZ_01 full body with applied outfit · CZ_02 face view with an unapplied preview · CZ_03 back view and an unavailable category · CZ_04 arms / wrists · CZ_05 phone portrait (simulated) · CZ_06 phone landscape (simulated) · CZ_07 small desktop (simulated) · CZ_08 mid stand-up · CZ_09 seated with outfit (extra review light, not part of the place) · CZ_10 VR deployment with outfit · CZ_11 sample outfit as unapplied draft.

- `CZ_VIDEO_01_full_workflow_one_take.mp4`: one uninterrupted take, 29.9 s: home, stand up, items, colours, conflict, arms view, turn, face, apply, save outfit, sample outfit, cancel, sit down, play, match ready, VR deployment, return with the outfit.
- `CZ_VIDEO_02_menu_detail_slower_first_30s_only.mp4`: a slower pass through the menu; the recorder stops at 30 s, so it ends before the apply step.

First person (`evidence_fp\`): FP_01 to FP_14 stills (bare, full gloves, fingerless, long and short sleeves, forearm accessory, mixed outfits, in hip, reload, ADS, sprint and ability poses) · FP_VIDEO_01 bare / gloves / fingerless · FP_VIDEO_02 long / short sleeves / forearm accessory · FP_VIDEO_03 mixed outfits with real reload, sprint and ability. Each clip shows the lobby text and the rig ids on screen.

All videos are Studio captures at about 10 frames per second (the game ran at 15 in the background window). They show sequence and correctness, not smoothness.

## 10. Known limits

- Frame times pending (section 7).
- No real-device test; touch drag and pinch untested on hardware.
- Roblox platform buttons not visible in Studio captures.
- Temporary native-part pieces on a credited reference character. None of her geometry is in any piece. She has no hand mesh, so lobby gloves are simple shells.
- Hair, face, body and skin have no selectable assets and are labelled unavailable.
- No persistence, ownership, purchases, matchmaking or cross-place transfer.
- Other players do not see the outfit (client presentation only).

## 11. Remaining production character requirements

Not started and not authorized here; listed so the next decision has them in one place.

1. An original production base body (or three: Light, Medium, Heavy) with separable regions (hair, hands, feet, torso) so covered regions can really be hidden.
2. Rig data and a fit pass per body; socket offsets per body where proportions differ.
3. Skinned cosmetic meshes for clothing that must deform (sleeves, trousers, gloves); rigid pieces can keep the current method.
4. First-person forms for every arm, glove and sleeve item, with lobby colourways carried through.
5. A hand mesh on the display character.
6. Server-side validation and replication of the appearance, then ownership and persistence, when those are authorized.
7. A defined hand-over of the appearance from lobby to arena.
8. Real-device layout, touch and performance validation.

## 12. Shared knowledge

Vault index read at the latest remote state. L-0002 (verify the saved place from the file) was applied to both places. L-0003 was applied as a layout caution (section 3). L-0004 (solo tests cannot validate social mechanics): nothing here is a social mechanic; other players seeing an outfit is untested and listed as a limit. All three are Draft lessons and were used as cautions only.

New Draft lessons proposed from this work: L-0266 to L-0269 (preview / applied / preset separation by value; pose-dependent attachment offsets; one appearance text for third and first person with a mirror check; framing solved from the free rectangle and tested apart from the layout).
