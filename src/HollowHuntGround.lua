-- ServerStorage.HollowHuntGround (ModuleScript), run by hand from the command bar:
--   require(game.ServerStorage.HollowHuntGround).build()          -- skips if already built
--   require(game.ServerStorage.HollowHuntGround).build(true)      -- rebuild
-- Builds Workspace._HeroLab.HuntGround: the "yard under the tracks" behind the shrine alley,
-- where the first hunt's Butcher chase happens (HuntService reads it at runtime).
--
-- Layout (x east, z north; the hero street is south, the new railway north at z ~-1246):
--   * side passage from the sidewalk (x 69..75) and the east-wing passage from the lane bend
--     (x 101..108) make two block-sized loops round the alley's shophouse rows
--   * coin lot with two kei cars (car loops), a steel shed (hide), the Butcher's larder
--   * two shipping containers end to end (container loop) with barriers at both gaps,
--     the far one open as a hide
--   * an L-shaped "jungle gym" wall with a low window to vault, a low garden wall into the
--     east wing, a tarp tent to hide under
--   * a steel maintenance stair up to a platform by the tracks (the escape)
-- Design note: vault/Design/First hunt and the Butcher.md. Scale 1 stud ~ 0.35 m.
-- Idempotent: the folder carries attribute HuntGroundVersion; build() skips a current build.
local CS = game:GetService("CollectionService")
local G = {}
local VERSION = 4

local Y0 = 0.5 -- yard surface
local CONC = Color3.fromRGB(150, 146, 138)
local BLOCK = Color3.fromRGB(136, 134, 128)
local STEEL = Color3.fromRGB(78, 82, 86)
local RUST = Color3.fromRGB(116, 72, 50)

