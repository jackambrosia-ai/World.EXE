# WORLD.EXE appearance schema, version 1

Lobby Character Customization v1 (2026-12-06). Source of truth: `src/ReplicatedStorage/LobbyShared/Appearance/`.
This document describes the data only. Nothing here is saved, owned, purchased or sent to another place.

## 1. What is kept separate

| Thing | Where it lives | Notes |
|---|---|---|
| Body variant | `appearance.body` → `CosmeticCatalog.Bodies[id]` | One row per body: display rig data, first-person body id, optional socket offsets. Not a cosmetic, not a class. |
| Skin | `appearance.skin` → `CosmeticCatalog.Skins[id]` | Separate from body and items. |
| Cosmetic inventory definitions | `CosmeticCatalog.Items[id]` (+ `CosmeticPiecesS3`) | Static data: slot, name, colourways, pieces, conflicts, hidden regions, first-person mapping. |
| Selected items | `appearance.slots[slotId] = itemId` | At most one item per slot. |
| Colour variants | `appearance.colors[slotId] = n` | Index into the selected item's `colorways`. |
| Outfit presets | `AppearanceSession.presets[n]` | A full appearance copied by value. Session only. |
| Gameplay class | not in the appearance | BUILD / KIT is a separate tab and separate data. |
| Weapon and gadget loadout | not in the appearance | Same. |

An appearance has exactly these keys: `schema, body, skin, slots, colors`. The self-test fails if another key appears, so gameplay statistics and hit volumes cannot be reached from it.

## 2. The appearance table and its text form

```lua
appearance = {
    schema = 1,
    body   = "neto_ref",
    skin   = "skin.default",
    slots  = { headwear = "headwear.clip_relay", waist = "waist.belt_utility" },
    colors = { headwear = 2, waist = 1 },
}
```

Text form (what the lobby produces and what the first-person bridge reads):

```
v1|neto_ref|skin.default|headwear=headwear.clip_relay#2;waist=waist.belt_utility#1
```

`v<schema>|<body>|<skin>|<slot>=<item>#<colour>;…`, slots written in menu order. `Schema.encode` / `Schema.decode` round-trip exactly.

## 3. Stable identifiers

- **Slot ids** never change meaning: `body, skin, hair, face, headwear, face_acc, upper, lower, gloves, footwear, back, arm_acc, waist`.
- **Item ids** are `<slotId>.<name>` and are never reused for a different item. A removed item keeps its id retired.
- **Colourways** are addressed by index within an item. Append new colourways at the end; never reorder.
- **Body ids** and **skin ids** are plain strings in the catalog.

A new category is one row in `AppearanceSchema.Slots`. The menu rail, the renderer and the first-person adapter are driven by that list.

## 4. Versioning

`schema` is an integer. `decode` refuses text with a higher version than the code knows (returns nil; the caller keeps the default appearance). When the format changes, raise `VERSION` and add an upgrade step in `decode` for older text. Version 1 has no older form.

## 5. Validation (never leaves a broken character)

`Schema.validate(appearance, catalog)` returns a cleaned copy and a list of issues. It never throws.

| Input problem | Result |
|---|---|
| Unknown item id | That slot is dropped; the rest stays. |
| Item stored under the wrong slot | Dropped. |
| Colour index out of range (0, 99, …) | Clamped into the item's range. |
| Unknown body or skin | Falls back to the catalog defaults. |
| Item not allowed on this body (`item.bodies`) | Dropped. |
| Two items that conflict inside one stored outfit | Resolved in menu order: the earlier slot wins. |
| Newer schema version or unreadable text | Refused; the previous appearance is kept. |

Live equipping (`AppearanceSession:select`) refuses unknown ids and removes the clashing item instead of keeping both.

`AppearanceSelfTest` runs 23 checks on these rules (result in the saved place: 23 passed, 0 failed):

```lua
return require(game.ReplicatedStorage.LobbyShared.Appearance.AppearanceSelfTest)()
```

## 6. Preview, applied and presets

`AppearanceSession` holds three independent values:

- `draft`: what the menu shows on the character (preview).
- `applied`: the outfit the lobby character wears outside the menu.
- `presets[1..3]`: saved outfits.

Every transfer between them is a copy (`Schema.clone`), so changing one never changes another. `apply` copies draft to applied. `cancel` copies applied to draft. `savePreset` copies draft to a preset. `loadPreset` copies a preset to draft and does not apply it.

