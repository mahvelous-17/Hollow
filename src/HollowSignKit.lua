-- HollowSignKit: detailed Tokyo-style signage built from parts and SurfaceGuis (no uploaded assets).
-- Research: vault Research/Cyberpunk buildings/12 Signage, plus the 2026-12-14 Tokyo sign study
-- (stacked 袖看板 tenant blades, fascia lightboxes and channel letters, 電飾スタンド看板, nobori,
-- LED message strips, rooftop 広告塔 on steel lattice, cutting-sheet window lettering).
--
-- Conventions: every builder takes a pivot CFrame `cf` and returns a Model.
--   * wall-mounted signs: cf sits on the wall surface, LookVector points out of the wall (to the street)
--   * free-standing signs: cf sits on the ground, LookVector points the way the sign faces
-- Rules learned in Studio:
--   * Roblox has a SurfaceGui texture budget. When it runs out, far signs render blank. So each sign
--     uses as few SurfaceGuis as possible (one per visible face, all panels drawn inside it) and a
--     modest PixelsPerStud.
--   * Self-lit faces: LightInfluence 0 + tag "HollowSign" (lightboxes stay lit by day, see DayNight).
--   * Tube/edge neon parts: tag "HollowNeon"; local lights: tag "HollowNightLight".
--   * All shop names are invented; phone numbers use 03-0xxx which is never a real Tokyo number.
local CS = game:GetService("CollectionService")
local K = {}

local M = Enum.Material
local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
K.rgb = rgb

local ALU = rgb(188, 190, 194)
local STEEL = rgb(62, 64, 70)
local DARK = rgb(20, 20, 24)
local WHITE = rgb(250, 250, 246)
local INK = rgb(28, 28, 32)
K.ALU, K.STEEL, K.DARK, K.WHITE, K.INK = ALU, STEEL, DARK, WHITE, INK

-- Japanese sign colours: saturated print colours rather than pure RGB neon
K.COLORS = {
	rgb(214, 32, 44),  -- aka red
	rgb(236, 96, 26),  -- vermilion
	rgb(250, 196, 0),  -- yellow
	rgb(0, 140, 76),   -- green
	rgb(0, 88, 170),   -- blue
	rgb(0, 156, 214),  -- sky
	rgb(118, 52, 150), -- purple
	rgb(226, 56, 132), -- pink
	rgb(30, 30, 34),   -- black
	rgb(120, 70, 40),  -- brown
}

-- category, name, romaji/English line. Invented tenants; category words are generic Japanese.
K.TENANTS = {
	{ "スナック", "椿", "SNACK TSUBAKI" }, { "BAR", "月影", "BAR TSUKIKAGE" }, { "麻雀", "白龍荘", "MAHJONG HAKURYU" },
	{ "カラオケ", "夜鳴き", "KARAOKE YONAKI" }, { "整骨院", "みどり", "SEIKOTSU-IN" }, { "歯科", "よぎり", "YOGIRI DENTAL" },
	{ "居酒屋", "灯", "IZAKAYA AKARI" }, { "焼肉", "炎家", "YAKINIKU HOMURA" }, { "ラーメン", "黒鐘", "RAMEN KUROGANE" },
	{ "占い", "星読み", "FORTUNE" }, { "美容室", "Lien", "HAIR SALON LIEN" }, { "英会話", "スクール", "ENGLISH SCHOOL" },
	{ "質", "丸八", "PAWN MARUHACHI" }, { "マッサージ", "癒し処", "MASSAGE" }, { "ダーツ", "HOLLOW", "DARTS & BAR" },
	{ "喫茶", "ほろう", "KISSA HOROU" }, { "不動産", "夜霧", "YOGIRI ESTATE" }, { "内科", "クリニック", "CLINIC" },
	{ "中華", "福来", "CHINESE FUKURAI" }, { "鮨", "まる", "SUSHI MARU" }, { "焼鳥", "とり八", "YAKITORI" },
	{ "ネイル", "Luna", "NAIL SALON" }, { "司法書士", "事務所", "LEGAL OFFICE" }, { "ビリヤード", "玉突", "BILLIARDS" },
	{ "漫画喫茶", "24H", "MANGA CAFE" }, { "ゲーム", "ARCADE", "GAME CENTER" }, { "立ち飲み", "かね", "STANDING BAR" },
	{ "餃子", "一番星", "GYOZA" }, { "そば", "更月", "SOBA" }, { "ホルモン", "ぼん", "HORUMON BON" },
	{ "ラウンジ", "紫苑", "LOUNGE SHION" }, { "鍼灸", "はり治療", "ACUPUNCTURE" }, { "学習塾", "明星", "CRAM SCHOOL" },
	{ "スナック", "ゆかり", "SNACK YUKARI" }, { "BAR", "Lune", "BAR LUNE" }, { "サウナ", "湯けむり", "SAUNA" },
}

