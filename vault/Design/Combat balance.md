# Combat balance

What "fair and technical" means for Hollow's fights, the numbers that follow from it, and how to check them.
Set on 2027-01-02. Where an older note gives another number for one of these, this note wins.

## The rules

1. **A perfect block answers a swing you can see.** F on a swing that has started parries. F before it only blocks.
2. **Ping does not widen the window.** It is measured on the defender's own screen.
3. **Mashing F loses to timing it.** A missed perfect block costs a second before the next try. A good one costs nothing.
4. **Every reward can be collected.** After a perfect block there is time to see it (0.25 s) and land the slowest M1 (0.40 s).
5. **A blocked finisher can be punished.** A finisher that hits still flows into the next move as fast as before.
6. **One blocked string never breaks a full guard.** Two do. Moves made to break guards take at least 0.45 s to land.
7. **A string that connects stays connected.** At least 0.10 s of stun to spare between hits, so a little lag does not drop it.
8. **Slow weapons hit harder, fast ones more often.** A full M1 string does 20 to 38 damage to a player of 100 health, at 13 to 21 a second.
9. **One opening never decides the fight.** At most 50 damage without an ultimate, 62 with one.
10. **The first blow wins.** Two swings that land within 1/30 s of each other trade. Otherwise the later one is stopped.

## What the research says

- People need about 0.25 s to react to something they see, so faster moves are read, not reacted to ([Infil, Killer Instinct guide](https://ki.infil.net/reaction.html)). Our fast M1s (0.15 to 0.20 s) are reads. The heavy ones (0.36 and 0.40 s) can be reacted to.
- For Honor treats attacks of 400 ms and under as reads on purpose ([Ubisoft, testing grounds](https://www.ubisoft.com/en-gb/game/for-honor/news-updates/66WvNXYWFKSpanlTv5rXBQ/testing-grounds-fight-system-improvements)). It also cut parry punishes because too large a reward made people afraid to attack ([Ubisoft, season 5](https://www.ubisoft.com/en-us/game/for-honor/news-updates/1ZO1qG5mqCaURiMFVgwlJl/season-5-core-fight-update)).
- Parry windows elsewhere: about 0.20 s in [Elden Ring](https://eldenring.wiki.fextralife.com/Parrying), 0.25 s in the Roblox game [Redliners](https://redliners-wiki.pages.dev/guides/parry-timing-guide/).
- [Deepwoken](https://deepwoken.fandom.com/wiki/Combat_Mechanics) has a 1.4 s parry cooldown that a success resets, and a failed parry still blocks.
- Recovery is what pays for a strong move: it sets how long the other side has to answer ([Game Developer, frame data](https://www.gamedeveloper.com/design/theory-aiding-asymmetrical-balance-with-frame-data)).

## What changed

| | Before | Now | Why |
|---|---|---|---|
| Perfect block window | 0.30 s, and it grew with ping | 0.20 s on your own screen | Longer than a fast M1 takes to land, so it worked before the swing began |
| Perfect block cooldown after a miss | 0.75 s | 1.0 s | Mashing F covered about half of all hits |
| Stun on a perfect block | 1.1 s | 0.9 s | Still enough for any weapon to answer |
| Attacker left open by a blocked finisher | 0.20 to 0.40 s | 0.55 s after it lands | Most could not be punished |
| Guard | 60 | 75 | One blocked Ratchet or Bellwether string broke it |
| Ratchet M1s | 12 / 12 / 16 / 22 | 11 / 11 / 14 / 18 | 43 damage a string, against about 25 for most. Speed is unchanged |
| Stun of the third M1 (Marrow, Executioner, Omen, Aristocrat) | 0.60 s | 0.65 s | Only 0.06 s to spare before the finisher |
| Aristocrat's Grand Banquet, second cut | 50 % | 35 % | 68 damage from one opening, now 61 |
| Two people swinging at once | The stopped swing could still land up to 0.25 s later | First blow wins | Felt like being hit by someone you had stopped |

The sparring partner now times its perfect block to your weapon, because the old fixed timing misses the shorter window on slow swings.

## Every weapon now

Damage is on a player. "Best opening" is the best combo the audit finds for a perfect player with everything ready.

| Weapon | First hit | M1 string | Per second | Guard it costs (of 75) | Best opening | With ultimate |
|---|---|---|---|---|---|---|
| Stormline | 0.15 s | 21 in 1.12 s | 18.8 | 37 | 39 | 39 |
| Marrow | 0.19 s | 25 in 1.38 s | 18.3 | 44 | 39 | |
| Executioner | 0.19 s | 25 in 1.38 s | 18.3 | 44 | 42 | 42 |
| Omen | 0.19 s | 25 in 1.38 s | 18.3 | 44 | 39 | |
| Aristocrat | 0.19 s | 22 in 1.38 s | 15.9 | 38 | 45 | 61 |
| Lantern | 0.20 s | 29 in 1.87 s | 15.7 | 50 | 39 | |
| Myriad | 0.20 s | 27 in 1.54 s | 17.3 | 46 | 44 | 54 |
| Bellwether | 0.36 s | 37 in 2.36 s | 15.8 | 64 | 47 | |
| Ratchet | 0.40 s | 37 in 2.58 s | 14.4 | 63 | 47 | 47 |

The audit does not count Executioner's Death Sentence or Omen's Polarity throws.

## Left alone on purpose

- How fast each M1 comes out. Changing it means animating every weapon again, and the spread between fast and heavy is right.
- The dash (0.2 s safe), the 3 s limit on one combo's stun, air combos, and the guard moves Palate and Brace.
- How fast a finisher that hits can be cancelled into an ability.

## Checking it

In Studio: `print(require(game.ServerStorage.HollowCombatAudit).report())`. It lists every weapon and every rule it breaks.
Run it after changing any combat number. The limits are at the top of the script (`src/combat/HollowCombatAudit.luau`).

Tested in a one-player playtest:
- Perfect block: F 0.16 s before the hit or later works, 0.19 s or earlier only blocks, or misses if F is let go again.
- All nine weapons: a full blocked string leaves guard, and the attacker is held for 0.55 s or more.
- Marrow with real input: Skewer comes out 0.27 s after a finisher that hit, and only after 0.55 s when it was blocked.

**Not tested yet:** two real players. Rule 2 with real ping, and rule 10, can only be felt that way.

## In the repo

`src/combat/` holds the changed scripts as they are in Studio. `RatchetMoves` and others also exist in older pull requests with the old numbers: take these.
The scripts from before are in `ServerStorage.Combat_before_Balance` in the place.
