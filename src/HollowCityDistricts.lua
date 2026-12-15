-- HollowCityDistricts: lays out the four districts of Yogiridai on the block grid.
local B = require(game.ServerStorage.HollowCityBuilder:Clone())
local P, rgb = B.part, B.rgb
local NEON = Enum.Material.Neon
local D = {}

local function roadSW(list, edge, side)
	for _, r in ipairs(list) do
		if math.abs(r[1] + side * r[2] / 2 - edge) < 0.5 then return B.sw(r[2]) end
	end
	return 8
end

-- walk an edge from a to b placing random widths, skipping gap ranges
local function walk(a, b, rng, wmin, wmax, gaps, fn)
	local x, n = a, 0
	while x < b - 4 do
		local inGap
		if gaps then for _, g in ipairs(gaps) do if x >= g[1] - 0.01 and x < g[2] then inGap = g end end end
		if inGap then
			x = inGap[2]
		else
			local limit = b
			if gaps then for _, g in ipairs(gaps) do if g[1] > x and g[1] < limit then limit = g[1] end end end
			local w = rng:NextInteger(wmin, wmax)
			if x + w > limit then w = limit - x end
			if limit - (x + w) < wmin then w = limit - x end
			if w >= 4 then fn(x, w, x == a, x + w >= b - 0.01) end
			x = x + w
			n += 1
			if n % 4 == 0 then task.wait() end
		end
	end
end
D.walk = walk

local function fl(o, a, b, rng)
	return math.max(2, math.floor(rng:NextInteger(a, b) * (o.scale or 1) + 0.5))
end

D.cfg = {
	ent = { depth = 34, wmin = 12, wmax = 24 },
	office = { depth = 40, wmin = 26, wmax = 46 },
	commercial = { depth = 32, wmin = 14, wmax = 28 },
	residential = { depth = 28, wmin = 16, wmax = 28 },
}

D.makers = {
	ent = function(F, o, rng)
		o.rng = rng; o.floors = fl(o, 4, 11, rng)
		o.signs = true; o.vsign = 0.75; o.floorSigns = 0.45; o.billboard = 0.35; o.litChance = 0.55
		B.building(F, o)
	end,
	office = function(F, o, rng)
		o.rng = rng; o.floors = fl(o, 7, 16, rng)
		o.vsign = 0.08; o.billboard = 0.12; o.litChance = 0.45; o.shopChance = 0.6
		if rng:NextNumber() < 0.4 then o.mat = Enum.Material.Glass; o.color = rgb(52, 60, 72); o.refl = 0.1 end
		B.building(F, o)
	end,
	commercial = function(F, o, rng)
		o.rng = rng
		if rng:NextNumber() < 0.3 then
			o.floors = fl(o, 5, 9, rng); o.balconies = true; o.shopChance = 0.5
		else
			o.floors = fl(o, 3, 8, rng); o.signs = true; o.vsign = 0.45; o.floorSigns = 0.25; o.billboard = 0.2; o.litChance = 0.4
		end
		B.building(F, o)
	end,
	residential = function(F, o, rng)
		o.rng = rng
		if rng:NextNumber() < 0.6 then
			o.floors = fl(o, 3, 6, rng); o.balconies = true; o.shopChance = 0.35; o.litChance = 0.3; o.gf = 12; o.fh = 10
		else
			o.floors = fl(o, 2, 4, rng); o.signs = true; o.vsign = 0.2; o.litChance = 0.3
		end
		B.building(F, o)
	end,
}

function D.perimeter(F, X0, X1, Z0, Z1, cfg, rng)
	local Dp = cfg.depth
	local gaps = cfg.gaps or {}
	for _, e in ipairs({ { Z1, 1, "N" }, { Z0, -1, "S" } }) do
		walk(X0, X1, rng, cfg.wmin, cfg.wmax, gaps[e[3]], function(x, w, first, last)
			local d = Dp - rng:NextInteger(0, 6)
			cfg.make(F, { x = x + w / 2, z = e[1] - e[2] * d / 2, w = w - 0.6, d = d, facing = Vector3.new(0, 0, e[2]), exposed = first or last }, rng)
		end)
	end
	for _, e in ipairs({ { X1, 1, "E" }, { X0, -1, "W" } }) do
		walk(Z0 + Dp, Z1 - Dp, rng, cfg.wmin, cfg.wmax, gaps[e[3]], function(z, w)
			local d = Dp - rng:NextInteger(0, 6)
			cfg.make(F, { x = e[1] - e[2] * d / 2, z = z + w / 2, w = w - 0.6, d = d, facing = Vector3.new(e[2], 0, 0) }, rng)
		end)
	end
