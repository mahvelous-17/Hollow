--!strict
--[[
	The skill trees: one for each kagune and for Ratchet. Every rule and number, shared by server and client.

	A tree has three branches. A branch starts with one skill, then splits into two paths: take one and the
	other closes. At the end of either path waits the branch's last skill, and a weapon can only hold one
	of those three. Points come from levels (one each) and can be spent on any weapon.

	  ids in a branch a, b or c:  a1 the start, a2 > a3 the left path, a4 > a5 the right path, a6 the last

	Player attributes, written by ProgressService only:
	  Level, Xp        number  Xp counts from the start of this level
	  Skill_<Form>     string  what they own of that weapon: "a1,a2,b1"

	An effect is { kind, move, amount } or { trait, amount }. A move is an input (M1 = the three light hits,
	Finish, Rise, Drop, E, R, Z, X, V), the id of a move, or All. The words on the screen are made from
	the effects (S.describe), so they always say what the skill does. No effect may change when a move
	hits or ends: the poses depend on it.

	After changing a number: print(require(game.ServerStorage.HollowCombatAudit).trees())
	Design note: vault/Design/Skill trees.md
]]
local Players = game:GetService("Players")
local Kits = require(script.Parent:WaitForChild("Kits"))
local Sides = require(script.Parent.Parent:WaitForChild("Sides"))

local S = {}

S.MAX_LEVEL = 50
S.COST = { 1, 1, 2, 1, 2, 3 } -- by the number in the id
S.LEVEL = { 1, 2, 4, 2, 4, 8 } -- and the level it asks for
local AFTER: { { number } } = { {}, { 1 }, { 2 }, { 1 }, { 4 }, { 3, 5 } } -- one of these has to be owned
local CLOSES: { { number } } = { {}, { 4, 5 }, { 4, 5 }, { 2, 3 }, { 2, 3 }, {} } -- none of these may be

S.LOW = 0.35 -- share of health under which `execute` and `grit` work
S.FRESH = 0.9 -- and over which `fresh` does
S.SWIFT_TIME = 2.5
S.BURN_TIME = 3

type Effect = { any }
export type Node = { id: string, n: number, branch: number, name: string, fx: { Effect }, cost: number, level: number }
export type Branch = { name: string, text: string, nodes: { Node } }
type Mods = { dmg: number, stun: number, cd: number, reach: number, wide: number, push: number, pins: number, armour: boolean, burn: number, steal: number }
export type Stats = { moves: { [string]: Mods }, traits: { [string]: number } }

