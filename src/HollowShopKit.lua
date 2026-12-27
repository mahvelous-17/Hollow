-- HollowShopKit: real-scale shop interiors made of detailed items.
-- Items: PET bottles, cans, snack bags, boxed goods, cup noodles, sake bottles, candy jars,
-- price tags. Fixtures: wall gondolas with price rails, glass-door drink fridges, counters with
-- registers, card readers and hot cases, pack walls, display bins, basket stacks and ceiling lights.
-- Each shop gets a kind: konbini, sakaya (liquor), dagashi (sweets) or drug.
-- The old placeholder pieces (Shelf, Goods, Counter) are parked in ServerStorage._ParkedShopPieces.
-- Idempotent: shops are marked with the DetailShop attribute.
local K = {}

local function C(r, g, b) return Color3.fromRGB(r, g, b) end
local SP = Enum.Material.SmoothPlastic
local METAL = Enum.Material.Metal
local WOOD = Enum.Material.Wood
local FOIL = Enum.Material.Foil
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2)

local function P(parent, name, size, cf, col, mat, props)
	local p = Instance.new("Part")
	p.Name = name; p.Size = size; p.CFrame = cf; p.Color = col; p.Material = mat or SP
	p.Anchored = true; p.CanCollide = false; p.CanTouch = false; p.CanQuery = false
	p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
	if size.Magnitude < 2.5 then p.CastShadow = false end
	if props then for k, v in pairs(props) do p[k] = v end end
	p.Parent = parent
	return p
end

local function Cyl(parent, name, len, dia, cf, col, mat, props)
	local p = P(parent, name, Vector3.new(len, dia, dia), cf * UPRIGHT, col, mat, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function Ball(parent, name, d, cf, col, mat)
	local p = P(parent, name, Vector3.new(d, d, d), cf, col, mat)
	p.Shape = Enum.PartType.Ball
	return p
end

local function gui(part, face, ppS)
	local g = Instance.new("SurfaceGui")
	g.Face = face or Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = ppS or 90
	g.LightInfluence = 1
	g.ClipsDescendants = true
	g.Parent = part
	return g
end

local function text(parent, t, pos, size, col, font)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1; l.Position = pos; l.Size = size
	l.Text = t; l.TextScaled = true; l.TextColor3 = col or Color3.new(1, 1, 1)
	l.Font = font or Enum.Font.GothamBlack
	l.Parent = parent
	return l
end

-- packaging print: background, accent band, product name, small sub line
local function label(part, face, bg, accent, name, tc, sub)
	local g = gui(part, face)
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1); f.BackgroundColor3 = bg; f.BorderSizePixel = 0; f.Parent = g
	if accent then
		local a = Instance.new("Frame")
		a.Size = UDim2.fromScale(1, 0.2); a.Position = UDim2.fromScale(0, 0.64)
		a.BackgroundColor3 = accent; a.BorderSizePixel = 0; a.Parent = f
		local s = Instance.new("Frame")
		s.Size = UDim2.fromScale(0.22, 0.22); s.Position = UDim2.fromScale(0.72, 0.05)
		s.BackgroundColor3 = accent; s.BorderSizePixel = 0; s.Parent = f
		local cr = Instance.new("UICorner"); cr.CornerRadius = UDim.new(0.5, 0); cr.Parent = s
	end
	if name then text(f, name, UDim2.fromScale(0.06, 0.32), UDim2.fromScale(0.88, 0.28), tc) end
	if sub then text(f, sub, UDim2.fromScale(0.1, 0.66), UDim2.fromScale(0.8, 0.16), bg, Enum.Font.GothamBold) end
	return g
end

local function sign(part, face, bg, t, tc, font)
	local g = gui(part, face, 60)
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1); f.BackgroundColor3 = bg; f.BorderSizePixel = 0; f.Parent = g
	text(f, t, UDim2.fromScale(0.04, 0.1), UDim2.fromScale(0.92, 0.8), tc, font)
	return g
end

---------------------------------------------------------------- items
-- every builder: cf = base centre on the shelf, front = -Z
local D = {
	pet = { w = 0.2, h = 0.66, d = 0.2 },
	can = { w = 0.2, h = 0.42, d = 0.2 },
	bag = { w = 0.55, h = 0.75, d = 0.16 },
	cup = { w = 0.36, h = 0.37, d = 0.36 },
	sake = { w = 0.32, h = 1.3, d = 0.32 },
	jar = { w = 0.42, h = 0.54, d = 0.42 },
}
local B = {}

B.pet = function(par, cf, s, det)
	local liq = s.liq or C(220, 230, 235)
	if not det then Cyl(par, "PET", 0.6, 0.19, cf * CFrame.new(0, 0.3, 0), s.c1); return end
	Cyl(par, "PETBody", 0.44, 0.19, cf * CFrame.new(0, 0.22, 0), liq, SP, { Transparency = 0.3 })
	Cyl(par, "PETLabel", 0.17, 0.205, cf * CFrame.new(0, 0.25, 0), s.c1)
	Cyl(par, "PETShoulder", 0.09, 0.14, cf * CFrame.new(0, 0.485, 0), liq, SP, { Transparency = 0.3 })
	Cyl(par, "PETNeck", 0.06, 0.085, cf * CFrame.new(0, 0.56, 0), C(235, 238, 240), SP, { Transparency = 0.25 })
	Cyl(par, "PETCap", 0.07, 0.1, cf * CFrame.new(0, 0.625, 0), s.cap or s.c2)
end

B.can = function(par, cf, s, det)
	Cyl(par, "CanBody", 0.38, 0.2, cf * CFrame.new(0, 0.19, 0), s.c1, METAL)
	if det then
		Cyl(par, "CanBand", 0.12, 0.215, cf * CFrame.new(0, 0.2, 0), s.c2)
		Cyl(par, "CanTop", 0.04, 0.17, cf * CFrame.new(0, 0.4, 0), C(205, 205, 210), METAL)
	end
end

B.bag = function(par, cf, s, det)
	local w, h = s.w or 0.55, s.h or 0.75
	local lean = cf * CFrame.Angles(math.rad(7), 0, 0)
	local body = P(par, "Bag", Vector3.new(w, h - 0.1, 0.1), lean * CFrame.new(0, h / 2, 0.04), s.c1, FOIL)
	if det then
		local puff = P(par, "BagPuff", Vector3.new(w - 0.06, h - 0.26, 0.2), lean * CFrame.new(0, h / 2, 0.04), s.c1, FOIL)
		label(puff, Enum.NormalId.Front, s.c1, s.c2, s.n, s.tc, s.sub)
		P(par, "BagSeal", Vector3.new(w + 0.02, 0.07, 0.04), lean * CFrame.new(0, h - 0.035, 0.04), s.c2, FOIL)
		P(par, "BagSeal", Vector3.new(w + 0.02, 0.07, 0.04), lean * CFrame.new(0, 0.035, 0.04), s.c2, FOIL)
	end
