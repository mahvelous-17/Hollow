-- Hero building 3: a narrow 9-storey "pencil" bar building (one small bar or snack per floor).
-- 1 stud ~ 0.35 m. Ground storey 11, upper storeys 8.5, only 12 wide x 22 deep.
-- Origin O = front-bottom-centre; local -Z points to the street, +X is the right-hand side.
-- Reference grammar (Showa/Heisei nightlife pencil buildings):
--   * a column of protruding lit box signs, one per tenant, readable from down the street
--   * one window per floor, each treated differently (frosted + neon, curtains, blacked out)
--   * ground floor: tiny izakaya with noren, red lantern, lattice door; narrow lit stair to the bars
--   * dark tile cladding, steel window frames, rust streaks, exposed services on the side
local H = {}
local M = Enum.Material

function H.build(parent, O, seed, opts)
	opts = opts or {}
	local rng = Random.new(seed or 3)
	local model = Instance.new("Model")
	model.Name = "HeroBarTower"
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
	local function W(name, size, cf, col, mat, variant, props)
		local p = P(name, size, 0, 0, 0, col, mat, variant, props)
		p.CFrame = O * cf
		return p
	end
	local function text(part, face, str, col, bg, font, size)
		local g = Instance.new("SurfaceGui")
		g.Face = face; g.LightInfluence = 0; g.Brightness = 1.8
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; g.PixelsPerStud = 40
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = bg and 0 or 1
		if bg then t.BackgroundColor3 = bg end
		t.Text = str; t.TextColor3 = col
		if size then t.TextSize = size; t.TextWrapped = true else t.TextScaled = true end
		t.Font = font or Enum.Font.GothamBlack
		t.Parent = g; g.Parent = part
		return g
	end
	local function light(cls, part, props)
		local l = Instance.new(cls)
		for k, v in pairs(props) do l[k] = v end
		l.Parent = part
		return l
	end
	local function vert(s) -- one glyph per line (vertical Japanese)
		local ch = {}
		for _, c in utf8.codes(s) do local u = utf8.char(c); if u ~= " " then table.insert(ch, u) end end
		return table.concat(ch, "\n")
	end

	local CLAD = opts.clad or Color3.fromRGB(64, 60, 58)        -- dark brown-grey tile
	local CLAD2 = Color3.fromRGB(92, 86, 80)
	local CONC = Color3.fromRGB(160, 156, 148)
	local STEEL = Color3.fromRGB(46, 48, 52)
	local ALU = Color3.fromRGB(150, 152, 156)
	local RUST = Color3.fromRGB(110, 70, 45)
	local DARK = Color3.fromRGB(20, 20, 22)

	local Wd, D, G, FH, NF = 12, 22, 11, 8.5, math.clamp(opts.floors or 8, 3, 8)
	local TOP = G + FH * NF
	local hx = Wd / 2
	local nLights = 0

	-- tenants per upper floor: name, sign colour, window treatment
	local bars = {
		{ "スナック 椿", Color3.fromRGB(230, 70, 110), "curtain" },
		{ "BAR 灯台", Color3.fromRGB(240, 170, 60), "neon" },
		{ "カラオケ 銀河", Color3.fromRGB(80, 160, 255), "blind" },
		{ "居酒屋 二番星", Color3.fromRGB(240, 90, 50), "curtain" },
		{ "Bar 鴉", Color3.fromRGB(180, 120, 255), "neon" },
		{ "スナック ゆかり", Color3.fromRGB(255, 120, 190), "dark" },
		{ "麻雀 東風", Color3.fromRGB(80, 200, 120), "blind" },
		{ "空室", Color3.fromRGB(200, 200, 196), "dark" },
	}
	if opts.shuffle then for i = #bars, 2, -1 do local j = rng:NextInteger(1, i); bars[i], bars[j] = bars[j], bars[i] end end

	---------------------------------------------------------------- shell
	P("SideL", Vector3.new(1, TOP + 1, D), -hx + 0.5, (TOP + 1) / 2, D / 2, CONC, M.Concrete)
	P("SideR", Vector3.new(1, TOP + 1, D), hx - 0.5, (TOP + 1) / 2, D / 2, CONC, M.Concrete)
	P("Back", Vector3.new(Wd, TOP + 1, 1), 0, (TOP + 1) / 2, D - 0.5, CONC, M.Concrete)
	for f = 0, NF do
		P("Slab", Vector3.new(Wd - 2, 1, D - 2), 0, (f == 0) and 0.5 or (G + (f - 1) * FH), D / 2, CONC, M.Concrete)
	end
	-- right side wall: seams, rust streaks from old brackets, AC units + pipe chase
	for f = 1, NF do
		local y0 = G + (f - 1) * FH
		P("Seam", Vector3.new(0.06, 0.12, D - 1), hx + 0.03, y0, D / 2, Color3.fromRGB(96, 94, 90))
		if rng:NextNumber() < 0.6 then
			local z = rng:NextNumber(5, D - 4)
			P("ACBody", Vector3.new(1.0, 1.8, 2.5), hx + 0.7, y0 + 3, z, Color3.fromRGB(222, 222, 216), M.SmoothPlastic)
			P("ACBracket", Vector3.new(1.2, 0.15, 2.6), hx + 0.6, y0 + 2.05, z, STEEL, M.Metal, "HollowSteel")
			local len = rng:NextNumber(2, 4)
			P("Rust", Vector3.new(0.02, len, rng:NextNumber(0.3, 0.7)), hx + 0.011, y0 + 2 - len / 2, z + rng:NextNumber(-1, 1), RUST, M.SmoothPlastic, nil,
				{ Transparency = 0.6, CanCollide = false, CanQuery = false, CastShadow = false })
		end
	end
	P("PipeChase", Vector3.new(0.8, TOP - 1, 0.8), hx + 0.4, (TOP - 1) / 2 + 1, D - 3, Color3.fromRGB(200, 198, 192), M.SmoothPlastic)
	P("Drain", Vector3.new(0.4, TOP, 0.4), hx + 0.3, TOP / 2, 0.8, Color3.fromRGB(70, 72, 74), M.Metal)

	---------------------------------------------------------------- upper floors
	local wL, wR = -hx + 1.4, 2.4      -- one window per floor, left of the sign column
	for f = 1, NF do
		local y0 = G + (f - 1) * FH
		local bar = bars[f]
		local sill, head = y0 + 2.4, y0 + FH - 1.2
		local oh = head - sill
		-- cladding: spandrel, head, piers; slab line in a lighter tile
		P("Band", Vector3.new(Wd + 0.2, 0.6, 1.1), 0, y0 + 0.3, 0.45, CLAD2, M.CeramicTiles)
		P("Spandrel", Vector3.new(Wd, sill - y0 - 0.6, 1), 0, (sill + y0 + 0.6) / 2, 0.5, CLAD, M.CeramicTiles)
		P("Head", Vector3.new(Wd, y0 + FH - head, 1), 0, (head + y0 + FH) / 2, 0.5, CLAD, M.CeramicTiles)
		P("Pier", Vector3.new(wL + hx, oh, 1), (-hx + wL) / 2, (sill + head) / 2, 0.5, CLAD, M.CeramicTiles)
		P("Pier", Vector3.new(hx - wR, oh, 1), (wR + hx) / 2, (sill + head) / 2, 0.5, CLAD, M.CeramicTiles)
		-- steel window: frame, transom, two fixed panes
		local wcx, ww = (wL + wR) / 2, wR - wL
		for _, yy in ipairs({ sill + 0.15, head - 0.15, sill + oh * 0.72 }) do
			P("WFrame", Vector3.new(ww, 0.25, 0.35), wcx, yy, 0.9, STEEL, M.Metal, "HollowSteel")
		end
		for _, xx in ipairs({ wL + 0.12, wR - 0.12, wcx }) do
			P("WFrame", Vector3.new(0.25, oh, 0.35), xx, (sill + head) / 2, 0.9, STEEL, M.Metal, "HollowSteel")
		end
		P("WSill", Vector3.new(ww + 0.4, 0.15, 0.9), wcx, sill - 0.05, 0.3, ALU, M.Metal, "HollowSteel")
		local len = rng:NextNumber(1.2, 2.6)
		P("Streak", Vector3.new(0.4, len, 0.02), wL + 0.5 + rng:NextNumber(0, ww - 1), sill - 0.15 - len / 2, -0.011, Color3.fromRGB(30, 28, 26), M.SmoothPlastic, nil,
			{ Transparency = 0.75, CanCollide = false, CanQuery = false, CastShadow = false })
		local tr = bar[3]
		local gl = P("Glass", Vector3.new(ww - 0.3, oh - 0.3, 0.05), wcx, (sill + head) / 2, 1.0,
			(tr == "neon" or tr == "blind") and Color3.fromRGB(190, 196, 194) or Color3.fromRGB(40, 42, 46), M.Glass, nil,
			{ Transparency = (tr == "dark") and 0.15 or 0.45, Reflectance = 0.15, CastShadow = false })
		-- room behind
		local room = (tr == "dark") and Color3.fromRGB(30, 30, 32) or bar[2]:Lerp(Color3.fromRGB(40, 30, 30), 0.65)
		P("RoomBack", Vector3.new(ww, FH - 1, 0.3), wcx, y0 + 0.6 + (FH - 1) / 2, 6, room)
		P("RoomSide", Vector3.new(0.3, FH - 1, 5), wR + 0.2, y0 + 0.6 + (FH - 1) / 2, 3.5, room)
		if tr == "neon" then -- neon script sign hung inside the window
			local n = P("NeonSign", Vector3.new(ww - 1.6, 1.6, 0.05), wcx, sill + oh * 0.42, 1.6, DARK, M.SmoothPlastic, nil, { Transparency = 1 })
			local g = text(n, Enum.NormalId.Front, bar[1]:match("%S+$"), bar[2], nil, Enum.Font.Arcade)
			g.Brightness = 3
			local a = P("LightAnchor", Vector3.new(0.2, 0.2, 0.2), wcx, sill + oh * 0.42, 2.2, bar[2], M.SmoothPlastic, nil, { Transparency = 1, CanCollide = false, CanQuery = false })
			light("PointLight", a, { Color = bar[2], Range = 9, Brightness = 2.2 })
			nLights += 1
		elseif tr == "curtain" then -- gathered velvet curtains with a warm gap
			for _, s in ipairs({ -1, 1 }) do
				P("Curtain", Vector3.new(ww / 2 - 0.6, oh - 0.4, 0.2), wcx + s * (ww / 4 + 0.3), (sill + head) / 2, 1.4, Color3.fromRGB(120, 30, 40), M.Fabric)
			end
			local a = P("LightAnchor", Vector3.new(0.2, 0.2, 0.2), wcx, head - 1, 3, bar[2], M.SmoothPlastic, nil, { Transparency = 1, CanCollide = false, CanQuery = false })
			light("PointLight", a, { Color = Color3.fromRGB(255, 170, 120), Range = 8, Brightness = 1.6 })
			nLights += 1
		elseif tr == "blind" then -- venetian blinds, slats lit from behind
			for k = 0, math.floor((oh - 0.6) / 0.35) do
				P("Slat", Vector3.new(ww - 0.5, 0.08, 0.25), wcx, head - 0.4 - k * 0.35, 1.35, Color3.fromRGB(226, 222, 210), M.SmoothPlastic, nil, { CastShadow = false })
			end
			local a = P("LightAnchor", Vector3.new(0.2, 0.2, 0.2), wcx, head - 1, 3, bar[2], M.SmoothPlastic, nil, { Transparency = 1, CanCollide = false, CanQuery = false })
			light("PointLight", a, { Color = Color3.fromRGB(235, 240, 255), Range = 9, Brightness = 1.8 })
			nLights += 1
		end
		-- vinyl floor number + name on the glass
		text(P("GlassText", Vector3.new(2.6, 0.8, 0.02), wL + 1.6, sill + 0.7, 0.96, DARK, M.SmoothPlastic, nil, { Transparency = 1, CanCollide = false, CanQuery = false }),
			Enum.NormalId.Front, (f + 1) .. "F", Color3.fromRGB(240, 240, 236), nil, Enum.Font.GothamBold)

		-- protruding box sign (突き出し看板), lit, readable both ways along the street
		local sy = y0 + FH / 2 + 0.3
		local sd = 4.4
		local box = P("SignBox", Vector3.new(1.1, FH - 1.6, sd), hx - 1.9, sy, -sd / 2 - 0.4, Color3.fromRGB(250, 250, 248), M.SmoothPlastic)
		local fg, bg = bar[2], Color3.fromRGB(252, 250, 246)
		if f % 2 == 0 then fg, bg = Color3.fromRGB(255, 255, 255), bar[2] end
		for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
			local g = text(box, face, vert(bar[1]), fg, bg, Enum.Font.GothamBlack)
			local t = g:FindFirstChildOfClass("TextLabel")
			local n = select(2, t.Text:gsub("\n", "")) + 1
			if bar[1]:match("^%a") then t.Text = (bar[1]:gsub(" ", "\n")); n = 2 + select(2, bar[1]:gsub(" ", "")) end
			t.TextScaled = false; t.TextSize = math.min(56, math.floor((FH - 2) * 40 / n)); t.LineHeight = 1
		end
		P("SignCap", Vector3.new(1.3, 0.22, sd + 0.2), hx - 1.9, sy + (FH - 1.6) / 2 + 0.11, -sd / 2 - 0.4, STEEL, M.Metal, "HollowSteel")
		P("SignCap", Vector3.new(1.3, 0.22, sd + 0.2), hx - 1.9, sy - (FH - 1.6) / 2 - 0.11, -sd / 2 - 0.4, STEEL, M.Metal, "HollowSteel")
		P("SignArm", Vector3.new(0.3, 0.3, 1.2), hx - 1.9, sy + 1.8, -0.2, STEEL, M.Metal, "HollowSteel")
		P("SignArm", Vector3.new(0.3, 0.3, 1.2), hx - 1.9, sy - 1.8, -0.2, STEEL, M.Metal, "HollowSteel")
		if f < NF then
			local sl = P("SignLight", Vector3.new(0.2, 0.2, 0.2), hx - 1.9, sy, -sd / 2 - 0.4, bar[2], M.SmoothPlastic, nil, { Transparency = 1, CanCollide = false, CanQuery = false })
			light("PointLight", sl, { Color = bar[2], Range = 7, Brightness = 1.2 })
			nLights += 1
		end
	end

	---------------------------------------------------------------- ground floor
	P("GBase", Vector3.new(Wd + 0.2, 0.9, 1.2), 0, 0.45, 0.3, Color3.fromRGB(40, 38, 36), M.Granite)
	P("GHead", Vector3.new(Wd, 1.6, 1.1), 0, G - 0.8, 0.5, CLAD2, M.CeramicTiles)
	-- izakaya (left 7): wooden facade, lattice sliding door, noren, red lantern, menu board
	local iL, iR = -hx + 0.4, 1.6
	local icx = (iL + iR) / 2
	P("IzaWall", Vector3.new(iR - iL, G - 1.6, 0.6), icx, (G - 1.6) / 2 + 0.9, 1.4, Color3.fromRGB(96, 66, 42), M.WoodPlanks)
	P("IzaEave", Vector3.new(iR - iL + 0.6, 0.35, 1.8), icx, G - 2.1, -0.2, Color3.fromRGB(50, 40, 34), M.Wood)
	for k = 0, 8 do -- roof tiles suggestion on the eave
		P("EaveTile", Vector3.new(0.7, 0.12, 1.8), iL + 0.4 + k * (iR - iL - 0.8) / 8, G - 1.88, -0.2, Color3.fromRGB(60, 62, 66), M.Slate)
	end
	-- lattice door (koshi-do)
	P("DoorFrame", Vector3.new(3.6, 6.6, 0.3), icx - 0.4, 3.3 + 0.9, 1.0, Color3.fromRGB(70, 48, 30), M.Wood)
	P("DoorPaper", Vector3.new(3.2, 6.2, 0.05), icx - 0.4, 3.3 + 0.9, 0.9, Color3.fromRGB(255, 236, 200), M.Neon, nil, { Transparency = 0.25 })
	for k = 1, 7 do
		P("Lattice", Vector3.new(0.12, 6.2, 0.12), icx - 0.4 - 1.6 + k * 0.4, 3.3 + 0.9, 0.82, Color3.fromRGB(80, 54, 34), M.Wood)
	end
	local il = P("IzaLight", Vector3.new(0.2, 0.2, 0.2), icx, 4, 3, DARK, M.SmoothPlastic, nil, { Transparency = 1, CanCollide = false, CanQuery = false })
	light("PointLight", il, { Color = Color3.fromRGB(255, 200, 140), Range = 10, Brightness = 1.6 })
	nLights += 1
	-- noren: 4 cloth strips with the shop name, hanging from a rod
	P("NorenRod", Vector3.new(4.2, 0.15, 0.15), icx - 0.4, 7.4, 0.55, Color3.fromRGB(60, 40, 26), M.Wood)
	local nname = { "炉", "端", "ま", "る" }
	for k = 1, 4 do
		local s = P("Noren", Vector3.new(0.95, 2.6, 0.05), icx - 0.4 - 1.55 + (k - 1) * 1.03, 6.1, 0.55, Color3.fromRGB(30, 40, 70), M.Fabric, nil, { CanCollide = false })
		text(s, Enum.NormalId.Front, nname[k], Color3.fromRGB(240, 236, 226), nil, Enum.Font.Antique)
	end
	-- red paper lantern (akachochin)
	local lan = W("Lantern", Vector3.new(1.4, 2.0, 1.4), CFrame.new(iR - 1.0, 5.6, -0.6), Color3.fromRGB(220, 40, 30), M.Neon, nil, { Shape = Enum.PartType.Ball, CanCollide = false })
	text(lan, Enum.NormalId.Front, "や\nき\nと\nり", Color3.fromRGB(20, 10, 10), nil, Enum.Font.Antique)
	P("LanternCap", Vector3.new(1.0, 0.2, 1.0), iR - 1.0, 6.65, -0.6, DARK)
	P("LanternCap", Vector3.new(1.0, 0.2, 1.0), iR - 1.0, 4.55, -0.6, DARK)
	P("LanternHook", Vector3.new(0.1, 1.0, 0.1), iR - 1.0, 7.2, -0.6, DARK)
	light("PointLight", lan, { Color = Color3.fromRGB(255, 80, 50), Range = 8, Brightness = 1.4 })
	nLights += 1
	-- shop sign board above the eave
	local isg = P("IzaSign", Vector3.new(iR - iL - 0.4, 1.4, 0.3), icx, G - 0.8, -0.15, Color3.fromRGB(230, 220, 196), M.Wood)
	text(isg, Enum.NormalId.Front, "炉端焼  まる", Color3.fromRGB(40, 24, 16), nil, Enum.Font.Antique)
	-- standing menu board + beer crates on the pavement
	W("MenuBoard", Vector3.new(1.6, 2.6, 0.15), CFrame.new(iL + 1, 1.4, -1.2) * CFrame.Angles(math.rad(-8), math.rad(20), 0), Color3.fromRGB(30, 34, 30), M.SmoothPlastic)
	for k = 0, 1 do
		P("Crate", Vector3.new(1.4, 0.9, 1.0), iL + 0.9, 0.45 + k * 0.9, 0.2, (k == 0) and Color3.fromRGB(200, 150, 40) or Color3.fromRGB(40, 90, 160), M.Plastic)
	end
	-- stair entrance (right 4): lit treads rising into the building, directory board, mail slots
	local sL, sR = iR + 0.4, hx - 0.4
	local scx = (sL + sR) / 2
	P("StairWallL", Vector3.new(0.3, G - 1.6, 12), sL, (G - 1.6) / 2, 6, Color3.fromRGB(200, 196, 188), M.Plaster, "HollowPlaster")
	for k = 0, 11 do
		P("Tread", Vector3.new(sR - sL - 0.3, 0.6, 1.0), scx, 0.3 + k * 0.6, 1.5 + k * 0.85, Color3.fromRGB(120, 116, 110), M.Concrete)
		P("Nosing", Vector3.new(sR - sL - 0.3, 0.06, 0.15), scx, 0.62 + k * 0.6, 1.05 + k * 0.85, Color3.fromRGB(200, 170, 60), M.Metal)
	end
	local sl = P("StairLight", Vector3.new(1.6, 0.12, 0.6), scx, G - 1.9, 4, Color3.fromRGB(235, 245, 255), M.Neon)
	light("PointLight", sl, { Color = Color3.fromRGB(230, 240, 255), Range = 12, Brightness = 1.4 })
	nLights += 1
	local lines = {}
	for f = NF, 1, -1 do table.insert(lines, (f + 1) .. "F " .. bars[f][1]) end
	table.insert(lines, "1F 炉端焼 まる")
	local dir = P("Directory", Vector3.new(0.12, 4.2, 2.2), sR - 0.1, 4.2, 0.4, Color3.fromRGB(20, 20, 24), M.SmoothPlastic)
	local dg = text(dir, Enum.NormalId.Left, table.concat(lines, "\n"), Color3.fromRGB(240, 240, 236), Color3.fromRGB(24, 24, 30), Enum.Font.GothamMedium)
	dg:FindFirstChildOfClass("TextLabel").TextXAlignment = Enum.TextXAlignment.Left
	local nm = P("BldgName", Vector3.new(sR - sL, 0.7, 0.1), scx, G - 1.3, -0.05, DARK, M.SmoothPlastic, nil, { Transparency = 1, CanCollide = false })
	text(nm, Enum.NormalId.Front, "第三 星屑ビル", Color3.fromRGB(210, 196, 150), nil, Enum.Font.Antique)

	---------------------------------------------------------------- roof
	P("RoofSlab", Vector3.new(Wd, 1, D), 0, TOP + 0.5, D / 2, CONC, M.Concrete)
	P("Parapet", Vector3.new(Wd, 2.2, 0.8), 0, TOP + 1.1, 0.4, CLAD, M.CeramicTiles)
	P("Coping", Vector3.new(Wd + 0.2, 0.2, 1.0), 0, TOP + 2.3, 0.4, ALU, M.Metal, "HollowSteel")
	for _, x in ipairs({ -hx + 0.4, hx - 0.4 }) do P("Parapet", Vector3.new(0.8, 2.2, D), x, TOP + 1.1, D / 2, CONC, M.Concrete) end
	P("Parapet", Vector3.new(Wd, 2.2, 0.8), 0, TOP + 1.1, D - 0.4, CONC, M.Concrete)
	P("TankStand", Vector3.new(4, 3, 4), 1, TOP + 2.5, D - 6, STEEL, M.Metal, "HollowSteel")
	W("Tank", Vector3.new(4.6, 3.6, 3.6), CFrame.new(1, TOP + 5.8, D - 6) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(150, 170, 186), M.SmoothPlastic, nil, { Shape = Enum.PartType.Cylinder })
	-- rooftop crown sign facing the street
	for _, x in ipairs({ -3.5, 3.5 }) do P("CrownPost", Vector3.new(0.3, 5, 0.3), x, TOP + 3, 2, STEEL, M.Metal, "HollowSteel") end
	local crown = P("CrownSign", Vector3.new(9, 2.6, 0.3), 0, TOP + 5, 2, Color3.fromRGB(20, 20, 24), M.SmoothPlastic)
	local cg = text(crown, Enum.NormalId.Front, "星屑ビル", Color3.fromRGB(255, 220, 120), nil, Enum.Font.GothamBlack)
	cg.Brightness = 2.5

	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CanTouch = false
			local n = p.Name
			if n == "Slat" or n == "Lattice" or n == "Noren" or n == "Streak" or n == "Rust" or n == "Seam" or n == "EaveTile"
				or n == "Nosing" or n:find("Light") or n == "Curtain" then
				p.CanCollide = false; p.CanQuery = false
			end
		end
	end
	model:SetAttribute("Lights", nLights)
	model.WorldPivot = O
	model.Parent = parent
	return model
end

return H