end

-- Interiors -------------------------------------------------------------------
-- yokocho: tight drinking alleys of two-storey shacks with red lanterns
function D.yokocho(F, ix0, ix1, iz0, iz1, X0, rng)
	local alleys = {}
	local z = iz0
	while z + 26 <= iz1 + 0.01 do
		table.insert(alleys, { z + 8, z + 18 })
		for _, row in ipairs({ { z + 4, 1 }, { z + 22, -1 } }) do
			walk(ix0, ix1, rng, 7, 11, nil, function(x, w)
				local m = B.building(F, { x = x + w / 2, z = row[1], w = w - 0.4, d = 8, facing = Vector3.new(0, 0, row[2]), floors = 2, gf = 10, fh = 9,
					signs = true, shopChance = 0.9, litChance = 0.6, back = false, awning = false, rng = rng, name = "YokochoBar" })
				for _, dx in ipairs({ -w / 2 + 1.6, w / 2 - 1.6 }) do
					if rng:NextNumber() < 0.75 then
						local lp = Vector3.new(x + w / 2 + dx, B.SIDEWALK_TOP + 8.6, row[1] + row[2] * 4.9)
						P(m, Vector3.new(1.7, 1.3, 1.3), CFrame.new(lp) * CFrame.Angles(0, 0, math.rad(90)), rgb(205, 46, 30), NEON, { deco = true, shape = Enum.PartType.Cylinder })
					end
				end
			end)
		end
		z = z + 26
	end
	for _, a in ipairs(alleys) do
		local zc = (a[1] + a[2]) / 2
		P(F, Vector3.new(ix1 - X0 + 2, 0.1, 10), Vector3.new((X0 + ix1) / 2, B.SIDEWALK_TOP + 0.03, zc), rgb(66, 62, 60), Enum.Material.Cobblestone, { deco = true, name = "AlleyPaving" })
		-- string of paper lanterns overhead
		for x = ix0 + 3, ix1 - 3, 7 do
			local lan = P(F, Vector3.new(0.9, 0.8, 0.8), CFrame.new(x, B.SIDEWALK_TOP + 13, zc) * CFrame.Angles(0, 0, math.rad(90)), rgb(190, 108, 52), NEON, { deco = true, shape = Enum.PartType.Cylinder })
			if (x - ix0) % 21 < 7 then
				local pl = Instance.new("PointLight"); pl.Range = 18; pl.Brightness = 1.2; pl.Color = rgb(255, 170, 110); pl.Shadows = false; pl.Parent = lan
			end
		end
		P(F, Vector3.new(ix1 - ix0, 0.12, 0.12), Vector3.new((ix0 + ix1) / 2, B.SIDEWALK_TOP + 13.7, zc), rgb(20, 20, 20), Enum.Material.SmoothPlastic, { deco = true })
		-- entrance gate sign on the avenue side
		local gx = X0 + 1
		local gm = Instance.new("Model"); gm.Name = "YokochoGate"
		P(gm, Vector3.new(0.8, 16, 0.8), Vector3.new(gx, B.SIDEWALK_TOP + 8, a[1] + 0.4), rgb(30, 30, 30), Enum.Material.Metal)
		P(gm, Vector3.new(0.8, 16, 0.8), Vector3.new(gx, B.SIDEWALK_TOP + 8, a[2] - 0.4), rgb(30, 30, 30), Enum.Material.Metal)
		local s = P(gm, Vector3.new(0.6, 3, a[2] - a[1] + 0.8), Vector3.new(gx, B.SIDEWALK_TOP + 17.3, zc), rgb(20, 20, 20), Enum.Material.SmoothPlastic, { deco = true })
		B.text(s, Enum.NormalId.Left, "夜霧横丁", rgb(255, 60, 40), rgb(255, 240, 220), 14)
		B.text(s, Enum.NormalId.Right, "夜霧横丁", rgb(255, 60, 40), rgb(255, 240, 220), 14)
		gm.Parent = F
	end
	local gaps = {}
	for _, a in ipairs(alleys) do table.insert(gaps, { a[1] - 0.5, a[2] + 0.5 }) end
	return { W = gaps, E = gaps }
