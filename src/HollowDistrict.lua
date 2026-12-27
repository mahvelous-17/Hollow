-- HollowDistrict: new building types and walkable paths so the city stops repeating one street.
-- Urban-design rules (vault: wiki/syntheses/hollow-urban-design-rules):
--   serial vision (each bend reveals a new view), closure (every straight run ends on a landmark),
--   level change (stairs and terraces), contrast (old low wood beside new stepped towers),
--   a hierarchy of street widths (road > lane > alley), and a reward at each dead end.
-- Builders take O = front-bottom-centre, local -Z faces the path, body extends to +Z.
local CS = game:GetService("CollectionService")
local D = {}

local function P(parent, name, size, cf, col, mat, props)
	local p = Instance.new("Part")
	p.Name = name; p.Size = size; p.CFrame = cf; p.Color = col
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = true; p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
	if size.Magnitude < 1.2 then p.CastShadow = false; p.CanCollide = false end
	if props then for k, v in pairs(props) do p[k] = v end end
	p.Parent = parent
	return p
end
local function W(parent, name, size, cf, col, mat)
	local p = Instance.new("WedgePart")
	p.Name = name; p.Size = size; p.CFrame = cf; p.Color = col; p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = true; p.CanTouch = false; p.Parent = parent
	return p
end
local function text(p, face, str, col, bg, font, night, pps)
	local g = Instance.new("SurfaceGui")
	g.Face = face; g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; g.PixelsPerStud = pps or 40
	g.LightInfluence = night and 0 or 1; g.Brightness = night and 1.4 or 1
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = bg and 0 or 1
	if bg then t.BackgroundColor3 = bg end
	t.TextColor3 = col; t.Text = str; t.TextScaled = true; t.Font = font or Enum.Font.GothamBold
	t.Parent = g; g.Parent = p
	if night then CS:AddTag(g, "HollowSign") end
	return g
end
local function light(p, kind, col, range, bright, face)
	local l = Instance.new(kind)
	l.Color = col; l.Range = range; l.Brightness = bright; l.Shadows = false
	if face then l.Face = face end
	l.Parent = p
	CS:AddTag(l, "HollowNightLight")
	return l
end

-- gable roof over a W x Dp footprint, ridge along X, eave at y0 (local to cf)
local function gable(m, cf, Wd, Dp, y0, pitch, over, col, mat, wallCol)
	local a = math.rad(pitch)
	local h = Dp / 2 + over
	local L = h / math.cos(a)
	local rise = (Dp / 2) * math.tan(a)
	for s = -1, 1, 2 do
		local zc = Dp / 2 + s * (h / 2)
		local yc = y0 + ((Dp / 2) - math.abs(zc - Dp / 2)) * math.tan(a) + 0.25
		local r = P(m, "Roof", Vector3.new(Wd + over * 1.2, 0.5, L), cf * CFrame.new(0, yc, zc) * CFrame.Angles(s * a, 0, 0), col, mat)
		r.CanCollide = true
		-- tile courses
		for k = 1, math.floor(L / 1.4) do
			P(m, "TileCourse", Vector3.new(Wd + over * 1.2, 0.12, 0.18), r.CFrame * CFrame.new(0, 0.3, -L / 2 + k * 1.4 - 0.3), col:Lerp(Color3.new(0, 0, 0), 0.25), mat)
		end
		-- fascia board along the eave
		P(m, "EaveBoard", Vector3.new(Wd + over * 1.2, 0.5, 0.25), r.CFrame * CFrame.new(0, -0.05, s * L / 2), Color3.fromRGB(58, 44, 34), Enum.Material.WoodPlanks)
	end
	P(m, "Ridge", Vector3.new(Wd + over * 1.2 + 0.2, 0.6, 0.9), cf * CFrame.new(0, y0 + rise + 0.55, Dp / 2), col:Lerp(Color3.new(0, 0, 0), 0.3), mat)
	for sx = -1, 1, 2 do
		local x = sx * (Wd / 2 - 0.2)
		W(m, "Gable", Vector3.new(0.4, rise, Dp / 2), cf * CFrame.new(x, y0 + rise / 2, Dp / 4), wallCol)
		W(m, "Gable", Vector3.new(0.4, rise, Dp / 2), cf * CFrame.new(x, y0 + rise / 2, Dp * 3 / 4) * CFrame.Angles(0, math.pi, 0), wallCol)
	end
	-- gutter + downpipe on the front eave
	local gz = -over + 0.1
	P(m, "Gutter", Vector3.new(Wd + over, 0.35, 0.35), cf * CFrame.new(0, y0 - over * math.tan(a) - 0.1, gz), Color3.fromRGB(150, 96, 60), Enum.Material.Metal, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(Wd + over, 0.35, 0.35) })
	P(m, "Downpipe", Vector3.new(0.3, y0, 0.3), cf * CFrame.new(Wd / 2 + 0.1, y0 / 2, 0.2), Color3.fromRGB(150, 96, 60), Enum.Material.Metal)
	return rise
end

