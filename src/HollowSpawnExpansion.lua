-- HollowSpawnExpansion: grows the spawn district (Workspace._HeroLab) from a 300 x 300 stud lot into a
-- full ward of about 1120 x 560 studs around it. Builds Workspace._HeroLab.Expansion.
--   local X = require(game.ServerStorage.HollowSpawnExpansion:Clone())
--   X.build()          -- blockout + buildings + streets + park (skips if VERSION already built)
--   X.dress()          -- kit props, PBR materials, shop interiors, printed signs, day/night tags
--   X.build(true)      -- force a rebuild
-- Then run HollowZFight on the Expansion folder until it reports 0 pairs.
--
-- Layout (see vault/Design/Spawn ward expansion.md). Street hierarchy from note 24:
--   Kiri Avenue (P1, 60 wide) runs east-west south of the old lot; Trackside Street (P5) runs along
--   the viaduct; West and East Streets (34) frame the old lot; Far West / Far East (28) and South
--   Street (28) finish the grid. Every north-south street ends on a building face (closed vista).
--   Blocks: a yokocho block, a covered shotengai, two house blocks, mixed infill, a park with a pond
--   and a shrine in the middle of the ward, and office towers that close the park's south view.
-- Nothing inside the old lot is moved. Every building is checked against existing _HeroLab parts
-- before it is placed, so the apartment, hunt yard, railway and hero street are never overlapped.
local X = {}
X.VERSION = 2

local CS = game:GetService("CollectionService")
local SS = game:GetService("ServerStorage")
local B = require(SS.HollowCityBuilder:Clone())
local D = require(SS.HollowCityDistricts:Clone())
local K = require(SS.HollowDistrict:Clone())
local P, rgb = B.part, B.rgb

local GROUND_TOP, ROAD_TOP, WALK_TOP = -0.1, 0.3, 0.8
X.EDGE = { x0 = -560, x1 = 560, z0 = -1820 }

-- streets: carriageway centre, full width (wall to wall), sidewalk width
X.EW = {
	{ name = "TracksideSt", z = -1280, w = 24, walk = 5, segs = { { -560, -165 }, { 205, 560 } } },
	{ name = "KiriAvenue", z = -1500, w = 60, walk = 12, segs = { { -560, 560 } }, median = 6 },
	{ name = "SouthSt", z = -1690, w = 28, walk = 6, segs = { { -560, 560 } } },
}
X.NS = {
	{ name = "FarWestSt", x = -390, w = 28, walk = 6 },
	{ name = "WestSt", x = -175, w = 34, walk = 7 },
	{ name = "EastSt", x = 215, w = 34, walk = 7 },
	{ name = "FarEastSt", x = 410, w = 28, walk = 6 },
}

local function cw(s) return s.w / 2 - s.walk end -- carriageway half width

-- blocks: pad rect = between carriageway edges; inset per side = sidewalk on that side
-- kind picks the facade palette in HollowCityDetail ("ent", "office", "commercial", "residential")
X.BLOCKS = {
	{ id = "nw2", kind = "residential", x0 = -560, x1 = -398, z0 = -1482, z1 = -1287, inner = "houses" },
	{ id = "nw1", kind = "ent", x0 = -382, x1 = -185, z0 = -1482, z1 = -1287, inner = "yokocho" },
	{ id = "ne1", kind = "commercial", x0 = 225, x1 = 402, z0 = -1482, z1 = -1287, inner = "shotengai" },
	{ id = "ne2", kind = "office", x0 = 418, x1 = 560, z0 = -1482, z1 = -1287, inner = "filler" },
	{ id = "mw2", kind = "commercial", x0 = -560, x1 = -398, z0 = -1682, z1 = -1518, inner = "filler" },
	{ id = "mw1", kind = "ent", x0 = -382, x1 = -185, z0 = -1682, z1 = -1518, inner = "filler", plaza = true },
	{ id = "me1", kind = "ent", x0 = 225, x1 = 402, z0 = -1682, z1 = -1518, inner = "filler" },
	{ id = "me2", kind = "residential", x0 = 418, x1 = 560, z0 = -1682, z1 = -1518, inner = "houses" },
	{ id = "s1", kind = "commercial", x0 = -560, x1 = -200, z0 = -1820, z1 = -1698, inner = "filler" },
	{ id = "s2", kind = "office", x0 = -200, x1 = 240, z0 = -1820, z1 = -1698, inner = "towers" },
	{ id = "s3", kind = "residential", x0 = 240, x1 = 560, z0 = -1820, z1 = -1698, inner = "filler" },
}
-- the park between West and East Streets, south of the avenue
X.PARK = { x0 = -165, x1 = 205, z0 = -1682, z1 = -1518 }
-- the strip along the old lot's south edge, facing the avenue (lanes and a pocket plaza cut through)
X.LABSOUTH = { x0 = -165, x1 = 205, z0 = -1482, z1 = -1428, gaps = { { -132, -114 }, { -22, 22 }, { 98, 116 } } }
X.LABWEST = { x0 = -165, x1 = -128, z0 = -1428, z1 = -1273, gap = { -1362, -1290 } }
X.LABEAST = { x0 = 178, x1 = 205, z0 = -1428, z1 = -1273 }

-------------------------------------------------------------------------------- helpers
local root -- Workspace._HeroLab.Expansion
local lab
local guardParams

local function folder(name, parent)
	local f = parent:FindFirstChild(name)
	if not f then f = Instance.new("Folder"); f.Name = name; f.Parent = parent end
	return f
end

local function slab(parent, name, x0, x1, z0, z1, top, thick, col, mat, variant)
	local p = P(parent, Vector3.new(x1 - x0, thick, z1 - z0), Vector3.new((x0 + x1) / 2, top - thick / 2, (z0 + z1) / 2), col, mat)
	p.Name = name
	if variant then p.MaterialVariant = variant end
	return p
end

-- true when nothing of the existing spawn district (anything outside Expansion and the ground plates)
-- intersects the box
local function clear(cf, size)
	local hits = workspace:GetPartBoundsInBox(cf, size, guardParams)
	for _, p in ipairs(hits) do
		if p.Transparency < 0.98 or p.CanCollide then return false end
	end
	return true
end
X.clear = clear

local function footprintClear(o)
	local fx = math.abs(o.facing.X) > 0.5
	local sx, sz = fx and o.d or o.w, fx and o.w or o.d
	return clear(CFrame.new(o.x, 40, o.z), Vector3.new(sx + 1, 76, sz + 1))
