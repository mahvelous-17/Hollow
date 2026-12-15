-- HollowRailway: the elevated railway behind the prologue apartment, a backdrop of mid-rise silhouettes
-- north of it, and the commuter-train template the client animates (TrainController).
-- Run in Studio (command bar):
--   require(game.ServerStorage.HollowRailway:Clone()).build()                 -- viaduct + backdrop + train
--   require(game.ServerStorage.HollowRailway:Clone()).build({ rebuild = true })
-- Then run HollowZFight on workspace._HeroLab.Prologue.Railway until it reports 0 pairs.
--
-- World layout (studs, 1 stud ~ 0.35 m), runs along X:
--   deck x -640..640, z -1256..-1230, deck top y 23 (world)
--   track S centre z -1248 (west -> east), track N centre z -1238 (east -> west), rail top y 23.85
--   maintenance walkways (walkable, behind the parapet): south z -1255.4..-1252.6, north z -1233.4..-1230.6
--   parapets: south z -1256.6..-1255.4, north z -1230.6..-1229.4, top y 26.6
--   gap in the south parapet at x 146..152 for the hunt thread's maintenance stair
--   piers every 40 studs at x = -620 + 40k (column z -1245.5..-1240.5)
-- Numbers that runtime code needs live in ReplicatedStorage.Hollow.Prologue.Rail; keep them in sync.
-- Train template: ReplicatedStorage.HollowProps.Train (4 cars; each car a Model with an anchored-at-runtime
-- "Root" and every other part welded to it, so the client moves one CFrame per car).
local R = {}
local M = Enum.Material
local CS = game:GetService("CollectionService")

local DECK_Y = 23
local Z0, Z1 = -1256.6, -1229.4
local TRACKS = { -1248, -1238 }
local X0, X1 = -640, 640
local GATE = { 146, 152 }

local CONC = Color3.fromRGB(150, 148, 142)
local CONC2 = Color3.fromRGB(122, 120, 116)
local STEEL = Color3.fromRGB(72, 74, 78)
local RAIL = Color3.fromRGB(120, 116, 110)
local GALV = Color3.fromRGB(140, 144, 146)

local function P(parent, name, size, cf, col, mat, props)
	local p = Instance.new("Part")
	p.Name = name; p.Anchored = true; p.Size = size; p.CFrame = cf
	p.Color = col; p.Material = mat or M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
	if props then for k, v in pairs(props) do p[k] = v end end
	p.Parent = parent
	return p
end
local function box(parent, name, x0, y0, z0, x1, y1, z1, col, mat, props)
	local sx, sy, sz = math.abs(x1 - x0), math.abs(y1 - y0), math.abs(z1 - z0)
	if sx < 0.01 or sy < 0.01 or sz < 0.01 then return nil end
	return P(parent, name, Vector3.new(sx, sy, sz), CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), col, mat, props)
end

