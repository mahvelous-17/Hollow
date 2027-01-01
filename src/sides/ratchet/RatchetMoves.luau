--!strict
--[[
	Ratchet: the Wardens' geared blade. Five fangs on a motor-driven spine: slower than a kagune, and it hits harder.

	  Notch      over the shoulder and down
	  Backspin   the cut back up
	  Crank      flat across, the whole body behind it
	  Deadfall   overhead into the road

	  E  Drive     a thrust the motor pulls; the chain cuts three times
	  R  Brace     a short parry
	  X  Overwind  every tooth in one blow (M.overwind)
	  V  Redline   the drum stays full

	The rules of the last three are in Gears. The bodies are in RatchetPoses, what it looks like in
	CombatController.Ratchet. Pure data, shared by server and client.
]]
local Gears = require(script.Parent:WaitForChild("Gears"))
local MarrowLash = require(script.Parent:WaitForChild("MarrowLash"))

type Move = MarrowLash.Move

local M = {}

M.CHAIN = { "Notch", "Backspin", "Crank", "Deadfall" }

local function box(x: number, y: number, z: number)
	return { size = Vector3.new(x, y, z), offset = CFrame.new(0, 0.5, -z / 2) }
end

--- A move with what most of them share.
local function move(id: string, hitAt: number, cancelAt: number, endAt: number, more: { [string]: any }): Move
	local m: any = {
		id = id, hitAt = hitAt, cancelAt = cancelAt, endAt = endAt,
		damage = 0, stun = 0, knockback = 0, lift = 0, heavy = false,
		hitbox = box(1, 1, 1),
		hitstop = 0, shake = 0, step = 0, moveSpeed = 1,
		tendrils = {}, smears = {},
		sound = { swing = "swingHeavy", swingAt = math.max(hitAt - 0.06, 0), hit = "hit" },
	}
	for k, v in more do
		m[k] = v
	end
	return m
end

M.Moves = {
	FeastRatchet = MarrowLash.feast("FeastRatchet", {}),

	Notch = move("Notch", 0.23, 0.39, 0.58, {
		damage = 7, stun = 0.55, knockback = 10, hitbox = box(11, 8, 10.5),
		hitstop = 0.08, shake = 0.3, step = 2.6, moveSpeed = 0.9,
	}),
	Backspin = move("Backspin", 0.23, 0.39, 0.58, {
		damage = 7, stun = 0.55, knockback = 10, hitbox = box(12, 8, 10.5),
		hitstop = 0.08, shake = 0.3, step = 2.6, moveSpeed = 0.9,
	}),
	Crank = move("Crank", 0.28, 0.48, 0.67, {
		damage = 10, stun = 0.7, knockback = 11, level = 2, hitbox = box(14, 7, 10.5),
		hitstop = 0.11, shake = 0.45, step = 3, moveSpeed = 0.8,
	}),
	Deadfall = move("Deadfall", 0.46, 0.76, 0.99, {
		damage = 15, stun = 1.1, knockback = 36, lift = 32, heavy = true, level = 3, hitbox = box(8, 11, 11.5),
		hitstop = 0.16, shake = 0.8, step = 2.6, moveSpeed = 0.5,
		sound = { swing = "swingHeavy", swingAt = 0.36, hit = "slam" },
	}),

	-- it goes in once, and the chain does the rest
	Drive = move("Drive", 0.27, 0.62, 0.84, {
		damage = 6, stun = 0.6, knockback = 3, level = 2, cooldown = 6, hitbox = box(5, 7, 12),
		hits = {
			{ at = 0.38, damage = 3, stun = 0.5, knockback = 3, lift = 0 },
			{ at = 0.49, damage = 4, stun = 0.9, knockback = 24, lift = 6 },
		},
		hitstop = 0.05, shake = 0.3, step = 9, moveSpeed = 0.6, far = 19,
		sound = { swing = "skewer", swingAt = 0.2, hit = "pierce" },
	}),

	-- what touches the blade is thrown back; the answer is the Warden's own to choose (CombatService.Gear)
	Brace = move("Brace", Gears.BRACE_FROM, Gears.BRACE_TO + Gears.BRACE_OPEN, 0.98, {
		harmless = true, guard = { from = Gears.BRACE_FROM, to = Gears.BRACE_TO }, cooldown = 7, moveSpeed = 0.45,
	}),

	-- as it is with an empty drum: see M.overwind
	Overwind = move("Overwind", 0.46, 0.78, 1.02, {
		damage = Gears.DAMAGE, stun = 1, knockback = 30, lift = 16, heavy = true, level = 3,
		breaks = true, gear = true, cooldown = 9, far = 17, hitbox = box(11, 10, Gears.REACH),
		hitstop = 0.14, shake = 0.6, step = 4, moveSpeed = 0.4,
		sound = { swing = "swingHeavy", swingAt = 0.36, hit = "slam" },
	}),

	Redline = move("Redline", 0.4, 0.56, 0.85, {
		harmless = true, gear = true, armour = 0.56, level = 3, moveSpeed = 0.4,
	}),

	-- the air combo (jump held)
	Jackup = move("Jackup", 0.24, 0.46, 0.62, {
		damage = 7, stun = 1.1, pull = 6, launch = 8.5, level = 2, hitbox = box(10, 9, 10),
		hitstop = 0.07, shake = 0.4, step = 2.6, moveSpeed = 0.8,
	}),
	Piledrive = move("Piledrive", 0.25, 0.55, 0.76, {
		damage = 16, stun = 0.9, knockback = 12, slam = true, heavy = true, level = 3,
		hitbox = { size = Vector3.new(10, 14, 11), offset = CFrame.new(0, -1, -5.5) },
		hitstop = 0.14, shake = 0.75, step = 1.5, moveSpeed = 0.8,
		sound = { swing = "swingHeavy", swingAt = 0.16, hit = "slam" },
	}),
} :: { [string]: Move }

local wound: { [number]: Move } = {}
--- Overwind with this many teeth in it.
function M.overwind(teeth: number): Move
	local n = math.clamp(teeth, 0, Gears.MOST)
	local m = wound[n]
	if not m then
		m = table.clone(M.Moves.Overwind)
		local long = Gears.reach(n)
		m.damage = Gears.damage(n)
		m.hitbox = box(11, 10, long)
		m.far = long + 6
		m.shake = 0.4 + 0.07 * n
		m.knockback = 24 + 4 * n
		wound[n] = m
	end
	return m
end

return M