-- name, one line, then the six skills in the order of their ids
local DATA: { [string]: { any } } = {
	Marrow = {
		{ "Tether", "Skewer, and what you do with a catch.",
			{ "Barbed Tip", { "dmg", "E", 0.1 } },
			{ "Long Bones", { "reach", "E", 0.15 } },
			{ "Impaler", { "pierce", 1 } },
			{ "Quick Coil", { "cd", "E", 0.12 } },
			{ "Rebound", { "reset", 1 } },
			{ "Marrow Drain", { "steal", "E", 0.5 }, { "stun", "E", 0.1 } } },
		{ "Flail", "Four arms, and more weight behind each.",
			{ "Dense Bone", { "dmg", "M1", 0.05 } },
			{ "Wide Sweep", { "wide", "M1", 0.15 } },
			{ "Bone Breaker", { "guard", 0.2 } },
			{ "Loose Joints", { "swift", 0.12 } },
			{ "Momentum", { "finishHaste", 1 } },
			{ "Shatterpoint", { "execute", 0.15 } } },
		{ "Hide", "Stay standing longer than they do.",
			{ "Ribcage", { "keep", 0.12 } },
			{ "Counterweight", { "parryHaste", 1.5 } },
			{ "Knit Bone", { "parryHeal", 8 } },
			{ "Hard to Hold", { "breakout", 0.25 } },
			{ "Second Wind", { "wind", 15 } },
			{ "Unbroken", { "armour", "Finish" } } },
	},
	Myriad = {
		{ "Thorns", "Needles that stay where you put them.",
			{ "Keen Growth", { "dmg", "Splinter", 0.25 } },
			{ "Deep Roots", { "pins", "Splinter", 2 } },
			{ "Glass Storm", { "dmg", "Shatter", 0.2 } },
			{ "New Shoots", { "cd", "Splinter", 0.15 } },
			{ "Slow Poison", { "burn", "Splinter", 5 } },
			{ "Forest of Glass", { "meter", 0.25 }, { "steal", "V", 0.3 } } },
		{ "Shell", "Let them hit you, and be sorry.",
			{ "Thicker Plate", { "keep", 0.12 } },
			{ "Quick to Close", { "cd", "R", 0.15 } },
			{ "Bristling", { "dmg", "Bristle", 0.25 }, { "reach", "Bristle", 0.15 } },
			{ "Patience", { "parryHaste", 1.5 } },
			{ "Mending Crystal", { "parryHeal", 5 }, { "steal", "Bristle", 0.5 } },
			{ "Living Armour", { "armour", "Finish" }, { "grit", 0.1 } } },
		{ "Undergrowth", "The road belongs to your tails.",
			{ "Long Tails", { "reach", "M1", 0.06 } },
			{ "Deep Dig", { "reach", "E", 0.2 } },
			{ "Cave In", { "reset", 1 } },
			{ "Fault Line", { "reach", "X", 0.2 }, { "wide", "X", 0.2 } },
			{ "Aftershock", { "cd", "X", 0.15 } },
			{ "Bedrock", { "guard", 0.15 }, { "execute", 0.12 } } },
	},
	Lantern = {
		{ "Flight", "Above them, then on them.",
			{ "Light Wings", { "flight", 0.25 } },
			{ "Long Dive", { "reach", "E", 0.15 } },
			{ "Moth to Flame", { "reset", 1 } },
			{ "Quick Wings", { "cd", "E", 0.15 } },
			{ "Slipstream", { "swift", 0.15 } },
			{ "Burning Dive", { "burn", "E", 3 }, { "wide", "E", 0.2 } } },
		{ "Fire", "Hotter scales, sharper wings.",
			{ "Hot Scales", { "dmg", "Scalestorm", 0.1 } },
			{ "Ash Storm", { "reach", "Scalestorm", 0.15 } },
			{ "Wildfire", { "wide", "Scalestorm", 0.3 } },
			{ "Wing Blades", { "wide", "M1", 0.12 } },
			{ "White Heat", { "dmg", "Finish", 0.12 } },
			{ "Candle's End", { "execute", 0.15 } } },
		{ "Dust", "Hard to catch, harder to put out.",
			{ "Soft Dust", { "keep", 0.1 } },
			{ "Powder Wings", { "breakout", 0.25 } },
			{ "Feed the Flame", { "steal", "Finish", 0.4 } },
			{ "Blinding Scales", { "parryHaste", 1.5 } },
			{ "Updraught", { "wind", 15 } },
			{ "Undying Ember", { "parryHeal", 6 }, { "winHeal", 25 } } },
	},
	Executioner = {
		{ "Open Wounds", "More from every cut you leave.",
			{ "Ragged Edge", { "cutTime", 3 } },
			{ "Twin Sting", { "extraCut", 1 } },
			{ "Salt", { "dmg", "Reopen", 0.2 } },
			{ "Quick Tear", { "cd", "Z", 0.15 } },
			{ "Blood Price", { "steal", "Reopen", 0.5 } },
			{ "Long Sentence", { "ultTime", 2 }, { "meter", 0.15 } } },
		{ "The Sting", "One tail, and nowhere out of its reach.",
			{ "Extra Segment", { "reach", "M1", 0.06 } },
			{ "Long Sting", { "reach", "E", 0.15 } },
			{ "Venom", { "burn", "E", 4 } },
			{ "Fast Coil", { "cd", "E", 0.15 } },
			{ "Headsman", { "dmg", "Finish", 0.12 } },
			{ "Clean Cut", { "execute", 0.15 } } },
		{ "Shed Skin", "Slip away, hook back in.",
			{ "Loose Plates", { "cd", "R", 0.1 } },
			{ "New Skin", { "rawTime", 6 } },
			{ "Barbed Shell", { "dmg", "Shell", 0.5 }, { "stun", "Shell", 0.1 } },
			{ "Hookline", { "cd", "X", 0.15 } },
			{ "Reel In", { "dmg", "Gallows", 0.35 }, { "steal", "Gallows", 0.5 } },
			{ "Hard Plates", { "keep", 0.15 }, { "breakout", 0.3 } } },
	},
	Bellwether = {
		{ "The Ram", "Stampede, and never stopping.",
			{ "Run Up", { "reach", "E", 0.12 } },
			{ "Thick Skull", { "armour", "E" } },
			{ "Trample", { "push", "E", 0.25 }, { "cd", "E", 0.08 } },
			{ "Fresh Legs", { "cd", "E", 0.12 } },
			{ "Follow Through", { "finishHaste", 1.5 } },
			{ "Avalanche", { "guard", 0.12 }, { "swift", 0.15 } } },
		{ "The Serpent", "Your tail is always hungry.",
			{ "Long Neck", { "reach", "R", 0.1 } },
			{ "Big Bite", { "steal", "R", 1 } },
			{ "Second Helping", { "cd", "R", 0.15 } },
			{ "Wide Jaw", { "wide", "R", 0.4 } },
			{ "Snake Venom", { "burn", "R", 2 } },
			{ "Endless Appetite", { "steal", "All", 0.1 } } },
		{ "Iron", "Take it, and hit back.",
			{ "Broad Horns", { "keep", 0.12 } },
			{ "Iron Hooks", { "armour", "M1" } },
			{ "Iron Crown", { "armour", "Finish" } },
			{ "Short Temper", { "parryHaste", 2 } },
			{ "Warm Blood", { "parryHeal", 10 } },
			{ "Last One Standing", { "grit", 0.15 } } },
	},
	Stormline = {
		{ "Charge", "A fuller bar, and longer marks.",
			{ "Static", { "charge", 0.15 } },
			{ "Lasting Charge", { "chargeTime", 3 } },
			{ "Short Circuit", { "short", 1 } },
			{ "Smooth Crossing", { "flipKeep", 0.2 } },
			{ "Overflow", { "swift", 0.12 } },
			{ "Live Wire", { "ultTime", 2 }, { "meter", 0.15 } } },
		{ "Field", "Polarity throws harder.",
			{ "Strong Field", { "dmg", "Repel", 0.25 }, { "dmg", "Attract", 0.25 } },
			{ "Hard Landing", { "dmg", "Slam", 0.25 } },
			{ "Grounded", { "stun", "Slam", 0.15 } },
			{ "Fast Switch", { "cd", "X", 0.12 } },
			{ "Draw Power", { "steal", "Slam", 0.5 } },
			{ "Breakdown", { "guard", 0.2 }, { "execute", 0.1 } } },
		{ "Blades", "Faster feet, longer edges.",
			{ "Long Edge", { "wide", "M1", 0.1 } },
			{ "Overcharge", { "reach", "E", 0.12 } },
			{ "Spark Gap", { "cd", "E", 0.15 } },
			{ "Wide Storm", { "reach", "R", 0.15 } },
			{ "Rolling Thunder", { "cd", "R", 0.15 } },
			{ "High Voltage", { "dmg", "M1", 0.1 } } },
	},
	Aristocrat = {
		{ "The Table", "Five plates, and what they buy.",
			{ "Slow Dinner", { "plateTime", 3 } },
			{ "Long Knife", { "reach", "X", 0.12 } },
			{ "Leftovers", { "plateKeep", 1 } },
			{ "Next Course", { "cd", "X", 0.15 } },
			{ "Rare", { "steal", "X", 0.4 } },
			{ "Long Banquet", { "ultTime", 2 }, { "meter", 0.15 } } },
		{ "The Duel", "Parry, answer, be somewhere else.",
			{ "Good Footwork", { "reach", "E", 0.1 } },
			{ "Refined Palate", { "cd", "R", 0.12 } },
			{ "Good Manners", { "parryHeal", 8 } },
			{ "Empty Hand", { "cd", "Z", 0.2 } },
			{ "Light Feet", { "swift", 0.12 } },
			{ "Last Word", { "dmg", "Riposte", 0.3 }, { "parryHaste", 1.5 } } },
		{ "The Blade", "A longer, harder sword.",
			{ "Grown Edge", { "reach", "M1", 0.06 } },
			{ "Heavy Hilt", { "guard", 0.2 } },
			{ "Full Swing", { "wide", "Finish", 0.25 } },
			{ "Quick Wrist", { "cd", "E", 0.15 } },
			{ "Red Thread", { "steal", "E", 0.3 } },
			{ "Final Course", { "execute", 0.15 } } },
	},
	Omen = {
		{ "Shroud", "Visitation, more often and for longer.",
			{ "Torn Hem", { "reach", "E", 0.1 } },
			{ "Early Visit", { "cd", "E", 0.15 } },
			{ "Closed Casket", { "stun", "E", 0.1 }, { "wide", "E", 0.15 } },
			{ "Borrowed Breath", { "steal", "E", 0.6 } },
			{ "Withering", { "burn", "E", 4 } },
			{ "Return Visit", { "reset", 1 } } },
		{ "Scythe", "The wing as a blade.",
			{ "Long Feathers", { "wide", "M1", 0.1 } },
			{ "Whetted", { "dmg", "M1", 0.05 } },
			{ "Reaper's Arm", { "reach", "M1", 0.1 } },
			{ "Dead Weight", { "guard", 0.2 } },
			{ "Tolling", { "finishHaste", 1.5 } },
			{ "Last Breath", { "execute", 0.18 } } },
		{ "Grave", "It is dying. It is in no hurry.",
			{ "Folded Wing", { "keep", 0.1 } },
			{ "Cold Blood", { "grit", 0.08 } },
			{ "Carrion", { "winHeal", 25 } },
			{ "Restless", { "breakout", 0.25 } },
			{ "Ghost Walk", { "swift", 0.15 } },
			{ "Not Yet", { "grit", 0.1 }, { "parryHeal", 6 } } },
	},
	Ratchet = {
		{ "The Drum", "Wind it faster, hold it longer.",
			{ "Oiled Pawl", { "gearTime", 4 } },
			{ "Driven Gear", { "driveTooth", 1 } },
			{ "Held Spring", { "toothKeep", 1 } },
			{ "Kickback", { "braceTooth", 1 } },
			{ "Flywheel", { "parryHaste", 1.5 } },
			{ "Over the Line", { "ultTime", 2 }, { "meter", 0.15 } } },
		{ "The Edge", "Five fangs, kept sharp.",
			{ "High Torque", { "reach", "E", 0.12 } },
			{ "Short Chain", { "cd", "E", 0.12 } },
			{ "Ragged Chain", { "burn", "E", 2 } },
			{ "Long Fangs", { "reach", "X", 0.1 } },
			{ "Quick Release", { "cd", "X", 0.12 } },
			{ "Verdict", { "execute", 0.15 } } },
		{ "The Oath", "Stand between them and the street.",
			{ "Firm Stance", { "keep", 0.12 } },
			{ "Hard to Move", { "breakout", 0.25 } },
			{ "Duty", { "grit", 0.12 } },
			{ "Heavy Steel", { "guard", 0.12 } },
			{ "Drilled", { "wind", 15 } },
			{ "Hold the Line", { "parryHeal", 8 }, { "armour", "M1" } } },
	},
}