---------------------------------------------------------------------------------------------
-- 1. Old two-storey wooden shophouse (Showa-era nagaya/machiya type). Original signage.
--    opts: width, kind ("soba","sake","tobacco","closed","house","bar"), roof ("tile","tin"),
--    siding ("plaster","board"), name, seed
---------------------------------------------------------------------------------------------
local SHOPS = {
	soba = { "手打そば 杉の屋", Color3.fromRGB(32, 46, 70), "そば" },
	sake = { "酒 たまき商店", Color3.fromRGB(110, 40, 34), "酒" },
	tobacco = { "たばこ 文具 ほしの", Color3.fromRGB(170, 40, 40), "たばこ" },
	bar = { "立呑み 灯", Color3.fromRGB(60, 34, 24), "呑" },
	kissa = { "喫茶 ミモザ", Color3.fromRGB(40, 70, 52), "珈琲" },
	sento = { "ゆ", Color3.fromRGB(40, 60, 120), "ゆ" },
}
function D.shophouse(parent, O, opts)
	opts = opts or {}
	local rng = Random.new(opts.seed or 1)
	local m = Instance.new("Model"); m.Name = "Shophouse"; m.Parent = parent
	local Wd = opts.width or 9
	local Dp = opts.depth or 10
	local G, F2 = 9.5, 8
	local kind = opts.kind or "soba"
	local WOOD = Color3.fromRGB(78, 56, 40):Lerp(Color3.fromRGB(46, 36, 30), rng:NextNumber(0, 0.6))
	local WALL = (opts.siding == "board") and Color3.fromRGB(52, 44, 40) or Color3.fromRGB(222, 212, 192):Lerp(Color3.fromRGB(196, 186, 168), rng:NextNumber())
	local WALLMAT = (opts.siding == "board") and Enum.Material.WoodPlanks or Enum.Material.Plaster
	local tin = opts.roof == "tin"
	local ROOF = tin and Color3.fromRGB(120, 70, 52) or Color3.fromRGB(70, 72, 78)
	local ROOFMAT = tin and Enum.Material.CorrodedMetal or Enum.Material.Slate
	local H = G + F2

	P(m, "Plinth", Vector3.new(Wd, 0.6, Dp), O * CFrame.new(0, 0.3, Dp / 2), Color3.fromRGB(120, 118, 112), Enum.Material.Concrete)
	-- side and back walls
	for sx = -1, 1, 2 do
		P(m, "SideWall", Vector3.new(0.4, H, Dp), O * CFrame.new(sx * (Wd / 2 - 0.2), H / 2, Dp / 2), WALL, WALLMAT)
		P(m, "CornerPost", Vector3.new(0.5, H, 0.5), O * CFrame.new(sx * (Wd / 2 - 0.25), H / 2, 0.1), WOOD, Enum.Material.Wood)
	end
	P(m, "BackWall", Vector3.new(Wd, H, 0.4), O * CFrame.new(0, H / 2, Dp - 0.2), WALL, WALLMAT)
	P(m, "Floor2", Vector3.new(Wd - 0.8, 0.5, Dp - 0.8), O * CFrame.new(0, G, Dp / 2), WOOD, Enum.Material.WoodPlanks)
	P(m, "Beam", Vector3.new(Wd, 0.7, 0.5), O * CFrame.new(0, G - 0.2, 0.1), WOOD, Enum.Material.Wood)

	-- ground floor: shopfront recessed 1.2 with a lit interior
	local rz = 1.2
	local interior = P(m, "ShopBack", Vector3.new(Wd - 0.8, G - 0.6, 0.3), O * CFrame.new(0, G / 2 + 0.3, Dp - 1.5), Color3.fromRGB(214, 196, 160), Enum.Material.Plaster)
	P(m, "ShopFloor", Vector3.new(Wd - 0.8, 0.1, Dp - 1.6), O * CFrame.new(0, 0.65, Dp / 2), Color3.fromRGB(96, 90, 82), Enum.Material.Slate)
	P(m, "ShopCeil", Vector3.new(Wd - 0.8, 0.2, Dp - 1.6), O * CFrame.new(0, G - 0.7, Dp / 2 + 0.4), Color3.fromRGB(150, 120, 90), Enum.Material.WoodPlanks)
	local lamp = P(m, "ShopLamp", Vector3.new(1.2, 0.2, 1.2), O * CFrame.new(0, G - 0.85, Dp / 2), Color3.fromRGB(255, 230, 190), Enum.Material.Neon)
	light(lamp, "PointLight", Color3.fromRGB(255, 196, 140), 14, 1.1)
	-- counter / shelves
	if kind ~= "closed" and kind ~= "house" then
		P(m, "Counter", Vector3.new(Wd - 3, 3.2, 1.2), O * CFrame.new(0, 2.2, Dp - 4), WOOD, Enum.Material.Wood)
		for k = 1, 3 do
			P(m, "Shelf", Vector3.new(Wd - 1.6, 0.15, 0.9), O * CFrame.new(0, 2 + k * 1.6, Dp - 2), Color3.fromRGB(150, 120, 90), Enum.Material.Wood)
			for j = 1, math.floor(Wd / 1.3) do
				P(m, "Goods", Vector3.new(0.5, 0.9, 0.5), O * CFrame.new(-Wd / 2 + 0.4 + j * 1.15, 2.55 + k * 1.6, Dp - 2), Color3.fromHSV(rng:NextNumber(), rng:NextNumber(0.2, 0.7), rng:NextNumber(0.4, 0.9)))
			end
		end
	end
	-- sliding front: wooden lattice (koshi) on the sides, glass doors in the middle
	local doorW = math.min(5, Wd - 3)
	for sx = -1, 1, 2 do
		local panelW = (Wd - doorW) / 2 - 0.4
		local px = sx * (doorW / 2 + panelW / 2)
		P(m, "Kamachi", Vector3.new(panelW, 0.3, 0.3), O * CFrame.new(px, 1, rz), WOOD, Enum.Material.Wood)
		P(m, "Kamachi", Vector3.new(panelW, 0.3, 0.3), O * CFrame.new(px, G - 0.8, rz), WOOD, Enum.Material.Wood)
		for k = 0, math.floor(panelW / 0.35) do
			P(m, "Koshi", Vector3.new(0.12, G - 1.8, 0.2), O * CFrame.new(px - panelW / 2 + 0.1 + k * 0.35, G / 2 - 0.1, rz), WOOD, Enum.Material.Wood)
		end
		P(m, "Shoji", Vector3.new(panelW, G - 1.8, 0.05), O * CFrame.new(px, G / 2 - 0.1, rz + 0.25), Color3.fromRGB(250, 238, 214), Enum.Material.SmoothPlastic, { Transparency = 0.1 })
	end
	if kind == "closed" then
		local sh = P(m, "Shutter", Vector3.new(doorW, G - 1.4, 0.15), O * CFrame.new(0, G / 2 - 0.1, rz), Color3.fromRGB(150, 152, 150), Enum.Material.CorrodedMetal)
		text(sh, Enum.NormalId.Front, "貸店舗", Color3.fromRGB(200, 40, 40), nil, Enum.Font.GothamBold, false, 20)
		for k = 1, 14 do P(m, "ShutterRib", Vector3.new(doorW, 0.06, 0.05), O * CFrame.new(0, 1 + k * 0.55, rz - 0.09), Color3.fromRGB(120, 122, 120), Enum.Material.Metal) end
	else
		for k = -1, 1, 2 do
			P(m, "DoorFrame", Vector3.new(0.2, G - 1.4, 0.25), O * CFrame.new(k * doorW / 4, G / 2 - 0.1, rz), WOOD, Enum.Material.Wood)
		end
		P(m, "DoorGlass", Vector3.new(doorW, G - 1.6, 0.06), O * CFrame.new(0, G / 2 - 0.1, rz + 0.05), Color3.fromRGB(200, 220, 230), Enum.Material.Glass, { Transparency = 0.6 })
	end
	-- hisashi: little tiled eave over the shopfront
	local ha = math.rad(22)
	local hs = P(m, "Hisashi", Vector3.new(Wd + 0.6, 0.3, 2.6), O * CFrame.new(0, G + 0.15, -0.9) * CFrame.Angles(-ha, 0, 0), ROOF, ROOFMAT)
	for k = 1, 3 do P(m, "TileCourse", Vector3.new(Wd + 0.6, 0.1, 0.15), hs.CFrame * CFrame.new(0, 0.2, -1.3 + k * 0.75), ROOF:Lerp(Color3.new(), 0.25), ROOFMAT) end
	-- signboard on the eave (kanban) and noren in the doorway
	local info = SHOPS[kind]
	if info then
		local kb = P(m, "Kanban", Vector3.new(math.min(Wd - 1, 7), 1.5, 0.3), O * CFrame.new(0, G + 1.6, -0.2), Color3.fromRGB(40, 30, 24), Enum.Material.Wood)
		text(kb, Enum.NormalId.Front, opts.name or info[1], Color3.fromRGB(240, 226, 196), nil, Enum.Font.Antique, false)
		local nw = doorW - 0.4
		for k = 0, 3 do
			local n = P(m, "Noren", Vector3.new(nw / 4 - 0.08, 2.4, 0.05), O * CFrame.new(-nw / 2 + nw / 8 + k * nw / 4, G - 2.2, rz - 0.4), info[2], Enum.Material.Fabric)
			if k == 1 or k == 2 then
				local glyph = info[3]
				local idx = k == 2 and 1 or 2 -- local +X reads as the viewer's left, so the first glyph goes on k == 2
				local ch = utf8.len(glyph) >= 2 and (idx == 1 and glyph:sub(1, utf8.offset(glyph, 2) - 1) or glyph:sub(utf8.offset(glyph, 2))) or (idx == 1 and glyph or "")
				if ch ~= "" then text(n, Enum.NormalId.Front, ch, Color3.fromRGB(245, 240, 230), nil, Enum.Font.Antique, false) end
			end
		end
		P(m, "NorenRod", Vector3.new(nw + 0.4, 0.12, 0.12), O * CFrame.new(0, G - 0.95, rz - 0.4), Color3.fromRGB(60, 50, 40), Enum.Material.Wood)
	end
	-- lantern at the door for bars / soba
	if kind == "bar" or kind == "soba" or kind == "kissa" then
		local lp = P(m, "Chochin", Vector3.new(1.1, 1.6, 1.1), O * CFrame.new(Wd / 2 - 0.9, G - 1.6, -0.5), (kind == "bar") and Color3.fromRGB(220, 60, 40) or Color3.fromRGB(250, 236, 200), Enum.Material.Neon, { Shape = Enum.PartType.Cylinder })
		lp.Size = Vector3.new(1.6, 1.1, 1.1); lp.CFrame = lp.CFrame * CFrame.Angles(0, 0, math.pi / 2)
		lp.Color = (kind == "bar") and Color3.fromRGB(200, 60, 40) or Color3.fromRGB(236, 196, 150); lp.Transparency = 0.2
		CS:AddTag(lp, "HollowNeon")
		for cy = -1, 1, 2 do
			P(m, "ChochinCap", Vector3.new(0.25, 0.8, 0.8), lp.CFrame * CFrame.new(cy * 0.85, 0, 0), Color3.fromRGB(26, 24, 22), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder })
		end
		light(lp, "PointLight", Color3.fromRGB(255, 150, 100), 9, 0.9)
	end

	-- upper floor: lattice window, sometimes a little balcony rail and laundry
	local uy = G + F2 / 2
	local ww = Wd - 3
	P(m, "UpperFront", Vector3.new(Wd, F2, 0.4), O * CFrame.new(0, uy + 0.25, 0.2), WALL, WALLMAT)
	local win = P(m, "UpperWin", Vector3.new(ww, 3.2, 0.42), O * CFrame.new(0, uy + 0.4, 0.2), Color3.fromRGB(30, 28, 26), Enum.Material.Glass)
	local lit = rng:NextNumber() < 0.55
	if lit then win.Color = Color3.fromRGB(255, 214, 160); win.Material = Enum.Material.Neon; CS:AddTag(win, "HollowNeon") end
	for k = 0, math.floor(ww / 0.6) do
		P(m, "WinLattice", Vector3.new(0.08, 3.2, 0.1), O * CFrame.new(-ww / 2 + k * 0.6, uy + 0.4, -0.05), WOOD, Enum.Material.Wood)
	end
	P(m, "WinFrame", Vector3.new(ww + 0.4, 0.25, 0.3), O * CFrame.new(0, uy + 2.1, -0.05), WOOD, Enum.Material.Wood)
	P(m, "WinFrame", Vector3.new(ww + 0.4, 0.25, 0.5), O * CFrame.new(0, uy - 1.3, -0.1), WOOD, Enum.Material.Wood)
	if rng:NextNumber() < 0.5 then
		P(m, "Tesuri", Vector3.new(ww + 0.6, 0.15, 0.15), O * CFrame.new(0, uy - 0.2, -0.7), Color3.fromRGB(60, 60, 60), Enum.Material.Metal)
		for k = 0, 4 do P(m, "TesuriBar", Vector3.new(0.08, 1.1, 0.08), O * CFrame.new(-ww / 2 - 0.3 + k * (ww + 0.6) / 4, uy - 0.75, -0.7), Color3.fromRGB(60, 60, 60), Enum.Material.Metal) end
		P(m, "TesuriBase", Vector3.new(ww + 0.6, 0.15, 0.8), O * CFrame.new(0, uy - 1.3, -0.35), Color3.fromRGB(60, 60, 60), Enum.Material.Metal)
		if rng:NextNumber() < 0.5 then
			P(m, "Futon", Vector3.new(2.6, 0.2, 1.6), O * CFrame.new(-0.8, uy - 0.25, -0.75) * CFrame.Angles(math.rad(80), 0, 0), Color3.fromRGB(230, 220, 236), Enum.Material.Fabric)
		end
	end
	-- AC unit hung on the side, meter box, wires
	local acx = (rng:NextNumber() < 0.5) and -1 or 1
	P(m, "AC", Vector3.new(2.2, 1.6, 0.9), O * CFrame.new(acx * (Wd / 2 - 1.6), G + 1.4, -0.5), Color3.fromRGB(228, 228, 220))
	P(m, "ACGrille", Vector3.new(1.2, 1.2, 0.05), O * CFrame.new(acx * (Wd / 2 - 1.3), G + 1.4, -0.97), Color3.fromRGB(70, 70, 70), Enum.Material.DiamondPlate)
	P(m, "Meter", Vector3.new(0.7, 0.9, 0.3), O * CFrame.new(-acx * (Wd / 2 - 0.6), 5, -0.1), Color3.fromRGB(200, 200, 196))
	-- roof
	gable(m, O, Wd, Dp, H, (tin and 18 or 27), 1.4, ROOF, ROOFMAT, WALL)
	-- street clutter in front: plant pots, a bike or a bench, a sign stand
	for k = 1, rng:NextInteger(1, 4) do
		local px = rng:NextNumber(-Wd / 2 + 0.6, Wd / 2 - 0.6)
		if math.abs(px) > doorW / 2 then
			P(m, "Pot", Vector3.new(0.9, 0.9, 0.9), O * CFrame.new(px, 0.95, -0.6), Color3.fromRGB(150, 90, 60), Enum.Material.Slate, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.9, 0.9, 0.9), CFrame = O * CFrame.new(px, 0.95, -0.6) * CFrame.Angles(0, 0, math.pi / 2) })
			P(m, "Plant", Vector3.new(1.3, 1.3, 1.3), O * CFrame.new(px, 1.9, -0.6), Color3.fromRGB(60, 110, 50):Lerp(Color3.fromRGB(110, 130, 60), rng:NextNumber()), Enum.Material.Grass, { Shape = Enum.PartType.Ball })
		end
	end
	if info then
		local st = P(m, "StandSign", Vector3.new(1.4, 2.2, 0.2), O * CFrame.new(-Wd / 2 + 1, 1.9, -1.5) * CFrame.Angles(math.rad(-8), 0.3, 0), Color3.fromRGB(30, 30, 30), Enum.Material.Wood)
		text(st, Enum.NormalId.Front, "本日\nおすすめ", Color3.fromRGB(250, 250, 240), nil, Enum.Font.Antique, false)
	end
	m.WorldPivot = O
	return m