**Match ready or leaving the tab with unapplied changes:** the draft is discarded and the last applied outfit is kept. This is the behaviour recommended in the completion directive.

## 7. Cosmetic item definition

```lua
{
    id = "waist.belt_cargo", slot = "waist", name = "BELT // CARGO", temp = true,
    colorways = { { name = "GRAPHITE", primary = Color3, accent = Color3, fp = { ... }? }, ... },
    pieces = { { attach = "LowerTorso", shape = "Block", size = Vector3, cf = CFrame, color = "primary" | "accent" | Color3,
                 seated = CFrame?, seatedSize = Vector3?, seatedHide = true? }, ... },
    hides = { "hands" }?,          -- body regions the item covers (data; see section 9)
    conflicts = { "headwear.cap_signal" }?,
    bodies = { "neto_ref" }?,      -- restrict to some bodies; nil = every body
    fp = { gloves | sleeve | arm = id }?, fpNote = "text"?,
}
```

Attachment convention: every piece is placed in the frame of one R15 part (origin at the part centre, +Y up, -Z the character's front, +X the character's right).

### Pose-dependent attachment

A piece may carry a second placement for the seated lobby pose. The renderer blends `cf` to `seated` by a seat weight (1 in the chair, 0 standing; it follows the stand-up and sit-down transition). `seatedSize` switches at the half-way point. `seatedHide` hides one piece while seated and is a documented exception, not a default. No item is duplicated for the seated pose.

## 8. Body variants (Light, Medium, Heavy later)

Adding a body is catalog data only:

```lua
Catalog.Bodies.light = { id = "light", name = "LIGHT", rig = <display rig data>, fpBody = "Light",
                         sockets = { Head = CFrame.new(0, 0.1, 0), ... } }  -- optional per-part offsets
```

- The menu lists whatever is in `Bodies`.
- The renderer re-seats every piece through `sockets[attach]` (both the standing and the seated placement) and rebuilds when the body changes.
- `item.bodies` restricts an item to some bodies; validation drops it on another body.
- The first-person adapter reads `fpBody`.

The self-test adds a temporary test body and a body-restricted item, checks validation and the first-person mapping, and removes them again. What a new body still needs outside this data: its own display mesh and rig data, a fit pass of the pieces on it (the fit checker takes any rig), and the owner's visual approval.

The system is not tied to the Neto reference: her mesh is one `Bodies` row, and no cosmetic piece contains her geometry.

## 9. Hidden body regions

Items can name regions they cover (`hair_top, hair_back, face_upper, face_lower, torso, arms_upper, arms_lower, hands, legs_upper, legs_lower, feet, midriff, neck, ears`). The renderer computes the union and exposes it. The v1 reference display is one baked mesh per R15 part, so nothing is actually hidden yet; a production character with separable regions can read the same set.

## 10. First person

`FirstPersonAdapter.toFirstPerson(appearance, catalog)` returns the table the First-Person Animation Foundation accepts (draft PR #30, commit `aea4d2c`):

```lua
VM.Cosmetics({ body = "NetoRef", gloves = "fingerless", sleeve = "short", arm = "heavy_plate" })
```

Mapping: slot `gloves` → `gloves`, slot `upper` → `sleeve`, slot `arm_acc` → `arm`. An item (or one colourway of it) names the first-person id in `fp`.

**Fallback when a cosmetic has no first-person form:** that first-person slot is `"none"` (bare hand, no sleeve or no forearm accessory). Slots that first person never shows (headwear, face accessory, back, waist, lower body, footwear) are ignored. An unknown body falls back to `"Medium"`. `fpNote` carries a short text for the menu when the first-person look differs from the lobby look.

`FirstPersonBridge(text, FPAnimConfig)` is the fixture used in the combat test place: it decodes and validates the text, maps it, and checks every id against the real rig configuration (not the adapter's mirror). It also reports whether the mirror still matches the rig.

Demonstrated: the same text produced in the lobby drives the real rig in a separate local copy of the combat place. Not implemented and not authorized in this milestone: carrying the appearance from the lobby place into another place.

## 11. Not in version 1

No ownership, no persistence (no DataStore), no purchases, no cross-place transfer, no server replication of the appearance to other players.
