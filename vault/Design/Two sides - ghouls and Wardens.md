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

A white greatsword that runs through a great golden ring, hooked like a sun, with a glowing stone at the hilt. It hangs whole across the back and never folds.

- The drum has five teeth. Each M1 that lands winds one.
- **E, Drive:** the motor pulls you forward into a thrust.
- **R, Brace:** a short guard. Catch a hit and the drum winds two teeth.
- **X, Overwind:** spends every tooth in one sawing cut that breaks a block. More teeth, more damage.
- **V, Redline:** for a few seconds the drum never runs down.

## Not in this step

Missions for Wardens, ranks and pay, a headquarters, uniforms, more weapons, saving.

## Ratchet, as built (Jan 1)

This is the fifth shape. Aaron found the fanged blade too basic and not flashy enough, and picked "white blade, golden ring" from three sketches.

It is about 9 studs long: a white leaf blade with gold edging, split into five plates, running through a wide golden ring of hooks that turns about a stone at the hilt. A slot of light runs down the middle. Each clean hit lights a stone on the ring and slides one plate out, so the gold light inside shows. When the ring runs fast, light is blown from the seams, and a haze and a few embers hang about the drawn blade. Redline turns all of it red. Every part has its own texture (four sets of 1024 maps).

At night there is little for metal to reflect, so the metal maps stay at about 0.55 to 0.75. That lets street light show on the steel.

Every sound is a real recording (Pro Sound Effects, free on the Creator Store), layered the way film sound is: cloth, chain and a few winch clicks as it is hauled back, one cough of air from the pipes, a low rush from a swung iron tube, then a giant axe and a machete for the hit. Deadfall and Overwind add an axe on concrete, broken stone and a quiet metal crash. Redline is a winch, a chainsaw and steam. Each has several takes, so no two swings sound the same. The first set was made by computer and sounded like it, and the five teeth played a little tune; both are gone.

The M1s are heavy: both hands on the grip, a slow haul back, then the blade falls and drags him into a deep step. Down, a full spin, a heave up, then overhead into the road. A glint runs up the points every few seconds and just before each cut. The wake is a true curve drawn from where the blade went, not a straight-edged trail.

![[ratchet_blender.jpg]]

![[ratchet_drawn.jpg]]

![[ratchet_back.jpg]]

### The idle

Aaron found the first one weak: the blade stood edge-on, so from behind it was a thin line. Now he holds it low and out to the side with the flat of the blade showing, and breathes with it. Once every 14 s he heaves it upright beside him, holds it, and lets it drop: the point hits the road, throws embers, and the ring flares on the ground. Walking, he carries it upright with the ring at his shoulder.

![[ratchet_idle.jpg]]

![[ratchet_walk.jpg]]

### Its effects

Built to the same standard as the kagunes', in its own shapes. The theme is the ring: everything it throws is a saw tooth, a dial or a sun.

- **Cuts:** each move has its own solid crescent, modelled in Blender along the path the blade really takes, with hooks on its rim. It grows after the point, hangs, and burns away in four steps, with a thinner wake behind it. Drive has a lance instead.
- **Hits:** the golden ring is stamped on whoever is hit, with a flash along the cut, splinters, embers and mist. Each wound tooth makes it a little bigger.
- **Deadfall and Overwind:** a crown of hooked spikes, glowing cracks, and slabs of the road thrown up in the road's own colour.
- **Redline:** all of it turns red, the blade burns, and the cracks open under him.
- **The ring:** a halo turns round the real ring and grows with every tooth. Brace opens it in front of him like a shield.

![[ratchet_combo.jpg]]

![[ratchet_overwind.jpg]]

![[ratchet_redline.jpg]]

![[ratchet_redline_cut.jpg]]

By day:

![[ratchet_day.jpg]]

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

Teeth slip 12 s after the last one was wound. They show on the drum itself and as five diamonds over the ability bar: gold, and red in Redline.


![[ratchet_finish.jpg]]

![[ratchet_page.jpg]]

### Where it is