-- ------------------------------------------------------------------ words
local INPUTS: { [string]: string } = { Rise = "Rise", Drop = "Drop", E = "Skewer", R = "Guard", Z = "Third", X = "Fourth", V = "Ultimate" }
local SAID: { [string]: string } = {
	M1 = "Light hits", Finish = "The last hit of a combo", All = "Every hit", TenThousandThorns = "Ten Thousand Thorns",
	DeathSentence = "Death Sentence", GrandBanquet = "Grand Banquet", Elegance = "Piercing Elegance",
	Repel = "Bodies you throw", Attract = "Bodies you drag in", Slam = "Slamming someone into a wall", Shell = "Your shell",
}

--- The ids of the moves an effect is about.
function S.movesOf(form: string, target: string): { string }
	local kit = (Kits :: any)[form]
	if target == "M1" then
		return { kit.chain[1], kit.chain[2], kit.chain[3] }
	elseif target == "Finish" then
		return { kit.chain[4] }
	elseif INPUTS[target] then
		return { kit[INPUTS[target]] }
	end
	return { target }
end

local function said(form: string, target: string): string
	return SAID[target] or SAID[S.movesOf(form, target)[1]] or S.movesOf(form, target)[1]
end
local function share(v: number): string
	return `{math.round(v * 100)}%`
