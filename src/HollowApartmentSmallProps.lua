-- HollowApartmentSmallProps: swaps the block/cylinder clutter in unit 302 for the Blender props
-- (blender/hollow_props302.py -> ReplicatedStorage.HollowProps.Small, imported with File > Import 3D).
-- Each primitive is replaced by a mesh with the same name, parent, tags and children (lights), so
-- HollowRattle, the room light and the builder's names keep working. Idempotent: Unit302 gets the
-- attribute SmallPropsUpgraded. Run after HollowApartment / HollowApartmentProps:
--   require(game.ServerStorage.HollowApartmentSmallProps).upgrade()
local CS = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")

local M = {}
M.SCALE = 1.40        -- the apartment is built 1:1 then scaled 1.40x; the props are modelled 1:1
M.FRONT_YAW = 0 -- the importer already turns glTF fronts to Roblox's -Z

local function worldHalfY(p: BasePart): number
	local r = p.CFrame
	local s = p.Size / 2
	return math.abs(r.RightVector.Y) * s.X + math.abs(r.UpVector.Y) * s.Y + math.abs(r.LookVector.Y) * s.Z
end

local function bottomOf(p: BasePart): Vector3
	return p.Position - Vector3.new(0, worldHalfY(p), 0)
end

local function topOf(p: BasePart): Vector3
	return p.Position + Vector3.new(0, worldHalfY(p), 0)
end

-- clone a template, scale it, set its CFrame so its bottom (or top/back) sits at `at`
local function place(tplName: string, at: Vector3, yaw: number, parent: Instance, mode: string?, name: string?): MeshPart
	local tpl = RS.HollowProps.Small:FindFirstChild(tplName) :: MeshPart
	local m = tpl:Clone()
	m.Size = tpl.Size * M.SCALE
	m.Anchored = true
	m.CanCollide = false
	m.CanTouch = false
	m.CanQuery = true
	m.CastShadow = true
	m.Material = Enum.Material.SmoothPlastic
	m.Color = Color3.new(1, 1, 1)
	local rot = CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, M.FRONT_YAW, 0)
	local off
	if mode == "top" then
		off = Vector3.new(0, -m.Size.Y / 2, 0)
	elseif mode == "back" then
		off = (CFrame.Angles(0, yaw, 0)).LookVector * (m.Size.Z / 2)
	else
		off = Vector3.new(0, m.Size.Y / 2, 0)
	end
	m.CFrame = CFrame.new(at + off) * rot
	m.Name = name or tplName
	m:SetAttribute("SmallProp", tplName)
	m.Parent = parent
	return m
end

-- swap one primitive for a mesh, keeping name, tags and children
local function swap(old: BasePart, mesh: MeshPart)
	for _, t in CS:GetTags(old) do
		CS:AddTag(mesh, t)
	end
	for _, c in old:GetChildren() do
		c.Parent = mesh
	end
	mesh.Name = old.Name
	old:Destroy()
end

