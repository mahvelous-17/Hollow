-- Hero building 2: a 7-storey Tokyo residential "mansion" (apartment block), built from Parts.
-- 1 stud ~ 0.35 m. Ground storey 10 (entrance + bicycle parking), upper storeys 9 (3.15 m), 30 wide x 22 deep.
-- Origin O = front-bottom-centre; local -Z points out to the street, +X is the right-hand side.
-- Reference grammar (real 1990s-2000s Tokyo RC apartment blocks):
--   * continuous balconies with frosted balustrade panels and white fire-escape partition boards
--   * wall columns at the ends projecting past the balconies, slab edges as horizontal bands
--   * life on the balconies: AC outdoor units, laundry poles, plants, curtains half drawn
--   * ground floor: stone-clad entrance with canopy + metal letters, mailboxes, covered bike parking
local H = {}
local M = Enum.Material

function H.build(parent, O, seed, opts)
	opts = opts or {}
	local rng = Random.new(seed or 2)
	local model = Instance.new("Model")
	model.Name = "HeroMansion"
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
	local function text(part, face, str, col, bg, font)
		local g = Instance.new("SurfaceGui")
		g.Face = face; g.LightInfluence = 0; g.Brightness = 1.4
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; g.PixelsPerStud = 40
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = bg and 0 or 1
		if bg then t.BackgroundColor3 = bg end
		t.Text = str; t.TextColor3 = col; t.TextScaled = true
		t.Font = font or Enum.Font.GothamBold
		t.Parent = g; g.Parent = part
		return g
	end
	local function light(cls, part, props)
		local l = Instance.new(cls)
		for k, v in pairs(props) do l[k] = v end
		l.Parent = part
		return l
	end

	-- palette
	local WALL = opts.wall or Color3.fromRGB(226, 220, 208)      -- off-white mosaic tile
	local WALL2 = opts.accent or Color3.fromRGB(150, 128, 108)     -- brown accent tile on end columns
	local CONC = Color3.fromRGB(196, 192, 184)
	local SOFFIT = Color3.fromRGB(236, 234, 228)
	local STONE = Color3.fromRGB(88, 84, 80)
	local ALU = Color3.fromRGB(178, 180, 182)
	local ALUD = Color3.fromRGB(72, 74, 78)
	local FROST = Color3.fromRGB(196, 206, 204)
	local GLASSC = Color3.fromRGB(140, 160, 170)
	local DARK = Color3.fromRGB(26, 26, 28)

	local Wd, D, G, FH, NF = 30, 22, 10, 9, math.clamp(opts.floors or 6, 3, 9)
	local TOP = G + FH * NF
	local hx = Wd / 2
	local BD = 4.6                 -- balcony depth
	local units = { { -15, -5 }, { -5, 5 }, { 5, 15 } }

	---------------------------------------------------------------- shell
	P("SideL", Vector3.new(1, TOP + 1, D), -hx + 0.5, (TOP + 1) / 2, D / 2, CONC, M.Concrete)
	P("SideR", Vector3.new(1, TOP + 1, D), hx - 0.5, (TOP + 1) / 2, D / 2, CONC, M.Concrete)
	P("Back", Vector3.new(Wd, TOP + 1, 1), 0, (TOP + 1) / 2, D - 0.5, CONC, M.Concrete)
	for f = 0, NF do
		local y = (f == 0) and 0.5 or (G + (f - 1) * FH)
		P("Slab", Vector3.new(Wd - 2, 1, D - 2), 0, y, D / 2, CONC, M.Concrete)
	end
	for f = 1, NF do -- construction joints on both side walls
		for _, sx in ipairs({ -hx - 0.03, hx + 0.03 }) do
			P("Seam", Vector3.new(0.06, 0.12, D - 1), sx, G + (f - 1) * FH, D / 2, Color3.fromRGB(120, 118, 112))
		end
	end
	-- small bathroom windows on the right side wall
	for f = 1, NF do
		local y0 = G + (f - 1) * FH
		for _, z in ipairs({ 8, 15 }) do
			P("SideWin", Vector3.new(0.3, 2.2, 2.4), hx + 0.05, y0 + 5.6, z, ALU, M.Metal, "HollowSteel")
			P("SideGlass", Vector3.new(0.32, 1.8, 2.0), hx + 0.06, y0 + 5.6, z, FROST, M.Glass, nil, { Transparency = 0.15 })
			P("SideGrille", Vector3.new(0.5, 0.12, 2.4), hx + 0.25, y0 + 4.5, z, ALU, M.Metal, "HollowSteel")
		end
	end

	-- end wall-columns: project past the balconies, run from ground to parapet
	for _, s in ipairs({ -1, 1 }) do
		P("EndCol", Vector3.new(1.6, TOP + 3.2, BD + 1.2), s * (hx - 0.8), (TOP + 3.2) / 2, -(BD + 1.2) / 2 + 0.6, WALL2, M.Brick, "HollowBrickTile")
		P("ColCap", Vector3.new(1.9, 0.35, BD + 1.5), s * (hx - 0.8), TOP + 3.35, -(BD + 1.2) / 2 + 0.6, CONC, M.Concrete)
	end

	---------------------------------------------------------------- residential floors
	local curtainCols = {
		Color3.fromRGB(232, 222, 200), Color3.fromRGB(180, 196, 210), Color3.fromRGB(214, 190, 170),
		Color3.fromRGB(200, 205, 190), Color3.fromRGB(240, 236, 228), Color3.fromRGB(170, 150, 140),
	}
	local clothesCols = {
		Color3.fromRGB(236, 236, 230), Color3.fromRGB(236, 236, 230), Color3.fromRGB(90, 100, 120),
		Color3.fromRGB(176, 150, 130), Color3.fromRGB(140, 150, 140), Color3.fromRGB(70, 70, 74),
	}
	local nLights = 0
	for f = 1, NF do
		local y0 = G + (f - 1) * FH
		-- balcony slab + edge band + soffit
		P("BalSlab", Vector3.new(Wd - 3.2, 0.9, BD), 0, y0 + 0.45, -BD / 2, CONC, M.Concrete)
		P("SlabEdge", Vector3.new(Wd - 3.2, 1.2, 0.3), 0, y0 + 0.3, -BD - 0.05, WALL, M.CeramicTiles)
		P("Soffit", Vector3.new(Wd - 3.2, 0.05, BD - 0.2), 0, y0 - 0.03, -BD / 2, SOFFIT, M.SmoothPlastic)
		P("Drip", Vector3.new(Wd - 3.2, 0.08, 0.08), 0, y0 - 0.3, -BD - 0.15, Color3.fromRGB(90, 88, 84))
		-- balustrade: curb, frosted panels in aluminium frames, handrail
		local by = y0 + 0.9
		P("Curb", Vector3.new(Wd - 3.2, 0.6, 0.5), 0, by + 0.3, -BD + 0.25, CONC, M.Concrete)
		local postX = {}
		for x = -hx + 1.6, hx - 1.6 + 0.01, (Wd - 3.2) / 12 do table.insert(postX, x) end
		for i = 1, #postX do
			P("BPost", Vector3.new(0.18, 3.4, 0.18), postX[i], by + 0.6 + 1.7, -BD + 0.25, ALU, M.Metal, "HollowSteel")
			if i < #postX then
				local cx = (postX[i] + postX[i + 1]) / 2
				P("BPanel", Vector3.new(postX[i + 1] - postX[i] - 0.2, 2.6, 0.08), cx, by + 0.6 + 1.45, -BD + 0.25, FROST, M.Glass, nil,
					{ Transparency = 0.35, Reflectance = 0.05, CastShadow = false })
			end
		end
		P("Handrail", Vector3.new(Wd - 3.2, 0.25, 0.4), 0, by + 4.1, -BD + 0.25, ALU, M.Metal, "HollowSteel")
		P("MidRail", Vector3.new(Wd - 3.2, 0.12, 0.14), 0, by + 0.65, -BD + 0.25, ALU, M.Metal, "HollowSteel")

		for u, ux in ipairs(units) do
			local a, b = ux[1], ux[2]
			local cx = (a + b) / 2
			local edgeA = (u == 1) and a + 1.6 or a
			local edgeB = (u == 3) and b - 1.6 or b
			-- facade wall with one sliding-door opening (7 wide x 6.6 tall)
			local dw, dh = 6.4, 6.6
			local dl, dr = cx - dw / 2, cx + dw / 2
			P("FWall", Vector3.new(dl - edgeA, FH - 0.9, 0.8), (edgeA + dl) / 2, y0 + 0.9 + (FH - 0.9) / 2, 0.4, WALL, M.CeramicTiles)
			P("FWall", Vector3.new(edgeB - dr, FH - 0.9, 0.8), (dr + edgeB) / 2, y0 + 0.9 + (FH - 0.9) / 2, 0.4, WALL, M.CeramicTiles)
			P("FWall", Vector3.new(dw, FH - 0.9 - dh, 0.8), cx, y0 + 0.9 + dh + (FH - 0.9 - dh) / 2, 0.4, WALL, M.CeramicTiles)
			-- door frame + 2 sliding leaves
			local dy = y0 + 0.9 + dh / 2
			P("DFrame", Vector3.new(dw, 0.25, 0.5), cx, y0 + 0.9 + dh - 0.12, 0.3, ALU, M.Metal, "HollowSteel")
			P("DFrame", Vector3.new(dw, 0.3, 0.5), cx, y0 + 1.05, 0.3, ALU, M.Metal, "HollowSteel")
			P("DFrame", Vector3.new(0.25, dh, 0.5), dl + 0.12, dy, 0.3, ALU, M.Metal, "HollowSteel")
			P("DFrame", Vector3.new(0.25, dh, 0.5), dr - 0.12, dy, 0.3, ALU, M.Metal, "HollowSteel")
			local open = rng:NextNumber(0, 1.2)
			for k, s in ipairs({ -1, 1 }) do
				local lx = cx + s * dw / 4 + ((k == 1) and open or 0)
				local z = (k == 1) and 0.2 or 0.42
				P("Leaf", Vector3.new(0.15, dh - 0.3, 0.12), lx - dw / 4 + 0.08, dy, z, ALU, M.Metal, "HollowSteel")
				P("Leaf", Vector3.new(0.15, dh - 0.3, 0.12), lx + dw / 4 - 0.08, dy, z, ALU, M.Metal, "HollowSteel")
				P("Leaf", Vector3.new(dw / 2, 0.15, 0.12), lx, y0 + 0.9 + dh - 0.35, z, ALU, M.Metal, "HollowSteel")
				P("Glass", Vector3.new(dw / 2 - 0.3, dh - 0.6, 0.04), lx, dy, z, GLASSC, M.Glass, nil, { Transparency = 0.6, Reflectance = 0.12, CastShadow = false })
			end
			-- room behind + curtains, lit or not
			local lit = rng:NextNumber() < 0.6
			local warm = rng:NextNumber() < 0.7
			local lc = warm and Color3.fromRGB(255, 222, 176) or Color3.fromRGB(230, 240, 255)
			local roomCol = lit and (warm and Color3.fromRGB(230, 214, 190) or Color3.fromRGB(214, 222, 228)) or Color3.fromRGB(56, 56, 58)
			P("RoomBack", Vector3.new(b - a - 0.6, FH - 1, 0.3), cx, y0 + 0.9 + (FH - 1) / 2, 8, roomCol)
			P("RoomSide", Vector3.new(0.3, FH - 1, 7.4), a + 0.3, y0 + 0.9 + (FH - 1) / 2, 4.5, roomCol)
			P("RoomCeil", Vector3.new(b - a - 0.6, 0.2, 7.4), cx, y0 + FH - 0.2, 4.5, Color3.fromRGB(220, 218, 212))
			local ccol = curtainCols[rng:NextInteger(1, #curtainCols)]
			local cl = rng:NextNumber(0.6, 2.6)
			local cr = rng:NextNumber(0.6, 2.6)
			P("Curtain", Vector3.new(cl, dh - 0.4, 0.12), dl + cl / 2 + 0.3, dy + 0.1, 1.2, ccol, M.Fabric, nil, { CastShadow = false })
			P("Curtain", Vector3.new(cr, dh - 0.4, 0.12), dr - cr / 2 - 0.3, dy + 0.1, 1.2, ccol, M.Fabric, nil, { CastShadow = false })
			if rng:NextNumber() < 0.5 then -- lace sheer across the rest
				P("Sheer", Vector3.new(dw - cl - cr - 0.6, dh - 0.4, 0.05), (dl + cl + dr - cr) / 2, dy + 0.1, 1.35, Color3.fromRGB(245, 245, 240), M.Fabric, nil, { Transparency = 0.45, CastShadow = false })
			end
			if lit then
				P("CeilLamp", Vector3.new(1.6, 0.25, 1.6), cx, y0 + FH - 0.4, 4.5, lc, M.Neon)
				local an = P("LightAnchor", Vector3.new(0.2, 0.2, 0.2), cx, y0 + FH - 1.2, 4.5, lc, M.SmoothPlastic, nil, { Transparency = 1, CanCollide = false, CanQuery = false })
				light("PointLight", an, { Color = lc, Range = 14, Brightness = 1.6, Shadows = true })
				nLights += 1
				P("Furniture", Vector3.new(rng:NextNumber(2.5, 4), rng:NextNumber(1.2, 3.2), 1.4), cx + rng:NextNumber(-2, 2), y0 + 0.9 + 1.2, 7, Color3.fromRGB(96, 80, 66))
			end

			-- fire-escape partition board between units (隔て板)
			if u < 3 then
				local pb = P("Partition", Vector3.new(0.12, 6.4, BD - 0.6), b, y0 + 0.9 + 3.2, -BD / 2 + 0.1, Color3.fromRGB(238, 238, 232), M.SmoothPlastic)
				P("PFrame", Vector3.new(0.2, 6.5, 0.15), b, y0 + 0.9 + 3.25, -BD + 0.4, ALU, M.Metal, "HollowSteel")
				P("PFrame", Vector3.new(0.2, 0.15, BD - 0.6), b, y0 + 0.9 + 6.45, -BD / 2 + 0.1, ALU, M.Metal, "HollowSteel")
				local lbl = P("PLabel", Vector3.new(0.14, 0.9, 2.2), b, y0 + 0.9 + 4.6, -BD / 2, Color3.fromRGB(238, 238, 232), M.SmoothPlastic, nil, { CanCollide = false, CanQuery = false })
				text(lbl, Enum.NormalId.Left, "非常の際は\nここを破って隣戸へ避難できます", Color3.fromRGB(190, 40, 40), nil, Enum.Font.Gotham)
				text(lbl, Enum.NormalId.Right, "非常の際は\nここを破って隣戸へ避難できます", Color3.fromRGB(190, 40, 40), nil, Enum.Font.Gotham)
				_ = pb
			end

			-- balcony life ---------------------------------------------------------
			-- AC outdoor unit on the floor, hose run into the wall
			local acx = (rng:NextNumber() < 0.5) and (edgeA + 1.6) or (edgeB - 1.6)
			P("ACBody", Vector3.new(2.6, 1.9, 0.9), acx, y0 + 0.9 + 0.95, -0.9, Color3.fromRGB(232, 232, 226), M.SmoothPlastic)
			W("ACFan", Vector3.new(0.06, 1.4, 1.4), CFrame.new(acx - 0.35, y0 + 0.9 + 0.95, -1.37) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(70, 72, 74), M.Metal, nil, { Shape = Enum.PartType.Cylinder })
			P("ACGrille", Vector3.new(1.3, 1.3, 0.05), acx - 0.35, y0 + 0.9 + 0.95, -1.39, Color3.fromRGB(150, 150, 146), M.DiamondPlate, nil, { Transparency = 0.3 })
			P("ACHose", Vector3.new(0.3, 2.6, 0.3), acx + 0.9, y0 + 0.9 + 2.6, -0.3, Color3.fromRGB(236, 234, 228), M.SmoothPlastic)
			-- laundry poles on hangers under the slab above
			local poleY = y0 + FH - 1.6
			for _, z in ipairs({ -BD + 1.4, -BD + 2.6 }) do
				P("PoleHanger", Vector3.new(0.12, 1.3, 0.12), edgeA + 0.8, poleY + 0.65, z, ALU, M.Metal, "HollowSteel")
				P("PoleHanger", Vector3.new(0.12, 1.3, 0.12), edgeB - 0.8, poleY + 0.65, z, ALU, M.Metal, "HollowSteel")
				W("LaundryPole", Vector3.new(edgeB - edgeA - 1.2, 0.16, 0.16), CFrame.new(cx, poleY, z), Color3.fromRGB(200, 204, 210), M.Metal, nil, { Shape = Enum.PartType.Cylinder })
			end
			if rng:NextNumber() < 0.3 then -- clothes drying (a few units only; muted colours)
				local n = rng:NextInteger(3, 6)
				for k = 1, n do
					local w = rng:NextNumber(0.9, 1.7)
					local h = rng:NextNumber(1.2, 2.4)
					local x = edgeA + 1.2 + (k - 0.5) * (edgeB - edgeA - 2.4) / n
					P("Cloth", Vector3.new(w, h, 0.08), x, poleY - h / 2 - 0.1, -BD + 1.4, clothesCols[rng:NextInteger(1, #clothesCols)], M.Fabric, nil, { CastShadow = true, CanCollide = false })
					P("Hanger", Vector3.new(w * 0.8, 0.08, 0.08), x, poleY - 0.1, -BD + 1.4, Color3.fromRGB(80, 120, 200), M.SmoothPlastic, nil, { CanCollide = false })
				end
			end
			if rng:NextNumber() < 0.5 then -- plants in pots
				for k = 1, rng:NextInteger(1, 3) do
					local px = cx + rng:NextNumber(-3, 3)
					P("Pot", Vector3.new(0.9, 0.9, 0.9), px, y0 + 0.9 + 0.45, -BD + 1.1, Color3.fromRGB(150, 90, 60), M.Slate)
					W("Leaves", Vector3.new(1.4, 1.4, 1.4), CFrame.new(px, y0 + 0.9 + 1.4, -BD + 1.1), Color3.fromRGB(60, 110, 55), M.Grass, nil, { Shape = Enum.PartType.Ball })
				end
			end
			-- balcony ceiling light (on for a few)
			local bl = P("BalLamp", Vector3.new(0.8, 0.2, 0.8), cx, y0 + FH - 0.05 - 0.1, -1.2, Color3.fromRGB(250, 246, 230), M.SmoothPlastic)
			if lit and rng:NextNumber() < 0.35 then
				bl.Material = M.Neon
				light("PointLight", bl, { Color = Color3.fromRGB(255, 236, 200), Range = 7, Brightness = 0.8 })
				nLights += 1
			end
		end
		-- drainpipe in the balcony corner, dropping through each slab
		P("Drain", Vector3.new(0.4, FH, 0.4), hx - 2, y0 + FH / 2, -BD + 0.7, Color3.fromRGB(210, 208, 202), M.SmoothPlastic)
	end
	P("Drain", Vector3.new(0.4, G, 0.4), hx - 2, G / 2, -BD + 0.7, Color3.fromRGB(210, 208, 202), M.SmoothPlastic)

	---------------------------------------------------------------- ground storey
	P("BaseCourse", Vector3.new(Wd - 3.2, 0.8, 0.6), 0, 0.4, 0.2, STONE, M.Granite)
	-- entrance (centre-right): recessed lobby, stone cladding, canopy, metal letters
	local eL, eR = -1, 9
	local rec = 3
	P("EStone", Vector3.new(2.4, G, 1), eL - 1.2, G / 2, 0.5, STONE, M.Granite)
	P("EStone", Vector3.new(hx - 1.6 - eR, G, 1), (eR + hx - 1.6) / 2, G / 2, 0.5, STONE, M.Granite)
	P("EHead", Vector3.new(eR - eL, G - 8, 1), (eL + eR) / 2, 8 + (G - 8) / 2, 0.5, STONE, M.Granite)
	-- lobby walls + floor + ceiling
	P("LobbyFloor", Vector3.new(eR - eL, 0.3, rec + 8), (eL + eR) / 2, 0.15, (rec + 8) / 2, Color3.fromRGB(70, 68, 66), M.Marble)
	P("LobbyCeil", Vector3.new(eR - eL, 0.3, rec + 8), (eL + eR) / 2, 8, (rec + 8) / 2, Color3.fromRGB(235, 232, 226))
	P("LobbyWall", Vector3.new(0.4, 8, rec + 8), eL + 0.2, 4, (rec + 8) / 2, Color3.fromRGB(210, 196, 172), M.WoodPlanks)
	P("LobbyWall", Vector3.new(0.4, 8, rec + 8), eR - 0.2, 4, (rec + 8) / 2, Color3.fromRGB(226, 222, 214), M.Plaster, "HollowPlaster")
	P("LobbyBack", Vector3.new(eR - eL, 8, 0.4), (eL + eR) / 2, 4, rec + 8, Color3.fromRGB(226, 222, 214), M.Plaster, "HollowPlaster")
	-- mailboxes on the right lobby wall (3 x 6)
	for r = 0, 5 do
		for c = 0, 2 do
			local mz = rec + 1.5 + c * 1.6
			local my = 1.6 + r * 0.9
			local mb = P("Mailbox", Vector3.new(0.3, 0.8, 1.5), eR - 0.55, my, mz, Color3.fromRGB(150, 152, 156), M.Metal, "HollowSteel")
			P("MailSlot", Vector3.new(0.05, 0.08, 1.0), eR - 0.72, my + 0.2, mz, DARK)
			_ = mb
		end
	end
	-- auto door glass line at the recess
	P("EFrame", Vector3.new(eR - eL, 0.4, 0.4), (eL + eR) / 2, 7.6, rec, ALU, M.Metal, "HollowSteel")
	for _, x in ipairs({ eL + 0.2, (eL + eR) / 2, eR - 0.2 }) do P("EMullion", Vector3.new(0.3, 7.4, 0.4), x, 3.85, rec, ALU, M.Metal, "HollowSteel") end
	for _, x in ipairs({ eL + (eR - eL) * 0.25, eL + (eR - eL) * 0.75 }) do
		P("EGlass", Vector3.new((eR - eL) / 2 - 0.4, 7.2, 0.06), x, 3.85, rec, GLASSC, M.Glass, nil, { Transparency = 0.7, Reflectance = 0.1, CastShadow = false })
	end
	local sensor = P("DoorSensor", Vector3.new(1.4, 0.3, 0.3), (eL + eR) / 2, 7.9, rec - 0.3, DARK)
	_ = sensor
	-- canopy with downlights
	P("Canopy", Vector3.new(eR - eL + 2, 0.6, rec + 3), (eL + eR) / 2, 8.7, (rec - 3) / 2 - 0.5, Color3.fromRGB(60, 62, 66), M.Metal, "HollowSteel")
	for _, x in ipairs({ eL + 2, (eL + eR) / 2, eR - 2 }) do
		local dl = P("Downlight", Vector3.new(0.6, 0.06, 0.6), x, 8.37, -1.2, Color3.fromRGB(255, 240, 215), M.Neon)
		light("SpotLight", dl, { Face = Enum.NormalId.Bottom, Angle = 80, Range = 12, Brightness = 2.2, Color = Color3.fromRGB(255, 228, 190), Shadows = true })
		nLights += 1
	end
	local lobbyL = P("LobbyLight", Vector3.new(4, 0.1, 1), (eL + eR) / 2, 7.82, rec + 4, Color3.fromRGB(255, 238, 210), M.Neon)
	light("PointLight", lobbyL, { Color = Color3.fromRGB(255, 230, 200), Range = 14, Brightness = 1.5 })
	nLights += 1
	-- building name in raised metal letters on the stone head
	local nameP = P("NameLetters", Vector3.new(7.5, 1.1, 0.1), (eL + eR) / 2, 9.2 - 0.1, -0.05, STONE, M.Granite, nil, { CanCollide = false })
	nameP.Transparency = 1
	text(nameP, Enum.NormalId.Front, "メゾン 白樺台", Color3.fromRGB(205, 190, 150), nil, Enum.Font.Antique)
	local eng = P("NameEN", Vector3.new(5.5, 0.5, 0.1), (eL + eR) / 2, 8.6 - 0.2, -0.05, STONE, M.Granite, nil, { CanCollide = false, Transparency = 1 })
	text(eng, Enum.NormalId.Front, "MAISON SHIRAKABADAI", Color3.fromRGB(205, 190, 150), nil, Enum.Font.Gotham)
	-- address plate + intercom post + steps
	local addr = P("AddrPlate", Vector3.new(1.6, 0.6, 0.08), eR + 1.2, 5.2, -0.05, Color3.fromRGB(30, 60, 120), M.SmoothPlastic)
	text(addr, Enum.NormalId.Front, "夜霧台 3-14", Color3.fromRGB(255, 255, 255), nil, Enum.Font.GothamBold)
	P("IntercomPost", Vector3.new(0.9, 4.2, 0.6), eL + 1, 2.1, rec - 1.2, Color3.fromRGB(70, 72, 76), M.Metal, "HollowSteel")
	P("IntercomPanel", Vector3.new(0.7, 1.4, 0.05), eL + 1, 3.3, rec - 1.52, Color3.fromRGB(30, 32, 36), M.Glass)
	P("Step", Vector3.new(eR - eL + 1, 0.3, 2), (eL + eR) / 2, 0.15, -0.6, Color3.fromRGB(100, 98, 94), M.Granite)

	-- bicycle parking (left): open bay under the first floor, steel columns, tube light, rack + bikes
	local bL, bR = -hx + 1.6, eL - 2.4
	P("BikeFloor", Vector3.new(bR - bL, 0.25, 10), (bL + bR) / 2, 0.12, 4, Color3.fromRGB(120, 118, 114), M.Concrete)
	P("BikeBack", Vector3.new(bR - bL, G, 0.4), (bL + bR) / 2, G / 2, 9, Color3.fromRGB(190, 186, 178), M.Concrete)
	P("BikeCeil", Vector3.new(bR - bL, 0.4, 10), (bL + bR) / 2, G - 0.2, 4, Color3.fromRGB(210, 208, 200), M.Concrete)
	P("BikeCol", Vector3.new(1.2, G, 1.2), (bL + bR) / 2, G / 2, 0.2, CONC, M.Concrete)
	local tube = P("TubeLight", Vector3.new(4, 0.18, 0.3), (bL + bR) / 2, G - 0.55, 4, Color3.fromRGB(235, 245, 255), M.Neon)
	light("PointLight", tube, { Color = Color3.fromRGB(225, 240, 255), Range = 12, Brightness = 1.2 })
	nLights += 1
	local sign = P("BikeSign", Vector3.new(2.6, 0.9, 0.06), (bL + bR) / 2, 7, 8.75, Color3.fromRGB(255, 255, 255))
	text(sign, Enum.NormalId.Front, "駐輪場 居住者専用", Color3.fromRGB(30, 90, 160), Color3.fromRGB(250, 250, 250), Enum.Font.GothamBold)
	P("BikeRail", Vector3.new(bR - bL - 1, 0.15, 0.15), (bL + bR) / 2, 1.3, 7.6, ALUD, M.Metal, "HollowSteel")
	local bikeCols = { Color3.fromRGB(200, 200, 196), Color3.fromRGB(40, 40, 44), Color3.fromRGB(170, 40, 40), Color3.fromRGB(60, 110, 160), Color3.fromRGB(220, 200, 120) }
	local nb = math.floor((bR - bL - 1) / 1.3)
	for k = 1, nb do
		local x = bL + 0.8 + (k - 0.5) * (bR - bL - 1.6) / nb
		local col = bikeCols[rng:NextInteger(1, #bikeCols)]
		local zc = 5.6 + rng:NextNumber(-0.3, 0.3)
		for _, dz in ipairs({ -1.5, 1.5 }) do
			W("Wheel", Vector3.new(0.12, 2.2, 2.2), CFrame.new(x, 1.15, zc + dz), DARK, M.Rubber, nil, { Shape = Enum.PartType.Cylinder })
		end
		W("BFrame", Vector3.new(0.12, 0.12, 3.0), CFrame.new(x, 1.7, zc) * CFrame.Angles(math.rad(-8), 0, 0), col, M.Metal)
		W("BFrame", Vector3.new(0.12, 1.4, 0.12), CFrame.new(x, 1.9, zc + 0.5) * CFrame.Angles(math.rad(15), 0, 0), col, M.Metal)
		P("Saddle", Vector3.new(0.35, 0.15, 0.7), x, 2.7, zc + 0.6, DARK, M.Leather)
		P("Bars", Vector3.new(1.3, 0.1, 0.1), x, 2.75, zc - 1.2, DARK, M.Metal)
		P("Basket", Vector3.new(0.9, 0.6, 0.7), x, 2.35, zc - 1.75, Color3.fromRGB(160, 164, 168), M.DiamondPlate, nil, { Transparency = 0.25 })
	end
	-- planting bed along the right of the entrance
	P("Planter", Vector3.new(hx - 1.6 - eR - 0.6, 1.2, 1.4), (eR + hx - 1.6) / 2, 0.6, -0.8, STONE, M.Granite)
	for k = 0, 3 do
		W("Shrub", Vector3.new(1.6, 1.4, 1.4), CFrame.new(eR + 0.8 + k * 1.2, 1.6, -0.8), Color3.fromRGB(55, 100 + k * 6, 50), M.Grass, nil, { Shape = Enum.PartType.Ball })
	end

	---------------------------------------------------------------- roof
	P("RoofSlab", Vector3.new(Wd, 1, D), 0, TOP + 0.5, D / 2, CONC, M.Concrete)
	P("Parapet", Vector3.new(Wd - 3.2, 2.6, 0.8), 0, TOP + 1.3, 0.4, WALL, M.CeramicTiles)
	P("Parapet", Vector3.new(Wd, 2.6, 0.8), 0, TOP + 1.3, D - 0.4, CONC, M.Concrete)
	P("Parapet", Vector3.new(0.8, 2.6, D), -hx + 0.4, TOP + 1.3, D / 2, CONC, M.Concrete)
	P("Parapet", Vector3.new(0.8, 2.6, D), hx - 0.4, TOP + 1.3, D / 2, CONC, M.Concrete)
	P("Coping", Vector3.new(Wd - 3, 0.25, 1.0), 0, TOP + 2.7, 0.4, ALU, M.Metal, "HollowSteel")
	-- lift machine room + stair house
	P("LiftRoom", Vector3.new(7, 6, 7), -6, TOP + 4, D - 5, CONC, M.Concrete)
	P("LiftRoof", Vector3.new(7.6, 0.4, 7.6), -6, TOP + 7.2, D - 5, Color3.fromRGB(150, 146, 140), M.Concrete)
	P("LiftDoor", Vector3.new(2.2, 4.6, 0.2), -6, TOP + 3.3, D - 8.6, Color3.fromRGB(110, 112, 116), M.Metal, "HollowSteel")
	local lamp = P("RoofLamp", Vector3.new(0.5, 0.4, 0.4), -6, TOP + 6, D - 8.75, Color3.fromRGB(255, 240, 200), M.Neon)
	light("PointLight", lamp, { Color = Color3.fromRGB(255, 230, 190), Range = 8, Brightness = 1 })
	nLights += 1
	-- TV antenna + satellite dish + condensers
	P("Mast", Vector3.new(0.18, 8, 0.18), 6, TOP + 5, D - 4, Color3.fromRGB(150, 150, 152), M.Metal)
	for k = 0, 3 do P("AntEl", Vector3.new(2.2 - k * 0.3, 0.08, 0.08), 6, TOP + 6 + k * 1.1, D - 4, Color3.fromRGB(150, 150, 152), M.Metal) end
	W("Dish", Vector3.new(0.3, 2.2, 2.2), CFrame.new(9, TOP + 3, D - 9) * CFrame.Angles(0, math.rad(-120), math.rad(25)), Color3.fromRGB(236, 236, 232), M.SmoothPlastic, nil, { Shape = Enum.PartType.Cylinder })
	for k = 0, 2 do
		P("Condenser", Vector3.new(3, 2.4, 1.2), 2 + k * 3.4, TOP + 2.2, D - 2, Color3.fromRGB(226, 226, 220), M.SmoothPlastic)
	end

	-- performance: decorative parts need no physics queries
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CanTouch = false
			local n = p.Name
			if n == "Cloth" or n == "Hanger" or n == "Curtain" or n == "Sheer" or n == "Furniture" or n == "Leaves" or n == "Seam"
				or n == "Mailbox" or n == "MailSlot" or n == "Wheel" or n == "BFrame" or n == "Saddle" or n == "Bars" or n == "Basket"
				or n:find("Light") or n:find("Lamp") or n == "ACFan" or n == "ACGrille" or n == "AntEl" or n == "Shrub" then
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