end

-- wraps the district makers so a building that would overlap the old lot is skipped
local function guardedMaker(kind, scale, y)
	return function(F, o, rng)
		if y then o.y = y end
		if not footprintClear(o) then return end
		o.scale = scale
		D.makers[kind](F, o, rng)
	end
end

-------------------------------------------------------------------------------- ground and streets
local function buildGround(G)
	local c = rgb(60, 60, 62)
	-- three plates around LabGround (x -150..150, z -1450..-1150) so no top face is shared with it
	slab(G, "Ground", -640, -150, -1900, -1262, GROUND_TOP, 1, c, Enum.Material.Asphalt, "HollowAsphalt")
	slab(G, "Ground", 150, 640, -1900, -1262, GROUND_TOP, 1, c, Enum.Material.Asphalt, "HollowAsphalt")
	slab(G, "Ground", -150, 150, -1900, -1450, GROUND_TOP, 1, c, Enum.Material.Asphalt, "HollowAsphalt")
end

local WALK_COL = rgb(150, 148, 144)
local function pad(G, name, x0, x1, z0, z1, col, mat, variant)
	return slab(G, name, x0, x1, z0, z1, WALK_TOP, 1.1, col or WALK_COL, mat or Enum.Material.Pavement, variant or "HollowSidewalk")
end

local LINE = rgb(222, 222, 214)
local YEL = rgb(226, 182, 64)
local function stripe(parent, a, b, width, col, top)
	local d = (b - a)
	local mid = (a + b) / 2
	local p = P(parent, Vector3.new(width, 0.04, d.Magnitude), CFrame.lookAt(Vector3.new(mid.X, (top or ROAD_TOP) + 0.02, mid.Z), Vector3.new(b.X, (top or ROAD_TOP) + 0.02, b.Z)), col, Enum.Material.SmoothPlastic, { deco = true })
	p.Name = "Marking"
	return p
end

-- zebra crossing across a carriageway. centre c, the walking direction "along" (unit), road width rw
local function zebra(parent, c, along, rw)
	local across = Vector3.new(-along.Z, 0, along.X)
	local n = math.floor(rw / 2.4)
	for i = 0, n - 1 do
		local off = -rw / 2 + 1.2 + i * 2.4
		local p = c + along * off
		local s = P(parent, Vector3.new(1.3, 0.04, 8), CFrame.lookAt(Vector3.new(p.X, ROAD_TOP + 0.05, p.Z), Vector3.new(p.X, ROAD_TOP + 0.05, p.Z) + across), LINE, Enum.Material.SmoothPlastic, { deco = true })
		s.Name = "Zebra"
	end
end

local function lightAt(F, pos, dir, lit)
	local m = B.streetlight(F, pos, dir, lit)
	return m
end

