-- Note 24 section 8 fixes for the hero-lab test street (S257):
--  1 close the west vista with a T10 entertainment tower; the east end already narrows into the lane
--  3/4 replace the far-side zakkyo with a low T2 shophouse + a coin-lot gap (height contrast + gap)
--  10 treat the exposed side walls (a lit hero ad on the mansion, a faded ghost sign on the bar tower)
--  7 ground: red/white kerb paint and a hatch box at the crossing
local CS = game:GetService("CollectionService")
local S = {}

function S.apply(lab)
	local D = require(game.ServerStorage.HollowDistrict:Clone())
	local F = require(game.ServerStorage.HollowHeroFinish:Clone())
	local old = lab:FindFirstChild("StreetFixes"); if old then old:Destroy() end
	local f = Instance.new("Folder"); f.Name = "StreetFixes"; f.Parent = lab
	local Y = 0.8
	local function part(name, size, cf, col, mat, props)
		local p = Instance.new("Part")
		p.Name = name; p.Size = size; p.CFrame = cf; p.Color = col; p.Material = mat or Enum.Material.SmoothPlastic
		p.Anchored = true; p.CanTouch = false
		if size.Magnitude < 1.5 then p.CastShadow = false; p.CanCollide = false end
		if props then for k, v in pairs(props) do p[k] = v end end
		p.Parent = f
		return p
	end
	local function text(p, face, str, col, bg, font, lit)
		local g = Instance.new("SurfaceGui"); g.Face = face
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; g.PixelsPerStud = 20
		g.LightInfluence = lit and 0 or 1; g.Brightness = lit and 1.3 or 1
		local t = Instance.new("TextLabel"); t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = bg and 0 or 1; if bg then t.BackgroundColor3 = bg end
		t.Text = str; t.TextColor3 = col; t.TextScaled = true; t.Font = font or Enum.Font.GothamBlack
		t.Parent = g; g.Parent = p
		if lit then CS:AddTag(g, "HollowSign") end
		return g, t
	end

	-- 3/4: far-side zakkyo (x -15) -> shophouse + coin lot
	for _, m in ipairs(lab:GetChildren()) do
		if m:IsA("Model") and m.Name == "HeroZakkyo" and math.abs(m.WorldPivot.Position.X + 15) < 0.5 and m.WorldPivot.Position.Z < -1340 then
			m.Parent = game.ServerStorage; m.Name = "_RemovedFarZakkyo" -- parked, not deleted
		end
	end
	local zf = -1350
	D.shophouse(f, CFrame.lookAt(Vector3.new(-25.5, Y, zf), Vector3.new(-25.5, Y, zf + 1)), { width = 9, depth = 12, kind = "bar", name = "大衆酒場 まんぷく", seed = 51 })
	-- coin lot from x -21 to 1
	local lx0, lx1 = -21, 1
	local lcx, lw = (lx0 + lx1) / 2, lx1 - lx0
	part("LotAsphalt", Vector3.new(lw, 0.5, 22), CFrame.new(lcx, Y - 0.25, zf - 11), Color3.fromRGB(58, 58, 60), Enum.Material.Asphalt, { CanCollide = true })
	for k = 0, 4 do
		part("BayLine", Vector3.new(0.3, 0.03, 10), CFrame.new(lx0 + 1 + k * 5, Y + 0.01, zf - 15), Color3.fromRGB(235, 235, 228))
	end
	for k = 0, 3 do
		local bx = lx0 + 3.5 + k * 5
		part("WheelStop", Vector3.new(2.6, 0.35, 0.5), CFrame.new(bx, Y + 0.18, zf - 19), Color3.fromRGB(200, 200, 194), Enum.Material.Concrete)
		part("LockPlate", Vector3.new(1.2, 0.25, 0.9), CFrame.new(bx, Y + 0.12, zf - 13), Color3.fromRGB(220, 180, 40), Enum.Material.Metal)
		text(part("BayNo", Vector3.new(1, 0.03, 1), CFrame.new(bx, Y + 0.02, zf - 9.5), Color3.new(), nil, { Transparency = 1 }), Enum.NormalId.Top, tostring(k + 1), Color3.fromRGB(235, 235, 228), nil, Enum.Font.GothamBold, false)
	end
	part("LotFence", Vector3.new(lw, 3, 0.15), CFrame.new(lcx, Y + 1.5, zf - 21.8), Color3.fromRGB(90, 96, 90), Enum.Material.DiamondPlate, { Transparency = 0.35 })
	part("LotFenceRail", Vector3.new(lw, 0.2, 0.25), CFrame.new(lcx, Y + 3, zf - 21.8), Color3.fromRGB(70, 74, 70), Enum.Material.Metal)
	for k = 1, 6 do
		part("Weeds", Vector3.new(1.4, 0.7, 1), CFrame.new(lx0 + k * 3.4, Y + 0.3, zf - 21.2), Color3.fromRGB(80, 110, 60), Enum.Material.Grass, { Shape = Enum.PartType.Ball })
	end
	-- pay machine + lightbox sign on a pole (lightboxes stay lit by day)
	part("PayMachine", Vector3.new(1.4, 4, 1.2), CFrame.new(lx1 - 2.5, Y + 2, zf - 2.5), Color3.fromRGB(230, 230, 226))
	local scr = part("PayScreen", Vector3.new(0.8, 0.6, 0.05), CFrame.new(lx1 - 2.5, Y + 3.2, zf - 1.87), Color3.fromRGB(80, 200, 255), Enum.Material.Neon)
	part("SignPole", Vector3.new(0.5, 14, 0.5), CFrame.new(lx0 + 1.5, Y + 7, zf - 1), Color3.fromRGB(80, 84, 88), Enum.Material.Metal)
	local lb = part("LotSign", Vector3.new(4.5, 5.5, 1), CFrame.new(lx0 + 1.5, Y + 15.5, zf - 1), Color3.fromRGB(250, 214, 40))
	for _, fc in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		text(lb, fc, "P\n24H\n夜霧台パーク", Color3.fromRGB(20, 40, 120), Color3.fromRGB(250, 214, 40), Enum.Font.GothamBlack, true)
	end
	local sl = Instance.new("SurfaceLight"); sl.Face = Enum.NormalId.Bottom; sl.Range = 12; sl.Brightness = 1; sl.Color = Color3.fromRGB(255, 230, 150); sl.Parent = lb
	CS:AddTag(sl, "HollowNightLight")
	D.vending(f, CFrame.lookAt(Vector3.new(lx0 + 5.5, Y, zf - 1.8), Vector3.new(lx0 + 5.5, Y, zf + 1)), Color3.fromRGB(30, 110, 200), 12)
	-- 10: exposed side walls become facades
	-- mansion side wall (x = 1, facing -x): one big lit hero ad + small frame
	local ad = part("HeroAdBoard", Vector3.new(0.6, 30, 18), CFrame.new(0.6, Y + 42, zf - 12), Color3.fromRGB(20, 20, 24), Enum.Material.Metal)
	text(ad, Enum.NormalId.Left, "夜を、\n歩こう。\n\nYOGIRI\nNIGHT\nLINE", Color3.fromRGB(255, 255, 255), Color3.fromRGB(30, 40, 90), Enum.Font.GothamBlack, true)
	part("HeroAdFrameT", Vector3.new(0.9, 0.6, 18.6), CFrame.new(0.4, Y + 57.2, zf - 12), Color3.fromRGB(60, 62, 66), Enum.Material.Metal)
	part("HeroAdFrameB", Vector3.new(0.9, 0.6, 18.6), CFrame.new(0.4, Y + 26.8, zf - 12), Color3.fromRGB(60, 62, 66), Enum.Material.Metal)
	for k = -1, 1 do
		local lamp = part("AdLamp", Vector3.new(0.6, 0.4, 1), CFrame.new(-1.2, Y + 25.8, zf - 12 + k * 6), Color3.fromRGB(240, 240, 230), Enum.Material.Neon)
		part("AdLampArm", Vector3.new(1.8, 0.15, 0.15), CFrame.new(-0.3, Y + 25.9, zf - 12 + k * 6), Color3.fromRGB(60, 62, 66), Enum.Material.Metal)
		local s = Instance.new("SpotLight"); s.Face = Enum.NormalId.Top; s.Range = 30; s.Angle = 60; s.Brightness = 2; s.Color = Color3.fromRGB(240, 240, 255); s.Parent = lamp
		CS:AddTag(s, "HollowNightLight"); CS:AddTag(lamp, "HollowNeon")
	end
	-- bar tower side wall (x = -30, facing +x) above the shophouse roof: faded painted ghost sign
	local ghost = part("GhostSign", Vector3.new(0.05, 16, 9), CFrame.new(-29.95, Y + 32, zf - 12), Color3.fromRGB(150, 60, 50), Enum.Material.Plaster, { Transparency = 0.55 })
	local _, gt = text(ghost, Enum.NormalId.Right, "金物\nたなか\n商店", Color3.fromRGB(240, 230, 210), nil, Enum.Font.Antique, false)
	gt.TextTransparency = 0.35
	-- a steel fire-escape ladder down the same wall (a way up for ghouls)
	for k = 0, 1 do part("LadderRail", Vector3.new(0.2, 64, 0.2), CFrame.new(-29.7, Y + 32, zf - 20.5 + k * 1.6), Color3.fromRGB(50, 52, 56), Enum.Material.Metal) end
	for k = 0, 62 do part("Rung", Vector3.new(0.12, 0.12, 1.6), CFrame.new(-29.7, Y + 1 + k, zf - 19.7), Color3.fromRGB(50, 52, 56), Enum.Material.Metal) end
	for k = 0, 17 do part("Cage", Vector3.new(0.08, 0.08, 2.4), CFrame.new(-28.6, Y + 10 + k * 3, zf - 19.7), Color3.fromRGB(50, 52, 56), Enum.Material.Metal) end
	task.wait()

	-- 1: close the west vista with an entertainment tower across the road end
	local W = Vector3.new(-80, Y, -1325)
	part("Forecourt", Vector3.new(8.5, 0.5, 30), CFrame.new(-76.2, Y - 0.25, -1325), Color3.fromRGB(150, 140, 130), Enum.Material.Granite, { CanCollide = true })
	for k = -2, 2 do part("Bollard", Vector3.new(0.6, 2.4, 0.6), CFrame.new(-72.6, Y + 1.2, -1325 + k * 5), Color3.fromRGB(70, 72, 76), Enum.Material.Metal) end
	local t10 = D.steppedTower(f, CFrame.lookAt(W, W + Vector3.new(1, 0, 0)), {
		width = 30, depth = 22, tiers = { { 3, 0 }, { 5, 5 } }, seed = 19,
		clad = Color3.fromRGB(64, 58, 66), name = "アミューズ 銀河", ad = "GAME\n銀河", })
	t10.Name = "T10Ginga"
	F.roof(t10, t10.WorldPivot)
	F.edges(t10, t10.WorldPivot, { Color3.fromRGB(255, 80, 200), Color3.fromRGB(80, 220, 255) })
	-- a wide lit screen across the podium (screens stay lit by day)
	local scrn = part("FacadeScreen", Vector3.new(0.4, 9, 22), CFrame.new(-79.6, Y + 17.5, -1325), Color3.fromRGB(10, 10, 14))
	text(scrn, Enum.NormalId.Right, "NEW STAGE  対戦台 入荷", Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 30, 120), Enum.Font.GothamBlack, true)
	local ss = Instance.new("SurfaceLight"); ss.Face = Enum.NormalId.Right; ss.Range = 18; ss.Brightness = 1.2; ss.Color = Color3.fromRGB(255, 80, 180); ss.Parent = scrn
	CS:AddTag(ss, "HollowNightLight")
	task.wait()

	-- 7: kerb paint (red/white blocks) on both kerbs, hatch box at the crossing
	for _, z in ipairs({ -1310.2, -1339.8 }) do
		for x = -70, 70, 4 do
			part("KerbPaint", Vector3.new(2, 0.05, 0.4), CFrame.new(x, Y + 0.02, z), (x / 4) % 2 == 0 and Color3.fromRGB(200, 40, 40) or Color3.fromRGB(235, 235, 228))
		end
	end
	local hx = 10
	part("HatchBorder", Vector3.new(10, 0.03, 0.4), CFrame.new(hx - 9, 0.32, -1316), Color3.fromRGB(240, 200, 40))
	part("HatchBorder", Vector3.new(10, 0.03, 0.4), CFrame.new(hx - 9, 0.32, -1334), Color3.fromRGB(240, 200, 40))
	for k = 0, 7 do
		part("Hatch", Vector3.new(0.35, 0.03, 18), CFrame.new(hx - 13 + k * 1.2, 0.32, -1325) * CFrame.Angles(0, math.rad(35), 0), Color3.fromRGB(240, 200, 40), nil, { Size = Vector3.new(0.35, 0.03, 12) })
	end
	return f
end

return S
