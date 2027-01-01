# Two sides: ghouls and Wardens

Status: **draft for Aaron, Jan 1.** The weapon is waiting for a pick. Lines marked (Claude) are Claude's proposals, not Aaron's decisions.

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

## Built so far (Jan 1)

![[side_choice.jpg]]

![[side_menu.jpg]]

The choice, the rules between sides and "Change side" on the Status page are in the Studio place. Wardens are **unarmed** until the first weapon is in (`Sides.ARMED`), and cannot finish someone who is down yet.

Checked in a Studio playtest with one player: choosing by click, standing still until chosen, no kagune and no hunger for a Warden (also when the client asks the server directly), a Warden may not devour, no change in a fight or within 60 s, and a ghoul still draws. The who-may-hurt-whom table was checked as a rule, not with two real players. Not checked: phone, gamepad.

- New scripts: `src/sides/` (`Sides` in `ReplicatedStorage.Hollow`, `SideService` in the server's Services, `SideController` in the client's Controllers).
- Small edits in Studio only: StateKeys, PvP, Downed, CombatService, HungerService, CombatController, PromptController, HUDController, Pages, Ui.State. As they were before: `ServerStorage.Combat_before_Sides`.
- Testing something else? Set the workspace attribute `HollowSkipSide` to `Ghoul` or `Warden` to skip the question in Studio.
