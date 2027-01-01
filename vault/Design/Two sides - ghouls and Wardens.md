# Two sides: ghouls and Wardens

Status: **in the Studio place, Jan 1.** Aaron picked the weapon: one geared blade. Lines marked (Claude) are Claude's proposals, not Aaron's decisions.

## What Aaron asked for

Each player chooses a side: ghoul, or the good side that hunts them. The good side is like a police force and fights with high-powered, geared weapons. The idea comes from the anime; names, looks and weapons here are our own.

## How it plays (Claude)

- **Name:** the good side is called the **Wardens**, after the city's wards. A working name, easy to change.
- **Choosing:** a full-screen choice the first time you join, ghoul on one half and Warden on the other. You can change later from the menu, but not in a fight, while down, or within 60 seconds of the last change.
- **Who can hurt whom:** Wardens cannot hurt each other. Ghouls can hurt anyone, other ghouls included, as today.
- **Ghoul:** everything as it is now: kagune, hunger, devouring.
- **Warden:** no kagune and no hunger. 1 draws the weapon. B on someone who is down finishes them instead of devouring; the Warden gets the same health back a ghoul would, so that neither side has the edge.
- **Shared:** movement, dash, roll, block, parry, health, kills and the kill feed.

Nothing in the game is saved between visits yet, so the choice is asked again each time you join until saving is built.

## The first weapon: three ways

**Aaron picked A on Jan 1.**