end

-- shotengai: covered shopping street running north-south through the block
function D.shotengai(F, X0, X1, Z0, Z1, iz0, iz1, rng)
	local ax = math.floor((X0 + X1) / 2)
	local hw = 9
	local zc, len = (Z0 + Z1) / 2, Z1 - Z0
	local SF = B.folder("Shotengai", F)
	P(SF, Vector3.new(2 * hw, 0.1, len + 16), Vector3.new(ax, B.SIDEWALK_TOP + 0.03, zc), rgb(132, 124, 116), Enum.Material.Pavement, { deco = true })
	for _, side in ipairs({ -1, 1 }) do
		walk(iz0, iz1, rng, 10, 16, nil, function(z, w)
			B.building(SF, { x = ax + side * (hw + 8), z = z + w / 2, w = w - 0.4, d = 16, facing = Vector3.new(-side, 0, 0),
				floors = rng:NextInteger(2, 3), signs = true, shopChance = 0.88, litChance = 0.5, floorSigns = 0.3, back = false, rng = rng, name = "ArcadeShop" })
		end)
	end
	local y0 = B.SIDEWALK_TOP
	local slope = math.atan2(5, hw + 0.5)
	local pl = math.sqrt((hw + 0.5) ^ 2 + 25)
	local roof = Instance.new("Model"); roof.Name = "ArcadeRoof"
	for _, side in ipairs({ -1, 1 }) do
		P(roof, Vector3.new(pl, 0.3, len + 8), CFrame.new(ax + side * (hw + 0.5) / 2, y0 + 32.5, zc) * CFrame.Angles(0, 0, -side * slope),
			rgb(190, 200, 212), Enum.Material.Glass, { t = 0.55, deco = true })
	end
	P(roof, Vector3.new(0.8, 0.4, len + 8), Vector3.new(ax, y0 + 34.6, zc), rgb(255, 228, 186), NEON, { deco = true })
	for z = Z0 - 4, Z1 + 4, 12 do
		for _, side in ipairs({ -1, 1 }) do
			P(roof, Vector3.new(pl, 0.6, 0.6), CFrame.new(ax + side * (hw + 0.5) / 2, y0 + 32.2, z) * CFrame.Angles(0, 0, -side * slope), rgb(70, 72, 76), Enum.Material.Metal, { deco = true })
		end
	end
	local k = 0
	for z = Z0 + 6, Z1 - 6, 24 do
		k += 1
		local c = (k % 2 == 0) and rgb(220, 40, 50) or rgb(240, 236, 226)
		local s = P(roof, Vector3.new(3, 6, 0.2), Vector3.new(ax + ((k % 2 == 0) and -4 or 4), y0 + 25, z), c, Enum.Material.Fabric, { deco = true })
		B.text(s, Enum.NormalId.Front, B.vert("夜霧台"), c, B.fgFor(c), 10)
		B.text(s, Enum.NormalId.Back, B.vert("夜霧台"), c, B.fgFor(c), 10)
		local lamp = P(roof, Vector3.new(1.2, 0.4, 1.2), Vector3.new(ax, y0 + 33.8, z), rgb(255, 228, 186), NEON, { deco = true })
		if k % 2 == 1 then
			local l = Instance.new("PointLight"); l.Range = 26; l.Brightness = 1.4; l.Color = rgb(255, 226, 190); l.Shadows = false; l.Parent = lamp
		end
	end
	for _, gz in ipairs({ Z0 - 3, Z1 + 3 }) do
		P(roof, Vector3.new(1.2, 36, 1.2), Vector3.new(ax - hw - 1, y0 + 18, gz), rgb(60, 60, 64), Enum.Material.Metal)
		P(roof, Vector3.new(1.2, 36, 1.2), Vector3.new(ax + hw + 1, y0 + 18, gz), rgb(60, 60, 64), Enum.Material.Metal)
		local s = P(roof, Vector3.new(2 * hw + 4, 5, 1.2), Vector3.new(ax, y0 + 30, gz), rgb(18, 18, 20), Enum.Material.SmoothPlastic, { deco = true })
		B.text(s, Enum.NormalId.Front, "夜霧台商店街  YOGIRIDAI", rgb(30, 30, 36), rgb(255, 214, 90), 12)
		B.text(s, Enum.NormalId.Back, "夜霧台商店街  YOGIRIDAI", rgb(30, 30, 36), rgb(255, 214, 90), 12)
	end
	roof.Parent = SF
	local g = { { ax - hw - 0.5, ax + hw + 0.5 } }
	return { N = g, S = g }
