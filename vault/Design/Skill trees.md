# Skill trees

Every kagune and Ratchet has its own tree. Made on 2027-01-02. The live numbers are in `SkillTrees.luau`; the words in the game are written from them.

![[skill_tree_marrow.jpg]]

## How it looks

Key **N** or the Skills tab of the menu opens it as a screen of its own. The mood follows Aaron's reference: the endless, silent place inside Eren's mind in Attack on Titan, where one giant tree joins everybody. We take the feeling of it only. The tree, the sand and the sky are our own.

- **One tree of light on an endless plain of pale sand.** Its trunk comes out of the ground, goes up into the sign of the weapon, and the crown divides again and again over the whole sky. Every weapon has a crown of its own. The skills hang in it, in every direction from the middle.
- **The player stands at the foot**, very small, seen from behind.
- **Nothing is a painted background.** The tree is about 250 moving curves, the dunes are very large discs with light on their edges, and the stars are dots. All of it sways in the same slow wind and leans with the mouse.
- **Each branch has its own colour:** rose, gold and sky blue. The tree itself stays pale, so that the skills stand out.
- **The middle is the heart of the tree:** a ball of dark glass in a wreath of strands, in the colour of the weapon. Fibres of light run into it like in an eye, in two layers that turn against each other and breathe, and the sign of the weapon is in the dark between them.
- **Every skill is a crystal that strands of the tree have grown round**, and the buttons are made the same way. A first or last skill has a whole crown of shoots. Bright strands mean owned, blue ones are asleep, and a path that is closed has gone dark.
- **Opening:** the night opens from the middle, the trunk rises out of the sand, and the crown grows until it is the sky. Another weapon: the crown goes in and the next one grows.
- **Taking a skill:** light runs to it from the middle, it bursts, and a wave of light goes up the trunk and out to the ends of the crown and lights the sand. A last skill does it bigger.
- **Sound:** wind over the sand for as long as it is open, and a long echo on everything. All of it is made of real recordings by Pro Sound Effects from the Creator Store.

| Part | Script in `src/skills` |
|---|---|
| The place: sand, stars, the great tree | `Realm.luau` |
| The skills, their links, opening and unlocking | `Growth.luau` |
| Bursts, sparks and dust | `Light.luau` |
| The words and buttons round it | `SkillController.luau` |
| Every sound of the interface | `Sound.luau` |

The woven frames and the heart are made by `tools/ui_art/strands.py`, the crystals by `tools/ui_art/heavens.py`, the bursts by `tools/ui_art/fx.py`. They keep their pictures in `assets/ui`; the uploaded ids are in `Art.luau`.

![[skill_tree_unlock.jpg]]
At phone size:

![[skill_tree_omen_phone.jpg]]

## How it works

- **One level for the whole character**, up to 50. Each level gives one skill point, and level 1 starts with one.
- **Points can go into any weapon** of your side. Ghouls and Wardens each have their own full set of points.
- **Three branches for each weapon.** The first skill opens a branch. Then it splits into two paths, and taking one closes the other. The last skill waits at the end of either path.
- **One last skill for each weapon**, so a player has to choose which branch to finish.
- A full tree takes 15 of the 30 points in it. That gives 24 different full builds for each weapon, 216 in all.
- **Reset is free**, one weapon at a time, and gives every point back. Nothing can be changed during a fight.

| Skill | Points | From level |
|---|---|---|
| First | 1 | 1 |
| Path, first step | 1 | 2 |
| Path, second step | 2 | 4 |
| Last | 3 | 8 |

## Experience

The next level takes 100 + 40 for each level you already gained. Level 15, one full tree, is about 5,000.

| For | XP |
|---|---|
| Beating a player | 100, then 50, 25 and 0 for the same one within 10 minutes |
| The first hunt of the story, once | 150 |
| Devouring someone | 30 |
| Beating the sparring partner | 30 |
| Beating anyone else | 15 |

Missions should call `ProgressService.award(player, amount, "Mission")`.

## Rules for the numbers

1. A skill improves moves the weapon already has. None adds an attack or changes when a move hits, because the poses depend on the timing.
2. Every full build keeps the rules in [[Combat balance]]. After changing a number run `print(require(game.ServerStorage.HollowCombatAudit).trees())`.
3. Extra damage over time cannot finish anyone.
4. The server decides everything. The screen only asks.

Result for all 216 builds: the best opening does 49 damage (limit 50), 61 with an ultimate (limit 62).

## Saving

Level, experience and skills are saved for each player. One server holds a player's save at a time. If it cannot be loaded, they play on and the stored save is never written over.

Studio has API access off for this game, so nothing is kept there and the page says so. The saving code was tested with a pretend store. To try the real one: Experience Settings > Security > Enable Studio Access to API Services.