local function buildStreets(S)
	-- east-west carriageways own the intersections; north-south ones stop at their edges
	local ewEdges = {}
	for _, s in ipairs(X.EW) do
		local h = cw(s)
		table.insert(ewEdges, { s.z - h, s.z + h })
		for i, seg in ipairs(s.segs) do
			local x0, x1 = seg[1], seg[2]
			local r = slab(S, s.name, x0, x1, s.z - h, s.z + h, ROAD_TOP, 0.5, rgb(58, 58, 60), Enum.Material.Asphalt, "HollowWetAsphalt")
			r:SetAttribute("Street", s.name)
			if s.median then
				local m = s.median / 2
				-- raised median in pieces, cut open at each junction
				local cuts = { x0 + 2 }
				for _, n in ipairs(X.NS) do
					if n.x > x0 and n.x < x1 then table.insert(cuts, n.x - cw(n) - 2); table.insert(cuts, n.x + cw(n) + 2) end
				end
				table.insert(cuts, x1 - 2)
				table.sort(cuts)
				for ci = 1, #cuts - 1, 2 do
					local med = slab(S, "Median", cuts[ci], cuts[ci + 1], s.z - m, s.z + m, WALK_TOP, 0.6, rgb(140, 136, 128), Enum.Material.Concrete, "HollowConcrete")
					med.Name = "Median"
				end
				-- edge lines along the median, trees every 34 studs, gaps at the junctions
				for _, sz in ipairs({ -1, 1 }) do
					stripe(S, Vector3.new(x0, 0, s.z + sz * (m + 0.6)), Vector3.new(x1, 0, s.z + sz * (m + 0.6)), 0.35, YEL)
					stripe(S, Vector3.new(x0, 0, s.z + sz * (h - 0.8)), Vector3.new(x1, 0, s.z + sz * (h - 0.8)), 0.3, LINE)
					-- lane divider, dashed
					for x = x0 + 4, x1 - 8, 12 do
						stripe(S, Vector3.new(x, 0, s.z + sz * (m + (h - m) / 2)), Vector3.new(x + 6, 0, s.z + sz * (m + (h - m) / 2)), 0.3, LINE)
					end
				end
				for x = x0 + 20, x1 - 20, 34 do
					local nearJunction = false
					for _, n in ipairs(X.NS) do if math.abs(x - n.x) < n.w / 2 + 6 then nearJunction = true end end
					if not nearJunction then
						local t = B.tree(S, Vector3.new(x, WALK_TOP, s.z), 1.15)
						t.Name = "MedianTree"
					end
				end
			else
				for x = x0 + 4, x1 - 8, 12 do
					stripe(S, Vector3.new(x, 0, s.z), Vector3.new(x + 6, 0, s.z), 0.3, LINE)
				end
			end
			-- street lights along the south sidewalk, staggered on the north one
			local k = 0
			for x = x0 + 14, x1 - 10, 46 do
				k += 1
				local near = false
				for _, n in ipairs(X.NS) do if math.abs(x - n.x) < n.w / 2 + 3 then near = true end end
				if not near then
					local sideZ = (k % 2 == 0) and (s.z - h - 1.2) or (s.z + h + 1.2)
					local dir = (k % 2 == 0) and Vector3.new(0, 0, 1) or Vector3.new(0, 0, -1)
					if s.name ~= "TracksideSt" or k % 2 == 0 then -- the north side of Trackside is under the viaduct
						local pos = Vector3.new(x, WALK_TOP, sideZ)
						if clear(CFrame.new(pos + Vector3.new(0, 10, 0)), Vector3.new(2, 18, 2)) then lightAt(S, pos, dir, k % 2 == 1 or s.median ~= nil) end
					end
				end
			end
			task.wait()
		end
	end
	for _, s in ipairs(X.NS) do
		local h = cw(s)
		-- runs from Trackside down to South Street, split at each east-west carriageway. Where Trackside
		-- has no carriageway (West and East Streets meet it at its ends) the first piece runs to its north edge.
		local underTrack = false
		for _, seg in ipairs(X.EW[1].segs) do if s.x > seg[1] and s.x < seg[2] then underTrack = true end end
		local pieces = {}
		for i = 1, #ewEdges - 1 do
			local north = ewEdges[i][1]
			if i == 1 and not underTrack then north = ewEdges[1][2] end
			local south = ewEdges[i + 1][2]
			table.insert(pieces, { south, north })
		end
		for _, pc in ipairs(pieces) do
			local r = slab(S, s.name, s.x - h, s.x + h, pc[1], pc[2], ROAD_TOP, 0.5, rgb(58, 58, 60), Enum.Material.Asphalt, "HollowWetAsphalt")
			r:SetAttribute("Street", s.name)
			for z = pc[1] + 4, pc[2] - 8, 12 do
				stripe(S, Vector3.new(s.x, 0, z), Vector3.new(s.x, 0, z + 6), 0.3, LINE)
			end
			local k = 0
			for z = pc[1] + 16, pc[2] - 12, 44 do
				k += 1
				local sideX = (k % 2 == 0) and (s.x - h - 1.2) or (s.x + h + 1.2)
				local dir = (k % 2 == 0) and Vector3.new(1, 0, 0) or Vector3.new(-1, 0, 0)
				local pos = Vector3.new(sideX, WALK_TOP, z)
				if clear(CFrame.new(pos + Vector3.new(0, 10, 0)), Vector3.new(2, 18, 2)) then lightAt(S, pos, dir, k % 2 == 1) end
			end
			task.wait()
		end
	end
	-- crossings: zebras on every leg that meets an east-west street
	for _, e in ipairs(X.EW) do
		local eh = cw(e)
		for _, n in ipairs(X.NS) do
			local nh = cw(n)
			local inSeg = false
			for _, seg in ipairs(e.segs) do if n.x > seg[1] and n.x < seg[2] then inSeg = true end end
			if not inSeg then continue end
			-- across the north-south street, just outside the junction (north and south legs)
			for _, sz in ipairs({ -1, 1 }) do
				local z = e.z + sz * (eh + 5)
				if e.name == "TracksideSt" and sz == 1 then continue end
				if e.name == "SouthSt" and sz == -1 then continue end
				zebra(S, Vector3.new(n.x, 0, z), Vector3.new(1, 0, 0), 2 * nh)
			end
			-- across the east-west street on both sides of the junction
			for _, sx in ipairs({ -1, 1 }) do
				local x = n.x + sx * (nh + 5)
				if e.median then
					zebra(S, Vector3.new(x, 0, e.z - (e.median / 2 + (eh - e.median / 2) / 2)), Vector3.new(0, 0, 1), eh - e.median / 2)
					zebra(S, Vector3.new(x, 0, e.z + (e.median / 2 + (eh - e.median / 2) / 2)), Vector3.new(0, 0, 1), eh - e.median / 2)
				else
					zebra(S, Vector3.new(x, 0, e.z), Vector3.new(0, 0, 1), 2 * eh)
				end
			end
			-- signals on the avenue junctions
			if e.median then
				for _, c in ipairs({ { -1, -1 }, { 1, 1 } }) do
					local pos = Vector3.new(n.x + c[1] * (nh + 2), WALK_TOP, e.z + c[2] * (eh + 2))
					B.signal(S, pos, Vector3.new(0, 0, -c[2]), Vector3.new(-c[1], 0, 0), 1)
				end
			end
		end
		task.wait()
	end
end

-------------------------------------------------------------------------------- blocks
local function walkInset(side, b)
	-- sidewalk width on each side of a block, from the street that runs there (map edge = 0)
	local function ewWalk(z) for _, s in ipairs(X.EW) do if math.abs(math.abs(z - s.z) - cw(s)) < 1 then return s.walk end end return nil end
	local function nsWalk(x) for _, s in ipairs(X.NS) do if math.abs(math.abs(x - s.x) - cw(s)) < 1 then return s.walk end end return nil end
	if side == "N" then return ewWalk(b.z1) or 0 end
	if side == "S" then return ewWalk(b.z0) or 0 end
	if side == "E" then return nsWalk(b.x1) or 0 end
	return nsWalk(b.x0) or 0
end