end
local function ult(form: string): string
	return said(form, "V")
end

local MOVE_WORDS: { [string]: (string, number) -> string } = {
	dmg = function(m, v) return `{m}: {share(v)} more damage.` end,
	stun = function(m, v) return `{m}: stuns {v} s longer.` end,
	cd = function(m, v) return `{m}: ready {share(v)} sooner.` end,
	reach = function(m, v) return `{m}: {share(v)} more reach.` end,
	wide = function(m, v) return `{m}: {share(v)} wider.` end,
	push = function(m, v) return `{m}: throws them {share(v)} further.` end,
	pins = function(m, v) return `{m}: the needles stay {v} s longer.` end,
	armour = function(m) return `{m}: light hits do not stop you before it lands.` end,
	burn = function(m, v) return `{m}: {v} more damage over {S.BURN_TIME} s. It cannot finish anyone.` end,
	steal = function(m, v) return `{m}: heals you for {share(v)} of the damage.` end,
}
local TRAIT_WORDS: { [string]: (number, string) -> string } = {
	pierce = function(_, f) return `{said(f, "E")} catches everyone in its line, not only the first.` end,
	reset = function(_, f) return `Landing {said(f, "Drop")} makes {said(f, "E")} ready at once.` end,
	guard = function(v) return `Your hits wear a block down {share(v)} faster.` end,
	keep = function(v) return `Blocked hits cost you {share(v)} less guard.` end,
	swift = function(v) return `After an ability lands you move {share(v)} faster for {S.SWIFT_TIME} s.` end,
	finishHaste = function(v) return `The last hit of a combo takes {v} s off every cooldown.` end,
	parryHaste = function(v) return `A parry takes {v} s off every cooldown.` end,
	parryHeal = function(v) return `A parry heals you for {v}.` end,
	winHeal = function(v) return `Putting someone down heals you for {v}.` end,
	execute = function(v) return `{share(v)} more damage to anyone under {share(S.LOW)} health.` end,
	fresh = function(v) return `{share(v)} more damage to anyone over {share(S.FRESH)} health.` end,
	grit = function(v) return `Under {share(S.LOW)} health you take {share(v)} less damage.` end,
	breakout = function(v) return `Your breakout fills {share(v)} faster.` end,
	wind = function(v) return `The last hit of a combo gives back {v} stamina.` end,
	meter = function(v, f) return `{ult(f)} charges {share(v)} faster.` end,
	ultTime = function(v, f) return `{ult(f)} lasts {v} s longer.` end,
	flight = function(v) return `Flying costs {share(v)} less stamina.` end,
	cutTime = function(v) return `Cuts stay open {v} s longer.` end,
	extraCut = function(v) return `Puncture leaves {v} more cut.` end,
	rawTime = function(v) return `Each Molt grows back {v} s sooner.` end,
	charge = function(v) return `Hits fill the bar {share(v)} faster.` end,
	chargeTime = function(v) return `Targets stay charged {v} s longer.` end,
	short = function(v) return `Shorting the other charge does {v} more damage.` end,
	flipKeep = function() return "Invert no longer costs any of the bar." end,
	plateTime = function(v) return `Plates stay on the table {v} s longer.` end,
	plateKeep = function() return "Carve leaves you one plate when it spends three or more." end,
	gearTime = function(v) return `Teeth slip {v} s later.` end,
	driveTooth = function(v) return `Drive winds {v} tooth when it lands.` end,
	braceTooth = function(v) return `A caught parry winds {v} more tooth.` end,
	toothKeep = function(v) return `Overwind leaves {v} tooth wound.` end,
}

