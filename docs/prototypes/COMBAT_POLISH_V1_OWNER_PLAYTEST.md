# Combat Polish v1 — owner play-test guide (about 15 minutes, solo)

Nothing in the game's balance was changed. This test is about **reading the screen** and **choosing between the A/B
options**. Anything that feels wrong is useful even without a cause.

Open the Combat Polish place, press Play. F4 opens the dev panel (class buttons, preset K). Press F4 again to hide it.

## 1. Ability tiles (each class, 2 minutes each)

Use Q, E and F until every tile has been ready, used and back.

- Can you tell **without reading** which of the three is ready? (White = ready, grey with a number = cooling,
  amber = in use.)
- Did you notice the flash and chime when one came back? Too quiet, too loud, wanted or not?
- Press a key while it is cooling. Is the "no" sound enough?
- Heavy: during the Rampage charge the tile says `Q: SLAM`. Did you see it in time?
- Light: place two detonators. Does `2 SET · HOLD` tell you what to do?
- The tiles use short words (HOOK, WAVE, RAM…) because icons would be new image uploads. Are words acceptable for
  now, or should icons be on the next asset request?

## 2. Hit feedback (shooting lane, any class)

- Body, head and elimination markers: can you tell them apart at a glance?
- The number beside the crosshair is the running total on one target. Keep it, show each hit instead, or switch
  numbers off? (I can switch it off live.)
- Stand on a detonator or shoot the RPG at your feet: does the red bar point where the damage came from?
- Fire to empty: is the low-ammo warning early enough? Is the reload bar readable?

## 3. Objective HUD (scripted feed, not a match)

Press `]` to run the feed, `[` to step it one beat at a time, `\` to reset. **Every number in it is a test value.**

- Top bar: can you see at once which two teams are above the EXTRACT line, and where your team is?
- When Team 3 steals the upload, is it obvious what happened and to whom?
- Right side list: is the state of each vault and uplink readable while moving?
- World markers: do the diamonds help or clutter? Distances are in metres.
- "YOU CARRY A CORE": enough, or should the whole frame change while you carry?
- Collapse: bar, phase word and countdown. Is it alarming enough at "critical"?
- Result screen: the feed ends on a tie for second place on purpose. The tie-break rule is open; the screen says so.

## 4. A/B choices

| Choice | How to switch | Question |
|---|---|---|
| Recoil set A / B / C / D per weapon | **G** panel | Which set per weapon? D is matched to your reference clip. |
| View-model size A / B / C | **B** | Which one? Is the Bastion too large in ADS in all three? |
| Damage numbers | ask me | On, off, or per-hit? |

Two more options need your yes before I build them, because they change server behaviour:

- **Slam knockback only inside the slam damage height band** (you asked for this after v1.2a).
- **Gadgets and the RPG take effect at the release point of the hand motion**, not at its start.

## 5. What this test cannot tell you

Solo only. Teammate plates show yard dummies. Contesting, stealing, reveals between teams and being disrupted by
another player need a session with at least two clients, which needs your approval.