local function pick(t, rng) return t[rng:NextInteger(1, #t)] end
K.pick = pick

-- ground-floor shops: category, name, romaji, food (food shops can get a wooden board)
K.SHOPS = {
	{ "ラーメン", "黒鐘", "RAMEN KUROGANE", true }, { "居酒屋", "灯", "IZAKAYA AKARI", true }, { "焼鳥", "とり八", "YAKITORI TORIHACHI", true },
	{ "喫茶", "ほろう", "COFFEE HOROU", true }, { "薬局", "よぎり", "YOGIRI PHARMACY", false }, { "古書", "夜鳴堂", "USED BOOKS", false },
	{ "定食", "まる屋", "TEISHOKU MARUYA", true }, { "そば", "更月", "SOBA SARATSUKI", true }, { "中華", "福来", "CHINESE FUKURAI", true },
	{ "餃子", "一番星", "GYOZA ICHIBANBOSHI", true }, { "丼", "どん丸", "DONMARU", true }, { "鮨", "まる", "SUSHI MARU", true },
	{ "立ち飲み", "かね", "STANDING BAR KANE", true }, { "たばこ", "山岸商店", "TOBACCO", false }, { "酒", "丸八酒店", "LIQUOR", false },
	{ "ベーカリー", "こむぎ", "BAKERY KOMUGI", true }, { "花", "花よし", "FLOWERS", false }, { "クリーニング", "夜明", "CLEANING", false },
	{ "不動産", "夜霧", "YOGIRI ESTATE", false }, { "メガネ", "ヨギリ", "OPTICIAN", false }, { "カレー", "夜霧", "CURRY YOGIRI", true },
	{ "うどん", "讃や", "UDON SANYA", true }, { "もつ焼", "ぼん", "MOTSUYAKI BON", true }, { "質", "丸八", "PAWN MARUHACHI", false },
	{ "金物", "大槻", "HARDWARE", false }, { "和菓子", "月見堂", "WAGASHI", true }, { "整体", "ほぐし", "BODY CARE", false },
}
function K.shop(rng, used)
	local s = pick(K.SHOPS, rng)
	if used then
		for _ = 1, 8 do if not used[s] then break end s = pick(K.SHOPS, rng) end
		used[s] = true
	end
	return {
		cat = s[1], name = s[2], en = s[3], food = s[4], phone = K.phone(rng),
		color = pick(K.COLORS, rng), style = pick({ "white", "solid", "solid", "dark", "band" }, rng),
	}
end

function K.phone(rng)
	return ("03-0%d%d%d-%d%d%d%d"):format(rng:NextInteger(1, 9), rng:NextInteger(0, 9), rng:NextInteger(0, 9),
		rng:NextInteger(0, 9), rng:NextInteger(0, 9), rng:NextInteger(0, 9), rng:NextInteger(0, 9))
end

-- tategaki: one glyph per line; long-vowel bar turns vertical as it does on real signs
function K.vert(s)
	local out = {}
	for _, c in utf8.codes(s) do
		local ch = utf8.char(c)
		if ch == "ー" then ch = "｜" end
		if ch ~= " " then table.insert(out, ch) end
	end
	return table.concat(out, "\n"), #out
end

local function luminance(c) return 0.299 * c.R + 0.587 * c.G + 0.114 * c.B end
K.luminance = luminance

------------------------------------------------------------------ primitives
local function part(parent, name, size, cf, color, mat, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or M.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then for k, v in pairs(props) do p[k] = v end end
	p.Parent = parent
	return p
end
K.part = part

local function cyl(parent, name, len, dia, cf, color, mat)
	-- cylinder along the CFrame's X axis
	return part(parent, name, Vector3.new(len, dia, dia), cf, color, mat, { Shape = Enum.PartType.Cylinder })
end
K.cyl = cyl

-- vertical cylinder centred at cf
local function vcyl(parent, name, h, dia, cf, color, mat)
	return cyl(parent, name, h, dia, cf * CFrame.Angles(0, 0, math.pi / 2), color, mat)
end
K.vcyl = vcyl

local function gui(p, face, ppsu, lit, maxd)
	local g = Instance.new("SurfaceGui")
	-- MaxDistance frees the SurfaceGui budget for what is near the camera (see header)
	g.MaxDistance = maxd or 300
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = ppsu or 24
	g.LightInfluence = lit and 0 or 1
	g.Brightness = lit and 1.35 or 1
	g.ClipsDescendants = true
	g.ResetOnSpawn = false
	g.Parent = p
	if lit then CS:AddTag(g, "HollowSign") end
	return g
end
K.gui = gui

local FONT_BODY = "rbxasset://fonts/families/GothamSSm.json"
local FONT_SERIF = "rbxasset://fonts/families/Merriweather.json"
local FONT_ROUND = "rbxasset://fonts/families/FredokaOne.json"

local function frame(parent, pos, size, color, props)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.Position = pos
	f.Size = size
	if color then f.BackgroundColor3 = color else f.BackgroundTransparency = 1 end
	if props then for k, v in pairs(props) do f[k] = v end end
	f.Parent = parent
	return f
end
K.frame = frame

local function text(parent, s, pos, size, color, o)
	o = o or {}
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Text = s
	t.Position = pos
	t.Size = size
	t.TextColor3 = color
	t.TextScaled = true
	t.FontFace = Font.new(o.font or FONT_BODY, o.weight or Enum.FontWeight.Heavy)
	t.LineHeight = o.lh or 0.92
	t.TextXAlignment = o.xa or Enum.TextXAlignment.Center
	t.TextYAlignment = o.ya or Enum.TextYAlignment.Center
	if o.rot then t.Rotation = o.rot end
	if o.stroke then
		local s2 = Instance.new("UIStroke")
		s2.Color = o.stroke
		s2.Thickness = o.st or 2
		s2.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		s2.Parent = t
	end
	t.Parent = parent
	return t
end
K.text = text

local function u2(a, b, c, d) return UDim2.fromScale(a, b), UDim2.fromScale(c, d) end

-- soft lightbox hot spot: faces are brighter in the middle, like a tube behind acrylic
local function lightbox(f, vertical)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(212, 212, 212)),
		ColorSequenceKeypoint.new(0.5, rgb(255, 255, 255)),
		ColorSequenceKeypoint.new(1, rgb(212, 212, 212)),
	})
	g.Rotation = vertical and 0 or 90
	g.Parent = f
end
K.lightbox = lightbox

local function border(f, color, th)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = th or 3
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f
end

------------------------------------------------------------------ face layouts
-- A tenant entry: { cat, name, en, color, style, floor, phone }
function K.tenant(rng, floor, word, used)
	local t = pick(K.TENANTS, rng)
	if used then
		for _ = 1, 8 do if not used[t] then break end t = pick(K.TENANTS, rng) end
		used[t] = true
	end
	local cat, name, en = t[1], t[2], t[3]
	if word then cat, name = "", word end
	return {
		cat = cat, name = name, en = en, floor = floor, phone = K.phone(rng),
		color = pick(K.COLORS, rng), style = pick({ "white", "solid", "solid", "dark", "split", "band" }, rng),
	}
end