| | What you get | What it costs |
|---|---|---|
| **A. One geared blade (Claude's pick)** | One weapon as polished as a kagune. Uses the same hits, blocks, parries and combos, so it is fair from the start | No ranged Warden yet |
| **B. A rifle** | The two sides play very differently | Needs new aiming, ammo and range rules. Hard to make fair: no kagune has a real answer to being shot from far away |
| **C. Both, simpler** | Choice on day one | Two rough weapons next to eight polished kagune |

### A in short: Ratchet

A heavy blade of five steel fangs on one spine, driven by a saw wheel in the hilt. It hangs whole across the back and never folds.

- The drum has five teeth. Each M1 that lands winds one.
- **E, Drive:** the motor pulls you forward into a thrust.
- **R, Brace:** a short guard. Catch a hit and the drum winds two teeth.
- **X, Overwind:** spends every tooth in one sawing cut that breaks a block. More teeth, more damage.
- **V, Redline:** for a few seconds the drum never runs down.

## Not in this step

Missions for Wardens, ranks and pay, a headquarters, uniforms, more weapons, saving.

## Ratchet, as built (Jan 1)

This is the fourth shape. The first was too thin, the second too dull, and the third folded on the back and looked like a default sword. Aaron asked for something more unique that does not fold.

It is now about 9 studs long: five curved steel fangs on a spine that is open like a bridge, with the chain running inside it. A saw wheel sits at the hilt in a blue lacquer and brass crescent, four exhaust pipes run down the back, and the pommel is a claw. Each clean hit slides one fang out and lights it. A swing leaves five scratch lines, one for each fang. Every part has its own texture (five sets of 1024 maps).

At night there is little for metal to reflect, so the metal maps stay at about 0.55 to 0.75. That lets street light show on the steel.

Every sound is a real recording (Pro Sound Effects, free on the Creator Store), layered the way film sound is: cloth, chain and a few winch clicks as it is hauled back, one cough of air from the pipes, a low rush from a swung iron tube, then a giant axe and a machete for the hit. Deadfall and Overwind add an axe on concrete, broken stone and a quiet metal crash. Redline is a winch, a chainsaw and steam. Each has several takes, so no two swings sound the same. The first set was made by computer and sounded like it, and the five teeth played a little tune; both are gone.

Aaron then found the blade still dull and the M1s too light. The fangs are now near-black folded steel with wide mirror-pale bevels, and a lit line runs along every cutting edge so they read as sharp on a dark street. A glint runs up the five points every few seconds and just before each cut. The M1s are new: both hands on the grip, a slow haul back, then the blade falls and drags him into a deep step. Down, a full spin, a heave up, then overhead into the road. The wake is a true curve drawn from where the blade went, not a straight-edged trail.

![[ratchet_drawn.jpg]]

![[ratchet_close.jpg]]

![[ratchet_blender.jpg]]

![[ratchet_back.jpg]]

![[ratchet_redline.jpg]]

![[ratchet_combo.jpg]]

Every number is in `Gears` and `RatchetMoves` and is Claude's first guess. Tune them there.

| Key | Move | What it does |
|---|---|---|
| M1 | Notch, Backspin, Crank, Deadfall | 12, 12, 16 and 22 damage, landing 0.4, 0.4, 0.43 and 0.72 s after the swing starts (a kagune lash lands at about 0.2). One full round takes about 4 s. Light hits do not stop the last two. Each clean hit winds one tooth |
| M1 with Space held | Jackup, Piledrive | Up and back down, 7 and 16 damage |
| E | Drive | A thrust that cuts three times, 13 in all. Every 6 s |
| R | Brace | Parries for a third of a second. Catching a hit winds two teeth and frees you at once; catching nothing leaves you open. Every 7 s |
| X | Overwind | Breaks a block. 8 damage, and 2.4 more for each tooth: 20 with all five. Every 9 s |
| V | Redline | Full meter. For 8 s the drum stays full and Overwind is back every 3.5 s |
| B | Finish | On someone who is down. Gives the health a devour gives a ghoul, and no hunger |

Teeth slip 12 s after the last one was wound. They show on the drum itself and as five diamonds over the ability bar: blue, and orange in Redline.


![[ratchet_finish.jpg]]

![[ratchet_page.jpg]]

### Where it is

- Scripts: `src/sides/ratchet/`. `Gears`, `RatchetMoves` and `RatchetPoses` go in `ReplicatedStorage.Hollow.Combat`, `Gear` under the server's CombatService, `Ratchet` and `GearBar` under the client's CombatController.
- Model: `blender/warden/ratchet.py` builds the twelve parts and bakes their maps, `ratchet_icons.py` paints the icons from them. In Studio the parts are `ReplicatedStorage.Hollow.Combat.RatchetKit`. Which sound plays when is in `KaguneVoices` and `Devours`, in Studio only; Ratchet's part is copied in `src/sides/ratchet/RatchetSounds.luau`.
- Uploaded: model 122589249980600. Maps as colour, normal, metal, rough, glow: fangs 1 to 3 133246563087023, 97710897202680, 74623016276074, 114946522015619, 127854662891440; fangs 4 and 5 109933854122682, 105601334852494, 123161236390154, 93449252539571, 111145651476297; spine 108115537644097, 73860967123961, 107019658490979, 124607149972390, 134498501030117; hub, grip and back plate 71007519397157, 98846375531834, 94943914896552, 84867606169777, 78092496145994; wheel, teeth and chain 74866068299300, 120037952264037, 123577178717140, 112562961808584, 80895949187426. Icons 110174407099631, menu picture 89448786345721.
- The older versions are kept in `ServerStorage.Ratchet_v1`: the first thin blade, `RatchetKit_v2`, `RatchetKit_v3`, `RatchetKit_v4` with its moves and poses, and the older sounds as `KaguneVoices_v3` and `_v4` (the computer-made recording is 86396887363349). Nothing uses them.
- Edited in Studio only, as the repo has no copy of them: AristocratPoses (now shared by any held blade; a key's `both` puts the left hand on the grip too), Poses, MarrowLash, Kits, Devours, Downed, CombatService, DownService, CombatController and its Hud, KaguneVoice, KaguneVoices, PromptController, DownController, PvPController, MenuController and its Pages, Ui.Theme, Ui.Art. Most are kept as they were in `ServerStorage.Combat_before_Ratchet`.

### Checked

In a Studio playtest with one player against the sparring partner: drawing, the whole combo, the air combo, Drive, Brace catching a hit, Overwind with five teeth, Redline, block, finishing, the menu pages, changing side both ways (a ghoul gets the same kagune back), and Aristocrat's stance and combo after its poses were shared.

With the fanged sword, these were played again: drawing, the four-hit combo (7, 7, 10, 15), Drive, Brace with nothing to catch, Overwind, Redline, finishing, sheathing and the menu pages. Not played again: the air combo, Brace catching a hit, block, changing side and Aristocrat.

Not checked: two real players, phone, gamepad, and how the sounds come across. All 63 takes load, start with each move and measure about as loud as the kagune sounds, but Claude cannot hear them.

## The choice of side

![[side_choice.jpg]]

![[side_menu.jpg]]

Checked in a Studio playtest with one player: choosing by click, standing still until chosen, no kagune and no hunger for a Warden (also when the client asks the server directly), no change in a fight or within 60 s. The who-may-hurt-whom table was checked as a rule, not with two real players.

- Scripts: `src/sides/` (`Sides` in `ReplicatedStorage.Hollow`, `SideService` in the server's Services, `SideController` in the client's Controllers).
- Small edits in Studio only: StateKeys, PvP, Downed, CombatService, HungerService, CombatController, PromptController, HUDController, Pages, Ui.State. As they were before: `ServerStorage.Combat_before_Sides`.
- Testing something else? Set the workspace attribute `HollowSkipSide` to `Ghoul` or `Warden` to skip the question in Studio.
