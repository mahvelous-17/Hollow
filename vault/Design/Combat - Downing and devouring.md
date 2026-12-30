# Combat: downing and devouring

A hit that would kill a player puts them on the ground instead. They get up by themselves unless another player devours them with **B**. Numbers: `src/shared/Combat/Downed.luau`. How it is wired: `docs/FOUNDATION.md`, "Going down and devouring".

- **Kid friendly (Aaron, Dec 30):** the kagune does it, never the mouth. Each kagune comes down on the body with its own air-combo finisher, stays there, and drains it as red light. No blood and no wet sounds.
- **Short, like Grand Piece Online:** 1.4 s with the kagune out, plus the 1.6 s it takes to pull it out if it was away. No published number for GPO turned up, so 1.4 s is an estimate.
- Down for 15 s after a player, 7 s after an NPC. Up again with 30% health and 3 s of safety.
- Any hit on the one who devours saves the one on the ground. The win goes to whoever devoured, with 35% health and 40 hunger.
- Story parts are left alone: dying there works as before.

![[107_devour_myriad.jpg]]
![[108_devour_marrow.jpg]]