--- What a skill does, a sentence for each effect.
function S.describe(form: string, node: Node): string
	local out = {}
	for _, fx in node.fx do
		local move = MOVE_WORDS[fx[1]]
		table.insert(out, if move then move(said(form, fx[2]), fx[3] or 0) else TRAIT_WORDS[fx[1]](fx[2], form))
	end
	return table.concat(out, "\n")
end

-- ------------------------------------------------------------------ the trees
S.TREES = {} :: { [string]: { Branch } }
local byId: { [string]: { [string]: Node } } = {}
for form, branches in DATA do
	local tree: { Branch } = {}
	byId[form] = {}
	for b, raw in branches do
		local branch: Branch = { name = raw[1], text = raw[2], nodes = {} }
		for n = 1, 6 do
			local r = raw[n + 2]
			local id = string.char(96 + b) .. n
			local node: Node = { id = id, n = n, branch = b, name = r[1], fx = { table.unpack(r, 2) } :: any, cost = S.COST[n], level = S.LEVEL[n] }
			branch.nodes[n], byId[form][id] = node, node
		end
		tree[b] = branch
	end
	S.TREES[form] = tree
end

export type Owned = { [string]: boolean }

function S.find(form: string, id: string): Node?
	return byId[form] and byId[form][id]
end

function S.attribute(form: string): string
	return "Skill_" .. form
