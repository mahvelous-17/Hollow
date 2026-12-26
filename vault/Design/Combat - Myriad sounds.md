# Combat - Myriad sounds

How the three-armed kagune sounds, and how to change it. Data: `src/shared/Combat/MyriadSounds.luau`. Player: `src/client/Controllers/CombatController/MyriadAudio.luau`. The hits of all three kagunes live here too; the swings of Marrow and Lantern Moth are still elsewhere.

## Idea
Film foley: no single recording sounds like a kagune, so each sound stacks recordings of real things on the same instant.

| Part of the sound | Made from |
|---|---|
| Swing | whip whooshes, plus the low push of air from a heavy arm swing |
| Armour plates | dry bone cracks and celery, quiet and quick |
| Hit | a sharp smack and a punch together, a body thud that rings under them, bone cracking, then a wet squelch |
| Auger, Burrow | the same, plus huge rock hits and falling rubble |
| Carapace | plates rattling shut, a low clunk, then creaking under strain |
| Pull-out | gurgle and wet gristle, a tear and crack per arm, then plates ticking open |

All clips are Pro Sound Effects recordings from the Creator Store: free, real recordings, no voices or music.

## Rules
- **Time by the loudest instant.** Most files open with about 0.1 s of silence, which made the old hits land late. Each clip stores its measured start, peak and level, and a layer says `peakAt`, so a hit peaks within about 0.02 s of contact.
- **A miss must sound weaker than a hit.** Swing layers stay under the hit layers.
- **Each step louder than the last:** Drumbeat stab, Shear and Undertow, then Auger, Burrow and Bristle.
- **Never the same twice.** Give a clip several takes where you can; pitch varies by about 5% to 10%.
- **`detail` layers** (rattles, drips) only play within 45 studs of the camera.
- **Swings travel.** A layer with `tail` rides on that arm's tip, so it crosses the screen with the blade.
- **Far fights sound far.** Past 35 studs a sound loses treble as well as volume, up to 130 studs.
- **Between moves:** `Settle` (plates folding back, or Carapace opening unhurt) plays only if no other move follows. `Kill` is added to the hit that kills. `Idle` is one faint tick or creak every few seconds while the arms are out.
- Everything runs through the `Kagune` sound group (inside `Combat`), which adds a short street echo and a compressor.

## Hits
A hit sounds dry when it is only the crack: nothing underneath and nothing after. Every hit, from any kagune, has four parts:

| When | Part | Clips |
|---|---|---|
| 0 to 0.02 s | the crack | `smack`, `punch`, `impact`, plus the edge |
| 0.03 to 0.2 s | the weight, felt more than heard | `thud`, pitched down |
| 0.03 to 0.3 s | something breaking | `crack` |
| 0.06 to 0.4 s | the wet of it | `squelch`, `slime` |

- **Edge** tells the kagunes apart: Marrow chops meat, Myriad clacks bone plate, Lantern Moth slices.
- **Four builders:** `light(weight, edge)` for normal hits, `quick` for flurries (cut short so the hits stay apart), `pierce` for Skewer and Nightdive, and `HEAVY` for finishers and drops.
- **Own sound group,** `KaguneHits`: more low end, a wetter echo, and a compressor slow enough to let the crack through. The swings in `Kagune` dip for a moment under each hit.
- **Several bodies in one blow** count as one hit: within 0.05 s, the second and later bodies play at 45%.

## Adding a clip
Measure it first. In Studio, load it in an `AudioPlayer` and read `GetWaveformAsync` at 8000 samples a second: `on` is the first sample above 15% of the peak, `peak` its time, `amp` its height.
