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

A heavy folding blade with a gear drum in the hilt. It rides on the back as a closed steel case and unfolds when drawn.

- The drum has five teeth. Each M1 that lands winds one.
- **E, Drive:** the motor pulls you forward into a thrust.
- **R, Brace:** a short guard. Catch a hit and the drum winds two teeth.
- **X, Overwind:** spends every tooth in one sawing cut that breaks a block. More teeth, more damage.
- **V, Redline:** for a few seconds the drum never runs down.

## Not in this step

Missions for Wardens, ranks and pay, a headquarters, uniforms, more weapons, saving.

## Ratchet, as built (Jan 1)

Rebuilt the same day as a heavy sword, because the first model was thinner and plainer than the kagune. It is now a folding greatsword, about 9 studs from pommel ring to point and 2 wide: folded steel with a ground edge, hammered flats, chipped white armour on brass, a chain up the middle and a five-toothed drum in the hilt. Every part has its own texture, the chain and the teeth included (four sets of 1024 maps).

It was then sharpened and brightened, because the tip looked blunt and the whole sword looked dull. The edge now sweeps into one long point, the ground edge is pale polished steel, a thin line of light runs beside it, and the armour, brass and rails are all lighter. At night there is little for metal to reflect, so the metal maps stay at about 0.55 to 0.75. That lets street light show on the steel.

![[ratchet_drawn.jpg]]

![[ratchet_blender.jpg]]

![[ratchet_back.jpg]]

![[ratchet_redline.jpg]]

![[ratchet_combo.jpg]]

Every number is in `Gears` and `RatchetMoves` and is Claude's first guess. Tune them there.

| Key | Move | What it does |
|---|---|---|
| M1 | Notch, Backspin, Crank, Deadfall | 7, 7, 10 and 15 damage, each about 15% slower than the first version. Each clean hit winds one tooth |
| M1 with Space held | Jackup, Piledrive | Up and back down, 7 and 16 damage |
| E | Drive | A thrust that cuts three times, 13 in all. Every 6 s |
| R | Brace | Parries for a third of a second. Catching a hit winds two teeth and frees you at once; catching nothing leaves you open. Every 7 s |
| X | Overwind | Breaks a block. 8 damage, and 2.4 more for each tooth: 20 with all five. Every 9 s |
| V | Redline | Full meter. For 8 s the drum stays full and Overwind is back every 3.5 s |
| B | Finish | On someone who is down. Gives the health a devour gives a ghoul, and no hunger |

Teeth slip 12 s after the last one was wound. They show on the drum itself and as five diamonds over the ability bar: blue, and orange in Redline.

![[ratchet_deadfall.jpg]]

![[ratchet_finish.jpg]]

![[ratchet_page.jpg]]

### Where it is

- Scripts: `src/sides/ratchet/`. `Gears`, `RatchetMoves` and `RatchetPoses` go in `ReplicatedStorage.Hollow.Combat`, `Gear` under the server's CombatService, `Ratchet` and `GearBar` under the client's CombatController.
- Model: `blender/warden/ratchet.py` builds the seven parts and bakes their maps, `ratchet_icons.py` paints the icons from them. In Studio they are `ReplicatedStorage.Hollow.Combat.RatchetKit`.
- Uploaded: model 119638518972580. Maps as colour, normal, metal, rough, glow: near half of the blade 120906678759260, 78994636078578, 119239366262775, 126574074742762, 100351333866853; outer half 104378123011427, 137829533662239, 132515637335119, 93084775442061, 105110384021689; hilt 84025486702905, 80117072784674, 121009905984667, 132092864912711 (no glow); grip, drum, teeth and chain 132999783478625, 80458576784244, 93061670120032, 105149417185127, 81329825387114. Icons 82390796155986, menu picture 87196496047076.
- The first, thin version is kept in `ServerStorage.Ratchet_v1`, with the darker, blunter heavy sword beside it as `RatchetKit_v2`. Nothing uses either.
- Edited in Studio only, as the repo has no copy of them: AristocratPoses (now shared by any held blade), Poses, MarrowLash, Kits, Devours, Downed, CombatService, DownService, CombatController and its Hud, KaguneVoice, KaguneVoices, PromptController, DownController, PvPController, MenuController and its Pages, Ui.Theme, Ui.Art. Most are kept as they were in `ServerStorage.Combat_before_Ratchet`.

### Checked

In a Studio playtest with one player against the sparring partner: drawing, the whole combo, the air combo, Drive, Brace catching a hit, Overwind with five teeth, Redline, block, finishing, the menu pages, changing side both ways (a ghoul gets the same kagune back), and Aristocrat's stance and combo after its poses were shared.

With the heavy sword, everything there was played again except Brace catching a hit, changing side and Aristocrat, whose code did not change. With the sharper blade, drawing, the four-hit combo, Redline and carrying it on the back were played again. The deadfall, finisher and menu pictures in this note still show the blade before it was sharpened.

Not checked: two real players, phone, gamepad, and how the motor sounds. The clips load, but nobody has listened to them in a fight.

## The choice of side

![[side_choice.jpg]]

![[side_menu.jpg]]

Checked in a Studio playtest with one player: choosing by click, standing still until chosen, no kagune and no hunger for a Warden (also when the client asks the server directly), no change in a fight or within 60 s. The who-may-hurt-whom table was checked as a rule, not with two real players.

- Scripts: `src/sides/` (`Sides` in `ReplicatedStorage.Hollow`, `SideService` in the server's Services, `SideController` in the client's Controllers).
- Small edits in Studio only: StateKeys, PvP, Downed, CombatService, HungerService, CombatController, PromptController, HUDController, Pages, Ui.State. As they were before: `ServerStorage.Combat_before_Sides`.
- Testing something else? Set the workspace attribute `HollowSkipSide` to `Ghoul` or `Warden` to skip the question in Studio.