-- draw one vertical tenant panel into frame `f` (fills it)
function K.drawTenantVertical(f, t)
	local c, st = t.color, t.style
	local light = luminance(c) > 0.62
	local bg, ink, sub, strokeC
	if st == "solid" then bg, ink, sub = c, light and INK or WHITE, light and INK or WHITE; strokeC = light and nil or c:Lerp(DARK, 0.55)
	elseif st == "dark" then bg, ink, sub = rgb(16, 16, 20), (c == K.COLORS[9]) and WHITE or c:Lerp(WHITE, 0.15), rgb(200, 200, 205); strokeC = nil
	else bg, ink, sub = WHITE, (c == K.COLORS[3]) and rgb(190, 120, 0) or c, rgb(70, 70, 76) end
	f.BackgroundColor3 = bg
	f.BackgroundTransparency = 0
	if st ~= "dark" then lightbox(f, true) end
	-- inner keyline
	local inner = frame(f, UDim2.fromScale(0.06, 0.025), UDim2.fromScale(0.88, 0.95), nil)
	border(inner, (st == "white" or st == "split" or st == "band") and c or sub, 2)

	local top = 0.04
	-- floor tag
	if t.floor then
		local tag = frame(f, UDim2.fromScale(0.3, 0.035), UDim2.fromScale(0.4, 0.075), (st == "white" or st == "split" or st == "band") and c or bg)
		local tc = (st == "white" or st == "split" or st == "band") and (light and INK or WHITE) or ink
		local cr = Instance.new("UICorner"); cr.CornerRadius = UDim.new(0.25, 0); cr.Parent = tag
		if st == "solid" or st == "dark" then border(tag, tc, 2) end
		text(tag, t.floor, UDim2.fromScale(0.08, 0.05), UDim2.fromScale(0.84, 0.9), tc, { font = FONT_BODY })
		top = 0.13
	end
	if st == "band" then
		frame(f, UDim2.fromScale(0, 0.88), UDim2.fromScale(1, 0.12), c)
	end
	local bottom = (st == "band") and 0.86 or 0.9
	-- category word in small vertical type beside the name
	local name, nlen = K.vert(t.name)
	local hasCat = t.cat ~= nil and t.cat ~= ""
	if st == "split" and hasCat then
		local strip = frame(f, UDim2.fromScale(0.06, top), UDim2.fromScale(0.3, bottom - top - 0.06), c)
		local cv = K.vert(t.cat)
		text(strip, cv, UDim2.fromScale(0.1, 0.03), UDim2.fromScale(0.8, 0.94), light and INK or WHITE, { lh = 0.9 })
		text(f, name, UDim2.fromScale(0.4, top), UDim2.fromScale(0.54, bottom - top - 0.06), ink, { lh = 0.9 })
	else
		local catH = 0
		if hasCat then
			local cv, cl = K.vert(t.cat)
			catH = math.min(0.32, 0.055 * cl + 0.02)
			if nlen <= 1 then catH = math.min(0.4, catH + 0.06) end
			text(f, cv, UDim2.fromScale(0.3, top), UDim2.fromScale(0.4, catH), sub, { lh = 0.88, weight = Enum.FontWeight.Bold })
		end
		local nameTop = top + catH + 0.01
		local nh = bottom - nameTop - 0.075
		local tl
		if t.px and not t.name:find("[\128-\255]") then
			-- Latin names run sideways on a vertical sign, as on real blades
			local pw, ph = t.px.X, t.px.Y
			tl = text(f, t.name, UDim2.fromScale(0.5, nameTop + nh / 2), UDim2.fromOffset(ph * nh, pw * 0.7), ink,
				{ stroke = strokeC or ink, st = strokeC and 3 or 1 })
			tl.AnchorPoint = Vector2.new(0.5, 0.5)
			tl.Rotation = 90
		else
			tl = text(f, name, UDim2.fromScale(0.12, nameTop), UDim2.fromScale(0.76, nh), ink,
				{ lh = 0.88, stroke = strokeC or ink, st = strokeC and 3 or 1.2 })
		end
		if st == "dark" then
			local g = Instance.new("UIStroke"); g.Color = ink; g.Transparency = 0.55; g.Thickness = 4; g.Parent = tl
		end
	end
	-- romaji line and phone number at the foot
	text(f, t.en, UDim2.fromScale(0.08, bottom - 0.07), UDim2.fromScale(0.84, 0.035), sub, { weight = Enum.FontWeight.Bold })
	text(f, "☎ " .. t.phone, UDim2.fromScale(0.1, bottom - 0.035), UDim2.fromScale(0.8, 0.028), sub, { weight = Enum.FontWeight.Medium })
	if st == "band" then
		text(f, "営業中", UDim2.fromScale(0.15, 0.9), UDim2.fromScale(0.7, 0.08), light and INK or WHITE)
	end
end

-- horizontal layout (fascia, floor plates, rooftop boards): logo mark, name, sub line, stripe
function K.drawHorizontal(f, t, o)
	o = o or {}
	local c, st = t.color, t.style
	local light = luminance(c) > 0.62
	local bg, ink, sub, strokeC
	if st == "solid" or st == "band" then bg, ink, sub = c, light and INK or WHITE, light and INK or WHITE; strokeC = (not light) and c:Lerp(DARK, 0.5) or nil
	elseif st == "dark" then bg, ink, sub = rgb(18, 18, 22), (c == K.COLORS[9]) and WHITE or c:Lerp(WHITE, 0.1), rgb(205, 205, 210)
	else bg, ink, sub = WHITE, (c == K.COLORS[3]) and rgb(190, 120, 0) or c, rgb(70, 70, 76) end
	f.BackgroundColor3 = bg
	f.BackgroundTransparency = 0
	if st ~= "dark" then lightbox(f, false) end
	local aspect = o.aspect or 6
	-- logo square: first glyph of the category in a coloured block
	local mark = (t.cat ~= "" and t.cat) or t.name
	local first = utf8.char(utf8.codepoint(mark, 1, 1))
	local sq = math.min(0.8, 0.8)
	local sqW = sq / aspect
	local markBg = (st == "white" or st == "split") and c or bg:Lerp(WHITE, 0.0)
	local mk = frame(f, UDim2.fromScale(0.02, 0.1), UDim2.fromScale(sqW, 0.8), (st == "white" or st == "split") and c or WHITE)
	local mc = (st == "white" or st == "split") and (light and INK or WHITE) or ((st == "dark") and DARK or c)
	if markBg == nil then mk.BackgroundColor3 = WHITE end
	local cr = Instance.new("UICorner"); cr.CornerRadius = UDim.new(0.18, 0); cr.Parent = mk
	text(mk, first, UDim2.fromScale(0.1, 0.1), UDim2.fromScale(0.8, 0.8), mc)
	local x0 = 0.02 + sqW + 0.025
	local hasCat = t.cat ~= ""
	local main = hasCat and (t.cat .. " " .. t.name) or t.name
	local mainH = o.noSub and 0.8 or 0.58
	local tl = text(f, main, UDim2.fromScale(x0, 0.08), UDim2.fromScale(0.97 - x0, mainH), ink,
		{ xa = Enum.TextXAlignment.Left, stroke = strokeC, st = 3, font = o.font, weight = o.weight })
	if st == "dark" then local g = Instance.new("UIStroke"); g.Color = ink; g.Transparency = 0.55; g.Thickness = 4; g.Parent = tl end
	if not o.noSub then
		text(f, t.en .. "   ☎ " .. t.phone, UDim2.fromScale(x0, 0.7), UDim2.fromScale(0.97 - x0, 0.2), sub,
			{ xa = Enum.TextXAlignment.Left, weight = Enum.FontWeight.Bold })
	end
	if st == "white" then frame(f, UDim2.fromScale(0, 0.93), UDim2.fromScale(1, 0.07), c) end
end

