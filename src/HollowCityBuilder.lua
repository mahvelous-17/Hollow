-- HollowCityBuilder: procedural helpers for the Yogiridai prototype district.
-- Original city inspired by real Tokyo street patterns. No real brands or anime locations.
local B = {}
local R = Random.new(1337)
B.R = R

local SP = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon
local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
B.rgb = rgb

-- Layout ------------------------------------------------------------------
-- Roads running along Z, given as {x, width}
B.XROADS = { { -444, 28 }, { -220, 28 }, { 0, 56 }, { 220, 28 }, { 444, 28 } }
-- Roads running along X, given as {z, width}. z = -220 carries the rail viaduct.
B.ZROADS = { { -444, 28 }, { -220, 44 }, { 0, 40 }, { 220, 28 }, { 444, 28 } }
B.XBLOCKS = { { -430, -234 }, { -206, -28 }, { 28, 206 }, { 234, 430 } }
B.ZBLOCKS = { { -430, -242 }, { -198, -20 }, { 20, 206 }, { 234, 430 } }
B.SIDEWALK_TOP = 0.8
B.ROAD_TOP = 0.2
function B.sw(width)
	if width >= 56 then return 14 elseif width >= 40 then return 12 else return 8 end
end

-- Palettes ----------------------------------------------------------------
B.FACADE = {
	rgb(198, 192, 180), rgb(172, 170, 164), rgb(128, 126, 122), rgb(214, 210, 200), rgb(150, 128, 108),
	rgb(98, 101, 108), rgb(184, 166, 146), rgb(78, 80, 86), rgb(160, 164, 170), rgb(205, 198, 186),
}
B.HOUSE = { rgb(214, 208, 196), rgb(196, 190, 178), rgb(176, 170, 160), rgb(222, 218, 210), rgb(160, 150, 138), rgb(190, 184, 176), rgb(140, 138, 134) }
B.ROOF = { rgb(58, 62, 70), rgb(70, 66, 62), rgb(48, 56, 66), rgb(92, 80, 70), rgb(80, 84, 90) }
B.SIGN = {
	rgb(255, 64, 80), rgb(255, 70, 190), rgb(70, 220, 255), rgb(255, 214, 70),
	rgb(90, 255, 160), rgb(240, 240, 255), rgb(255, 150, 60), rgb(170, 100, 255),
}
B.WARM = { rgb(108, 88, 60), rgb(121, 99, 69), rgb(92, 78, 60), rgb(127, 108, 79) }
B.COOL = { rgb(85, 95, 108), rgb(98, 107, 115), rgb(75, 86, 101) }
B.GLASS = rgb(28, 32, 40)
B.WORDS = {
	"居酒屋", "焼鳥", "ラーメン", "カラオケ", "麻雀", "喫茶", "スナック", "薬局", "質", "ホテル",
	"歯科", "不動産", "中華", "寿司", "酒場", "古着", "餃子", "牛丼", "占い", "整体", "美容室",
	"ゲーム", "24H", "BAR", "CAFE", "クリニック", "喫茶 ほろう", "夜霧", "黒鐘", "うどん", "そば",
	"銭湯", "質屋", "焼肉", "ビリヤード", "漫画喫茶", "定食", "立ち飲み", "古本", "鍵",
}

