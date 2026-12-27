-- HollowApartment: the prologue apartment block "Corpo Kirino" (コーポ霧野) and the player's unit 302.
-- Run in Studio (command bar):
--   require(game.ServerStorage.HollowApartment:Clone()).build()            -- skips if already built
--   require(game.ServerStorage.HollowApartment:Clone()).build({ rebuild = true })
-- Then run HollowZFight on workspace._HeroLab.Prologue.Apartment until it reports 0 pairs.
--
-- Where: the empty north-side lot of the hero street in _HeroLab (world x 34..68, z -1300..-1269).
-- A 4-storey RC "apaato": open-air corridor (外廊下) on the street side, steel switchback stair on the
-- east side, balconies at the back facing the elevated railway (HollowRailway, z -1256..-1230).
-- Unit 302 (3rd floor, east) is the only furnished interior: a cramped 1K where the prologue starts.
--
-- Origin O = front-bottom-centre (world 48, 0.8, -1300). Local +Z runs from the street (front) to the
-- tracks (back); local -Z faces the street, +X is the building's right-hand (east) side.
-- Scale: 1 stud ~ 0.35 m. Ground storey 10.6, upper storeys 9 (3.15 m), interior ceiling ~2.7 m.
-- Self-lit parts are tagged for HollowDayNight (HollowNeon / HollowNightLight); lamps that flicker are
-- tagged HollowFlicker (AtmosphereController). Interactables carry a ProximityPrompt + "Interact" attribute.
local A = {}
local M = Enum.Material
local CS = game:GetService("CollectionService")

local C = {
	TILE = Color3.fromRGB(201, 192, 177),     -- pale beige mosaic tile
	TILE2 = Color3.fromRGB(116, 92, 76),      -- brown accent tile (end fins, ground floor)
	CONC = Color3.fromRGB(160, 158, 152),
	EDGE = Color3.fromRGB(184, 182, 176),     -- slab edge bands
	STEEL = Color3.fromRGB(64, 60, 57),       -- stair paint, dark brown grey
	DOOR = Color3.fromRGB(78, 88, 86),
	FROST = Color3.fromRGB(196, 204, 206),
	GLASS = Color3.fromRGB(110, 128, 138),
	ALU = Color3.fromRGB(166, 168, 170),
	DARK = Color3.fromRGB(26, 26, 28),
	PLASTER = Color3.fromRGB(222, 218, 208),     -- cloth wallpaper (Fabric reads as vinyl wallpaper)
	CEIL = Color3.fromRGB(232, 230, 224),
	WOOD = Color3.fromRGB(132, 98, 70),
	GENKAN = Color3.fromRGB(96, 94, 90),
	CURTAIN = Color3.fromRGB(150, 140, 120),
	LIT = Color3.fromRGB(176, 128, 84),       -- lit curtain glow (Neon at night)
	LITCOOL = Color3.fromRGB(120, 140, 170),  -- TV-blue lit window
	WHITE = Color3.fromRGB(232, 232, 228),
}
local FL = { 0.4, 11, 20, 29 }   -- floor (slab top) of ground, 2F, 3F, 4F
local ROOF = 38
local W2 = 14                    -- half width
local ZF, ZB = 4.5, 27           -- front wall outer face, rear wall outer face
local ZBAL = 30.5                -- balcony edge
-- The building is laid out in the numbers above, then grown as a whole: the player found the
-- 1:1 version far too small next to the 80-stud towers and in third person. 1.40 is the most the
-- lot allows (railway parapet behind at z -1256.6, zakkyo rear stair west at x 18.5, hunt area east
-- at x 68). The bar tower that stood on x 16..28 is parked in ServerStorage._Parked.
A.SCALE = 1.40
A.PLACE = CFrame.new(38.7, 0.8, -1300)   -- final front-bottom-centre after scaling
A.APRON = { x0 = 18.6, x1 = 67.5, z0 = -1300, z1 = -1257 }