-- square-ish box sign: small category on top, big name, romaji and phone below
function K.drawSquare(f, t)
	local c, st = t.color, t.style
	local light = luminance(c) > 0.62
	local bg, ink, sub, strokeC
	if st == "solid" or st == "band" then bg, ink, sub = c, light and INK or WHITE, light and INK or WHITE; strokeC = (not light) and c:Lerp(DARK, 0.5) or nil
	elseif st == "dark" then bg, ink, sub = rgb(18, 18, 22), (c == K.COLORS[9]) and WHITE or c:Lerp(WHITE, 0.1), rgb(205, 205, 210)
	else bg, ink, sub = WHITE, (c == K.COLORS[3]) and rgb(190, 120, 0) or c, rgb(70, 70, 76) end
	f.BackgroundColor3 = bg
	f.BackgroundTransparency = 0
	if st ~= "dark" then lightbox(f, false) end
	local inner = frame(f, UDim2.fromScale(0.04, 0.05), UDim2.fromScale(0.92, 0.9), nil)
	border(inner, (st == "white" or st == "split") and c or sub, 2)
	if t.cat ~= "" then
		local band = frame(f, UDim2.fromScale(0.04, 0.05), UDim2.fromScale(0.92, 0.2), (st == "white" or st == "split") and c or nil)
		text(band, t.cat, UDim2.fromScale(0.05, 0.1), UDim2.fromScale(0.9, 0.8), (st == "white" or st == "split") and (light and INK or WHITE) or sub)
	end
	text(f, t.name, UDim2.fromScale(0.08, 0.28), UDim2.fromScale(0.84, 0.42), ink, { stroke = strokeC or ink, st = strokeC and 3 or 1.2 })
	text(f, t.en, UDim2.fromScale(0.1, 0.72), UDim2.fromScale(0.8, 0.1), sub, { weight = Enum.FontWeight.Bold })
	text(f, (t.floor and (t.floor .. "  ") or "") .. "☎ " .. t.phone, UDim2.fromScale(0.1, 0.83), UDim2.fromScale(0.8, 0.08), sub, { weight = Enum.FontWeight.Medium })
end

------------------------------------------------------------------ 1. stacked tenant blade (袖看板)
-- cf: wall surface, bottom of the sign, LookVector out of the wall.
-- o: H (height), D (projection), T (thickness), tenants (list, top to bottom), rng
function K.tenantBlade(parent, cf, o)
	local rng = o.rng or Random.new()
	local H, D, T = o.H, o.D or 4.2, o.T or 1.0
	local gap = o.gap or 0.7
	local m = Instance.new("Model"); m.Name = "TenantBlade"
	local zc = -(gap + D / 2)          -- centre of the box along the projection
	local tenants = o.tenants
	local n = #tenants
	local ppsu = (H > 30) and 10 or 14
	-- neighbours never share a colour or a style
	for i = 2, n do
		local guard = 0
		while (tenants[i].color == tenants[i - 1].color or tenants[i].style == tenants[i - 1].style) and guard < 12 do
			tenants[i].color = pick(K.COLORS, rng); tenants[i].style = pick({ "white", "solid", "solid", "dark", "split", "band" }, rng)
			guard += 1
		end
	end
	for _, t in ipairs(tenants) do t.px = Vector2.new(D * ppsu, H / n * ppsu) end
	-- body: one box, both broad faces carry every panel in one SurfaceGui
	local body = part(m, "Body", Vector3.new(T, H, D), cf * CFrame.new(0, H / 2, zc), WHITE:Lerp(DARK, 0.1))
	for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
		local g = gui(body, face, ppsu, true, 450)
		local bgf = frame(g, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), rgb(60, 60, 64))
		for i, t in ipairs(tenants) do
			local y0 = (i - 1) / n
			local pf = frame(bgf, UDim2.new(0, 0, y0, (i > 1) and 2 or 0), UDim2.new(1, 0, 1 / n, (i > 1) and -2 or 0), WHITE)
			K.drawTenantVertical(pf, t)
		end
	end
	-- aluminium frame: caps, front and back stiles, panel dividers
	part(m, "Cap", Vector3.new(T + 0.24, 0.3, D + 0.3), cf * CFrame.new(0, H + 0.15, zc), ALU, M.Metal)
	part(m, "CapHood", Vector3.new(T + 0.5, 0.1, D + 0.5), cf * CFrame.new(0, H + 0.35, zc), STEEL, M.Metal)
	part(m, "Foot", Vector3.new(T + 0.24, 0.26, D + 0.3), cf * CFrame.new(0, -0.13, zc), ALU, M.Metal)
	part(m, "FrontStile", Vector3.new(T + 0.16, H, 0.16), cf * CFrame.new(0, H / 2, zc - D / 2 - 0.08), ALU, M.Metal)
	part(m, "BackStile", Vector3.new(T + 0.16, H, 0.16), cf * CFrame.new(0, H / 2, zc + D / 2 + 0.08), ALU, M.Metal)
	for i = 1, n - 1 do
		local y = H - i * H / n
		part(m, "Divider", Vector3.new(T + 0.1, 0.12, D - 0.04), cf * CFrame.new(0, y, zc), ALU, M.Metal)
	end
	-- outer edge face lights with the top tenant's colour (common on real stacked signs)
	local edge = part(m, "EdgeLight", Vector3.new(T - 0.25, H - 0.4, 0.05), cf * CFrame.new(0, H / 2, zc - D / 2 - 0.185), tenants[1].color:Lerp(WHITE, 0.25), M.Neon)
	CS:AddTag(edge, "HollowNeon")
	-- wall brackets: arm, wall plate with bolts, and a diagonal stay at the top
	local nb = math.max(2, math.floor(H / 6) + 1)
	for i = 0, nb - 1 do
		local y = 0.6 + (H - 1.2) * i / (nb - 1)
		part(m, "Arm", Vector3.new(0.22, 0.22, gap + 0.22), cf * CFrame.new(0, y, -0.08 - (gap + 0.22) / 2), STEEL, M.Metal)
		part(m, "WallPlate", Vector3.new(0.8, 0.55, 0.13), cf * CFrame.new(0, y, -0.055), STEEL, M.Metal)
		for _, bx in ipairs({ -0.28, 0.28 }) do
			cyl(m, "Bolt", 0.08, 0.1, cf * CFrame.new(bx, y, -0.12) * CFrame.Angles(0, math.pi / 2, 0), ALU, M.Metal)
		end
	end
	local stayLen = math.sqrt((gap + D * 0.7) ^ 2 + 3 ^ 2)
	local a = math.atan2(3, gap + D * 0.7)
	part(m, "Stay", Vector3.new(0.12, 0.12, stayLen), cf * CFrame.new(0, H + 1.6, -(gap + D * 0.7) / 2) * CFrame.Angles(-a, 0, 0) , STEEL, M.Metal)
	part(m, "StayPlate", Vector3.new(0.5, 0.5, 0.08), cf * CFrame.new(0, H + 3.1, -0.04), STEEL, M.Metal)
	-- power: conduit from the cap down to a junction box on the wall, then down the wall
	local jy = math.max(-2, -1.5)
	part(m, "JunctionBox", Vector3.new(0.7, 0.9, 0.35), cf * CFrame.new(T / 2 + 0.6, jy + 0.45, -0.18), rgb(150, 152, 150), M.Metal)
	vcyl(m, "Conduit", H - jy, 0.14, cf * CFrame.new(T / 2 + 0.6, jy + (H - jy) / 2 + 0.45, -0.12), rgb(140, 142, 140), M.Metal)
	cyl(m, "Feed", gap, 0.12, cf * CFrame.new(T / 2 + 0.6, H - 0.3, -gap / 2) * CFrame.Angles(0, math.pi / 2, 0), rgb(140, 142, 140), M.Metal)
	-- grime: rust run below the foot on the wall
	part(m, "RustStreak", Vector3.new(0.5, 2.2, 0.02), cf * CFrame.new(0, -1.2, -0.02), rgb(90, 70, 52), M.SmoothPlastic, { Transparency = 0.6 })
	-- light spill onto the street and wall
	local lp = part(m, "Spill", Vector3.new(0.2, 0.2, 0.2), cf * CFrame.new(0, H * 0.45, zc - D / 2 - 1), WHITE, M.SmoothPlastic, { Transparency = 1, CanQuery = false })
	local pl = Instance.new("PointLight"); pl.Range = math.min(18, 8 + H * 0.25); pl.Brightness = 0.9
	pl.Color = tenants[1].color:Lerp(WHITE, 0.5); pl.Shadows = false; pl.Parent = lp
	CS:AddTag(pl, "HollowNightLight")
	m.WorldPivot = cf
	m:SetAttribute("SignType", "lightbox")
	m.Parent = parent
	return m
