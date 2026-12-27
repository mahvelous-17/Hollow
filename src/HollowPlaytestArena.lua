-- HollowPlaytestArena: the small fight map for playtests with friends. Run it in its OWN place, never in the city place.
--   local A = require(game.ServerStorage.HollowPlaytestArena:Clone())
--   A.collect(workspace)    -- once, while the city is still there: copies the props and buildings it needs
--   A.build(workspace)      -- replaces an older arena. Then run HollowZFight on it
-- 240 x 200 studs round a crossing. Each corner fights differently:
--   NW raised plaza (+8), alley behind it   NE coin parking: open, with waist-high cover
--   SE pocket park: trees and a low wall    SW shop roof (+12) with an outside stair
-- A footbridge joins the plaza and the shop roof: a loop on two levels. Real city buildings close every
-- view, and invisible walls keep flying players inside. The road is at y = 0.2, as in the city.
local CS = game:GetService("CollectionService")
local A = {}

local HX, HZ = 120, 100 -- half size of the play area
local ROAD_X, ROAD_Z = 20, 18 -- half widths: the road along X, the road along Z
local KERB = 0.6
local PLAZA, ROOF = 8, 12
local WALL_TOP = 460 -- above Config.Flight.Ceiling

local M = Enum.Material
local rgb = Color3.fromRGB
local ASPHALT, PAVING, CONCRETE, METAL = rgb(104, 105, 110), rgb(176, 174, 168), rgb(150, 148, 143), rgb(74, 78, 84)
local PAINT = rgb(222, 222, 214)
local VARIANTS = { [M.Asphalt] = "HollowAsphalt", [M.Pavement] = "HollowSidewalk", [M.Concrete] = "HollowConcrete", [M.Granite] = "HollowStone", [M.Metal] = "HollowSteel" }
local PROPS = { "VendingMachine", "UtilityPole", "StreetLight", "Shopfront", "RoofUnit", "WaterTank", "Planter", "Guardrail", "Bicycle",
	"LaneLamp", "Tree", "BlossomTree", "Bench", "Hokora" }

--- Copies what the arena is made of into ServerStorage.ArenaKit, so the city can go.
function A.collect(root)
	local SS = game:GetService("ServerStorage")
	local kit = Instance.new("Folder")
	kit.Name = "ArenaKit"
	local places = { SS.HollowKit, SS.HollowKit2, root._HeroLab.Expansion.Park }
	for _, name in PROPS do
		for _, from in places do
			local m = from:FindFirstChild(name)
			if m then
				m:Clone().Parent = kit
				break
			end
		end
	end
	local pool = Instance.new("Folder")
	pool.Name, pool.Parent = "Buildings", kit
	for _, district in root.HollowCity.Districts:GetChildren() do
		if district.Name:match("^ent") or district.Name:match("^commercial") then
			for _, b in district:GetChildren() do
				if b.Name == "Building" and #pool:GetChildren() < 170 and b:FindFirstChild("Shopfront__Frame", true) then
					local size = b:GetExtentsSize()
					if size.X > 13 and size.Y > 44 and size.Y < 108 and #b:GetDescendants() < 270 then
						b:Clone().Parent = pool
					end
				end
			end
		end
	end
	local old = SS:FindFirstChild("ArenaKit")
	if old then
		old:Destroy()
	end
	kit.Parent = SS
	return kit
end