local function buildBlock(F, b, seed)
	local rng = Random.new(seed)
	local BF = Instance.new("Folder"); BF.Name = b.kind .. "_" .. b.id
	pad(BF, "BlockPad", b.x0, b.x1, b.z0, b.z1)
	local X0 = b.x0 + walkInset("W", b)
	local X1 = b.x1 - walkInset("E", b)
	local Z0 = b.z0 + walkInset("S", b)
	local Z1 = b.z1 - walkInset("N", b)
	-- map-edge sides: keep 2 studs clear of the boundary
	if X0 == b.x0 then X0 += 2 end
	if X1 == b.x1 then X1 -= 2 end
	if Z0 == b.z0 then Z0 += 2 end
	local cfg = table.clone(D.cfg[b.kind])
	cfg.make = guardedMaker(b.kind, 1, nil)
	local Dp = cfg.depth
	local ix0, ix1, iz0, iz1 = X0 + Dp, X1 - Dp, Z0 + Dp, Z1 - Dp
	if b.inner == "yokocho" then
		cfg.gaps = D.yokocho(BF, ix0, ix1, iz0, iz1, X0, rng)
	elseif b.inner == "shotengai" then
		cfg.gaps = D.shotengai(BF, X0, X1, Z0, Z1, iz0, iz1, rng)
	elseif b.inner == "houses" then
		cfg.gaps = D.houses(BF, ix0, ix1, iz0, iz1, X0, X1, rng)
	elseif b.inner == "towers" then
		D.towers(BF, ix0, ix1, iz0, iz1, rng, 0.8)
	else
		D.filler(BF, ix0, ix1, iz0, iz1, rng, 1)
	end
	cfg.gaps = cfg.gaps or {}
	if b.plaza then
		-- pocket plaza carved from the block's north-east corner (note 24, node 2)
		local px1, pz1 = X1, Z1
		local px0, pz0 = X1 - cfg.depth, Z1 - cfg.depth
		cfg.gaps.N = cfg.gaps.N or {}
		table.insert(cfg.gaps.N, { px0, px1 + 1 })
		cfg.gaps.E = cfg.gaps.E or {}
		table.insert(cfg.gaps.E, { pz0, pz1 + 1 })
		local pv = P(BF, Vector3.new(px1 - px0, 0.06, pz1 - pz0), Vector3.new((px0 + px1) / 2, WALK_TOP + 0.03, (pz0 + pz1) / 2), rgb(168, 150, 128), Enum.Material.Granite, { deco = true, name = "PlazaPaving" })
		pv.MaterialVariant = "HollowStone"
		local c = Vector3.new((px0 + px1) / 2, WALK_TOP, (pz0 + pz1) / 2)
		B.tree(BF, c, 1.5)
		for a = 0, 3 do
			local ang = a * math.pi / 2 + math.pi / 4
			local bp = c + Vector3.new(math.cos(ang), 0, math.sin(ang)) * 9
			K.bench(BF, CFrame.lookAt(bp, c) * CFrame.Angles(0, math.pi, 0))
		end
		local k1 = Vector3.new(px0 + 6, WALK_TOP, pz0 + 6)
		B.vending(BF, CFrame.lookAt(k1, k1 + Vector3.new(1, 0, 1)), true)
		K.lamp(BF, Vector3.new(px0 + 4, WALK_TOP, pz1 - 4))
		K.lamp(BF, Vector3.new(px1 - 4, WALK_TOP, pz0 + 4))
	end
	D.perimeter(BF, X0, X1, Z0, Z1, cfg, rng)
	BF.Parent = F
	return BF
end

-------------------------------------------------------------------------------- the old lot's new edges
local function buildLabEdges(F)
	local rng = Random.new(707)
	-- south strip: a row facing the avenue with two lanes and a pocket plaza cut through it
	local s = X.LABSOUTH
	local BF = Instance.new("Folder"); BF.Name = "commercial_labsouth"
	pad(BF, "BlockPad", s.x0, s.x1, s.z0, s.z1)
	local walk = 12
	D.walk(s.x0 + 2, s.x1 - 2, rng, 14, 26, s.gaps, function(x, w, first, last)
		local d = rng:NextInteger(22, 28)
		guardedMaker("commercial", 1)(BF, { x = x + w / 2, z = s.z0 + walk + d / 2, w = w - 0.6, d = d, facing = Vector3.new(0, 0, -1), exposed = first or last }, rng)
	end)
	-- lanes: paving strip and a lamp at each mouth
	for _, g in ipairs(s.gaps) do
		local wid = g[2] - g[1]
		local cx = (g[1] + g[2]) / 2
		if wid < 30 then
			local lp = P(BF, Vector3.new(wid - 2, 0.06, s.z1 - s.z0 - walk), Vector3.new(cx, WALK_TOP + 0.03, (s.z0 + walk + s.z1) / 2), rgb(112, 108, 104), Enum.Material.Cobblestone, { deco = true, name = "LanePaving" })
			K.lamp(BF, Vector3.new(g[1] + 1.5, WALK_TOP, s.z0 + walk + 2))
		else
			-- pocket plaza with a tree ring, benches and a kiosk, opening the lot to the avenue
			local pv = P(BF, Vector3.new(wid, 0.06, s.z1 - s.z0 - walk), Vector3.new(cx, WALK_TOP + 0.03, (s.z0 + walk + s.z1) / 2), rgb(168, 150, 128), Enum.Material.Granite, { deco = true, name = "PlazaPaving" })
			pv.MaterialVariant = "HollowStone"
			local c = Vector3.new(cx, WALK_TOP, (s.z0 + walk + s.z1) / 2)
			B.tree(BF, c + Vector3.new(-10, 0, 4), 1.3)
			B.tree(BF, c + Vector3.new(10, 0, 4), 1.2)
			K.bench(BF, CFrame.lookAt(c + Vector3.new(-10, 0, -6), c + Vector3.new(-10, 0, -12)))
			K.bench(BF, CFrame.lookAt(c + Vector3.new(10, 0, -6), c + Vector3.new(10, 0, -12)))
			K.lamp(BF, c + Vector3.new(0, 0, 10))
			B.vending(BF, CFrame.lookAt(c + Vector3.new(-17, 0, 12), c + Vector3.new(-17, 0, 6)), true)
			B.vending(BF, CFrame.lookAt(c + Vector3.new(-12.6, 0, 12), c + Vector3.new(-12.6, 0, 6)), false)
		end
	end
	BF.Parent = F
	task.wait()
	-- west strip: buildings facing West Street, open in the middle where the hero street points west
	local w = X.LABWEST
	local WF = Instance.new("Folder"); WF.Name = "ent_labwest"
	pad(WF, "BlockPad", w.x0, w.x1, w.z0, w.z1)
	D.walk(w.z0 + 2, w.z1 - 2, rng, 14, 24, { w.gap }, function(z, wd)
		local d = rng:NextInteger(20, 26)
		guardedMaker("ent", 1)(WF, { x = w.x0 + 7 + d / 2, z = z + wd / 2, w = wd - 0.6, d = d, facing = Vector3.new(-1, 0, 0) }, rng)
	end)
	local gz = (w.gap[1] + w.gap[2]) / 2
	local fp = P(WF, Vector3.new(w.x1 - w.x0 - 7, 0.06, w.gap[2] - w.gap[1]), Vector3.new((w.x0 + 7 + w.x1) / 2, WALK_TOP + 0.03, gz), rgb(156, 150, 142), Enum.Material.Granite, { deco = true, name = "ForecourtPaving" })
	fp.MaterialVariant = "HollowStone"
	-- a step down onto the old lot's asphalt, so the forecourt reads as one space
	K.lamp(WF, Vector3.new(w.x0 + 9, WALK_TOP, w.gap[1] + 3))
	K.lamp(WF, Vector3.new(w.x0 + 9, WALK_TOP, w.gap[2] - 3))
	WF.Parent = F
	task.wait()
	-- east strip: the sidewalk of East Street, plus buildings where the old lot leaves room
	local e = X.LABEAST
	local EF = Instance.new("Folder"); EF.Name = "commercial_labeast"
	pad(EF, "BlockPad", e.x0, e.x1, e.z0, e.z1)
	D.walk(e.z0 + 2, e.z1 - 2, rng, 14, 22, nil, function(z, wd)
		guardedMaker("commercial", 1)(EF, { x = e.x1 - 7 - 9, z = z + wd / 2, w = wd - 0.6, d = 18, facing = Vector3.new(1, 0, 0) }, rng)
	end)
	EF.Parent = F
