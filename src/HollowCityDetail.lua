-- HollowCityDetail: realism pass run after HollowCityDress (installed in Studio 2026-12-08 by hand,
-- this file records the passes so a rebuilt district can be re-detailed).
-- Needs MaterialService.Hollow variants: HollowTile, HollowStone, HollowConcrete, HollowPlaster,
-- HollowBrickTile, HollowBrickRed, HollowSidewalk, HollowAsphalt, HollowSteel (AI-generated PBR sets).
local X = {}
local M = Enum.Material

-- 1. PBR materials on plain Parts (MeshParts keep their own UV-mapped materials)
function X.materials(root, seed)
	local rng = Random.new(seed or 42)
	local function setv(p, mat, v) p.Material = mat; p.MaterialVariant = v end
	for _, f in ipairs(root.Districts:GetChildren()) do
		local kind = f.Name:match("^(%a+)")
		for _, p in ipairs(f:GetDescendants()) do
			if p:IsA("Part") then
				if (p.Name == "Body" or p.Name == "BodyGround") and p.Material ~= M.Glass and p.MaterialVariant == "" then
					local r = rng:NextNumber()
					if kind == "office" then
						if r < 0.6 then setv(p, M.Granite, "HollowStone") else setv(p, M.Concrete, "HollowConcrete") end
					elseif kind == "residential" then
						if p.Size.Y < 30 then setv(p, M.Plaster, "HollowPlaster") elseif r < 0.5 then setv(p, M.CeramicTiles, "HollowTile") else setv(p, M.Brick, "HollowBrickTile") end
					else
						if r < 0.4 then setv(p, M.CeramicTiles, "HollowTile") elseif r < 0.65 then setv(p, M.Brick, "HollowBrickTile") elseif r < 0.8 then setv(p, M.Brick, "HollowBrickRed") else setv(p, M.Concrete, "HollowConcrete") end
					end
				elseif p.Material == M.Concrete then p.MaterialVariant = "HollowConcrete"
				elseif p.Material == M.Metal then p.MaterialVariant = "HollowSteel" end
			end
		end
		task.wait()
	end
	for _, p in ipairs(root.Ground:GetDescendants()) do
		if p:IsA("Part") then
			if p.Material == M.Asphalt then p.MaterialVariant = "HollowAsphalt"
			elseif p.Parent.Name == "Blocks" and p.Material == M.Concrete then setv(p, M.Pavement, "HollowSidewalk")
			elseif p.Material == M.Pavement then p.MaterialVariant = "HollowSidewalk" end
		end
	end
	for _, sub in ipairs({ root.Street, root.Rail }) do
		for _, p in ipairs(sub:GetDescendants()) do
			if p:IsA("Part") then
				if p.Material == M.Metal then p.MaterialVariant = "HollowSteel" elseif p.Material == M.Concrete then p.MaterialVariant = "HollowConcrete" end
			end
		end
	end
end

-- 2. windows: upper floors become a mix of dark reflective glass and lit rooms of varied
--    colour/brightness; ground-floor shop windows are tagged Win="shop"
function X.windows(root, seed)
	local rng = Random.new(seed or 11)
	local warm = { Color3.fromRGB(255, 200, 130), Color3.fromRGB(255, 214, 160), Color3.fromRGB(240, 228, 205) }
	local cool = { Color3.fromRGB(210, 225, 245), Color3.fromRGB(235, 240, 250), Color3.fromRGB(190, 210, 240) }
	local shopPal = { Color3.fromRGB(240, 232, 215), Color3.fromRGB(255, 220, 175), Color3.fromRGB(225, 235, 245) }
	for _, f in ipairs(root.Districts:GetChildren()) do
		local office, res = f.Name:find("office") ~= nil, f.Name:find("residential") ~= nil
		for _, p in ipairs(f:GetDescendants()) do
			if p:IsA("Part") and p.Material == M.Neon and not p:GetAttribute("Win") then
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
						p.Material = M.Glass; p.Color = Color3.fromRGB(26, 31, 40); p.Reflectance = 0.12
						p:SetAttribute("Win", "dark")
					end
				end
			end
		end
		task.wait()
	end
end