function R.buildViaduct(root)
	local V = Instance.new("Model"); V.Name = "Railway"
	local function sub(n) local f = Instance.new("Folder"); f.Name = n; f.Parent = V; return f end
	local DECK, PIERS, TRACK, OHLE = sub("Deck"), sub("Piers"), sub("Track"), sub("Overhead")
	local SEG = 80
	for x = X0, X1 - SEG, SEG do
		local xa, xb = x, x + SEG
		box(DECK, "Deck", xa, DECK_Y - 2.4, -1255.4, xb, DECK_Y, -1230.6, CONC, M.Concrete)
		-- deep edge girders / parapets
		local function southParapet(a, b) box(DECK, "ParapetS", a, DECK_Y - 4.6, Z0, b, 26.6, -1255.4, CONC2, M.Concrete) end
		if xa < GATE[2] and xb > GATE[1] then
			southParapet(xa, GATE[1])
			box(DECK, "ParapetS", GATE[1], DECK_Y - 4.6, Z0, GATE[2], DECK_Y, -1255.4, CONC2, M.Concrete)
			southParapet(GATE[2], xb)
		else
			southParapet(xa, xb)
		end
		box(DECK, "ParapetN", xa, DECK_Y - 4.6, -1230.6, xb, 26.6, Z1, CONC2, M.Concrete)
		box(DECK, "Coping", xa, 26.6, Z0 - 0.1, xb, 26.8, -1255.3, Color3.fromRGB(170, 168, 162), M.Concrete)
		box(DECK, "Coping", xa, 26.6, -1230.7, xb, 26.8, Z1 + 0.1, Color3.fromRGB(170, 168, 162), M.Concrete)
		-- drip line under the girders
		box(DECK, "Drip", xa, DECK_Y - 4.75, Z0 + 0.2, xb, DECK_Y - 4.6, Z0 + 0.6, Color3.fromRGB(70, 68, 64), M.Concrete)
		-- walkways (galvanised grating) and the slab track beds
		box(DECK, "WalkwayS", xa, DECK_Y, -1255.4, xb, DECK_Y + 0.15, -1252.6, GALV, M.DiamondPlate)
		box(DECK, "WalkwayN", xa, DECK_Y, -1233.4, xb, DECK_Y + 0.15, -1230.6, GALV, M.DiamondPlate)
		for _, tz in ipairs(TRACKS) do
			box(TRACK, "TrackBed", xa, DECK_Y, tz - 3.2, xb, DECK_Y + 0.4, tz + 3.2, Color3.fromRGB(84, 82, 78), M.Slate)
			for _, s in ipairs({ -1.55, 1.55 }) do
				box(TRACK, "Rail", xa, DECK_Y + 0.4, tz + s - 0.14, xb, DECK_Y + 0.85, tz + s + 0.14, RAIL, M.Metal)
			end
		end
		-- trough between the tracks (cables)
		box(TRACK, "CableTrough", xa, DECK_Y, -1244.0, xb, DECK_Y + 0.55, -1242.0, Color3.fromRGB(108, 106, 100), M.Concrete)
	end
	-- sleepers (only where players can see them up close)
	for x = -260, 320, 2.4 do
		for _, tz in ipairs(TRACKS) do
			box(TRACK, "Sleeper", x - 0.45, DECK_Y + 0.4, tz - 2.6, x + 0.45, DECK_Y + 0.55, tz + 2.6, Color3.fromRGB(110, 108, 104), M.Concrete)
		end
	end
	-- piers + catenary gantries every 40 studs
	for x = X0 + 20, X1 - 20, 40 do
		local onIsland = x > -150 and x < 150
		local yBase = onIsland and -0.1 or -80
		box(PIERS, "Column", x - 2.5, yBase, -1245.5, x + 2.5, DECK_Y - 6.6, -1240.5, CONC, M.Concrete)
		box(PIERS, "Cap", x - 2.6, DECK_Y - 6.6, -1255.4, x + 2.6, DECK_Y - 2.4, -1230.6, CONC, M.Concrete)
		-- masts on the walkways, cross beam, droppers
		for _, mz in ipairs({ -1254.6, -1231.4 }) do
			box(OHLE, "Mast", x - 0.4, DECK_Y + 0.15, mz - 0.4, x + 0.4, DECK_Y + 12.2, mz + 0.4, STEEL, M.Metal)
		end
		box(OHLE, "Gantry", x - 0.35, DECK_Y + 12.2, -1255.0, x + 0.35, DECK_Y + 12.9, -1231.0, STEEL, M.Metal)
		for _, tz in ipairs(TRACKS) do
			box(OHLE, "Dropper", x - 0.1, DECK_Y + 10.6, tz - 0.1, x + 0.1, DECK_Y + 12.2, tz + 0.1, STEEL, M.Metal)
			box(OHLE, "Insulator", x - 0.25, DECK_Y + 10.2, tz - 0.25, x + 0.25, DECK_Y + 10.6, tz + 0.25, Color3.fromRGB(160, 80, 60), M.Glass)
		end
	end
	for x = X0, X1 - 40, 40 do
		for _, tz in ipairs(TRACKS) do
			box(OHLE, "ContactWire", x, DECK_Y + 10.1, tz - 0.05, x + 40, DECK_Y + 10.2, tz + 0.05, Color3.fromRGB(150, 100, 60), M.Metal)
			box(OHLE, "Messenger", x, DECK_Y + 11.9, tz - 0.05, x + 40, DECK_Y + 12.0, tz + 0.05, STEEL, M.Metal)
		end
	end
	-- a red warning lamp on every third gantry (blinks via HollowBlink in HollowDayNight)
	for x = X0 + 20, X1 - 20, 120 do
		local lamp = box(OHLE, "WarnLamp", x - 0.3, DECK_Y + 12.9, -1255.3, x + 0.3, DECK_Y + 13.5, -1254.7, Color3.fromRGB(255, 40, 30), M.Neon)
		CS:AddTag(lamp, "HollowBlink")
	end
	-- ground strip under the railway outside the island so the piers don't stand in the void
	box(V, "RailCorridorGround", X0 - 80, -1.7, -1268, X1 + 80, -0.7, -1100, Color3.fromRGB(38, 40, 44), M.Asphalt)
	V.Parent = root
	return V