end

-- the two empty corners of the old lot west of the hero street: a row of mid-rises facing the hero
-- street on each side and a coin car park, so the lot stops reading as an empty plaza
X.LABINFILL = {
	{ x0 = -128, x1 = -50, z0 = -1428, z1 = -1356, facing = Vector3.new(0, 0, 1), park = { -128, -92 } },
	{ x0 = -128, x1 = -50, z0 = -1296, z1 = -1263, facing = Vector3.new(0, 0, -1), park = { -128, -104 } },
}
local function buildLabInfill(F)
	local rng = Random.new(808)
	local IF = Instance.new("Folder"); IF.Name = "commercial_labinfill"
	for i, b in ipairs(X.LABINFILL) do
		local bx0 = b.park[2]
		pad(IF, "LotPad", bx0, b.x1, b.z0, b.z1)
		local front = b.facing.Z > 0 and b.z1 or b.z0
		D.walk(bx0 + 1, b.x1 - 1, rng, 12, 18, nil, function(x, w, first, last)
			local d = math.min(b.z1 - b.z0 - 6, rng:NextInteger(18, 24))
			guardedMaker("commercial", 1)(IF, { x = x + w / 2, z = front - b.facing.Z * (3 + d / 2), w = w - 0.6, d = d, facing = b.facing, exposed = first or last }, rng)
		end)
		-- coin car park on the old asphalt: bays, wheel stops, a pay machine and a lit P sign
		local px0, px1 = b.park[1], b.park[2]
		local cp = slab(IF, "CoinParking", px0 + 1, px1 - 1, b.z0 + 1, b.z1 - 1, 0.02, 0.1, rgb(50, 51, 54), Enum.Material.Asphalt, "HollowAsphalt")
		for x = px0 + 4, px1 - 4, 6 do
			P(IF, Vector3.new(0.3, 0.04, 9), Vector3.new(x, 0.04, (b.facing.Z > 0) and (b.z0 + 6) or (b.z1 - 6)), LINE, Enum.Material.SmoothPlastic, { deco = true, name = "BayLine" })
			local ws = P(IF, Vector3.new(2.4, 0.4, 0.6), Vector3.new(x + 3, 0.22, (b.facing.Z > 0) and (b.z0 + 2.4) or (b.z1 - 2.4)), rgb(200, 186, 60), Enum.Material.Concrete, { name = "WheelStop" })
			ws.CanCollide = false
		end
		local pm = Vector3.new(px1 - 3, 0.02, (b.z0 + b.z1) / 2)
		P(IF, Vector3.new(1.6, 4.2, 1.2), pm + Vector3.new(0, 2.1, 0), rgb(220, 222, 226), Enum.Material.SmoothPlastic, { name = "PayMachine" })
		local post = P(IF, Vector3.new(0.4, 12, 0.4), Vector3.new(px0 + 2, 6, (b.facing.Z > 0) and (b.z1 - 2) or (b.z0 + 2)), rgb(60, 62, 66), Enum.Material.Metal, { name = "SignPost" })
		local sign = P(IF, Vector3.new(4, 4, 0.5), post.Position + Vector3.new(0, 6.5, 0), rgb(30, 80, 190), Enum.Material.SmoothPlastic, { name = "ParkingSign" })
		B.text(sign, Enum.NormalId.Front, "P", rgb(30, 80, 190), rgb(255, 255, 255), 30)
		B.text(sign, Enum.NormalId.Back, "P", rgb(30, 80, 190), rgb(255, 255, 255), 30)
		local glow = P(IF, Vector3.new(4.2, 0.2, 0.6), post.Position + Vector3.new(0, 4.3, 0), rgb(255, 245, 220), Enum.Material.Neon, { deco = true, name = "SignLamp" })
		CS:AddTag(glow, "HollowNeon")
		-- low mesh fence along the car park's open sides
		for _, z in ipairs({ b.z0 + 0.6, b.z1 - 0.6 }) do
			P(IF, Vector3.new(px1 - px0 - 14, 3, 0.15), Vector3.new((px0 + px1) / 2 + 6, 1.5, z), rgb(90, 96, 100), Enum.Material.DiamondPlate, { name = "Fence", t = 0.3 })
		end
		task.wait()
	end
	IF.Parent = F
end