end

function S.parse(form: string, text: any): Owned
	local owned: Owned = {}
	if type(text) == "string" then
		for _, id in text:split(",") do
			if S.find(form, id) then
				owned[id] = true
			end
		end
	end
	return owned
end

function S.write(owned: Owned): string
	local ids = {}
	for id in owned do
		table.insert(ids, id)
	end
	table.sort(ids)
	return table.concat(ids, ",")
end

function S.owned(player: Player, form: string): Owned
	return S.parse(form, player:GetAttribute(S.attribute(form)))
end

function S.spent(form: string, owned: Owned): number
	local sum = 0
	for id in owned do
		local node = S.find(form, id)
		sum += if node then node.cost else 0
	end
	return sum
end

--- Whether the side a player is on uses this weapon.
function S.ours(player: Player, form: string): boolean
	return S.TREES[form] ~= nil and (form == Sides.WEAPON) == (Sides.of(player) == "Warden")
end

--- The points a player has left. Each side has its own: what a ghoul spent on kagune does not weigh on
--- the Warden they become.
function S.points(player: Player): number
	local level = player:GetAttribute("Level")
	local left = if type(level) == "number" then level else 0
	for form in S.TREES do
		if S.ours(player, form) then
			left -= S.spent(form, S.owned(player, form))
		end
	end
	return left
end

local function sibling(node: Node, n: number): string
	return node.id:sub(1, 1) .. n
end