end

B.box = function(par, cf, s, det)
	local b = P(par, "Box", Vector3.new(s.w, s.h, s.d), cf * CFrame.new(0, s.h / 2, 0), s.c1)
	if det then label(b, Enum.NormalId.Front, s.c1, s.c2, s.n, s.tc, s.sub) end
end

B.cup = function(par, cf, s, det)
	Cyl(par, "CupFoot", 0.1, 0.28, cf * CFrame.new(0, 0.05, 0), s.c1)
	Cyl(par, "Cup", 0.24, 0.34, cf * CFrame.new(0, 0.22, 0), s.c1)
	if det then
		Cyl(par, "CupBand", 0.09, 0.352, cf * CFrame.new(0, 0.21, 0), s.c2)
		Cyl(par, "CupLid", 0.025, 0.36, cf * CFrame.new(0, 0.352, 0), C(218, 218, 222), FOIL)
		P(par, "CupTab", Vector3.new(0.1, 0.012, 0.07), cf * CFrame.new(0, 0.358, -0.2), C(218, 218, 222), FOIL)
	end
end

B.sake = function(par, cf, s, det)
	local g, t = s.c1, { Transparency = s.clear and 0.45 or 0.1 }
	Cyl(par, "SakeBody", 0.8, 0.3, cf * CFrame.new(0, 0.4, 0), g, Enum.Material.Glass, t)
	if not det then return end
	Cyl(par, "SakeShoulder", 0.14, 0.22, cf * CFrame.new(0, 0.87, 0), g, Enum.Material.Glass, t)
	Cyl(par, "SakeNeck", 0.3, 0.11, cf * CFrame.new(0, 1.09, 0), g, Enum.Material.Glass, t)
	Cyl(par, "SakeCap", 0.08, 0.125, cf * CFrame.new(0, 1.27, 0), s.cap or C(190, 160, 80), METAL)
	local lb = P(par, "SakeLabel", Vector3.new(0.2, 0.36, 0.012), cf * CFrame.new(0, 0.44, -0.151), C(242, 236, 222))
	sign(lb, Enum.NormalId.Front, C(242, 236, 222), s.n, s.c2, Enum.Font.Arimo)
end

B.jar = function(par, cf, s, det)
	Cyl(par, "JarFill", 0.3, 0.35, cf * CFrame.new(0, 0.17, 0), s.c1)
	Cyl(par, "Jar", 0.46, 0.42, cf * CFrame.new(0, 0.23, 0), C(230, 242, 242), Enum.Material.Glass, { Transparency = 0.6 })
	Cyl(par, "JarLid", 0.08, 0.38, cf * CFrame.new(0, 0.5, 0), s.c2)
	if det then
		local t = P(par, "JarTag", Vector3.new(0.2, 0.12, 0.012), cf * CFrame.new(0, 0.3, -0.212), C(250, 250, 245))
		sign(t, Enum.NormalId.Front, C(250, 250, 245), "¥" .. (s.p or 10), C(200, 30, 30))
	end
end

local function dims(s)
	local d = D[s.k] or {}
	return s.w or d.w, s.h or d.h, s.d or d.d
end

local function tag(par, cf, price, sale)
	local t = P(par, "PriceTag", Vector3.new(0.36, 0.15, 0.02), cf, sale and C(255, 214, 40) or C(250, 250, 250))
	sign(t, Enum.NormalId.Front, sale and C(255, 214, 40) or C(250, 250, 250), "¥" .. price, C(205, 20, 20), Enum.Font.GothamBold)
end