-------------------------------------------------------------------------------- park
local function buildPark(F)
	local rng = Random.new(919)
	local p = X.PARK
	local PF = Instance.new("Folder"); PF.Name = "Park"
	local cx, cz = (p.x0 + p.x1) / 2, (p.z0 + p.z1) / 2
	-- sidewalk ring, then the lawn inside it
	local ring = 8
	pad(PF, "ParkWalkN", p.x0, p.x1, p.z1 - ring, p.z1)
	pad(PF, "ParkWalkS", p.x0, p.x1, p.z0, p.z0 + ring)
	pad(PF, "ParkWalkW", p.x0, p.x0 + ring, p.z0 + ring, p.z1 - ring)
	pad(PF, "ParkWalkE", p.x1 - ring, p.x1, p.z0 + ring, p.z1 - ring)
	local lx0, lx1, lz0, lz1 = p.x0 + ring, p.x1 - ring, p.z0 + ring, p.z1 - ring
	slab(PF, "Lawn", lx0, lx1, lz0, lz1, WALK_TOP - 0.15, 1, rgb(74, 96, 58), Enum.Material.Grass)
	-- low stone curb around the lawn with openings where the paths enter
	local openings = { N = { { cx - 6, cx + 6 }, { lx0 + 40, lx0 + 52 } }, S = { { cx - 6, cx + 6 } }, W = { { cz - 5, cz + 5 } }, E = { { cz - 5, cz + 5 } } }
	local curbCol = rgb(150, 146, 138)
	local function curbRun(a, b, fixed, alongX, ops)
		local cuts = { a }
		for _, o in ipairs(ops) do table.insert(cuts, o[1]); table.insert(cuts, o[2]) end
		table.insert(cuts, b)
		table.sort(cuts)
		for i = 1, #cuts - 1, 2 do
			local s0, s1 = cuts[i], cuts[i + 1]
			if s1 - s0 > 0.5 then
				local size = alongX and Vector3.new(s1 - s0, 1.2, 1) or Vector3.new(1, 1.2, s1 - s0)
				local pos = alongX and Vector3.new((s0 + s1) / 2, WALK_TOP - 0.15 + 0.6, fixed) or Vector3.new(fixed, WALK_TOP - 0.15 + 0.6, (s0 + s1) / 2)
				local c = P(PF, size, pos, curbCol, Enum.Material.Granite, { name = "LawnCurb" })
				c.MaterialVariant = "HollowStone"
			end
		end
	end
	curbRun(lx0, lx1, lz1 - 0.5, true, openings.N)
	curbRun(lx0, lx1, lz0 + 0.5, true, openings.S)
	curbRun(lz0 + 1, lz1 - 1, lx0 + 0.5, false, openings.W)
	curbRun(lz0 + 1, lz1 - 1, lx1 - 0.5, false, openings.E)
	task.wait()
	-- paths: one north-south and one east-west through the middle, a diagonal toward the shrine
	local pathCol = rgb(176, 164, 140)
	local function path(a, b, wdt, top)
		local d = b - a
		local mid = (a + b) / 2
		local s = P(PF, Vector3.new(wdt, 0.1, d.Magnitude + wdt * 0.2), CFrame.lookAt(Vector3.new(mid.X, top, mid.Z), Vector3.new(b.X, top, b.Z)), pathCol, Enum.Material.Pavement, { name = "ParkPath" })
		s.MaterialVariant = "HollowSidewalk"
		s.CanCollide = false
		return s
	end
	path(Vector3.new(cx, 0, lz1), Vector3.new(cx, 0, lz0), 10, WALK_TOP - 0.15 + 0.05)
	path(Vector3.new(lx0, 0, cz), Vector3.new(cx - 22, 0, cz), 8, WALK_TOP - 0.15 + 0.07)
	path(Vector3.new(cx + 22, 0, cz), Vector3.new(lx1, 0, cz), 8, WALK_TOP - 0.15 + 0.07)
	local shrineAt = Vector3.new(lx0 + 30, WALK_TOP - 0.15, lz0 + 28)
	path(Vector3.new(lx0 + 46, 0, lz1), Vector3.new(shrineAt.X + 6, 0, shrineAt.Z + 8), 6, WALK_TOP - 0.15 + 0.09)
	-- central pond: a round stone rim and a dark water disc (cylinders, which the z-fight scan skips)
	local pondC = Vector3.new(cx, WALK_TOP - 0.15, cz)
	local plaza = P(PF, Vector3.new(0.12, 44, 44), CFrame.new(pondC + Vector3.new(0, 0.11, 0)) * CFrame.Angles(0, 0, math.rad(90)), rgb(168, 156, 136), Enum.Material.Granite, { shape = Enum.PartType.Cylinder, name = "PondPlaza" })
	plaza.MaterialVariant = "HollowStone"
	local rim = P(PF, Vector3.new(1.4, 30, 30), CFrame.new(pondC + Vector3.new(0, 0.7, 0)) * CFrame.Angles(0, 0, math.rad(90)), rgb(120, 116, 110), Enum.Material.Granite, { shape = Enum.PartType.Cylinder, name = "PondRim" })
	rim.MaterialVariant = "HollowStone"
	local water = P(PF, Vector3.new(0.2, 27.6, 27.6), CFrame.new(pondC + Vector3.new(0, 1.3, 0)) * CFrame.Angles(0, 0, math.rad(90)), rgb(34, 54, 62), Enum.Material.Glass, { shape = Enum.PartType.Cylinder, name = "PondWater", refl = 0.35 })
	water.Transparency = 0.15
	-- a small lit stone lantern on the pond's edge
	local lan = P(PF, Vector3.new(1.4, 1.6, 1.4), pondC + Vector3.new(0, 2.6, 15.8), rgb(255, 214, 160), Enum.Material.Neon, { name = "StoneLanternLight" })
	CS:AddTag(lan, "HollowNeon")
	local pl = Instance.new("PointLight"); pl.Range = 18; pl.Brightness = 1.1; pl.Color = rgb(255, 200, 140); pl.Shadows = false; pl.Parent = lan
	CS:AddTag(pl, "HollowNightLight")
	P(PF, Vector3.new(2.2, 0.5, 2.2), pondC + Vector3.new(0, 3.65, 15.8), rgb(110, 108, 104), Enum.Material.Granite, { name = "StoneLanternCap" })
	P(PF, Vector3.new(0.9, 1.8, 0.9), pondC + Vector3.new(0, 0.9 + 0.6, 15.8), rgb(110, 108, 104), Enum.Material.Granite, { name = "StoneLanternPost" })
	task.wait()
	-- benches round the pond, lamps along the paths
	for a = 0, 5 do
		local ang = a * math.pi / 3 + math.pi / 6
		local bp = pondC + Vector3.new(math.cos(ang), 0, math.sin(ang)) * 19.5 + Vector3.new(0, 0.11, 0)
		K.bench(PF, CFrame.lookAt(bp, Vector3.new(pondC.X, bp.Y, pondC.Z)) * CFrame.Angles(0, math.pi, 0))
	end
	for z = lz0 + 14, lz1 - 14, 30 do
		if math.abs(z - cz) > 26 then K.lamp(PF, Vector3.new(cx + 6.5, WALK_TOP - 0.1, z)) end
	end
	for x = lx0 + 16, lx1 - 16, 40 do
		if math.abs(x - cx) > 26 then K.lamp(PF, Vector3.new(x, WALK_TOP - 0.1, cz - 5.5)) end
	end
	-- shrine corner: a hokora under a tree with a lantern, the reward at the end of the diagonal path
	K.hokora(PF, CFrame.lookAt(shrineAt, shrineAt + Vector3.new(0.6, 0, 0.8)))
	B.tree(PF, shrineAt + Vector3.new(-8, 0, -6), 1.6)
	K.lamp(PF, shrineAt + Vector3.new(7, 0, 2), rgb(255, 196, 140))
	-- trees: clumps on the lawn, avoiding the paths, pond plaza and shrine; a few in blossom
	local placed = 0
	local tries = 0
	while placed < 46 and tries < 600 do
		tries += 1
		local x = rng:NextNumber(lx0 + 6, lx1 - 6)
		local z = rng:NextNumber(lz0 + 6, lz1 - 6)
		local okp = math.abs(x - cx) > 11 and math.abs(z - cz) > 10 and (Vector3.new(x, 0, z) - Vector3.new(cx, 0, cz)).Magnitude > 30
			and (Vector3.new(x, 0, z) - Vector3.new(shrineAt.X, 0, shrineAt.Z)).Magnitude > 14
			and not (math.abs(x - (lx1 - 30)) < 11 and math.abs(z - (lz1 - 16)) < 10)
		-- keep the diagonal path clear
		local a, b = Vector3.new(lx0 + 46, 0, lz1), Vector3.new(shrineAt.X + 6, 0, shrineAt.Z + 8)
		local ab = b - a
		local t = math.clamp((Vector3.new(x, 0, z) - a):Dot(ab) / ab:Dot(ab), 0, 1)
		if (a + ab * t - Vector3.new(x, 0, z)).Magnitude < 9 then okp = false end
		if okp then
			local m = B.tree(PF, Vector3.new(x, WALK_TOP - 0.15, z), rng:NextNumber(1.0, 1.7))
			if rng:NextNumber() < 0.3 then
				for _, q in ipairs(m:GetChildren()) do
					if q:IsA("Part") and q.Shape == Enum.PartType.Ball then q.Color = ({ rgb(236, 186, 200), rgb(226, 170, 188), rgb(244, 204, 214) })[rng:NextInteger(1, 3)] end
				end
				m.Name = "BlossomTree"
			end
			placed += 1
			if placed % 10 == 0 then task.wait() end
		end
	end
	-- a kiosk near the north-east corner of the lawn
	local kc = Vector3.new(lx1 - 30, WALK_TOP - 0.15, lz1 - 16)
	B.building(PF, { x = kc.X, z = kc.Z, y = WALK_TOP - 0.15, w = 10, d = 8, facing = Vector3.new(0, 0, 1), floors = 1, gf = 9, shopChance = 1, signs = true, rng = rng, name = "ParkKiosk", back = false })
	PF.Parent = F
