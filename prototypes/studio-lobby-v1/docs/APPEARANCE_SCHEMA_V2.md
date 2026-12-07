# WORLD.EXE appearance schema, version 2, and collection data

Modular Character Foundation v1 (owner directive 2026-12-06), Session 1. Branch `character/modular-foundation-v1`, built on Lobby Customization v1 (draft PR #31, `536815b`). Version 1 is described in `APPEARANCE_SCHEMA.md` and stays valid as history.

**State of this work:** data layer and its self-test only. Tested as pure data in a Studio Edit session (87 checks passed, 0 failed, including the facial-feature additions of section 8). The menu, the renderer and the lobby place have NOT been run with these changes yet, and no character mesh is integrated. Nothing is saved, owned, bought or uploaded.

Source: `src/ReplicatedStorage/LobbyShared/Appearance/`.

## 1. What changed from version 1

| Review finding or directive item | Version 2 |
|---|---|
| Colourways should have stable identifiers | Every colourway has an `id` that is unique in its item and never renamed. The appearance stores the id. Text form `slot=item@colourway`. Reordering a colourway list no longer changes stored outfits (tested). |
| Masculine and feminine body selection | Catalog rows `fem_medium` and `masc_medium` (`fit` = `f` / `m`). `Session:setBody` changes the body in the preview only; apply and cancel work as for any other change. Both rows are marked `pending` until their display meshes exist and are approved, so they are listed but not selectable. |
| Independent undershirt and outerwear layers | Slot `upper` is split into `undershirt` and `outerwear`. Version 1 `upper` loads as `outerwear`. |
| Removable face masks; hair and facial appearance | `face` (facial appearance), `hair`, new `hair_acc`, `face_acc` (masks). Each is its own slot, so a mask or a hairstyle is removed without touching the head. |
| Fitted variants for compatible bodies, one logical id | `item.fits = { f = {...}, m = {...} }`. One item id, one fitted variant per body fit. A body change keeps every piece that has a variant for the new body, with its colour, and names the ones it had to drop. |
| Hidden body regions | Region list matches the split production body (`torso_upper`, `midriff`, `torso_lower`, …). A fitted variant can carry its own `hides`. `Schema.hidden` returns the union. Actually hiding mesh regions needs the production body; that part is not built. |
| Consistent first-person and third-person colourways | `FirstPersonAdapter.toFirstPerson` returns `tint[sleeve|gloves|arm]` = the same colourway record the third-person renderer reads. The first-person rig of PR #30 does not read `tint` yet; wiring it is an integration step. |
| Validation hardened before a server accepts client data | `decode` refuses non-strings, text over 1,024 characters, characters outside the id alphabet, duplicate slots, too many entries and newer versions. `validate` tolerates wrong field types, never throws, and accepts an optional `entitlement` function that drops pieces the player may not use. |
| First-person adapter mirror | Unchanged. It can only be removed when lobby and combat code share a branch, which is not authorized. |

## 2. Text form

```
v2|fem_medium|skin.default|face=face.starter_f@violet;hair=hair.starter_spike_tail@ash;outerwear=outerwear.starter_jacket@charcoal_lavender
```

Version 1 text (`v1|…|upper=upper.sleeves_flare#2`) still loads: the slot is renamed and the position is turned into the stable id during validation. The three built-in version 1 sample outfits load without loss (tested).

## 3. Slots (menu order)

`body, skin, face, eyes, brows, mouth, markings, hair, hair_acc, ear_acc, headwear, face_acc, undershirt, outerwear, lower, gloves, footwear, back, arm_acc, waist`

First person: `undershirt` and `outerwear` both feed the sleeve. The outer layer wins when it has a visible sleeve; a sleeveless outer layer lets the undershirt sleeve show.

## 4. Starter collection rows (`CosmeticDefaultsMCF.luau`)

Fifteen item rows for the two default outfits from the approved concept sheets. They are data only: every fitted variant is `pending` with an empty piece list, waiting for Session 3's meshes. Ids are proposals until Session 3 confirms the piece list.

| Item id | Slot | Fits |
|---|---|---|
| `face.starter_f`, `face.starter_m` | face | f / m |
| `hair.starter_spike_tail`, `hair.starter_spike_crop` | hair | shared (no fitted variant) |
| `hair_acc.x_clip` | hair_acc | f, m |
| `ear_acc.starter_stud` | ear_acc | f, m |
| `face_acc.starter_mask` | face_acc | f, m |
| `undershirt.starter_crop`, `undershirt.starter_tee` | undershirt | f / m |
| `outerwear.starter_jacket` | outerwear | f, m |
| `gloves.starter_fingerless` | gloves | f, m |
| `lower.starter_cargo` | lower | f, m |
| `footwear.starter_chunk` | footwear | f, m |
| `waist.starter_belt` | waist | f, m |
| `arm_acc.starter_cuff` | arm_acc | f, m |

## 5. Collections, outfits, bundles (`CosmeticCollections.luau`)

Owner's rule: a skin is a coordinated collection of independently equippable items, not one inseparable model.

| Thing | Meaning |
|---|---|
| Item | The unit of ownership, equipping and preview. Defined once in the catalog. |
| Collection (`collection.<name>`) | A list of item ids. Owns no geometry. |
| Outfit (`outfit.<name>`) | A named arrangement of pieces and colourways for one body. |
| Bundle (`bundle.<name>`) | A grouping a future shop could offer as one purchase. No price field; the consistency check fails if one appears. |
| Availability | `default`, `shop`, `earned`, `limited`, `developer`, plus `test` for the temporary v1 pieces. An item's own value wins over its collection's. |

What the data supports now, as pure functions with tests:

- View a whole collection, or only the pieces a given body can wear (`itemsOf`).
- Preview the whole collection on the player's own character, over what they wear, without changing it (`previewCollection`).
- Preview one piece alongside existing cosmetics, across collections (`previewPiece`).
- Ownership per individual item (`owns`), the pieces of a bundle a player still lacks (`missing`).
- Developer-exclusive pieces need a server-side grant; a client-side ownership claim is ignored (`ServerGrantOnly`, tested).
- `entitlement()` plugs into `Schema.validate` so a server drops pieces the player may not use.

Not implemented and not authorized: purchases, Robux prices, discounts, duplicate-purchase rules, stored inventories, a shop screen, any server code.

## 6. Kept from Lobby Customization v1

Live preview, apply, cancel, reset, outfit presets, conflict handling, pose-dependent placement, the menu layout. The menu gained two small changes: body cards can be selected when a body is available, and the rail shows the new slots because it is driven by the slot list.

## 7. Open points

- Menu, renderer and lobby sequence must be re-run in a place copy with these changes (not done).
- Display meshes, real region hiding and skinned clothing need Session 3's bodies; anything that needs an upload stops at an upload manifest for the owner.
- `hair` and `face` items are fitted per head shape for now. Whether hairstyles can be shared between the two heads depends on the final head meshes.
- Colourway ids of the temporary v1 pieces are derived from their names once and are frozen from now on.

## 8. Facial features (standardized head benchmark, added 2026-12-06)

Owner directive "Standardized Modular Head and Facial Customization". Data only: 87 checks passed, 0 failed, as pure data in a Studio Edit session. Nothing is drawn by the lobby renderer, the menu was not run with the new slots, and nothing was uploaded. Feature and colourway ids are Session 3's (HeadBenchmark_F_v1). The benchmark hairstyles, clip and mask are the starter collection ids; the two starter hairstyles are now shared rows without fitted variants (rigid on `HairAttachment`), and a collection preview lets the body-matching outfit decide a slot when the collection holds several pieces for it. Face cells are 256 pixels in a 1024 image.

New slots, each an independent pick with stable item and colourway ids:

| Slot | Meaning | Layer (bottom = 1) |
|---|---|---|
| `face` | Base face paint (existing slot) | 1 |
| `markings` | Facial markings, optional | 2 |
| `mouth` | Mouth design | 3 |
| `eyes` | Eye design; colourways are iris colours | 4 (5 since section 9) |
| `brows` | Eyebrows | 5 (6 since section 9) |

An expression is a runtime state, not a pick and never owned: `neutral, happy, angry, shock` (plus `blink`).

Text form example: `v2|fem_medium|skin.default|face=face.base_f@light;eyes=eyes.slash@magenta;brows=brows.thin_arch@painted;mouth=mouth.small@painted;markings=markings.x_under@painted`

Each feature item carries `art = { atlas, row, cells = { [expression] = column }, tint? }`. `Schema.faceLayers(appearance, catalog, expression?)` returns the ordered layers a renderer needs: atlas name, cell, the UV scale and offset of that cell, and the tint colour. A feature without a cell for an expression falls back to its neutral cell. A colourway is either a tint of neutral artwork or its own painted row of cells.

Facial features have no fitted variants: they are drawn in a standard face cell and are valid on every body. Per-item ownership, collections, bundles and the server-side entitlement check apply to them exactly as to clothing (tested).

Standard head attachment names: `Schema.HeadAttach`. The face canvas position in the shared head UV: `Schema.FaceFrame`. Agreed with Session 3; proposals until the head benchmark is reviewed.

How the layers would be shown in Roblox, and what is and is not tested, is in the Session 1 report `HEAD_BENCHMARK_TECHNICAL.md` (art workspace, outside this repository).

## 9. Card faces, pupils and shared images (Modular Character Foundation v2, added 2026-12-07)

Owner directive "Modular Character Foundation v2", sections 15 and 16. Data and pure logic only: 109 checks passed, 0 failed, run as pure data in a Studio Edit session. The lobby renderer does not draw faces yet. Nothing was uploaded.

The accepted head draws its face on small separate meshes ("cards") rigid to the head: pupils behind eyes behind brows, and the mouth on its own. The head and its reference artwork are licensed third-party material (neto model created by @evanciao) and are **not in this repository**: no geometry, no images. The four `*.ref_*` rows in `CosmeticFaceCards.luau` only name local files, are marked `localOnly` and `availability = "test"`, and are not production items. Original facial artwork is added later as further rows of the same shape.

- New slot `pupils` (independent pick, layer between markings/mouth and eyes). Layers are now: face 1, markings 2, mouth 3, pupils 4, eyes 5, brows 6.
- Card artwork is one image per card and state: `art = { card, images = { neutral = ..., blink = ..., ... }, fitImages = { m = {...} }?, hide = { blink = { "pupils" } }?, tint? }`. A card cannot pick a cell from an atlas (SurfaceAppearance has no UV offset; measured), so the atlas-cell form of section 8 stays for decal-style layers only. Both forms coexist.
- `Schema.faceCards(appearance, catalog, expression?)` returns, per card, the image to show, whether the card is visible, the tint and an image key; plus the ordered layers of the head skin texture (base face, optional markings) and one key for the composed skin.
- Expressions stay runtime states. A state nobody painted falls back to neutral per card. A blink is two changes: the eye image and hiding the pupil card (`hide`).
- Another head variant keeps the same item id and shows its own drawing (`fitImages`), so ownership carries across variants.
- `FaceImageCache.luau`: one image resource per key, shared by every character that needs it, freed when the last user lets go. The caller supplies the create and free functions, so the logic is tested without any instance.

Measured in Studio Edit with in-memory images (local figures, one machine, zero uploads; uploaded textures NOT TESTED): 48 heads with per-head copies of five enlarged images cost 488 MB (10.2 MB a head); the same 48 heads sharing one set cost 12 MB in total. One head changed expression alone while sharing (0 instances created, about 0.02 ms per image change). Details are in the Session 1 engineering report (art workspace, outside this repository).

## 10. MCF v2 bodies, garments and the "vesper" face (added 2026-12-07)

Data only: 116 checks passed, 0 failed, run in a Studio Edit session (the 109 earlier checks are unchanged and still pass). Nothing was uploaded; the rows stay pending because no asset ids exist.

- `CosmeticDefaultsMCF.luau`: each fitted variant now names the artist's mesh objects (`objects = {...}`) and the body regions the piece hides, taken from the artist's garment manifest. The crop top hides nothing; the tee hides `midriff`.
- `CosmeticFaceVesper.luau` (new): original face artwork as card rows for eyes, pupils, brows and mouth, with states neutral, happy, blink, surprised and angry (`shock` maps to surprised). The male drawings sit under the same item ids (`fitImages.m`).
- `CosmeticCollections.luau`: the vesper face rows are in the starter collection and in both starter outfits.
- Body regions: neck, torso_upper, midriff, torso_lower, arms_upper, arms_lower, hands, legs_upper, legs_lower, feet. Hiding is whole-region only.

Verified locally with in-memory meshes in a Studio Play client (zero uploads, one client): both default outfits build and follow the lobby poses; a piece is removed without rebuilding the character; one of five characters changes expression alone; images are freed when their last user lets go. Known limits: garments are open shells, so a hidden region can show a garment's inside from steep angles; colourways cannot show while all garments use one fixed palette texture; frame time, a second client and uploaded assets are NOT TESTED. Details are in the Session 1 engineering report (art workspace, outside this repository).

Failure cleanup (added 2026-12-07): `FaceImageCache:retarget` now gives back every image it took in a call whose create function fails, and the owner keeps its previous look; three checks cover it. Verified locally on a Studio Play client with a forced failure: one failed face image left one blank card and no leaked image; a failed shared palette left the garments untextured until the next rebuild, with live images always equal to created minus destroyed.
