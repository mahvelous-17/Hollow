-- Test district east of the hero-lab street (Workspace._HeroLab.District).
-- Sequence a player walks: wide road -> threshold + gate -> 12-stud lane of old shophouses ->
-- lane ends on a tobacco shop + tree (deflection) -> lane bends left -> stair with a landing ->
-- raised plaza with a big tree, benches and a view rail -> stepped tower closing the view.
-- Side branch: a 5-stud cobbled alley of bars and houses that ends at a small shrine (reward).
local L = {}

function L.build(lab)
	local D = require(game.ServerStorage.HollowDistrict:Clone())
	local F = require(game.ServerStorage.HollowHeroFinish:Clone())
	local CS = game:GetService("CollectionService")
	local old = lab:FindFirstChild("District"); if old then old:Destroy() end
	local dist = Instance.new("Folder"); dist.Name = "District"; dist.Parent = lab
	local Y = 0.8
	local function face(pos, dir) return CFrame.lookAt(pos, pos + dir) end
	local function part(name, size, cf, col, mat, props)
		local p = Instance.new("Part")
		p.Name = name; p.Size = size; p.CFrame = cf; p.Color = col; p.Material = mat or Enum.Material.SmoothPlastic
		p.Anchored = true; p.CanTouch = false
		if props then for k, v in pairs(props) do p[k] = v end end
		p.Parent = dist
		return p
	end

	-- paths
	D.lane(dist, Vector3.new(74, Y, -1341), Vector3.new(74, Y, -1309), 4, Y, { name = "Threshold", color = Color3.fromRGB(150, 146, 140), material = Enum.Material.Granite })
	D.lane(dist, Vector3.new(76, Y, -1325), Vector3.new(97, Y, -1325), 12, Y, { name = "LaneA" })
	local d = Vector3.new(0.819, 0, -0.574).Unit
	local b0 = Vector3.new(96, Y, -1325)
	local b1 = b0 + d * 20
	D.lane(dist, b0, b1, 10, Y, { name = "LaneB", color = Color3.fromRGB(128, 120, 114) })
	part("BendPaving", Vector3.new(0.5, 15, 15), CFrame.new(97, Y - 0.24, -1326) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(156, 150, 142), Enum.Material.Granite, { Shape = Enum.PartType.Cylinder })
	D.lane(dist, Vector3.new(88, Y, -1319), Vector3.new(88, Y, -1283), 5, Y, { name = "Alley", color = Color3.fromRGB(112, 108, 104), material = Enum.Material.Cobblestone })

	-- gate over the lane entrance (threshold: you know you have entered somewhere)
	for sx = -1, 1, 2 do
		part("GatePost", Vector3.new(0.8, 14, 0.8), CFrame.new(76.5, Y + 7, -1325 + sx * 6.3), Color3.fromRGB(70, 74, 80), Enum.Material.Metal)
	end
	local gs = part("GateSign", Vector3.new(0.5, 2.6, 11.5), CFrame.new(76.5, Y + 12.6, -1325), Color3.fromRGB(30, 30, 34), Enum.Material.Metal)
	for _, faceId in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
		local g = Instance.new("SurfaceGui"); g.Face = faceId; g.LightInfluence = 0; g.Brightness = 1.3
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; g.PixelsPerStud = 40
		local t = Instance.new("TextLabel"); t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = 1
		t.Text = "よぎり通り"; t.TextScaled = true; t.Font = Enum.Font.Antique; t.TextColor3 = Color3.fromRGB(255, 226, 170); t.Parent = g
		g.Parent = gs; CS:AddTag(g, "HollowSign")
	end
	local gl = part("GateEdge", Vector3.new(0.15, 0.15, 11.5), CFrame.new(76.2, Y + 11.2, -1325), Color3.fromRGB(255, 190, 120), Enum.Material.Neon)
	CS:AddTag(gl, "HollowNeon")
	task.wait()

	-- lane A
	D.shophouse(dist, face(Vector3.new(79, Y, -1331), Vector3.new(0, 0, 1)), { width = 9, kind = "soba", seed = 21 })
	D.shophouse(dist, face(Vector3.new(88.5, Y, -1331), Vector3.new(0, 0, 1)), { width = 9, kind = "sake", roof = "tin", siding = "board", seed = 22 })
	D.shophouse(dist, face(Vector3.new(80, Y, -1319), Vector3.new(0, 0, -1)), { width = 10, kind = "kissa", seed = 23 })
	D.shophouse(dist, face(Vector3.new(95.5, Y, -1319), Vector3.new(0, 0, -1)), { width = 9, kind = "closed", roof = "tin", seed = 24 })
	D.shophouse(dist, face(Vector3.new(105, Y, -1321), Vector3.new(-1, 0, 0)), { width = 8, kind = "tobacco", seed = 25 })
	D.tree(dist, Vector3.new(104, Y, -1314.5), 0.9, 4)
	task.wait()

	-- alley
	D.shophouse(dist, face(Vector3.new(85.5, Y, -1305.5), Vector3.new(1, 0, 0)), { width = 7, depth = 9, kind = "bar", seed = 31 })
	D.shophouse(dist, face(Vector3.new(85.5, Y, -1297.5), Vector3.new(1, 0, 0)), { width = 8, depth = 9, kind = "house", siding = "board", seed = 32 })
	D.shophouse(dist, face(Vector3.new(90.5, Y, -1307), Vector3.new(-1, 0, 0)), { width = 8, depth = 9, kind = "bar", name = "立呑み ほたる", roof = "tin", seed = 33 })
	D.shophouse(dist, face(Vector3.new(90.5, Y, -1298.5), Vector3.new(-1, 0, 0)), { width = 8, depth = 9, kind = "house", seed = 34 })
	D.hokora(dist, face(Vector3.new(88, Y, -1286.5), Vector3.new(0, 0, -1)))
	D.tree(dist, Vector3.new(84, Y, -1283), 0.8, 7)
	D.tree(dist, Vector3.new(92.5, Y, -1284), 0.7, 8)
	-- lantern string zig-zagging over the alley
	for k = 0, 4 do
		local z = -1316 + k * 6
		local a = Instance.new("Attachment"); local b = Instance.new("Attachment")
		local h = part("WireAnchor", Vector3.new(0.2, 0.2, 0.2), CFrame.new(88, Y + 13, z), Color3.new(), nil, { Transparency = 1, CanCollide = false, CanQuery = false })
		a.Parent = h; b.Parent = h
		a.WorldPosition = Vector3.new(85.8, Y + 13.5, z); b.WorldPosition = Vector3.new(90.2, Y + 13.5, z + 3)
		local bm = Instance.new("Beam"); bm.Attachment0 = a; bm.Attachment1 = b; bm.Width0 = 0.06; bm.Width1 = 0.06
		bm.FaceCamera = true; bm.Color = ColorSequence.new(Color3.fromRGB(20, 20, 20)); bm.Parent = h
		for j = 1, 2 do
			local p = a.WorldPosition:Lerp(b.WorldPosition, j / 3) - Vector3.new(0, 1.2, 0)
			local l = part("AlleyLantern", Vector3.new(1.1, 0.8, 0.8), CFrame.new(p) * CFrame.Angles(0, 0, math.pi / 2), (j + k) % 2 == 0 and Color3.fromRGB(210, 60, 40) or Color3.fromRGB(236, 200, 150), Enum.Material.Neon, { Shape = Enum.PartType.Cylinder, Transparency = 0.2, CanCollide = false, CastShadow = false })
			CS:AddTag(l, "HollowNeon")
			if k % 2 == 0 and j == 1 then
				local pl = Instance.new("PointLight"); pl.Range = 10; pl.Brightness = 0.8; pl.Color = Color3.fromRGB(255, 160, 110); pl.Parent = l
				CS:AddTag(pl, "HollowNightLight")
			end
		end
	end
	task.wait()

	-- lane B
	local nl = Vector3.new(-0.574, 0, -0.819)
	D.shophouse(dist, face(b0 + d * 5 + nl * 5, -nl), { width = 9, kind = "sento", name = "ゆ 梅の湯", seed = 41 })
	D.shophouse(dist, face(b0 + d * 14.5 + nl * 5, -nl), { width = 9, kind = "house", roof = "tin", seed = 42 })
	local nr = -nl
	D.vending(dist, face(b0 + d * 6 + nr * 4.6, -nr), Color3.fromRGB(220, 40, 40), 3)
	D.vending(dist, face(b0 + d * 9.6 + nr * 4.6, -nr), Color3.fromRGB(235, 235, 230), 4)
	D.tree(dist, b0 + d * 15 + nr * 7, 1, 9)
	D.lamp(dist, b0 + d * 2 + nl * 4.2)
	D.lamp(dist, b0 + d * 18 + nr * 4.2)
	task.wait()

	-- stair + plaza
	local rot = CFrame.lookAt(Vector3.zero, d).Rotation
	local _, top = D.stair(dist, b1, rot, 8, 7.2, 12)
	local topPos = top.Position
	local pcf = CFrame.lookAt(topPos, topPos + d)
	part("PlazaBase", Vector3.new(34, topPos.Y + 0.1, 52), pcf * CFrame.new(0, -(topPos.Y + 0.1) / 2, -26), Color3.fromRGB(132, 128, 120), Enum.Material.Cobblestone)
	part("PlazaPaving", Vector3.new(34, 0.2, 52), pcf * CFrame.new(0, 0.1, -26), Color3.fromRGB(176, 170, 160), Enum.Material.Granite)
	for _, sx in ipairs({ -1, 1 }) do
		part("PlazaRail", Vector3.new(12.5, 0.2, 0.2), pcf * CFrame.new(sx * 10.75, 3.4, -0.3), Color3.fromRGB(60, 64, 68), Enum.Material.Metal)
		part("PlazaParapet", Vector3.new(12.5, 1.2, 0.6), pcf * CFrame.new(sx * 10.75, 0.6, -0.3), Color3.fromRGB(160, 156, 148), Enum.Material.Granite)
		for k = 0, 5 do part("RailPost", Vector3.new(0.15, 2.2, 0.15), pcf * CFrame.new(sx * (5 + k * 2.3), 2.3, -0.3), Color3.fromRGB(60, 64, 68), Enum.Material.Metal) end
	end
	D.tree(dist, (pcf * CFrame.new(-9, 0, -10)).Position, 1.3, 11)
	D.bench(dist, pcf * CFrame.new(-9, 0, -4) * CFrame.Angles(0, math.pi, 0))
	D.bench(dist, pcf * CFrame.new(-9, 0, -16))
	D.lamp(dist, (pcf * CFrame.new(10, 0, -8)).Position)
	D.lamp(dist, (pcf * CFrame.new(-14, 0, -24)).Position)
	D.vending(dist, pcf * CFrame.new(14, 0, -18) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(40, 90, 170), 6)
	task.wait()

	-- landmark tower closing the view up the stair
	local T = (pcf * CFrame.new(0, 0, -30)).Position
	local tower = D.steppedTower(dist, CFrame.lookAt(T, T - d), { width = 24, depth = 20, tiers = { { 5, 0 }, { 3, 4 }, { 3, 8 } }, seed = 7 })
	F.roof(tower, tower.WorldPivot)
	F.edges(tower, tower.WorldPivot, { Color3.fromRGB(255, 190, 120), Color3.fromRGB(255, 190, 120) })
	return dist
end

return L