local function P(parent, name, size, cf, col, mat, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = col
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if size.X < 0.5 and size.Y < 0.5 or size.Magnitude < 1.2 then
		p.CastShadow = false
		p.CanCollide = false
	end
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

local function model(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local function light(p, kind, col, range, bright, face)
	local l = Instance.new(kind)
	l.Color = col
	l.Range = range
	l.Brightness = bright
	l.Shadows = kind ~= "SurfaceLight"
	if face then
		l.Face = face
	end
	l.Parent = p
	CS:AddTag(l, "HollowNightLight")
	return l
end

local function marker(folder, name, cf, size)
	local p = P(folder, name, size or Vector3.new(1, 1, 1), cf, Color3.fromRGB(255, 0, 255), Enum.Material.SmoothPlastic, {
		Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false,
	})
	return p
end

local function face(pos, dir)
	return CFrame.lookAt(pos, pos + dir)
end

local function mod(part, label, passThrough)
	local m = Instance.new("PathfindingModifier")
	m.Label = label
	m.PassThrough = passThrough
	m.Parent = part
end

-- walls ------------------------------------------------------------------------------------
-- concrete block wall from a to b (ground points), height h
local function blockWall(parent, a, b, h, name, col)
	local d = b - a
	local L = d.Magnitude
	local cf = CFrame.lookAt(a:Lerp(b, 0.5), b) -- -Z along the wall
	local m = model(parent, name or "BlockWall")
	local w = P(m, "Wall", Vector3.new(0.8, h, L), cf * CFrame.new(0, h / 2, 0), col or BLOCK, Enum.Material.Concrete)
	P(m, "Coping", Vector3.new(1.0, 0.2, L + 0.1), cf * CFrame.new(0, h + 0.1, 0), CONC, Enum.Material.Granite, { CanCollide = false, CanQuery = false })
	-- block courses read as lines every 1.4 studs on both faces
	for k = 1, math.floor(h / 1.4) do
		for sx = -1, 1, 2 do
			P(m, "Course", Vector3.new(0.04, 0.06, L - 0.02), cf * CFrame.new(sx * 0.41, k * 1.4, 0), Color3.fromRGB(110, 108, 104))
		end
	end
	-- a stain band at the foot
	for sx = -1, 1, 2 do
		P(m, "Grime", Vector3.new(0.04, 0.9, L - 0.02), cf * CFrame.new(sx * 0.42, 0.45, 0), Color3.fromRGB(96, 92, 84), Enum.Material.Concrete, { CanCollide = false, CanQuery = false })
	end
	return m, w
end

-- corrugated sheet fence along a line
local function sheetFence(parent, a, b, h)
	local d = b - a
	local L = d.Magnitude
	local cf = CFrame.lookAt(a:Lerp(b, 0.5), b)
	local m = model(parent, "SheetFence")
	P(m, "Sheet", Vector3.new(0.2, h, L), cf * CFrame.new(0, h / 2, 0), Color3.fromRGB(92, 104, 112), Enum.Material.CorrodedMetal)
	for k = 0, math.floor(L / 1.2) do
		P(m, "Rib", Vector3.new(0.3, h, 0.25), cf * CFrame.new(0.05, h / 2, -L / 2 + k * 1.2), Color3.fromRGB(84, 96, 104), Enum.Material.CorrodedMetal, { CanCollide = false, CastShadow = false })
	end
	for k = 0, math.floor(L / 6) do
		P(m, "Post", Vector3.new(0.4, h + 0.4, 0.4), cf * CFrame.new(-0.3, (h + 0.4) / 2, -L / 2 + k * 6), STEEL, Enum.Material.Metal)
	end
	P(m, "Rail", Vector3.new(0.3, 0.3, L), cf * CFrame.new(-0.3, h - 0.6, 0), STEEL, Enum.Material.Metal)
	return m
end

-- interactables ----------------------------------------------------------------------------
-- A barrier ("pallet"): a corrugated sheet standing against the near side of a gap. Toppled, it
-- wedges across the gap (top resting on the far side) and blocks it until the Butcher smashes it.
--   A = hinge point on the ground at the near side, u = unit across the gap, w = gap width
local function barrier(parent, name, A, u, w)
	local m = model(parent, name)
	local up = Vector3.yAxis
	local L = w * 1.22
	local theta = math.asin(math.clamp(w / L, 0, 1))
	local hinge = CFrame.fromMatrix(A, u, up)
	local panelSize = Vector3.new(0.3, L, 3.6)
	local stand = hinge * CFrame.new(0.2, L / 2, 0) * CFrame.Angles(0, 0, math.rad(4))
	local drop = hinge * CFrame.Angles(0, 0, -theta) * CFrame.new(0.2, L / 2, 0)
	local panel = P(m, "Panel", panelSize, stand, Color3.fromRGB(120, 128, 120), Enum.Material.CorrodedMetal)
	panel.CanCollide = false
	-- ribs and a painted stripe, welded so they follow the panel
	local function weldTo(size, off, col, mat)
		local p = Instance.new("Part")
		p.Size = size
		p.CFrame = stand * off
		p.Color = col
		p.Material = mat or Enum.Material.CorrodedMetal
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		local wc = Instance.new("WeldConstraint")
		wc.Part0 = panel
		wc.Part1 = p
		wc.Parent = p
		p.Name = "PanelDetail"
		p.Parent = m
		return p
	end
	for k = -1, 1 do
		weldTo(Vector3.new(0.38, L - 0.1, 0.25), CFrame.new(0, 0, k * 1.2), Color3.fromRGB(108, 116, 110))
	end
	weldTo(Vector3.new(0.46, 0.5, 3.7), CFrame.new(0, L / 2 - 0.8, 0), Color3.fromRGB(200, 160, 40), Enum.Material.SmoothPlastic)
	weldTo(Vector3.new(0.46, 0.5, 3.7), CFrame.new(0, -L / 2 + 0.6, 0), RUST)
	local h = L * math.cos(theta)
	local block = P(m, "Block", Vector3.new(w, h, 1.8), hinge * CFrame.new(w / 2, h / 2, 0), Color3.fromRGB(255, 0, 0), Enum.Material.SmoothPlastic, {
		Transparency = 1, CanCollide = false, CastShadow = false, CanQuery = false,
	})
	mod(block, "HuntBarrier", true)
	m.PrimaryPart = panel
	m:SetAttribute("DropCF", drop)
	CS:AddTag(m, "HuntBarrier")
	return m
end

-- a low wall section the player vaults (fast) and the Butcher vaults (slowly)
local function vaultWall(parent, name, a, b, h)
	local m, w = blockWall(parent, a, b, h or 3.4, name, Color3.fromRGB(146, 142, 134))
	w.Name = "Wall"
	mod(w, "HuntVault", true)
	CS:AddTag(m, "HuntVault")
	return m
end

local function hide(parent, m, insideCF, outsideCF, label)
	marker(m, "Inside", insideCF, Vector3.new(1, 1, 1))
	marker(m, "Outside", outsideCF, Vector3.new(2, 4, 2))
	m:SetAttribute("Label", label)
	CS:AddTag(m, "HuntHide")
end

-- props ------------------------------------------------------------------------------------
-- 20 ft shipping container, O = bottom centre, long axis along local X, -Z = front long side.
-- openEnd = "E" leaves the +X end open with its doors swung back (a hide).
local function container(parent, name, O, col, openEnd)
	local m = model(parent, name)
	local Lx, H, D = 20, 8.5, 8
	local t = 0.3
	P(m, "Floor", Vector3.new(Lx - 0.7, 0.4, D - 0.1), O * CFrame.new(0, 0.27, 0), Color3.fromRGB(70, 56, 44), Enum.Material.WoodPlanks)
	P(m, "Roof", Vector3.new(Lx, t, D), O * CFrame.new(0, H - t / 2, 0), col, Enum.Material.CorrodedMetal)
	for sz = -1, 1, 2 do
		P(m, "Side", Vector3.new(Lx, H, t), O * CFrame.new(0, H / 2, sz * (D / 2 - t / 2)), col, Enum.Material.CorrodedMetal)
		for k = 0, 19 do
			P(m, "Rib", Vector3.new(0.45, H - 0.8, 0.22), O * CFrame.new(-Lx / 2 + 0.5 + k * 1.0, H / 2, sz * (D / 2 + 0.05)), col:Lerp(Color3.new(0, 0, 0), 0.12), Enum.Material.CorrodedMetal, { CanCollide = false, CastShadow = false })
		end
		P(m, "RailTop", Vector3.new(Lx, 0.4, 0.4), O * CFrame.new(0, H - 0.2, sz * (D / 2)), col:Lerp(Color3.new(0, 0, 0), 0.25), Enum.Material.Metal)
		P(m, "RailBot", Vector3.new(Lx, 0.4, 0.4), O * CFrame.new(0, 0.4, sz * (D / 2)), col:Lerp(Color3.new(0, 0, 0), 0.25), Enum.Material.Metal)
	end
	P(m, "EndW", Vector3.new(t, H, D), O * CFrame.new(-Lx / 2 + t / 2, H / 2, 0), col, Enum.Material.CorrodedMetal)
	if openEnd then
		-- doors swung back against the long sides, one ajar
		P(m, "Door", Vector3.new(D / 2, H - 0.6, 0.2), O * CFrame.new(Lx / 2 + D / 4 - 0.2, H / 2, D / 2 + 0.3) * CFrame.Angles(0, math.rad(-10), 0), col:Lerp(Color3.new(0, 0, 0), 0.08), Enum.Material.CorrodedMetal)
		P(m, "Door", Vector3.new(D / 2, H - 0.6, 0.2), O * CFrame.new(Lx / 2 + 0.3, H / 2, -D / 4) * CFrame.Angles(0, math.rad(-70), 0), col:Lerp(Color3.new(0, 0, 0), 0.08), Enum.Material.CorrodedMetal)
		for k = -1, 1, 2 do
			P(m, "LockBar", Vector3.new(0.15, H - 1, 0.15), O * CFrame.new(Lx / 2 + 1.6, H / 2, D / 2 + 0.55 + k * 0.6), STEEL, Enum.Material.Metal)
		end
		-- junk inside: pallets, a mattress, a lamp that doesn't work
		P(m, "Pallet", Vector3.new(4, 0.6, 3.6), O * CFrame.new(-6, 0.7, 1.8), Color3.fromRGB(150, 120, 84), Enum.Material.WoodPlanks)
		P(m, "Pallet", Vector3.new(4, 0.6, 3.6), O * CFrame.new(-6, 1.3, 1.8) * CFrame.Angles(0, 0.2, 0), Color3.fromRGB(140, 112, 80), Enum.Material.WoodPlanks)
		P(m, "Mattress", Vector3.new(6, 0.8, 3.4), O * CFrame.new(-2, 0.8, -2.2) * CFrame.Angles(0, 0.08, 0), Color3.fromRGB(170, 160, 140), Enum.Material.Fabric)
		P(m, "Boxes", Vector3.new(2.4, 2.4, 2.4), O * CFrame.new(-8, 1.6, -2.4), Color3.fromRGB(160, 130, 90), Enum.Material.Cardboard)
	else
		P(m, "EndE", Vector3.new(t, H, D), O * CFrame.new(Lx / 2 - t / 2, H / 2, 0), col, Enum.Material.CorrodedMetal)
		for k = -1, 1, 2 do
			P(m, "LockBar", Vector3.new(0.15, H - 1, 0.15), O * CFrame.new(Lx / 2 + 0.05, H / 2, k * 1.2), STEEL, Enum.Material.Metal)
		end
	end
	-- stencil (original, no logos): owner code and a hazard stripe
	local s = P(m, "Stencil", Vector3.new(6, 1.4, 0.05), O * CFrame.new(-4, H - 2, -D / 2 - 0.2), col, Enum.Material.SmoothPlastic, { Transparency = 1 })
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 30
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Text = "YGRU 204 7"
	tl.Font = Enum.Font.Arcade
	tl.TextScaled = true
	tl.TextColor3 = Color3.fromRGB(226, 222, 210)
	tl.TextTransparency = 0.2
	tl.Parent = g
	g.Parent = s
	m.WorldPivot = O
	return m
end

-- kei car (about 3.4 m long), O = bottom centre, -Z = front
local function keiCar(parent, O, col)
	local m = model(parent, "KeiCar")
	P(m, "Body", Vector3.new(4.2, 2.2, 9.6), O * CFrame.new(0, 1.9, 0), col, Enum.Material.SmoothPlastic)
	P(m, "Cabin", Vector3.new(4.0, 2.4, 6.2), O * CFrame.new(0, 4.2, 0.9), col, Enum.Material.SmoothPlastic)
	P(m, "Windscreen", Vector3.new(3.7, 2.0, 0.1), O * CFrame.new(0, 4.2, -2.24) * CFrame.Angles(math.rad(-12), 0, 0), Color3.fromRGB(30, 36, 42), Enum.Material.Glass, { Transparency = 0.2 })
	for sx = -1, 1, 2 do
		P(m, "SideGlass", Vector3.new(0.1, 1.6, 5.4), O * CFrame.new(sx * 2.01, 4.4, 0.9), Color3.fromRGB(30, 36, 42), Enum.Material.Glass, { Transparency = 0.25 })
		for sz = -1, 1, 2 do
			P(m, "Wheel", Vector3.new(0.9, 2.2, 2.2), O * CFrame.new(sx * 1.75, 1.1, sz * 3.2), Color3.fromRGB(24, 24, 24), Enum.Material.Rubber, { Shape = Enum.PartType.Cylinder })
		end
	end
	for sx = -1, 1, 2 do
		P(m, "Lamp", Vector3.new(0.9, 0.5, 0.1), O * CFrame.new(sx * 1.4, 2.4, -4.82), Color3.fromRGB(200, 200, 190), Enum.Material.Glass)
		P(m, "Tail", Vector3.new(0.6, 0.8, 0.1), O * CFrame.new(sx * 1.6, 2.4, 4.82), Color3.fromRGB(120, 20, 20), Enum.Material.Glass)
	end
	P(m, "Dust", Vector3.new(3.9, 0.05, 5.8), O * CFrame.new(0, 5.43, 1.0), Color3.fromRGB(150, 140, 120), Enum.Material.Sand, { Transparency = 0.4 })
	m.WorldPivot = O
	return m
end

local function trashBag(parent, pos, s)
	P(parent, "TrashBag", Vector3.new(1.6, 1.4, 1.6) * s, CFrame.new(pos + Vector3.new(0, 0.7 * s, 0)), Color3.fromRGB(40, 44, 52), Enum.Material.Plastic, { Shape = Enum.PartType.Ball, CanCollide = false })
end

local function weeds(parent, pos, n, seed)
	local r = Random.new(seed)
	for _ = 1, n do
		local o = Vector3.new(r:NextNumber(-1.2, 1.2), 0, r:NextNumber(-1.2, 1.2))
		local h = r:NextNumber(0.6, 1.6)
		P(parent, "Weed", Vector3.new(0.12, h, 0.12), CFrame.new(pos + o + Vector3.new(0, h / 2, 0)) * CFrame.Angles(r:NextNumber(-0.4, 0.4), 0, r:NextNumber(-0.4, 0.4)), Color3.fromRGB(70, 96, 52), Enum.Material.Grass)
	end
end

local function puddle(parent, pos, sx, sz)
	P(parent, "Puddle", Vector3.new(0.05, sz, sx), CFrame.new(pos + Vector3.new(0, 0.03, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(26, 30, 36), Enum.Material.Glass, {
		Shape = Enum.PartType.Cylinder, Reflectance = 0.25, Transparency = 0.1, CanCollide = false, CanQuery = false,
	})
end

local function kit(name)
	for _, f in ipairs({ "HollowKit", "HollowKit2" }) do
		local k = game.ServerStorage:FindFirstChild(f)
		local m = k and k:FindFirstChild(name)
		if m then
			return m:Clone()
		end
	end
	return nil
end

-- build --------------------------------------------------------------------------------------
function G.build(force)
	local lab = workspace:FindFirstChild("_HeroLab")
	assert(lab, "Workspace._HeroLab not found")
	local old = lab:FindFirstChild("HuntGround")
	if old and old:GetAttribute("HuntGroundVersion") == VERSION and not force then
		print("[HuntGround] already built (v" .. VERSION .. ")")
		return old
	end
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "HuntGround"
	local mk = Instance.new("Folder")
	mk.Name = "Markers"
	mk.Parent = root
	local yard = model(root, "Yard")
	local props = model(root, "Props")
	local inter = Instance.new("Folder")
	inter.Name = "Interactables"
	inter.Parent = root

	-- ground: cracked asphalt with a gravel strip along the fences
	local ASPH = Color3.fromRGB(62, 62, 64)
	P(yard, "Asphalt", Vector3.new(89.8, 0.5, 34.8), CFrame.new(115.1, Y0 - 0.25, -1274.6), ASPH, Enum.Material.Asphalt)
	P(yard, "AsphaltEast", Vector3.new(58.5, 0.5, 22), CFrame.new(130.75, Y0 - 0.25, -1303), ASPH, Enum.Material.Asphalt)
	P(yard, "AsphaltPassage", Vector3.new(4.4, 0.5, 8), CFrame.new(72.5, Y0 - 0.25, -1296), ASPH, Enum.Material.Asphalt)
	P(yard, "Gravel", Vector3.new(88, 0.06, 3), CFrame.new(115, Y0 + 0.02, -1258.8), Color3.fromRGB(96, 92, 86), Enum.Material.Pebble)
	P(yard, "Gravel", Vector3.new(3, 0.06, 54), CFrame.new(158.4, Y0 + 0.02, -1287), Color3.fromRGB(96, 92, 86), Enum.Material.Pebble)
	-- patched asphalt and cracks
	local rng = Random.new(7)
	for _ = 1, 14 do
		local x, z = rng:NextNumber(73, 156), rng:NextNumber(-1290, -1260)
		local size, yaw = Vector3.new(rng:NextNumber(3, 9), 0.04, rng:NextNumber(2, 6)), rng:NextNumber(0, 3)
		-- no patches under the containers (their walls stand on the same plane)
		if not (x > 99 and x < 155 and z > -1281 and z < -1263) then
			P(yard, "Patch", size, CFrame.new(x, Y0 + 0.015, z) * CFrame.Angles(0, yaw, 0), Color3.fromRGB(48, 48, 50), Enum.Material.Asphalt)
		end
	end
	for _ = 1, 18 do
		local x, z = rng:NextNumber(73, 156), rng:NextNumber(-1310, -1260)
		P(yard, "Crack", Vector3.new(0.12, 0.03, rng:NextNumber(2, 6)), CFrame.new(x, Y0 + 0.02, z) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), Color3.fromRGB(30, 30, 30))
	end
	for _, p in ipairs({ { 92, -1281, 5, 3 }, { 126, -1265.5, 6, 3 }, { 104, -1290, 4, 2.6 }, { 140, -1288, 6, 3 }, { 82, -1281, 4, 2.4 }, { 132, -1306, 5, 2.8 } }) do
		puddle(yard, Vector3.new(p[1], Y0, p[2]), p[3], p[4])
	end

	-- boundaries
	blockWall(yard, Vector3.new(70.6, Y0, -1284), Vector3.new(70.6, Y0, -1257.6), 7, "WestWall")
	sheetFence(yard, Vector3.new(71, Y0, -1257.3), Vector3.new(159.6, Y0, -1257.3), 8)
	blockWall(yard, Vector3.new(107.8, Y0, -1313), Vector3.new(107.8, Y0, -1296), 7, "WingWall")
	sheetFence(yard, Vector3.new(108.2, Y0, -1314.4), Vector3.new(160, Y0, -1314.4), 7)
	-- garden wall into the east wing: tall, with a low section to vault
	blockWall(yard, Vector3.new(107.4, Y0, -1295.6), Vector3.new(118, Y0, -1295.6), 7, "GardenWall")
	vaultWall(inter, "VaultGarden", Vector3.new(118, Y0, -1295.6), Vector3.new(124, Y0, -1295.6))
	blockWall(yard, Vector3.new(124, Y0, -1295.6), Vector3.new(136, Y0, -1295.6), 7, "GardenWall")

	-- warehouse backing the east side (closed vista for the yard)
	local wh = model(props, "Warehouse")
	local WX = 160
	P(wh, "Body", Vector3.new(12, 22, 58.6), CFrame.new(WX + 6, 11, -1286.6), Color3.fromRGB(120, 116, 108), Enum.Material.Concrete)
	P(wh, "Parapet", Vector3.new(12.4, 1, 59), CFrame.new(WX + 6, 22.5, -1286.6), Color3.fromRGB(100, 98, 94), Enum.Material.Concrete)
	P(wh, "Shutter", Vector3.new(0.3, 9, 9), CFrame.new(WX - 0.1, 4.5 + Y0, -1290), Color3.fromRGB(150, 152, 150), Enum.Material.DiamondPlate)
	for k = 0, 14 do
		P(wh, "Slat", Vector3.new(0.35, 0.08, 9), CFrame.new(WX - 0.15, Y0 + 0.4 + k * 0.6, -1290), Color3.fromRGB(110, 112, 110), Enum.Material.Metal, { CanCollide = false })
	end
	P(wh, "ShutterBox", Vector3.new(1.2, 1.2, 9.6), CFrame.new(WX - 0.5, Y0 + 9.6, -1290), Color3.fromRGB(90, 92, 94), Enum.Material.Metal)
	P(wh, "Door", Vector3.new(0.2, 7, 3.6), CFrame.new(WX - 0.1, Y0 + 3.5, -1276), Color3.fromRGB(70, 84, 92), Enum.Material.Metal)
	local bulb = P(wh, "CageLamp", Vector3.new(0.7, 0.7, 0.7), CFrame.new(WX - 0.6, Y0 + 8.4, -1276), Color3.fromRGB(255, 214, 150), Enum.Material.Neon)
	CS:AddTag(bulb, "HollowNeon")
	CS:AddTag(bulb, "HollowFlicker")
	light(bulb, "PointLight", Color3.fromRGB(255, 190, 120), 16, 1.1)
	for _, z in ipairs({ -1308, -1266, -1300 }) do
		P(wh, "Window", Vector3.new(0.2, 3, 5), CFrame.new(WX - 0.1, 14, z), Color3.fromRGB(26, 30, 34), Enum.Material.Glass)
	end
	for _, z in ipairs({ -1298, -1270 }) do
		P(wh, "Drainpipe", Vector3.new(0.6, 22, 0.6), CFrame.new(WX - 0.4, 11, z), Color3.fromRGB(150, 150, 146), Enum.Material.SmoothPlastic)
	end
	local sign = P(wh, "PaintedSign", Vector3.new(0.05, 2.4, 9), CFrame.new(WX - 0.04, 12, -1290), Color3.fromRGB(120, 116, 108), Enum.Material.SmoothPlastic, { Transparency = 1 })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Left
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 30
	local st = Instance.new("TextLabel")
	st.Size = UDim2.fromScale(1, 1)
	st.BackgroundTransparency = 1
	st.Text = "資材置場  関係者以外立入禁止"
	st.Font = Enum.Font.Antique
	st.TextScaled = true
	st.TextColor3 = Color3.fromRGB(60, 56, 52)
	st.Parent = sg
	sg.Parent = sign

	-- containers (container loop) and the short wall west of them
	container(props, "ContainerA", CFrame.new(114, Y0, -1272), Color3.fromRGB(150, 70, 52), nil)
	local cb = container(props, "ContainerB", CFrame.new(140, Y0, -1272), Color3.fromRGB(60, 92, 120), "E")
	hide(inter, cb, CFrame.new(146.5, Y0 + 3, -1271) * CFrame.Angles(0, math.rad(90), 0), CFrame.new(152.6, Y0 + 2.5, -1272), "Container")
	blockWall(yard, Vector3.new(98, Y0, -1279), Vector3.new(98, Y0, -1266), 7, "ShortWall")
	vaultWall(inter, "VaultLot", Vector3.new(98, Y0, -1266), Vector3.new(98, Y0, -1257.7))

	-- jungle gym: L of tall walls with a low window
	blockWall(yard, Vector3.new(106, Y0, -1284), Vector3.new(112, Y0, -1284), 7.5, "GymWall")
	vaultWall(inter, "VaultGym", Vector3.new(112, Y0, -1284), Vector3.new(117, Y0, -1284))
	blockWall(yard, Vector3.new(117, Y0, -1284), Vector3.new(123, Y0, -1284), 7.5, "GymWall")
	blockWall(yard, Vector3.new(123.4, Y0, -1291), Vector3.new(123.4, Y0, -1277), 7.5, "GymWall")

	-- barriers: side passage, both container gaps, east-wing passage
	barrier(inter, "BarrierPassage", Vector3.new(68.4, Y0, -1296), Vector3.new(1, 0, 0), 74.6 - 68.4)
	barrier(inter, "BarrierGapEast", Vector3.new(124, Y0, -1272), Vector3.new(1, 0, 0), 6)
	barrier(inter, "BarrierGapWest", Vector3.new(98.4, Y0, -1272), Vector3.new(1, 0, 0), 104 - 98.4)
	barrier(inter, "BarrierWing", Vector3.new(107.4, Y0, -1305), Vector3.new(-1, 0, 0), 107.4 - 101.4)

	-- coin lot: two kei cars, stoppers, lines, a pay machine with a cold light
	local lot = model(props, "CoinLot")
	keiCar(lot, CFrame.new(77, Y0, -1273) * CFrame.Angles(0, math.rad(180), 0), Color3.fromRGB(206, 204, 196))
	keiCar(lot, CFrame.new(89.2, Y0, -1274.5) * CFrame.Angles(0, math.rad(172), 0), Color3.fromRGB(96, 120, 134))
	for k, x in ipairs({ 71.4, 82.8, 94.4 }) do
		P(lot, "Line", Vector3.new(0.3, 0.03, 12), CFrame.new(x, Y0 + 0.02, -1273), Color3.fromRGB(220, 220, 210), Enum.Material.SmoothPlastic)
		if k < 3 then
			P(lot, "Stopper", Vector3.new(4, 0.5, 0.6), CFrame.new(x + 5.8, Y0 + 0.25, -1278.6), Color3.fromRGB(230, 200, 40), Enum.Material.Concrete)
		end
	end
	local pay = P(lot, "PayMachine", Vector3.new(1.6, 4.4, 1.2), CFrame.new(95.4, Y0 + 2.2, -1276.5), Color3.fromRGB(220, 222, 220), Enum.Material.SmoothPlastic)
	local screen = P(lot, "PayScreen", Vector3.new(1.0, 0.8, 0.05), CFrame.new(95.4, Y0 + 3.2, -1277.13), Color3.fromRGB(170, 220, 255), Enum.Material.Neon)
	CS:AddTag(screen, "HollowNeon")
	light(screen, "SurfaceLight", Color3.fromRGB(190, 220, 255), 10, 0.7, Enum.NormalId.Front)
	local pSign = P(lot, "LotSign", Vector3.new(2.6, 2.6, 0.2), CFrame.new(95.4, Y0 + 7, -1276.5), Color3.fromRGB(240, 240, 236), Enum.Material.SmoothPlastic)
	P(lot, "LotPole", Vector3.new(0.25, 5.6, 0.25), CFrame.new(95.4, Y0 + 2.8, -1275.8), STEEL, Enum.Material.Metal)
	local pg = Instance.new("SurfaceGui")
	pg.Face = Enum.NormalId.Front
	pg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	pg.PixelsPerStud = 40
	local pt = Instance.new("TextLabel")
	pt.Size = UDim2.fromScale(1, 1)
	pt.BackgroundColor3 = Color3.fromRGB(30, 80, 170)
	pt.Text = "P"
	pt.Font = Enum.Font.GothamBlack
	pt.TextScaled = true
	pt.TextColor3 = Color3.new(1, 1, 1)
	pt.Parent = pg
	pg.Parent = pSign
	_ = pay

	-- steel shed (hide) in the north-west corner
	local shed = model(props, "Shed")
	local SO = CFrame.new(73.8, Y0, -1260)
	P(shed, "Back", Vector3.new(4.6, 6.6, 0.2), SO * CFrame.new(0, 3.3, 1.5), Color3.fromRGB(190, 192, 186), Enum.Material.Metal)
	for sx = -1, 1, 2 do
		P(shed, "Side", Vector3.new(0.2, 6.6, 3.2), SO * CFrame.new(sx * 2.3, 3.3, 0), Color3.fromRGB(190, 192, 186), Enum.Material.Metal)
	end
	P(shed, "Roof", Vector3.new(5, 0.25, 3.8), SO * CFrame.new(0, 6.75, 0) * CFrame.Angles(math.rad(6), 0, 0), Color3.fromRGB(120, 140, 128), Enum.Material.Metal)
	P(shed, "DoorL", Vector3.new(2.3, 6.2, 0.12), SO * CFrame.new(-1.15, 3.2, -1.55), Color3.fromRGB(176, 180, 172), Enum.Material.Metal)
	P(shed, "DoorR", Vector3.new(2.3, 6.2, 0.12), SO * CFrame.new(1.5, 3.2, -1.7), Color3.fromRGB(170, 174, 166), Enum.Material.Metal, { CanCollide = false })
	P(shed, "Rust", Vector3.new(4.6, 0.7, 0.14), SO * CFrame.new(0, 0.4, -1.58), RUST, Enum.Material.CorrodedMetal)
	hide(inter, shed, SO * CFrame.new(0.2, 3, 0.2) * CFrame.Angles(0, math.rad(180), 0), SO * CFrame.new(0.8, 2.5, -3.8), "Shed")

	-- tarp tent over a pallet stack in the east wing (hide)
	local tent = model(props, "TarpTent")
	local TO = CFrame.new(150, Y0, -1305) * CFrame.Angles(0, math.rad(20), 0)
	local TARP = Color3.fromRGB(44, 92, 160)
	P(tent, "PalletStack", Vector3.new(4.4, 1.6, 3.8), TO * CFrame.new(2.6, 0.8, 0.4), Color3.fromRGB(140, 112, 80), Enum.Material.WoodPlanks)
	P(tent, "TarpL", Vector3.new(0.15, 4.6, 6), TO * CFrame.new(-1.2, 2.1, 0) * CFrame.Angles(0, 0, math.rad(-28)), TARP, Enum.Material.Fabric)
	P(tent, "TarpR", Vector3.new(0.15, 4.6, 6), TO * CFrame.new(1.2, 2.1, 0) * CFrame.Angles(0, 0, math.rad(28)), TARP, Enum.Material.Fabric)
	P(tent, "TarpBack", Vector3.new(4.8, 4.0, 0.15), TO * CFrame.new(0, 2.0, 3), TARP, Enum.Material.Fabric)
	P(tent, "TarpFlap", Vector3.new(2.4, 3.8, 0.15), TO * CFrame.new(-0.9, 1.9, -3) * CFrame.Angles(0, math.rad(12), 0), TARP:Lerp(Color3.new(0, 0, 0), 0.15), Enum.Material.Fabric)
	P(tent, "TarpFlap", Vector3.new(2.4, 3.8, 0.15), TO * CFrame.new(1.0, 1.9, -3.1) * CFrame.Angles(0, math.rad(-8), 0), TARP:Lerp(Color3.new(0, 0, 0), 0.15), Enum.Material.Fabric)
	for k = 0, 3 do
		P(tent, "Brick", Vector3.new(0.9, 0.5, 0.5), TO * CFrame.new(-2.4 + k * 1.6, 0.25, -3.2 + (k % 2) * 6.3), Color3.fromRGB(150, 70, 56), Enum.Material.Brick)
	end
	hide(inter, tent, TO * CFrame.new(0, 2.8, 0.6) * CFrame.Angles(0, math.rad(180), 0), TO * CFrame.new(0, 2.5, -4.6), "Tarp")

	-- the Butcher's larder: an A-frame gantry with wrapped bundles on meat hooks
	local lar = model(props, "Larder")
	local LO = CFrame.new(88, Y0, -1261.2)
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			P(lar, "Leg", Vector3.new(0.4, 10, 0.4), LO * CFrame.new(sx * 5.2, 4.9, sz * 1.0) * CFrame.Angles(math.rad(sz * 11), 0, 0), RUST, Enum.Material.CorrodedMetal)
		end
	end
	P(lar, "Beam", Vector3.new(11.4, 0.5, 0.5), LO * CFrame.new(0, 9.8, 0), RUST, Enum.Material.CorrodedMetal)
	for k, x in ipairs({ -3, -0.6, 2.4 }) do
		local len = 2.2 + k * 0.5
		P(lar, "Chain", Vector3.new(0.12, len, 0.12), LO * CFrame.new(x, 9.55 - len / 2, 0), STEEL, Enum.Material.Metal)
		local top = 9.55 - len
		P(lar, "Hook", Vector3.new(0.12, 0.6, 0.12), LO * CFrame.new(x, top - 0.3, 0.12), Color3.fromRGB(140, 136, 130), Enum.Material.Metal)
		P(lar, "Bundle", Vector3.new(1.7, 4.2, 1.4), LO * CFrame.new(x, top - 2.6, 0) * CFrame.Angles(0, k * 0.5, math.rad(4)), Color3.fromRGB(70, 74, 62), Enum.Material.Fabric)
		P(lar, "Rope", Vector3.new(1.8, 0.18, 1.5), LO * CFrame.new(x, top - 1.6, 0) * CFrame.Angles(0, k * 0.5, 0), Color3.fromRGB(150, 130, 90), Enum.Material.Fabric)
		P(lar, "Stain", Vector3.new(0.04, 1.6, 1.6), LO * CFrame.new(x, 0.02, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(56, 8, 10), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder, CanCollide = false })
	end
	local scraps = P(lar, "Scraps", Vector3.new(3.4, 1.0, 1.8), LO * CFrame.new(1.2, 0.5, -2.2) * CFrame.Angles(0, 0.4, 0), Color3.fromRGB(64, 68, 58), Enum.Material.Fabric)
	P(lar, "ScrapsStain", Vector3.new(0.04, 3.4, 4.2), LO * CFrame.new(1.2, 0.03, -2.2) * CFrame.Angles(0, 0.4, math.rad(90)), Color3.fromRGB(56, 8, 10), Enum.Material.Glass, { Shape = Enum.PartType.Cylinder, CanCollide = false, Transparency = 0.1 })
	local flies = Instance.new("ParticleEmitter")
	flies.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	flies.Color = ColorSequence.new(Color3.fromRGB(20, 20, 20))
	flies.LightInfluence = 1
	flies.Size = NumberSequence.new(0.12)
	flies.Rate = 6
	flies.Lifetime = NumberRange.new(1.5, 3)
	flies.Speed = NumberRange.new(1, 2.5)
	flies.SpreadAngle = Vector2.new(180, 180)
	flies.Parent = scraps

	-- the escape: a steel maintenance stair along the fence up to a platform by the tracks
	local stair = model(props, "EscapeStair")
	local SX0, SX1, SZ, TOP = 118, 148, -1260, 23
	local steps = math.floor((TOP - Y0) / 0.6 + 0.5)
	local sr = (TOP - Y0) / steps
	local run = (SX1 - SX0) / steps
	for i = 1, steps do
		local x = SX0 + (i - 0.5) * run
		P(stair, "Tread", Vector3.new(run + 0.05, 0.3, 4.6), CFrame.new(x, Y0 + sr * i - 0.15, SZ), Color3.fromRGB(96, 100, 104), Enum.Material.DiamondPlate, { CanCollide = true, CastShadow = true })
	end
	-- stringers and a ramp collider under the treads so it climbs cleanly
	local slope = math.atan2(TOP - Y0, SX1 - SX0)
	local slen = math.sqrt((TOP - Y0) ^ 2 + (SX1 - SX0) ^ 2)
	for sz = -1, 1, 2 do
		P(stair, "Stringer", Vector3.new(slen, 1.0, 0.3), CFrame.new((SX0 + SX1) / 2, (Y0 + TOP) / 2 - 0.5, SZ + sz * 2.45) * CFrame.Angles(0, 0, slope), STEEL, Enum.Material.Metal)
		P(stair, "Handrail", Vector3.new(slen, 0.2, 0.2), CFrame.new((SX0 + SX1) / 2, (Y0 + TOP) / 2 + 3.0, SZ + sz * 2.45) * CFrame.Angles(0, 0, slope), Color3.fromRGB(200, 170, 40), Enum.Material.Metal)
		for k = 1, 5 do
			local t = k / 6
			P(stair, "Baluster", Vector3.new(0.15, 3.2, 0.15), CFrame.new(SX0 + t * (SX1 - SX0), Y0 + t * (TOP - Y0) + 1.6, SZ + sz * 2.45), STEEL, Enum.Material.Metal)
		end
	end
	for k = 1, 3 do
		local t = k / 4
		P(stair, "Column", Vector3.new(0.6, Y0 + t * (TOP - Y0), 0.6), CFrame.new(SX0 + t * (SX1 - SX0), (Y0 + t * (TOP - Y0)) / 2, SZ - 2.2), STEEL, Enum.Material.Metal)
	end
	-- platform
	P(stair, "Platform", Vector3.new(10.1, 0.6, 9.6), CFrame.new(153.05, TOP - 0.3, -1262.2), Color3.fromRGB(96, 100, 104), Enum.Material.DiamondPlate)
	-- bridge plate through the gap in the railway parapet (x 146..152) onto the south walkway
	P(stair, "Bridge", Vector3.new(3.4, 0.3, 0.65), CFrame.new(150.1, TOP, -1257.075), Color3.fromRGB(96, 100, 104), Enum.Material.DiamondPlate)
	for _, c in ipairs({ { 148.6, -1266.4 }, { 157.5, -1266.4 }, { 148.6, -1258 }, { 157.5, -1258 } }) do
		P(stair, "Leg", Vector3.new(0.8, TOP, 0.8), CFrame.new(c[1], TOP / 2, c[2]), STEEL, Enum.Material.Metal)
	end
	P(stair, "Rail", Vector3.new(10.1, 0.2, 0.2), CFrame.new(153.05, TOP + 3, -1266.9), Color3.fromRGB(200, 170, 40), Enum.Material.Metal)
	P(stair, "Rail", Vector3.new(0.2, 0.2, 9.6), CFrame.new(158.0, TOP + 3, -1262.2), Color3.fromRGB(200, 170, 40), Enum.Material.Metal)
	P(stair, "Kick", Vector3.new(10.06, 3, 0.1), CFrame.new(153.05, TOP + 1.5, -1266.9), STEEL, Enum.Material.Metal, { Transparency = 0.6 })
	P(stair, "Kick", Vector3.new(0.1, 3, 9.56), CFrame.new(158.0, TOP + 1.5, -1262.2), STEEL, Enum.Material.Metal, { Transparency = 0.6 })
	local sigPost = P(stair, "SignalPost", Vector3.new(0.3, 4.2, 0.3), CFrame.new(157.3, TOP + 2.1, -1258), STEEL, Enum.Material.Metal)
	_ = sigPost
	local sig = P(stair, "SignalLamp", Vector3.new(0.6, 0.6, 0.6), CFrame.new(157.3, TOP + 4.4, -1258), Color3.fromRGB(255, 40, 30), Enum.Material.Neon, { Shape = Enum.PartType.Ball })
	CS:AddTag(sig, "HollowNeon")
	light(sig, "PointLight", Color3.fromRGB(255, 50, 40), 18, 1.4)
	local notice = P(stair, "Notice", Vector3.new(2.4, 1.6, 0.1), CFrame.new(SX0 + 1, Y0 + 4.5, SZ - 2.55), Color3.fromRGB(240, 236, 220), Enum.Material.SmoothPlastic)
	local ng = Instance.new("SurfaceGui")
	ng.Face = Enum.NormalId.Front
	ng.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	ng.PixelsPerStud = 50
	local nt = Instance.new("TextLabel")
	nt.Size = UDim2.fromScale(1, 1)
	nt.BackgroundTransparency = 1
	nt.Text = "保線用通路\n立入禁止"
	nt.Font = Enum.Font.GothamBold
	nt.TextScaled = true
	nt.TextColor3 = Color3.fromRGB(180, 30, 30)
	nt.Parent = ng
	ng.Parent = notice

	-- one sodium flood on a pole: the only real light in the yard (flickers)
	local pole = model(props, "FloodPole")
	P(pole, "Pole", Vector3.new(0.6, 16, 0.6), CFrame.new(104.5, 8 + Y0, -1279), STEEL, Enum.Material.Metal)
	P(pole, "Arm", Vector3.new(3, 0.3, 0.3), CFrame.new(106, 15.8 + Y0, -1279), STEEL, Enum.Material.Metal)
	local flood = P(pole, "Flood", Vector3.new(1.2, 0.5, 1.6), CFrame.new(107.4, 15.5 + Y0, -1279) * CFrame.Angles(0, 0, math.rad(-20)), Color3.fromRGB(255, 176, 90), Enum.Material.Neon)
	CS:AddTag(flood, "HollowNeon")
	CS:AddTag(flood, "HollowFlicker")
	local fl = light(flood, "SpotLight", Color3.fromRGB(255, 166, 80), 46, 2.2, Enum.NormalId.Bottom)
	fl.Angle = 110

	-- vending machine against the warehouse (cold light in a dark corner)
	local vm = kit("VendingMachine")
	if vm then
		local pos = Vector3.new(158.2, Y0, -1282.5)
		vm:PivotTo(face(pos, Vector3.new(-1, 0, 0)))
		vm.Parent = props
	end
	local pole2 = kit("UtilityPole")
	if pole2 then
		pole2:PivotTo(face(Vector3.new(101, Y0, -1259.2), Vector3.new(0, 0, -1)))
		pole2.Parent = props
	end
	for i, p in ipairs({ { 78.6, -1259.4, 90 }, { 80.8, -1259.2, 80 } }) do
		local b = kit("Bicycle")
		if b then
			b:PivotTo(CFrame.new(p[1], Y0, p[2]) * CFrame.Angles(0, math.rad(p[3] + i * 4), 0))
			b.Parent = props
		end
	end
	local junk = model(props, "Junk")
	for _, p in ipairs({ { 69.6, -1290, 1 }, { 70.4, -1288.6, 0.8 }, { 99, -1276, 1.1 }, { 126, -1290, 0.9 }, { 157.6, -1296, 1 }, { 156.8, -1294.6, 0.8 }, { 110, -1259.6, 1 } }) do
		trashBag(junk, Vector3.new(p[1], Y0, p[2]), p[3])
	end
	for i, p in ipairs({ { 71.8, -1280 }, { 71.8, -1268 }, { 97.4, -1260 }, { 112, -1259 }, { 159, -1312 }, { 108.6, -1300 }, { 159.2, -1262 } }) do
		weeds(junk, Vector3.new(p[1], Y0, p[2]), 6, i)
	end
	for k = 0, 2 do
		P(junk, "Crate", Vector3.new(2, 1.4, 1.6), CFrame.new(126.4 + (k % 2) * 0.2, Y0 + 0.7 + k * 1.4, -1293.6) * CFrame.Angles(0, k * 0.2, 0), Color3.fromRGB(220, 180, 40), Enum.Material.Plastic)
	end

	-- the victim's beer crate + seat in the shrine alley (alley paving top ~0.8)
	local seatCrate = P(props, "BeerCrate", Vector3.new(2, 1.4, 1.6), CFrame.new(86.7, 0.83 + 0.7, -1297), Color3.fromRGB(220, 180, 40), Enum.Material.Plastic)
	_ = seatCrate
	local seat = Instance.new("Seat")
	seat.Name = "VictimSeat"
	seat.Size = Vector3.new(1.8, 0.2, 1.4)
	seat.CFrame = face(Vector3.new(86.7, 0.8 + 1.5, -1297), Vector3.new(0.35, 0, -1).Unit)
	seat.Transparency = 1
	seat.Anchored = true
	seat.CanCollide = false
	seat.CanTouch = true
	seat.Disabled = true
	seat.Parent = mk
	P(props, "Skewers", Vector3.new(0.9, 0.3, 0.5), CFrame.new(87.9, 0.95, -1297.6), Color3.fromRGB(240, 240, 236), Enum.Material.Plastic)
	P(props, "CanBeer", Vector3.new(0.3, 0.5, 0.3), CFrame.new(85.9, 1.05, -1298.1), Color3.fromRGB(200, 200, 205), Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })

	-- markers ----------------------------------------------------------------------------
	marker(mk, "ButcherAlley", face(Vector3.new(88, 0.9, -1321.5), Vector3.new(0, 0, 1)))
	marker(mk, "ButcherDrop", face(Vector3.new(82.5, 23.5, -1266.5), Vector3.new(0.6, 0, 1)))
	marker(mk, "Larder", CFrame.new(89.2, Y0 + 1.2, -1263.4), Vector3.new(3, 2, 2))
	marker(mk, "EscapeZone", CFrame.new(153.05, TOP + 2, -1262.2), Vector3.new(9.5, 4, 9.6))
	marker(mk, "CaughtRespawn", face(Vector3.new(66, 1, -1304), Vector3.new(1, 0, 0)))
	marker(mk, "GiveUp", CFrame.new(156, Y0, -1300))
	for i, p in ipairs({ { 66, -1306 }, { 71, -1313.5 }, { 77.5, -1324 }, { 86, -1325 }, { 88, -1316 }, { 88, -1304 } }) do
		marker(mk, "Scent" .. i, CFrame.new(p[1], 1.4, p[2]))
	end
	for i, p in ipairs({ { 88.5, -1286 }, { 83.5, -1280 }, { 83, -1267.5 } }) do
		marker(mk, "LarderScent" .. i, CFrame.new(p[1], 1.4, p[2]))
	end
	for i, p in ipairs({ { 88.6, -1318 }, { 82, -1325 }, { 70, -1327 }, { 52, -1330 } }) do
		marker(mk, "VictimExit" .. i, CFrame.new(p[1], 1, p[2]))
	end

	root:SetAttribute("HuntGroundVersion", VERSION)
	root.Parent = lab
	print("[HuntGround] built v" .. VERSION)
	return root
end

return G
