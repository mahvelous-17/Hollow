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
| Air combo | hold Space during the third M1 | A |
| Break out of a combo | Q with a full meter | B |
| Roll | tap Shift | none |
| Sprint | hold Shift | L3 |

## Dash
18 studs in 0.36 s in any direction, untouchable for the first 0.2 s, 18 stamina, 0.85 s cooldown. Works once per jump in the air, and you keep falling during it (Aaron, Dec 23). It cuts the end of an attack short, and an attack cuts the end of the dash short. You can jump out of it after the untouchable part and keep the speed. Numbers: `Config.Dodges.Dash`.

- **Speed:** full speed (~78 studs/s) from the first frame for 0.1 s, then it eases down to a run. Keep holding a direction and you run out of it; let go and it skids about 2 studs. The old dash dropped from 64 to 13 in 0.05 s, which felt like hitting a wall.
- **Body:** a low lunge and a planted catch, with separate shapes for forward, sideways and back, mixed for diagonals (`LUNGE` and `CATCH` in `Locomotion`).
- **Kagune:** both forms stream out behind the body and swing back up (`DASH_DRAG`, `DASH_BEND`).
- **Camera:** falls up to 2.6 studs behind (`Config.Camera.DashSlack`), widens a little and leans to the side.
- **Effects:** dust from the push-off and under the catching foot, a scuff and a rush of air. No lines, trails or afterimages.
- **Other players' dashes:** the pose waits up to 0.25 s for their body to start moving, because the news of a dash arrives before the smoothed movement.

![[dash_before_after.jpg]]

**Punish (Dec 26).** Dash through a hit during the untouchable 0.2 s and the attacker stumbles, open for 0.6 s: enough to start a combo, less than a parry's 1.1 s. One dash pays once. Works on the sparring partner too. Number: `SLIP_STUN` in `Combat/PvP`.

## Parry
F must go down at most 0.3 s before the hit, with the attacker in front. No damage; the attacker is stunned for 1.1 s and thrown back a little, which is enough for a free combo. A try that catches nothing starts a 0.75 s cooldown, so mashing F does not work, but holding F still blocks. Numbers: `Combat/Block`.

A lash lands 0.2 s after it starts, so a parry is mostly a read of the rhythm. The slow fourth lash (0.38 s) is the easiest one to catch: block the first three, let go, and tap F again. If parrying proves too hard, raise `PARRY_WINDOW` first, then the lashes' `hitAt`.

![[pvp_parry_and_dash_poses.jpg]]
*Top: parry, 0.08, 0.3 and 0.6 s after the hit. The bottom row shows the old dash.*

## Aiming
In shiftlock an attack goes where the camera looks. With a free camera it goes where you are walking, and if you stand still it turns to the closest target, the ones in front first. While you block with a free camera the body keeps turning to the closest target, because the block only covers the front.

## Sparring partner
A masked ghoul stands on the street south of the spawn, so fights can be practised alone. Walk up with the kagune out and it fights with the same moves as a player: strings of two to four lashes on a steady 0.5 s beat, sometimes one that ends in an air combo, a Skewer from range, and sometimes a block or a parry. Put the kagune away or walk off and it goes home and heals. Players in the story are left alone. Numbers and the on/off switch: `Config.Sparring`.

![[pvp_kill_feed_sparring.jpg]]

## Rules between players
All in `Combat/PvP`.
- Players do 80% damage to each other. Each attack of a string does 8% less than the one before, down to 40%. An attack with several hits counts once, and what rounding takes from one hit goes to the next.
- 8 attacks taken fill the breakout meter (two full combos): Q then ends the combo you are in and throws the attacker off. See [[Combat feel]].
- After 3 s of being stunlocked a player breaks free with 0.7 s of safety, however many people are hitting them.
- 4 s of safety after spawning. Attacking ends it.
- No PvP during the story: Intro, Apartment, Hunt and Chase.
- **In combat:** when one real player hits another, both are in combat for 12 s, and every new hit restarts it. Blocked and parried hits count. NPCs and the sparring partner never start it. It ends early on death. The screen shows `In combat` with the seconds left.
- **While in combat** the Lantern Moth cannot fly, and leaving the game counts as a loss. The time is `FIGHT_TIME` in `Combat/PvP`.
- Wins, losses and a streak are kept. Kill feed top left, banner for the two players. Nothing is paid out yet; `PvPService.beaten` is there for rewards.

## Fairness over the network
The server decides everything. A swing also checks where the target was on the attacker's screen, at most 0.25 s ago. A hit on a player waits 0.05 s plus their round trip and the attacker's one-way delay, at most 0.25 s, so that a parry or dash that was in time on their own screen counts. Someone who has just dashed is judged where they are now, so dashing out of reach works. A dash that starts while the hit is still waiting always gets away. Other players never shield someone from a swing.

## Checked
Two test clients in Studio (Dec 23): full combo 26 damage, parry and riposte, breaking free after a 3 s stun string, story and spawn safety, kill and feed, leaving in a fight. With one client pressing 0 to 0.2 s after it saw a swing, all 5 parries counted, and all 6 dashes (0 to 0.15 s) got away. The sparring partner was fought with both kagune forms, and the gamepad buttons were pressed one by one.

Simulated lag (Dec 24), 80 ms each way, against a scripted swing: presses 0 to 0.2 s after seeing it all parried (5 of 5) or dashed clear (5 of 5); at 0.35 s both were too late and got hit.

Phone layout (Dec 24): mocked up in Studio at 844 x 390 and 667 x 375. On touch the win banner is smaller and sits right of the vitals and the menu button, and the kill feed keeps 3 rows instead of 5.

Three test clients (Dec 24): one swing hits both players standing in a line, and two on one works.

Not checked: real internet lag, a real phone, more than three players.

Round three (Dec 24), two clients: combo, kill, respawn and leaving mid-fight (counts as a loss) all still work. Fixed on the way: a character that vanished while stunned left the next one frozen; a dash cut the safety after breaking free short; a server shutdown counted as leaving a fight (this last one is not tested).

## How it reads
On a parry the attacker's tendril stops, its red trail ends, and it springs back, with white sparks. A hit turns the body red instead. The parrying player also sees the attacker's health bar. Myriad's tails catch on the guard for a moment, then do the same. A swing that is interrupted by a hit stops the same way, and no longer lunges its owner forward. The kagune parts have a dark base colour, so they are not grey while their textures load (set on the templates in MarrowKit and MyriadKit, in the place itself).

![[pvp_parry_frames.jpg]]
Parry, seconds after the swing starts.

![[pvp_hit_frames.jpg]]
The same swing landing.