- Scripts: `src/sides/ratchet/`. `Gears`, `RatchetMoves` and `RatchetPoses` go in `ReplicatedStorage.Hollow.Combat`, `Gear` under the server's CombatService, `Ratchet` and `GearBar` under the client's CombatController, and `RatchetFX` beside `Ratchet`.
- Model: `blender/warden/ratchet.py` builds the twelve parts and bakes their maps, `ratchet_icons.py` paints the icons from them. In Studio the parts are `ReplicatedStorage.Hollow.Combat.RatchetKit`. Which sound plays when is in `KaguneVoices` and `Devours`, in Studio only; Ratchet's part is copied in `src/sides/ratchet/RatchetSounds.luau`.
- Uploaded: model 72236300600681. Maps as colour, normal, metal, rough, glow: fangs 1 to 4 134658897708906, 75958966511231, 92536152277448, 98531584393496, 132042468543501; point, spine and links 106161040266651, 90037878140917, 112783766297090, 122705608084344, 71614645422037; hub, grip and back plate 84839504455174, 79591581723251, 107900475627966, 96905712674708, 138352967556506; ring and stones 110064125142864, 117315983280011, 120733343345743, 138908774881202, 117848051351257. Icons 137691360021910, menu picture 131635841648778.
- Effects: `blender/warden/ratchet_fx.py` builds the 108 sheets and paints their pictures; in Studio they are `ReplicatedStorage.Hollow.Combat.RatchetFxKit`. Uploaded: model 134892484122002; cut and its four burnt states 109613238343412, 130992241704045, 138062105485146, 70427775396476, 78281992337877, its glow 120847939267660; wake 71253182937710; sun 100371963773574 and 81209642591552; dial 72714180628687; crack 102833309090187, its glow 75813038990775; flash 139610928785884. Mist and splinters are shared with Aristocrat.
- The older versions are kept in `ServerStorage.Ratchet_v1`: the first thin blade, `RatchetKit_v2`, `RatchetKit_v3`, `RatchetKit_v4` with its moves and poses, `RatchetKit_v5` (the fanged sword) with `Ratchet_v5`, `GearBar_v5` and `RatchetPoses_v5`, the white blade before its effects and idle as `Ratchet_v6`, `RatchetPoses_v6`, `AristocratPoses_v6` and `CombatController_v6`, and the older sounds as `KaguneVoices_v3` and `_v4` (the computer-made recording is 86396887363349). Nothing uses them.
- Edited in Studio only, as the repo has no copy of them: AristocratPoses (now shared by any held blade; a key's `both` puts the left hand on the grip too, and a style can have an `idle` loop), Poses, MarrowLash, Kits, Devours, Downed, CombatService, DownService, CombatController and its Hud, KaguneVoice, KaguneVoices, PromptController, DownController, PvPController, MenuController and its Pages, Ui.Theme, Ui.Art. Most are kept as they were in `ServerStorage.Combat_before_Ratchet`.

### Checked

In a Studio playtest with one player against the sparring partner: drawing, the whole combo, the air combo, Drive, Brace catching a hit, Overwind with five teeth, Redline, block, finishing, the menu pages, changing side both ways (a ghoul gets the same kagune back), and Aristocrat's stance and combo after its poses were shared.

With the white blade and the new effects, these were played again on Jan 1: drawing, the idle, walking, the four-hit combo, the air combo, Drive, Brace with nothing to catch, block, Overwind, Redline, finishing, sheathing and the status page. Cuts and hits were looked at frozen, by night and by day. Nothing of Ratchet's gave an error, and through Brace, Drive and two rounds of the combo the game held 60 frames a second on Aaron's Mac (slowest frame 28 ms). Not played again: Brace catching a hit, changing side, and Aristocrat, whose poses script gained the idle loop.

Not checked: two real players, phone, gamepad, and how the sounds come across. All 63 takes load, start with each move and measure about as loud as the kagune sounds, but Claude cannot hear them.

## The choice of side

![[side_choice.jpg]]

![[side_menu.jpg]]

Checked in a Studio playtest with one player: choosing by click, standing still until chosen, no kagune and no hunger for a Warden (also when the client asks the server directly), no change in a fight or within 60 s. The who-may-hurt-whom table was checked as a rule, not with two real players.

- Scripts: `src/sides/` (`Sides` in `ReplicatedStorage.Hollow`, `SideService` in the server's Services, `SideController` in the client's Controllers).
- Small edits in Studio only: StateKeys, PvP, Downed, CombatService, HungerService, CombatController, PromptController, HUDController, Pages, Ui.State. As they were before: `ServerStorage.Combat_before_Sides`.
- Testing something else? Set the workspace attribute `HollowSkipSide` to `Ghoul` or `Warden` to skip the question in Studio.
