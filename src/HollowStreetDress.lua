-- Street dressing from the Cyberpunk video study (S256, patterns 3 and 7): something overhead in every
-- street (utility poles, sagging cable bundles, a paper-lantern string, a sign gantry) and a designed
-- ground plane (crosswalk, stop line + 止まれ, centre dashes, blue cycle lane, manholes, puddles, litter).
-- S.dress(parent, info) where info = { x0, x1 (street extent along X), zA, zB (road edges), y (road top) }
local CS = game:GetService("CollectionService")
local S = {}

local function part(parent, name, size, cf, col, mat, props)
	local p = Instance.new("Part")
	p.Name = name; p.Size = size; p.CFrame = cf; p.Color = col; p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = true; p.CanCollide = false; p.CanQuery = false; p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
	if props then for k, v in pairs(props) do p[k] = v end end
	p.Parent = parent
	return p
end

-- a sagging cable between two world points (Beam; both attachment axes point down)
local function cable(parent, a, b, sag, width, col)
	local holder = part(parent, "CableAnchor", Vector3.new(0.2, 0.2, 0.2), CFrame.new(a), col, nil, { Transparency = 1 })
	local down = CFrame.Angles(0, 0, -math.pi / 2)
	local A0 = Instance.new("Attachment"); A0.WorldCFrame = CFrame.new(a) * down; A0.Parent = holder
	local A1 = Instance.new("Attachment"); A1.WorldCFrame = CFrame.new(b) * down; A1.Parent = holder
	local bm = Instance.new("Beam")
	bm.Attachment0 = A0; bm.Attachment1 = A1; bm.CurveSize0 = sag; bm.CurveSize1 = -sag
	bm.Width0 = width; bm.Width1 = width; bm.Segments = 12; bm.FaceCamera = true
	bm.Color = ColorSequence.new(col); bm.LightInfluence = 1; bm.Transparency = NumberSequence.new(0)
	bm.Parent = holder
	return holder
end

local function textOn(p, face, str, col, bg, font, bright)
	local g = Instance.new("SurfaceGui")
	g.Face = face; g.LightInfluence = 0; g.Brightness = bright or 1.6
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; g.PixelsPerStud = 30
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = bg and 0 or 1
	if bg then t.BackgroundColor3 = bg end
	t.Text = str; t.TextColor3 = col; t.TextScaled = true; t.Font = font or Enum.Font.GothamBlack
	t.Parent = g; g.Parent = p
	CS:AddTag(g, "HollowSign")
	return g
end

