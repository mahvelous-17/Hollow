-- HollowApartmentProps: swaps unit 302's block-built furniture for the detailed meshes in
-- ReplicatedStorage.HollowProps.Interior (AI-generated in Studio, original, no logos).
-- Run after HollowApartment.build():  require(game.ServerStorage.HollowApartmentProps).upgrade()
-- Idempotent: marks Unit302 with attribute "PropsUpgraded" and skips it next time. If a template is
-- missing, the block version of that piece simply stays.
-- Templates: each Model's meshes face local -Z (front) with no rotation. Placement below is in the
-- apartment's local frame (O = front-bottom-centre, -Z = street, +X = right), in unscaled studs,
-- applied before the building's ScaleTo so everything grows together.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local A = {}

local FL3 = 20
local YF = FL3 + 0.35 -- unit 302 raised floor (local)

-- name, parts it replaces, bottom-centre (local), yaw (deg; front -Z turned to face the room),
-- size in the template's own frame (x width, y height, z depth), collide
local PLAN = {
	{ "Bed", { "BedLeg", "BedFrame", "Mattress", "Headboard", "Duvet", "Pillow" }, Vector3.new(2.25, YF, 22.9), 0, Vector3.new(3.6, 2.6, 6.4), true },
	{ "LowTable", { "TableTop", "TableLeg" }, Vector3.new(7.5, YF, 21.9), 0, Vector3.new(3.8, 1.35, 2.2), true },
	{ "TVSet", { "TVRack", "TVStand", "TV", "StandbyLED", "Book" }, Vector3.new(12.6, YF, 21.9), 90, Vector3.new(4.7, 4.1, 1.75), true },
	{ "Kitchen", { "KitchenBase", "Worktop", "Sink", "Tap", "Spout", "Hob", "CupboardDoor", "WallCabinet", "RangeHood", "Kettle", "Dish" }, Vector3.new(12.27, YF, 14.1), 90, Vector3.new(4.7, 5.93, 2.25), true },
	{ "Washer", { "Washer", "WasherLid" }, Vector3.new(1.67, YF, 13.3), -90, Vector3.new(1.93, 3.2, 1.98), true },
	{ "Rack", { "RackPole", "RackBar", "HangingCoat" }, Vector3.new(11.45, YF, 17.7), 180, Vector3.new(3.9, 4.3, 1.6), false },
	{ "WallAC", { "WallAC" }, Vector3.new(10.5, YF + 6.16, 25.8), 0, Vector3.new(3.2, 1.44, 1.2), false },
	{ "Cushion", { "Cushion" }, Vector3.new(7.2, YF, 24.6), 0, Vector3.new(2.0, 0.45, 2.0), false },
}

-- clone a template, strip its rotation, scale it per axis and stand it at bottom-centre `at`
local function place(template: Model, size: Vector3, O: CFrame, at: Vector3, yaw: number, parent: Instance): Model
	local m = template:Clone()
	local parts = {}
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CFrame = CFrame.new(d.Position)
			d.Anchored = true
			table.insert(parts, d)
		end
	end
	local mn, mx = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, p in ipairs(parts) do
		mn = mn:Min(p.Position - p.Size / 2)
		mx = mx:Max(p.Position + p.Size / 2)
	end
	local native = mx - mn
	local k = size / native
	local base = Vector3.new((mn.X + mx.X) / 2, mn.Y, (mn.Z + mx.Z) / 2)
	local frame = O * CFrame.new(at) * CFrame.Angles(0, math.rad(yaw), 0)
	for _, p in ipairs(parts) do
		local off = (p.Position - base) * k
		p.Size = p.Size * k
		p.CFrame = frame * CFrame.new(off)
	end
	m.Parent = parent
	return m
end

function A.upgrade()
	local apt = workspace:FindFirstChild("_HeroLab") and workspace._HeroLab:FindFirstChild("Prologue")
	apt = apt and apt:FindFirstChild("Apartment")
	assert(apt, "build the apartment first")
	local unit = apt:FindFirstChild("Unit302")
	if unit:GetAttribute("PropsUpgraded") then
		return "already upgraded"
	end
	local lib = ReplicatedStorage:FindFirstChild("HollowProps")
	lib = lib and lib:FindFirstChild("Interior")
	assert(lib, "ReplicatedStorage.HollowProps.Interior missing")
	-- O is the front-bottom-centre: the 1:1 build origin, or the final pivot once HollowApartment.finish ran
	local O = apt:GetAttribute("Scaled") and apt.WorldPivot or CFrame.new(48, 0.8, -1300)
	local scale = apt:GetScale()
	local folder = Instance.new("Folder")
	folder.Name = "MeshFurniture"
	folder.Parent = unit
	local done = {}
	for _, e in ipairs(PLAN) do
		local name, replaces, at, yaw, size, collide = e[1], e[2], e[3], e[4], e[5], e[6]
		local t = lib:FindFirstChild(name)
		if t then
			local m = place(t, size * scale, O, at * scale, yaw, folder)
			for _, p in ipairs(m:GetDescendants()) do
				if p:IsA("BasePart") then
					p.CanCollide = collide
					p.CastShadow = true
				end
			end
			local set = {}
			for _, n in ipairs(replaces) do
				set[n] = true
			end
			for _, p in ipairs(unit:GetDescendants()) do
				if p:IsA("BasePart") and set[p.Name] and not p:IsDescendantOf(folder) and not p:FindFirstAncestor("Fridge") then
					p:Destroy()
				end
			end
			table.insert(done, name)
		end
	end
	-- the fridge stays interactive: meshes go inside the Fridge model, the old blocks become invisible
	-- hit boxes (Door keeps the prompt, Body keeps FridgeLight); PrologueService swings DoorMesh too.
	local fridge = unit:FindFirstChild("Fridge", true)
	local ft = lib:FindFirstChild("Fridge")
	if fridge and ft then
		local cf, sz = fridge:GetBoundingBox()
		local bottom = O:PointToObjectSpace(cf.Position - Vector3.new(0, sz.Y / 2, 0))
		local m = place(ft, Vector3.new(2.5, 5.7, 2.66) * scale, O, bottom, -90, fridge)
		for _, p in ipairs(m:GetDescendants()) do
			if p:IsA("BasePart") then
				local n = p.Name:lower()
				p.Name = n:find("door") and "DoorMesh" or n:find("micro") and "MicrowaveMesh" or "BodyMesh"
				p.CanCollide = p.Name == "BodyMesh"
				p.Parent = fridge
			end
		end
		m:Destroy()
		for _, n in ipairs({ "Body", "Door", "Handle", "Note", "Microwave" }) do
			local p = fridge:FindFirstChild(n)
			if p and p:IsA("BasePart") then
				p.Transparency = 1
				p.CanCollide = false
			end
		end
		table.insert(done, "Fridge")
	end
	unit:SetAttribute("PropsUpgraded", true)
	return table.concat(done, ", ")
end

return A
