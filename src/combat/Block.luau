--!strict
--[[
	The block (hold F), the same for every kagune form: the kagune closes round the
	body, as in Carapace, for as long as the key is down. Every number is here, and
	the few questions both sides ask about it.

	A parry is a block raised just before a hit lands (tap or hold F): no damage, and
	the attacker is stunned instead.

	Character attributes, set by CombatService:
	  Blocking     bool    the shell is closed
	  BlockGuard   number  guard strength left right after the last blocked hit
	  BlockHitAt   number  server time of that hit; the refill is worked out from it
	  BlockBroken  bool    the guard was broken; it comes back at READY_SHARE
]]

local Block = {
	DAMAGE = 0.25, -- share of the damage that gets through
	ARC = 200, -- degrees in front of the body that are covered
	SPEED = 0.35, -- walk speed multiplier while blocking

	STRENGTH = 75, -- holds one full M1 string of any weapon, never two. A blocked hit costs the damage it would have done...
	HEAVY_COST = 1.5, -- ...times this if the move is heavy
	REFILL = 12, -- per second
	REFILL_DELAY = 1.5, -- seconds after the last blocked hit
	BREAK_STUN = 1.3,
	READY_SHARE = 0.5, -- a broken guard can be raised again at this share

	-- a heavy hit that is blocked leaves its attacker open for this long after it landed: time to let go of F
	-- and answer. A move that breaks blocks does not pay it
	HEAVY_OPEN = 0.55,

	-- seconds before the hit, on the defender's own screen, that F may go down. A lash lands 0.19 s after it
	-- starts, so F on a swing you can see parries it, and F before it only blocks
	PARRY_WINDOW = 0.2,
	-- a hit on a player waits this long, plus the time the swing took to reach their screen and
	-- their answer takes to come back, for an F or dodge on its way
	PARRY_GRACE = 0.05,
	PARRY_GRACE_MAX = 0.25,
	PARRY_COOLDOWN = 1, -- between tries, so mashing F does not work. A parry that lands resets it
	PARRY_STUN = 0.9, -- for the attacker: time to see it and answer with any weapon
	PARRY_PUSH = 14, -- studs/s that throw the attacker back

	CLOSE_TIME = 0.12, -- the look: shell closing and opening, seconds
	OPEN_TIME = 0.32,
}

local FRONT = math.cos(math.rad(Block.ARC / 2))

--- Guard strength left at server time `now`.
function Block.guardOf(model: Model, now: number): number
	local left = model:GetAttribute("BlockGuard")
	local at = model:GetAttribute("BlockHitAt")
	if type(left) ~= "number" or type(at) ~= "number" then
		return Block.STRENGTH
	end
	return math.min(Block.STRENGTH, left + math.max(now - at - Block.REFILL_DELAY, 0) * Block.REFILL)
end

--- What a blocked hit takes out of the guard.
function Block.cost(damage: number, heavy: boolean): number
	return damage * (if heavy then Block.HEAVY_COST else 1)
end

--- Whether F, down at `pressedAt`, parries a hit at `hitAt` (server times). `lag`: how much later than the
--- server the defender saw it, plus the way of their answer back. Without it the window would grow with ping.
function Block.parries(pressedAt: number, hitAt: number, lag: number): boolean
	return hitAt + lag - pressedAt <= Block.PARRY_WINDOW
end

--- True after a guard break, until enough of the guard is back.
function Block.isBroken(model: Model, now: number): boolean
	return model:GetAttribute("BlockBroken") == true and Block.guardOf(model, now) < Block.STRENGTH * Block.READY_SHARE
end

--- True if `from` lies in the arc in front of the model that a block covers.
function Block.faces(model: Model, from: Vector3): boolean
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local to = (from - root.Position) * Vector3.new(1, 0, 1)
	if look.Magnitude < 1e-3 or to.Magnitude < 1e-3 then
		return true
	end
	return look.Unit:Dot(to.Unit) >= FRONT
end

--- True if the model is blocking and a hit coming from `from` lands on the shell.
function Block.covers(model: Model, from: Vector3): boolean
	return model:GetAttribute("Blocking") == true and Block.faces(model, from)
end

--- Size of the closed shell against its pose: it breathes, and shakes after a hit.
function Block.squeeze(clock: number, hitAt: number): number
	local since = clock - hitAt
	local shake = if since < 0.6 then 0.07 * math.exp(-9 * since) * math.cos(since * 50) else 0
	return 1 + 0.015 * math.sin(clock * 2.2) + shake
end

return Block