end

------------------------------------------------------------------ 2. fascia (shop sign over the front)
-- cf: centre of the fascia on the wall face, LookVector out. w, h size. style: "lightbox" | "letters" | "wood"
function K.fascia(parent, cf, w, h, t, style, rng)
	rng = rng or Random.new()
	local m = Instance.new("Model"); m.Name = "FasciaSign"
	if style == "lightbox" then
		part(m, "Box", Vector3.new(w, h, 0.5), cf * CFrame.new(0, 0, -0.25), ALU, M.Metal)
		local face = part(m, "Face", Vector3.new(w - 0.3, h - 0.3, 0.06), cf * CFrame.new(0, 0, -0.53), WHITE)
		local g = gui(face, Enum.NormalId.Front, math.clamp(math.floor(360 / w), 10, 24), true, 260)
		local f = frame(g, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), WHITE)
		if w / h < 2.2 then K.drawSquare(f, t) else K.drawHorizontal(f, t, { aspect = (w - 0.3) / (h - 0.3) }) end
		-- top & bottom mounting rails and a drip edge
		part(m, "RailTop", Vector3.new(w + 0.2, 0.14, 0.62), cf * CFrame.new(0, h / 2 + 0.07, -0.31), STEEL, M.Metal)
		part(m, "RailBot", Vector3.new(w + 0.2, 0.14, 0.62), cf * CFrame.new(0, -h / 2 - 0.07, -0.31), STEEL, M.Metal)
		m:SetAttribute("SignType", "lightbox")
	elseif style == "letters" then
		-- dark backing panel + raised channel letters: three stacked text layers read as letter depth
		local back = ({ rgb(26, 26, 30), rgb(52, 40, 30), rgb(70, 72, 76), rgb(232, 228, 220) })[rng:NextInteger(1, 4)]
		part(m, "Backer", Vector3.new(w, h, 0.25), cf * CFrame.new(0, 0, -0.125), back, (luminance(back) > 0.5) and M.SmoothPlastic or M.Metal)
		local lc = t.color
		if luminance(back) < 0.3 and luminance(lc) < 0.25 then lc = WHITE end
		if luminance(back) > 0.5 and luminance(lc) > 0.6 then lc = INK end
		local main = (t.cat ~= "" and (t.cat .. " ") or "") .. t.name
		local layers = { { 0.06, lc:Lerp(DARK, 0.65), false }, { 0.12, lc:Lerp(DARK, 0.45), false }, { 0.2, lc, true } }
		for i, L in ipairs(layers) do
			local lp = part(m, "Letters" .. i, Vector3.new(w - 0.6, h * 0.72, 0.02), cf * CFrame.new(0.02 * (3 - i), -0.02 * (3 - i) + h * 0.06, -0.26 - L[1]), back, M.SmoothPlastic, { Transparency = 1, CanQuery = false })
			local g = gui(lp, Enum.NormalId.Front, math.clamp(math.floor(300 / w), 8, 20), L[3], 220)
			text(g, main, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), L[2], { weight = Enum.FontWeight.Heavy })
		end
		local sp = part(m, "SubLine", Vector3.new(w * 0.6, h * 0.16, 0.02), cf * CFrame.new(0, -h * 0.38, -0.27), back, M.SmoothPlastic, { Transparency = 1, CanQuery = false })
		local g2 = gui(sp, Enum.NormalId.Front, 16, false, 90)
		text(g2, t.en, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), (luminance(back) > 0.5) and rgb(80, 80, 86) or rgb(200, 200, 204), { weight = Enum.FontWeight.Bold })
		-- gooseneck lamps washing the letters
		for _, x in ipairs({ -w * 0.3, w * 0.3 }) do
			part(m, "LampArm", Vector3.new(0.1, 0.1, 1.1), cf * CFrame.new(x, h / 2 + 0.35, -0.55) * CFrame.Angles(math.rad(-25), 0, 0), STEEL, M.Metal)
			local shade = part(m, "LampShade", Vector3.new(0.5, 0.22, 0.32), cf * CFrame.new(x, h / 2 + 0.55, -1.05) * CFrame.Angles(math.rad(-35), 0, 0), STEEL, M.Metal)
			local sl = Instance.new("SpotLight"); sl.Face = Enum.NormalId.Bottom; sl.Angle = 70; sl.Range = h + 3; sl.Brightness = 1.2
			sl.Color = rgb(255, 236, 200); sl.Shadows = false; sl.Parent = shade
			CS:AddTag(sl, "HollowNightLight")
		end
		m:SetAttribute("SignType", "letters")
	else -- wood: traditional board, framed, dark brush-weight lettering
		local woodC = ({ rgb(206, 172, 122), rgb(186, 146, 96), rgb(70, 46, 30) })[rng:NextInteger(1, 3)]
		local inkC = (luminance(woodC) > 0.45) and rgb(24, 20, 18) or rgb(240, 230, 210)
		local board = part(m, "Board", Vector3.new(w, h, 0.3), cf * CFrame.new(0, 0, -0.15), woodC, M.Wood)
		for _, s in ipairs({ { 0, h / 2 + 0.1, w + 0.3, 0.2 }, { 0, -h / 2 - 0.1, w + 0.3, 0.2 }, { -w / 2 - 0.08, 0, 0.16, h }, { w / 2 + 0.08, 0, 0.16, h } }) do
			part(m, "Frame", Vector3.new(s[3], s[4], 0.42), cf * CFrame.new(s[1], s[2], -0.21), rgb(48, 32, 22), M.Wood)
		end
		local g = gui(board, Enum.NormalId.Front, math.clamp(math.floor(300 / w), 8, 20), false, 220)
		g.LightInfluence = 0.35 -- lamp-lit board stays readable at night
		local main = t.name
		text(g, main, UDim2.fromScale(0.18, 0.06), UDim2.fromScale(0.64, 0.88), inkC, { font = FONT_SERIF, weight = Enum.FontWeight.Heavy })
		if t.cat ~= "" then
			local cv = K.vert(t.cat)
			text(g, cv, UDim2.fromScale(0.04, 0.08), UDim2.fromScale(0.1, 0.84), rgb(180, 30, 30), { font = FONT_SERIF, weight = Enum.FontWeight.Bold })
		end
		-- small pitched roof over the board
		part(m, "Hood", Vector3.new(w + 0.8, 0.12, 0.9), cf * CFrame.new(0, h / 2 + 0.3, -0.4) * CFrame.Angles(math.rad(-14), 0, 0), rgb(40, 40, 44), M.Slate)
		for _, x in ipairs({ -w * 0.35, w * 0.35 }) do
			local shade = part(m, "LampShade", Vector3.new(0.4, 0.2, 0.3), cf * CFrame.new(x, h / 2 + 0.1, -0.9), STEEL, M.Metal)
			local sl = Instance.new("SpotLight"); sl.Face = Enum.NormalId.Back; sl.Angle = 80; sl.Range = 6; sl.Brightness = 1
			sl.Color = rgb(255, 220, 170); sl.Shadows = false; sl.Parent = shade
			CS:AddTag(sl, "HollowNightLight")
		end
		m:SetAttribute("SignType", "wood")
	end
	m.WorldPivot = cf
	m.Parent = parent
	return m
