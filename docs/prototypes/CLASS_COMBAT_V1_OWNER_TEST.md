# Three-Class Combat v1 / v1.1: owner testing guide (about 15 + 10 minutes)

Open `C:\WORLD.EXE-Art\CoreRound\ClassCombat\place\WorldEXE_CoreRound_ClassCombat_v1.rbxlx` in Studio and press **Play** (solo).

1. You spawn in the Movement Yard. Step on the **green pad** next to the spawn to go to the Class Test Yard. The blue pad there brings you back.
2. **F4** opens the panel. Pick **Light / Medium / Heavy** and **Preset K** (K is the default).
3. Controls:
   - LMB: fire
   - RMB: aim
   - R: reload
   - Q: specialization
   - E / F: gadgets
   - Shift: sprint
   - C: slide
   - V: 1P / 3P
   - Left Alt: free the mouse
4. Try each class in its zone. The signs in the yard name each zone.

| Class | Where | What to try | Look for |
|---|---|---|---|
| All | **L** lanes (west) | Shoot the dummies at 25 / 70 / 150, aim and hip fire, reload | Hit numbers, gold HEAD hits, kill feed, recoil feel, ammo |
| Light | Lanes / **J** ledges | Grapple (Q) as before; Stun Gun (E) a dummy, then shoot it; Remote Detonators (F): tap twice to place, **hold** F to blow both | DISRUPTED then IMMUNE, purple outline, two charges in one blast |
| Medium | **S** yellow square, **J** green square, **T** enclosure | Shockwave (Q) facing north; Jump Pad (E) then walk onto it; Tracking Grenade (F) thrown over the wall | Wind-up ring, dummies pushed, pad launch height, red outlines through walls |
| Heavy | **R** yellow line, slam platform, **M** corridor, **B** building | Rampage (Q) north; jump off the platform and press Q in the air; Mine (E) in a doorway; RPG (F) at the building walls | Wall breaks, slam damage ring, mine blink and beep, wall and floor panels breaking |

5. F4 panel → **Reset yard** restores all dummies and breakables.
6. Optional: F4 panel → **Reduced FX** toggles Reduced Effects.

Please note: feel of each weapon, whether any combo feels unfair (stun → kill, mine + RPG), pad height, Rampage length, and whether the building breaks in a readable way.

## v1.1 checks (about 10 minutes, same place file)

The place now has a temporary grey gun in first person (V switches 1P / 3P). It is a test proxy, not a model.

1. **SMG (Light), L lanes, 25-stud dummy.** Hold fire with RMB aim, then in hip. Look for: small quick kicks, a gentle wander instead of the old left-right tick, quick settle after you let go.
2. **AR (Medium), same dummy.** Full 20-round spray aimed. The view climb is the same as the Combat Lab carbine on purpose; the gun now jolts each shot.
3. **LMG (Heavy), 70-stud dummy.** Short bursts, then a long spray. Look for: a strong first jolt, then a flatter, steadier climb than v1, a slow sideways sway of the gun, and a slow recovery.
4. While spraying, try: let go of RMB, press R, switch class in F4. The view should never jump.
5. **Rampage (R lane, yellow line).** Charge north: it should go straight through both dummies, the weak wall and the barricade without stopping.
6. **Slam pit.** From the platform, jump towards the small 6-high ledge and slam on top of it: only the dummy on the ledge should take damage.
7. Optional: hold Shift and sprint straight across the yard with the keyboard. Tell us if the speed ever stutters (our scripted test showed a dip that may only be a test artefact).

Questions for you:
- Is each gun's recoil closer to your footage?
- Is the grey gun too big or in the wrong place?
- Should a Shockwave push big crates less than small ones?
- Should a slam push players on a ledge it does not damage?

Before / after clips: `C:\WORLD.EXE-Art\CoreRound\ClassCombat\evidence\v11\` (v1 first, then v1.1, in each clip).

Not tested yet (needs your OK and Server + 2 Clients): real player-vs-player hits, team-only reveals between two teams, knockback on another player, and the grapple two-client check.
