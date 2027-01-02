--!strict
--[[
	Measures every weapon against the fairness rules in vault/Design/Combat balance.md. Pure maths on
	the move data: nothing is spawned and nothing is changed. Run it after changing any combat number:

	  print(require(game.ServerStorage.HollowCombatAudit).report())

	It reads ReplicatedStorage.Hollow.Combat as it is now, also in Edit mode (it works on a copy, so an
	edit is never hidden by an old `require`).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local A = {}

A.RULES = {
	LINK = 0.1, -- seconds of stun to spare between two hits of a string, so that lag does not drop a combo
	BLOCKED_FINISHER = 0.5, -- seconds the attacker is open when a finisher is blocked, so that it can be answered
	REACTION = 0.25, -- how long people take to see something and press
	ANSWER = 0.1, -- to spare when the slowest weapon answers a parry after that
	BREAKER = 0.45, -- a move that breaks a block takes at least this long to land
	STRING = { 20, 38 }, -- damage of a full M1 string on a player
	RATE = { 13, 21 }, -- and per second, from the press to the last hit
	OPENING = 50, -- the most one opening may cost a player of 100 health, without an ultimate
	OPENING_ULTIMATE = 62, -- and with one running
}

local FREE = 0.02 -- how fast a perfect player presses
local RUN = 21 -- studs/s between moves
local NEAR = 4.2 -- studs: Config.Movement.StrikeGap
local DEPTH = 9 -- moves in one combo, at most

local function load(): any
	local copy = Instance.new("Folder")
	for _, child in ReplicatedStorage:WaitForChild("Hollow"):GetChildren() do
		child:Clone().Parent = copy
	end
	local combat = copy:FindFirstChild("Combat") :: any
	local function get(name: string): any
		return (require :: any)(combat[name])
	end
	local data = {
		Kits = get("Kits"), Block = get("Block"), PvP = get("PvP"), Push = get("Push"), M = get("MarrowLash"),
		Courses = get("Courses"), Gears = get("Gears"), Wounds = get("Wounds"),
		Aristocrat = get("AristocratMoves"), Ratchet = get("RatchetMoves"),
	}
	copy:Destroy()
	return data
end

local function blows(move: any): { any }
	local out = { { at = move.hitAt, damage = move.damage, stun = move.stun, knockback = move.knockback } }
	for _, more in move.hits or {} do
		table.insert(out, more)
	end
	return out
end

local function total(move: any): number
	local sum = 0
	for _, blow in blows(move) do
		sum += blow.damage
	end
	return sum
end

--- The most damage one opening can do to a player, and the moves that do it.
function A.best(d: any, kit: any, ultimate: boolean): (number, string)
	local PvP, M = d.PvP, d.M
	local bestDamage, bestLine = 0, ""
	local aristocrat, ratchet, executioner = kit == d.Kits.Aristocrat, kit == d.Kits.Ratchet, kit == d.Kits.Executioner
	local banquet, redline = aristocrat and ultimate, ratchet and ultimate

	-- t: now, 0 = the press of the first move. from: the first hit. stunned: until when
	local function go(s: any)
		if s.damage > bestDamage then
			bestDamage, bestLine = s.damage, s.line
		end
		if s.depth >= DEPTH then
			return
		end
		local options: { { kind: string, id: string } } = {}
		if s.air > s.t then
			table.insert(options, { kind = "Drop", id = kit.Drop })
		else
			if s.t < s.lock then
				-- the M1 is locked after a finisher: wait for it, if the stun lasts
				if s.lock < s.stunned then
					table.insert(options, { kind = "Lash", id = kit.chain[1] })
				end
			else
				table.insert(options, { kind = "Lash", id = kit.chain[s.combo % 4 + 1] })
				if s.combo == 3 then
					table.insert(options, { kind = "Rise", id = kit.Rise })
				end
			end
		end
		for _, input in { "Skewer", "Third", "Fourth", "Guard" } do
			local id = kit[input]
			local move = id and d.Kits.find(id)
			if move and move.follow and s.pinned > s.t then
				table.insert(options, { kind = input, id = move.follow })
			elseif move and (not move.harmless or id == "Reopen") then
				table.insert(options, { kind = input, id = id })
			end
		end
		if ultimate and kit.Ultimate and s.meter then
			local move = d.Kits.find(kit.Ultimate)
			if not move.harmless then
				table.insert(options, { kind = "Ultimate", id = kit.Ultimate })
			end
		end
		for _, option in options do
			local id = option.id
			local move = d.Kits.find(id)
			if id == "Carve" then
				move = d.Aristocrat.carve(if s.fresh then d.Courses.MOST else 1)
			elseif id == "Overwind" then
				move = d.Ratchet.overwind(if s.fresh or redline then d.Gears.MOST else 1)
			elseif id == "Reopen" then
				if s.cuts == 0 then
					continue
				end
				move = table.clone(move)
				move.damage, move.stun = d.Wounds.reopenDamage(s.cuts), d.Wounds.REOPEN_STUN[math.min(s.cuts, 5)]
			end
			local start = math.max(s.t, s.ready[id] or 0, if option.kind == "Lash" then s.lock else 0)
			local reach = if move.burrow then 32 elseif move.pinned or id == "Reopen" then 60
				elseif move.rush then move.rush.reach else move.hitbox.size.Z + 1 + (if move.step > 0 then move.step + 2 else 0)
			if s.gap > reach then
				start += (s.gap - reach) / RUN
			end
			if s.depth > 0 then
				start += FREE
				if start + move.hitAt > s.stunned then
					continue -- they are free again before it lands
				end
			end
			local n = table.clone(s)
			n.ready = table.clone(s.ready)
			n.depth += 1
			n.line = if s.line == "" then id else s.line .. " > " .. id
			n.hits += 1
			local share = PvP.DAMAGE * PvP.falloff(n.hits)
			for _, blow in blows(move) do
				local at = start + blow.at
				if s.depth == 0 and n.from == nil then
					n.from = at
				elseif at > n.stunned then
					break
				end
				local left = n.from + PvP.MAX_STUN - at
				if left < 0.1 then
					n.over = true
					n.damage += blow.damage * share
					break
				end
				n.damage += blow.damage * share
				n.stunned = math.max(n.stunned, at + math.min(blow.stun, left))
				if banquet and s.last ~= id then
					-- the second cut of this blow
					n.damage += math.max(blow.damage * d.Courses.BANQUET_SHARE, 1) * share
					n.stunned = math.max(n.stunned, at + d.Courses.BANQUET_AFTER + math.min(d.Kits.find("SecondCut").stun, left))
				end
				local push = (blow.knockback or 0) * d.Push.time(move)
				n.gap = if move.pull then move.pull else math.max(math.min(n.gap, if move.step > 0 or move.rush then NEAR else n.gap) + push, NEAR)
			end
			n.last = id
			if n.over then
				if n.damage > bestDamage then
					bestDamage, bestLine = n.damage, n.line
				end
				continue
			end
			n.t = start + move.cancelAt
			local cooldown = d.Kits.cooldown(move)
			if id == "Overwind" and redline then
				cooldown = d.Gears.REDLINE_COOLDOWN
			end
			n.ready[id] = start + cooldown
			if id == "Carve" or id == "Overwind" then
				n.fresh = false
			end
			if option.kind == "Ultimate" then
				n.meter = false
			end
			if executioner then
				n.cuts = if id == "Reopen" or d.Wounds.SPENDS[id] then 0 else math.min(n.cuts + (d.Wounds.GIVES[id] or 0), d.Wounds.MOST)
			end
			n.pinned = if move.pins then start + move.hitAt + move.pins elseif move.pinned then 0 else n.pinned
			n.air = 0
			if option.kind == "Lash" then
				n.combo = s.combo % 4 + 1
				if n.combo == 4 then
					n.combo, n.lock = 0, start + move.endAt + M.COMBO_RESET
				end
			elseif option.kind == "Rise" then
				n.combo, n.lock, n.air = 0, start + move.endAt + M.COMBO_RESET, start + move.hitAt + M.AIR_TIME
			elseif option.kind == "Drop" then
				n.combo, n.lock = 0, start + move.endAt + M.COMBO_RESET
			elseif not move.keepsCombo then
				n.combo = 0
			end
			go(n)
		end
	end
	go({ t = 0, damage = 0, line = "", depth = 0, hits = 0, stunned = 0, combo = 0, lock = 0, air = 0, pinned = 0, cuts = 0, gap = NEAR, ready = {}, fresh = true, meter = true })
	return bestDamage, bestLine
end

--- The report, and the number of rules broken.
function A.report(change: ((any) -> ())?): (string, number)
	local d = load()
	if change then
		change(d)
	end
	local R, out, bad = A.RULES, {}, 0
	local function check(ok: boolean, text: string)
		if not ok then
			bad += 1
			table.insert(out, "   ! " .. text)
		end
	end
	local names = {}
	for name, kit in d.Kits do
		if type(kit) == "table" and kit.chain then
			table.insert(names, name)
		end
	end
	table.sort(names)
	for _, name in names do
		local kit = d.Kits[name]
		local damage, guard, spent, slack = 0, 0, 0, math.huge
		local lines = {}
		for i, id in kit.chain do
			local move = d.Kits.find(id)
			local all = blows(move)
			damage += total(move) * d.PvP.DAMAGE * d.PvP.falloff(i)
			guard += total(move) * (if move.heavy then d.Block.HEAVY_COST else 1)
			spent += if i == #kit.chain then all[#all].at else move.cancelAt
			local follow = d.Kits.find(kit.chain[i + 1] or "")
			if follow then
				local spare = all[#all].stun - (move.cancelAt - all[#all].at + follow.hitAt)
				slack = math.min(slack, spare)
				if spare < R.LINK then
					table.insert(lines, `{id} > {follow.id} leaves {math.round(spare * 1000)} ms`)
				end
			end
		end
		local function recovery(id: string): number
			local move = d.Kits.find(id)
			local all = blows(move)
			return move.cancelAt - all[#all].at
		end
		local last = kit.chain[#kit.chain]
		local open = math.max(recovery(last), d.Block.HEAVY_OPEN or 0) -- after a block
		local one, oneLine = A.best(d, kit, false)
		table.insert(out, ("%-12s first hit %.2f  string %.0f in %.2f s (%.1f/s)  guard %d/%d  spare stun %.2f  open after a blocked finisher %.2f  best opening %.0f: %s"):format(
			name, d.Kits.find(kit.chain[1]).hitAt, damage, spent, damage / spent, guard, d.Block.STRENGTH, slack, open, one, oneLine))
		for _, line in lines do
			check(false, line)
		end
		check(guard < d.Block.STRENGTH, "one blocked string breaks a full guard")
		check(open >= R.BLOCKED_FINISHER, last .. " is safe when blocked")
		check(damage >= R.STRING[1] and damage <= R.STRING[2], "string damage")
		check(damage / spent >= R.RATE[1] and damage / spent <= R.RATE[2], "damage per second")
		check(d.Block.PARRY_STUN - R.REACTION - d.Kits.find(kit.chain[1]).hitAt >= R.ANSWER, "too slow to answer a parry")
		check(one <= R.OPENING, "one opening costs too much")
		if kit.Ultimate then
			local more, moreLine = A.best(d, kit, true)
			table.insert(out, ("%-12s with its ultimate %.0f: %s"):format("", more, moreLine))
			check(more <= R.OPENING_ULTIMATE, "one opening costs too much with the ultimate")
		end
		for _, input in d.Kits.ABILITIES do
			local move = kit[input] and d.Kits.find(kit[input])
			if move and move.breaks then
				check(move.hitAt >= R.BREAKER, move.id .. " breaks a block too soon")
			end
		end
	end
	table.insert(out, if bad == 0 then "All rules hold." else `{bad} rules broken.`)
	return table.concat(out, "\n"), bad
end

return A