end

------------------------------------------------------------------ 3. lit stand sign (電飾スタンド看板)
-- cf on the ground, LookVector = facing. wallCf (optional): where the power cord goes.
function K.standSign(parent, cf, t, rng, wallDist)
	rng = rng or Random.new()
	local m = Instance.new("Model"); m.Name = "StandSign"
	local W, Dp, Hb = 1.3, 1.0, 2.9
	local base = 0.45
	part(m, "Plinth", Vector3.new(W + 0.2, 0.3, Dp + 0.2), cf * CFrame.new(0, base - 0.15, 0), rgb(34, 34, 38), M.Metal, { CanCollide = true })
	for _, p in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		cyl(m, "Caster", 0.12, 0.28, cf * CFrame.new(p[1] * (W / 2 - 0.05), 0.14, p[2] * (Dp / 2 - 0.05)), rgb(20, 20, 20), M.Rubber)
		part(m, "CasterFork", Vector3.new(0.16, 0.16, 0.08), cf * CFrame.new(p[1] * (W / 2 - 0.05), 0.27, p[2] * (Dp / 2 - 0.05)), STEEL, M.Metal)
	end
	local body = part(m, "Body", Vector3.new(W, Hb, Dp), cf * CFrame.new(0, base + Hb / 2, 0), t.color, M.SmoothPlastic, { CanCollide = true })
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local g = gui(body, face, 26, true, 120)
		local f = frame(g, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), WHITE)
		local tt = table.clone(t); tt.floor = t.floor; tt.style = (t.style == "split") and "white" or t.style
		K.drawTenantVertical(f, tt)
	end
	for _, x in ipairs({ -1, 1 }) do for _, z in ipairs({ -1, 1 }) do
		part(m, "Corner", Vector3.new(0.1, Hb + 0.05, 0.1), cf * CFrame.new(x * (W / 2 + 0.03), base + Hb / 2, z * (Dp / 2 + 0.03)), ALU, M.Metal)
	end end
	part(m, "Top", Vector3.new(W + 0.12, 0.14, Dp + 0.12), cf * CFrame.new(0, base + Hb + 0.07, 0), ALU, M.Metal)
	part(m, "Handle", Vector3.new(0.5, 0.08, 0.1), cf * CFrame.new(0, base + Hb + 0.22, 0), STEEL, M.Metal)
	-- power cord across the pavement to the wall behind
	local d = wallDist or 2
	part(m, "Cord", Vector3.new(0.07, 0.05, d), cf * CFrame.new(0.3, 0.03, d / 2 + Dp / 2), rgb(15, 15, 15), M.Rubber)
	local lp = part(m, "Glow", Vector3.new(0.2, 0.2, 0.2), cf * CFrame.new(0, base + Hb * 0.6, -Dp / 2 - 0.6), WHITE, M.SmoothPlastic, { Transparency = 1, CanQuery = false })
	local pl = Instance.new("PointLight"); pl.Range = 7; pl.Brightness = 0.8; pl.Color = t.color:Lerp(WHITE, 0.55); pl.Shadows = false; pl.Parent = lp
	CS:AddTag(pl, "HollowNightLight")
	m.WorldPivot = cf
	m:SetAttribute("SignType", "lightbox")
	m.Parent = parent
	return m
end