![[skill_level_up.jpg]]

## The trees

"Left" and "Right" are the two paths.

### Marrow Lash

**Tether**

| | Skill | What it does |
|---|---|---|
| First | Barbed Tip | Skewer: 10% more damage. |
| Left | Long Bones | Skewer: 15% more reach. |
| Left | Impaler | Skewer catches everyone in its line, not only the first. |
| Right | Quick Coil | Skewer: ready 12% sooner. |
| Right | Rebound | Landing Hammerfall makes Skewer ready at once. |
| Last | Marrow Drain | Skewer: heals you for 50% of the damage. Skewer: stuns 0.1 s longer. |

**Flail**

| | Skill | What it does |
|---|---|---|
| First | Dense Bone | Light hits: 5% more damage. |
| Left | Wide Sweep | Light hits: 15% wider. |
| Left | Bone Breaker | Your hits wear a block down 20% faster. |
| Right | Loose Joints | After an ability lands you move 12% faster for 2.5 s. |
| Right | Momentum | The last hit of a combo takes 1 s off every cooldown. |
| Last | Shatterpoint | 15% more damage to anyone under 35% health. |

**Hide**

| | Skill | What it does |
|---|---|---|
| First | Ribcage | Blocked hits cost you 12% less guard. |
| Left | Counterweight | A parry takes 1.5 s off every cooldown. |
| Left | Knit Bone | A parry heals you for 8. |
| Right | Hard to Hold | Your breakout fills 25% faster. |
| Right | Second Wind | The last hit of a combo gives back 15 stamina. |
| Last | Unbroken | The last hit of a combo: light hits do not stop you before it lands. |

### Myriad

**Thorns**

| | Skill | What it does |
|---|---|---|
| First | Keen Growth | Splinter: 25% more damage. |
| Left | Deep Roots | Splinter: the needles stay 2 s longer. |
| Left | Glass Storm | Shatter: 20% more damage. |
| Right | New Shoots | Splinter: ready 15% sooner. |
| Right | Slow Poison | Splinter: 5 more damage over 3 s. It cannot finish anyone. |
| Last | Forest of Glass | Ten Thousand Thorns charges 25% faster. Ten Thousand Thorns: heals you for 30% of the damage. |

**Shell**

| | Skill | What it does |
|---|---|---|
| First | Thicker Plate | Blocked hits cost you 12% less guard. |
| Left | Quick to Close | Carapace: ready 15% sooner. |
| Left | Bristling | Bristle: 25% more damage. Bristle: 15% more reach. |
| Right | Patience | A parry takes 1.5 s off every cooldown. |
| Right | Mending Crystal | A parry heals you for 5. Bristle: heals you for 50% of the damage. |
| Last | Living Armour | The last hit of a combo: light hits do not stop you before it lands. Under 35% health you take 10% less damage. |

**Undergrowth**

| | Skill | What it does |
|---|---|---|
| First | Long Tails | Light hits: 6% more reach. |
| Left | Deep Dig | Burrow: 20% more reach. |
| Left | Cave In | Landing Collapse makes Burrow ready at once. |
| Right | Fault Line | Fracture: 20% more reach. Fracture: 20% wider. |
| Right | Aftershock | Fracture: ready 15% sooner. |
| Last | Bedrock | Your hits wear a block down 15% faster. 12% more damage to anyone under 35% health. |

### Lantern Moth

**Flight**

| | Skill | What it does |
|---|---|---|
| First | Light Wings | Flying costs 25% less stamina. |
| Left | Long Dive | Nightdive: 15% more reach. |
| Left | Moth to Flame | Landing Cinderfall makes Nightdive ready at once. |
| Right | Quick Wings | Nightdive: ready 15% sooner. |
| Right | Slipstream | After an ability lands you move 15% faster for 2.5 s. |
| Last | Burning Dive | Nightdive: 3 more damage over 3 s. It cannot finish anyone. Nightdive: 20% wider. |

**Fire**

| | Skill | What it does |
|---|---|---|
| First | Hot Scales | Scalestorm: 10% more damage. |
| Left | Ash Storm | Scalestorm: 15% more reach. |
| Left | Wildfire | Scalestorm: 30% wider. |
| Right | Wing Blades | Light hits: 12% wider. |
| Right | White Heat | The last hit of a combo: 12% more damage. |
| Last | Candle's End | 15% more damage to anyone under 35% health. |

**Dust**

| | Skill | What it does |
|---|---|---|
| First | Soft Dust | Blocked hits cost you 10% less guard. |
| Left | Powder Wings | Your breakout fills 25% faster. |
| Left | Feed the Flame | The last hit of a combo: heals you for 40% of the damage. |
| Right | Blinding Scales | A parry takes 1.5 s off every cooldown. |
| Right | Updraught | The last hit of a combo gives back 15 stamina. |
| Last | Undying Ember | A parry heals you for 6. Putting someone down heals you for 25. |