end

-- mid-rise silhouettes north of the railway: what the player sees past the train from the window
function R.buildBackdrop(root)
	local B = Instance.new("Model"); B.Name = "RailBackdrop"
	local rng = Random.new(1246)
	local x = -300
	while x < 360 do
		local w = rng:NextNumber(16, 34)
		local d = rng:NextNumber(18, 30)
		local h = rng:NextNumber(26, 95)
		local z0 = -1222 + rng:NextNumber(-2, 10)
		local shade = rng:NextNumber(0.07, 0.13)
		local body = box(B, "Block", x, -0.7, z0 - d, x + w, h, z0, Color3.new(shade, shade * 1.05, shade * 1.2), M.Concrete)
		-- floor bands on the face toward the railway
		for y = 10, h - 4, 9 do
			box(B, "Band", x + 0.3, y, z0, x + w - 0.3, y + 0.5, z0 + 0.15, Color3.new(shade + 0.05, shade + 0.05, shade + 0.07), M.Concrete)
			-- lit windows: clustered, ~35% of floors, mixed temperature
			if rng:NextNumber() < 0.35 then
				local warm = rng:NextNumber() < 0.7
				local n = rng:NextInteger(1, math.max(1, math.floor(w / 5)))
				local wx = x + rng:NextNumber(1, 4)
				for _ = 1, n do
					if wx + 3 > x + w - 1 then break end
					local lw = box(B, "LitWindow", wx, y + 2, z0 + 0.05, wx + 3, y + 5.5, z0 + 0.2,
						warm and Color3.fromRGB(150, 110, 70) or Color3.fromRGB(110, 130, 160), M.Neon)
					CS:AddTag(lw, "HollowNeon")
					wx += rng:NextNumber(3.6, 6)
				end
			end
		end
		if rng:NextNumber() < 0.4 then
			local tank = box(B, "RoofBox", x + w * 0.3, h, z0 - d * 0.6, x + w * 0.3 + 4, h + 3, z0 - d * 0.6 + 4, Color3.new(shade, shade, shade), M.Metal)
		end
		if rng:NextNumber() < 0.3 then
			local red = box(B, "AviationLamp", x + w / 2 - 0.3, h, z0 - d / 2 - 0.3, x + w / 2 + 0.3, h + 0.6, z0 - d / 2 + 0.3, Color3.fromRGB(255, 40, 30), M.Neon)
			CS:AddTag(red, "HollowBlink")
		end
		x += w + rng:NextNumber(1.5, 6)
	end
	B.Parent = root
	return B
