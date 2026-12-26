# Combat feel

Aaron asked for smoother combat, with GPO and Project Slayers as the reference for feel only. The moves, effects and sounds stay Hollow's own. Applies to all three kagunes.

## What was rough (measured, one player, Studio)

- Each hit shoved the attacker at a flat 16 studs/s for 0.13 s, then stopped dead.
- The attacker ran into the target: 7 studs apart became 1.9.
- A finisher threw the target 50+ studs in a straight line at full speed.
- Avatars with the newer joints (`AnimationConstraint`) never showed the attack body poses at all.

## How it works now

| Part | Rule | Where |
|---|---|---|
| Step into the hit | One smooth swell of speed around the hit. It carries run-in momentum and stops 4.2 studs from the target. | `CharacterController.strike` |
| Between hits | With a target in front, the attacker keeps gliding at 4 studs/s so the two travel together. | `StrikeFlow` |
| Moving while attacking | You keep 30 to 55% of walk speed, and full speed comes back over the recovery. | `moveSpeed` per move |
| Pushes | Start fast and ease to zero. Distance = `knockback` × time (0.2 s light, 0.4 s heavy, 0.24 s pull). | `Combat/Push` |
| Hit-stop | About half as long on light hits. The time lost is won back, so the next hit is not late. | `hitstop` per move |
| Input | A press is kept for 0.4 s (was 0.25). | `INPUT_BUFFER` |
| Cancels | Block, dash and roll all cut the recovery short from `cancelAt`. | `RecoverAt` |
| Body | Attack poses play on every R15 avatar. | `Combat/Poses` |
| Camera | Less shake on light hits, with a small lean that alternates sides. | `CombatController` |

In that first round damage, hit timing, stun and hitboxes did not change. General numbers are in `Config.Movement` (`Strike...`), per-move numbers in `MarrowLash`, `MyriadMoves` and `LanternMoves`.

![[combat_feel_myriad_poses.jpg]]
*The body through one Myriad chain, a frame every 0.13 s.*

## Round two: air combo and breakout (Dec 25)

Aaron asked to study both games and move closer to them. What the sources say, next to what Hollow had:

| Mechanic | GPO | Project Slayers | Hollow before |
|---|---|---|---|
| Launch out of an M1 combo | Hold Space, the 4th M1 goes up and the 5th slams down | Space during the attack | nothing |
| Getting out of a combo | none found | a gauge fills while you are hit, then Q | only the automatic break after 3 s |
| Timed block | stuns the attacker, about 2 s | long stun | parry on F, 1.1 s |
| Block breaks | yes | yes | yes |
| Dash cancels | yes | yes, and a dash timed through an attack stuns briefly | dash cancel, no stun |

Sources, all written by fans, so treat the numbers as rough: [GPO slang](https://grand-piece-online.fandom.com/wiki/Abbreviations_%26_Slang), [Project Slayers PvP](https://en.namu.wiki/w/Project%20Slayers/PvP), [Project Slayers combos](https://projectslayer.top/en/mechanics/project-slayers-combos), [Project Slayers 2](https://en.namu.wiki/w/Project%20Slayers%202). The first two rows were the biggest gaps, so those were built. The moves, poses and effects are our own.

**Air combo.** Hold jump during the third hit. The fourth M1 becomes a Rise, and if it lands both fighters go 8.5 studs up and hang there for 0.95 s. The next M1 is a Drop that throws the target into the road. A Rise that misses or is blocked lifts nobody and ends the combo, like a finisher. Jump does not jump during an attack, and it has to be let go before the next jump.

| Kagune | Rise (6 damage) | Drop |
|---|---|---|
| Marrow Lash | Uproot | Hammerfall, 14 |
| Myriad | Breach | Collapse, 13 |
| Lantern Moth | Updraft | Cinderfall, 14 |

**Breakout.** Every attack that hits a player fills a meter, 8 for a full one. With a full meter, the dash key in the middle of a combo ends the stun, gives 0.7 s of safety, throws the attacker about 8 studs back and stuns them for 0.45 s. That empties the meter, and so does dying. It does not help against a parry or a broken guard. The line above stamina says when it is ready.

Numbers: `launch`, `slam` and `AIR_TIME` with the moves, `BREAKOUT_...` in `Combat/PvP`. The sparring partner ends about a third of its strings in the air (`Config.Sparring.AirChance`).

![[combat_air_combo.jpg]]
*Frozen frames, 0, 0.1, 0.25, 0.42 and 0.5 s after the Rise lands. Top to bottom: Marrow Lash (its last frame is outside the picture), Myriad, Lantern Moth.*

Checked with one player: the air combo with all three kagunes, a Rise into empty air, a Rise into a block, being launched and slammed by the sparring partner, and breaking out in mid-air. Not checked: two real players, real network lag, phones.

Left for later: a longer parry stun like GPO's. The reward for a dash timed through an attack came in round three.

## Round three: balancing the kagunes (Dec 26)

Worked out from the move data, with the PvP rules (80% damage, less for each attack in a string):

| M1 combo against a player | Damage before | Damage per second before | Damage now | Damage per second now |
|---|---|---|---|---|
| Marrow Lash | 26 | 10.4 | 25 | 10.1 |
| Myriad | 24 | 8.8 | 27 | 9.7 |
| Lantern Moth | 24 | 7.9 | 29 | 9.7 |

The gap was 30% and is now 4%. Two rules caused most of it. The damage falloff counted hits, and Marrow's combo has 4 while Lantern's has 7, so quick small hits were worth less and were rounded down each time. The breakout meter counted hits too, so Lantern's victims got their escape almost twice as fast. Both now count attacks.

What each one is for:
- **Marrow Lash:** the quickest combo, and Skewer pulls a runner back.
- **Myriad:** reach, a trap under the target, and the Carapace counter. Its air combo now leads into Burrow (Collapse stuns 1.15 s, was 0.9).
- **Lantern Moth:** wide hits all round, a slower but heavier combo, and Nightdive to close in, because it has no pull and cannot fly in a fight. See [[Combat - Lantern Moth]].

The best combo from one opening does 32 to 38 damage of 100 with all three.

**Dash punish.** See [[PvP and parry]].

Checked with one player: Nightdive from 18 studs into a full combo and without a target, Collapse into Burrow, dashing through the sparring partner's Skewer, and the meter filling in 8 attacks. The PvP damage numbers come from the calculation, not from a fight. Not checked: two real players, real network lag, phones.

## Round one: checked and not checked

- Checked with one player: M1 chains of all three kagunes, a miss while walking, a jump attack, Skewer's pull, dash cancel, block cancel, and trading hits with the sparring partner.
- Not checked: two real players, real network lag, phones.