### Executioner

**Open Wounds**

| | Skill | What it does |
|---|---|---|
| First | Ragged Edge | Cuts stay open 3 s longer. |
| Left | Twin Sting | Puncture leaves 1 more cut. |
| Left | Salt | Reopen: 20% more damage. |
| Right | Quick Tear | Reopen: ready 15% sooner. |
| Right | Blood Price | Reopen: heals you for 50% of the damage. |
| Last | Long Sentence | Death Sentence lasts 2 s longer. Death Sentence charges 15% faster. |

**The Sting**

| | Skill | What it does |
|---|---|---|
| First | Extra Segment | Light hits: 6% more reach. |
| Left | Long Sting | Puncture: 15% more reach. |
| Left | Venom | Puncture: 4 more damage over 3 s. It cannot finish anyone. |
| Right | Fast Coil | Puncture: ready 15% sooner. |
| Right | Headsman | The last hit of a combo: 12% more damage. |
| Last | Clean Cut | 15% more damage to anyone under 35% health. |

**Shed Skin**

| | Skill | What it does |
|---|---|---|
| First | Loose Plates | Molt: ready 10% sooner. |
| Left | New Skin | Each Molt grows back 6 s sooner. |
| Left | Barbed Shell | Your shell: 50% more damage. Your shell: stuns 0.1 s longer. |
| Right | Hookline | Gallows: ready 15% sooner. |
| Right | Reel In | Gallows: 35% more damage. Gallows: heals you for 50% of the damage. |
| Last | Hard Plates | Blocked hits cost you 15% less guard. Your breakout fills 30% faster. |

### Bellwether

**The Ram**

| | Skill | What it does |
|---|---|---|
| First | Run Up | Stampede: 12% more reach. |
| Left | Thick Skull | Stampede: light hits do not stop you before it lands. |
| Left | Trample | Stampede: throws them 25% further. Stampede: ready 8% sooner. |
| Right | Fresh Legs | Stampede: ready 12% sooner. |
| Right | Follow Through | The last hit of a combo takes 1.5 s off every cooldown. |
| Last | Avalanche | Your hits wear a block down 12% faster. After an ability lands you move 15% faster for 2.5 s. |

**The Serpent**

| | Skill | What it does |
|---|---|---|
| First | Long Neck | Devour: 10% more reach. |
| Left | Big Bite | Devour: heals you for 100% of the damage. |
| Left | Second Helping | Devour: ready 15% sooner. |
| Right | Wide Jaw | Devour: 40% wider. |
| Right | Snake Venom | Devour: 2 more damage over 3 s. It cannot finish anyone. |
| Last | Endless Appetite | Every hit: heals you for 10% of the damage. |

**Iron**

| | Skill | What it does |
|---|---|---|
| First | Broad Horns | Blocked hits cost you 12% less guard. |
| Left | Iron Hooks | Light hits: light hits do not stop you before it lands. |
| Left | Iron Crown | The last hit of a combo: light hits do not stop you before it lands. |
| Right | Short Temper | A parry takes 2 s off every cooldown. |
| Right | Warm Blood | A parry heals you for 10. |
| Last | Last One Standing | Under 35% health you take 15% less damage. |

### Stormline

**Charge**

| | Skill | What it does |
|---|---|---|
| First | Static | Hits fill the bar 15% faster. |
| Left | Lasting Charge | Targets stay charged 3 s longer. |
| Left | Short Circuit | Shorting the other charge does 1 more damage. |
| Right | Smooth Crossing | Invert no longer costs any of the bar. |
| Right | Overflow | After an ability lands you move 12% faster for 2.5 s. |
| Last | Live Wire | Dynamo lasts 2 s longer. Dynamo charges 15% faster. |

**Field**

| | Skill | What it does |
|---|---|---|
| First | Strong Field | Bodies you throw: 25% more damage. Bodies you drag in: 25% more damage. |
| Left | Hard Landing | Slamming someone into a wall: 25% more damage. |
| Left | Grounded | Slamming someone into a wall: stuns 0.15 s longer. |
| Right | Fast Switch | Polarity: ready 12% sooner. |
| Right | Draw Power | Slamming someone into a wall: heals you for 50% of the damage. |
| Last | Breakdown | Your hits wear a block down 20% faster. 10% more damage to anyone under 35% health. |

**Blades**

| | Skill | What it does |
|---|---|---|
| First | Long Edge | Light hits: 10% wider. |
| Left | Overcharge | Surge: 12% more reach. |
| Left | Spark Gap | Surge: ready 15% sooner. |
| Right | Wide Storm | Tempest: 15% more reach. |
| Right | Rolling Thunder | Tempest: ready 15% sooner. |
| Last | High Voltage | Light hits: 10% more damage. |

