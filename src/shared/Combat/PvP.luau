--!strict
--[[
	Rules for players fighting players. Every number is here. The server applies them
	(CombatService, PvPService); clients read them to predict hits and to show state.

	Player attributes, set by PvPService:
	  PvPSafe      bool    in a story part (SAFE_STAGES below): cannot hurt players or be hurt by them
	  InFightUntil number  server time. In combat until then: one real player hit another (a blocked
	                       or parried hit counts, NPCs never do). Ask PvP.inCombat(player). It
	                       grounds the Lantern Moth, and leaving the game counts as a loss
	  Streak       number  players beaten since the last death
	Character attribute:
	  Breakout     number  0..1. Fills with every hit a player takes. Full: Q while a combo has them
	                       stunned breaks out of it
	  SafeUntil    number  server time. Just spawned: nothing hurts it. Ends at its first attack
]]

local Players = game:GetService("Players")

local PvP = {
	DAMAGE = 0.8, -- share of a move's damage that one player does to another

	-- A string of hits without a gap. Each one does less, and after MAX_STUN seconds the victim
	-- breaks free with a moment of safety, however many players are hitting them.
	FALLOFF = 0.08, -- less damage per hit after the first
	FALLOFF_MIN = 0.4,
	MAX_STUN = 3,
	CHAIN_GAP = 0.5, -- seconds out of stun that end the string
	BREAK_FREE = 0.7,

	-- Breaking out by hand: a full meter and Q, once per meter (CombatService)
	BREAKOUT_HITS = 10, -- hits taken that fill it: about two full combos
	BREAKOUT_STUN = 0.45, -- for the one who was attacking
	BREAKOUT_PUSH = 40, -- studs/s, for Push.PARRY_TIME
	BREAKOUT_REACH = 16, -- further away than this the attacker is left alone

	SPAWN_SAFE = 4,
	FIGHT_TIME = 12, -- after the last hit given or taken
	SAFE_STAGES = { Intro = true, Apartment = true, Hunt = true, Chase = true }, -- PrologueStage

	-- A hit is judged against where the target was on the attacker's screen, up to this long ago.
	REWIND_MAX = 0.25,
	DODGE_CLEAR = 0.4, -- but not for this long after a dash or roll began: dashing out of reach works
	SCREEN_DELAY = 0.1, -- other players are drawn about this much late, on top of the ping
}

--- False if `attacker` may not hurt `victim`, because one of the two players is in a story part.
function PvP.canHurt(attacker: Model, victim: Model): boolean
	local a, v = Players:GetPlayerFromCharacter(attacker), Players:GetPlayerFromCharacter(victim)
	return not a or not v or (a:GetAttribute("PvPSafe") ~= true and v:GetAttribute("PvPSafe") ~= true)
end

--- True while a player is in combat with another real player. Works on the server and on clients.
function PvP.inCombat(player: Player?): boolean
	local t = player and player:GetAttribute("InFightUntil")
	return type(t) == "number" and t > workspace:GetServerTimeNow()
end

--- Share of the damage that hit number `n` of a string does.
function PvP.falloff(n: number): number
	return math.max(PvP.FALLOFF_MIN, 1 - PvP.FALLOFF * (n - 1))
end

return PvP