end

-------------------------------------------------------------------------------- edge of the map
local function buildBackdrop(F)
	local rng = Random.new(5150)
	local BF = Instance.new("Folder"); BF.Name = "Backdrop"
	local E = X.EDGE
	-- a ring of tall buildings just outside the boundary so every view ends in city, not sky
	local function row(a, b, fixed, alongX, facing)
		D.walk(a, b, rng, 22, 44, nil, function(t, w)
			local d = rng:NextInteger(24, 36)
			local o = { w = w - 0.6, d = d, facing = facing, floors = rng:NextInteger(7, 22), litChance = 0.5, shop = false, rng = rng, name = "BackdropBuilding", back = false,
				billboard = 0.25, vsign = 0.2 }
			if alongX then o.x = t + w / 2; o.z = fixed - facing.Z * d / 2 else o.z = t + w / 2; o.x = fixed - facing.X * d / 2 end
			o.y = GROUND_TOP
			B.building(BF, o)
		end)
	end
	row(E.x0 - 40, E.x1 + 40, E.z0 - 6, true, Vector3.new(0, 0, 1))
	row(E.z0 - 6, -1262, E.x0 - 6, false, Vector3.new(1, 0, 0))
	row(E.z0 - 6, -1262, E.x1 + 6, false, Vector3.new(-1, 0, 0))
	-- invisible walls on the three open sides
	for _, w in ipairs({
		{ Vector3.new(E.x1 - E.x0 + 12, 120, 2), Vector3.new(0, 60, E.z0 - 3) },
		{ Vector3.new(2, 120, -1262 - E.z0 + 6), Vector3.new(E.x0 - 3, 60, (E.z0 - 1262) / 2) },
		{ Vector3.new(2, 120, -1262 - E.z0 + 6), Vector3.new(E.x1 + 3, 60, (E.z0 - 1262) / 2) },
	}) do
		local p = P(BF, w[1], w[2], rgb(0, 0, 0), Enum.Material.SmoothPlastic, { name = "BoundaryWall", t = 1 })
		p.CastShadow = false; p.CanQuery = false
	end
	BF.Parent = F
end

-------------------------------------------------------------------------------- entry points
local function setup()
	lab = workspace:WaitForChild("_HeroLab")
	guardParams = OverlapParams.new()
	guardParams.FilterType = Enum.RaycastFilterType.Exclude
	local ex = { workspace.HollowCity, workspace.Terrain }
	for _, n in ipairs({ "Expansion", "LabGround" }) do local f = lab:FindFirstChild(n); if f then table.insert(ex, f) end end
	local rcg = lab:FindFirstChild("RailCorridorGround", true); if rcg then table.insert(ex, rcg) end
	guardParams.FilterDescendantsInstances = ex
end

function X.build(force)
	setup()
	local old = lab:FindFirstChild("Expansion")
	if old and old:GetAttribute("VERSION") == X.VERSION and not force then return "already built (VERSION " .. X.VERSION .. ")" end
	if old then old:Destroy(); task.wait() end
	root = Instance.new("Folder"); root.Name = "Expansion"; root:SetAttribute("VERSION", X.VERSION)
	root.Parent = lab
	setup() -- exclude the new root from the overlap guard
	local G = folder("Ground", root)
	buildGround(G)
	local S = folder("Streets", root)
	buildStreets(S)
	local Dist = folder("Districts", root)
	for i, b in ipairs(X.BLOCKS) do
		buildBlock(Dist, b, 4000 + i * 37)
		task.wait()
	end
	buildLabEdges(Dist)
	buildLabInfill(Dist)
	buildPark(root)
	buildBackdrop(root)
	-- the trackside sidewalk under the viaduct's south edge
	for _, seg in ipairs(X.EW[1].segs) do
		pad(S, "TracksideWalkN", seg[1], seg[2], -1280 + cw(X.EW[1]), -1262)
	end
	local n = 0
	for _, d in ipairs(root:GetDescendants()) do if d:IsA("BasePart") then n += 1 end end
	root:SetAttribute("Parts", n)
	return "built " .. n .. " parts"