-- fill one shelf: F = centre of the shelf top surface, front -Z.
-- Products are merchandised in facings of the same item; only the front unit is detailed,
-- the stock behind it is a single block.
local function fillRow(par, F, width, depth, list, rng, tagAt)
	local x = -width / 2 + 0.05
	local i = rng:NextInteger(1, #list)
	local guard = 0
	while guard < 60 do
		guard += 1
		local s = list[i]
		local w, h, d = dims(s)
		local gap = 0.035
		local facings = (s.k == "bag" or (w > 0.6)) and rng:NextInteger(1, 2) or rng:NextInteger(2, 4)
		local room = math.floor((width / 2 - 0.03 - x) / (w + gap))
		if room < 1 then break end
		facings = math.min(facings, room)
		local gw = facings * (w + gap)
		for f = 1, facings do
			local cx = x + (f - 0.5) * (w + gap)
			local fz = -depth / 2 + 0.06 + d / 2
			B[s.k](par, F * CFrame.new(cx, 0, fz), s, true)
			local rest = depth - 0.1 - d
			local n = math.floor(rest / d)
			if n >= 1 and not s.single then
				P(par, "Stock", Vector3.new(w * 0.9, h * 0.88, n * d - 0.03), F * CFrame.new(cx, h * 0.44, fz + d / 2 + n * d / 2 + 0.02), s.c1)
			end
		end
		if tagAt then tag(par, F * tagAt * CFrame.new(x + gw / 2, 0, 0), s.p or 128, rng:NextNumber() < 0.15) end
		x += gw + 0.03
		i = i % #list + 1
	end
end

---------------------------------------------------------------- fixtures
-- Wall gondola. F = floor centre of the footprint, front -Z. tiers = list of {height, productList}.
local function gondola(par, F, W, Dp, H, tiers, wood, header, rng)
	local m = Instance.new("Model"); m.Name = "Gondola"; m.Parent = par
	local frameC = wood and C(128, 92, 60) or C(222, 222, 218)
	local mat = wood and WOOD or SP
	P(m, "Kick", Vector3.new(W - 0.16, 0.4, Dp - 0.12), F * CFrame.new(0, 0.2, -0.06), wood and C(84, 60, 42) or C(58, 60, 64), mat, { CanCollide = true })
	P(m, "BackPanel", Vector3.new(W, H, 0.08), F * CFrame.new(0, H / 2, Dp / 2 - 0.04), wood and C(110, 78, 52) or C(236, 236, 232), mat, { CanCollide = true })
	for _, sx in ipairs({ -1, 1 }) do
		P(m, "Upright", Vector3.new(0.08, H, Dp - 0.08), F * CFrame.new(sx * (W / 2 - 0.04), H / 2, -0.04), frameC, mat, { CanCollide = true })
	end
	if not wood then -- pegboard holes on the back panel above the top shelf
		for k = 1, 6 do
			P(m, "PegStrip", Vector3.new(W - 0.3, 0.025, 0.01), F * CFrame.new(0, H - 0.25 - k * 0.07, Dp / 2 - 0.105), C(200, 200, 196))
		end
	end
	local sw, sd = W - 0.16, Dp - 0.08
	for _, t in ipairs(tiers) do
		local y = t[1]
		if y > 0.45 then
			P(m, "ShelfBoard", Vector3.new(sw, 0.06, sd), F * CFrame.new(0, y - 0.03, -0.04), frameC, mat)
		end
		if not wood then
			P(m, "PriceRail", Vector3.new(sw, 0.15, 0.04), F * CFrame.new(0, y - 0.075, -Dp / 2 - 0.02), C(248, 248, 246))
		end
		if t[2] then
			local tagAt = CFrame.new(0, -0.075, -Dp / 2 - (wood and 0.01 or 0.05))
			fillRow(m, F * CFrame.new(0, y, -0.04), sw, sd, t[2], rng, tagAt)
		end
	end
	if header then
		local hb = P(m, "Header", Vector3.new(W, 0.42, 0.06), F * CFrame.new(0, H + 0.21, Dp / 2 - 0.11), header[2])
		sign(hb, Enum.NormalId.Front, header[2], header[1], header[3] or Color3.new(1, 1, 1))
	end
	return m
end

-- Glass-door drink fridge. F = floor centre, front -Z.
local function fridge(par, F, W, Dp, H, doors, lists, rng, headerText)
	local m = Instance.new("Model"); m.Name = "Fridge"; m.Parent = par
	local body = C(38, 40, 44)
	for _, sx in ipairs({ -1, 1 }) do
		P(m, "FSide", Vector3.new(0.1, H, Dp), F * CFrame.new(sx * (W / 2 - 0.05), H / 2, 0), body, METAL, { CanCollide = true })
	end
	P(m, "FTop", Vector3.new(W - 0.2, 0.7, Dp), F * CFrame.new(0, H - 0.35, 0), body, METAL)
	P(m, "FBase", Vector3.new(W - 0.2, 0.5, Dp), F * CFrame.new(0, 0.25, 0), body, METAL, { CanCollide = true })
	P(m, "FBack", Vector3.new(W - 0.2, H - 1.2, 0.08), F * CFrame.new(0, 0.5 + (H - 1.2) / 2, Dp / 2 - 0.04), C(236, 240, 242))
	local hb = P(m, "FHeader", Vector3.new(W - 0.3, 0.42, 0.05), F * CFrame.new(0, H - 0.33, -Dp / 2 - 0.025), C(20, 90, 170))
	sign(hb, Enum.NormalId.Front, C(20, 90, 170), headerText or "冷たいお飲み物", Color3.new(1, 1, 1))
	for i = 0, 4 do
		P(m, "FGrille", Vector3.new(W - 0.4, 0.035, 0.03), F * CFrame.new(0, 0.1 + i * 0.07, -Dp / 2 - 0.015), C(16, 16, 18), METAL)
	end
	local lp = P(m, "FLightBar", Vector3.new(W - 0.3, 0.05, 0.1), F * CFrame.new(0, H - 0.75, -Dp / 2 + 0.3), C(240, 248, 255), Enum.Material.Neon)
	local sl = Instance.new("SurfaceLight")
	sl.Face = Enum.NormalId.Bottom; sl.Brightness = 2.2; sl.Range = 7; sl.Angle = 120; sl.Color = C(225, 240, 255); sl.Parent = lp
	local innerW, shelfD = W - 0.24, Dp - 0.45
	local n = #lists
	local step = (H - 1.25) / n
	for t = 1, n do
		local y = 0.5 + (t - 1) * step
		if t > 1 then
			P(m, "FShelf", Vector3.new(innerW, 0.04, shelfD), F * CFrame.new(0, y - 0.02, 0.12), C(176, 186, 192), METAL)
		end
		P(m, "FPriceStrip", Vector3.new(innerW, 0.1, 0.02), F * CFrame.new(0, y - 0.05, 0.12 - shelfD / 2 - 0.01), C(250, 250, 248))
		fillRow(m, F * CFrame.new(0, y, 0.12), innerW - 0.3, shelfD, lists[t], rng, CFrame.new(0, -0.05, -shelfD / 2 - 0.035))
	end
	local dw = (W - 0.2) / doors
	local dh = H - 1.2
	for d = 1, doors do
		local cx = -W / 2 + 0.1 + dw * (d - 0.5)
		local df = F * CFrame.new(cx, 0.5, -Dp / 2 + 0.05)
		P(m, "DoorGlass", Vector3.new(dw - 0.14, dh - 0.14, 0.03), df * CFrame.new(0, dh / 2, 0), C(200, 220, 230), SP, { Transparency = 0.86, Reflectance = 0.12 })
		for _, sx in ipairs({ -1, 1 }) do
			P(m, "DoorStile", Vector3.new(0.07, dh, 0.08), df * CFrame.new(sx * (dw / 2 - 0.035), dh / 2, 0), C(60, 62, 66), METAL)
		end
		for _, sy in ipairs({ 0.035, dh - 0.035 }) do
			P(m, "DoorRail", Vector3.new(dw - 0.14, 0.07, 0.08), df * CFrame.new(0, sy, 0), C(60, 62, 66), METAL)
		end
		local hx = (d % 2 == 0) and -(dw / 2 - 0.2) or (dw / 2 - 0.2)
		P(m, "Handle", Vector3.new(0.05, 1.7, 0.05), df * CFrame.new(hx, dh / 2, -0.13), C(190, 192, 196), METAL)
		for _, hy in ipairs({ -0.8, 0.8 }) do
			P(m, "HandleFoot", Vector3.new(0.04, 0.04, 0.09), df * CFrame.new(hx, dh / 2 + hy, -0.08), C(190, 192, 196), METAL)
		end
	end
	return m
end

-- Cash register (front -Z faces the cashier).
local function register(par, F, old)
	local m = Instance.new("Model"); m.Name = "Register"; m.Parent = par
	local shell = old and C(170, 150, 120) or C(232, 232, 228)
	P(m, "RegBase", Vector3.new(0.9, 0.24, 0.7), F * CFrame.new(0, 0.12, 0), shell)
	P(m, "RegDrawer", Vector3.new(0.84, 0.13, 0.02), F * CFrame.new(0, 0.11, -0.36), shell:Lerp(Color3.new(), 0.15))
	P(m, "RegKeyLock", Vector3.new(0.05, 0.05, 0.02), F * CFrame.new(0.3, 0.11, -0.375), C(170, 170, 172), METAL)
	local kp = F * CFrame.new(-0.05, 0.27, -0.12) * CFrame.Angles(math.rad(-14), 0, 0)
	P(m, "RegKeypad", Vector3.new(0.56, 0.05, 0.32), kp, C(54, 56, 60))
	for r = 0, 3 do
		for c = 0, 4 do
			P(m, "Key", Vector3.new(0.085, 0.025, 0.055), kp * CFrame.new(-0.2 + c * 0.1, 0.035, -0.11 + r * 0.073), (c == 4 and r == 0) and C(210, 60, 60) or C(225, 225, 222))
		end
	end
	if old then
		P(m, "RegTop", Vector3.new(0.7, 0.18, 0.3), F * CFrame.new(0, 0.33, 0.18), shell)
		local w = P(m, "RegWindow", Vector3.new(0.4, 0.1, 0.02), F * CFrame.new(0, 0.36, 0.02), C(20, 30, 20))
		sign(w, Enum.NormalId.Front, C(20, 30, 20), "1,280", C(120, 255, 140), Enum.Font.Code)
		return m
	end
	P(m, "ScreenPost", Vector3.new(0.06, 0.3, 0.06), F * CFrame.new(0.2, 0.39, 0.2), C(50, 50, 54), METAL)
	local scr = P(m, "Screen", Vector3.new(0.5, 0.34, 0.04), F * CFrame.new(0.2, 0.62, 0.18) * CFrame.Angles(math.rad(12), 0, 0), C(24, 24, 28))
	local g = gui(scr, Enum.NormalId.Front, 120)
	local bg = Instance.new("Frame"); bg.Size = UDim2.fromScale(0.92, 0.86); bg.Position = UDim2.fromScale(0.04, 0.07)
	bg.BackgroundColor3 = C(235, 242, 250); bg.BorderSizePixel = 0; bg.Parent = g
	text(bg, "小計  ¥1,280", UDim2.fromScale(0.05, 0.08), UDim2.fromScale(0.9, 0.3), C(30, 40, 60), Enum.Font.GothamBold)
	for i = 0, 2 do
		local b = Instance.new("Frame"); b.Size = UDim2.fromScale(0.28, 0.25); b.Position = UDim2.fromScale(0.05 + i * 0.31, 0.6)
		b.BackgroundColor3 = ({ C(60, 140, 220), C(60, 180, 110), C(230, 120, 40) })[i + 1]; b.BorderSizePixel = 0; b.Parent = bg
	end
	-- customer display on a pole at the back, facing the customer (+Z)
	P(m, "PolePost", Vector3.new(0.05, 0.55, 0.05), F * CFrame.new(-0.3, 0.52, 0.3), C(50, 50, 54), METAL)
	local cd = P(m, "CustDisplay", Vector3.new(0.4, 0.13, 0.05), F * CFrame.new(-0.3, 0.84, 0.3), C(24, 24, 28))
	sign(cd, Enum.NormalId.Back, C(20, 30, 24), "¥1,280", C(120, 255, 160), Enum.Font.Code)
	-- receipt printer
	P(m, "Printer", Vector3.new(0.3, 0.2, 0.32), F * CFrame.new(0.62, 0.1, 0.05), C(40, 40, 44))
	P(m, "Receipt", Vector3.new(0.2, 0.16, 0.006), F * CFrame.new(0.62, 0.27, -0.06) * CFrame.Angles(math.rad(-20), 0, 0), C(250, 250, 248))
	return m
end

local function cardReader(par, F)
	P(par, "CardBase", Vector3.new(0.22, 0.05, 0.3), F * CFrame.new(0, 0.025, 0), C(40, 40, 44))
	local body = P(par, "CardBody", Vector3.new(0.18, 0.05, 0.28), F * CFrame.new(0, 0.07, 0.02) * CFrame.Angles(math.rad(-15), 0, 0), C(32, 32, 36))
	local s = P(par, "CardScreen", Vector3.new(0.13, 0.01, 0.09), body.CFrame * CFrame.new(0, 0.028, 0.06), C(20, 40, 60))
	sign(s, Enum.NormalId.Top, C(30, 120, 200), "IC", Color3.new(1, 1, 1))
	for r = 0, 2 do
		for c = 0, 2 do
			P(par, "PinKey", Vector3.new(0.035, 0.01, 0.025), body.CFrame * CFrame.new(-0.045 + c * 0.045, 0.028, -0.03 - r * 0.035), C(200, 200, 204))
		end
	end
end

local function hotcase(par, F, rng)
	local m = Instance.new("Model"); m.Name = "HotCase"; m.Parent = par
	P(m, "HCBase", Vector3.new(1.0, 0.14, 0.7), F * CFrame.new(0, 0.07, 0), C(30, 30, 32), METAL)
	P(m, "HCTop", Vector3.new(1.04, 0.05, 0.74), F * CFrame.new(0, 0.865, 0), C(30, 30, 32), METAL)
	local gl = { Transparency = 0.78, Reflectance = 0.12 }
	P(m, "HCGlass", Vector3.new(0.92, 0.68, 0.02), F * CFrame.new(0, 0.5, -0.33), C(230, 235, 240), SP, gl)
	P(m, "HCGlass", Vector3.new(0.92, 0.68, 0.02), F * CFrame.new(0, 0.5, 0.33), C(230, 235, 240), SP, gl)
	for _, sx in ipairs({ -1, 1 }) do
		P(m, "HCGlass", Vector3.new(0.02, 0.68, 0.62), F * CFrame.new(sx * 0.47, 0.5, 0), C(230, 235, 240), SP, gl)
		for _, sz in ipairs({ -1, 1 }) do
			P(m, "HCPost", Vector3.new(0.05, 0.72, 0.05), F * CFrame.new(sx * 0.495, 0.5, sz * 0.355), C(30, 30, 32), METAL)
		end
	end
	P(m, "HCShelf", Vector3.new(0.88, 0.02, 0.56), F * CFrame.new(0, 0.46, 0), C(150, 150, 150), METAL)
	local hd = P(m, "HCHeader", Vector3.new(0.92, 0.14, 0.02), F * CFrame.new(0, 0.77, -0.375), C(200, 40, 30))
	sign(hd, Enum.NormalId.Front, C(200, 40, 30), "あげたて", C(255, 240, 200))
	for lvl, y in ipairs({ 0.15, 0.47 }) do
		for k = 0, 2 do
			local cf = F * CFrame.new(-0.28 + k * 0.28, y, -0.05)
			if (k + lvl) % 2 == 0 then
				P(m, "Sleeve", Vector3.new(0.2, 0.14, 0.13), cf * CFrame.new(0, 0.07, 0), C(250, 246, 236))
				P(m, "SleeveBand", Vector3.new(0.23, 0.04, 0.16), cf * CFrame.new(0, 0.1, 0), C(200, 40, 30))
				for b = 0, 2 do
					Ball(m, "Karaage", 0.09 + rng:NextNumber() * 0.02, cf * CFrame.new(-0.05 + b * 0.05, 0.16, rng:NextNumber(-0.02, 0.02)), C(170, 100, 40), Enum.Material.Sand)
				end
			else
				for b = 0, 1 do
					P(m, "Croquette", Vector3.new(0.2, 0.07, 0.13), cf * CFrame.new(0, 0.035 + b * 0.07, 0) * CFrame.Angles(0, rng:NextNumber(-0.2, 0.2), 0), C(196, 140, 60), Enum.Material.Sand)
				end
			end
		end
	end
	local l = Instance.new("PointLight"); l.Color = C(255, 180, 110); l.Brightness = 0.7; l.Range = 2.5; l.Parent = hd
	return m
end

local function counter(par, F, W, Dp, H, kind, rng)
	local m = Instance.new("Model"); m.Name = "ShopCounter"; m.Parent = par
	local wood = (kind == "sakaya" or kind == "dagashi")
	local bodyC = wood and C(112, 78, 50) or C(236, 234, 228)
	P(m, "CBody", Vector3.new(W, H - 0.08, Dp - 0.1), F * CFrame.new(0, (H - 0.08) / 2, 0.05), bodyC, wood and WOOD or SP, { CanCollide = true })
	P(m, "CTop", Vector3.new(W + 0.1, 0.08, Dp + 0.06), F * CFrame.new(0, H - 0.04, 0), wood and C(70, 46, 30) or C(78, 70, 62), WOOD)
	P(m, "CKick", Vector3.new(W - 0.1, 0.3, 0.04), F * CFrame.new(0, 0.15, -Dp / 2 + 0.08), C(40, 40, 44))
	local pnl = P(m, "CPanel", Vector3.new(W - 0.5, 1.2, 0.02), F * CFrame.new(0, H * 0.55, -Dp / 2 + 0.09), C(250, 210, 40))
	sign(pnl, Enum.NormalId.Front, kind == "drug" and C(40, 140, 90) or C(220, 40, 40), kind == "sakaya" and "地酒あります" or (kind == "drug" and "ポイント2倍" or "レジ袋 有料"), Color3.new(1, 1, 1))
	local topY = H
	local Fcash = F * CFrame.new(-W / 2 + 0.55, topY, 0.12) * CFrame.Angles(0, math.pi, 0)
	register(m, Fcash, kind == "dagashi")
	P(m, "CoinTray", Vector3.new(0.42, 0.025, 0.26), F * CFrame.new(-W / 2 + 0.55, topY + 0.012, -Dp / 2 + 0.17), C(40, 120, 70), Enum.Material.Rubber)
	if kind ~= "dagashi" then cardReader(m, F * CFrame.new(-W / 2 + 1.25, topY, -Dp / 2 + 0.22)) end
	if kind == "konbini" then
		hotcase(m, F * CFrame.new(W / 2 - 0.58, topY, 0.05), rng)
		-- small gum and candy step rack on the customer edge
		P(m, "GumRack", Vector3.new(0.5, 0.12, 0.26), F * CFrame.new(-W / 2 + 1.62, topY + 0.06, -Dp / 2 + 0.17), C(200, 200, 200))
		P(m, "GumRack", Vector3.new(0.5, 0.12, 0.13), F * CFrame.new(-W / 2 + 1.62, topY + 0.18, -Dp / 2 + 0.235), C(200, 200, 200))
		local cols = { C(60, 180, 120), C(230, 60, 80), C(60, 120, 220), C(250, 200, 40) }
		for k = 0, 3 do
			P(m, "Gum", Vector3.new(0.1, 0.16, 0.03), F * CFrame.new(-W / 2 + 1.44 + k * 0.12, topY + 0.2, -Dp / 2 + 0.09), cols[k + 1])
			P(m, "Gum", Vector3.new(0.1, 0.16, 0.03), F * CFrame.new(-W / 2 + 1.44 + k * 0.12, topY + 0.32, -Dp / 2 + 0.2), cols[4 - k])
		end
	else
		-- a few goods on display on the counter
		local list = kind == "sakaya" and K.LISTS.sake or (kind == "drug" and K.LISTS.drugSmall or K.LISTS.jars)
		fillRow(m, F * CFrame.new(W / 2 - 0.65, topY, 0.05), 1.1, 0.5, list, rng, nil)
	end
	return m
end

-- wall of small packs behind the counter (cigarette-style rack, or toy packs)
local function packWall(par, F, W, y0, H, colors, rng, header)
	local m = Instance.new("Model"); m.Name = "PackWall"; m.Parent = par
	P(m, "PWPanel", Vector3.new(W, H, 0.08), F * CFrame.new(0, y0 + H / 2, 0.11), C(28, 28, 32))
	local rows = math.floor((H - 0.5) / 0.38)
	for r = 0, rows - 1 do
		local y = y0 + 0.15 + r * 0.38
		P(m, "PWLedge", Vector3.new(W - 0.1, 0.03, 0.2), F * CFrame.new(0, y - 0.015, 0), C(200, 200, 204), METAL)
		local strip = P(m, "PWStrip", Vector3.new(W - 0.1, 0.06, 0.02), F * CFrame.new(0, y - 0.05, -0.11), C(250, 250, 250))
		local x = -W / 2 + 0.12
		while x < W / 2 - 0.12 do
			local c = colors[rng:NextInteger(1, #colors)]
			P(m, "Pack", Vector3.new(0.15, 0.22, 0.06), F * CFrame.new(x, y + 0.11, -0.05), c)
			P(m, "PackTop", Vector3.new(0.17, 0.05, 0.09), F * CFrame.new(x, y + 0.195, -0.05), C(245, 245, 240))
			x += 0.19
		end
		if strip then sign(strip, Enum.NormalId.Front, C(250, 250, 250), "580  600  580  620  600  580", C(30, 30, 30), Enum.Font.Code) end
	end
	if header then
		local h = P(m, "PWHeader", Vector3.new(W, 0.3, 0.05), F * CFrame.new(0, y0 + H + 0.15, 0.05), C(30, 30, 34))
		sign(h, Enum.NormalId.Front, C(30, 30, 34), header, C(250, 250, 250))
	end
	return m
end

local function basketStack(par, F)
	local m = Instance.new("Model"); m.Name = "Baskets"; m.Parent = par
	local red = C(196, 36, 40)
	for k = 0, 3 do
		local s = 0.06 * k
		local w, d, h = 0.86 + s, 0.58 + s, 0.44
		local y = k * 0.08
		P(m, "BasketFloor", Vector3.new(w - 0.1, 0.04, d - 0.1), F * CFrame.new(0, y + 0.02, 0), red)
		for _, sx in ipairs({ -1, 1 }) do
			P(m, "BasketSide", Vector3.new(0.03, h, d), F * CFrame.new(sx * w / 2, y + h / 2, 0) * CFrame.Angles(0, 0, sx * math.rad(-5)), red)
			P(m, "BasketEnd", Vector3.new(w, h, 0.03), F * CFrame.new(0, y + h / 2, sx * d / 2) * CFrame.Angles(sx * math.rad(5), 0, 0), red)
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		P(m, "BasketHandle", Vector3.new(0.04, 0.04, 0.5), F * CFrame.new(sx * 0.3, 0.72, 0), C(30, 30, 30))
	end
	return m
end

local function dumpBin(par, F, list, rng)
	local m = Instance.new("Model"); m.Name = "DumpBin"; m.Parent = par
	local box = P(m, "Bin", Vector3.new(0.9, 1.1, 0.9), F * CFrame.new(0, 0.55, 0), C(250, 210, 50), SP, { CanCollide = true })
	sign(box, Enum.NormalId.Front, C(220, 30, 30), "特売 ¥98", Color3.new(1, 1, 1))
	sign(box, Enum.NormalId.Right, C(220, 30, 30), "特売", Color3.new(1, 1, 1))
	for k = 1, 7 do
		local s = list[rng:NextInteger(1, #list)]
		local cf = F * CFrame.new(rng:NextNumber(-0.25, 0.25), 1.05, rng:NextNumber(-0.25, 0.25)) * CFrame.Angles(math.rad(rng:NextNumber(-70, -40)), rng:NextNumber(0, 6.28), 0)
		B[s.k](m, cf, s, k <= 3)
	end
	local pole = P(m, "PopPole", Vector3.new(0.04, 0.9, 0.04), F * CFrame.new(0.38, 1.5, 0.38), C(40, 40, 40), METAL)
	local card = P(m, "PopCard", Vector3.new(0.7, 0.45, 0.02), F * CFrame.new(0.38, 2.15, 0.38), C(250, 250, 250))
	sign(card, Enum.NormalId.Front, C(250, 250, 250), "新発売!", C(220, 30, 30))
	return m
end

local function ceilingLights(par, O, W, zF, zB, ceilY)
	local m = Instance.new("Model"); m.Name = "ShopLights"; m.Parent = par
	for _, z in ipairs({ zF + (zB - zF) * 0.3, zF + (zB - zF) * 0.78 }) do
		P(m, "FixtureHousing", Vector3.new(math.min(3, W - 1), 0.12, 0.5), O * CFrame.new(0, ceilY - 0.06, z), C(240, 240, 236), METAL)
		local d = P(m, "FixtureDiffuser", Vector3.new(math.min(3, W - 1) - 0.1, 0.03, 0.4), O * CFrame.new(0, ceilY - 0.135, z), C(236, 244, 255), Enum.Material.Neon)
		local l = Instance.new("SurfaceLight")
		l.Face = Enum.NormalId.Bottom; l.Brightness = 1.3; l.Range = 12; l.Angle = 120; l.Color = C(235, 242, 255); l.Parent = d
	end
	return m
end

---------------------------------------------------------------- product lists
K.LISTS = {
	bags = {
		{ k = "bag", n = "うすしお", c1 = C(250, 214, 60), c2 = C(210, 40, 40), tc = C(170, 20, 20), sub = "POTATO", p = 158 },
		{ k = "bag", n = "のり塩", c1 = C(50, 130, 64), c2 = C(250, 240, 220), sub = "POTATO", p = 158 },
		{ k = "bag", n = "コンソメ", c1 = C(196, 36, 36), c2 = C(250, 196, 60), sub = "PUNCH", p = 158 },
		{ k = "bag", n = "えびせん", c1 = C(246, 240, 230), c2 = C(230, 110, 60), tc = C(220, 80, 40), sub = "SHRIMP", p = 138 },
		{ k = "bag", n = "チーズ", c1 = C(250, 160, 40), c2 = C(120, 60, 20), sub = "CHEESE", p = 178 },
		{ k = "bag", n = "ポップ", c1 = C(56, 104, 196), c2 = C(250, 236, 90), sub = "CORN", p = 148 },
	},
	cups = {
		{ k = "cup", c1 = C(246, 246, 240), c2 = C(200, 30, 30), p = 214 },
		{ k = "cup", c1 = C(250, 240, 220), c2 = C(236, 136, 30), p = 214 },
		{ k = "cup", c1 = C(240, 245, 250), c2 = C(40, 90, 180), p = 214 },
		{ k = "cup", c1 = C(250, 240, 210), c2 = C(220, 176, 30), p = 236 },
	},
	sweets = {
		{ k = "box", n = "クッキー", w = 0.5, h = 0.62, d = 0.16, c1 = C(150, 90, 50), c2 = C(250, 230, 190), p = 298 },
		{ k = "box", n = "チョコ", w = 0.36, h = 0.5, d = 0.12, c1 = C(90, 40, 30), c2 = C(220, 30, 40), p = 118 },
		{ k = "box", n = "ビスケット", w = 0.5, h = 0.4, d = 0.16, c1 = C(240, 220, 160), c2 = C(40, 90, 160), tc = C(40, 60, 140), p = 198 },
		{ k = "box", n = "せんべい", w = 0.55, h = 0.45, d = 0.18, c1 = C(250, 245, 235), c2 = C(150, 40, 30), tc = C(120, 30, 20), p = 348 },
	},
	pet = {
		{ k = "pet", c1 = C(40, 120, 60), c2 = C(230, 220, 180), liq = C(200, 210, 120), cap = C(40, 120, 60), p = 150 },
		{ k = "pet", c1 = C(140, 90, 40), c2 = C(250, 240, 210), liq = C(170, 110, 50), cap = C(200, 170, 90), p = 150 },
		{ k = "pet", c1 = C(60, 140, 220), c2 = C(255, 255, 255), liq = C(225, 238, 245), cap = C(60, 140, 220), p = 110 },
		{ k = "pet", c1 = C(200, 30, 30), c2 = C(255, 255, 255), liq = C(40, 20, 15), cap = C(200, 30, 30), p = 170 },
		{ k = "pet", c1 = C(240, 210, 40), c2 = C(60, 140, 60), liq = C(240, 240, 200), cap = C(240, 210, 40), p = 160 },
		{ k = "pet", c1 = C(40, 80, 170), c2 = C(250, 250, 250), liq = C(220, 230, 245), cap = C(40, 80, 170), p = 160 },
	},
	cans = {
		{ k = "can", c1 = C(70, 45, 30), c2 = C(220, 190, 140), p = 130 },
		{ k = "can", c1 = C(20, 30, 60), c2 = C(200, 160, 60), p = 130 },
		{ k = "can", c1 = C(230, 235, 240), c2 = C(40, 110, 200), p = 140 },
		{ k = "can", c1 = C(120, 60, 40), c2 = C(240, 220, 200), p = 130 },
		{ k = "can", c1 = C(30, 30, 30), c2 = C(140, 220, 40), p = 210 },
		{ k = "can", c1 = C(200, 200, 205), c2 = C(200, 40, 40), p = 228 },
	},
	sake = {
		{ k = "sake", n = "純\n米", c1 = C(36, 60, 40), c2 = C(20, 20, 20), p = 2480, single = true },
		{ k = "sake", n = "吟\n醸", c1 = C(70, 40, 20), c2 = C(150, 20, 20), p = 3280, single = true },
		{ k = "sake", n = "本\n醸\n造", c1 = C(30, 50, 70), c2 = C(20, 20, 40), p = 1980, single = true },
		{ k = "sake", n = "焼\n酎", c1 = C(220, 228, 228), c2 = C(40, 40, 40), clear = true, p = 1680, single = true },
	},
	gifts = {
		{ k = "box", n = "贈答", w = 0.9, h = 0.5, d = 0.5, c1 = C(140, 30, 30), c2 = C(220, 190, 120), p = 3000 },
		{ k = "box", n = "地酒", w = 0.4, h = 1.0, d = 0.4, c1 = C(232, 226, 210), c2 = C(40, 40, 40), tc = C(30, 30, 30), p = 1980 },
		{ k = "box", n = "梅酒", w = 0.4, h = 0.9, d = 0.4, c1 = C(150, 30, 60), c2 = C(240, 200, 120), p = 1580 },
	},
	jars = {
		{ k = "jar", c1 = C(240, 120, 150), c2 = C(220, 40, 40), p = 10 },
		{ k = "jar", c1 = C(250, 220, 80), c2 = C(40, 120, 200), p = 20 },
		{ k = "jar", c1 = C(140, 200, 240), c2 = C(250, 240, 230), p = 10 },
		{ k = "jar", c1 = C(140, 90, 60), c2 = C(220, 60, 40), p = 30 },
	},
	packs = {
		{ k = "box", n = "ガム", w = 0.24, h = 0.34, d = 0.06, c1 = C(60, 180, 120), c2 = C(255, 255, 255), p = 30 },
		{ k = "box", n = "ラムネ", w = 0.24, h = 0.34, d = 0.06, c1 = C(120, 200, 240), c2 = C(250, 80, 120), p = 20 },
		{ k = "box", n = "あめ", w = 0.24, h = 0.34, d = 0.06, c1 = C(250, 120, 60), c2 = C(250, 240, 100), p = 10 },
		{ k = "box", n = "きなこ", w = 0.24, h = 0.34, d = 0.06, c1 = C(220, 180, 100), c2 = C(120, 60, 30), p = 10 },
		{ k = "box", n = "スナック", w = 0.3, h = 0.4, d = 0.08, c1 = C(220, 40, 40), c2 = C(250, 210, 50), p = 40 },
	},
	drug = {
		{ k = "box", n = "かぜ薬", w = 0.4, h = 0.5, d = 0.14, c1 = C(250, 250, 250), c2 = C(30, 110, 200), tc = C(20, 80, 170), p = 1280 },
		{ k = "box", n = "胃腸薬", w = 0.4, h = 0.5, d = 0.14, c1 = C(250, 250, 245), c2 = C(30, 150, 90), tc = C(20, 120, 70), p = 980 },
		{ k = "box", n = "ティッシュ", w = 0.8, h = 0.35, d = 0.42, c1 = C(230, 240, 250), c2 = C(240, 150, 170), tc = C(80, 80, 120), p = 298 },
		{ k = "box", n = "ビタミン", w = 0.3, h = 0.45, d = 0.2, c1 = C(250, 180, 40), c2 = C(255, 255, 255), p = 880 },
		{ k = "pet", c1 = C(250, 250, 250), c2 = C(180, 140, 220), liq = C(250, 250, 250), cap = C(180, 140, 220), p = 598 },
	},
	drugSmall = {
		{ k = "box", n = "目薬", w = 0.25, h = 0.35, d = 0.08, c1 = C(240, 60, 90), c2 = C(255, 255, 255), p = 698 },
		{ k = "box", n = "マスク", w = 0.4, h = 0.3, d = 0.14, c1 = C(240, 248, 255), c2 = C(60, 140, 220), tc = C(40, 100, 180), p = 398 },
	},
}
local Lz = K.LISTS

---------------------------------------------------------------- layout
K.KINDS = { "konbini", "sakaya", "dagashi", "drug" }

function K.stock(model, kind, seed)
	if model:GetAttribute("DetailShop") then return 0 end
	local floor = model:FindFirstChild("ShopFloor", true)
	local back = model:FindFirstChild("ShopBack", true)
	local door = model:FindFirstChild("DoorGlass", true)
	local ceil = model:FindFirstChild("ShopCeil", true)
	if not (floor and back and door and ceil) then return 0 end
	model:SetAttribute("DetailShop", kind)
	local rng = Random.new(seed or 1)
	local O0 = model.WorldPivot
	-- park the placeholder pieces
	local park = game.ServerStorage:FindFirstChild("_ParkedShopPieces")
	if not park then park = Instance.new("Folder"); park.Name = "_ParkedShopPieces"; park.Parent = game.ServerStorage end
	local pf = Instance.new("Folder"); pf.Name = model.Name .. "_" .. math.floor(O0.X) .. "_" .. math.floor(O0.Z); pf.Parent = park
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and (p.Name == "Shelf" or p.Name == "Goods" or p.Name == "Counter") then
			p:SetAttribute("ParkedFrom", p.Parent:GetFullName()); p.Parent = pf
		end
	end
	local fl = O0:ToObjectSpace(floor.CFrame)
	local O = O0 * CFrame.new(fl.X, 0, 0) -- centre across the shop width
	local W = floor.Size.X
	local fy = fl.Y + floor.Size.Y / 2
	local zF = O0:ToObjectSpace(door.CFrame).Z + 0.2
	local bk = O0:ToObjectSpace(back.CFrame)
	local zB = bk.Z - back.Size.Z / 2
	local cY = O0:ToObjectSpace(ceil.CFrame).Y - ceil.Size.Y / 2
	local xL, xR = -W / 2, W / 2
	local root = Instance.new("Model"); root.Name = "ShopInterior"
	local function at(x, z, yaw) return O * CFrame.new(x, fy, z) * CFrame.Angles(0, yaw or 0, 0) end
	local FACE_POSX, FACE_NEGX = -math.pi / 2, math.pi / 2

	-- back wall gondola
	local tiers
	if kind == "konbini" then
		tiers = { { 0.45, Lz.cups }, { 1.55, Lz.bags }, { 2.65, Lz.bags }, { 3.75, Lz.sweets }, { 4.85, Lz.cups } }
	elseif kind == "sakaya" then
		tiers = { { 0.45, Lz.sake }, { 2.0, Lz.sake }, { 3.55, Lz.gifts }, { 4.85, Lz.sake } }
	elseif kind == "dagashi" then
		tiers = { { 0.45, Lz.jars }, { 1.4, Lz.packs }, { 2.3, Lz.jars }, { 3.2, Lz.packs }, { 4.1, Lz.packs } }
	else
		tiers = { { 0.45, Lz.drug }, { 1.5, Lz.drug }, { 2.55, Lz.drugSmall }, { 3.6, Lz.drug }, { 4.65, Lz.drugSmall } }
	end
	local wood = (kind == "sakaya" or kind == "dagashi")
	local headers = {
		konbini = { "お菓子・カップめん", C(30, 110, 60) }, sakaya = { "地酒・焼酎", C(60, 36, 24), C(240, 220, 170) },
		dagashi = { "だがし", C(200, 50, 40) }, drug = { "医薬品・日用品", C(30, 120, 200) },
	}
	gondola(root, at(0, zB - 0.56), W - 0.12, 1.1, 6.0, tiers, wood, headers[kind], rng)

	-- left wall drink fridge, facing +X
	local fz0, fz1 = zF + 1.5, zB - 1.2
	local fW = math.min(4.2, fz1 - fz0)
	local doors = kind == "konbini" and 3 or 2
	if kind == "dagashi" or kind == "drug" then fW = math.min(fW, 2.8) end
	local fLists = kind == "konbini" and { Lz.pet, Lz.pet, Lz.pet, Lz.cans }
		or (kind == "sakaya" and { Lz.cans, Lz.cans, Lz.pet, Lz.cans })
		or (kind == "dagashi" and { Lz.pet, Lz.cans, Lz.pet, Lz.cans })
		or { Lz.cans, Lz.pet, Lz.cans, Lz.pet }
	fridge(root, at(xL + 0.78, fz0 + fW / 2, FACE_POSX), fW, 1.5, 6.3, doors, fLists, rng, kind == "sakaya" and "冷えたお酒" or nil)

	-- counter on the right, facing -X; pack wall behind it
	local cz0 = zF + 1.2
	local cW = math.min(3.0, zB - 1.3 - cz0)
	local cx = xR - 0.45 - 1.35 - 0.5
	counter(root, at(cx, cz0 + cW / 2, FACE_NEGX), cW, 1.0, 3.0, kind, rng)
	local pwW = zB - 1.25 - cz0
	local pw = at(xR - 0.25, cz0 + pwW / 2, FACE_NEGX)
	P(root, "BackCabinet", Vector3.new(pwW, 3.0, 0.45), pw * CFrame.new(0, 1.5, 0.0), kind == "drug" and C(236, 236, 232) or C(96, 70, 48), kind == "drug" and SP or WOOD, { CanCollide = true })
	if kind == "konbini" then
		packWall(root, pw, pwW, 3.4, 3.4, { C(30, 60, 140), C(250, 250, 250), C(200, 30, 30), C(40, 40, 40), C(220, 180, 60), C(60, 140, 90) }, rng, "たばこ")
	elseif kind == "dagashi" then
		packWall(root, pw, pwW, 3.4, 3.0, { C(250, 120, 60), C(120, 200, 240), C(250, 80, 120), C(250, 220, 80), C(120, 220, 120) }, rng, "おもちゃ・くじ")
	else
		local list = kind == "sakaya" and Lz.sake or Lz.drug
		gondola(root, pw * CFrame.new(0, 3.0, 0), pwW, 0.45, 2.8, { { 0.05, nil }, { 1.35, list } }, kind == "sakaya", nil, rng)
	end

	-- front corners: display bin (left) and basket stack (right)
	dumpBin(root, at(xL + 0.6, zF + 0.6), kind == "sakaya" and Lz.cans or (kind == "dagashi" and Lz.packs or Lz.bags), rng)
	if kind ~= "sakaya" then basketStack(root, at(xR - 0.62, zF + 0.55)) end

	-- ceiling, mirror, hanging POP, entrance mat
	ceilingLights(root, O * CFrame.new(0, 0, 0), W, zF, zB, cY)
	local mir = Ball(root, "SecurityMirror", 0.9, O * CFrame.new(xR - 0.55, cY - 0.6, zB - 1.4), C(210, 214, 218), METAL)
	mir.Reflectance = 0.55
	P(root, "MirrorArm", Vector3.new(0.05, 0.05, 0.5), O * CFrame.new(xR - 0.35, cY - 0.4, zB - 1.4) * CFrame.Angles(0, math.pi / 2, 0), C(40, 40, 40), METAL)
	for k, txt in ipairs({ "新商品", "おすすめ" }) do
		local x = -0.8 + (k - 1) * 1.4
		local z = zF + 2.0 + k * 0.4
		P(root, "PopString", Vector3.new(0.02, 0.6, 0.02), O * CFrame.new(x, cY - 0.3, z), C(30, 30, 30))
		local card = P(root, "HangingPop", Vector3.new(0.9, 0.5, 0.02), O * CFrame.new(x, cY - 0.85, z), C(250, 250, 250))
		sign(card, Enum.NormalId.Front, k == 1 and C(220, 40, 40) or C(250, 210, 40), txt, k == 1 and Color3.new(1, 1, 1) or C(120, 30, 20))
		sign(card, Enum.NormalId.Back, k == 1 and C(220, 40, 40) or C(250, 210, 40), txt, k == 1 and Color3.new(1, 1, 1) or C(120, 30, 20))
	end
	local mat = P(root, "EntryMat", Vector3.new(2.4, 0.03, 0.9), O * CFrame.new(0, fy + 0.015, zF + 0.6), C(50, 52, 56), Enum.Material.Fabric)
	sign(mat, Enum.NormalId.Top, C(50, 52, 56), "いらっしゃいませ", C(200, 200, 200))

	root.Parent = model
	local n = 0
	for _, p in ipairs(root:GetDescendants()) do if p:IsA("BasePart") then n += 1 end end
	return n
end

return K
