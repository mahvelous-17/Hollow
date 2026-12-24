# PvP and parry

Aaron's ask (Dec 23): a working PvP system with a parry, the kagune on 1, and a dash on Q that feels good.

![[pvp_standoff_night.jpg]]

## Keys

| | Keyboard | Gamepad |
|---|---|---|
| Kagune out / away | 1 | D-pad down |
| Dash | Q | B |
| Parry | tap F as the hit comes | L1 |
| Block | hold F | L1 |
| Roll | tap Shift | none |
| Sprint | hold Shift | L3 |

## Dash
15 studs in 0.27 s in any direction, full speed on the first frame, untouchable for the first 0.15 s, 18 stamina, 0.85 s cooldown. Works once per jump in the air. It cuts the end of an attack short, and an attack cuts the end of the dash short. Numbers: `Config.Dodges.Dash`.

## Parry
F must go down at most 0.3 s before the hit, with the attacker in front. No damage; the attacker is stunned for 1.1 s and thrown back a little, which is enough for a free combo. A try that catches nothing starts a 0.75 s cooldown, so mashing F does not work, but holding F still blocks. Numbers: `Combat/Block`.

A lash lands 0.2 s after it starts. That is faster than most people react, so a parry is a read of the rhythm, not a reaction. If it proves too hard, raise `PARRY_WINDOW` first, then the lashes' `hitAt`.

![[pvp_parry_and_dash_poses.jpg]]
*Top: parry, 0.08, 0.3 and 0.6 s after the hit. Bottom: dash, 0.06, 0.14 and 0.22 s in.*

## Rules between players
All in `Combat/PvP`.
- Players do 80% damage to each other. Each hit of a string does 8% less than the one before, down to 40%.
- After 3 s of being stunlocked a player breaks free with 0.7 s of safety, however many people are hitting them.
- 4 s of safety after spawning. Attacking ends it.
- No PvP during the story: Intro, Apartment, Hunt and Chase.
- For 12 s after a hit both players are in a fight. Leaving the game then counts as a loss.
- Wins, losses and a streak are kept. Kill feed top left, banner for the two players. Nothing is paid out yet; `PvPService.beaten` is there for rewards.

## Fairness over the network
The server decides everything. A swing also checks where the target was on the attacker's screen, at most 0.25 s ago. A hit on a player waits up to 0.16 s (twice their ping) so that a parry or dash that was in time on their own screen counts.

## Checked
Two test clients in Studio (Dec 23): full combo 26 damage, parry with stun and riposte, dash through a lash, story and spawn safety, kill and feed, leaving in a fight. The server and clients agreed each time. Not checked: real internet lag, phones, more than two players.