end

-- tag self-lit parts, lights and signs so HollowDayNight switches them (windows keep their own look)
function X.tagDayNight()
	setup()
	root = lab.Expansion
	local n = 0
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("Light") then
			if not CS:HasTag(d, "HollowNightLight") then CS:AddTag(d, "HollowNightLight"); n += 1 end
		elseif d:IsA("SurfaceGui") then
			if not CS:HasTag(d, "HollowSign") then CS:AddTag(d, "HollowSign"); n += 1 end
		elseif d:IsA("BasePart") and d.Material == Enum.Material.Neon and not d:GetAttribute("Win") then
			if not CS:HasTag(d, "HollowNeon") then CS:AddTag(d, "HollowNeon"); n += 1 end
		end
	end
	return n
end

-- PBR facades and a lit/dark window mix, as HollowCityDetail does for the main city. Its shop-interior
-- pass is left out here on purpose: it adds ~100 parts per shop, and the ward has several hundred.
local M = Enum.Material
local function detail(rootF)
	local rng = Random.new(42)
	local function setv(p, mat, v) p.Material = mat; p.MaterialVariant = v end
	local warm = { rgb(255, 200, 130), rgb(255, 214, 160), rgb(240, 228, 205) }
	local cool = { rgb(210, 225, 245), rgb(235, 240, 250), rgb(190, 210, 240) }
	local shopPal = { rgb(240, 232, 215), rgb(255, 220, 175), rgb(225, 235, 245) }
	local folders = rootF.Districts:GetChildren()
	table.insert(folders, rootF.Backdrop)
	table.insert(folders, rootF.Park)
	local n = 0
	for _, f in ipairs(folders) do
		local kind = f.Name:match("^(%a+)")
		local office, res = kind == "office", kind == "residential"
		for _, p in ipairs(f:GetDescendants()) do
			if not p:IsA("Part") then continue end
			if p.Name == "Body" and p.Material ~= M.Glass and p.MaterialVariant == "" then
				local r = rng:NextNumber()
				if office or kind == "Backdrop" then
					if r < 0.6 then setv(p, M.Granite, "HollowStone") else setv(p, M.Concrete, "HollowConcrete") end
				elseif res then
					if p.Size.Y < 30 then setv(p, M.Plaster, "HollowPlaster") elseif r < 0.5 then setv(p, M.CeramicTiles, "HollowTile") else setv(p, M.Brick, "HollowBrickTile") end
				else
					if r < 0.4 then setv(p, M.CeramicTiles, "HollowTile") elseif r < 0.65 then setv(p, M.Brick, "HollowBrickTile") elseif r < 0.8 then setv(p, M.Brick, "HollowBrickRed") else setv(p, M.Concrete, "HollowConcrete") end
				end
				n += 1
			elseif p.MaterialVariant == "" and p.Material == M.Concrete then p.MaterialVariant = "HollowConcrete"
			elseif p.MaterialVariant == "" and p.Material == M.Metal then p.MaterialVariant = "HollowSteel"
			elseif p.Material == M.Neon and not p:GetAttribute("Win") and not CS:HasTag(p, "HollowNeon") then
				local s = p.Size
				local mn, mx = math.min(s.X, s.Y, s.Z), math.max(s.X, s.Z)
				local ground = p.Position.Y - s.Y / 2 < 3
				if ground and mn <= 0.45 and mx >= 4 and s.Y >= 3 and s.Y <= 12 then
					p.Color = shopPal[rng:NextInteger(1, 3)]:Lerp(Color3.new(), rng:NextNumber(0.35, 0.5))
					p:SetAttribute("Win", "shop")
				elseif mn <= 0.35 and mx >= 4 and s.Y >= 3 and s.Y < 8 then
					if rng:NextNumber() < (office and 0.55 or res and 0.38 or 0.45) then
						local pal = office and (rng:NextNumber() < 0.85 and cool or warm) or (rng:NextNumber() < 0.8 and warm or cool)
						p.Color = pal[rng:NextInteger(1, #pal)]:Lerp(Color3.new(), rng:NextNumber(0.35, 0.6))
						p:SetAttribute("Win", "lit")
					else
						p.Material = M.Glass; p.Color = rgb(26, 31, 40); p.Reflectance = 0.12
						p:SetAttribute("Win", "dark")
					end
				end
			end
		end
		task.wait()
	end
	for _, p in ipairs(rootF.Streets:GetDescendants()) do
		if p:IsA("Part") and p.MaterialVariant == "" then
			if p.Material == M.Metal then p.MaterialVariant = "HollowSteel" elseif p.Material == M.Concrete then p.MaterialVariant = "HollowConcrete" end
		end
	end
	return n
end

-- the same dressing passes the main city got: kit props, PBR materials, printed signs, day/night tags
function X.dress()
	setup()
	root = lab.Expansion
	local out = {}
	local Dress = require(SS.HollowCityDress:Clone())
	if not root:GetAttribute("Dressed") then
		local n = 0
		for _, f in ipairs(root.Districts:GetChildren()) do
			for _, m in ipairs(f:GetDescendants()) do
				if m:IsA("Model") and m:FindFirstChild("Body") then
					Dress.building(m); n += 1
					if n % 10 == 0 then task.wait() end
				end
			end
			Dress.lanterns(f)
			task.wait()
		end
		for _, m in ipairs(root.Backdrop:GetChildren()) do if m:IsA("Model") and m:FindFirstChild("Body") then Dress.building(m) end end
		Dress.street(root)
		root:SetAttribute("Dressed", true)
		table.insert(out, "dressed " .. n)
	end
	if not root:GetAttribute("Detailed") then
		table.insert(out, "materials " .. detail(root))
		root:SetAttribute("Detailed", true)
	end
	if not root:GetAttribute("Signed") then
		local okSD, SD = pcall(function() return require(SS.HollowSignDress:Clone()) end)
		if okSD and SD.all then
			for i, f in ipairs(root.Districts:GetChildren()) do
				local ok, err = pcall(SD.all, f, 900 + i)
				if not ok then table.insert(out, "signs " .. f.Name .. ": " .. tostring(err)) end
				task.wait()
			end
			root:SetAttribute("Signed", true)
			table.insert(out, "signs done")
		end
	end
	table.insert(out, "tagged " .. X.tagDayNight())
	return table.concat(out, "; ")
end

return X