end

-- low-rise housing with narrow lanes, utility poles and sagging wires
function D.houses(F, ix0, ix1, iz0, iz1, X0, X1, rng)
	local lanes = {}
	local z = iz0
	while z + 36 <= iz1 + 0.01 do
		table.insert(lanes, { z + 14, z + 22 })
		for _, row in ipairs({ { z + 7, 1 }, { z + 29, -1 } }) do
			walk(ix0, ix1, rng, 14, 20, nil, function(x, w)
				B.house(F, { x = x + w / 2, z = row[1], w = w - 1.6, d = 12, facing = Vector3.new(0, 0, row[2]), floors = (rng:NextNumber() < 0.85) and 2 or 3, rng = rng })
			end)
		end
		z = z + 36
	end
	for _, l in ipairs(lanes) do
		local zc = (l[1] + l[2]) / 2
		P(F, Vector3.new(X1 - X0, 0.1, 8), Vector3.new((X0 + X1) / 2, B.SIDEWALK_TOP + 0.03, zc), rgb(56, 57, 60), Enum.Material.Asphalt, { deco = true, name = "Lane" })
		P(F, Vector3.new(X1 - X0, 0.12, 0.35), Vector3.new((X0 + X1) / 2, B.SIDEWALK_TOP + 0.04, l[1] + 0.6), rgb(200, 200, 196), Enum.Material.SmoothPlastic, { deco = true })
		P(F, Vector3.new(X1 - X0, 0.12, 0.35), Vector3.new((X0 + X1) / 2, B.SIDEWALK_TOP + 0.04, l[2] - 0.6), rgb(200, 200, 196), Enum.Material.SmoothPlastic, { deco = true })
		local prev
		for x = X0 + 6, X1 - 6, 30 do
			local atts = B.upole(F, Vector3.new(x, B.SIDEWALK_TOP, l[1] + 0.2), Vector3.new(1, 0, 0))
			if prev then for i = 1, 3 do B.wire(prev[i], atts[i], 2 + i * 0.4) end end
			prev = atts
		end
		local vx = rng:NextNumber(ix0 + 10, ix1 - 10)
		B.vending(F, CFrame.lookAt(Vector3.new(vx, B.SIDEWALK_TOP, l[2] + 1.6), Vector3.new(vx, B.SIDEWALK_TOP, l[2] - 5)), true)
		B.vending(F, CFrame.lookAt(Vector3.new(vx + 4.3, B.SIDEWALK_TOP, l[2] + 1.6), Vector3.new(vx + 4.3, B.SIDEWALK_TOP, l[2] - 5)), false)
	end
	local gaps = {}
	for _, l in ipairs(lanes) do table.insert(gaps, { l[1] - 0.5, l[2] + 0.5 }) end
	return { W = gaps, E = gaps }
end

function D.towers(F, ix0, ix1, iz0, iz1, rng, scale)
	P(F, Vector3.new(ix1 - ix0, 0.1, iz1 - iz0), Vector3.new((ix0 + ix1) / 2, B.SIDEWALK_TOP + 0.03, (iz0 + iz1) / 2), rgb(96, 96, 100), Enum.Material.Granite, { deco = true, name = "Plaza" })
	local cols = math.max(1, math.floor((ix1 - ix0) / 40))
	local rows = math.max(1, math.floor((iz1 - iz0) / 40))
	local cw, cd = (ix1 - ix0) / cols, (iz1 - iz0) / rows
	for i = 1, cols do
		for j = 1, rows do
			local cx, cz = ix0 + (i - 0.5) * cw, iz0 + (j - 0.5) * cd
			if rng:NextNumber() < 0.8 then
				local s = math.min(cw, cd) - 6
				B.building(F, { x = cx, z = cz, w = s, d = s, facing = Vector3.new(0, 0, (rng:NextNumber() < 0.5) and 1 or -1), floors = math.floor(rng:NextInteger(22, 38) * scale),
					exposed = true, tower = true, litChance = 0.42, shopChance = 0.8, mat = Enum.Material.Glass, color = rgb(46, 54, 66), refl = 0.12, rng = rng, name = "Tower" })
			else
				for _, o in ipairs({ { -8, -8 }, { 8, 8 }, { -8, 8 }, { 8, -8 } }) do B.tree(F, Vector3.new(cx + o[1], B.SIDEWALK_TOP, cz + o[2]), 1.1) end
			end
			task.wait()
		end
	end
	return {}