function A.build(parent, opts)
	opts = opts or {}
	local O = CFrame.new(opts.origin or Vector3.new(0, 0.2, 0))
	local kit = game:GetService("ServerStorage").ArenaKit
	local rng = Random.new(opts.seed or 11)
	local old = parent:FindFirstChild("HollowArena")
	if old then
		old:Destroy()
	end
	local arena = Instance.new("Model")
	arena.Name = "HollowArena"

	local groups = {}
	local function group(name)
		if not groups[name] then
			local f = Instance.new("Folder")
			f.Name, f.Parent = name, arena
			groups[name] = f
		end
		return groups[name]
	end

	-- a block, by its centre
	local function block(where, name, size, cf, color, material, solid)
		local p = Instance.new("Part")
		p.Name, p.Size, p.CFrame = name, size, O * cf
		p.Color, p.Material, p.Anchored = color, material or M.SmoothPlastic, true
		p.MaterialVariant = VARIANTS[p.Material] or ""
		p.CanCollide, p.CanQuery, p.CanTouch = solid ~= false, solid ~= false, false
		p.CastShadow = solid ~= false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = group(where)
		return p
	end
	-- a block, by its extents: x0..x1, y0..y1, z0..z1
	local function box(where, name, x0, x1, y0, y1, z0, z1, color, material, solid)
		return block(where, name, Vector3.new(x1 - x0, y1 - y0, z1 - z0),
			CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color, material, solid)
	end
	-- a city prop standing at `pos`, its front turned by `yaw` degrees (0 = toward -Z)
	local function prop(where, name, pos, yaw)
		local m = kit[name]:Clone()
		local cf, size = m:GetBoundingBox()
		local want = O * CFrame.new(pos + Vector3.new(0, size.Y / 2, 0)) * CFrame.Angles(0, math.rad(yaw or 0), 0)
		m:PivotTo(want * cf:ToObjectSpace(m:GetPivot()))
		m.Parent = group(where)
		return m
	end
	local function lantern(where, pos)
		local m = prop(where, "LaneLamp", pos)
		if not m:FindFirstChildWhichIsA("Light", true) then
			local l = Instance.new("PointLight")
			l.Color, l.Range, l.Brightness, l.Parent = rgb(255, 214, 160), 34, 1.5, m:FindFirstChild("Head") or m:FindFirstChildWhichIsA("BasePart")
			CS:AddTag(l, "HollowNightLight")
		end
	end
	-- steps going up from y0 at `from` toward `dir`. The ramp players walk on is one invisible wedge
	-- a hair under the treads, so nobody snags on a step in a fight.
	local function steps(where, from, dir, width, rise, run)
		local face = CFrame.lookAt(from, from + dir)
		local n = math.ceil(rise / 0.8)
		for i = 1, n do
			local h = rise * i / n
			block(where, "Step", Vector3.new(width, h, run / n), face * CFrame.new(0, h / 2, -(i - 0.5) * run / n), CONCRETE, M.Concrete, false)
		end
		local w = Instance.new("WedgePart")
		w.Name, w.Size, w.Transparency = "StepRamp", Vector3.new(width, rise, run), 1
		w.CFrame = O * face * CFrame.new(0, rise / 2, -run / 2) * CFrame.Angles(0, math.pi, 0)
		w.Anchored, w.CanTouch, w.CastShadow = true, false, false
		w.Parent = group(where)
	end
	local function rail(where, a, b)
		local len = (b - a).Magnitude
		local face = CFrame.lookAt((a + b) / 2, b)
		block(where, "Rail", Vector3.new(0.3, 0.3, len), face * CFrame.new(0, 3.2, 0), METAL, M.Metal, false)
		block(where, "RailPanel", Vector3.new(0.14, 2.6, len - 0.4), face * CFrame.new(0, 1.5, 0), rgb(98, 108, 112), M.Metal)
	end

	---------------------------------------------------------------- ground
	box("Ground", "Road", -HX - 30, HX + 30, -4, 0, -HZ - 30, HZ + 30, ASPHALT, M.Asphalt)
	for _, c in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		local x0, x1 = c[1] * ROAD_Z, c[1] * HX
		local z0, z1 = c[2] * ROAD_X, c[2] * HZ
		box("Ground", "Pavement", math.min(x0, x1), math.max(x0, x1), -1, KERB, math.min(z0, z1), math.max(z0, z1), PAVING, M.Pavement)
	end
	for _, s in { -1, 1 } do
		for i = -3, 3 do -- crossings on all four arms
			box("Ground", "Zebra", s * 26 - 4, s * 26 + 4, 0, 0.05, i * 5 - 1.2, i * 5 + 1.2, PAINT, M.SmoothPlastic, false)
			box("Ground", "Zebra", i * 4.6 - 1.1, i * 4.6 + 1.1, 0, 0.05, s * 28 - 4, s * 28 + 4, PAINT, M.SmoothPlastic, false)
		end
		for i = 0, 6 do
			box("Ground", "CentreLine", s * (38 + i * 11), s * (38 + i * 11) + 6, 0, 0.05, -0.25, 0.25, PAINT, M.SmoothPlastic, false)
		end
		for i = 0, 4 do
			box("Ground", "CentreLine", -0.25, 0.25, 0, 0.05, s * (40 + i * 11) - 3, s * (40 + i * 11) + 3, PAINT, M.SmoothPlastic, false)
		end
	end

	---------------------------------------------------------------- NW: raised plaza
	box("Plaza", "PlazaDeck", -110, -44, KERB, PLAZA, -90, -42, rgb(120, 116, 112), M.Granite)
	steps("Plaza", Vector3.new(-74, KERB, -30), Vector3.new(0, 0, -1), 28, PLAZA - KERB, 12)
	steps("Plaza", Vector3.new(-30, KERB, -70), Vector3.new(-1, 0, 0), 24, PLAZA - KERB, 14)
	rail("Plaza", Vector3.new(-60, PLAZA, -42.3), Vector3.new(-44.3, PLAZA, -42.3))
	rail("Plaza", Vector3.new(-44.3, PLAZA, -42.8), Vector3.new(-44.3, PLAZA, -57))
	rail("Plaza", Vector3.new(-44.3, PLAZA, -83), Vector3.new(-44.3, PLAZA, -89.7))
	for _, x in { -88, -80, -72 } do
		prop("Plaza", "Planter", Vector3.new(x, PLAZA, -74))
	end
	prop("Plaza", "BlossomTree", Vector3.new(-102, PLAZA, -80))
	prop("Plaza", "Bench", Vector3.new(-80, PLAZA, -86), 180)
	lantern("Plaza", Vector3.new(-50, PLAZA, -86))
	lantern("Plaza", Vector3.new(-107, PLAZA, -47))

	---------------------------------------------------------------- SW: shop with a roof to fight on
	box("Shop", "ShopBody", -112, -52, KERB, ROOF, 44, 84, rgb(170, 164, 152), M.Concrete)
	for i = 0, 3 do -- real shopfronts along the street side
		prop("Shop", "Shopfront", Vector3.new(-103 + i * 14, KERB, 43.4))
	end
	steps("Shop", Vector3.new(-30, KERB, 72), Vector3.new(-1, 0, 0), 12, ROOF - KERB, 22)
	rail("Shop", Vector3.new(-52.3, ROOF, 44.5), Vector3.new(-52.3, ROOF, 65.5))
	rail("Shop", Vector3.new(-52.3, ROOF, 78.5), Vector3.new(-52.3, ROOF, 83.5))
	prop("Shop", "WaterTank", Vector3.new(-72, ROOF, 78))
	prop("Shop", "RoofUnit", Vector3.new(-105, ROOF, 60), 90)
	prop("Shop", "RoofUnit", Vector3.new(-105, ROOF, 67), 90)
	prop("Shop", "Bicycle", Vector3.new(-66, KERB, 40), 90)
	lantern("Shop", Vector3.new(-60, ROOF, 80))

	---------------------------------------------------------------- the footbridge between them, over the west road
	-- plaza deck (8) up to the shop roof (12): a gentle slope, clear of the road
	local a, b = Vector3.new(-96, PLAZA, -42), Vector3.new(-96, ROOF, 44)
	local slope = CFrame.lookAt((a + b) / 2, b)
	block("Bridge", "BridgeDeck", Vector3.new(10, 1, (b - a).Magnitude), slope * CFrame.new(0, -0.46, 0), rgb(92, 112, 108), M.DiamondPlate)
	for _, s in { -4.8, 4.8 } do
		rail("Bridge", a + Vector3.new(s, 0, 1), b + Vector3.new(s, 0, -1))
	end
	for z, top in { [-24] = 7.7, [24] = 9.9 } do
		box("Bridge", "BridgePier", -97.5, -94.5, KERB, top, z - 1.5, z + 1.5, CONCRETE, M.Concrete)
	end

	---------------------------------------------------------------- NE: coin parking
	box("Parking", "LotSurface", 34, 112, KERB, KERB + 0.12, -92, -34, rgb(112, 113, 120), M.Concrete)
	for i = 0, 5 do
		box("Parking", "BayLine", 40 + i * 13, 40.4 + i * 13, KERB + 0.12, KERB + 0.18, -91, -72, PAINT, M.SmoothPlastic, false)
	end
	for _, c in { { 53, -56 }, { 84, -48 }, { 97, -64 } } do -- waist-high cover
		box("Parking", "Barrier", c[1] - 5, c[1] + 5, KERB + 0.12, KERB + 3.2, c[2] - 0.9, c[2] + 0.9, rgb(198, 196, 188), M.Concrete)
		box("Parking", "BarrierStripe", c[1] - 4.8, c[1] + 4.8, KERB + 2, KERB + 2.6, c[2] - 1, c[2] + 1, rgb(226, 170, 40), M.SmoothPlastic, false)
	end
	for i = 0, 2 do
		prop("Parking", "VendingMachine", Vector3.new(60 + i * 4.6, KERB, -96.5), 180)
	end
	prop("Parking", "Bicycle", Vector3.new(84, KERB, -96), 90)
	prop("Parking", "Bicycle", Vector3.new(87, KERB, -96), 84)
	lantern("Parking", Vector3.new(31, KERB, -88))
	lantern("Parking", Vector3.new(114, KERB, -40))

	---------------------------------------------------------------- SE: pocket park
	box("Park", "Lawn", 40, 114, KERB, KERB + 0.15, 42, 94, rgb(74, 98, 62), M.Grass)
	box("Park", "ParkWall", 40, 66, KERB, KERB + 2.6, 38, 39.4, rgb(142, 138, 130), M.Granite)
	box("Park", "ParkWall", 84, 114, KERB, KERB + 2.6, 38, 39.4, rgb(142, 138, 130), M.Granite)
	for i, t in { { 56, 58 }, { 102, 54 }, { 60, 86 }, { 106, 86 } } do
		prop("Park", i % 2 == 0 and "BlossomTree" or "Tree", Vector3.new(t[1], KERB + 0.15, t[2]), i * 70)
	end
	prop("Park", "Bench", Vector3.new(74, KERB + 0.15, 78))
	prop("Park", "Bench", Vector3.new(88, KERB + 0.15, 78))
	prop("Park", "Hokora", Vector3.new(46, KERB + 0.15, 88), 45)
	lantern("Park", Vector3.new(80, KERB + 0.15, 90))
	lantern("Park", Vector3.new(44, KERB + 0.15, 46))
	-- the street itself: lights and guard rails, open at the crossings
	-- (brighter than in the city: people must see each other's attacks)
	local function streetLight(x, z, yaw)
		local m = prop("Ground", "StreetLight", Vector3.new(x, KERB, z), yaw)
		local l = Instance.new("SpotLight")
		l.Face, l.Angle, l.Range, l.Brightness = Enum.NormalId.Bottom, 150, 60, 3
		l.Color, l.Parent = rgb(255, 232, 200), m:FindFirstChild("StreetLight__Lamp", true)
		CS:AddTag(l, "HollowNightLight")
	end
	for _, x in { -104, -48, 28, 74 } do
		streetLight(x, -25, 180)
		streetLight(x + 20, 25, 0)
	end
	for _, z in { -78, 60 } do
		streetLight(23, z, 90)
		streetLight(-23, z + 24, -90)
	end
	for _, side in { -1, 1 } do
		for _, x in { -62, -53, 42, 51, 60, 88, 97 } do
			prop("Ground", "Guardrail", Vector3.new(x, KERB, side * 21), 0)
		end
	end
	prop("Ground", "UtilityPole", Vector3.new(21, KERB, -60), 90)
	prop("Ground", "UtilityPole", Vector3.new(-21, KERB, 90), 90)

	---------------------------------------------------------------- the buildings that close the view
	-- pavement across the ends of the roads, so that every building stands on one
	for _, s in { -1, 1 } do
		box("Ground", "EndPavement", s * 116 - 4, s * 116 + 4, -1, KERB, -ROAD_X, ROAD_X, PAVING, M.Pavement)
		box("Ground", "EndPavement", -ROAD_Z, ROAD_Z, -1, KERB, s * 96 - 4, s * 96 + 4, PAVING, M.Pavement)
	end
	local pool = kit.Buildings:GetChildren()
	rng:Shuffle(pool)
	local function row(from, along, length, inward)
		-- fill the row with different buildings; the last one is the best fit for what is left
		local chosen, left = {}, length
		while true do
			local pick
			for i, b in pool do
				local w = b:GetExtentsSize().X
				if w <= left and (left > 60 or not pick or w > pool[pick]:GetExtentsSize().X) then
					pick = i
					if left > 60 then
						break
					end
				end
			end
			if not pick then
				break
			end
			local b = table.remove(pool, pick)
			left -= b:GetExtentsSize().X
			table.insert(chosen, b)
		end
		local gap, at = left / #chosen, 0
		for _, source in chosen do
			local b = source:Clone()
			local cf, size = b:GetBoundingBox()
			local front = cf:PointToObjectSpace(b:FindFirstChild("Shopfront__Frame", true).Position)
			local mid = from + along * (at + (size.X + gap) / 2) - inward * rng:NextNumber(0.3, 2)
			local face = CFrame.lookAt(mid, mid + inward)
			b:PivotTo(O * face * CFrame.new(-front.X, KERB + size.Y / 2, 1 - front.Z) * cf:ToObjectSpace(b:GetPivot()))
			b.Parent = group("Buildings")
			at += size.X + gap
		end
		-- something dark behind the cracks between neighbours
		local back = from + along * length / 2 - inward * 14
		block("Buildings", "Backing", Vector3.new(length + 20, 40, 1), CFrame.lookAt(back, back + inward) * CFrame.new(0, 20, 0), rgb(30, 31, 35), M.Concrete)
	end
	row(Vector3.new(-HX, 0, -HZ), Vector3.xAxis, HX * 2, Vector3.zAxis)
	row(Vector3.new(-HX, 0, HZ), Vector3.xAxis, HX * 2, -Vector3.zAxis)
	row(Vector3.new(-HX, 0, -HZ), Vector3.zAxis, HZ * 2, Vector3.xAxis)
	row(Vector3.new(HX, 0, -HZ), Vector3.zAxis, HZ * 2, -Vector3.xAxis)

	---------------------------------------------------------------- invisible walls
	local function wall(x0, x1, y0, y1, z0, z1)
		local p = box("Bounds", "Bound", x0, x1, y0, y1, z0, z1, rgb(255, 255, 255))
		p.Transparency, p.CastShadow, p.CanQuery = 1, false, false
	end
	wall(-HX - 6, -HX, -4, WALL_TOP, -HZ - 6, HZ + 6)
	wall(HX, HX + 6, -4, WALL_TOP, -HZ - 6, HZ + 6)
	wall(-HX, HX, -4, WALL_TOP, -HZ - 6, -HZ)
	wall(-HX, HX, -4, WALL_TOP, HZ, HZ + 6)
	wall(-HX - 6, HX + 6, WALL_TOP, WALL_TOP + 4, -HZ - 6, HZ + 6)

	---------------------------------------------------------------- spawns: spread out, all looking at the crossing
	for _, s in {
		{ -100, PLAZA, -86 }, { -60, PLAZA, -64 }, { 104, KERB + 0.12, -66 }, { 50, KERB + 0.12, -40 }, { 78, KERB + 0.15, 62 },
		{ 108, KERB + 0.15, 70 }, { -84, ROOF, 64 }, { -40, KERB, 52 }, { 0, 0, -84 }, { 0, 0, 84 }, { -106, 0, 0 }, { 106, 0, 0 },
	} do
		local at = Vector3.new(s[1], s[2] + 0.5, s[3])
		local p = Instance.new("SpawnLocation")
		p.Name, p.Size, p.Transparency = "ArenaSpawn", Vector3.new(6, 1, 6), 1
		p.CFrame = O * CFrame.lookAt(at, Vector3.new(0, at.Y, 0))
		p.Anchored, p.CanCollide, p.CanQuery, p.CastShadow = true, false, false, false
		p.Neutral, p.Duration = true, 0 -- PvPService gives the spawn safety
		p.Parent = group("Spawns")
	end

	arena.Parent = parent
	arena:SetAttribute("ArenaVersion", 1)
	return arena
end

return A
