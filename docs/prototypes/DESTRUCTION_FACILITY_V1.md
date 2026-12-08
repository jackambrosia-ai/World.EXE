# Destruction and Class Kit Test Facility v1: owner playtest guide (Session 4 part)

Session 4 wrote this part: the place, the areas, destruction, effects, sound, the controls and performance. Session 1 writes the class-kit and tuning part, and the combat bridge.
Every durability, presentation and tuning setting here is a **test preset**. None of them is an approved rule.

## 1. Open it

- **Place:** `C:\WORLD.EXE-Art\DestructionFacility\place\WorldEXE_CoreRound_DestructionFacility_v1.rbxlx`. See the report for its SHA-256.
- **Backup:** `C:\WORLD.EXE-Art\DestructionFacility\backup\FAC_01_playtest_2026-12-08.rbxlx`.
- Open the place in Studio and press **Play**. You spawn in the hub.
- The place is local only and uses no uploaded assets. The sounds play from the local Studio content folder (`sounds/worldexe_dfx`), as in DFX v1.

## 2. Getting around

- **Hub:** stand on a blue pad to travel to an area. Two more pads go to Session 1's Class Test Yard and Gun Lab.
- **Return:** the yellow pad in each area takes you back to the hub. The panel's Travel row does the same from anywhere.
- **Consoles:** each area has an in-world console. Hold **H** at it to reset that area. In A6, each collapse section has its own console that triggers it.

| Id | Area | What to try |
|---|---|---|
| A1 | Materials | One panel and one 3×3 tile wall each for stone, concrete, wood, glass and metal. The impact plates behind them cannot break; use them for bullet impacts per material. |
| A2 | Breaching | A closed room. Its walls are 5-stud panels in 2-panel segments. It has two wooden doors, two barricaded glass windows, a metal shutter, an interior wooden partition and crates. Make new routes in. |
| A3 | Floors and vertical | Floor 2 (concrete) and a roof (wood), each made of 2×2 tile groups. A ramp leads up from the west and stairs from the east. A shaft holds three stacked floors with a stair to the top. Use Slam and explosives from above and below. |
| A4 | Firing range | Five material lanes with marks at 10, 25, 50 and 100 studs. Plates at 25 and 50 break; the backstops at 100 do not. |
| A5 | Combat building | A furnished building with three storeys and a roof. It has breakable wall segments, glass windows, wooden doors, interior partitions, crates and metal shelves. The centre of each upper floor is breakable, in 2 groups per storey. The stairs are on the east side. |
| A6 | Controlled collapse | Three separate sections: 1) a physical stone bridge, 2) a digital-corruption wall, 3) a simulation-collapse tower. Collapse is manual only: no final collapse trigger is approved. |

## 3. Test panel (F8)

The panel is its own ScreenGui on the left (`FAC_DevPanel`), separate from the gameplay HUD. The mouse is free while it is open.
F8 was free: combat uses F4, G, B, `[`, `]`, `\`, Q, E, R, F, 1-3 and Z/X/C/V.

- **Class:** Light, Medium or Heavy. This sends Session 1's `mf_class` with preset `K`, which equips that class's full owner-selected kit.
- **Travel:** Hub, A1-A6.
- **Reset:**
  - **Reset this area** is an exact reset of the nearest area only. Collapses in progress there stop.
  - **Reset all** runs Session 1's yard reset: every breakable, the gadgets that have been placed, and the dummies.
- **Durability** (applies with a full reset):
  - **Per-part (baseline)**: each part has its own HP. This is the original behaviour and the default.
  - **Group pool (proposed)**: one HP pool per `DFX_Group`. This rule is not approved.
  - **HP ×0.5 / ×1 / ×2**.
- **Presentation:**
  - **DFX full**.
  - **DFX reduced**: forces the Low effects level.
  - **Legacy**: Session 1's original placeholder cubes and sound. Session 1's bridge steps aside in this mode.
- **Combat tuning:** Session 1's `CombatTuning` presets: A Baseline, B Near-miss fix, C Bullets chip walls. A change does a full reset. The panel also has a release-sync toggle (`CC_FpReleaseSync`).
- **Collapse:** Physical, Corruption, Simulation.
- **Effects quality** (local to you): High, Medium, Low, Minimal. F6 cycles through them and F7 switches the sound A/B.
- **Inspect:** aim at a part to see its kind, material, state, current and maximum HP, and whether it is in a group pool or per-part.
- **Stats line:** fps, live effects parts, remnants, the slowest handler time, and Sfx voices and pool size.

## 4. What changed underneath (S4 files)

- **`CCDestruct`:**
  - `Configure({ groups, hpScale })`, `Config()` and `ResetIn(root)`.
  - `CollapseGroup` works in both durability presets and stops on an area reset.
  - Resistance is read through Session 1's `CombatTuning` at damage time. The values are identical to ClassKit outside a tune-lab place.
  - The `legacy` presentation sends the original `cc_break` / `cc_crack` events.
- **`DFX`:**
  - `OnReset(root)` clears only that area.
  - Crack and dent overlays are capped per quality level: High 1200, Medium 700, Low 300, Minimal 0.
- **`Sfx`:** sound voices are pooled and reused instead of being created and destroyed for every sound.
- **New files:**
  - `FacilityServer.server.luau` (Studio-only; inert unless `Workspace.FAC_Facility`);
  - `DFX/FacilityClient.client.luau`;
  - `tools/studio/coreround/fac_10_build_facility.luau`.
- **Place edits:**
  - The movement yard, movement course and DFX demo bay were removed from this copy.
  - The Class Test Yard pads that used to go to them now return to the hub.
  - Workspace attributes: `WORLD_EXE_TuneLab = true`, `CC_TunePreset = baseline`, `CC_FpReleaseSync = false`.

## 5. Performance (Studio Play Solo, one client; desktop only, no mobile claim)

| Test | Server `Area()` time | Server Heartbeat max | Client |
|---|---|---|---|
| 10 RPG blasts, repeated (0.5 s apart, A2), High | 14.7 ms total (about 1.5 ms per blast) | 19.0 ms | slowest handler 8.6 ms |
| 8 RPG blasts in one frame (A5), High | 10.9 ms total | 18.9 ms | |
| Same 8 blasts, Minimal, 3 runs | 9.2-10.5 ms | 18.9-19.8 ms, no frame over 30 ms | slowest handler 2.9 ms |
| Sound build-up | | | 292 sounds played; 37 pooled voices created and 255 reuses (High) |
| Cleanup (Reset all after the stress test) | | | 2,842 effects parts → 0 |
| Overlay cap (stress test repeated) | | | effects parts 2,842 → 1,849, overlays capped at 1,199 |

- **The 56 ms Minimal-quality server frame from DFX v1 did not come back.** Three repeated Minimal runs, with frames over 30 ms logged, found none; the worst frame was 19.8 ms. The most likely explanation is a one-off stall in the shared Studio Play Solo process, not the destruction code. Sound pooling also removes the per-sound create and destroy work.
- **The client frame rate here is not valid.** The Studio window was in the background, which caps it at about 15 fps. The handler times are the code's own work per frame. A foreground run and a two-client run are still needed.

## 6. Known limits

- The building art is grey-box native parts.
- In-world material labels are small; the panel's Inspect line is the exact reading.
- Area reset clears client effects in that area only. Bullet-hole decals stay until they time out.
- Reset all also resets the Class Test Yard.