------------------------------------------------------------------ 4. A-frame chalk menu board
local MENUS = {
	{ "本日のおすすめ", "焼鳥盛合せ  880円", "生ビール  390円", "ハイボール  350円" },
	{ "ランチ営業中", "日替り定食  850円", "唐揚げ定食  900円", "大盛り無料" },
	{ "せんべろ", "酎ハイ  300円", "もつ煮込み  380円", "おつまみ三品  500円" },
	{ "カラオケ", "30分  280円", "フリータイム  1500円", "学生割引あり" },
}
function K.aFrame(parent, cf, rng)
	rng = rng or Random.new()
	local m = Instance.new("Model"); m.Name = "AFrameBoard"
	local menu = pick(MENUS, rng)
	local H, W = 2.6, 1.5
	local ang = math.rad(11)
	for _, s in ipairs({ -1, 1 }) do
		local bcf = cf * CFrame.new(0, 0, s * 0.3) * CFrame.Angles(s * -ang, 0, 0) * CFrame.new(0, H / 2, 0)
		if s == 1 then bcf = bcf * CFrame.Angles(0, math.pi, 0) end
		local Wb = (s == 1) and (W - 0.05) or W -- back leaf slightly narrower: the side edges never share a plane
		local board = part(m, "Board", Vector3.new(Wb, H, 0.08), bcf, rgb(30, 34, 30), M.Slate, { CanCollide = true })
		for _, e in ipairs({ { 0, H / 2, Wb + 0.12, 0.12 }, { 0, -H / 2, Wb + 0.12, 0.12 }, { -Wb / 2, 0, 0.12, H - 0.12 }, { Wb / 2, 0, 0.12, H - 0.12 } }) do
			part(m, "Frame", Vector3.new(e[3], e[4], 0.14), bcf * CFrame.new(e[1], e[2], 0), rgb(120, 84, 50), M.Wood)
		end
		local g = gui(board, Enum.NormalId.Front, 36, false, 90)
		local colors = { rgb(255, 255, 240), rgb(255, 220, 90), rgb(255, 150, 180), rgb(150, 220, 255) }
		text(g, menu[1], UDim2.fromScale(0.08, 0.05), UDim2.fromScale(0.84, 0.18), colors[2], { font = FONT_ROUND, weight = Enum.FontWeight.Bold })
		for i = 2, #menu do
			text(g, menu[i], UDim2.fromScale(0.08, 0.1 + i * 0.16), UDim2.fromScale(0.84, 0.11), colors[(i % 4) + 1], { font = FONT_ROUND, weight = Enum.FontWeight.Regular })
		end
	end
	part(m, "Hinge", Vector3.new(W + 0.1, 0.1, 0.1), cf * CFrame.new(0, H * math.cos(ang) + 0.02, 0), STEEL, M.Metal)
	m.WorldPivot = cf
	m.Parent = parent
	return m
end

------------------------------------------------------------------ 5. nobori banner flag
function K.nobori(parent, cf, t, rng)
	rng = rng or Random.new()
	local m = Instance.new("Model"); m.Name = "Nobori"
	local poleH, fw, fh = 7.2, 1.5, 5.0
	vcyl(m, "Base", 0.7, 1.0, cf * CFrame.new(0, 0.35, 0), rgb(30, 60, 40), M.Plastic)
	vcyl(m, "Pole", poleH, 0.12, cf * CFrame.new(0, poleH / 2 + 0.5, 0), rgb(220, 220, 222), M.Metal)
	cyl(m, "TopRod", fw + 0.1, 0.08, cf * CFrame.new(-fw / 2, poleH + 0.3, 0), rgb(220, 220, 222), M.Metal)
	local flag = part(m, "Flag", Vector3.new(fw, fh, 0.03), cf * CFrame.new(-fw / 2 - 0.08, poleH + 0.25 - fh / 2, 0) * CFrame.Angles(0, math.rad(rng:NextNumber(-6, 6)), 0), t.color, M.Fabric)
	for i = 0, 5 do
		part(m, "Chichi", Vector3.new(0.18, 0.14, 0.05), cf * CFrame.new(-0.08, poleH + 0.1 - i * (fh / 5.4), 0), WHITE, M.Fabric)
	end
	local light = luminance(t.color) > 0.62
	local ink = light and rgb(200, 20, 30) or WHITE
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local g = gui(flag, face, 22, false, 150)
		local f = frame(g, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), t.color)
		frame(f, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.09), light and rgb(200, 20, 30) or WHITE)
		frame(f, UDim2.fromScale(0, 0.91), UDim2.fromScale(1, 0.09), light and rgb(200, 20, 30) or WHITE)
		local word = (t.cat ~= "" and t.cat) or t.name
		local v = K.vert(word)
		text(f, v, UDim2.fromScale(0.12, 0.12), UDim2.fromScale(0.76, 0.66), ink, { stroke = light and WHITE or t.color:Lerp(DARK, 0.5), st = 2 })
		text(f, K.vert(t.name), UDim2.fromScale(0.3, 0.79), UDim2.fromScale(0.4, 0.11), ink, { weight = Enum.FontWeight.Bold })
	end
	m.WorldPivot = cf
	m.Parent = parent
	return m
end

------------------------------------------------------------------ 6. scrolling LED message strip
local LED_LINES = {
	"いらっしゃいませ ◆ 本日も元気に営業中 ◆ 生ビール一杯目 半額 ◆ ",
	"WELCOME ◆ 深夜2時まで営業 ◆ カラオケ 30分 280円 ◆ ",
	"ご来店ありがとうございます ◆ 宴会予約受付中 ◆ 03-0418-2266 ◆ ",
	"OPEN 24H ◆ 現金・カード・電子マネー使えます ◆ ",
}
function K.ledStrip(parent, cf, w, rng)
	rng = rng or Random.new()
	local m = Instance.new("Model"); m.Name = "LEDStrip"
	part(m, "Housing", Vector3.new(w + 0.2, 0.9, 0.35), cf * CFrame.new(0, 0, -0.175), rgb(28, 28, 30), M.Metal)
	local face = part(m, "Face", Vector3.new(w, 0.7, 0.04), cf * CFrame.new(0, 0, -0.37), rgb(8, 8, 8))
	local g = gui(face, Enum.NormalId.Front, 26, true, 150)
	g.Brightness = 2
	local f = frame(g, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), rgb(6, 6, 6))
	local line = pick(LED_LINES, rng)
	local tl = text(f, line .. line, UDim2.fromScale(0, 0.08), UDim2.fromScale(4, 0.84), rgb(255, 120, 20),
		{ font = "rbxasset://fonts/families/PressStart2P.json", weight = Enum.FontWeight.Regular, xa = Enum.TextXAlignment.Left })
	tl.Name = "Scroll"
	CS:AddTag(tl, "HollowLED")
	m.WorldPivot = cf
	m:SetAttribute("SignType", "screen")
	m.Parent = parent
	return m
end

