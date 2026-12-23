--!strict
--[[
	Shared hit query. The server's answer is the only one that deals damage; the
	attacking client runs the same query a frame early to play impact feedback
	without waiting a round trip (prediction).

	A victim is any Model with a living Humanoid and a HumanoidRootPart that is not
	the attacker. Walls block hits: a ray from the attacker's chest to the victim's
	root must not hit world geometry first.
]]

local Workspace = game:GetService("Workspace")

local Hitbox = {}

export type Box = { size: Vector3, offset: CFrame }

--- World CFrame of a move's box: attacker root position, facing aimDir (flat).
function Hitbox.frame(root: BasePart, aimDir: Vector3, box: Box): CFrame
	local flat = Vector3.new(aimDir.X, 0, aimDir.Z)
	if flat.Magnitude < 1e-3 then
		flat = root.CFrame.LookVector
		flat = Vector3.new(flat.X, 0, flat.Z)
	end
	local pos = root.Position
	return CFrame.lookAt(pos, pos + flat.Unit) * box.offset
end

local function livingModelOf(part: BasePart): (Model?, Humanoid?)
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		local hum = model:FindFirstChildOfClass("Humanoid")
		if hum then
			if hum.Health > 0 and model:FindFirstChild("HumanoidRootPart") then
				return model, hum
			end
			return nil, nil
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil, nil
end

--- Returns victims inside the box, nearest first.
function Hitbox.query(attacker: Model, aimDir: Vector3, box: Box, ignore: { Instance }?): { Model }
	local root = attacker:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return {}
	end
	return Hitbox.queryAt(attacker, Hitbox.frame(root, aimDir, box), box.size, root.Position, root.Position + Vector3.new(0, 1.5, 0), ignore)
end

--- The same query for a box anywhere: nearest to `from` first, seen from `eye`.
function Hitbox.queryAt(attacker: Model, cf: CFrame, size: Vector3, from: Vector3, eye: Vector3, ignore: { Instance }?): { Model }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excl: { Instance } = { attacker }
	if ignore then
		for _, i in ignore do
			table.insert(excl, i)
		end
	end
	params.FilterDescendantsInstances = excl
	params.MaxParts = 200

	local seen: { [Model]: boolean } = {}
	local found: { Model } = {}
	for _, part in Workspace:GetPartBoundsInBox(cf, size, params) do
		local model = livingModelOf(part)
		if model and not seen[model] and model ~= attacker then
			seen[model] = true
			table.insert(found, model)
		end
	end
	if #found == 0 then
		return found
	end

	-- line of sight: ignore every character, only world geometry blocks
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local chars: { Instance } = table.clone(excl)
	for _, m in found do
		table.insert(chars, m)
	end
	rayParams.FilterDescendantsInstances = chars
	rayParams.IgnoreWater = true

	local visible: { Model } = {}
	for _, m in found do
		local vroot = m:FindFirstChild("HumanoidRootPart") :: BasePart
		local hit = Workspace:Raycast(eye, vroot.Position - eye, rayParams)
		if not hit or not hit.Instance.CanCollide then
			table.insert(visible, m)
		end
	end
	table.sort(visible, function(a, b)
		local pa = (a:FindFirstChild("HumanoidRootPart") :: BasePart).Position
		local pb = (b:FindFirstChild("HumanoidRootPart") :: BasePart).Position
		return (pa - from).Magnitude < (pb - from).Magnitude
	end)
	return visible
end

return Hitbox
