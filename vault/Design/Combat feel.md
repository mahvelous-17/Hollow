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

Damage, hit timing, stun and hitboxes did not change. General numbers are in `Config.Movement` (`Strike...`), per-move numbers in `MarrowLash`, `MyriadMoves` and `LanternMoves`.

![[combat_feel_myriad_poses.jpg]]
*The body through one Myriad chain, a frame every 0.13 s.*

## Checked and not checked

- Checked with one player: M1 chains of all three kagunes, a miss while walking, a jump attack, Skewer's pull, dash cancel, block cancel, and trading hits with the sparring partner.
- Not checked: two real players, real network lag, phones.