function B.pick(t, rng) rng = rng or R; return t[rng:NextInteger(1, #t)] end

-- Instances -----------------------------------------------------------------
function B.root()
	local r = workspace:FindFirstChild("HollowCity")
	if not r then r = Instance.new("Folder"); r.Name = "HollowCity"; r.Parent = workspace end
	return r
end

function B.folder(name, parent)
	parent = parent or B.root()
	local f = parent:FindFirstChild(name)
	if not f then f = Instance.new("Folder"); f.Name = name; f.Parent = parent end
	return f
end

function B.part(parent, size, cf, color, mat, opt)
	local p
	if opt and opt.wedge then p = Instance.new("WedgePart") else p = Instance.new("Part") end
	p.Anchored = true
	if opt and opt.shape then p.Shape = opt.shape end
	p.Size = size
	p.CFrame = (typeof(cf) == "CFrame") and cf or CFrame.new(cf)
	p.Color = color
	p.Material = mat or SP
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if opt then
		if opt.deco then p.CanCollide = false; p.CanTouch = false; p.CanQuery = false; p.CastShadow = false end
		if opt.noshadow then p.CastShadow = false end
		if opt.t then p.Transparency = opt.t end
		if opt.refl then p.Reflectance = opt.refl end
		if opt.name then p.Name = opt.name end
	end
	p.Parent = parent
	return p
end
local P = B.part

local function vert(s)
	local t = {}
	for _, c in utf8.codes(s) do table.insert(t, utf8.char(c)) end
	return table.concat(t, "\n")
end
B.vert = vert

local function fgFor(c)
	local l = c.R * 0.3 + c.G * 0.59 + c.B * 0.11
	return (l > 0.6) and rgb(20, 18, 24) or rgb(255, 255, 255)
end
B.fgFor = fgFor

function B.text(part, face, text, bg, fg, pps)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.LightInfluence = 0
	sg.Brightness = 1.15
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = pps or 12
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BorderSizePixel = 0
	if bg then l.BackgroundColor3 = bg; l.BackgroundTransparency = 0 else l.BackgroundTransparency = 1 end
	l.Text = text
	l.TextColor3 = fg
	l.TextScaled = true
	l.Font = Enum.Font.GothamBlack
	l.Parent = sg
	sg.Parent = part
	return sg
end

-- Buildings -----------------------------------------------------------------
-- o: x, z (center), w (frontage), d (depth), floors, facing (unit Vector3 toward street)
-- flags: signs, vsign (chance), floorSigns (chance), billboard (chance), balconies, exposed, tower, litChance
function B.building(parent, o)
	local rng = o.rng or R
	local gf, fh = o.gf or 14, o.fh or 11
	local floors = math.max(1, o.floors)
	local h = gf + (floors - 1) * fh + 1.5
	local w, d = o.w, o.d
	local pos = Vector3.new(o.x, o.y or B.SIDEWALK_TOP, o.z)
	local base = CFrame.lookAt(pos, pos + o.facing)
	local m = Instance.new("Model"); m.Name = o.name or "Building"
	local col = o.color or B.pick(B.FACADE, rng)
	local mat = o.mat or ((rng:NextNumber() < 0.55) and Enum.Material.Concrete or SP)
	local body = P(m, Vector3.new(w, h, d), base * CFrame.new(0, h / 2, 0), col, mat, { refl = o.refl })
	body.Name = "Body"
	local fz = -d / 2
	local dark = col:Lerp(Color3.new(0, 0, 0), 0.35)

	-- ground floor: lit shopfront or shutter
	if o.shop ~= false then
		if rng:NextNumber() < (o.shopChance or 0.7) then
			P(m, Vector3.new(w - 2, gf - 4, 0.4), base * CFrame.new(0, (gf - 4) / 2 + 0.4, fz - 0.05), B.pick(B.WARM, rng), NEON, { deco = true })
			P(m, Vector3.new(w, 2.6, 0.8), base * CFrame.new(0, gf - 2.3, fz - 0.3), rgb(24, 24, 27), SP, { deco = true })
			if o.signs then
				local c = B.pick(B.SIGN, rng)
				local s = P(m, Vector3.new(w * 0.75, 2.0, 0.3), base * CFrame.new(0, gf - 2.3, fz - 0.8), c, SP, { deco = true })
				B.text(s, Enum.NormalId.Front, B.pick(B.WORDS, rng), c, fgFor(c), 14)
			end
			if o.awning ~= false and rng:NextNumber() < 0.35 then
				P(m, Vector3.new(w - 1, 0.3, 4.5), base * CFrame.new(0, gf - 4.6, fz - 2.1) * CFrame.Angles(math.rad(-16), 0, 0),
					B.pick(B.SIGN, rng):Lerp(rgb(40, 40, 40), 0.45), SP, { deco = true })
			end
		else
			P(m, Vector3.new(w - 2, gf - 3, 0.4), base * CFrame.new(0, (gf - 3) / 2 + 0.4, fz - 0.05), rgb(112, 114, 118), Enum.Material.Metal, { deco = true })
		end
	end

	-- upper floors
	local litChance = o.litChance or 0.35
	local function band(cfLocal, size, lc)
		local lit = rng:NextNumber() < lc
		local c = lit and ((rng:NextNumber() < 0.7) and B.pick(B.WARM, rng) or B.pick(B.COOL, rng)) or B.GLASS
		P(m, size, base * cfLocal, c, lit and NEON or Enum.Material.Glass, { deco = true, refl = (not lit) and 0.2 or nil })
		return lit
	end
	local wh = fh * 0.52
	for i = 1, floors - 1 do
		local y = gf + (i - 1) * fh + fh * 0.5
		local lit = band(CFrame.new(0, y, fz - 0.1), Vector3.new(w - 2.4, wh, 0.3), litChance)
		if o.back ~= false then band(CFrame.new(0, y, -fz + 0.1), Vector3.new(w - 2.4, wh, 0.3), litChance * 0.5) end
		if o.exposed then
			band(CFrame.new(w / 2 + 0.1, y, 0), Vector3.new(0.3, wh, d - 2.4), litChance * 0.6)
			band(CFrame.new(-w / 2 - 0.1, y, 0), Vector3.new(0.3, wh, d - 2.4), litChance * 0.6)
		end
		if o.balconies then
			local fl = y - fh * 0.5
			P(m, Vector3.new(w - 1, 0.6, 3.5), base * CFrame.new(0, fl + 0.3, fz - 1.75), col:Lerp(rgb(255, 255, 255), 0.25), SP, { deco = true })
			P(m, Vector3.new(w - 1, 3.4, 0.3), base * CFrame.new(0, fl + 2.3, fz - 3.4), rgb(205, 208, 212), SP, { deco = true })
		elseif o.floorSigns and lit and rng:NextNumber() < o.floorSigns then
			local c = B.pick(B.SIGN, rng)
			local sw = math.min(10, w * 0.4)
			local side = (rng:NextNumber() < 0.5) and -1 or 1
			local s = P(m, Vector3.new(sw, wh * 0.8, 0.4), base * CFrame.new(side * (w / 2 - sw / 2 - 1.5), y, fz - 0.5), c, SP, { deco = true })
			B.text(s, Enum.NormalId.Front, B.pick(B.WORDS, rng), c, fgFor(c), 12)
		end
	end

	-- mullions give the facade a window grid
	if not o.balconies and floors > 1 then
		local n = math.max(1, math.floor(w / 6))
		for k = 1, n - 1 do
			local x = -w / 2 + k * w / n
			P(m, Vector3.new(0.5, h - gf - 1, 0.5), base * CFrame.new(x, gf + (h - gf - 1) / 2, fz - 0.3), dark, SP, { deco = true })
		end
	end

	-- roof parapet and clutter
	local top = h
	local pc = col:Lerp(rgb(0, 0, 0), 0.15)
	P(m, Vector3.new(w, 1.4, 0.8), base * CFrame.new(0, top + 0.7, fz + 0.4), pc, mat, { noshadow = true })
	P(m, Vector3.new(w, 1.4, 0.8), base * CFrame.new(0, top + 0.7, -fz - 0.4), pc, mat, { noshadow = true })
	P(m, Vector3.new(0.8, 1.4, d - 1.6), base * CFrame.new(w / 2 - 0.4, top + 0.7, 0), pc, mat, { noshadow = true })
	P(m, Vector3.new(0.8, 1.4, d - 1.6), base * CFrame.new(-w / 2 + 0.4, top + 0.7, 0), pc, mat, { noshadow = true })
	if w > 8 and d > 8 then
		for _ = 1, rng:NextInteger(0, 3) do
			P(m, Vector3.new(3, 2.2, 2.6), base * CFrame.new(rng:NextNumber(-w / 2 + 3, w / 2 - 3), top + 1.1, rng:NextNumber(-d / 2 + 3, d / 2 - 3)),
				rgb(176, 178, 180), Enum.Material.Metal, { deco = true })
		end
	end
	if rng:NextNumber() < 0.25 and w > 12 and d > 12 then
		local tx, tz = rng:NextNumber(-w / 2 + 4, w / 2 - 4), rng:NextNumber(-d / 2 + 4, d / 2 - 4)
		P(m, Vector3.new(5, 5, 5), base * CFrame.new(tx, top + 5, tz) * CFrame.Angles(0, 0, math.rad(90)), rgb(150, 155, 160), Enum.Material.Metal, { shape = Enum.PartType.Cylinder, deco = true })
		P(m, Vector3.new(4, 2.5, 4), base * CFrame.new(tx, top + 1.25, tz), rgb(90, 92, 95), Enum.Material.Metal, { deco = true })
	end

	-- rooftop billboard
	if o.billboard and w >= 14 and rng:NextNumber() < o.billboard then
		local bw = math.min(w - 2, 26)
		local bh = bw * 0.45
		local c = B.pick(B.SIGN, rng)
		P(m, Vector3.new(0.6, bh * 0.6, 0.6), base * CFrame.new(-bw / 3, top + bh * 0.3, fz + 3), rgb(50, 50, 52), Enum.Material.Metal, { deco = true })
		P(m, Vector3.new(0.6, bh * 0.6, 0.6), base * CFrame.new(bw / 3, top + bh * 0.3, fz + 3), rgb(50, 50, 52), Enum.Material.Metal, { deco = true })
		local s = P(m, Vector3.new(bw, bh, 0.6), base * CFrame.new(0, top + bh * 0.6 + bh / 2, fz + 3), c, SP, { deco = true })
		B.text(s, Enum.NormalId.Front, B.pick(B.WORDS, rng), c, fgFor(c), 6)
	end

	-- vertical blade sign, the signature look of a Tokyo nightlife street
	if o.vsign and floors >= 3 and rng:NextNumber() < o.vsign then
		local H = math.min(h - gf - 2, rng:NextInteger(16, 46))
		local side = (rng:NextNumber() < 0.5) and -1 or 1
		local sx = side * (w / 2 - 1.6)
		local cy = gf + 0.5 + H / 2
		local c = B.pick(B.SIGN, rng)
		local s = P(m, Vector3.new(1.2, H, 4.6), base * CFrame.new(sx, cy, fz - 2.5), c, SP, { deco = true })
		local word = vert(B.pick(B.WORDS, rng))
		B.text(s, Enum.NormalId.Left, word, c, fgFor(c), 8)
		B.text(s, Enum.NormalId.Right, word, c, fgFor(c), 8)
		P(m, Vector3.new(1.5, H + 0.4, 0.4), base * CFrame.new(sx, cy, fz - 4.9), c, NEON, { deco = true })
	end

	if o.tower then
		P(m, Vector3.new(1.4, 1.4, 1.4), base * CFrame.new(0, top + 3, 0), rgb(255, 40, 40), NEON, { deco = true, shape = Enum.PartType.Ball })
		P(m, Vector3.new(0.4, 3, 0.4), base * CFrame.new(0, top + 1.5, 0), rgb(60, 60, 60), Enum.Material.Metal, { deco = true })
		P(m, Vector3.new(w + 0.4, 1.2, d + 0.4), base * CFrame.new(0, top - 1, 0), B.pick(B.COOL, rng):Lerp(rgb(255, 255, 255), 0.3), NEON, { deco = true })
	end

	m.Parent = parent
	return m, h
end

-- small two-storey house with gable roof
function B.house(parent, o)
	local rng = o.rng or R
	local w, d = o.w, o.d
	local floors = o.floors or 2
	local fh = 9
	local h = floors * fh
	local pos = Vector3.new(o.x, o.y or B.SIDEWALK_TOP, o.z)
	local base = CFrame.lookAt(pos, pos + o.facing)
	local m = Instance.new("Model"); m.Name = "House"
	local col = B.pick(B.HOUSE, rng)
	P(m, Vector3.new(w, h, d), base * CFrame.new(0, h / 2, 0), col, (rng:NextNumber() < 0.5) and Enum.Material.Plaster or SP)
	local fz = -d / 2
	P(m, Vector3.new(3, 7, 0.3), base * CFrame.new(-w / 2 + 3, 3.5, fz - 0.1), rgb(70, 58, 48), Enum.Material.Wood, { deco = true })
	P(m, Vector3.new(0.8, 0.8, 0.4), base * CFrame.new(-w / 2 + 5.2, 7.2, fz - 0.2), rgb(255, 210, 150), NEON, { deco = true })
	local function win(x, y)
		local lit = rng:NextNumber() < 0.3
		P(m, Vector3.new(4, 3.6, 0.3), base * CFrame.new(x, y, fz - 0.1), lit and B.pick(B.WARM, rng) or B.GLASS, lit and NEON or Enum.Material.Glass, { deco = true })
	end
	win(w * 0.2, 4.8)
	for f = 2, floors do
		local y = (f - 1) * fh + 4.8
		win(-w * 0.22, y); win(w * 0.22, y)
	end
	if floors >= 2 and rng:NextNumber() < 0.5 then
		P(m, Vector3.new(w * 0.7, 0.4, 3), base * CFrame.new(0, fh + 0.2, fz - 1.5), rgb(200, 200, 198), SP, { deco = true })
		P(m, Vector3.new(w * 0.7, 3, 0.25), base * CFrame.new(0, fh + 1.9, fz - 2.9), rgb(90, 92, 96), Enum.Material.Metal, { deco = true })
	end
	if rng:NextNumber() < 0.5 then
		P(m, Vector3.new(2.6, 2, 1.2), base * CFrame.new(w / 2 - 2, 1, fz - 0.8), rgb(220, 220, 216), SP, { deco = true })
	end
	local rc = B.pick(B.ROOF, rng)
	if rng:NextNumber() < 0.75 then
		local rh = rng:NextNumber(3.5, 5.5)
		P(m, Vector3.new(w + 1.5, rh, d / 2 + 0.8), base * CFrame.new(0, h + rh / 2, -d / 4 - 0.4), rc, Enum.Material.Slate, { wedge = true })
		P(m, Vector3.new(w + 1.5, rh, d / 2 + 0.8), base * CFrame.new(0, h + rh / 2, d / 4 + 0.4) * CFrame.Angles(0, math.pi, 0), rc, Enum.Material.Slate, { wedge = true })
	else
		P(m, Vector3.new(w + 0.6, 1, d + 0.6), base * CFrame.new(0, h + 0.5, 0), rc, Enum.Material.Concrete)
	end
	m.Parent = parent
	return m
end

-- Street furniture --------------------------------------------------------------
function B.vending(parent, cf, light)
	local m = Instance.new("Model"); m.Name = "VendingMachine"
	local c = B.pick({ rgb(225, 228, 232), rgb(200, 40, 48), rgb(40, 90, 170), rgb(30, 30, 34) })
	P(m, Vector3.new(4, 7, 3), cf * CFrame.new(0, 3.5, 0), c, SP)
	local panel = P(m, Vector3.new(3.3, 3.6, 0.2), cf * CFrame.new(0, 4.6, -1.55), rgb(205, 220, 235), NEON, { deco = true })
	P(m, Vector3.new(3.3, 0.9, 0.2), cf * CFrame.new(0, 1.2, -1.55), rgb(20, 20, 20), SP, { deco = true })
	if light then
		local l = Instance.new("PointLight"); l.Range = 10; l.Brightness = 1.2; l.Color = rgb(200, 220, 255); l.Shadows = false; l.Parent = panel
	end
	m.Parent = parent
	return m
end

function B.streetlight(parent, pos, dir, withLight)
	local m = Instance.new("Model"); m.Name = "StreetLight"
	local poleC = rgb(64, 66, 70)
	P(m, Vector3.new(19, 0.9, 0.9), CFrame.new(pos + Vector3.new(0, 9.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), poleC, Enum.Material.Metal, { shape = Enum.PartType.Cylinder })
	local top = pos + Vector3.new(0, 18.6, 0)
	P(m, Vector3.new(0.5, 0.5, 6.4), CFrame.lookAt(top + dir * 3, top + dir * 6), poleC, Enum.Material.Metal, { deco = true })
	local hp = top + dir * 6.4 - Vector3.new(0, 0.2, 0)
	local headCf = CFrame.lookAt(hp, hp + dir)
	P(m, Vector3.new(1.6, 0.6, 3), headCf, poleC, Enum.Material.Metal, { deco = true })
	local lamp = P(m, Vector3.new(1.2, 0.2, 2.4), headCf * CFrame.new(0, -0.35, 0), rgb(255, 236, 206), NEON, { deco = true })
	if withLight then
		local l = Instance.new("SpotLight")
		l.Face = Enum.NormalId.Bottom; l.Angle = 120; l.Range = 34; l.Brightness = 2.2
		l.Color = rgb(255, 232, 200); l.Shadows = false; l.Parent = lamp
	end
	m.Parent = parent
	return m
end

function B.upole(parent, pos, along)
	local m = Instance.new("Model"); m.Name = "UtilityPole"
	P(m, Vector3.new(26, 1.1, 1.1), CFrame.new(pos + Vector3.new(0, 13, 0)) * CFrame.Angles(0, 0, math.rad(90)), rgb(168, 166, 158), Enum.Material.Concrete, { shape = Enum.PartType.Cylinder })
	local ap = pos + Vector3.new(0, 23.5, 0)
	local armCf = CFrame.lookAt(ap, ap + along) * CFrame.Angles(0, math.rad(90), 0)
	local arm = P(m, Vector3.new(0.5, 0.5, 7), armCf, rgb(60, 60, 62), Enum.Material.Metal, { deco = true })
	if R:NextNumber() < 0.4 then
		P(m, Vector3.new(3, 2.2, 2.2), CFrame.new(pos + Vector3.new(0, 19.5, 0) + armCf.LookVector * 1.6) * CFrame.Angles(0, 0, math.rad(90)),
			rgb(130, 134, 138), Enum.Material.Metal, { shape = Enum.PartType.Cylinder, deco = true })
	end
	local atts = {}
	for _, off in ipairs({ -3, 0, 3 }) do
		local a = Instance.new("Attachment")
		a.Parent = arm
		a.WorldCFrame = CFrame.new(ap + armCf.LookVector * off + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, -math.pi / 2)
		table.insert(atts, a)
	end
	m.Parent = parent
	return atts
end

function B.wire(a0, a1, sag)
	sag = sag or 2.5
	local b = Instance.new("Beam")
	b.Attachment0 = a0; b.Attachment1 = a1
	b.Width0 = 0.14; b.Width1 = 0.14
	b.Color = ColorSequence.new(rgb(18, 18, 20))
	b.Transparency = NumberSequence.new(0)
	b.LightInfluence = 1
	b.FaceCamera = true
	b.Segments = 12
	b.CurveSize0 = sag
	b.CurveSize1 = -sag
	b.Parent = a0.Parent
	return b
end

function B.tree(parent, pos, s)
	s = s or 1
	local m = Instance.new("Model"); m.Name = "Tree"
	P(m, Vector3.new(10 * s, 1.1 * s, 1.1 * s), CFrame.new(pos + Vector3.new(0, 5 * s, 0)) * CFrame.Angles(0, 0, math.rad(90)), rgb(74, 62, 52), Enum.Material.Wood, { shape = Enum.PartType.Cylinder })
	local leaf = { rgb(50, 72, 48), rgb(58, 82, 54), rgb(44, 64, 46) }
	P(m, Vector3.new(9 * s, 9 * s, 9 * s), pos + Vector3.new(0, 12 * s, 0), B.pick(leaf), Enum.Material.Grass, { shape = Enum.PartType.Ball, noshadow = false })
	P(m, Vector3.new(6.5 * s, 6.5 * s, 6.5 * s), pos + Vector3.new(2.5 * s, 10 * s, 1.5 * s), B.pick(leaf), Enum.Material.Grass, { shape = Enum.PartType.Ball, deco = true })
	P(m, Vector3.new(6 * s, 6 * s, 6 * s), pos + Vector3.new(-2.2 * s, 10.5 * s, -1.8 * s), B.pick(leaf), Enum.Material.Grass, { shape = Enum.PartType.Ball, deco = true })
	m.Parent = parent
	return m
end

-- horizontal Japanese-style traffic signal; dir points from the pole over the road,
-- face is the direction the lamps look (toward oncoming traffic)
function B.signal(parent, pos, dir, face, state)
	local m = Instance.new("Model"); m.Name = "TrafficSignal"
	local c = rgb(150, 152, 150)
	P(m, Vector3.new(19, 0.9, 0.9), CFrame.new(pos + Vector3.new(0, 9.5, 0)) * CFrame.Angles(0, 0, math.rad(90)), c, Enum.Material.Metal, { shape = Enum.PartType.Cylinder })
	local top = pos + Vector3.new(0, 18, 0)
	P(m, Vector3.new(0.5, 0.5, 10), CFrame.lookAt(top + dir * 5, top + dir * 10), c, Enum.Material.Metal, { deco = true })
	local bp = top + dir * 9 - Vector3.new(0, 1.2, 0)
	local bcf = CFrame.lookAt(bp, bp + face)
	P(m, Vector3.new(7, 2.2, 1.2), bcf, rgb(40, 42, 44), Enum.Material.Metal, { deco = true })
	local cols = { rgb(40, 255, 170), rgb(255, 200, 40), rgb(255, 40, 40) }
	for i, x in ipairs({ -2.2, 0, 2.2 }) do
		local on = (i == (state or 3))
		P(m, Vector3.new(0.3, 1.6, 1.6), bcf * CFrame.new(-x, 0, -0.7) * CFrame.Angles(0, math.rad(90), 0),
			on and cols[i] or cols[i]:Lerp(rgb(10, 10, 10), 0.85), on and NEON or SP, { deco = true, shape = Enum.PartType.Cylinder })
	end
	m.Parent = parent
	return m
end

return B