end

-- generic infill: mid-rise backs and coin parking lots
function D.filler(F, ix0, ix1, iz0, iz1, rng, scale)
	local cols = math.max(1, math.floor((ix1 - ix0) / 30))
	local rows = math.max(1, math.floor((iz1 - iz0) / 30))
	local cw, cd = (ix1 - ix0) / cols, (iz1 - iz0) / rows
	for i = 1, cols do
		for j = 1, rows do
			local cx, cz = ix0 + (i - 0.5) * cw, iz0 + (j - 0.5) * cd
			local r = rng:NextNumber()
			if r < 0.6 then
				B.building(F, { x = cx, z = cz, w = cw - 3, d = cd - 3, facing = Vector3.new(0, 0, 1), floors = math.max(2, math.floor(rng:NextInteger(3, 9) * scale)),
					exposed = true, shop = false, litChance = 0.35, rng = rng, name = "Infill" })
			elseif r < 0.85 then
				P(F, Vector3.new(cw - 2, 0.1, cd - 2), Vector3.new(cx, B.SIDEWALK_TOP + 0.03, cz), rgb(52, 53, 56), Enum.Material.Asphalt, { deco = true, name = "CoinParking" })
				for x = cx - cw / 2 + 4, cx + cw / 2 - 4, 6 do
					P(F, Vector3.new(0.3, 0.12, 9), Vector3.new(x, B.SIDEWALK_TOP + 0.05, cz), rgb(210, 210, 205), Enum.Material.SmoothPlastic, { deco = true })
				end
			end
		end
		task.wait()
	end
	return {}
end

function D.build(district, only)
	local F = B.folder("Districts")
	for bi, xr in ipairs(B.XBLOCKS) do
		for bj, zr in ipairs(B.ZBLOCKS) do
			local cx, cz = (xr[1] + xr[2]) / 2, (zr[1] + zr[2]) / 2
			local dist = (cx > 0) and ((cz > 0) and "ent" or "commercial") or ((cz > 0) and "office" or "residential")
			local inner = (bi == 2 or bi == 3) and (bj == 2 or bj == 3)
			if dist == district and (only == nil or only == (inner and "inner" or "outer")) then
				local rng = Random.new(bi * 100 + bj)
				local name = dist .. "_" .. bi .. "_" .. bj
				local old = F:FindFirstChild(name)
				if old then old:Destroy() end
				local BF = B.folder(name, F)
				local cfg = table.clone(D.cfg[dist])
				local scale = inner and 1 or 0.75
				cfg.make = function(Fo, o, r) o.scale = scale; D.makers[dist](Fo, o, r) end
				local X0 = xr[1] + roadSW(B.XROADS, xr[1], 1)
				local X1 = xr[2] - roadSW(B.XROADS, xr[2], -1)
				local Z0 = zr[1] + roadSW(B.ZROADS, zr[1], 1)
				local Z1 = zr[2] - roadSW(B.ZROADS, zr[2], -1)
				local Dp = cfg.depth
				local ix0, ix1, iz0, iz1 = X0 + Dp, X1 - Dp, Z0 + Dp, Z1 - Dp
				if dist == "ent" and inner then
					cfg.gaps = D.yokocho(BF, ix0, ix1, iz0, iz1, X0, rng)
				elseif dist == "commercial" and inner then
					cfg.gaps = D.shotengai(BF, X0, X1, Z0, Z1, iz0, iz1, rng)
				elseif dist == "residential" then
					cfg.gaps = D.houses(BF, ix0, ix1, iz0, iz1, X0, X1, rng)
				elseif dist == "office" then
					D.towers(BF, ix0, ix1, iz0, iz1, rng, scale)
				else
					D.filler(BF, ix0, ix1, iz0, iz1, rng, scale)
				end
				D.perimeter(BF, X0, X1, Z0, Z1, cfg, rng)
			end
		end
	end
	return #F:GetDescendants()
end

return D
