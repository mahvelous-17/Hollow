-- Hero building 1: an 8-storey Tokyo "zakkyo" (mixed-tenant) building, built from Parts at real
-- architectural proportions. Scale: a 5-stud character = 1.75 m, so 1 stud ~ 0.35 m.
-- Ground floor 12 studs (4.2 m), upper storeys 9.5 studs (3.3 m), 26 wide x 40 deep.
-- Origin O = front-bottom-centre; local -Z points out to the street, +X is the right-hand side.
-- What makes it read as real (from studying references and AAA modular kits):
--   * depth: walls are shells, windows sit in 1-stud reveals, rooms exist behind lit glass
--   * layered trims: slab bands, sills with drips, coping, base course, sash frames, mullions
--   * asymmetry: main window bay + narrow stair window, side stair tower, stacked tenant sign
--   * services clutter: AC units + pipe covers, drainpipes, conduit, meters, rooftop plant
--   * weathering: rain streaks under sills, darker base, varied tenant lighting
local H = {}
local M = Enum.Material

function H.build(parent, O, seed, opts)
	opts = opts or {}
	local rng = Random.new(seed or 1)
	local model = Instance.new("Model")
	model.Name = "HeroZakkyo"
	local function P(name, size, x, y, z, col, mat, variant, props)
		local p = Instance.new("Part")
		p.Name = name; p.Anchored = true; p.Size = size
		p.CFrame = O * CFrame.new(x, y, z)
		p.Color = col; p.Material = mat or M.SmoothPlastic
		if variant then p.MaterialVariant = variant end
		p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
		if props then for k, v in pairs(props) do p[k] = v end end
		p.Parent = model
		return p
	end
	local function W(name, size, cf, col, mat, variant) -- arbitrary-CFrame part (local)
		local p = P(name, size, 0, 0, 0, col, mat, variant)
		p.CFrame = O * cf
		return p
	end
	local function text(part, face, str, col, bg, font, rot)
		local g = Instance.new("SurfaceGui")
		g.Face = face; g.LightInfluence = 0; g.Brightness = 1.6
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; g.PixelsPerStud = 40
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = bg and 0 or 1
		if bg then t.BackgroundColor3 = bg end
		t.Text = str; t.TextColor3 = col; t.TextScaled = true
		t.Font = font or Enum.Font.GothamBold
		if rot then t.Rotation = rot end
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0.06, 0); pad.PaddingRight = UDim.new(0.06, 0)
		pad.PaddingTop = UDim.new(0.12, 0); pad.PaddingBottom = UDim.new(0.12, 0)
		pad.Parent = t
		t.Parent = g; g.Parent = part
		return g
	end

	-- palette
	local TILE = opts.tile or Color3.fromRGB(196, 186, 168)     -- beige 45x95 facade tile
	local TILE2 = Color3.fromRGB(150, 140, 126)    -- darker tile for piers
	local CONC = Color3.fromRGB(150, 148, 142)
	local STONE = Color3.fromRGB(62, 60, 58)        -- dark granite base
	local ALU = Color3.fromRGB(170, 172, 175)        -- anodised aluminium sash
	local ALUD = Color3.fromRGB(70, 72, 76)
	local STEEL = Color3.fromRGB(58, 62, 66)
	local GLASSC = Color3.fromRGB(150, 170, 180)
	local DARK = Color3.fromRGB(24, 24, 26)
	local STREAK = Color3.fromRGB(40, 38, 34)

	local Wd, D, G, FH, NF = 26, 40, 12, 9.5, math.clamp(opts.floors or 7, 3, 7)   -- width, depth, ground storey, storey, upper floors
	local TOP = G + FH * NF                          -- roof slab level
	local hx = Wd / 2

	---------------------------------------------------------------- structure shell
	-- side + back walls (concrete, formwork texture); front built per storey below
	P("SideR", Vector3.new(1, TOP + 1, D), hx - 0.5, (TOP + 1) / 2, D / 2, CONC, M.Concrete, "HollowConcrete")
	P("SideL", Vector3.new(1, TOP + 1, D), -hx + 0.5, (TOP + 1) / 2, D / 2, CONC, M.Concrete, "HollowConcrete")
	P("Back", Vector3.new(Wd, TOP + 1, 1), 0, (TOP + 1) / 2, D - 0.5, CONC, M.Concrete, "HollowConcrete")
	-- floor-line seams on the exposed right side wall (construction joints)
	for f = 1, NF do
		P("Seam", Vector3.new(0.06, 0.12, D - 1), hx + 0.03, G + (f - 1) * FH, D / 2, Color3.fromRGB(95, 93, 88))
	end
	-- floor slabs (visible through windows)
	for f = 0, NF do
		local y = (f == 0) and 0.5 or (G + (f - 1) * FH)
		P("Slab", Vector3.new(Wd - 2, 1, D - 2), 0, y, D / 2, CONC, M.Concrete, "HollowConcrete")
	end

	---------------------------------------------------------------- upper storeys (front)
	-- bay layout across the front: pier | main window 15 | pier | stair window 3.4 | pier
	local mainL, mainR = -hx + 2.6, 4.4           -- main opening x-range
	local stairL, stairR = 7.2, 10.6              -- narrow stair window
	local tenants = {
		{ "整骨院 みどり", Color3.fromRGB(70, 150, 90), "warm" },
		{ "雀荘 ほしぞら", Color3.fromRGB(200, 60, 50), "cool" },
		{ "BAR LUNE", Color3.fromRGB(150, 90, 200), "dim" },
		{ "英会話 スクール", Color3.fromRGB(40, 110, 190), "cool" },
		{ "スナック 夜灯", Color3.fromRGB(220, 120, 160), "dim" },
		{ "山岸 税理士事務所", Color3.fromRGB(60, 60, 70), "off" },
		{ "テナント募集", Color3.fromRGB(210, 170, 40), "off" },
	}
	if opts.shuffle then for i = #tenants, 2, -1 do local j = rng:NextInteger(1, i); tenants[i], tenants[j] = tenants[j], tenants[i] end end
	for f = 1, NF do
		local y0 = G + (f - 1) * FH
		local sill, head = y0 + 3.2, y0 + FH - 1.0   -- opening bottom / top
		local oh = head - sill
		-- slab band: projecting concrete edge with a drip line underneath
		P("SlabBand", Vector3.new(Wd + 0.4, 1.1, 0.9), 0, y0 + 0.55, -0.2, Color3.fromRGB(176, 172, 164), M.Concrete, "HollowConcrete")
		P("Drip", Vector3.new(Wd + 0.4, 0.08, 0.08), 0, y0 + 0.02, -0.5, Color3.fromRGB(70, 68, 64))
		-- spandrel below windows and head band above (tile)
		P("Spandrel", Vector3.new(Wd, sill - (y0 + 1.1), 1), 0, (sill + y0 + 1.1) / 2, 0.5, TILE, M.CeramicTiles, "HollowTile")
		P("Head", Vector3.new(Wd, y0 + FH - head, 1), 0, (head + y0 + FH) / 2, 0.5, TILE, M.CeramicTiles, "HollowTile")
		-- piers
		local function pier(a, b, col)
			P("Pier", Vector3.new(b - a, oh, 1), (a + b) / 2, (sill + head) / 2, 0.5, col or TILE, M.CeramicTiles, "HollowTile")
		end
		pier(-hx, mainL, TILE2); pier(mainR, stairL); pier(stairR, hx, TILE2)
		-- pier corner trims (thin aluminium angle on outer corners, catches light like a bevel)
		for _, x in ipairs({ -hx + 0.05, hx - 0.05 }) do
			P("CornerTrim", Vector3.new(0.12, oh + 2, 0.12), x, (sill + head) / 2, 0.02, ALU, M.Metal, "HollowSteel")
		end

		-- window sill flashing (aluminium) + rain streaks below its ends
		local function sillFlash(a, b)
			P("SillFlash", Vector3.new(b - a + 0.5, 0.14, 1.3), (a + b) / 2, sill - 0.05, 0.25, ALU, M.Metal, "HollowSteel")
			for _, sx in ipairs({ a + 0.3, b - 0.3, (a + b) / 2 + rng:NextNumber(-2, 2) }) do
				local len = rng:NextNumber(1.6, 2.6)
				P("Streak", Vector3.new(rng:NextNumber(0.25, 0.6), len, 0.02), sx, sill - 0.1 - len / 2, -0.011, STREAK, M.SmoothPlastic, nil,
					{ Transparency = rng:NextNumber(0.72, 0.85), CanCollide = false, CanQuery = false, CastShadow = false })
			end
		end
		sillFlash(mainL, mainR); sillFlash(stairL, stairR)

		-- sliding aluminium sashes: 4 panels in the main bay, alternating tracks
		local bw = mainR - mainL
		local nP = 4
		local pw = bw / nP + 0.15
		-- outer frame
		P("Frame", Vector3.new(bw, 0.3, 0.5), (mainL + mainR) / 2, sill + 0.15, 0.85, ALU, M.Metal, "HollowSteel")
		P("Frame", Vector3.new(bw, 0.3, 0.5), (mainL + mainR) / 2, head - 0.15, 0.85, ALU, M.Metal, "HollowSteel")
		P("Frame", Vector3.new(0.3, oh, 0.5), mainL + 0.15, (sill + head) / 2, 0.85, ALU, M.Metal, "HollowSteel")
		P("Frame", Vector3.new(0.3, oh, 0.5), mainR - 0.15, (sill + head) / 2, 0.85, ALU, M.Metal, "HollowSteel")
		local tenant = tenants[f]
		local mood = tenant[3]
		for i = 1, nP do
			local cx = mainL + (i - 0.5) * (bw / nP)
			local z = (i % 2 == 0) and 0.78 or 0.95
			local ph = oh - 0.6
			for _, s in ipairs({ -1, 1 }) do
				P("Sash", Vector3.new(0.18, ph, 0.16), cx + s * (pw / 2 - 0.09), (sill + head) / 2, z, ALU, M.Metal, "HollowSteel")
			end
			P("Sash", Vector3.new(pw, 0.18, 0.16), cx, sill + 0.39, z, ALU, M.Metal, "HollowSteel")
			P("Sash", Vector3.new(pw, 0.18, 0.16), cx, head - 0.39, z, ALU, M.Metal, "HollowSteel")
			local g = P("Glass", Vector3.new(pw - 0.3, ph - 0.3, 0.05), cx, (sill + head) / 2, z, GLASSC, M.Glass, nil,
				{ Transparency = 0.55, Reflectance = 0.15, CastShadow = false })
			-- tenant lettering on the two middle panes (vinyl on glass, readable from the street)
			if i == 2 then text(g, Enum.NormalId.Front, tenant[1], tenant[2], nil, Enum.Font.GothamBlack) end
			if i == 3 then text(g, Enum.NormalId.Front, (f + 1) .. "F", tenant[2], nil, Enum.Font.GothamBlack) end
		end
		-- room behind the glass: back wall, ceiling, light panel, blinds; lit by mood
		local rz = 9
		local roomCol = (mood == "warm" and Color3.fromRGB(235, 220, 195)) or (mood == "cool" and Color3.fromRGB(225, 232, 238))
			or (mood == "dim" and Color3.fromRGB(90, 60, 80)) or Color3.fromRGB(60, 60, 62)
		P("RoomBack", Vector3.new(bw, FH - 1.1, 0.4), (mainL + mainR) / 2, y0 + 1.1 + (FH - 1.1) / 2, rz, roomCol)
		P("Ceiling", Vector3.new(bw, 0.3, rz - 1), (mainL + mainR) / 2, y0 + FH - 0.15, (rz + 1) / 2, Color3.fromRGB(200, 200, 196))
		P("Partition", Vector3.new(0.4, FH - 1.1, rz - 1), mainR + 0.2, y0 + 1.1 + (FH - 1.1) / 2, (rz + 1) / 2, roomCol)
		if mood ~= "off" then
			local lc = (mood == "warm" and Color3.fromRGB(255, 225, 180)) or (mood == "cool" and Color3.fromRGB(235, 245, 255)) or Color3.fromRGB(255, 120, 170)
			for k = -1, 1, 2 do
				P("CeilLight", Vector3.new(bw * 0.7, 0.12, 0.6), (mainL + mainR) / 2, y0 + FH - 0.36, rz / 2 + k * 2, lc, M.Neon)
			end
			local a = P("LightAnchor", Vector3.new(0.2, 0.2, 0.2), (mainL + mainR) / 2, y0 + FH - 1.5, 4, lc, M.SmoothPlastic, nil, { Transparency = 1, CanCollide = false, CanQuery = false })
			local L = Instance.new("PointLight"); L.Color = lc; L.Range = 16; L.Brightness = (mood == "dim") and 1.2 or 2; L.Shadows = true; L.Parent = a
			-- furniture silhouettes
			for k = 1, 3 do
				local fx = mainL + 2 + (k - 1) * (bw - 4) / 2 + rng:NextNumber(-1, 1)
				P("Furniture", Vector3.new(rng:NextNumber(2, 3.5), rng:NextNumber(2.2, 3), 1.6), fx, y0 + 1.1 + 1.3, rz - 1.4 - rng:NextNumber(0, 3), Color3.fromRGB(70, 62, 56))
			end
		end
		-- blinds on some panes (pulled to different heights)
		for i = 1, nP do
			if rng:NextNumber() < 0.5 then
				local cx = mainL + (i - 0.5) * (bw / nP)
				local drop = oh * rng:NextNumber(0.2, 0.75)
				P("Blind", Vector3.new(bw / nP - 0.2, drop, 0.06), cx, head - 0.3 - drop / 2, 1.35, Color3.fromRGB(232, 228, 218), M.Fabric)
				P("BlindRail", Vector3.new(bw / nP - 0.1, 0.25, 0.25), cx, head - 0.3, 1.35, ALU, M.Metal, "HollowSteel")
			end
		end
		-- stair window: frosted fixed pane with a wire-glass look, stair light always on
		P("Frame", Vector3.new(stairR - stairL, oh, 0.3), (stairL + stairR) / 2, (sill + head) / 2, 0.9, ALU, M.Metal, "HollowSteel")
		P("Frosted", Vector3.new(stairR - stairL - 0.5, oh - 0.5, 0.1), (stairL + stairR) / 2, (sill + head) / 2, 0.75, Color3.fromRGB(205, 214, 210), M.Glass, nil, { Transparency = 0.25 })
		P("StairGlow", Vector3.new(stairR - stairL - 0.6, oh - 0.6, 0.1), (stairL + stairR) / 2, (sill + head) / 2, 1.4, Color3.fromRGB(150, 160, 150), M.Neon)
	end

	---------------------------------------------------------------- ground storey
	-- granite base course and piers
	P("BaseCourse", Vector3.new(Wd + 0.3, 1.2, 1.3), 0, 0.6, 0.35, STONE, M.Granite, "HollowStone")
	local shopL, shopR = -hx + 1.4, 4.6
	local lobL, lobR = 6.6, 11.6
	P("GPier", Vector3.new(1.4, G, 1.2), -hx + 0.7, G / 2, 0.6, STONE, M.Granite, "HollowStone")
	P("GPier", Vector3.new(lobL - shopR, G, 1.2), (shopR + lobL) / 2, G / 2, 0.6, STONE, M.Granite, "HollowStone")
	P("GPier", Vector3.new(hx - lobR, G, 1.2), (lobR + hx) / 2, G / 2, 0.6, STONE, M.Granite, "HollowStone")
	P("GHead", Vector3.new(Wd, 1.2, 1.2), 0, G - 0.6, 0.6, TILE2, M.CeramicTiles, "HollowTile")

	-- shop: recessed 2 studs, aluminium storefront, auto doors, shutter box, fascia sign
	local sw = shopR - shopL
	local sx = (shopL + shopR) / 2
	local rec = 2.2
	P("ShutterBox", Vector3.new(sw, 1.2, 1.4), sx, G - 1.8, 0.1, ALUD, M.Metal, "HollowSteel")
	P("ShutterGuide", Vector3.new(0.3, G - 2.4, 0.4), shopL + 0.15, (G - 2.4) / 2, 0.2, ALUD, M.Metal, "HollowSteel")
	P("ShutterGuide", Vector3.new(0.3, G - 2.4, 0.4), shopR - 0.15, (G - 2.4) / 2, 0.2, ALUD, M.Metal, "HollowSteel")
	local fascia = P("Fascia", Vector3.new(sw + 1, 2.4, 1.0), sx, G + 1.1, -0.6, Color3.fromRGB(245, 245, 240), M.SmoothPlastic)
	text(fascia, Enum.NormalId.Front, "珈琲と古書  ひだまり堂", Color3.fromRGB(60, 40, 30), Color3.fromRGB(245, 240, 228), Enum.Font.Antique)
	P("FasciaFrame", Vector3.new(sw + 1.2, 0.2, 1.1), sx, G + 2.35, -0.6, ALUD, M.Metal, "HollowSteel")
	P("FasciaFrame", Vector3.new(sw + 1.2, 0.2, 1.1), sx, G - 0.15, -0.6, ALUD, M.Metal, "HollowSteel")
	for _, ox in ipairs({ -sw / 3, sw / 3 }) do -- gooseneck spot lamps
		W("LampArm", Vector3.new(0.12, 0.12, 1.4), CFrame.new(sx + ox, G + 2.7, -0.9) * CFrame.Angles(math.rad(-30), 0, 0), ALUD, M.Metal)
		local lamp = P("Lamp", Vector3.new(0.5, 0.3, 0.5), sx + ox, G + 2.9, -1.5, Color3.fromRGB(255, 240, 210), M.Neon)
		local s = Instance.new("SpotLight"); s.Face = Enum.NormalId.Bottom; s.Angle = 70; s.Range = 8; s.Brightness = 3; s.Color = Color3.fromRGB(255, 225, 185); s.Shadows = true; s.Parent = lamp
	end
	-- storefront at the recess line
	local fz = rec + 0.2
	P("SFrame", Vector3.new(sw, 0.35, 0.35), sx, G - 2.6, fz, ALU, M.Metal, "HollowSteel")
	P("SFrame", Vector3.new(sw, 0.3, 0.45), sx, 1.25, fz, ALU, M.Metal, "HollowSteel")
	for k = 0, 4 do
		P("SMullion", Vector3.new(0.28, G - 3.6, 0.35), shopL + k * sw / 4, 1.25 + (G - 3.6) / 2 + 0.15, fz, ALU, M.Metal, "HollowSteel")
	end
	P("STransom", Vector3.new(sw, 0.25, 0.35), sx, G - 4.2, fz, ALU, M.Metal, "HollowSteel")
	local sg = P("ShopGlass", Vector3.new(sw - 0.2, G - 3.9, 0.06), sx, 1.4 + (G - 3.9) / 2, fz + 0.05, GLASSC, M.Glass, nil, { Transparency = 0.7, Reflectance = 0.18 })
	text(sg, Enum.NormalId.Front, "OPEN  7:00–23:00", Color3.fromRGB(250, 250, 240), nil, Enum.Font.Gotham)
	-- recess soffit, floor, side returns
	P("Soffit", Vector3.new(sw, 0.3, rec + 0.6), sx, G - 2.25, rec / 2, Color3.fromRGB(70, 68, 66))
	P("Downlight", Vector3.new(0.6, 0.06, 0.6), sx - 2, G - 2.42, rec / 2, Color3.fromRGB(255, 240, 220), M.Neon)
	P("Downlight", Vector3.new(0.6, 0.06, 0.6), sx + 2, G - 2.42, rec / 2, Color3.fromRGB(255, 240, 220), M.Neon)
	P("EntryFloor", Vector3.new(sw, 0.25, rec + 1), sx, 1.0, rec / 2, Color3.fromRGB(120, 118, 112), M.Granite, "HollowStone")
	-- shop interior: warm wood, bookshelves, counter, pendant lamps
	local iz0, iz1 = fz + 0.4, D * 0.55
	P("ShopFloorIn", Vector3.new(sw, 0.2, iz1 - iz0), sx, 1.05, (iz0 + iz1) / 2, Color3.fromRGB(120, 84, 52), M.WoodPlanks)
	P("ShopBackWall", Vector3.new(sw, G - 1.2, 0.4), sx, 1.2 + (G - 1.2) / 2, iz1, Color3.fromRGB(230, 214, 188), M.Plaster, "HollowPlaster")
	P("ShopCeil", Vector3.new(sw, 0.3, iz1 - iz0), sx, G - 0.3, (iz0 + iz1) / 2, Color3.fromRGB(60, 44, 32), M.Wood)
	local books = { Color3.fromRGB(150, 40, 35), Color3.fromRGB(40, 70, 110), Color3.fromRGB(190, 160, 90), Color3.fromRGB(60, 100, 60), Color3.fromRGB(220, 210, 190), Color3.fromRGB(90, 50, 30) }
	for k = 0, 2 do
		local bx = shopL + 1.6 + k * 3.4
		P("Shelf", Vector3.new(3, 7, 0.25), bx, 1.2 + 3.5, iz1 - 0.35, Color3.fromRGB(110, 76, 46), M.Wood)
		for s = 1, 5 do
			local yy = 1.2 + s * 1.3
			P("ShelfBoard", Vector3.new(3, 0.12, 1.1), bx, yy, iz1 - 0.8, Color3.fromRGB(120, 84, 52), M.Wood)
			local x = bx - 1.4
			while x < bx + 1.3 do
				local bwid = rng:NextNumber(0.12, 0.26)
				local bh = rng:NextNumber(0.7, 1.05)
				P("Book", Vector3.new(bwid, bh, 0.8), x + bwid / 2, yy + 0.06 + bh / 2, iz1 - 0.85, books[rng:NextInteger(1, #books)], M.SmoothPlastic, nil, { CanCollide = false, CastShadow = false })
				x += bwid + 0.02
			end
		end
	end
	P("Counter", Vector3.new(5, 3.4, 1.6), sx + 2, 1.2 + 1.7, iz0 + 5, Color3.fromRGB(96, 64, 40), M.Wood)
	P("CounterTop", Vector3.new(5.3, 0.2, 1.9), sx + 2, 1.2 + 3.5, iz0 + 5, Color3.fromRGB(70, 46, 30), M.WoodPlanks)
	P("Register", Vector3.new(1, 0.6, 0.8), sx + 3, 1.2 + 3.9, iz0 + 5, DARK)
	for k = -1, 1 do
		local px = sx + k * 4
		P("Cord", Vector3.new(0.05, 2.4, 0.05), px, G - 1.6, iz0 + 3, DARK)
		local shade = P("Pendant", Vector3.new(1.1, 0.7, 1.1), px, G - 3.1, iz0 + 3, Color3.fromRGB(255, 215, 150), M.Neon, nil, { Shape = Enum.PartType.Ball })
		local pl = Instance.new("PointLight"); pl.Color = Color3.fromRGB(255, 200, 140); pl.Range = 12; pl.Brightness = 1.5; pl.Shadows = true; pl.Parent = shade
	end
	for k = 1, 2 do -- cafe tables and stools by the window
		local tx = shopL + 2 + (k - 1) * 4.5
		P("Table", Vector3.new(2.2, 0.15, 2.2), tx, 1.2 + 2.6, iz0 + 1.6, Color3.fromRGB(90, 60, 38), M.Wood)
		P("TableLeg", Vector3.new(0.2, 2.5, 0.2), tx, 1.2 + 1.3, iz0 + 1.6, DARK, M.Metal)
	end

	-- residents' lobby: open entry, tiled hall, mailboxes, directory, elevator
	local lx = (lobL + lobR) / 2
	local lw = lobR - lobL
	P("LobbyFloor", Vector3.new(lw, 0.25, 14), lx, 1.0, 7, Color3.fromRGB(150, 146, 140), M.CeramicTiles, "HollowTile")
	P("LobbyCeil", Vector3.new(lw, 0.3, 14), lx, G - 2.4, 7, Color3.fromRGB(220, 220, 215))
	P("LobbyLight", Vector3.new(lw - 1, 0.08, 0.5), lx, G - 2.56, 4, Color3.fromRGB(240, 245, 255), M.Neon)
	P("LobbyLight", Vector3.new(lw - 1, 0.08, 0.5), lx, G - 2.56, 10, Color3.fromRGB(240, 245, 255), M.Neon)
	local la = P("LobbyAnchor", Vector3.new(0.2, 0.2, 0.2), lx, G - 3.5, 6, DARK, M.SmoothPlastic, nil, { Transparency = 1, CanCollide = false, CanQuery = false })
	local ll = Instance.new("PointLight"); ll.Range = 14; ll.Brightness = 1.6; ll.Color = Color3.fromRGB(235, 242, 255); ll.Shadows = true; ll.Parent = la
	P("LobbyWallL", Vector3.new(0.4, G - 2.4, 14), lobL + 0.2, 1.1 + (G - 2.4) / 2, 7, Color3.fromRGB(205, 200, 190), M.Plaster, "HollowPlaster")
	P("LobbyWallR", Vector3.new(0.4, G - 2.4, 14), lobR - 0.2, 1.1 + (G - 2.4) / 2, 7, Color3.fromRGB(205, 200, 190), M.Plaster, "HollowPlaster")
	-- mailboxes: 3 x 4 grid of steel boxes with slots and name strips
	for r = 0, 3 do
		for c = 0, 2 do
			local bz = 3 + c * 1.3
			local by = 3 + r * 0.95
			P("Mailbox", Vector3.new(0.6, 0.85, 1.2), lobR - 0.7, by, bz, Color3.fromRGB(180, 182, 185), M.Metal, "HollowSteel")
			P("Slot", Vector3.new(0.05, 0.08, 0.7), lobR - 1.01, by + 0.2, bz, DARK)
			P("NameTag", Vector3.new(0.05, 0.14, 0.5), lobR - 1.01, by - 0.18, bz, Color3.fromRGB(240, 240, 235))
		end
	end
	-- elevator at the back of the hall
	P("ElevFrame", Vector3.new(lw - 0.8, 8, 0.6), lx, 1.1 + 4, 13.6, Color3.fromRGB(150, 152, 156), M.Metal, "HollowSteel")
	P("ElevDoorL", Vector3.new(1.9, 7, 0.2), lx - 0.98, 1.1 + 3.5, 13.25, Color3.fromRGB(190, 192, 196), M.Metal, "HollowSteel")
	P("ElevDoorR", Vector3.new(1.9, 7, 0.2), lx + 0.98, 1.1 + 3.5, 13.25, Color3.fromRGB(190, 192, 196), M.Metal, "HollowSteel")
	P("ElevBtn", Vector3.new(0.3, 0.6, 0.1), lx + 2.0, 1.1 + 3.6, 13.2, Color3.fromRGB(255, 160, 60), M.Neon)
	P("ElevInd", Vector3.new(1.4, 0.4, 0.1), lx, 1.1 + 7.4, 13.2, Color3.fromRGB(255, 90, 40), M.Neon)
	-- directory board by the entrance
	local dir = P("Directory", Vector3.new(3.2, 4.6, 0.3), (shopR + lobL) / 2, 5.5, -0.2, Color3.fromRGB(30, 30, 34), M.Metal, "HollowSteel")
	local lines = {}
	for f = NF, 1, -1 do table.insert(lines, (f + 1) .. "F  " .. tenants[f][1]) end
	local dg = text(dir, Enum.NormalId.Front, table.concat(lines, "\n"), Color3.fromRGB(235, 235, 230), Color3.fromRGB(30, 30, 34), Enum.Font.Gotham)
	dg:FindFirstChildOfClass("TextLabel").TextXAlignment = Enum.TextXAlignment.Left
	-- building name plate
	local plate = P("NamePlate", Vector3.new(4.4, 0.9, 0.12), lx, G - 1.6, -0.06, Color3.fromRGB(190, 170, 120), M.Metal, "HollowSteel")
	text(plate, Enum.NormalId.Front, "第二 朝凪ビル", Color3.fromRGB(40, 30, 20), nil, Enum.Font.Antique)

	---------------------------------------------------------------- stacked tenant sign (tate kanban)
	local kx, kd = hx - 2.6, 4.8      -- sign blade sits off the right pier, projecting kd studs
	local k0, k1 = G + 1.5, G + FH * (NF - 1) + 3
	W("KFrame", Vector3.new(1.3, k1 - k0 + 0.4, 0.3), CFrame.new(kx, (k0 + k1) / 2, -0.3), STEEL, M.Metal, "HollowSteel")
	W("KFrame", Vector3.new(1.3, k1 - k0 + 0.4, 0.3), CFrame.new(kx, (k0 + k1) / 2, -kd - 0.3), STEEL, M.Metal, "HollowSteel")
	local pnl = (k1 - k0) / (NF - 1)
	for i = 1, NF - 1 do
		local t = tenants[NF - i] -- top floor tenant at the top
		local py = k1 - (i - 0.5) * pnl
		local face = P("KPanel", Vector3.new(1.0, pnl - 0.35, kd - 0.3), kx, py, -kd / 2 - 0.3, Color3.fromRGB(250, 250, 245), M.SmoothPlastic)
		local bg = (i % 3 == 0) and t[2] or Color3.fromRGB(250, 250, 245)
		local fg = (i % 3 == 0) and Color3.fromRGB(255, 255, 255) or t[2]
		text(face, Enum.NormalId.Left, t[1], fg, bg, Enum.Font.GothamBlack)
		text(face, Enum.NormalId.Right, t[1], fg, bg, Enum.Font.GothamBlack)
		P("KBand", Vector3.new(1.3, 0.3, kd + 0.3), kx, py - pnl / 2, -kd / 2 - 0.3, STEEL, M.Metal, "HollowSteel")
	end
	P("KBand", Vector3.new(1.3, 0.3, kd + 0.3), kx, k1, -kd / 2 - 0.3, STEEL, M.Metal, "HollowSteel")
	local kl = P("KLightAnchor", Vector3.new(0.2, 0.2, 0.2), kx, (k0 + k1) / 2, -kd / 2, DARK, M.SmoothPlastic, nil, { Transparency = 1, CanCollide = false, CanQuery = false })
	local ks = Instance.new("SurfaceLight"); ks.Face = Enum.NormalId.Right; ks.Range = 10; ks.Brightness = 0.8; ks.Angle = 120; ks.Parent = kl
	for _, yy in ipairs({ k0 + 4, (k0 + k1) / 2, k1 - 4 }) do
		P("KBracket", Vector3.new(0.4, 0.4, 1.2), kx, yy, -0.3, STEEL, M.Metal, "HollowSteel")
	end

	---------------------------------------------------------------- right side: services clutter
	-- drainpipes running the full height on the side wall, with clamps and a roof hopper
	for _, pz in ipairs({ 1.6, D - 1.6 }) do
		P("Drain", Vector3.new(TOP + 1, 0.45, 0.45), hx + 0.35, (TOP + 1) / 2, pz, Color3.fromRGB(150, 150, 145), M.SmoothPlastic, nil, { Shape = Enum.PartType.Cylinder, CFrame = O * CFrame.new(hx + 0.35, (TOP + 1) / 2, pz) * CFrame.Angles(0, 0, math.rad(90)) })
		P("Hopper", Vector3.new(0.9, 0.9, 0.9), hx + 0.45, TOP + 0.6, pz, Color3.fromRGB(150, 150, 145))
		for y = 4, TOP, 6 do P("Clamp", Vector3.new(0.6, 0.15, 0.6), hx + 0.35, y, pz, Color3.fromRGB(110, 110, 106), M.Metal, "HollowSteel") end
	end
	-- wall AC units on brackets per floor, with insulated pipe covers running down to the next unit
	for f = 1, NF do
		local y0 = G + (f - 1) * FH
		local az = 10 + (f % 3) * 6
		P("ACBody", Vector3.new(1.1, 2.1, 3.0), hx + 1.55, y0 + 2.2, az, Color3.fromRGB(226, 224, 218), M.SmoothPlastic)
		P("ACFan", Vector3.new(0.08, 1.5, 1.5), hx + 2.12, y0 + 2.2, az - 0.5, Color3.fromRGB(40, 40, 42), M.SmoothPlastic, nil, { Shape = Enum.PartType.Cylinder })
		P("ACGrille", Vector3.new(0.06, 1.7, 1.7), hx + 2.14, y0 + 2.2, az - 0.5, Color3.fromRGB(150, 150, 150), M.DiamondPlate)
		for _, s in ipairs({ -1.1, 1.1 }) do
			P("ACBracket", Vector3.new(1.4, 0.15, 0.15), hx + 1.5, y0 + 1.1, az + s, STEEL, M.Metal, "HollowSteel")
			W("ACBrace", Vector3.new(0.12, 1.6, 0.12), CFrame.new(hx + 0.95, y0 + 1.7, az + s) * CFrame.Angles(0, 0, math.rad(-38)), STEEL, M.Metal, "HollowSteel")
		end
		P("PipeCover", Vector3.new(0.5, FH - 2.2, 0.55), hx + 0.3, y0 + 3.3 + (FH - 2.2) / 2, az + 1.9, Color3.fromRGB(226, 224, 218))
		-- small bathroom window with a grille
		P("SmallWin", Vector3.new(0.2, 2, 2.6), hx + 0.0, y0 + 5.6, 30, Color3.fromRGB(205, 214, 210), M.Glass, nil, { Transparency = 0.2 })
		for g = -1, 1 do P("Grille", Vector3.new(0.12, 2.2, 0.1), hx + 0.2, y0 + 5.6, 30 + g * 0.8, STEEL, M.Metal, "HollowSteel") end
	end
	-- electricity + gas meters at the base of the side wall
	for k = 0, 3 do
		P("Meter", Vector3.new(0.5, 1.1, 0.9), hx + 0.3, 3.4, 20 + k * 1.1, Color3.fromRGB(225, 225, 220))
		P("MeterDial", Vector3.new(0.05, 0.45, 0.45), hx + 0.58, 3.55, 20 + k * 1.1, DARK, M.SmoothPlastic, nil, { Shape = Enum.PartType.Cylinder })
	end
	P("GasMeter", Vector3.new(0.9, 1.3, 1.7), hx + 0.5, 1.6, 26, Color3.fromRGB(190, 170, 70), M.Metal, "HollowSteel")
	P("Conduit", Vector3.new(0.25, TOP - 3, 0.25), hx + 0.15, 3 + (TOP - 3) / 2, 22.5, Color3.fromRGB(120, 120, 118), M.Metal, "HollowSteel")

	---------------------------------------------------------------- external steel fire stair (back right)
	local stx, stz = hx + 3.2, D - 4
	for f = 0, NF - 1 do
		local yl = G + f * FH
		P("Landing", Vector3.new(4.4, 0.3, 6), stx, yl, stz, STEEL, M.DiamondPlate)
		-- guard rail around landing
		for _, zz in ipairs({ stz - 3, stz + 3 }) do
			P("Rail", Vector3.new(4.4, 0.15, 0.15), stx, yl + 3.6, zz, STEEL, M.Metal, "HollowSteel")
			P("RailMid", Vector3.new(4.4, 0.1, 0.1), stx, yl + 1.8, zz, STEEL, M.Metal, "HollowSteel")
		end
		P("Rail", Vector3.new(0.15, 0.15, 6), stx + 2.2, yl + 3.6, stz, STEEL, M.Metal, "HollowSteel")
		P("Mesh", Vector3.new(0.06, 3.4, 6), stx + 2.2, yl + 1.9, stz, STEEL, M.DiamondPlate, nil, { Transparency = 0.35 })
		for _, zz in ipairs({ stz - 3, stz + 3 }) do P("Post", Vector3.new(0.2, 3.7, 0.2), stx + 2.2, yl + 1.85, zz, STEEL, M.Metal, "HollowSteel") end
		-- flight down to the previous landing (stringers + treads)
		if f > 0 then
			local y1, y2 = yl - FH, yl
			local run = 5.6
			local ang = math.atan2(FH, run)
			for _, sx2 in ipairs({ stx - 2.0, stx + 0.2 }) do
				W("Stringer", Vector3.new(0.18, 0.9, math.sqrt(run * run + FH * FH)), CFrame.new(sx2, (y1 + y2) / 2, stz) * CFrame.Angles(ang, 0, 0), STEEL, M.Metal, "HollowSteel")
			end
			for s = 1, 12 do
				local t = s / 13
				P("Tread", Vector3.new(2.1, 0.12, 0.6), stx - 0.9, y1 + t * FH, stz + run / 2 - t * run, STEEL, M.DiamondPlate)
			end
			W("Handrail", Vector3.new(0.12, 0.12, math.sqrt(run * run + FH * FH)), CFrame.new(stx + 0.3, (y1 + y2) / 2 + 3.2, stz) * CFrame.Angles(ang, 0, 0), STEEL, M.Metal, "HollowSteel")
		end
		P("StairDoor", Vector3.new(0.2, 7, 3), hx + 0.1, yl + 3.6, stz, Color3.fromRGB(110, 115, 118), M.Metal, "HollowSteel")
		P("ExitSign", Vector3.new(0.12, 0.6, 1.4), hx + 0.15, yl + 7.8, stz, Color3.fromRGB(40, 200, 90), M.Neon)
	end
	for _, zz in ipairs({ stz - 3, stz + 3 }) do
		P("Column", Vector3.new(0.4, TOP + 4, 0.4), stx + 2.2, (TOP + 4) / 2, zz, STEEL, M.Metal, "HollowSteel")
		P("Column", Vector3.new(0.4, TOP + 4, 0.4), stx - 2.2, (TOP + 4) / 2, zz, STEEL, M.Metal, "HollowSteel")
	end

	---------------------------------------------------------------- roof
	P("RoofSlab", Vector3.new(Wd, 1, D), 0, TOP + 0.5, D / 2, Color3.fromRGB(120, 120, 116), M.Concrete, "HollowConcrete")
	-- parapet with coping (front parapet clad in tile, others concrete)
	P("ParapetF", Vector3.new(Wd, 3.2, 1), 0, TOP + 2.6, 0.5, TILE, M.CeramicTiles, "HollowTile")
	P("ParapetB", Vector3.new(Wd, 3.2, 1), 0, TOP + 2.6, D - 0.5, CONC, M.Concrete, "HollowConcrete")
	P("ParapetL", Vector3.new(1, 3.2, D), -hx + 0.5, TOP + 2.6, D / 2, CONC, M.Concrete, "HollowConcrete")
	P("ParapetR", Vector3.new(1, 3.2, D), hx - 0.5, TOP + 2.6, D / 2, CONC, M.Concrete, "HollowConcrete")
	P("Coping", Vector3.new(Wd + 0.5, 0.3, 1.5), 0, TOP + 4.35, 0.5, ALU, M.Metal, "HollowSteel")
	P("Coping", Vector3.new(Wd + 0.5, 0.3, 1.5), 0, TOP + 4.35, D - 0.5, ALU, M.Metal, "HollowSteel")
	P("Coping", Vector3.new(1.5, 0.3, D), -hx + 0.5, TOP + 4.35, D / 2, ALU, M.Metal, "HollowSteel")
	P("Coping", Vector3.new(1.5, 0.3, D), hx - 0.5, TOP + 4.35, D / 2, ALU, M.Metal, "HollowSteel")
	-- safety fence along the front
	for k = 0, 13 do P("FencePost", Vector3.new(0.15, 3.2, 0.15), -hx + 0.5 + k * 1.92, TOP + 6, 0.5, STEEL, M.Metal, "HollowSteel") end
	P("FenceRail", Vector3.new(Wd - 1, 0.15, 0.15), 0, TOP + 7.5, 0.5, STEEL, M.Metal, "HollowSteel")
	P("FenceRail", Vector3.new(Wd - 1, 0.1, 0.1), 0, TOP + 5.8, 0.5, STEEL, M.Metal, "HollowSteel")
	-- penthouse: stair/elevator machine room
	P("Penthouse", Vector3.new(9, 9, 10), 4.5, TOP + 5.5, D - 8, Color3.fromRGB(165, 162, 155), M.Concrete, "HollowConcrete")
	P("PHCap", Vector3.new(9.6, 0.4, 10.6), 4.5, TOP + 10.2, D - 8, ALU, M.Metal, "HollowSteel")
	P("PHDoor", Vector3.new(3, 7, 0.2), 4.5, TOP + 4.5, D - 13.1, Color3.fromRGB(110, 115, 118), M.Metal, "HollowSteel")
	P("PHLamp", Vector3.new(0.6, 0.4, 0.4), 4.5, TOP + 8.6, D - 13.3, Color3.fromRGB(255, 230, 190), M.Neon)
	-- water tank on a steel stand
	P("TankStand", Vector3.new(5, 0.3, 5), -6, TOP + 3.5, D - 9, STEEL, M.Metal, "HollowSteel")
	for _, ox in ipairs({ -2.2, 2.2 }) do for _, oz in ipairs({ -2.2, 2.2 }) do
		P("TankLeg", Vector3.new(0.3, 3, 0.3), -6 + ox, TOP + 2, D - 9 + oz, STEEL, M.Metal, "HollowSteel")
	end end
	local tank = P("Tank", Vector3.new(5.5, 4.6, 4.6), -6, TOP + 6.5, D - 9, Color3.fromRGB(80, 110, 135), M.SmoothPlastic, nil, { Shape = Enum.PartType.Cylinder })
	tank.CFrame = O * CFrame.new(-6, TOP + 6.4, D - 9) * CFrame.Angles(0, 0, math.rad(90))
	P("TankLid", Vector3.new(1.6, 0.4, 1.6), -6, TOP + 9.4, D - 9, Color3.fromRGB(70, 96, 120))
	-- rooftop AC condensers
	for k = 0, 2 do
		P("Condenser", Vector3.new(3, 2.4, 1.3), -6 + k * 3.4, TOP + 2.2, 12, Color3.fromRGB(220, 220, 214))
		P("CondFan", Vector3.new(0.08, 1.6, 1.6), -6 + k * 3.4 - 0.4, TOP + 2.2, 11.32, DARK, M.SmoothPlastic, nil, { Shape = Enum.PartType.Cylinder, CFrame = O * CFrame.new(-6 + k * 3.4 - 0.4, TOP + 2.2, 11.32) * CFrame.Angles(0, math.rad(90), 0) })
	end
	-- rooftop billboard: steel lattice frame with a lit panel facing the street
	local by0 = TOP + 5
	for _, ox in ipairs({ -9, 0, 9 }) do
		P("BBPost", Vector3.new(0.5, 14, 0.5), ox, by0 + 5, 5, STEEL, M.Metal, "HollowSteel")
		P("BBPostB", Vector3.new(0.5, 10, 0.5), ox, by0 + 3, 9, STEEL, M.Metal, "HollowSteel")
		W("BBBrace", Vector3.new(0.25, 10.5, 0.25), CFrame.new(ox, by0 + 4.5, 7) * CFrame.Angles(math.rad(22), 0, 0), STEEL, M.Metal, "HollowSteel")
	end
	for _, yy in ipairs({ by0 + 1, by0 + 6, by0 + 11 }) do P("BBRail", Vector3.new(19, 0.3, 0.3), 0, yy, 5, STEEL, M.Metal, "HollowSteel") end
	local bb = P("Billboard", Vector3.new(20, 8, 0.4), 0, by0 + 8, 4.6, Color3.fromRGB(240, 240, 236))
	text(bb, Enum.NormalId.Front, "夜霧台  焼肉  炎門", Color3.fromRGB(200, 30, 30), Color3.fromRGB(250, 246, 236), Enum.Font.GothamBlack)
	for _, ox in ipairs({ -7, 0, 7 }) do
		W("BBArm", Vector3.new(0.15, 0.15, 2.2), CFrame.new(ox, by0 + 12.6, 3.4), STEEL, M.Metal)
		local l = P("BBLamp", Vector3.new(0.8, 0.3, 0.5), ox, by0 + 12.6, 2.3, Color3.fromRGB(255, 245, 225), M.Neon)
		local s = Instance.new("SpotLight"); s.Face = Enum.NormalId.Bottom; s.Range = 12; s.Angle = 80; s.Brightness = 4; s.Parent = l
	end
	-- antenna + lightning rod
	P("Antenna", Vector3.new(0.15, 7, 0.15), 7, TOP + 13.5, D - 6, STEEL, M.Metal)
	for k = 0, 4 do P("AntEl", Vector3.new(0.08, 0.08, 2 - k * 0.3), 7, TOP + 12 + k * 1.2, D - 6, STEEL, M.Metal) end

	-- everything that is pure decoration does not need physics queries
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			local n = p.Name
			if n == "Streak" or n == "Book" or n == "Furniture" or n == "Slot" or n == "NameTag" or n:find("Light") or n == "Seam" then
				p.CanCollide = false; p.CanQuery = false; p.CanTouch = false
			end
			p.CanTouch = false
		end
	end
	-- review fixes (daylight check): the AI tile/concrete variants read near-black under the city grade,
	-- so the facade uses the built-in tile (clean, visible grid) and light side concrete.
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			if p.MaterialVariant == "HollowTile" then p.MaterialVariant = "" end
			if p.MaterialVariant == "HollowConcrete" and (p.Name == "SideR" or p.Name == "SideL" or p.Name == "Back") then
				p.MaterialVariant = ""; p.Color = Color3.fromRGB(176, 172, 164)
			end
			if p.Name == "KPanel" then -- tate kanban: one glyph per line, fixed size
				for _, g in ipairs(p:GetChildren()) do
					local t = g:FindFirstChildOfClass("TextLabel")
					if t then
						local s = t.Text
						if s:match("%a") then s = s:gsub(" ", "\n") else
							local ch = {}
							for _, c in utf8.codes(s) do local u = utf8.char(c); if u ~= " " then table.insert(ch, u) end end
							s = table.concat(ch, "\n")
						end
						t.Text = s
						local n = select(2, s:gsub("\n", "")) + 1
						t.TextScaled = false; t.LineHeight = 1
						local longest = 1
						for line in s:gmatch("[^\n]+") do longest = math.max(longest, utf8.len(line) or #line) end
						local byWidth = (s:match("%a")) and math.floor((p.Size.Z - 0.8) * 40 / (longest * 0.95)) or 999
						t.TextSize = math.min(70, byWidth, math.floor((p.Size.Y - 0.6) * 40 / n))
						local pad = t:FindFirstChildOfClass("UIPadding")
						if pad then pad.PaddingTop = UDim.new(0, 0); pad.PaddingBottom = UDim.new(0, 0) end
					end
				end
			end
		end
	end
	model.WorldPivot = O
	model.Parent = parent
	return model
end

return H