-- 3. shops: split each shop building's Body into an upper Body and a BodyGround pushed back R
--    studs, so the shop is a real recessed room: floor, soffit, side walls, wall shelving with
--    stock, a counter or gondola, ceiling light strips, one PointLight, and glass at the facade.
function X.shops(root, seed)
	local rng = Random.new(seed or 33)
	local prod = { Color3.fromRGB(200, 60, 50), Color3.fromRGB(60, 120, 190), Color3.fromRGB(230, 200, 80), Color3.fromRGB(80, 160, 90), Color3.fromRGB(230, 230, 225), Color3.fromRGB(240, 150, 60) }
	local shelfCol = { Color3.fromRGB(225, 225, 220), Color3.fromRGB(120, 85, 55), Color3.fromRGB(40, 40, 44) }
	local function mk(parent, size, cf, col, mat, name)
		local p = Instance.new("Part")
		p.Anchored = true; p.CanTouch = false; p.CastShadow = false
		p.Size = size; p.CFrame = cf; p.Color = col; p.Material = mat or M.SmoothPlastic; p.Name = name or "Int"
		p.Parent = parent
		return p
	end
	local bldgs = {}
	for _, w in ipairs(root.Districts:GetDescendants()) do
		if w:IsA("Part") and w:GetAttribute("Win") == "shop" then bldgs[w.Parent] = true end
	end
	local built = 0
	for m in pairs(bldgs) do
		local body = m:FindFirstChild("Body")
		if not body or m:GetAttribute("Recessed") then continue end
		local shops = {}
		for _, w in ipairs(m:GetChildren()) do if w:IsA("Part") and w:GetAttribute("Win") == "shop" then table.insert(shops, w) end end
		local rel = body.CFrame:PointToObjectSpace(shops[1].Position)
		local hs = body.Size / 2
		local axis, sgn
		if math.abs(math.abs(rel.Z) - hs.Z) < 1 then axis, sgn = "Z", math.sign(rel.Z)
		elseif math.abs(math.abs(rel.X) - hs.X) < 1 then axis, sgn = "X", math.sign(rel.X)
		else continue end
		local ok = true
		for _, w in ipairs(shops) do
			local r = body.CFrame:PointToObjectSpace(w.Position)
			if math.abs(r[axis] - sgn * hs[axis]) > 1 then ok = false end
		end
		if not ok then continue end
		local outDir = body.CFrame:VectorToWorldSpace(axis == "Z" and Vector3.new(0, 0, sgn) or Vector3.new(sgn, 0, 0))
		local into = -outDir
		local baseY = body.Position.Y - hs.Y
		local gtop = 0
		for _, w in ipairs(shops) do gtop = math.max(gtop, w.Position.Y + w.Size.Y / 2) end
		local gf = gtop - baseY + 0.4
		local R = math.clamp(body.Size[axis] * 0.35, 4, 7)
		local upper = body:Clone()
		upper.Size = Vector3.new(body.Size.X, body.Size.Y - gf, body.Size.Z)
		upper.CFrame = body.CFrame + Vector3.new(0, gf / 2, 0)
		local lowerSize = axis == "Z" and Vector3.new(body.Size.X, gf, body.Size.Z - R) or Vector3.new(body.Size.X - R, gf, body.Size.Z)
		local lower = body:Clone()
		lower.Name = "BodyGround"; lower.Size = lowerSize
		lower.CFrame = body.CFrame - Vector3.new(0, (body.Size.Y - gf) / 2, 0) + into * (R / 2)
		for _, c in ipairs(lower:GetChildren()) do c:Destroy() end
		upper.Parent = m; lower.Parent = m; body:Destroy()
		local front = lower.Position - into * (lowerSize[axis] / 2)
		local facade = front - into * R
		local widthVec = upper.CFrame:VectorToWorldSpace(axis == "Z" and Vector3.new(1, 0, 0) or Vector3.new(0, 0, 1))
		local W = axis == "Z" and upper.Size.X or upper.Size.Z
		local function at(pos) return CFrame.lookAt(pos, pos + outDir) end
		local mid = (facade + front) / 2
		mk(m, Vector3.new(W, 0.3, R), at(Vector3.new(mid.X, baseY + gf - 0.15, mid.Z)), Color3.fromRGB(60, 58, 56), M.SmoothPlastic, "Soffit")
		mk(m, Vector3.new(W, 0.2, R), at(Vector3.new(mid.X, baseY + 0.9, mid.Z)), Color3.fromRGB(190, 185, 178), M.CeramicTiles, "ShopFloor").MaterialVariant = "HollowTile"
		for _, w in ipairs(shops) do
			local ww, h = math.max(w.Size.X, w.Size.Z), w.Size.Y
			local cx = w.Position:Dot(widthVec)
			local wallC = Vector3.new(0, w.Position.Y, 0) + front * Vector3.new(1, 0, 1) - widthVec * front:Dot(widthVec) + widthVec * cx
			local inner = w.Color
			w.Material = M.SmoothPlastic; w.Color = inner:Lerp(Color3.new(1, 1, 1), 0.4)
			w.CFrame = at(wallC - into * 0.2); w.Size = Vector3.new(ww, h, 0.4); w.Name = "ShopBackWall"
			local g = Instance.new("Model"); g.Name = "ShopInterior"
			local floorY = baseY + 1.0
			local base = at(Vector3.new(wallC.X, floorY, wallC.Z)) -- -Z (LookVector) points out to the street
			for s = -1, 1, 2 do mk(g, Vector3.new(0.3, h, R), base * CFrame.new(s * ww / 2, h / 2, -R / 2), Color3.fromRGB(70, 66, 62)) end
			local sc = shelfCol[rng:NextInteger(1, 3)]
			local x = -ww / 2 + 0.6
			while x < ww / 2 - 1 do
				local sw = math.min(rng:NextNumber(2.5, 4), ww / 2 - 0.4 - x)
				if sw < 1.5 then break end
				local sh = rng:NextNumber(4, 6.5)
				local back = mk(g, Vector3.new(sw, sh, 0.2), base * CFrame.new(x + sw / 2, sh / 2, -0.3), sc)
				for s = -1, 1, 2 do mk(g, Vector3.new(0.15, sh, 1.3), back.CFrame * CFrame.new(s * (sw / 2 - 0.075), 0, -0.6), sc) end
				for k = 1, 4 do
					local y = sh * k / 5
					mk(g, Vector3.new(sw, 0.12, 1.2), base * CFrame.new(x + sw / 2, y, -0.8), sc:Lerp(Color3.new(), 0.2))
					local j = 0
					while j < sw - 0.4 do
						if rng:NextNumber() < 0.45 then
							local ph, pw = rng:NextNumber(0.4, 0.8), rng:NextNumber(0.25, 0.45)
							mk(g, Vector3.new(pw, ph, 0.5), base * CFrame.new(x + 0.25 + j + pw / 2, y + 0.06 + ph / 2, -1.0), prod[rng:NextInteger(1, #prod)])
						end
						j += rng:NextNumber(0.35, 0.6)
					end
				end
				x += sw + rng:NextNumber(0.2, 1)
			end
			if rng:NextNumber() < 0.5 then
				local cw = math.min(ww * 0.45, 6)
				local c = mk(g, Vector3.new(cw, 3.4, 1.4), base * CFrame.new(rng:NextNumber(-ww / 4, ww / 4), 1.7, -R * 0.62), Color3.fromRGB(150, 110, 75), M.Wood)
				mk(g, Vector3.new(cw + 0.2, 0.2, 1.6), c.CFrame * CFrame.new(0, 1.8, 0), Color3.fromRGB(230, 226, 218))
			else
				local gw = math.min(ww * 0.5, 7)
				mk(g, Vector3.new(gw, 3.2, 1.6), base * CFrame.new(0, 1.6, -R * 0.6), sc)
				for k = 1, 2 do
					local j = 0
					while j < gw - 0.5 do
						if rng:NextNumber() < 0.5 then
							local ph = rng:NextNumber(0.4, 0.7)
							mk(g, Vector3.new(0.35, ph, 1.4), base * CFrame.new(-gw / 2 + 0.3 + j, 1.05 * k + ph / 2 + 0.2, -R * 0.6), prod[rng:NextInteger(1, #prod)])
						end
						j += 0.5
					end
				end
			end
			for k = -1, 1, 2 do mk(g, Vector3.new(ww * 0.7, 0.12, 0.5), base * CFrame.new(0, gf - 1.25, -R / 2 + k * R * 0.22), Color3.fromRGB(255, 245, 230), M.Neon) end
			local lp = mk(g, Vector3.new(0.2, 0.2, 0.2), base * CFrame.new(0, gf - 2, -R * 0.45), Color3.new(), M.SmoothPlastic, "LightAnchor")
			lp.Transparency = 1
			local L = Instance.new("PointLight")
			L.Range = math.max(ww, R) + 6; L.Brightness = 1.4; L.Shadows = false
			L.Color = inner:Lerp(Color3.new(1, 1, 1), 0.6); L.Parent = lp
			local gl = mk(g, Vector3.new(ww, h, 0.1), base * CFrame.new(0, w.Position.Y - floorY, -R + 0.15), Color3.fromRGB(170, 190, 200), M.Glass, "ShopGlass")
			gl.Transparency = 0.8; gl.Reflectance = 0.2
			for _, p in ipairs(g:GetChildren()) do
				if p ~= gl then p.CanCollide = false; p.CanQuery = false end
			end
			g.Parent = m
		end
		m:SetAttribute("Recessed", true)
		built += 1
		if built % 5 == 0 then task.wait() end
	end
	return built
end

function X.run(root)
	root = root or workspace.HollowCity
	X.materials(root); X.windows(root); return X.shops(root)
end

return X