--- Whether `id` fits what is owned, whatever it costs. Otherwise why not, in words for the player.
--- `shut`: it stays closed unless the tree is reset.
function S.fits(form: string, owned: Owned, id: string): (boolean, string?, boolean?)
	local node = S.find(form, id)
	if not node then
		return false, "There is no such skill.", true
	end
	for _, n in CLOSES[node.n] do
		if owned[sibling(node, n)] then
			return false, "You took the other path.", true
		end
	end
	if node.n == 6 then
		for _, b in { "a", "b", "c" } do
			if owned[b .. "6"] and b .. "6" ~= id then
				return false, `You chose {(S.find(form, b .. "6") :: Node).name}. One last skill for each weapon.`, true
			end
		end
	end
	local after = AFTER[node.n]
	if #after == 0 then
		return true
	end
	for _, n in after do
		if owned[sibling(node, n)] then
			return true
		end
	end
	return false, if #after == 2 then "Finish one of the two paths first." else `Take {(S.find(form, sibling(node, after[1])) :: Node).name} first.`, false
end

--- Whether a player with this level and these points may take it now.
function S.mayTake(form: string, owned: Owned, id: string, level: number, points: number): (boolean, string?, boolean?)
	if owned[id] then
		return false, "You have this one.", false
	end
	local ok, why, shut = S.fits(form, owned, id)
	if not ok then
		return false, why, shut
	end
	local node = S.find(form, id) :: Node
	if level < node.level then
		return false, `Needs level {node.level}.`, false
	elseif points < node.cost then
		return false, if node.cost == 1 then "Needs 1 skill point." else `Needs {node.cost} skill points.`, false
	end
	return true
end

--- What of a saved list is still allowed, for when the trees change between two visits.
function S.mend(form: string, owned: Owned): Owned
	local good: Owned = {}
	for _, b in { "a", "b", "c" } do
		for n = 1, 6 do
			if owned[b .. n] and S.fits(form, good, b .. n) then
				good[b .. n] = true
			end
		end
	end
	return good
end

-- ------------------------------------------------------------------ levels
--- Experience from `level` to the next.
function S.need(level: number): number
	return 100 + 40 * (level - 1)
end

-- ------------------------------------------------------------------ what it does in a fight
local NONE: Stats = { moves = {}, traits = {} }

local function blank(): Mods
	return { dmg = 0, stun = 0, cd = 0, reach = 0, wide = 0, push = 0, pins = 0, armour = false, burn = 0, steal = 0 }
end

function S.stats(form: string, owned: Owned): Stats
	if next(owned) == nil then
		return NONE
	end
	local stats: Stats = { moves = {}, traits = {} }
	for id in owned do
		local node = S.find(form, id)
		for _, fx in if node then node.fx else {} do
			if MOVE_WORDS[fx[1]] then
				for _, moveId in S.movesOf(form, fx[2]) do
					local m: any = stats.moves[moveId] or blank()
					stats.moves[moveId] = m
					m[fx[1]] = if fx[1] == "armour" then true else m[fx[1]] + fx[3]
				end
			else
				stats.traits[fx[1]] = (stats.traits[fx[1]] or 0) + fx[2]
			end
		end
	end
	return stats
end

local made: { [string]: Stats } = {}
--- The sum of what the owner of this character has taken for the weapon they hold. NPCs have none.
function S.of(model: Model): Stats
	local player = Players:GetPlayerFromCharacter(model)
	if not player then
		return NONE
	end
	local form = model:GetAttribute("KaguneForm") or player:GetAttribute("KaguneForm") or "Marrow"
	local text = player:GetAttribute("Skill_" .. tostring(form))
	if type(text) ~= "string" or text == "" then
		return NONE
	end
	local key = `{form}:{text}`
	local stats = made[key]
	if not stats then
		stats = S.stats(form :: string, S.parse(form :: string, text))
		made[key] = stats
	end
	return stats
end