function M.upgrade()
	local u = workspace:FindFirstChild("Unit302", true)
	assert(u, "Unit302 not found")
	if u:GetAttribute("SmallPropsUpgraded") then
		return "already upgraded"
	end
	local clutter = u:FindFirstChild("Clutter", true)
	local lights = u:FindFirstChild("Lights", true)
	local done = {}

	local function each(name: string, fn: (BasePart) -> ())
		local list = {}
		for _, d in clutter:GetChildren() do
			if d.Name == name and d:IsA("BasePart") then
				table.insert(list, d)
			end
		end
		for i, p in list do
			fn(p, i)
		end
	end

	-- wall clock: on the wall it hangs on (faces into the room), back flat to the wall
	local clock = clutter:FindFirstChild("Clock") :: BasePart
	if clock then
		local wallX = clock.Position.X + clock.Size.X / 2
		local m = place("PRP_WallClock", Vector3.new(wallX, clock.Position.Y, clock.Position.Z), math.pi / 2, clutter, "back")
		swap(clock, m)
		each("ClockHand", function(p) p:Destroy() end)
		table.insert(done, "clock")
	end

	-- cup noodles: the one beside the chopsticks is open, the others sealed
	local chop = clutter:FindFirstChild("Chopsticks") :: BasePart
	each("CupBand", function(p) p:Destroy() end)
	each("CupNoodle", function(p, i)
		local open = chop and (p.Position - chop.Position).Magnitude < 2.5
		local m = place(open and "PRP_CupNoodle" or "PRP_CupNoodleSealed", bottomOf(p), math.rad(i * 47), clutter)
		swap(p, m)
	end)
	if chop then
		local m = place("PRP_Chopsticks", bottomOf(chop), math.rad(8), clutter)
		swap(chop, m)
	end
	table.insert(done, "noodles")

	each("Phone", function(p)
		local m = place("PRP_Phone", bottomOf(p), math.rad(-12), clutter)
		swap(p, m)
	end)

	each("TrashBag", function(p, i)
		local m = place(i == 1 and "PRP_TrashBagSmall" or "PRP_TrashBag", bottomOf(p), math.rad(30 + i * 70), clutter)
		swap(p, m)
	end)

	-- one sneaker pair where the two block shoes were
	local shoes = {}
	each("Shoe", function(p) table.insert(shoes, p) end)
	if #shoes > 0 then
		local mid = Vector3.zero
		for _, s in shoes do
			mid += bottomOf(s)
		end
		mid /= #shoes
		local m = place("PRP_Sneakers", mid, math.rad(4), clutter)
		swap(shoes[1], m)
		for i = 2, #shoes do
			shoes[i]:Destroy()
		end
	end

	-- umbrella: keep the lean of the old one, tip on the floor
	each("Umbrella", function(p)
		local m = place("PRP_Umbrella", bottomOf(p), 0, clutter)
		local tip = bottomOf(p)
		local lean = p.CFrame - p.Position
		m.CFrame = CFrame.new(tip) * lean * CFrame.new(0, m.Size.Y / 2, 0) * CFrame.Angles(0, M.FRONT_YAW, 0)
		swap(p, m)
	end)

	-- ceiling light: flush with the ceiling, keeps its PointLight and tags
	local cl = lights and lights:FindFirstChild("CeilingLight") :: BasePart
	if cl then
		local m = place("PRP_CeilingLight", topOf(cl), 0, lights, "top")
		swap(cl, m)
		local cord = lights:FindFirstChild("PullCord")
		if cord then
			cord:Destroy() -- the Blender light has its own pull cord
		end
		table.insert(done, "ceiling light")
	end

	-- new clutter: mug + ashtray on the low table, a stack of books by the bed
	local tbl = u:FindFirstChild("LowTable", true)
	if tbl then
		local cf, sz = (tbl :: Model):GetBoundingBox()
		local top = cf.Position.Y + sz.Y / 2
		local mug = place("PRP_Mug", Vector3.new(cf.Position.X + 2.05, top, cf.Position.Z - 0.2), math.rad(200), clutter, nil, "Mug")
		CS:AddTag(mug, "HollowRattle")
		local ash = place("PRP_Ashtray", Vector3.new(cf.Position.X + 0.3, top, cf.Position.Z - 0.9), math.rad(15), clutter, nil, "Ashtray")
		CS:AddTag(ash, "HollowRattle")
	end
	local bed = u:FindFirstChild("Bed", true)
	if bed then
		local cf, sz = (bed :: Model):GetBoundingBox()
		local floorY = cf.Position.Y - sz.Y / 2
		place("PRP_Books", Vector3.new(cf.Position.X + sz.X / 2 + 0.9, floorY, cf.Position.Z + sz.Z / 2 - 1.2), math.rad(-20), clutter, nil, "Books")
	end

	u:SetAttribute("SmallPropsUpgraded", true)
	return "upgraded: " .. table.concat(done, ", ")
end

return M