function A.build(opts)
	opts = opts or {}
	local lab = workspace:FindFirstChild("_HeroLab")
	assert(lab, "HollowApartment: workspace._HeroLab not found")
	local root = lab:FindFirstChild("Prologue")
	if not root then
		root = Instance.new("Folder"); root.Name = "Prologue"; root.Parent = lab
	end
	local old = root:FindFirstChild("Apartment")
	if old then
		if not opts.rebuild then return old end
		old:Destroy()
	end
	local O = CFrame.new(48, 0.8, -1300)
	local rng = Random.new(302)

	local model = Instance.new("Model"); model.Name = "Apartment"
	local function folder(name)
		local f = Instance.new("Folder"); f.Name = name; f.Parent = model; return f
	end
	local SHELL, FACADE, STAIR, UNIT, PROPS, MARK =
		folder("Shell"), folder("Facade"), folder("Stair"), folder("Unit302"), folder("Props"), folder("Markers")

	local function P(parent, name, size, cf, col, mat, props)
		local p = Instance.new("Part")
		p.Name = name; p.Anchored = true; p.Size = size
		p.CFrame = O * cf
		p.Color = col; p.Material = mat or M.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
		if props then for k, v in pairs(props) do p[k] = v end end
		p.Parent = parent
		return p
	end
	-- axis-aligned box from two local corners
	local function box(parent, name, x0, y0, z0, x1, y1, z1, col, mat, props)
		local sx, sy, sz = math.abs(x1 - x0), math.abs(y1 - y0), math.abs(z1 - z0)
		if sx < 0.01 or sy < 0.01 or sz < 0.01 then return nil end
		return P(parent, name, Vector3.new(sx, sy, sz), CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), col, mat, props)
	end
	-- beam between two local points (w across, h up)
	local function beam(parent, name, a, b, w, h, col, mat)
		local mid = (a + b) / 2
		return P(parent, name, Vector3.new(w, h, (b - a).Magnitude), CFrame.lookAt(mid, b), col, mat)
	end
	local function cyl(parent, name, len, dia, cf, col, mat)
		local p = P(parent, name, Vector3.new(len, dia, dia), cf, col, mat)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	-- wall along X (constant z0..z1) with rectangular holes {x0, x1, y0, y1}
	local function wallX(parent, name, x0, x1, y0, y1, z0, z1, holes, col, mat)
		table.sort(holes, function(a, b) return a[1] < b[1] end)
		local x = x0
		for _, h in ipairs(holes) do
			if h[1] > x then box(parent, name, x, y0, z0, h[1], y1, z1, col, mat) end
			if h[3] > y0 then box(parent, name, h[1], y0, z0, h[2], h[3], z1, col, mat) end
			if h[4] < y1 then box(parent, name, h[1], h[4], z0, h[2], y1, z1, col, mat) end
			x = h[2]
		end
		if x < x1 then box(parent, name, x, y0, z0, x1, y1, z1, col, mat) end
	end
	local function text(part, face, str, col, bg, font, pps)
		local g = Instance.new("SurfaceGui")
		g.Face = face; g.LightInfluence = 1
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; g.PixelsPerStud = pps or 40
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = bg and 0 or 1
		if bg then t.BackgroundColor3 = bg end
		t.Text = str; t.TextColor3 = col; t.TextScaled = true
		t.Font = font or Enum.Font.GothamBold
		t.Parent = g; g.Parent = part
		return g
	end
	local function light(cls, parent, props, tags)
		local l = Instance.new(cls)
		for k, v in pairs(props) do l[k] = v end
		l.Parent = parent
		for _, t in ipairs(tags or {}) do CS:AddTag(l, t) end
		return l
	end
	local function kit(folderName, name, cf, parent)
		local src = game.ServerStorage:FindFirstChild(folderName)
		src = src and src:FindFirstChild(name)
		if not src then return nil end
		local m = src:Clone()
		m:PivotTo(O * cf)
		m.Parent = parent or PROPS
		return m
	end
	local function marker(name, cf, size)
		local p = P(MARK, name, size or Vector3.new(1, 1, 1), cf, C.WHITE, M.SmoothPlastic,
			{ Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
		return p
	end

	---------------------------------------------------------------- lot apron
	-- concrete apron so the lot sits flush with the sidewalk (sidewalk top = world 0.8)
	P(SHELL, "LotApron", Vector3.new(39, 0.9, 44), CFrame.new(2.75, -0.45, 22), Color3.fromRGB(118, 116, 112), M.Concrete)
	-- ground-floor plinth band (dark tile)
	---------------------------------------------------------------- slabs
	box(SHELL, "GroundSlab", -W2, 0, ZF, W2, FL[1], ZB, C.CONC, M.Concrete)
	box(SHELL, "GroundCorridor", -W2, 0, 0, W2, 0.25, ZF, Color3.fromRGB(128, 126, 122), M.Concrete)
	for i = 2, 4 do
		local y = FL[i]
		box(SHELL, "Slab", -W2 - 0.2, y - 1, -0.2, W2 + 0.2, y, ZBAL + 0.2, C.EDGE, M.Concrete)
		-- corridor + balcony floor finish (non-slip sheet), inset so it never shares a face with the slab
		box(SHELL, "CorridorSheet", -W2 + 0.55, y, 0.45, W2, y + 0.05, ZF - 0.05, Color3.fromRGB(92, 98, 96), M.Fabric)
		box(SHELL, "BalconyFloor", -W2 + 0.55, y, ZB + 0.05, W2 - 0.55, y + 0.05, ZBAL - 0.45, Color3.fromRGB(120, 118, 114), M.Concrete)
	end
	box(SHELL, "RoofSlab", -W2 - 0.2, ROOF - 1, -0.2, W2 + 0.2, ROOF, ZBAL + 0.2, C.EDGE, M.Concrete)
	box(SHELL, "RoofSheet", -W2 + 0.6, ROOF, 0.6, W2 - 0.6, ROOF + 0.05, ZBAL - 0.6, Color3.fromRGB(96, 104, 98), M.Slate)
	-- roof parapet
	box(SHELL, "Parapet", -W2 - 0.2, ROOF, -0.2, W2 + 0.2, ROOF + 1.6, 0.4, C.TILE, M.Concrete)
	box(SHELL, "Parapet", -W2 - 0.2, ROOF, ZBAL - 0.4, W2 + 0.2, ROOF + 1.6, ZBAL + 0.2, C.TILE, M.Concrete)
	box(SHELL, "Parapet", -W2 - 0.2, ROOF, 0.4, -W2 + 0.4, ROOF + 1.6, ZBAL - 0.4, C.TILE, M.Concrete)
	box(SHELL, "Parapet", W2 - 0.4, ROOF, 0.4, W2 + 0.2, ROOF + 1.6, ZBAL - 0.4, C.TILE, M.Concrete)
	box(SHELL, "Coping", -W2 - 0.3, ROOF + 1.6, -0.3, W2 + 0.3, ROOF + 1.8, ZBAL + 0.3, C.ALU, M.Metal)

	---------------------------------------------------------------- walls
	-- unit layout per floor: west unit x -14..0, east unit x 0..14
	local units = {
		{ x0 = -W2, x1 = 0, door = { -4.6, -1.6 }, win = { -10.6, -7.1 }, rear = { -11.2, -2.8 } },
		{ x0 = 0, x1 = W2, door = { 1.6, 4.6 }, win = { 8.6, 12.1 }, rear = { 2.8, 11.2 } },
	}
	for i = 1, 4 do
		local y0, y1 = FL[i], (i < 4) and FL[i + 1] - 1 or ROOF - 1
		local frontHoles, rearHoles = {}, {}
		for _, u in ipairs(units) do
			table.insert(frontHoles, { u.door[1], u.door[2], y0, y0 + 6.8 })
			table.insert(frontHoles, { u.win[1], u.win[2], y0 + 3.4, y0 + 6.0 })
			if i == 1 then
				table.insert(rearHoles, { u.rear[1] + 1, u.rear[2] - 1, y0 + 2.8, y0 + 6.6 })
			else
				table.insert(rearHoles, { u.rear[1], u.rear[2], y0, y0 + 6.9 })
			end
		end
		-- structural walls
		wallX(SHELL, "FrontWall", -W2 + 0.5, W2 - 0.5, y0, y1, ZF, ZF + 0.5, frontHoles, C.CONC, M.Concrete)
		wallX(SHELL, "RearWall", -W2 + 0.5, W2 - 0.5, y0, y1, ZB - 0.5, ZB, rearHoles, C.CONC, M.Concrete)
		-- exterior cladding (tile) on corridor and balcony faces
		local fh, rh = {}, {}
		for _, h in ipairs(frontHoles) do table.insert(fh, { h[1], h[2], h[3], h[4] }) end
		for _, h in ipairs(rearHoles) do table.insert(rh, { h[1], h[2], h[3], h[4] }) end
		wallX(FACADE, "FrontTile", -W2 + 0.5, W2, y0 + 0.05, y1, ZF - 0.12, ZF, fh, i == 1 and C.TILE2 or C.TILE, M.CeramicTiles)
		wallX(FACADE, "RearTile", -W2 + 0.5, W2 - 0.5, y0 + 0.05, y1, ZB, ZB + 0.12, rh, i == 1 and C.TILE2 or C.TILE, M.CeramicTiles)
		-- party wall
		box(SHELL, "PartyWall", -0.25, y0, ZF + 0.5, 0.25, y1, ZB - 0.5, C.CONC, M.Concrete)
	end
	-- side walls: full height, both sides; west wall also closes the corridor and balcony ends
	box(SHELL, "WestWall", -W2, 0, 0, -W2 + 0.5, ROOF - 1, ZBAL, C.CONC, M.Concrete)
	box(SHELL, "EastWall", W2 - 0.5, 0, ZF, W2, ROOF - 1, ZB, C.CONC, M.Concrete)
	box(SHELL, "EastFin", W2 - 0.5, FL[2] - 1, ZB, W2, ROOF - 1, ZBAL, C.CONC, M.Concrete)
	box(FACADE, "WestTile", -W2 - 0.12, 0.05, -0.15, -W2, ROOF - 1, ZBAL + 0.15, C.TILE, M.CeramicTiles)
	box(FACADE, "EastTile", W2, 0.05, ZF - 0.12, W2 + 0.12, ROOF - 1, ZB + 0.12, C.TILE, M.CeramicTiles)
	box(FACADE, "EastFinTile", W2, FL[2] - 1, ZB + 0.12, W2 + 0.12, ROOF - 1, ZBAL + 0.15, C.TILE2, M.CeramicTiles)
	-- construction seams across the side walls at every slab
	for i = 2, 4 do
		box(FACADE, "Seam", -W2 - 0.18, FL[i] - 0.55, -0.1, -W2 - 0.12, FL[i] - 0.45, ZBAL + 0.1, C.EDGE, M.Concrete)
		box(FACADE, "Seam", W2 + 0.12, FL[i] - 0.55, ZF, W2 + 0.18, FL[i] - 0.45, ZB, C.EDGE, M.Concrete)
	end

	---------------------------------------------------------------- corridor + balcony balustrades
	local function balustrade(y, zEdge, outward, x0, x1)
		local zIn = zEdge - outward * 0.6
		local za, zb = math.min(zEdge, zIn), math.max(zEdge, zIn)
		box(FACADE, "Upstand", x0, y, za, x1, y + 1.1, zb, C.TILE, M.CeramicTiles)
		box(FACADE, "UpstandCap", x0 - 0.05, y + 1.1, za - 0.05, x1 + 0.05, y + 1.25, zb + 0.05, C.EDGE, M.Concrete)
		local n = math.max(1, math.floor((x1 - x0) / 4 + 0.5))
		local step = (x1 - x0) / n
		local zc = (za + zb) / 2
		for k = 0, n do
			local x = x0 + k * step
			box(FACADE, "Post", x - 0.1, y + 1.25, zc - 0.1, x + 0.1, y + 3.6, zc + 0.1, C.ALU, M.Metal)
		end
		for k = 0, n - 1 do
			local xa, xb = x0 + k * step + 0.15, x0 + (k + 1) * step - 0.15
			box(FACADE, "FrostPanel", xa, y + 1.35, zc - 0.04, xb, y + 3.35, zc + 0.04, C.FROST, M.Glass,
				{ Transparency = 0.35 })
		end
		box(FACADE, "TopRail", x0, y + 3.6, zc - 0.18, x1, y + 3.8, zc + 0.18, C.ALU, M.Metal)
	end
	for i = 2, 4 do
		balustrade(FL[i], -0.2, -1, -W2 + 0.5, W2)               -- corridor (front)
		balustrade(FL[i], ZBAL + 0.2, 1, -W2 + 0.5, W2 - 0.5)    -- balconies (back)
		-- balcony partition board (white emergency board)
		local pb = box(FACADE, "PartitionBoard", -0.08, FL[i] + 0.05, ZB + 0.15, 0.08, FL[i] + 6.6, ZBAL - 0.7, C.WHITE, M.SmoothPlastic)
	end

	---------------------------------------------------------------- doors, windows, glazing
	local corridorLights = {}
	for i = 1, 4 do
		local y0 = FL[i]
		for ui, u in ipairs(units) do
			local num = tostring(i) .. "0" .. tostring(ui)
			local is302 = (num == "302")
			local dx0, dx1 = u.door[1], u.door[2]
			-- door frame
			box(FACADE, "DoorFrame", dx0 - 0.15, y0, ZF - 0.18, dx0, y0 + 6.95, ZF + 0.5, C.ALU, M.Metal)
			box(FACADE, "DoorFrame", dx1, y0, ZF - 0.18, dx1 + 0.15, y0 + 6.95, ZF + 0.5, C.ALU, M.Metal)
			box(FACADE, "DoorFrame", dx0 - 0.15, y0 + 6.8, ZF - 0.18, dx1 + 0.15, y0 + 6.95, ZF + 0.5, C.ALU, M.Metal)
			if not is302 then
				local leaf = box(FACADE, "Door", dx0, y0 + 0.05, ZF + 0.1, dx1, y0 + 6.8, ZF + 0.3, C.DOOR, M.Metal)
				box(FACADE, "Handle", (u.door[1] < 0) and dx0 + 0.35 or dx1 - 0.55, y0 + 3.0, ZF - 0.05, (u.door[1] < 0) and dx0 + 0.55 or dx1 - 0.35, y0 + 3.6, ZF + 0.1, C.ALU, M.Metal)
			end
			-- unit number plate
			local plate = box(FACADE, "NumberPlate", dx1 + 0.35, y0 + 5.2, ZF - 0.2, dx1 + 1.45, y0 + 5.8, ZF - 0.12, C.WHITE, M.SmoothPlastic)
			text(plate, Enum.NormalId.Front, num, C.DARK, C.WHITE, Enum.Font.GothamBold, 60)
			-- meter box beside the door (kit2) on upper floors
			if i > 1 then
				kit("HollowKit2", "MeterBox", CFrame.new(dx1 + 1.0, y0 + 0.0, ZF - 0.15) * CFrame.Angles(0, 0, 0), FACADE)
			end
			-- kitchen / bath window: frosted glass + steel grille (面格子)
			local wx0, wx1 = u.win[1], u.win[2]
			box(FACADE, "WinFrame", wx0, y0 + 3.4, ZF + 0.2, wx1, y0 + 6.0, ZF + 0.3, C.ALU, M.Metal)
			local wg = box(FACADE, "WinGlass", wx0 + 0.15, y0 + 3.55, ZF + 0.15, wx1 - 0.15, y0 + 5.85, ZF + 0.2, C.FROST, M.Glass, { Transparency = 0.2 })
			local lit = (not is302) and rng:NextNumber() < 0.45
			if lit then
				-- lit kitchen: warm glow card behind frosted glass
				local card = box(FACADE, "LitCard", wx0 + 0.15, y0 + 3.55, ZF + 0.35, wx1 - 0.15, y0 + 5.85, ZF + 0.45, C.LIT, M.SmoothPlastic)
				CS:AddTag(card, "HollowNeon")
			else
				box(FACADE, "DarkCard", wx0 + 0.15, y0 + 3.55, ZF + 0.35, wx1 - 0.15, y0 + 5.85, ZF + 0.45, Color3.fromRGB(40, 42, 44), M.SmoothPlastic)
			end
			for k = 0, 6 do
				local x = wx0 + 0.2 + k * ((wx1 - wx0 - 0.4) / 6)
				box(FACADE, "Grille", x - 0.05, y0 + 3.3, ZF - 0.45, x + 0.05, y0 + 6.1, ZF - 0.35, C.ALU, M.Metal)
			end
			box(FACADE, "GrilleRail", wx0, y0 + 3.3, ZF - 0.5, wx1, y0 + 3.42, ZF - 0.3, C.ALU, M.Metal)
			box(FACADE, "GrilleRail", wx0, y0 + 5.98, ZF - 0.5, wx1, y0 + 6.1, ZF - 0.3, C.ALU, M.Metal)
			-- corridor ceiling light in front of each door
			local ly = (i < 4) and FL[i + 1] - 1 or ROOF - 1
			local cx = (dx0 + dx1) / 2
			local fix = box(FACADE, "CorridorLight", cx - 0.5, ly - 0.32, 2.0, cx + 0.5, ly, 2.8, Color3.fromRGB(240, 244, 255), M.SmoothPlastic)
			CS:AddTag(fix, "HollowNeon")
			local pl = light("PointLight", fix, { Range = 11, Brightness = 0.55, Color = Color3.fromRGB(206, 228, 222), Shadows = true }, { "HollowNightLight" })
			table.insert(corridorLights, { fix = fix, light = pl, num = num })

			-- rear glazing (sliding doors upstairs, window on the ground floor)
			local rx0, rx1 = u.rear[1], u.rear[2]
			local ry0, ry1 = y0, y0 + 6.9
			if i == 1 then rx0, rx1, ry0, ry1 = rx0 + 1, rx1 - 1, y0 + 2.8, y0 + 6.6 end
			box(FACADE, "SashFrame", rx0, ry0, ZB - 0.3, rx0 + 0.18, ry1, ZB - 0.1, C.ALU, M.Metal)
			box(FACADE, "SashFrame", rx1 - 0.18, ry0, ZB - 0.3, rx1, ry1, ZB - 0.1, C.ALU, M.Metal)
			box(FACADE, "SashFrame", rx0 + 0.18, ry1 - 0.18, ZB - 0.3, rx1 - 0.18, ry1, ZB - 0.1, C.ALU, M.Metal)
			box(FACADE, "SashFrame", rx0 + 0.18, ry0, ZB - 0.3, rx1 - 0.18, ry0 + 0.25, ZB - 0.1, C.ALU, M.Metal)
			local midx = (rx0 + rx1) / 2
			box(FACADE, "SashMullion", midx - 0.09, ry0 + 0.25, ZB - 0.35, midx + 0.09, ry1 - 0.18, ZB - 0.05, C.ALU, M.Metal)
			box(FACADE, "RearGlass", rx0 + 0.18, ry0 + 0.25, ZB - 0.24, midx - 0.09, ry1 - 0.18, ZB - 0.2, C.GLASS, M.Glass, { Transparency = is302 and 0.75 or 0.45 })
			box(FACADE, "RearGlass", midx + 0.09, ry0 + 0.25, ZB - 0.16, rx1 - 0.18, ry1 - 0.18, ZB - 0.12, C.GLASS, M.Glass, { Transparency = is302 and 0.75 or 0.45 })
			if not is302 then
				-- curtain card a stud inside; ~40% lit (warm, one cool TV-blue)
				local r = rng:NextNumber()
				local col, tag = C.CURTAIN, nil
				if r < 0.32 then col, tag = C.LIT, "HollowNeon" elseif r < 0.42 then col, tag = C.LITCOOL, "HollowNeon" end
				local card = box(FACADE, tag and "LitCurtain" or "Curtain", rx0 + 0.2, ry0 + 0.3, ZB - 1.3, rx1 - 0.2, ry1 - 0.2, ZB - 1.2, col, M.Fabric)
				if tag then CS:AddTag(card, tag) end
				-- a dark gap where the curtains don't meet
				if rng:NextNumber() < 0.5 then
					local gx = midx + rng:NextNumber(-1.5, 1.5)
					box(FACADE, "CurtainGap", gx - 0.25, ry0 + 0.3, ZB - 1.15, gx + 0.25, ry1 - 0.2, ZB - 1.1, Color3.fromRGB(30, 30, 32), M.SmoothPlastic)
				end
			end
			-- balcony life (upper floors): AC outdoor unit, laundry pole + laundry
			if i > 1 then
				local acx = (u.x0 < 0) and u.x0 + 2.2 or u.x1 - 2.2
				kit("HollowKit", "ACUnit", CFrame.new(acx, y0 + 0.05, ZB + 1.0) * CFrame.Angles(0, math.pi, 0), FACADE)
				if is302 or rng:NextNumber() < 0.6 then
					local px0, px1 = u.x0 + 1.2, u.x1 - 1.2
					local hy = y0 + 6.2
					box(FACADE, "PoleHanger", px0 - 0.1, hy, ZB + 1.6, px0 + 0.1, hy + 0.7, ZB + 1.8, C.ALU, M.Metal)
					box(FACADE, "PoleHanger", px1 - 0.1, hy, ZB + 1.6, px1 + 0.1, hy + 0.7, ZB + 1.8, C.ALU, M.Metal)
					cyl(FACADE, "LaundryPole", px1 - px0, 0.2, CFrame.new((px0 + px1) / 2, hy, ZB + 1.7), C.ALU, M.Metal)
					local cols = { Color3.fromRGB(210, 210, 214), Color3.fromRGB(64, 70, 92), Color3.fromRGB(120, 40, 44), Color3.fromRGB(60, 60, 62), Color3.fromRGB(178, 170, 150) }
					local x = px0 + 1
					while x < px1 - 1.5 do
						local wdt, ht = rng:NextNumber(1.2, 2.2), rng:NextNumber(1.6, 3.0)
						box(FACADE, "Laundry", x, hy - ht, ZB + 1.62, x + wdt, hy - 0.1, ZB + 1.78, cols[rng:NextInteger(1, #cols)], M.Fabric)
						x += wdt + rng:NextNumber(0.4, 1.4)
					end
				end
			end
		end
	end

	---------------------------------------------------------------- ground floor: name plate, mailboxes, bikes
	local namePlate = box(FACADE, "NamePlate", -12.5, 7.4, -0.32, -5.5, 8.6, -0.22, Color3.fromRGB(58, 52, 48), M.Slate)
	local ng = text(namePlate, Enum.NormalId.Front, "コーポ霧野", Color3.fromRGB(222, 206, 170), nil, Enum.Font.GothamBold, 60)
	ng.LightInfluence = 0; ng.Brightness = 0.8
	box(FACADE, "CorridorBeam", -W2 + 0.5, FL[2] - 2.0, -0.2, W2, FL[2] - 1, 0.4, C.EDGE, M.Concrete)
	for _, x in ipairs({ -W2 + 0.5, -4.8, 4.8 }) do
		box(FACADE, "Column", x, FL[1], -0.15, x + 0.8, FL[2] - 2.0, 0.65, C.TILE2, M.CeramicTiles)
	end
	-- mailbox rack on the east wall, under the stair
	local mb = box(FACADE, "Mailboxes", W2 + 0.12, 2.6, 0.7, W2 + 1.1, 6.2, 4.0, Color3.fromRGB(150, 152, 150), M.Metal)
	for r = 0, 3 do
		for c = 0, 1 do
			box(FACADE, "MailSlot", W2 + 1.1, 2.8 + r * 0.85, 0.85 + c * 1.6, W2 + 1.16, 3.45 + r * 0.85, 2.3 + c * 1.6, Color3.fromRGB(120, 122, 122), M.Metal)
		end
	end
	kit("HollowKit2", "Bicycle", CFrame.new(-9.5, 0.25, 2.4) * CFrame.Angles(0, math.rad(8), 0), PROPS)
	kit("HollowKit2", "Bicycle", CFrame.new(-6.5, 0.25, 2.6) * CFrame.Angles(0, math.rad(-6), 0), PROPS)
	kit("HollowKit2", "Drainpipe", CFrame.new(-W2 + 0.9, 0, -0.1), PROPS)
	kit("HollowKit", "WaterTank", CFrame.new(-7, ROOF, 18), PROPS)
	kit("HollowKit", "RoofUnit", CFrame.new(6, ROOF, 20), PROPS)

	---------------------------------------------------------------- steel switchback stair (east side)
	local SX0, SXM, SX1 = W2 + 0.3, W2 + 3.0, W2 + 5.7
	local ZL0, ZL1 = 12.0, 15.5            -- mid landing (back)
	box(STAIR, "BaseLanding", W2 + 0.15, 0, 0, SX1, FL[1], ZF, Color3.fromRGB(110, 108, 104), M.Concrete)
	local function flight(xa, xb, yA, yB, zA, zB)
		local n = math.ceil((yB - yA) / 0.72)
		local r, t = (yB - yA) / n, (zB - zA) / n
		for k = 1, n do
			local top = yA + k * r
			local za, zb = zA + (k - 1) * t, zA + k * t
			box(STAIR, "Tread", xa, top - 0.22, math.min(za, zb), xb, top, math.max(za, zb), STAIR and C.STEEL, M.DiamondPlate)
		end
		-- stringers
		for _, x in ipairs({ xa - 0.1, xb + 0.1 }) do
			beam(STAIR, "Stringer", Vector3.new(x, yA - 0.35, zA), Vector3.new(x, yB - 0.35, zB), 0.2, 0.7, C.STEEL, M.Metal)
		end
	end
	for i = 1, 3 do
		local yA, yB = FL[i], FL[i + 1]
		local mid = (yA + yB) / 2
		flight(SX0, SXM - 0.1, yA, mid, ZF, ZL0)            -- lane A: front -> back
		box(STAIR, "MidLanding", SX0, mid - 0.3, ZL0, SX1, mid, ZL1, C.STEEL, M.DiamondPlate)
		flight(SXM + 0.1, SX1, mid, yB, ZL0, ZF)            -- lane B: back -> front
		box(STAIR, "Landing", W2 + 0.15, yB - 0.3, 0, SX1, yB, ZF, C.STEEL, M.DiamondPlate)
		-- central steel plate between the lanes
		box(STAIR, "CentrePlate", SXM - 0.06, yA + 0.2, ZF + 0.1, SXM + 0.06, yB + 3.2, ZL0 - 0.05, C.STEEL, M.Metal)
		-- outer guard panels (perforated look: dark metal, slightly see-through)
		box(STAIR, "GuardOuter", SX1 + 0.05, yA + 0.05, 0, SX1 + 0.15, yA + 3.6, ZL1, C.STEEL, M.Metal, { Transparency = 0.15 })
		box(STAIR, "GuardBack", SX0, mid + 0.05, ZL1 + 0.05, SX1 + 0.15, mid + 3.6, ZL1 + 0.15, C.STEEL, M.Metal, { Transparency = 0.15 })
		box(STAIR, "GuardFront", W2 + 0.15, yB + 0.05, -0.15, SX1 + 0.15, yB + 3.6, -0.05, C.STEEL, M.Metal, { Transparency = 0.15 })
		box(STAIR, "HandRail", SX1 + 0.0, yB + 3.6, -0.15, SX1 + 0.2, yB + 3.8, ZL1 + 0.15, C.STEEL, M.Metal)
		-- stair light on the mid landing (the 3F one flickers)
		local sl = box(STAIR, "StairLight", SX1 - 0.4, mid + 5.6, ZL0 + 1.2, SX1 - 0.05, mid + 6.2, ZL0 + 2.4, Color3.fromRGB(240, 244, 255), M.SmoothPlastic)
		CS:AddTag(sl, "HollowNeon")
		local spl = light("PointLight", sl, { Range = 11, Brightness = 0.5, Color = Color3.fromRGB(206, 228, 222), Shadows = true }, { "HollowNightLight" })
		if i == 2 then CS:AddTag(spl, "HollowFlicker"); CS:AddTag(sl, "HollowFlicker") end
	end
	box(STAIR, "GuardOuter", SX1 + 0.05, FL[4] + 0.05, 0, SX1 + 0.15, FL[4] + 3.6, ZF, C.STEEL, M.Metal, { Transparency = 0.15 })
	box(STAIR, "StairCanopy", W2 + 0.15, FL[4] + 8.2, -0.3, SX1 + 0.4, FL[4] + 8.5, ZL1 + 0.3, C.STEEL, M.Metal)
	for _, pz in ipairs({ -0.15, ZL1 + 0.05 }) do
		box(STAIR, "StairColumn", SX1 + 0.15, 0, pz, SX1 + 0.55, FL[4] + 8.2, pz + 0.4, C.STEEL, M.Metal)
	end
	box(STAIR, "StairColumn", W2 + 0.15, 0, ZL1 + 0.05, W2 + 0.55, FL[4] + 8.2, ZL1 + 0.45, C.STEEL, M.Metal)

	-- the 302 corridor light is the one that flickers outside the player's door
	for _, cl in ipairs(corridorLights) do
		if cl.num == "302" or cl.num == "201" then
			CS:AddTag(cl.light, "HollowFlicker"); CS:AddTag(cl.fix, "HollowFlicker")
		end
	end

	---------------------------------------------------------------- unit 302 interior
	A.buildUnit302(UNIT, { P = P, box = box, beam = beam, cyl = cyl, text = text, light = light, kit = kit, O = O, C = C, FL = FL, rng = rng })

	---------------------------------------------------------------- markers
	local y3 = FL[3] + 0.35
	-- on the floor just past the foot of the bed (the 1.40x scale-up had put the old spot on the low table)
	marker("SpawnPoint", CFrame.new(5.57, y3 + 2.6, 18.86) * CFrame.Angles(0, math.rad(25), 0)) -- facing the fridge
	marker("BedHead", CFrame.new(2.2, y3 + 2.3, 24.6))
	marker("WindowLook", CFrame.new(7, y3 + 4, 29))
	-- leaving this box after the wake-up = "Outside" (covers building + stair, not the sidewalk)
	marker("ApartmentZone", CFrame.new(3, 20, 15.5), Vector3.new(40, 42, 32))
	marker("FrontStep", CFrame.new(17, 0.5, -3))
	-- unit 302's floor-to-ceiling volume: the camera pulls in close while the player is inside
	local tight = marker("Interior302", CFrame.new(6.875, (FL[3] + FL[4] - 1) / 2, 15.75), Vector3.new(13.25, FL[4] - 1 - FL[3], 21.5))
	game:GetService("CollectionService"):AddTag(tight, "HollowTightInterior")
	tight:SetAttribute("MaxZoom", 10) -- in scaled studs

	model.Parent = root
	-- detailed furniture (meshes) goes in at 1:1, then the whole building grows
	local props = game:GetService("ServerStorage"):FindFirstChild("HollowApartmentProps")
	if props then
		require(props).upgrade()
	end
	A.finish(model, O)
	model:SetAttribute("Built", true)
	return model
end

-- scale about O, move to PLACE, scale light ranges with it, refit the lot apron
function A.finish(model, O)
	if model:GetAttribute("Scaled") then return end
	model.WorldPivot = O
	model:ScaleTo(A.SCALE)
	model:PivotTo(A.PLACE)
	for _, l in ipairs(model:GetDescendants()) do
		if l:IsA("Light") then l.Range = math.min(60, l.Range * A.SCALE) end
	end
	local apron = model:FindFirstChild("LotApron", true)
	if apron then
		local a = A.APRON
		apron.Size = Vector3.new(a.x1 - a.x0, apron.Size.Y, a.z1 - a.z0)
		apron.CFrame = CFrame.new((a.x0 + a.x1) / 2, apron.Position.Y, (a.z0 + a.z1) / 2)
	end
	model:SetAttribute("Scaled", A.SCALE)
end

-- Unit 302: 1K, interior x 0.25..13.5, z 5..26.5, floor at FL[3]
function A.buildUnit302(parent, h)
	local box, P, cyl, text, light, kit, O = h.box, h.P, h.cyl, h.text, h.light, h.kit, h.O
	local C, FL, rng = h.C, h.FL, h.rng
	local y0 = FL[3]
	local yf = y0 + 0.35            -- raised wood floor
	local yc = FL[4] - 1            -- ceiling (slab underside)
	local X0, X1, Z0, Z1 = 0.25, 13.5, 5.0, 26.5
	local function f(name) local x = Instance.new("Folder"); x.Name = name; x.Parent = parent; return x end
	local R, FUR, CLUT, LIT = f("Room"), f("Furniture"), f("Clutter"), f("Lights")

	-- floors
	box(R, "GenkanTile", 0.35, y0, Z0 + 0.1, 5.0, y0 + 0.1, 8.5, C.GENKAN, M.Slate)
	box(R, "GenkanStep", 0.35, y0, 8.5, 5.0, yf, 8.8, Color3.fromRGB(110, 84, 60), M.Wood)
	box(R, "Floor", 0.35, y0, 8.8, X1 - 0.1, yf, Z1 - 0.1, C.WOOD, M.WoodPlanks)
	box(R, "Floor", 5.0, y0, Z0 + 0.1, X1 - 0.1, yf, 8.8, C.WOOD, M.WoodPlanks)
	-- wall linings (plaster) and ceiling
	local door, rear = { 1.6, 4.6 }, { 2.8, 11.2 }
	local function liningX(name, z0, z1, holes)
		local x = X0 + 0.1
		table.sort(holes, function(a, b) return a[1] < b[1] end)
		for _, hh in ipairs(holes) do
			if hh[1] > x then box(R, name, x, yf, z0, hh[1], yc - 0.05, z1, C.PLASTER, M.Fabric) end
			if hh[3] > yf then box(R, name, hh[1], yf, z0, hh[2], hh[3], z1, C.PLASTER, M.Fabric) end
			if hh[4] < yc then box(R, name, hh[1], hh[4], z0, hh[2], yc - 0.05, z1, C.PLASTER, M.Fabric) end
			x = hh[2]
		end
		if x < X1 - 0.1 then box(R, name, x, yf, z0, X1 - 0.1, yc - 0.05, z1, C.PLASTER, M.Fabric) end
	end
	liningX("Lining", Z0, Z0 + 0.1, { { door[1], door[2], yf, y0 + 6.8 }, { 8.6, 12.1, y0 + 3.4, y0 + 6.0 } })
	liningX("Lining", Z1 - 0.1, Z1, { { rear[1], rear[2], yf, y0 + 6.9 } })
	box(R, "Lining", X0, yf, Z0, X0 + 0.1, yc - 0.05, Z1, C.PLASTER, M.Fabric)
	box(R, "Lining", X1 - 0.1, yf, Z0, X1, yc - 0.05, Z1, C.PLASTER, M.Fabric)
	box(R, "Ceiling", X0, yc - 0.05, Z0, X1, yc, Z1, C.CEIL, M.Fabric)
	-- skirting
	box(R, "Skirting", X0 + 0.1, yf, Z1 - 0.18, rear[1], yf + 0.3, Z1 - 0.1, Color3.fromRGB(92, 70, 52), M.Wood)
	box(R, "Skirting", X0 + 0.1, yf, 8.8, X0 + 0.18, yf + 0.3, Z1 - 0.18, Color3.fromRGB(92, 70, 52), M.Wood)
	box(R, "Skirting", X1 - 0.18, yf, 8.8, X1 - 0.1, yf + 0.3, Z1 - 0.18, Color3.fromRGB(92, 70, 52), M.Wood)

	-- unit bath block (closed): x 8.5..13.4, z 5.1..11.5 — the frosted front window belongs to it
	box(R, "BathWall", 8.4, yf, Z0 + 0.1, 8.6, yc - 0.05, 11.5, C.PLASTER, M.Fabric, nil)
	box(R, "BathWall", 8.4, yf, 11.5, X1 - 0.1, yc - 0.05, 11.7, C.PLASTER, M.Fabric)
	box(R, "BathDoor", 8.32, yf + 0.1, 8.0, 8.4, yf + 6.4, 10.6, Color3.fromRGB(190, 184, 172), M.SmoothPlastic)
	box(R, "BathDoorHandle", 8.22, yf + 3.0, 10.1, 8.32, yf + 3.3, 10.4, C.ALU, M.Metal)
	box(R, "BathInterior", 8.6, yf, Z0 + 0.1, X1 - 0.1, yc - 0.05, 11.5, Color3.fromRGB(40, 40, 42), M.SmoothPlastic)

	-- kitchen counter along the east wall, z 11.8..16.4
	local KX0 = 11.0
	box(FUR, "KitchenBase", KX0, yf, 11.8, X1 - 0.1, yf + 3.0, 16.4, Color3.fromRGB(196, 192, 184), M.SmoothPlastic)
	box(FUR, "Worktop", KX0 - 0.1, yf + 3.0, 11.75, X1 - 0.1, yf + 3.15, 16.45, Color3.fromRGB(170, 172, 174), M.Metal)
	box(FUR, "Sink", KX0 + 0.3, yf + 2.6, 12.0, X1 - 0.4, yf + 3.16, 13.9, Color3.fromRGB(120, 122, 124), M.Metal)
	box(FUR, "Tap", X1 - 0.6, yf + 3.15, 12.8, X1 - 0.35, yf + 4.0, 13.0, C.ALU, M.Metal)
	box(FUR, "Spout", KX0 + 1.1, yf + 3.85, 12.8, X1 - 0.35, yf + 4.0, 13.0, C.ALU, M.Metal)
	box(FUR, "Hob", KX0 + 0.3, yf + 3.15, 14.4, X1 - 0.4, yf + 3.25, 16.1, Color3.fromRGB(24, 24, 26), M.Glass)
	box(FUR, "Kettle", KX0 + 1.0, yf + 3.25, 14.8, KX0 + 1.8, yf + 4.1, 15.6, Color3.fromRGB(150, 152, 154), M.Metal)
	for k = 0, 1 do
		box(FUR, "CupboardDoor", KX0 - 0.06, yf + 0.3, 11.9 + k * 2.25, KX0, yf + 2.8, 14.05 + k * 2.25, Color3.fromRGB(206, 202, 194), M.SmoothPlastic)
	end
	box(FUR, "WallCabinet", KX0 + 0.6, yf + 5.4, 11.8, X1 - 0.1, yf + 7.0, 16.4, Color3.fromRGB(206, 202, 194), M.SmoothPlastic)
	box(FUR, "RangeHood", KX0 + 0.6, yf + 4.9, 14.2, X1 - 0.1, yf + 5.4, 16.3, Color3.fromRGB(170, 172, 174), M.Metal)
	-- dirty dishes, cup noodle stack
	for k = 0, 2 do
		cyl(CLUT, "Dish", 0.12, 0.9 - k * 0.05, CFrame.new(KX0 + 1.2, yf + 2.75 + k * 0.13, 12.9) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(230, 230, 226), M.SmoothPlastic)
	end

	-- small fridge (interactable) against the party wall, z 9.1..11.6
	local fridge = Instance.new("Model"); fridge.Name = "Fridge"; fridge.Parent = FUR
	local fb = box(fridge, "Body", 0.45, yf, 9.1, 2.95, yf + 4.4, 11.6, Color3.fromRGB(226, 226, 222), M.SmoothPlastic)
	local fdoor = box(fridge, "Door", 2.95, yf + 0.05, 9.12, 3.08, yf + 4.35, 11.58, Color3.fromRGB(234, 234, 230), M.SmoothPlastic)
	box(fridge, "Handle", 3.08, yf + 2.4, 9.3, 3.16, yf + 3.6, 9.45, Color3.fromRGB(180, 180, 178), M.Metal)
	box(fridge, "Microwave", 0.6, yf + 4.4, 9.3, 2.8, yf + 5.7, 11.4, Color3.fromRGB(60, 60, 62), M.SmoothPlastic)
	local fl = light("PointLight", fb, { Range = 6, Brightness = 0, Color = Color3.fromRGB(220, 236, 255), Shadows = false })
	fl.Name = "FridgeLight"
	-- magnets / a note on the fridge (no phone numbers, ever)
	local note = box(fridge, "Note", 3.08, yf + 3.0, 10.2, 3.1, yf + 3.9, 11.0, Color3.fromRGB(250, 236, 160), M.SmoothPlastic)
	text(note, Enum.NormalId.Right, "ゴミ\n火・金", Color3.fromRGB(60, 50, 40), nil, Enum.Font.Arcade, 50)
	local fp = Instance.new("ProximityPrompt")
	fp.Name = "Prompt"; fp.ObjectText = "Fridge"; fp.ActionText = "Open"; fp.KeyboardKeyCode = Enum.KeyCode.E
	fp.MaxActivationDistance = 7; fp.RequiresLineOfSight = false; fp.HoldDuration = 0
	fp.Parent = fdoor
	fridge:SetAttribute("Interact", "Fridge")
	fridge.PrimaryPart = fb

	-- washing machine by the genkan
	box(FUR, "Washer", 0.45, yf, 12.0, 2.9, yf + 3.2, 14.6, Color3.fromRGB(220, 222, 222), M.SmoothPlastic)
	cyl(FUR, "WasherLid", 0.08, 1.9, CFrame.new(1.7, yf + 3.24, 13.3) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(150, 160, 170), M.Glass)

	-- sliding partition between kitchen and the main room at z 17: frame + one open glass panel
	box(R, "PartitionWall", X0 + 0.1, yf, 17.0, 3.8, yc - 0.05, 17.3, C.PLASTER, M.Fabric)
	box(R, "PartitionWall", 10.2, yf, 17.0, X1 - 0.1, yc - 0.05, 17.3, C.PLASTER, M.Fabric)
	box(R, "PartitionHead", 3.8, yf + 6.9, 17.0, 10.2, yc - 0.05, 17.3, C.PLASTER, M.Fabric)
	box(R, "SlidingPanel", 3.9, yf + 0.05, 16.86, 6.9, yf + 6.85, 16.94, Color3.fromRGB(180, 176, 160), M.Glass, { Transparency = 0.45 })
	box(R, "SlidingFrame", 3.85, yf + 0.05, 16.82, 4.0, yf + 6.9, 16.98, Color3.fromRGB(110, 84, 60), M.Wood)
	box(R, "SlidingFrame", 6.8, yf + 0.05, 16.82, 6.95, yf + 6.9, 16.98, Color3.fromRGB(110, 84, 60), M.Wood)
	box(R, "Rail", 3.8, yf, 16.8, 10.2, yf + 0.05, 17.5, Color3.fromRGB(110, 84, 60), M.Wood)

	-- main room z 17.3..26.5
	-- pipe bed against the party wall, head at the window end
	local BX0, BX1, BZ0, BZ1 = 0.45, 3.85, 19.6, 26.2
	for _, px in ipairs({ BX0 + 0.1, BX1 - 0.1 }) do
		for _, pz in ipairs({ BZ0 + 0.1, BZ1 - 0.1 }) do
			box(FUR, "BedLeg", px - 0.1, yf, pz - 0.1, px + 0.1, yf + 1.3, pz + 0.1, Color3.fromRGB(40, 40, 42), M.Metal)
		end
	end
	box(FUR, "BedFrame", BX0, yf + 1.05, BZ0, BX1, yf + 1.3, BZ1, Color3.fromRGB(40, 40, 42), M.Metal)
	box(FUR, "Mattress", BX0 + 0.1, yf + 1.3, BZ0 + 0.1, BX1 - 0.1, yf + 1.95, BZ1 - 0.1, Color3.fromRGB(214, 212, 206), M.Fabric)
	box(FUR, "Headboard", BX0, yf + 1.3, BZ1 - 0.15, BX1, yf + 3.0, BZ1, Color3.fromRGB(40, 40, 42), M.Metal)
	local duvet = P(FUR, "Duvet", Vector3.new(3.5, 0.45, 4.2), CFrame.new((BX0 + BX1) / 2 + 0.1, yf + 2.1, BZ0 + 2.6) * CFrame.Angles(0, math.rad(4), math.rad(3)), Color3.fromRGB(58, 66, 84), M.Fabric)
	box(FUR, "Pillow", BX0 + 0.5, yf + 1.95, BZ1 - 1.6, BX1 - 0.5, yf + 2.45, BZ1 - 0.4, Color3.fromRGB(226, 226, 222), M.Fabric)
	-- phone face-down on the bed (no screen text)
	box(CLUT, "Phone", 2.6, yf + 1.96, 23.0, 3.0, yf + 2.02, 23.8, Color3.fromRGB(20, 20, 22), M.Glass)

	-- low table (chabudai) with leftovers
	box(FUR, "TableTop", 5.6, yf + 1.15, 20.6, 9.4, yf + 1.35, 23.2, Color3.fromRGB(116, 86, 60), M.Wood)
	for _, px in ipairs({ 5.8, 9.2 }) do
		for _, pz in ipairs({ 20.8, 23.0 }) do
			box(FUR, "TableLeg", px - 0.1, yf, pz - 0.1, px + 0.1, yf + 1.15, pz + 0.1, Color3.fromRGB(96, 70, 50), M.Wood)
		end
	end
	for k, pos in ipairs({ { 6.4, 21.2 }, { 7.1, 22.4 }, { 8.6, 21.0 } }) do
		-- empty instant-noodle cups (~11 cm), one knocked over
		local cup = cyl(CLUT, "CupNoodle", 0.42, 0.4, CFrame.new(pos[1], yf + 1.56, pos[2]) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(236, 232, 222), M.SmoothPlastic)
		local band = cyl(CLUT, "CupBand", 0.12, 0.41, CFrame.new(pos[1], yf + 1.62, pos[2]) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(176, 40, 36), M.SmoothPlastic)
		if k == 2 then
			local tip = CFrame.new(pos[1], yf + 1.55, pos[2]) * CFrame.Angles(math.rad(90), 0, math.rad(30))
			cup.CFrame = O * tip * CFrame.Angles(0, 0, math.rad(90))
			band.CFrame = O * tip * CFrame.new(0, 0.06, 0) * CFrame.Angles(0, 0, math.rad(90))
		end
	end
	box(CLUT, "Chopsticks", 7.8, yf + 1.36, 22.4, 9.0, yf + 1.42, 22.5, Color3.fromRGB(200, 176, 130), M.Wood)
	box(CLUT, "Magazine", 8.0, yf + 1.35, 22.6, 9.2, yf + 1.4, 23.1, Color3.fromRGB(180, 60, 50), M.SmoothPlastic)
	box(FUR, "Cushion", 6.1, yf, 23.6, 8.3, yf + 0.4, 25.6, Color3.fromRGB(110, 52, 46), M.Fabric)

	-- TV on a low rack against the east wall (standby LED)
	box(FUR, "TVRack", 12.0, yf, 19.6, X1 - 0.12, yf + 1.6, 24.2, Color3.fromRGB(46, 44, 42), M.Wood)
	box(FUR, "TVStand", 12.6, yf + 1.6, 21.5, 13.0, yf + 1.9, 22.3, Color3.fromRGB(20, 20, 22), M.Metal)
	local tv = box(FUR, "TV", 12.6, yf + 1.9, 20.0, 12.8, yf + 4.6, 23.8, Color3.fromRGB(14, 14, 16), M.Glass)
	local led = box(FUR, "StandbyLED", 12.48, yf + 1.95, 21.85, 12.6, yf + 2.02, 21.95, Color3.fromRGB(255, 40, 30), M.Neon)
	-- stack of manga / books, clothes rack, bin, trash bags
	for k = 0, 5 do
		box(CLUT, "Book", 12.1, yf + 1.6 + k * 0.28, 23.0 + (k % 2) * 0.1, 12.9, yf + 1.86 + k * 0.28, 23.9, Color3.fromHSV(rng:NextNumber(), 0.4, 0.6), M.SmoothPlastic)
	end
	box(FUR, "RackPole", 10.5, yf, 17.6, 10.65, yf + 5.6, 17.75, C.ALU, M.Metal)
	box(FUR, "RackPole", 13.1, yf, 17.6, 13.25, yf + 5.6, 17.75, C.ALU, M.Metal)
	box(FUR, "RackBar", 10.5, yf + 5.45, 17.6, 13.25, yf + 5.6, 17.75, C.ALU, M.Metal)
	for k = 0, 2 do
		box(CLUT, "HangingCoat", 10.8 + k * 0.8, yf + 2.6, 17.45, 11.5 + k * 0.8, yf + 5.4, 17.95, ({ Color3.fromRGB(40, 44, 52), Color3.fromRGB(80, 78, 72), Color3.fromRGB(28, 28, 30) })[k + 1], M.Fabric)
	end
	local bag1 = P(CLUT, "TrashBag", Vector3.new(1.4, 1.5, 1.4), CFrame.new(4.6, yf + 0.75, 9.6), Color3.fromRGB(220, 224, 226), M.Plastic, { Shape = Enum.PartType.Ball, Transparency = 0.15 })
	P(CLUT, "TrashBag", Vector3.new(1.2, 1.2, 1.2), CFrame.new(4.4, yf + 0.6, 10.9), Color3.fromRGB(214, 220, 222), M.Plastic, { Shape = Enum.PartType.Ball, Transparency = 0.15 })
	-- shoes in the genkan, umbrella
	box(CLUT, "Shoe", 2.2, y0 + 0.1, 6.0, 2.7, y0 + 0.45, 7.1, Color3.fromRGB(30, 30, 32), M.Fabric)
	box(CLUT, "Shoe", 2.9, y0 + 0.1, 6.1, 3.4, y0 + 0.45, 7.2, Color3.fromRGB(30, 30, 32), M.Fabric)
	P(CLUT, "Umbrella", Vector3.new(0.25, 4.0, 0.25), CFrame.new(0.7, y0 + 2.1, 5.6) * CFrame.Angles(math.rad(8), 0, math.rad(-6)), Color3.fromRGB(60, 64, 70), M.Fabric)

	-- wall calendar + an original band poster (no real brands)
	local cal = box(CLUT, "Calendar", X1 - 0.14, yf + 4.4, 18.6, X1 - 0.1, yf + 6.4, 20.0, Color3.fromRGB(236, 234, 228), M.SmoothPlastic)
	text(cal, Enum.NormalId.Left, "12\n月", Color3.fromRGB(150, 40, 40), nil, Enum.Font.GothamBold, 40)
	local poster = box(CLUT, "Poster", X0 + 0.1, yf + 3.6, 18.0, X0 + 0.14, yf + 6.6, 19.9, Color3.fromRGB(30, 30, 36), M.SmoothPlastic)
	text(poster, Enum.NormalId.Right, "HOLLOW\nMOON\n—\nLIVE", Color3.fromRGB(200, 190, 230), nil, Enum.Font.Michroma, 40)
	-- wall clock (stopped hands)
	local clock = cyl(CLUT, "Clock", 0.12, 1.4, CFrame.new(X1 - 0.16, yf + 6.2, 23.0), Color3.fromRGB(236, 236, 232), M.SmoothPlastic)
	box(CLUT, "ClockHand", X1 - 0.24, yf + 6.15, 22.65, X1 - 0.22, yf + 6.25, 23.05, C.DARK, M.SmoothPlastic)
	box(CLUT, "ClockHand", X1 - 0.24, yf + 6.15, 22.95, X1 - 0.22, yf + 6.75, 23.05, C.DARK, M.SmoothPlastic)

	-- curtains on the rear window: rail + two panels, one drawn back so the tracks show
	box(R, "CurtainRail", rear[1] - 0.6, yf + 7.0, Z1 - 0.55, rear[2] + 0.6, yf + 7.15, Z1 - 0.4, C.ALU, M.Metal)
	for k = 0, 4 do
		box(FUR, "CurtainL", rear[1] - 0.5 + k * 0.38, yf + 0.3, Z1 - 0.62 + (k % 2) * 0.12, rear[1] - 0.12 + k * 0.38, yf + 6.95, Z1 - 0.5 + (k % 2) * 0.12, Color3.fromRGB(112, 110, 100), M.Fabric)
	end
	for k = 0, 7 do
		box(FUR, "CurtainR", rear[2] - 3.0 + k * 0.4, yf + 0.3, Z1 - 0.62 + (k % 2) * 0.12, rear[2] - 2.62 + k * 0.4, yf + 6.95, Z1 - 0.5 + (k % 2) * 0.12, Color3.fromRGB(112, 110, 100), M.Fabric)
	end
	-- wall AC above the window
	box(FUR, "WallAC", 8.6, yf + 6.9, Z1 - 1.0, 12.4, yf + 7.6, Z1 - 0.1, Color3.fromRGB(232, 232, 228), M.SmoothPlastic)

	-- lights: ceiling fixture (off at start), cold spill through the window, fridge light (scripted)
	local fix = cyl(LIT, "CeilingLight", 0.35, 2.6, CFrame.new(7.0, yc - 0.2, 21.5) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(236, 236, 232), M.SmoothPlastic)
	local ceil = light("PointLight", fix, { Range = 16, Brightness = 0, Color = Color3.fromRGB(236, 240, 255), Shadows = true })
	ceil.Name = "RoomLight"
	box(LIT, "PullCord", 7.0, yc - 1.9, 21.45, 7.05, yc - 0.35, 21.5, Color3.fromRGB(200, 200, 196), M.Fabric)
	-- streetlight / city glow spilling through the window (outside, aimed in)
	local spill = P(LIT, "WindowSpill", Vector3.new(1, 1, 1), CFrame.lookAt(Vector3.new(7, yf + 9, 33), Vector3.new(6, yf, 20)), C.WHITE, M.SmoothPlastic,
		{ Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
	light("SpotLight", spill, { Range = 22, Brightness = 1.4, Angle = 70, Color = Color3.fromRGB(150, 170, 210), Shadows = true, Face = Enum.NormalId.Front })
	-- very low warm fill so the room never reads pure black
	local fill = P(LIT, "Fill", Vector3.new(0.5, 0.5, 0.5), CFrame.new(6.5, yc - 1.0, 14), C.WHITE, M.SmoothPlastic,
		{ Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
	light("PointLight", fill, { Range = 14, Brightness = 0.25, Color = Color3.fromRGB(255, 190, 140), Shadows = false })

	-- interactable front door (hinged on the party-wall side, swings out into the corridor)
	local dm = Instance.new("Model"); dm.Name = "Door302"; dm.Parent = parent
	local leaf = box(dm, "Leaf", door[1], y0 + 0.05, ZF + 0.1, door[2], y0 + 6.8, ZF + 0.3, C.DOOR, M.Metal)
	box(dm, "HandleOut", door[2] - 0.55, y0 + 3.0, ZF - 0.05, door[2] - 0.35, y0 + 3.6, ZF + 0.1, C.ALU, M.Metal)
	box(dm, "HandleIn", door[2] - 0.55, y0 + 3.0, ZF + 0.3, door[2] - 0.35, y0 + 3.6, ZF + 0.45, C.ALU, M.Metal)
	box(dm, "Peephole", 3.0, y0 + 5.0, ZF + 0.3, 3.2, y0 + 5.2, ZF + 0.34, C.DARK, M.Metal)
	local hinge = P(dm, "Hinge", Vector3.new(0.2, 6.75, 0.2), CFrame.new(door[1] + 0.05, y0 + 3.425, ZF + 0.2), C.ALU, M.Metal,
		{ Transparency = 1, CanCollide = false })
	dm.PrimaryPart = hinge
	dm:SetAttribute("Interact", "Door")
	dm:SetAttribute("SwingDegrees", 100)
	local dp = Instance.new("ProximityPrompt")
	dp.Name = "Prompt"; dp.ObjectText = "Door"; dp.ActionText = "Open"; dp.KeyboardKeyCode = Enum.KeyCode.E
	dp.MaxActivationDistance = 7; dp.RequiresLineOfSight = false
	dp.Parent = leaf
	CS:AddTag(dm, "HollowDoor")

	-- loose things that rattle when a train goes past (TrainController)
	local RATTLE = { Dish = true, CupNoodle = true, CupBand = true, Kettle = true, PullCord = true, CeilingLight = true,
		HangingCoat = true, Chopsticks = true, Magazine = true, Book = true, ClockHand = true, Clock = true, Phone = true }
	for _, d in ipairs(parent:GetDescendants()) do
		if d:IsA("BasePart") and RATTLE[d.Name] then CS:AddTag(d, "HollowRattle") end
	end
end

return A