--- A trait of the weapon they hold, 0 without it.
function S.trait(model: Model, name: string): number
	return S.of(model).traits[name] or 0
end

local function grown(box: any, reach: number, wide: number): any
	local size, offset = box.size, box.offset
	if math.abs(offset.Z) < 0.01 then
		-- all round: both ways
		return { offset = offset, size = Vector3.new(size.X * (1 + math.max(reach, wide)), size.Y, size.Z * (1 + reach)) }
	end
	return { offset = offset * CFrame.new(0, 0, -size.Z * reach / 2), size = Vector3.new(size.X * (1 + wide), size.Y, size.Z * (1 + reach)) }
end

local tuned: { [any]: { [Stats]: any } } = setmetatable({}, { __mode = "k" }) :: any

--- `move` with what these stats add to it. The same table back when that is nothing.
function S.tuneWith(stats: Stats, move: any): any
	local m = stats.moves[move.id]
	if not m then
		return move
	end
	local known = tuned[move]
	if known and known[stats] then
		return known[stats]
	end
	local new = table.clone(move)
	new.damage, new.knockback = move.damage * (1 + m.dmg), move.knockback * (1 + m.push)
	new.stun = if move.stun > 0 then move.stun + m.stun else move.stun
	if move.hits then
		new.hits = {}
		for i, hit in move.hits do
			local h = table.clone(hit)
			h.damage, h.knockback = hit.damage * (1 + m.dmg), hit.knockback * (1 + m.push)
			h.stun = if i == #move.hits then hit.stun + m.stun else hit.stun
			new.hits[i] = h
		end
	end
	if m.reach > 0 or m.wide > 0 then
		if move.rush then
			new.rush = table.clone(move.rush)
			new.rush.reach = move.rush.reach * (1 + m.reach)
			new.hitbox = grown(move.hitbox, 0, m.wide)
		else
			new.hitbox = grown(move.hitbox, if move.burrow then 0 else m.reach, m.wide)
		end
		if move.far then
			new.far = move.far * (1 + m.reach)
		end
		if move.burrow then
			new.burrow = table.clone(move.burrow)
			new.burrow.reach = move.burrow.reach * (1 + m.reach)
			new.burrow.seek = grown(move.burrow.seek, m.reach, 0)
		end
	end
	if move.pins then
		new.pins = move.pins + m.pins
	end
	if m.armour then
		new.armour = math.max(move.armour or 0, move.hitAt + 0.03)
	end
	if not known then
		known = {}
		tuned[move] = known
	end
	known[stats] = new
	return new
end

function S.tune(model: Model, move: any): any
	return S.tuneWith(S.of(model), move)
end

--- The cooldown of a move for its owner.
function S.cooldownWith(stats: Stats, move: any): number
	local m = stats.moves[move.id]
	return Kits.cooldown(move) * (1 - (if m then m.cd else 0))
end

function S.cooldown(model: Model?, move: any): number
	return S.cooldownWith(if model then S.of(model) else NONE, move)
end

--- What a move adds besides the move itself: "burn" or "steal".
function S.extra(stats: Stats, moveId: string, kind: string): number
	local m: any, all: any = stats.moves[moveId], stats.moves.All
	return (if m then m[kind] else 0) + (if all then all[kind] else 0)
end

--- Every build that cannot take another skill: two paths in each branch, one of three last skills.
function S.fullBuilds(form: string): { Owned }
	local out = {}
	for mask = 0, 7 do
		for last = 1, 3 do
			local owned: Owned = {}
			for b = 1, 3 do
				local c = string.char(96 + b)
				local right = bit32.btest(mask, bit32.lshift(1, b - 1))
				owned[c .. "1"] = true
				owned[c .. (if right then "4" else "2")] = true
				owned[c .. (if right then "5" else "3")] = true
			end
			owned[string.char(96 + last) .. "6"] = true
			table.insert(out, owned)
		end
	end
	return out
end

return S
