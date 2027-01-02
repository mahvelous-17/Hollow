--!strict
--[[
	The server's side of Aristocrat's five courses (rules and numbers: shared Combat/Courses).
	What is on the table, and the banquet, are attributes of the character, so everyone sees them without a
	remote of their own. Second cuts go through CombatService's `resolve` with `aimed`, so parries, dodges, blocks,
	combo limits and downed players work as for any hit.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Hollow"):WaitForChild("Combat")
local AristocratMoves = require(Shared:WaitForChild("AristocratMoves"))
local Courses = require(Shared:WaitForChild("Courses"))
local Deps = require(Shared:WaitForChild("Deps"))
local Kits = require(Shared:WaitForChild("Kits"))
local MarrowLash = require(Shared:WaitForChild("MarrowLash"))
local SkillTrees = require(Shared:WaitForChild("SkillTrees"))

-- strings: how many M1 strings he has begun. hit, token: the last attack that landed
type Diner = { on: Courses.Table, strings: number, hit: string?, token: number }

local Course = {}
local api: any
local diners: { [Model]: Diner } = setmetatable({}, { __mode = "k" }) :: any

local function of(model: Model): Diner
	local d = diners[model]
	if not d then
		d = { on = Courses.new(), strings = 0, hit = nil, token = -1 }
		diners[model] = d
	end
	return d
end

local function serve(model: Model, d: Diner, moveId: string, stringId: number, now: number)
	Courses.serve(d.on, moveId, stringId, now)
	d.on.over += SkillTrees.trait(model, "plateTime")
end

local function show(model: Model, d: Diner)
	model:SetAttribute("CoursesUntil", d.on.over)
	model:SetAttribute("Courses", table.concat(d.on.order, ","))
end

--- A new M1 string begins.
function Course.string(model: Model)
	if Kits.of(model) == Kits.Aristocrat then
		of(model).strings += 1
	end
end

--- Whether the swing under way can still be dropped.
function Course.mayDrop(swing: string?, landsAt: number, now: number): boolean
	return swing ~= nil and Courses.DROPS[swing] == true and now < landsAt
end

function Course.variant(attacker: Model, move: MarrowLash.Move): MarrowLash.Move
	return if move.id == "Carve" then AristocratMoves.carve(Courses.plates(of(attacker).on, Deps.now())) else move
end

--- Palate caught something, and the answer is on its way.
function Course.caught(model: Model)
	local now = Deps.now()
	local d = of(model)
	serve(model, d, "Riposte", -api.state(model).moveToken, now)
	show(model, d)
	model:SetAttribute("IFrameUntil", now + Courses.PALATE_SAFE)
end

--- A hit landed. A block or armour sends the plate back.
function Course.struck(attacker: Model, player: Player?, victim: Model, moveId: string, damage: number, shielded: boolean, token: number, aim: Vector3)
	if shielded or moveId == "SecondCut" or Kits.of(attacker) ~= Kits.Aristocrat then
		return
	end
	local now = Deps.now()
	local d = of(attacker)
	local kind = Courses.KIND[moveId]
	if kind and moveId ~= "Riposte" then
		-- an M1 string, with either of its ends, counts once; anything else each time it is used
		serve(attacker, d, moveId, if kind == "Thrust" then -token else d.strings, now)
		show(attacker, d)
	end
	local other = d.hit ~= moveId or d.token == token -- the same swing may meet several bodies
	d.hit, d.token = moveId, token
	if other and Courses.banquet(attacker, now) > 0 then
		task.delay(Courses.BANQUET_AFTER, function()
			if api.alive(attacker) and api.alive(victim) then
				local second = AristocratMoves.Moves.SecondCut
				local blow = { damage = math.max(damage * Courses.BANQUET_SHARE, 1), stun = second.stun, knockback = 0, lift = 0 }
				api.resolve(attacker, player, second, blow, aim, token, nil, { [victim] = Vector3.zero })
			end
		end)
	end
end

--- Carve or Grand Banquet starts. `live`: nothing has stopped it. `comp`: how long ago its player saw it start.
function Course.begin(attacker: Model, move: MarrowLash.Move, live: () -> boolean, comp: number)
	task.delay(math.max(move.hitAt - comp, 0.03), function()
		if not live() or not api.alive(attacker) then
			return
		end
		if move.id == "Carve" then
			local d = of(attacker)
			local first = d.on.order[1]
			if Courses.spend(d.on, Deps.now()) >= 3 and SkillTrees.trait(attacker, "plateKeep") > 0 then
				d.on.order, d.on.over = { first }, Deps.now() + Courses.TIME
			end
			show(attacker, d)
		elseif move.id == "GrandBanquet" then
			of(attacker).hit = nil
			attacker:SetAttribute("BanquetUntil", Deps.now() + Courses.BANQUET_TIME + SkillTrees.trait(attacker, "ultTime"))
		end
	end)
end

function Course.init(theApi: any)
	api = theApi
end

return Course
