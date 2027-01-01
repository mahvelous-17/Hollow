# Executioner: open wounds

Executioner's five abilities work on one idea: **every hit leaves a cut that stays open, and you choose when to spend them.** Aaron picked this kit on Dec 31 and asked for Molt to have a drawback when it is used too much.

![[executioner_open_wounds.jpg]]

## The rules

A target can carry 5 cuts. They close 9 s after the last one. Lashes add 1, Puncture and the Molt shell add 2. The tail above the ability row shows them (see The bar).

| Key | Move | What it does | Cooldown |
|---|---|---|---|
| E | Puncture | stab, 2 cuts | 6 s |
| R | Molt | slip 15 studs back, even out of a combo. The shell stays 3 s; whoever hits it takes 4 damage, 2 cuts and a 0.7 s stun | 14 s |
| Z | Reopen | tears every cut at once from up to 45 studs: 2 damage each, and a longer stun for more cuts. At 5 cuts it breaks a block | 7 s |
| X | Gallows | hook a wall or roof within 55 studs and fly there, or drag in a cut enemy within 34 | 10 s |
| V | Death Sentence | marks one person for 8 s. Their cuts do not close, up to 10 of them, then all burst for 3 damage each | full meter |

The last lash of a string spends the cuts. So it is either finish now, or stop early and keep them for Reopen. During Death Sentence it does not spend them.

## Molt's drawback: Raw

Each Molt leaves you Raw, and it stacks: **+15%, +35%, +60% damage taken**. One stack grows back every 20 s, and another Molt starts that wait again. The third stack also costs 10 health (it cannot kill). One Molt now and then costs little; one each time it is ready gets you killed. Armour plates go missing from the body as it stacks.

## The bar

Aaron did not like the first one (five thin slanted lines) and found the sounds weak, so both were made again on Jan 1.

![[executioner_tail_bar.jpg]]

The bar is Executioner's own tail. Each cut slashes one plate open and the flesh under it burns. At five the stinger burns too: Reopen breaks a block now. In a Death Sentence, cuts six to ten turn the slashes white hot. Spending them blows the slashes off as splinters. The three armour plates on the left are only there while you are Raw: one is stripped for each stack, and it closes again from below as the 20 s run.

Sounds, all layered from the recordings the kagune already use:

- **Bar** (only its owner hears it): a nick for each cut, two semitones higher every time; plates locking at five; a brighter nick for white-hot cuts; splinters when spent; armour torn off and closing again; its own sound for the full meter.
- **Moves**: Reopen, Molt, Gallows and Death Sentence had borrowed Myriad's sounds. They now have their own in Executioner's voice, and so do the shell, the hook, the hanging stinger and its fall. Reopen adds one rip for each cut.

Claude cannot hear. What was checked is that every layer plays, when, and at what pitch and level. The mix needs Aaron's ear: cues are in `KaguneVoices` (`Forms.Executioner`, `Moves`, `Hits`), and the bar's loudness is the `KaguneVoiceBar` group in `KaguneVoice.init`.

## Checked in Studio (Dec 31, one player against the sparring partner)

- Puncture 12, lash 7, Reopen with 4 cuts 8, Death Sentence with 4 cuts 12.
- Molt ended a combo stun. The sparring partner hit the shell, was stunned and cut, and its blow did not land.
- Raw 1, 2 and 3 all came up, with the 10 health at 3. One stack grew back after 20 s.
- Gallows onto a wall, onto a roof over its low wall, and dragging an enemy from 27 studs to 9.
- Death Sentence with nobody in reach does nothing and keeps the meter.

Not checked: two real players, a slow connection, phone buttons, Reopen breaking a block.

## Where it is

- Numbers: `ReplicatedStorage.Hollow.Combat.Wounds`. Server: `CombatService.Wound`. What you see: `CombatController.WoundFX` and `WoundBar`.
- Also changed: MarrowLash, Kits, Push, Poses, ExecutionerMoves, ExecutionerPoses, MyriadSounds, CombatService, CombatController, Hud, ExecutionerTail, ExecutionerFX, Pages, Ui.Art.
- The scripts from before are in Studio under `ServerStorage.Combat_before_ExecutionerWounds` (all but `Push`). Copies of the new ones are in the project's Library, `combat/executioner_abilities/code`. They are not in this repo yet, because they share files with unpublished work.
- The bar and sounds (Jan 1) changed WoundBar, WoundFX, Hud, CombatController, KaguneVoice, KaguneVoices, PvPController and Ui.Art. Before: `ServerStorage.Combat_before_ExecutionerBar` (text values).
- Bar pictures: `tools/ui_art/executioner_bar.py` makes `assets/ui/HollowUiWounds.png` (asset 86736271020593).
- Icons: `tools/ui_art/executioner_icons.py` makes `assets/ui/HollowUiMoves5.png` (asset 110353071369173).

![[executioner_open_wounds_menu.jpg]]