### Aristocrat

**The Table**

| | Skill | What it does |
|---|---|---|
| First | Slow Dinner | Plates stay on the table 3 s longer. |
| Left | Long Knife | Carve: 12% more reach. |
| Left | Leftovers | Carve leaves you one plate when it spends three or more. |
| Right | Next Course | Carve: ready 15% sooner. |
| Right | Rare | Carve: heals you for 40% of the damage. |
| Last | Long Banquet | Grand Banquet lasts 2 s longer. Grand Banquet charges 15% faster. |

**The Duel**

| | Skill | What it does |
|---|---|---|
| First | Good Footwork | Piercing Elegance: 10% more reach. |
| Left | Refined Palate | Palate: ready 12% sooner. |
| Left | Good Manners | A parry heals you for 8. |
| Right | Empty Hand | Sleight: ready 20% sooner. |
| Right | Light Feet | After an ability lands you move 12% faster for 2.5 s. |
| Last | Last Word | Riposte: 30% more damage. A parry takes 1.5 s off every cooldown. |

**The Blade**

| | Skill | What it does |
|---|---|---|
| First | Grown Edge | Light hits: 6% more reach. |
| Left | Heavy Hilt | Your hits wear a block down 20% faster. |
| Left | Full Swing | The last hit of a combo: 25% wider. |
| Right | Quick Wrist | Piercing Elegance: ready 15% sooner. |
| Right | Red Thread | Piercing Elegance: heals you for 30% of the damage. |
| Last | Final Course | 15% more damage to anyone under 35% health. |

### Omen

**Shroud**

| | Skill | What it does |
|---|---|---|
| First | Torn Hem | Visitation: 10% more reach. |
| Left | Early Visit | Visitation: ready 15% sooner. |
| Left | Closed Casket | Visitation: stuns 0.1 s longer. Visitation: 15% wider. |
| Right | Borrowed Breath | Visitation: heals you for 60% of the damage. |
| Right | Withering | Visitation: 4 more damage over 3 s. It cannot finish anyone. |
| Last | Return Visit | Landing Interment makes Visitation ready at once. |

**Scythe**

| | Skill | What it does |
|---|---|---|
| First | Long Feathers | Light hits: 10% wider. |
| Left | Whetted | Light hits: 5% more damage. |
| Left | Reaper's Arm | Light hits: 10% more reach. |
| Right | Dead Weight | Your hits wear a block down 20% faster. |
| Right | Tolling | The last hit of a combo takes 1.5 s off every cooldown. |
| Last | Last Breath | 18% more damage to anyone under 35% health. |

**Grave**

| | Skill | What it does |
|---|---|---|
| First | Folded Wing | Blocked hits cost you 10% less guard. |
| Left | Cold Blood | Under 35% health you take 8% less damage. |
| Left | Carrion | Putting someone down heals you for 25. |
| Right | Restless | Your breakout fills 25% faster. |
| Right | Ghost Walk | After an ability lands you move 15% faster for 2.5 s. |
| Last | Not Yet | Under 35% health you take 10% less damage. A parry heals you for 6. |

### Ratchet

**The Drum**

| | Skill | What it does |
|---|---|---|
| First | Oiled Pawl | Teeth slip 4 s later. |
| Left | Driven Gear | Drive winds 1 tooth when it lands. |
| Left | Held Spring | Overwind leaves 1 tooth wound. |
| Right | Kickback | A caught parry winds 1 more tooth. |
| Right | Flywheel | A parry takes 1.5 s off every cooldown. |
| Last | Over the Line | Redline lasts 2 s longer. Redline charges 15% faster. |

**The Edge**

| | Skill | What it does |
|---|---|---|
| First | High Torque | Drive: 12% more reach. |
| Left | Short Chain | Drive: ready 12% sooner. |
| Left | Ragged Chain | Drive: 2 more damage over 3 s. It cannot finish anyone. |
| Right | Long Fangs | Overwind: 10% more reach. |
| Right | Quick Release | Overwind: ready 12% sooner. |
| Last | Verdict | 15% more damage to anyone under 35% health. |

**The Oath**

| | Skill | What it does |
|---|---|---|
| First | Firm Stance | Blocked hits cost you 12% less guard. |
| Left | Hard to Move | Your breakout fills 25% faster. |
| Left | Duty | Under 35% health you take 12% less damage. |
| Right | Heavy Steel | Your hits wear a block down 12% faster. |
| Right | Drilled | The last hit of a combo gives back 15 stamina. |
| Last | Hold the Line | A parry heals you for 8. Light hits: light hits do not stop you before it lands. |