------------------------------------------------------------------ 7. rooftop billboard (屋上広告塔)
local ADS = {
	{ "夜鳴きソーダ", "のどに、夜風。", "YONAKI SODA", rgb(0, 120, 200) },
	{ "黒鐘ビール", "仕事終わりの一杯に", "KUROGANE BEER", rgb(200, 150, 20) },
	{ "ヨギリダイ不動産", "賃貸・売買  0120-0418-55", "YOGIRIDAI ESTATE", rgb(0, 140, 76) },
	{ "まるはち質店", "ブランド品 高価買取", "MARUHACHI", rgb(214, 32, 44) },
	{ "ホロウ消費者ローン", "ご利用は計画的に", "HOLLOW LOAN", rgb(236, 96, 26) },
	{ "月影カラオケ", "全室 最新機種 完備", "TSUKIKAGE KARAOKE", rgb(118, 52, 150) },
	{ "東都歯科", "痛くない治療を", "TOTO DENTAL", rgb(0, 156, 214) },
}
function K.rooftop(parent, cf, bw, bh, rng)
	rng = rng or Random.new()
	local ad = pick(ADS, rng)
	local m = Instance.new("Model"); m.Name = "RooftopBillboard"
	local lift = 1.6
	local zb = 1.4
	-- lattice frame: posts, rails, cross-bracing behind the face
	local nP = math.max(2, math.floor(bw / 5) + 1)
	for i = 0, nP - 1 do
		local x = -bw / 2 + 0.3 + (bw - 0.6) * i / (nP - 1)
		part(m, "Post", Vector3.new(0.35, bh + lift, 0.35), cf * CFrame.new(x, (bh + lift) / 2, zb), STEEL, M.Metal)
		part(m, "Strut", Vector3.new(0.25, 0.25, 2.6), cf * CFrame.new(x, 1.2, zb + 1.2) * CFrame.Angles(math.rad(35), 0, 0), STEEL, M.Metal)
		if i < nP - 1 then
			local x2 = -bw / 2 + 0.3 + (bw - 0.6) * (i + 1) / (nP - 1)
			local dx, dy = x2 - x, bh
			local len = math.sqrt(dx * dx + dy * dy)
			local cxm = (x + x2) / 2
			part(m, "Brace", Vector3.new(len, 0.16, 0.16), cf * CFrame.new(cxm, lift + bh / 2, zb + 0.05 + (i % 2) * 0.025) * CFrame.Angles(0, 0, math.atan2(dy, dx) * ((i % 2 == 0) and 1 or -1)), STEEL, M.Metal)
		end
	end
	for _, y in ipairs({ lift + 0.2, lift + bh / 2, lift + bh - 0.2 }) do
		part(m, "Rail", Vector3.new(bw, 0.22, 0.22), cf * CFrame.new(0, y, zb - 0.2), STEEL, M.Metal)
	end
	-- face
	local face = part(m, "Face", Vector3.new(bw, bh, 0.25), cf * CFrame.new(0, lift + bh / 2, zb - 0.45), WHITE)
	local g = gui(face, Enum.NormalId.Front, math.clamp(math.floor(400 / bw), 6, 16), true, 0)
	local f = frame(g, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), ad[4])
	lightbox(f, false)
	frame(f, UDim2.fromScale(0, 0.82), UDim2.fromScale(1, 0.18), WHITE)
	text(f, ad[1], UDim2.fromScale(0.05, 0.08), UDim2.fromScale(0.9, 0.5), WHITE, { stroke = ad[4]:Lerp(DARK, 0.5), st = 4 })
	text(f, ad[2], UDim2.fromScale(0.1, 0.6), UDim2.fromScale(0.8, 0.18), rgb(255, 245, 200), { weight = Enum.FontWeight.Bold })
	text(f, ad[3], UDim2.fromScale(0.1, 0.84), UDim2.fromScale(0.8, 0.14), ad[4], { weight = Enum.FontWeight.Heavy })
	part(m, "FaceTrim", Vector3.new(bw + 0.3, 0.25, 0.45), cf * CFrame.new(0, lift + bh + 0.12, zb - 0.45), ALU, M.Metal)
	-- catwalk with grating and handrail in front of the bottom edge
	part(m, "Catwalk", Vector3.new(bw, 0.12, 1.4), cf * CFrame.new(0, lift - 0.2, zb - 1.2), rgb(80, 82, 86), M.DiamondPlate)
	part(m, "Handrail", Vector3.new(bw, 0.1, 0.1), cf * CFrame.new(0, lift + 0.9, zb - 1.85), rgb(200, 200, 60), M.Metal)
	-- floodlights on arms, aimed up at the face
	local nF = math.max(2, math.floor(bw / 7))
	for i = 1, nF do
		local x = -bw / 2 + bw * (i - 0.5) / nF
		part(m, "FloodArm", Vector3.new(0.12, 0.12, 1.4), cf * CFrame.new(x, lift + 0.1, zb - 1.6), STEEL, M.Metal)
		local head = part(m, "Flood", Vector3.new(0.6, 0.35, 0.45), cf * CFrame.new(x, lift + 0.2, zb - 2.3) * CFrame.Angles(math.rad(50), 0, 0), rgb(40, 40, 44), M.Metal)
		local lens = part(m, "Lens", Vector3.new(0.5, 0.05, 0.36), head.CFrame * CFrame.new(0, 0.19, 0), rgb(255, 250, 230), M.Neon)
		CS:AddTag(lens, "HollowNeon")
	end
	local lp = part(m, "Wash", Vector3.new(0.2, 0.2, 0.2), cf * CFrame.new(0, lift + bh / 2, zb - 3), WHITE, M.SmoothPlastic, { Transparency = 1, CanQuery = false })
	local sl = Instance.new("SurfaceLight"); sl.Face = Enum.NormalId.Back; sl.Range = 6; sl.Angle = 80; sl.Brightness = 1; sl.Shadows = false; sl.Parent = lp
	CS:AddTag(sl, "HollowNightLight")
	-- aviation-style red beacon on the top corner
	local bk = part(m, "Beacon", Vector3.new(0.3, 0.3, 0.3), cf * CFrame.new(bw / 2, lift + bh + 0.45, zb - 0.45), rgb(255, 40, 40), M.Neon, { Shape = Enum.PartType.Ball })
	CS:AddTag(bk, "HollowBlink")
	m.WorldPivot = cf
	m:SetAttribute("SignType", "lightbox")
	m.Parent = parent
	return m
end

------------------------------------------------------------------ 8. window lettering (cutting-sheet tenant sign on glass)
-- p: the window band part; face: NormalId facing the street; t tenant
function K.windowLettering(parent, cf, w, h, t)
	local m = Instance.new("Model"); m.Name = "WindowLettering"
	local holder = part(m, "Sheet", Vector3.new(w, h, 0.02), cf * CFrame.new(0, 0, -0.03), WHITE, M.SmoothPlastic, { Transparency = 1, CanQuery = false })
	local g = gui(holder, Enum.NormalId.Front, math.clamp(math.floor(240 / w), 6, 16), false, 160)
	local c = (luminance(t.color) < 0.25) and WHITE or t.color:Lerp(WHITE, 0.15)
	local main = t.name
	if t.cat ~= "" then main = t.cat .. " " .. t.name end
	text(g, main, UDim2.fromScale(0.04, 0.12), UDim2.fromScale(0.92, 0.5), c, { stroke = DARK, st = 1 })
	text(g, (t.floor and (t.floor .. "  ") or "") .. "☎ " .. t.phone, UDim2.fromScale(0.15, 0.66), UDim2.fromScale(0.7, 0.18), WHITE, { weight = Enum.FontWeight.Bold })
	m.WorldPivot = cf
	m.Parent = parent
	return m
end

return K
