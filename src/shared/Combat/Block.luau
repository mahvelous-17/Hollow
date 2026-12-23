--!strict
--[[
	The block (hold F), the same for every kagune form: the kagune closes round the
	body, as in Carapace, for as long as the key is down. Every number is here, and
	the few questions both sides ask about it.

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

	STRENGTH = 60, -- a blocked hit costs the damage it would have done...
	HEAVY_COST = 1.5, -- ...times this if the move is heavy
	REFILL = 12, -- per second
	REFILL_DELAY = 1.5, -- seconds after the last blocked hit
	BREAK_STUN = 1.3,
	READY_SHARE = 0.5, -- a broken guard can be raised again at this share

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

--- True after a guard break, until enough of the guard is back.
function Block.isBroken(model: Model, now: number): boolean
	return model:GetAttribute("BlockBroken") == true and Block.guardOf(model, now) < Block.STRENGTH * Block.READY_SHARE
end

--- True if the model is blocking and a hit coming from `from` lands on the shell.
function Block.covers(model: Model, from: Vector3): boolean
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if model:GetAttribute("Blocking") ~= true or not root then
		return false
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local to = (from - root.Position) * Vector3.new(1, 0, 1)
	if look.Magnitude < 1e-3 or to.Magnitude < 1e-3 then
		return true
	end
	return look.Unit:Dot(to.Unit) >= FRONT
end

--- Size of the closed shell against its pose: it breathes, and shakes after a hit.
function Block.squeeze(clock: number, hitAt: number): number
	local since = clock - hitAt
	local shake = if since < 0.6 then 0.07 * math.exp(-9 * since) * math.cos(since * 50) else 0
	return 1 + 0.015 * math.sin(clock * 2.2) + shake
end

return Block