end

-- one commuter car, centred on its Root (rail top, car centre); local -Z is forward
local function buildCar(index, nCars)
	local car = Instance.new("Model"); car.Name = "Car" .. index
	local STAIN = Color3.fromRGB(194, 197, 201)
	local BAND = Color3.fromRGB(0, 104, 108)       -- deep teal (original livery)
	local LINE = Color3.fromRGB(232, 120, 40)
	local GLASS = Color3.fromRGB(40, 50, 56)
	local DARK = Color3.fromRGB(30, 30, 32)
	local L2, Wd = 22, 4.3
	local root = P(car, "Root", Vector3.new(1, 1, 1), CFrame.new(), STAIN, M.SmoothPlastic, { Transparency = 1 })
	local function b(name, x0, y0, z0, x1, y1, z1, col, mat, props)
		return box(car, name, x0, y0, z0, x1, y1, z1, col, mat, props)
	end
	-- underframe, equipment, bogies
	b("Underframe", -4.0, 1.7, -L2 + 0.4, 4.0, 2.6, L2 - 0.4, DARK, M.Metal)
	for _, z in ipairs({ -8, -3, 4, 9 }) do
		b("Equipment", -3.2, 0.95, z - 1.6, 3.2, 1.7, z + 1.6, Color3.fromRGB(44, 46, 48), M.Metal)
	end
	for _, bz in ipairs({ -15.5, 15.5 }) do
		b("BogieFrame", -2.9, 0.7, bz - 3.4, 2.9, 1.7, bz + 3.4, Color3.fromRGB(36, 36, 38), M.Metal)
		for _, wz in ipairs({ -2.4, 2.4 }) do
			for _, wx in ipairs({ -1.55, 1.55 }) do
				local w = P(car, "Wheel", Vector3.new(0.35, 2.5, 2.5), CFrame.new(wx, 1.25, bz + wz), Color3.fromRGB(70, 66, 62), M.Metal)
				w.Shape = Enum.PartType.Cylinder
			end
		end
	end
	-- side walls with windows and doors: doors at z = -16.5, -5.5, 5.5, 16.5 (3.8 wide)
	local doors = { -16.5, -5.5, 5.5, 16.5 }
	local function side(sx)
		local xo, xi = sx * Wd, sx * (Wd - 0.25)
		local xa, xb = math.min(xo, xi), math.max(xo, xi)
		local edges = { -L2 + 0.5 }
		local segs = {}
		local z = -L2 + 0.5
		for _, dz in ipairs(doors) do
			table.insert(segs, { z, dz - 1.9 })
			z = dz + 1.9
		end
		table.insert(segs, { z, L2 - 0.5 })
		for _, s in ipairs(segs) do
			local za, zb = s[1], s[2]
			b("Skirt", xa, 2.6, za, xb, 5.4, zb, STAIN, M.Metal)
			b("Header", xa, 8.6, za, xb, 10.4, zb, STAIN, M.Metal)
			-- window piers: windows ~4 long with 0.6 piers
			local n = math.max(1, math.floor((zb - za) / 4.6 + 0.5))
			local step = (zb - za) / n
			for k = 0, n do
				local pz = za + k * step
				b("WinPier", xa, 5.4, math.max(za, pz - 0.3), xb, 8.6, math.min(zb, pz + 0.3), STAIN, M.Metal)
			end
			for k = 0, n - 1 do
				b("Window", xa + 0.08, 5.4, za + k * step + 0.3, xb - 0.08, 8.6, za + (k + 1) * step - 0.3, GLASS, M.Glass,
					{ Transparency = 0.45, CastShadow = false })
			end
			-- livery: teal band + orange pinstripe below the windows
			local bo = sx > 0 and xb or xa
			b("Band", bo - 0.03, 4.5, za, bo + 0.03, 5.2, zb, BAND, M.SmoothPlastic)
			b("Pinstripe", bo - 0.03, 4.15, za, bo + 0.03, 4.35, zb, LINE, M.SmoothPlastic)
		end
		for _, dz in ipairs(doors) do
			b("DoorFrame", xa - 0.02, 2.6, dz - 1.9, xb + 0.02, 2.75, dz + 1.9, DARK, M.Metal)
			b("DoorTop", xa, 9.2, dz - 1.9, xb, 10.4, dz + 1.9, STAIN, M.Metal)
			for _, half in ipairs({ -1, 1 }) do
				local za2, zb2 = dz + (half < 0 and -1.9 or 0.02), dz + (half < 0 and -0.02 or 1.9)
				b("DoorLeaf", xa + 0.05, 2.75, za2, xb - 0.05, 5.6, zb2, STAIN, M.Metal)
				b("DoorLeaf", xa + 0.05, 8.4, za2, xb - 0.05, 9.2, zb2, STAIN, M.Metal)
				b("DoorLeaf", xa + 0.05, 5.6, za2, xb - 0.05, 8.4, za2 + 0.25, STAIN, M.Metal)
				b("DoorLeaf", xa + 0.05, 5.6, zb2 - 0.25, xb - 0.05, 8.4, zb2, STAIN, M.Metal)
				b("DoorGlass", xa + 0.1, 5.6, za2 + 0.25, xb - 0.1, 8.4, zb2 - 0.25, GLASS, M.Glass, { Transparency = 0.45, CastShadow = false })
			end
		end
		-- interior window light thrown outward (makes moving window shapes on nearby walls)
		local emitter = b("WindowLight", sx * (Wd - 0.65), 6.0, -6, sx * (Wd - 0.45), 8.0, 6,
			DARK, M.SmoothPlastic, { Transparency = 1, CastShadow = false })
		local sl = Instance.new("SurfaceLight")
		sl.Face = sx > 0 and Enum.NormalId.Right or Enum.NormalId.Left
		sl.Range = 26; sl.Brightness = 2.2; sl.Angle = 80; sl.Shadows = true
		sl.Color = Color3.fromRGB(226, 236, 255)
		sl.Parent = emitter
	end
	side(1); side(-1)
	-- roof
	b("Roof", -Wd, 10.4, -L2 + 0.3, Wd, 11.0, L2 - 0.3, Color3.fromRGB(150, 152, 156), M.Metal)
	b("RoofCurve", -Wd + 0.4, 11.0, -L2 + 0.6, Wd - 0.4, 11.35, L2 - 0.6, Color3.fromRGB(140, 142, 146), M.Metal)
	for _, z in ipairs({ -10, 10 }) do
		b("RoofAC", -2.4, 11.35, z - 3, 2.4, 12.4, z + 3, Color3.fromRGB(176, 178, 180), M.Metal)
	end
	if index == 2 or index == 3 then
		-- pantograph (folded diamond)
		b("PantoBase", -1.6, 11.35, -16, 1.6, 11.7, -12, DARK, M.Metal)
		local arm = P(car, "PantoArm", Vector3.new(0.2, 0.2, 5.2), CFrame.new(0, 13.9, -14) * CFrame.Angles(math.rad(48), 0, 0), DARK, M.Metal)
		local arm2 = P(car, "PantoArm", Vector3.new(0.2, 0.2, 5.2), CFrame.new(0, 13.9, -14) * CFrame.Angles(math.rad(-48), 0, 0), DARK, M.Metal)
		b("PantoHead", -2.2, 15.75, -14.25, 2.2, 15.95, -13.75, DARK, M.Metal)
	end
	-- interior: floor, bench seats, ceiling with fluorescent strips, grab rails
	b("Floor", -Wd + 0.25, 2.6, -L2 + 0.5, Wd - 0.25, 2.8, L2 - 0.5, Color3.fromRGB(120, 116, 110), M.SmoothPlastic)
	local segZ = { { -L2 + 0.8, -18.6 }, { -14.4, -7.6 }, { -3.4, 3.4 }, { 7.6, 14.4 }, { 18.6, L2 - 0.8 } }
	for _, s in ipairs(segZ) do
		for _, sx in ipairs({ -1, 1 }) do
			local xa, xb = sx > 0 and 2.9 or -4.05, sx > 0 and 4.05 or -2.9
			b("Seat", xa, 2.8, s[1], xb, 4.0, s[2], Color3.fromRGB(46, 86, 110), M.Fabric)
			local bx0, bx1 = sx > 0 and 3.7 or -4.05, sx > 0 and 4.05 or -3.7
			b("SeatBack", bx0, 4.0, s[1], bx1, 5.35, s[2], Color3.fromRGB(46, 86, 110), M.Fabric)
		end
	end
	b("Ceiling", -Wd + 0.25, 10.2, -L2 + 0.5, Wd - 0.25, 10.4, L2 - 0.5, Color3.fromRGB(230, 230, 226), M.SmoothPlastic)
	for _, sx in ipairs({ -1.6, 1.6 }) do
		b("Fluoro", sx - 0.2, 10.05, -L2 + 1.5, sx + 0.2, 10.2, L2 - 1.5, Color3.fromRGB(236, 242, 255), M.Neon)
		b("GrabRail", sx * 1.6 - 0.05, 8.8, -L2 + 1.5, sx * 1.6 + 0.05, 8.9, L2 - 1.5, Color3.fromRGB(180, 180, 182), M.Metal)
	end
	local glow = b("InteriorGlow", -0.5, 9.0, -0.5, 0.5, 9.5, 0.5, DARK, M.SmoothPlastic, { Transparency = 1 })
	local pl = Instance.new("PointLight"); pl.Range = 16; pl.Brightness = 1.3; pl.Color = Color3.fromRGB(226, 236, 255); pl.Parent = glow
	-- ends: gangway (between cars) or cab (front of car 1, back of the last car)
	for _, e in ipairs({ -1, 1 }) do
		local zE = e * L2
		local isCab = (index == 1 and e < 0) or (index == nCars and e > 0)
		local za, zb = math.min(zE, zE - e * 0.5), math.max(zE, zE - e * 0.5)
		if isCab then
			b("CabFace", -Wd, 2.0, za, Wd, 5.6, zb, STAIN, M.Metal)
			b("CabBand", -Wd, 4.3, e < 0 and za - 0.05 or zb, Wd, 5.2, e < 0 and za or zb + 0.05, BAND, M.SmoothPlastic)
			b("Windscreen", -Wd + 0.3, 5.6, za + 0.1, Wd - 0.3, 9.4, zb - 0.1, Color3.fromRGB(16, 18, 20), M.Glass, { Transparency = 0.2 })
			b("CabTop", -Wd, 9.4, za, Wd, 10.6, zb, STAIN, M.Metal)
			local dest = b("DestSign", -2.0, 9.5, e < 0 and za - 0.06 or zb, 2.0, 10.4, e < 0 and za or zb + 0.06, Color3.fromRGB(10, 10, 10), M.SmoothPlastic)
			local g = Instance.new("SurfaceGui"); g.Face = e < 0 and Enum.NormalId.Front or Enum.NormalId.Back
			g.LightInfluence = 0; g.Brightness = 1.6; g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; g.PixelsPerStud = 50
			local t = Instance.new("TextLabel"); t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = 1
			t.Text = "各停  夜霧台"; t.TextColor3 = Color3.fromRGB(255, 160, 40); t.TextScaled = true; t.Font = Enum.Font.Arcade
			t.Parent = g; g.Parent = dest
			local fz = e < 0 and za - 0.08 or zb + 0.08
			for _, hx in ipairs({ -2.8, 2.8 }) do
				local hl = b("Headlight", hx - 0.6, 3.0, math.min(fz, fz + e * 0.08), hx + 0.6, 3.7, math.max(fz, fz + e * 0.08), Color3.fromRGB(255, 250, 230), M.Neon)
				local tl = b("Taillight", hx - 0.6, 2.25, math.min(fz, fz + e * 0.08), hx + 0.6, 2.85, math.max(fz, fz + e * 0.08), Color3.fromRGB(255, 30, 20), M.Neon)
				hl:SetAttribute("End", e); tl:SetAttribute("End", e)
			end
			local beamPart = b("HeadBeam", -0.5, 3.2, e < 0 and za - 0.6 or zb + 0.1, 0.5, 3.6, e < 0 and za - 0.1 or zb + 0.6, DARK, M.SmoothPlastic, { Transparency = 1 })
			beamPart:SetAttribute("End", e)
			local sp = Instance.new("SpotLight"); sp.Face = e < 0 and Enum.NormalId.Front or Enum.NormalId.Back
			sp.Range = 60; sp.Angle = 40; sp.Brightness = 3; sp.Color = Color3.fromRGB(255, 246, 220); sp.Shadows = false
			sp.Parent = beamPart
		else
			b("EndWall", -Wd, 2.6, za, -1.4, 10.4, zb, STAIN, M.Metal)
			b("EndWall", 1.4, 2.6, za, Wd, 10.4, zb, STAIN, M.Metal)
			b("EndWall", -1.4, 8.8, za, 1.4, 10.4, zb, STAIN, M.Metal)
			b("Gangway", -1.6, 2.6, e < 0 and zE - 0.6 or zE, 1.6, 9.0, e < 0 and zE or zE + 0.6, DARK, M.Fabric)
		end
	end
	-- weld everything to the root; parts are unanchored so moving the root moves the car
	for _, d in ipairs(car:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false; d.CanQuery = false; d.CanTouch = false; d.Massless = true
			if d ~= root then
				d.Anchored = false
				local wc = Instance.new("WeldConstraint"); wc.Part0 = root; wc.Part1 = d; wc.Parent = d
			end
		end
	end
	car.PrimaryPart = root
	return car
end

function R.buildTrain(nCars)
	nCars = nCars or 4
	local props = game.ReplicatedStorage:FindFirstChild("HollowProps")
	if not props then props = Instance.new("Folder"); props.Name = "HollowProps"; props.Parent = game.ReplicatedStorage end
	local old = props:FindFirstChild("Train"); if old then old:Destroy() end
	local train = Instance.new("Model"); train.Name = "Train"
	for i = 1, nCars do
		local car = buildCar(i, nCars)
		-- cars laid out behind each other (car 1 at the front, along -Z)
		car:PivotTo(CFrame.new(0, 0, (i - 1) * 45.2))
		car.Parent = train
	end
	train:SetAttribute("CarPitch", 45.2)
	train:SetAttribute("Cars", nCars)
	train.Parent = props
	return train
end

function R.build(opts)
	opts = opts or {}
	local lab = workspace:FindFirstChild("_HeroLab")
	assert(lab, "HollowRailway: workspace._HeroLab not found")
	local root = lab:FindFirstChild("Prologue")
	if not root then root = Instance.new("Folder"); root.Name = "Prologue"; root.Parent = lab end
	for _, n in ipairs({ "Railway", "RailBackdrop" }) do
		local o = root:FindFirstChild(n)
		if o and opts.rebuild then o:Destroy() end
	end
	if not root:FindFirstChild("Railway") then R.buildViaduct(root) end
	task.wait()
	if not root:FindFirstChild("RailBackdrop") then R.buildBackdrop(root) end
	task.wait()
	local props = game.ReplicatedStorage:FindFirstChild("HollowProps")
	if opts.rebuild or not (props and props:FindFirstChild("Train")) then R.buildTrain(4) end
	return root
end

return R