end

---------------------------------------------------------------------------------------------
-- 2. Stepped tower (road-slant setbacks) - landmark that closes a long view.
--    Ground arcade, set back every few floors with planted terraces, chamfered corner, crown frame.
---------------------------------------------------------------------------------------------
function D.steppedTower(parent, O, opts)
	opts = opts or {}
	local m = Instance.new("Model"); m.Name = "SteppedTower"; m.Parent = parent
	local Wd, Dp, FH, G = opts.width or 22, opts.depth or 20, 8.5, 12
	local tiers = opts.tiers or { { 5, 0 }, { 3, 4 }, { 3, 8 } } -- {floors, setback}
	local CL = opts.clad or Color3.fromRGB(196, 190, 178)
	local DARK = Color3.fromRGB(46, 50, 56)
	local rng = Random.new(opts.seed or 3)
	-- ground arcade: columns, deep recessed glass lobby, soffit downlights
	local slabT = P(m, "Podium", Vector3.new(Wd, 0.6, Dp), O * CFrame.new(0, 0.3, Dp / 2), Color3.fromRGB(110, 108, 104), Enum.Material.Granite)
	for k = 0, 4 do
		local x = -Wd / 2 + 1 + k * (Wd - 2) / 4
		P(m, "ArcadeCol", Vector3.new(1.2, G, 1.2), O * CFrame.new(x, G / 2, 0.8), CL, Enum.Material.Concrete)
	end
	P(m, "Lobby", Vector3.new(Wd - 2, G - 1, 0.3), O * CFrame.new(0, G / 2, 4.5), Color3.fromRGB(150, 180, 190), Enum.Material.Glass, { Transparency = 0.4 })
	P(m, "LobbyBack", Vector3.new(Wd - 2, G - 1, 0.4), O * CFrame.new(0, G / 2, 9), Color3.fromRGB(230, 222, 206), Enum.Material.Marble)
	local sof = P(m, "Soffit", Vector3.new(Wd, 0.5, 4.8), O * CFrame.new(0, G - 0.25, 2.4), Color3.fromRGB(70, 70, 72), Enum.Material.Metal)
	for k = -2, 2 do
		local dl = P(m, "Downlight", Vector3.new(0.6, 0.06, 0.6), O * CFrame.new(k * Wd / 5.5, G - 0.52, 2.4), Color3.fromRGB(255, 240, 220), Enum.Material.Neon)
		if k % 2 == 0 then light(dl, "SpotLight", Color3.fromRGB(255, 220, 180), 14, 1.4, Enum.NormalId.Bottom) end
	end
	local nm = P(m, "NamePlate", Vector3.new(10, 1.3, 0.2), O * CFrame.new(0, G + 0.9, -0.15), DARK, Enum.Material.Metal)
	text(nm, Enum.NormalId.Front, opts.name or "夜霧台テラス", Color3.fromRGB(236, 230, 214), nil, Enum.Font.GothamMedium, true)
	for sx = -1, 1, 2 do
		P(m, "Pier", Vector3.new(1.2, G, Dp - 4.5), O * CFrame.new(sx * (Wd / 2 - 0.6), G / 2, 4.5 + (Dp - 4.5) / 2), CL, Enum.Material.Concrete)
	end
	P(m, "GroundBack", Vector3.new(Wd, G, 0.6), O * CFrame.new(0, G / 2, Dp - 0.3), CL, Enum.Material.Concrete)
	-- tiers
	local y = G
	for ti, tier in ipairs(tiers) do
		local n, sb = tier[1], tier[2]
		local fz = sb
		local tw = Wd - (ti - 1) * 2
		local th = n * FH
		local depth = Dp - sb
		local cham = 2.4
		-- floor slab + spandrel bands, ribbon windows
		for f = 0, n - 1 do
			local fy = y + f * FH
			P(m, "Spandrel", Vector3.new(tw - cham * 2, 2.6, 0.6), O * CFrame.new(0, fy + 1.3, fz + 0.3), CL, Enum.Material.Concrete)
			local rib = P(m, "Ribbon", Vector3.new(tw - cham * 2, FH - 2.6, 0.2), O * CFrame.new(0, fy + 2.6 + (FH - 2.6) / 2, fz + 0.9), Color3.fromRGB(40, 52, 62), Enum.Material.Glass, { Reflectance = 0.15 })
			for k = 0, math.floor((tw - cham * 2) / 3) do
				P(m, "Mullion", Vector3.new(0.18, FH - 2.6, 0.35), O * CFrame.new(-(tw - cham * 2) / 2 + k * 3, fy + 2.6 + (FH - 2.6) / 2, fz + 0.75), DARK, Enum.Material.Metal)
			end
			-- office interior: ceiling panel lit on some floors
			local litF = rng:NextNumber() < 0.6
			local ce = P(m, "OfficeCeil", Vector3.new(tw - cham * 2 - 0.4, 0.15, 5), O * CFrame.new(0, fy + FH - 0.2, fz + 3.6), litF and Color3.fromRGB(235, 240, 245) or Color3.fromRGB(60, 62, 66), litF and Enum.Material.Neon or Enum.Material.SmoothPlastic)
			if litF then CS:AddTag(ce, "HollowNeon"); ce.Transparency = 0.1 end
			P(m, "OfficeBack", Vector3.new(tw - cham * 2 - 0.4, FH - 0.4, 0.3), O * CFrame.new(0, fy + FH / 2, fz + 6.2), litF and Color3.fromRGB(200, 204, 206) or Color3.fromRGB(40, 42, 46))
			P(m, "FloorSlab", Vector3.new(tw - 0.2, 0.4, depth), O * CFrame.new(0, fy + 0.2, fz + depth / 2), Color3.fromRGB(120, 118, 114), Enum.Material.Concrete)
		end
		-- chamfered corners (45 deg) as solid cladding with slot windows
		for sx = -1, 1, 2 do
			local c = P(m, "Chamfer", Vector3.new(cham * 1.45, th, 0.6), O * CFrame.new(sx * (tw / 2 - cham / 2), y + th / 2, fz + cham / 2) * CFrame.Angles(0, -sx * math.rad(45), 0), CL, Enum.Material.Concrete)
			for f = 0, n - 1 do
				P(m, "Slot", Vector3.new(0.5, FH - 3, 0.65), c.CFrame * CFrame.new(0, -th / 2 + f * FH + FH / 2 + 0.6, 0), Color3.fromRGB(30, 34, 40), Enum.Material.Glass)
			end
			P(m, "Side", Vector3.new(0.6, th, depth - cham), O * CFrame.new(sx * (tw / 2 - 0.3), y + th / 2, fz + cham + (depth - cham) / 2), CL, Enum.Material.Concrete)
			-- side windows in a grid
			for f = 0, n - 1 do
				for k = 1, math.floor((depth - cham - 2) / 4) do
					P(m, "SideWin", Vector3.new(0.65, FH - 3.6, 2.2), O * CFrame.new(sx * (tw / 2 - 0.3), y + f * FH + FH / 2 + 0.6, fz + cham + k * 4), Color3.fromRGB(36, 44, 52), Enum.Material.Glass)
				end
			end
		end
		P(m, "Back", Vector3.new(tw, th, 0.6), O * CFrame.new(0, y + th / 2, Dp - 0.3), CL, Enum.Material.Concrete)
		y = y + th
		-- terrace on top of this tier where the next one steps back
		local nextT = tiers[ti + 1]
		local roofY = y
		local tr = P(m, "TierRoof", Vector3.new(tw, 0.6, depth), O * CFrame.new(0, roofY + 0.3, fz + depth / 2), Color3.fromRGB(128, 126, 120), Enum.Material.Concrete)
		if not nextT then tr.Name = "RoofSlab" end -- so HollowHeroFinish.roof can find it
		if nextT then
			local tdepth = nextT[2] - sb
			-- planted terrace: rail, planter boxes, small trees
			P(m, "TerraceRail", Vector3.new(tw - cham * 2, 0.15, 0.15), O * CFrame.new(0, roofY + 1.9, fz + 0.4), DARK, Enum.Material.Metal)
			P(m, "TerraceGlass", Vector3.new(tw - cham * 2, 1.2, 0.08), O * CFrame.new(0, roofY + 1.2, fz + 0.4), Color3.fromRGB(180, 200, 210), Enum.Material.Glass, { Transparency = 0.55 })
			for k = -1, 1 do
				local px = k * (tw / 3)
				P(m, "Planter", Vector3.new(3.4, 1.2, 1.6), O * CFrame.new(px, roofY + 1.2, fz + tdepth - 1.2), Color3.fromRGB(90, 86, 80), Enum.Material.Concrete)
				P(m, "Shrub", Vector3.new(3.2, 1.5, 1.4), O * CFrame.new(px, roofY + 2.3, fz + tdepth - 1.2), Color3.fromRGB(60, 100, 56), Enum.Material.Grass, { Shape = Enum.PartType.Ball })
				if k == 0 then
					P(m, "TreeTrunk", Vector3.new(0.4, 3, 0.4), O * CFrame.new(px, roofY + 3, fz + tdepth - 1.2), Color3.fromRGB(80, 64, 50), Enum.Material.Wood)
					P(m, "TreeCrown", Vector3.new(3.4, 3, 3.4), O * CFrame.new(px, roofY + 5, fz + tdepth - 1.2), Color3.fromRGB(70, 120, 60), Enum.Material.Grass, { Shape = Enum.PartType.Ball })
				end
			end
			local tl = P(m, "TerraceLight", Vector3.new(tw - cham * 2, 0.1, 0.1), O * CFrame.new(0, roofY + 0.7, fz + 0.5), Color3.fromRGB(255, 210, 150), Enum.Material.Neon)
			CS:AddTag(tl, "HollowNeon")
		end
	end
	-- crown: steel frame with an original ad panel and lit edge
	local cy = y + 0.6
	local cw = Wd - (#tiers - 1) * 2 - 6
	for sx = -1, 1, 2 do P(m, "CrownPost", Vector3.new(0.5, 9, 0.5), O * CFrame.new(sx * cw / 2, cy + 4.5, tiers[#tiers][2] + 2), DARK, Enum.Material.Metal) end
	for k = 0, 2 do P(m, "CrownBrace", Vector3.new(cw, 0.3, 0.3), O * CFrame.new(0, cy + 1 + k * 3.5, tiers[#tiers][2] + 2.6), DARK, Enum.Material.Metal) end
	local ad = P(m, "CrownAd", Vector3.new(cw - 1, 5, 0.3), O * CFrame.new(0, cy + 5.6, tiers[#tiers][2] + 2.2), Color3.fromRGB(20, 22, 30))
	text(ad, Enum.NormalId.Front, opts.ad or "夜霧台\nYOGIRIDAI TERRACE", Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 30, 40), Enum.Font.GothamBlack, true)
	local ab = Instance.new("SurfaceLight"); ab.Face = Enum.NormalId.Front; ab.Range = 10; ab.Brightness = 1; ab.Color = Color3.fromRGB(255, 120, 120); ab.Parent = ad; CS:AddTag(ab, "HollowNightLight")
	m.WorldPivot = O
	return m
end

---------------------------------------------------------------------------------------------
-- 3. Paths: paved lane segments, alley, stair with landings, plaza, hokora (tiny shrine),
--    retaining wall, vending machines, a street tree, bench, lamp.
---------------------------------------------------------------------------------------------
function D.lane(parent, a, b, width, y, opts)
	opts = opts or {}
	local dir = (b - a)
	local L = dir.Magnitude
	local cf = CFrame.lookAt(a:Lerp(b, 0.5), b) -- -Z points along the lane
	local m = Instance.new("Model"); m.Name = opts.name or "Lane"; m.Parent = parent
	local col = opts.color or Color3.fromRGB(138, 126, 118)
	local mat = opts.material or Enum.Material.Brick
	local base = P(m, "Paving", Vector3.new(width, 0.5, L + 0.6), cf * CFrame.new(0, y - 0.25 - a.Y, 0), col, mat)
	base.CanCollide = true
	-- edge kerbs and a covered drain channel on one side
	for sx = -1, 1, 2 do
		P(m, "EdgeStone", Vector3.new(0.6, 0.52, L + 0.6), cf * CFrame.new(sx * (width / 2 - 0.3), y - 0.25 - a.Y + 0.01, 0), Color3.fromRGB(150, 148, 142), Enum.Material.Granite)
	end
	for k = 0, math.floor(L / 3) - 1 do
		P(m, "DrainGrate", Vector3.new(0.8, 0.05, 2.6), cf * CFrame.new(width / 2 - 1, y - a.Y + 0.02, -L / 2 + 1.6 + k * 3), Color3.fromRGB(60, 60, 60), Enum.Material.DiamondPlate)
	end
	-- paving bands every 6 studs (pattern change makes the path read as designed)
	for k = 1, math.floor(L / 6) do
		P(m, "Band", Vector3.new(width - 1.2, 0.03, 0.7), cf * CFrame.new(0, y - a.Y + 0.01, -L / 2 + k * 6), Color3.fromRGB(170, 160, 150), Enum.Material.Granite)
	end
	return m, cf
end

function D.stair(parent, foot, dirCF, width, rise, run, opts)
	-- foot = bottom-centre world position; dirCF = rotation whose -Z points uphill
	opts = opts or {}
	local m = Instance.new("Model"); m.Name = "Stair"; m.Parent = parent
	local steps = math.floor(rise / 0.6 + 0.5)
	local sr, st = rise / steps, run / steps
	local landingAt = opts.landingAt or math.floor(steps / 2)
	local z, yy = 0, 0
	local base = CFrame.new(foot) * dirCF
	for i = 1, steps do
		local depth = (i == landingAt) and 4 or st
		local s = P(m, "Step", Vector3.new(width, sr * i, depth), base * CFrame.new(0, sr * i / 2, -(z + depth / 2)), Color3.fromRGB(160, 156, 148), Enum.Material.Granite)
		s.CanCollide = true
		P(m, "Nosing", Vector3.new(width, 0.08, 0.2), base * CFrame.new(0, sr * i + 0.02, -(z + 0.12)), Color3.fromRGB(70, 70, 70), Enum.Material.Metal)
		z = z + depth
	end
	local total = z
	-- side retaining walls with coping, ivy, handrails
	for sx = -1, 1, 2 do
		-- retaining wall steps up with the stair in 4 segments (a full-height box read as a blank block)
		for seg = 1, 4 do
			local wh = rise * seg / 4 + 1.2
			local wall = P(m, "StairWall", Vector3.new(0.9, wh, total / 4), base * CFrame.new(sx * (width / 2 + 0.45), wh / 2, -(seg - 0.5) * total / 4), Color3.fromRGB(150, 146, 136), Enum.Material.Concrete)
			wall.CanCollide = true
			P(m, "WallCap", Vector3.new(1.1, 0.25, total / 4), base * CFrame.new(sx * (width / 2 + 0.45), wh + 0.12, -(seg - 0.5) * total / 4), Color3.fromRGB(170, 166, 158), Enum.Material.Granite)
		end
		P(m, "Ivy", Vector3.new(0.3, rise * 0.7, total * 0.5), base * CFrame.new(sx * (width / 2 + 0.95), rise * 0.35 + 0.3, -total * 0.3), Color3.fromRGB(58, 96, 48), Enum.Material.Grass)
		local rail = P(m, "Handrail", Vector3.new(0.2, 0.2, math.sqrt(total ^ 2 + rise ^ 2)), base * CFrame.new(sx * (width / 2 - 0.4), rise / 2 + 2.8, -total / 2) * CFrame.Angles(math.atan2(rise, total), 0, 0), Color3.fromRGB(70, 74, 78), Enum.Material.Metal)
		for k = 0, 4 do
			local t = k / 4
			P(m, "RailPost", Vector3.new(0.15, 2.8, 0.15), base * CFrame.new(sx * (width / 2 - 0.4), t * rise + 1.4 + sr, -t * total), Color3.fromRGB(70, 74, 78), Enum.Material.Metal)
		end
	end
	-- step lights in the walls
	for k = 1, 3 do
		local t = k / 4
		local sl = P(m, "StepLight", Vector3.new(0.1, 0.3, 0.8), base * CFrame.new(-(width / 2) + 0.02, t * rise + 0.9, -t * total), Color3.fromRGB(255, 220, 170), Enum.Material.Neon)
		CS:AddTag(sl, "HollowNeon")
		light(sl, "SurfaceLight", Color3.fromRGB(255, 200, 150), 8, 0.8, Enum.NormalId.Right)
	end
	return m, base * CFrame.new(0, rise, -total)
end

function D.hokora(parent, O)
	local m = Instance.new("Model"); m.Name = "Hokora"; m.Parent = parent
	local STONE = Color3.fromRGB(150, 146, 136)
	local VERM = Color3.fromRGB(196, 58, 36)
	P(m, "Base", Vector3.new(4, 1.2, 3.4), O * CFrame.new(0, 0.6, 1.7), STONE, Enum.Material.Granite)
	P(m, "Base2", Vector3.new(3, 0.8, 2.6), O * CFrame.new(0, 1.6, 1.8), STONE, Enum.Material.Granite)
	P(m, "Shrine", Vector3.new(2, 2, 1.8), O * CFrame.new(0, 3, 1.9), Color3.fromRGB(120, 86, 56), Enum.Material.Wood)
	P(m, "ShrineDoor", Vector3.new(1.4, 1.5, 0.1), O * CFrame.new(0, 2.95, 0.98), Color3.fromRGB(70, 50, 36), Enum.Material.WoodPlanks)
	local rf = P(m, "ShrineRoof", Vector3.new(2.8, 0.3, 1.6), O * CFrame.new(0, 4.3, 1.4) * CFrame.Angles(math.rad(-25), 0, 0), Color3.fromRGB(60, 66, 62), Enum.Material.Slate)
	P(m, "ShrineRoof", Vector3.new(2.8, 0.3, 1.6), O * CFrame.new(0, 4.3, 2.4) * CFrame.Angles(math.rad(25), 0, 0), Color3.fromRGB(60, 66, 62), Enum.Material.Slate)
	P(m, "Shimenawa", Vector3.new(2.2, 0.25, 0.25), O * CFrame.new(0, 3.9, 0.9), Color3.fromRGB(220, 200, 150), Enum.Material.Fabric, { Shape = Enum.PartType.Cylinder })
	for k = -1, 1, 2 do
		P(m, "Shide", Vector3.new(0.25, 0.7, 0.05), O * CFrame.new(k * 0.5, 3.45, 0.86), Color3.fromRGB(250, 250, 250))
	end
	-- small torii in front
	for sx = -1, 1, 2 do P(m, "ToriiPost", Vector3.new(0.4, 5, 0.4), O * CFrame.new(sx * 1.6, 2.5, -1.4), VERM, Enum.Material.SmoothPlastic) end
	P(m, "Kasagi", Vector3.new(4.6, 0.4, 0.6), O * CFrame.new(0, 5.1, -1.4), Color3.fromRGB(30, 30, 30))
	P(m, "Nuki", Vector3.new(4, 0.3, 0.35), O * CFrame.new(0, 4.2, -1.4), VERM)
	-- stone lanterns, each with a faint light
	for sx = -1, 1, 2 do
		local x = sx * 2.6
		P(m, "TouroBase", Vector3.new(0.8, 0.4, 0.8), O * CFrame.new(x, 0.2, 0), STONE, Enum.Material.Granite)
		P(m, "TouroPost", Vector3.new(0.35, 1.6, 0.35), O * CFrame.new(x, 1.2, 0), STONE, Enum.Material.Granite)
		local box = P(m, "TouroBox", Vector3.new(0.75, 0.75, 0.75), O * CFrame.new(x, 2.35, 0), Color3.fromRGB(255, 214, 150), Enum.Material.Neon)
		CS:AddTag(box, "HollowNeon")
		light(box, "PointLight", Color3.fromRGB(255, 190, 120), 7, 0.8)
		P(m, "TouroCap", Vector3.new(1.2, 0.35, 1.2), O * CFrame.new(x, 2.9, 0), STONE, Enum.Material.Granite)
	end
	-- offering box and a paper-lantern pair
	P(m, "Saisen", Vector3.new(1.6, 0.9, 0.8), O * CFrame.new(0, 2.45, 0.3), Color3.fromRGB(90, 64, 44), Enum.Material.Wood)
	m.WorldPivot = O
	return m
end

function D.tree(parent, pos, scale, seed)
	local rng = Random.new(seed or 5)
	local m = Instance.new("Model"); m.Name = "StreetTree"; m.Parent = parent
	scale = scale or 1
	P(m, "Grate", Vector3.new(3.6, 0.1, 3.6) * Vector3.new(scale, 1, scale), CFrame.new(pos + Vector3.new(0, 0.05, 0)), Color3.fromRGB(50, 50, 52), Enum.Material.DiamondPlate)
	P(m, "Trunk", Vector3.new(0.9 * scale, 9 * scale, 0.9 * scale), CFrame.new(pos + Vector3.new(0, 4.5 * scale, 0)) * CFrame.Angles(0, 0, math.rad(3)), Color3.fromRGB(86, 72, 60), Enum.Material.Wood)
	for k = 1, 3 do
		local ang = k * 2.1
		P(m, "Branch", Vector3.new(0.4 * scale, 4 * scale, 0.4 * scale), CFrame.new(pos + Vector3.new(math.cos(ang) * 1.2 * scale, 9.5 * scale, math.sin(ang) * 1.2 * scale)) * CFrame.Angles(math.sin(ang) * 0.6, 0, -math.cos(ang) * 0.6), Color3.fromRGB(86, 72, 60), Enum.Material.Wood)
	end
	for k = 1, 7 do
		local off = Vector3.new(rng:NextNumber(-3, 3), rng:NextNumber(9, 14), rng:NextNumber(-3, 3)) * scale
		local s = rng:NextNumber(4, 6.5) * scale
		local leaf = P(m, "Canopy", Vector3.new(s, s * 0.8, s), CFrame.new(pos + off), Color3.fromRGB(64, 108, 54):Lerp(Color3.fromRGB(110, 140, 64), rng:NextNumber()), Enum.Material.Grass, { Shape = Enum.PartType.Ball, CastShadow = true, CanCollide = false })
		leaf.Size = Vector3.new(s, s, s)
	end
	return m
end

function D.vending(parent, O, col, seed)
	local rng = Random.new(seed or 2)
	local m = Instance.new("Model"); m.Name = "Vending"; m.Parent = parent
	P(m, "Body", Vector3.new(3.4, 6.2, 2.4), O * CFrame.new(0, 3.1, 1.2), col or Color3.fromRGB(230, 230, 228), Enum.Material.SmoothPlastic)
	local win = P(m, "Display", Vector3.new(3, 3, 0.1), O * CFrame.new(0, 4.3, -0.02), Color3.fromRGB(240, 246, 250), Enum.Material.Neon)
	CS:AddTag(win, "HollowNeon")
	for r = 0, 2 do
		for c = 0, 5 do
			P(m, "Can", Vector3.new(0.3, 0.6, 0.3), O * CFrame.new(-1.25 + c * 0.5, 3.2 + r * 1, -0.1), Color3.fromHSV(rng:NextNumber(), 0.7, 0.85))
		end
	end
	P(m, "Slot", Vector3.new(2.6, 0.7, 0.2), O * CFrame.new(0, 0.9, -0.05), Color3.fromRGB(30, 30, 30))
	light(win, "SurfaceLight", Color3.fromRGB(220, 235, 255), 9, 1.2, Enum.NormalId.Front)
	P(m, "Bin", Vector3.new(0.9, 1.6, 0.9), O * CFrame.new(2.4, 0.8, 0.5), Color3.fromRGB(60, 110, 70), Enum.Material.SmoothPlastic)
	m.WorldPivot = O
	return m
end

function D.bench(parent, O)
	local m = Instance.new("Model"); m.Name = "Bench"; m.Parent = parent
	P(m, "Seat", Vector3.new(5, 0.3, 1.4), O * CFrame.new(0, 1.5, 0), Color3.fromRGB(150, 110, 74), Enum.Material.WoodPlanks)
	for sx = -1, 1, 2 do P(m, "Leg", Vector3.new(0.3, 1.4, 1.2), O * CFrame.new(sx * 2, 0.7, 0), Color3.fromRGB(60, 60, 62), Enum.Material.Metal) end
	m.WorldPivot = O
	return m
end

function D.lamp(parent, pos, col)
	local m = Instance.new("Model"); m.Name = "LaneLamp"; m.Parent = parent
	P(m, "Post", Vector3.new(0.3, 9, 0.3), CFrame.new(pos + Vector3.new(0, 4.5, 0)), Color3.fromRGB(50, 52, 56), Enum.Material.Metal)
	local h = P(m, "Head", Vector3.new(0.9, 1.2, 0.9), CFrame.new(pos + Vector3.new(0, 9.4, 0)), col or Color3.fromRGB(255, 228, 190), Enum.Material.Neon)
	CS:AddTag(h, "HollowNeon")
	P(m, "Cap", Vector3.new(1.3, 0.25, 1.3), CFrame.new(pos + Vector3.new(0, 10.1, 0)), Color3.fromRGB(40, 40, 44), Enum.Material.Metal)
	light(h, "PointLight", Color3.fromRGB(255, 206, 150), 16, 1.2)
	return m
end

return D