function S.dress(parent, info)
	local f = Instance.new("Folder"); f.Name = "StreetDress"; f.Parent = parent
	local x0, x1, zA, zB, y = info.x0, info.x1, info.zA, info.zB, info.y
	local zc = (zA + zB) / 2
	local W = math.abs(zB - zA)
	local rng = Random.new(info.seed or 7)
	local WIRE = Color3.fromRGB(22, 22, 24)
	local POLE = Color3.fromRGB(150, 148, 142)

	---------------------------------------------------------------- utility poles + cables
	local poles = {}
	for side, z in ipairs({ zA + 1.6, zB - 1.6 }) do
		poles[side] = {}
		for x = x0 + 6, x1 - 6, 34 do
			local px = x + ((side == 2) and 17 or 0)
			if px <= x1 - 4 then
				local h = 26
				local pole = part(f, "UtilityPole", Vector3.new(h, 1.1, 1.1), CFrame.new(px, y + h / 2, z) * CFrame.Angles(0, 0, math.pi / 2), POLE, Enum.Material.Concrete, { Shape = Enum.PartType.Cylinder })
				pole.CanCollide = true; pole.CanQuery = true
				for k, yy in ipairs({ h - 1.2, h - 3.4 }) do
					part(f, "CrossArm", Vector3.new(0.5, 0.4, 5 - k), CFrame.new(px, y + yy, z), Color3.fromRGB(70, 70, 72), Enum.Material.Metal)
					for _, dz in ipairs({ -1.8 + k * 0.5, 0, 1.8 - k * 0.5 }) do
						part(f, "Insulator", Vector3.new(0.3, 0.45, 0.3), CFrame.new(px, y + yy + 0.4, z + dz), Color3.fromRGB(230, 230, 224))
					end
				end
				part(f, "Transformer", Vector3.new(1.6, 2.4, 1.6), CFrame.new(px + 1.2, y + h - 7, z), Color3.fromRGB(120, 124, 128), Enum.Material.Metal, { Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.4, 1.6, 1.6), CFrame = CFrame.new(px + 1.3, y + h - 7, z) * CFrame.Angles(0, 0, math.pi / 2) })
				local plate = part(f, "PolePlate", Vector3.new(0.1, 1.8, 0.7), CFrame.new(px - 0.58, y + 7, z), Color3.fromRGB(250, 250, 245))
				textOn(plate, Enum.NormalId.Left, "夜\n霧\n台\n3", Color3.fromRGB(30, 30, 30), nil, Enum.Font.GothamBold, 1).LightInfluence = 1
				table.insert(poles[side], Vector3.new(px, y + h - 1.2, z))
			end
		end
	end
	-- cables along each side (3 strands at different heights) and a few across the street
	for side = 1, 2 do
		local list = poles[side]
		for i = 1, #list - 1 do
			for k, dy in ipairs({ 0.4, -2.2, -3.0 }) do
				local a = list[i] + Vector3.new(0, dy, -1.4 + k * 0.9)
				local b = list[i + 1] + Vector3.new(0, dy, -1.4 + k * 0.9)
				cable(f, a, b, 2 + k * 0.6, (k == 1) and 0.18 or 0.12, WIRE)
			end
		end
	end
	for i = 1, math.min(#poles[1], #poles[2]) do
		if i % 2 == 1 then cable(f, poles[1][i] + Vector3.new(0, -2.2, 0), poles[2][i] + Vector3.new(0, -2.2, 0), 3, 0.12, WIRE) end
	end

	---------------------------------------------------------------- paper-lantern string across the street
	if #poles[1] >= 2 and #poles[2] >= 2 then
		local a = poles[1][2] + Vector3.new(0, -9, 0)
		local b = poles[2][2] + Vector3.new(0, -9, 0)
		local sag = 2.2
		cable(f, a, b, sag * 1.33, 0.08, WIRE)
		local n = 11
		for k = 1, n do
			local t = k / (n + 1)
			local p = a:Lerp(b, t) - Vector3.new(0, 4 * sag * t * (1 - t), 0)
			local red = (k % 2 == 1)
			local l = part(f, "StringLantern", Vector3.new(0.9, 0.9, 0.9), CFrame.new(p - Vector3.new(0, 0.7, 0)),
				red and Color3.fromRGB(230, 60, 40) or Color3.fromRGB(255, 236, 200), Enum.Material.Neon, { Shape = Enum.PartType.Ball })
			CS:AddTag(l, "HollowNeon")
			if k == 3 or k == n - 2 then
				local pl = Instance.new("PointLight"); pl.Color = Color3.fromRGB(255, 150, 110); pl.Range = 10; pl.Brightness = 1; pl.Parent = l
				CS:AddTag(pl, "HollowNightLight")
			end
		end
	end

	---------------------------------------------------------------- sign gantry over the road
	local gx = info.gantryX or (x0 + 10)
	for _, z in ipairs({ zA + 0.8, zB - 0.8 }) do
		part(f, "GantryPost", Vector3.new(0.9, 21, 0.9), CFrame.new(gx, y + 10.5, z), Color3.fromRGB(70, 74, 80), Enum.Material.Metal, { CanCollide = true, CanQuery = true })
	end
	part(f, "GantryBeam", Vector3.new(0.8, 0.8, W - 1.2), CFrame.new(gx, y + 20.6, zc), Color3.fromRGB(70, 74, 80), Enum.Material.Metal)
	part(f, "GantryBeam", Vector3.new(0.5, 0.5, W - 1.2), CFrame.new(gx, y + 16.4, zc), Color3.fromRGB(70, 74, 80), Enum.Material.Metal)
	local board = part(f, "GantrySign", Vector3.new(0.5, 3.8, 15), CFrame.new(gx, y + 18.5, zc), Color3.fromRGB(20, 70, 140), Enum.Material.SmoothPlastic)
	for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
		textOn(board, face, "夜霧台中央通り  →  駅前 0.4km", Color3.fromRGB(255, 255, 255), Color3.fromRGB(20, 70, 140), Enum.Font.GothamBold, 1.3)
	end
	local gl = Instance.new("SurfaceLight"); gl.Face = Enum.NormalId.Bottom; gl.Range = 10; gl.Brightness = 0.8; gl.Angle = 120
	gl.Color = Color3.fromRGB(200, 220, 255); gl.Parent = board; CS:AddTag(gl, "HollowNightLight")

	---------------------------------------------------------------- ground plane
	local ty = y + 0.02
	local WHITE = Color3.fromRGB(232, 232, 226)
	-- crosswalk (stripes run along the traffic direction) near the gantry
	local cx = gx + 9
	for z = zA + 1.6, zB - 1.6, 2.6 do
		part(f, "Zebra", Vector3.new(7, 0.03, 1.3), CFrame.new(cx, ty, z), WHITE, Enum.Material.SmoothPlastic)
	end
	-- stop lines + 止まれ on the approach lanes
	for _, s in ipairs({ { cx + 6, zc + W / 4, -1 }, { cx - 6, zc - W / 4, 1 } }) do
		part(f, "StopLine", Vector3.new(0.9, 0.03, W / 2 - 1), CFrame.new(s[1], ty, s[2]), WHITE)
		local word = part(f, "RoadWord", Vector3.new(6, 0.03, 4), CFrame.new(s[1] + s[3] * -5, ty, s[2]) * CFrame.Angles(0, (s[3] > 0) and math.pi / 2 or -math.pi / 2, 0), WHITE, nil, { Transparency = 1 })
		local g = textOn(word, Enum.NormalId.Top, "止まれ", WHITE, nil, Enum.Font.GothamBlack, 1)
		g.LightInfluence = 1
		CS:RemoveTag(g, "HollowSign")
	end
	-- centre dashes
	for x = x0 + 2, x1 - 4, 8 do
		if math.abs(x - cx) > 8 then part(f, "CentreDash", Vector3.new(4.5, 0.03, 0.4), CFrame.new(x, ty, zc), WHITE) end
	end
	-- blue cycle lanes along both kerbs (Tokyo bicycle navigation lanes) with white chevrons
	for _, z in ipairs({ zA + 2.2, zB - 2.2 }) do
		part(f, "CycleLane", Vector3.new(x1 - x0, 0.025, 1.8), CFrame.new((x0 + x1) / 2, ty - 0.004, z), Color3.fromRGB(40, 110, 180))
		for x = x0 + 6, x1 - 6, 14 do
			part(f, "Chevron", Vector3.new(1.6, 0.03, 0.25), CFrame.new(x, ty + 0.002, z + 0.35) * CFrame.Angles(0, math.rad(30), 0), WHITE)
			part(f, "Chevron", Vector3.new(1.6, 0.03, 0.25), CFrame.new(x, ty + 0.002, z - 0.35) * CFrame.Angles(0, math.rad(-30), 0), WHITE)
		end
	end
	-- manholes, puddles, litter, skid marks
	for k = 1, 4 do
		local mx = x0 + 10 + (k - 1) * (x1 - x0 - 20) / 3
		part(f, "Manhole", Vector3.new(0.06, 2.4, 2.4), CFrame.new(mx, ty, zc + rng:NextNumber(-5, 5)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(46, 44, 42), Enum.Material.DiamondPlate, { Shape = Enum.PartType.Cylinder })
	end
	for k = 1, 7 do
		local px = rng:NextNumber(x0 + 4, x1 - 4)
		local pz = (rng:NextNumber() < 0.5) and rng:NextNumber(zA + 3.5, zA + 6) or rng:NextNumber(zB - 6, zB - 3.5)
		local w = rng:NextNumber(1.5, 4)
		part(f, "Puddle", Vector3.new(0.02, w, w * rng:NextNumber(0.5, 0.9)), CFrame.new(px, ty + 0.004, pz) * CFrame.Angles(0, rng:NextNumber(0, 3), math.pi / 2),
			Color3.fromRGB(14, 16, 20), Enum.Material.Glass, { Shape = Enum.PartType.Cylinder, Transparency = 0.35, Reflectance = 0.5 })
	end
	for k = 1, 6 do
		local px = rng:NextNumber(x0 + 4, x1 - 4)
		part(f, "Skid", Vector3.new(rng:NextNumber(4, 9), 0.02, 0.35), CFrame.new(px, ty + 0.003, zc + rng:NextNumber(-W / 3, W / 3)) * CFrame.Angles(0, rng:NextNumber(-0.15, 0.15), 0),
			Color3.fromRGB(16, 16, 18), nil, { Transparency = 0.6 })
	end
	local litterCols = { Color3.fromRGB(240, 240, 236), Color3.fromRGB(200, 60, 50), Color3.fromRGB(60, 120, 200), Color3.fromRGB(230, 200, 60) }
	for k = 1, 18 do
		local px = rng:NextNumber(x0 + 2, x1 - 2)
		local pz = (rng:NextNumber() < 0.5) and (zA + rng:NextNumber(0.4, 1.2)) or (zB - rng:NextNumber(0.4, 1.2))
		part(f, "Litter", Vector3.new(rng:NextNumber(0.3, 0.7), 0.06, rng:NextNumber(0.3, 0.6)), CFrame.new(px, ty + 0.03, pz) * CFrame.Angles(0, rng:NextNumber(0, 3), 0),
			litterCols[rng:NextInteger(1, #litterCols)])
	end
	return f
end

return S
