-- HollowSignDress: swaps the city's flat placeholder signs for the detailed HollowSignKit signs and
-- adds street-level signage in front of open shops. Run once per district root:
--   local D = require(game.ServerStorage.HollowSignDress:Clone())
--   D.all(workspace.HollowCity.Districts.ent_3_4, 42)
-- Each step marks what it changed (attribute "Sign2") so running again skips finished work.
local CS = game:GetService("CollectionService")
local K = require(game.ServerStorage.HollowSignKit:Clone())
local D = {}
D.K = K

local function textOf(inst)
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("TextLabel") and d.Text ~= "" then return (d.Text:gsub("\n", "")) end
	end
	return nil
end

-- split a sign word into category + name when it starts with a known category word
local CATS = { "スナック", "カラオケ", "ラーメン", "居酒屋", "麻雀", "BAR", "喫茶", "焼鳥", "焼肉", "整骨院", "歯科", "クリニック", "美容室" }
local function splitWord(w)
	for _, c in ipairs(CATS) do
		if w:sub(1, #c) == c and #w > #c then return c, (w:sub(#c + 1):gsub("^%s+", "")) end
	end
	return "", w
end
D.splitWord = splitWord

local function overlapFree(cf, size, ignore)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = ignore or {}
	for _, p in ipairs(workspace:GetPartBoundsInBox(cf, size, op)) do
		if p.CanCollide or p.Transparency < 0.9 then return false end
	end
	return true
end

------------------------------------------------------------------ blades
function D.blades(root, rng)
	local n = 0
	for _, m in ipairs(root:GetDescendants()) do
		if m:IsA("Model") and m.Name == "BladeSign" and m.Parent then
			local fr = m:FindFirstChild("BladeSign__Frame")
			if fr then
				local cf = m.WorldPivot
				local H = fr.Size.Y
				local word = textOf(m)
				local host = m.Parent
				-- the old neon edge strip that ran down the blade's outer edge
				for _, p in ipairs(host:GetChildren()) do
					if p:IsA("BasePart") and p.Material == Enum.Material.Neon and math.abs(p.Size.Y - H) < 0.8
						and (p.Position - fr.Position).Magnitude < 6 then p:Destroy() end
				end
				local count = math.clamp(math.floor(H / 6.5 + 0.5), 1, 6)
				local used, tenants = {}, {}
				for i = 1, count do
					local fl = (count - i + 2) .. "F"
					tenants[i] = K.tenant(rng, fl, nil, used)
				end
				if word and word ~= "" then
					local c, nm = splitWord(word)
					tenants[1].cat, tenants[1].name = c, nm
				end
				m:Destroy()
				local b = K.tenantBlade(host, cf, { H = H, rng = rng, tenants = tenants })
				b:SetAttribute("Sign2", true)
				n += 1
			end
		end
	end
	return n
end

------------------------------------------------------------------ shop fronts: fascia + street-level signs
function D.shopfronts(root, rng)
	local stats = { lightbox = 0, letters = 0, wood = 0, vacant = 0, stand = 0, aframe = 0, nobori = 0, led = 0 }
	local used = {}
	for _, sf in ipairs(root:GetDescendants()) do
		if sf:IsA("Model") and sf.Name == "Shopfront" and not sf:GetAttribute("Sign2") then
			local face = sf:FindFirstChild("Shopfront__FasciaFace")
			local frameP = sf:FindFirstChild("Shopfront__Frame")
			if face and frameP then
				sf:SetAttribute("Sign2", true)
				local old = face:FindFirstChildOfClass("SurfaceGui")
				local open = old ~= nil
				local n = face.CFrame.LookVector
				local w, h = face.Size.X, face.Size.Y
				local t
				if open then
					t = K.shop(rng, used)
				elseif rng:NextNumber() < 0.35 then
					t = { cat = "", name = "テナント募集", en = "FOR RENT  ヨギリダイ不動産", phone = K.phone(rng), color = K.COLORS[4], style = "white" }
				end
				if t then
					local r = rng:NextNumber()
					local style = (not open) and "lightbox" or ((t.food and r < 0.3) and "wood") or ((r < 0.55) and "letters") or "lightbox"
					if old then old:Destroy() end
					if style == "lightbox" then
						-- re-skin the kit fascia's own face: it already has a housing
						face.Color = K.WHITE
						face.Transparency = 0
						local g = K.gui(face, Enum.NormalId.Front, math.clamp(math.floor(360 / w), 10, 24), true, 260)
						local f = K.frame(g, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), K.WHITE)
						K.drawHorizontal(f, t, { aspect = w / h })
					else
						face.Transparency = 1
						local cf = CFrame.lookAt(face.Position + n * 0.04, face.Position + n * 1.04)
						K.fascia(sf, cf, w, h + ((style == "wood") and 0.3 or 0), t, style, rng)
					end
					stats[open and style or "vacant"] += 1
				end
				-- street-level signs, only in front of open shops
				if open then
					local base = sf.WorldPivot
					local fw = frameP.Size.X
					local side = (rng:NextNumber() < 0.5) and -1 or 1
					local ign = { sf }
					local r1 = rng:NextNumber()
					if r1 < 0.42 then
						local cf = base * CFrame.new(side * (fw / 2 - 1.3), 0, -2.1) * CFrame.Angles(0, side * math.rad(30), 0)
						if overlapFree(cf * CFrame.new(0, 2, 0), Vector3.new(1.8, 3, 1.6), ign) then
							K.standSign(sf, cf, t, rng, 1.6); stats.stand += 1
						end
					elseif r1 < 0.62 and t.food then
						local cf = base * CFrame.new(side * (fw / 2 - 1.4), 0, -1.9) * CFrame.Angles(0, math.rad(90), 0)
						if overlapFree(cf * CFrame.new(0, 1.6, 0), Vector3.new(1.8, 2.6, 1.4), ign) then
							K.aFrame(sf, cf, rng); stats.aframe += 1
						end
					end
					if rng:NextNumber() < 0.22 then
						for k = 0, 1 do
							local cf = base * CFrame.new(-side * (fw / 2 - 0.5 - k * 2.1), 0, -1.1)
							if overlapFree(cf * CFrame.new(-0.8, 4, 0), Vector3.new(1.8, 6, 1.2), ign) then
								K.nobori(sf, cf, t, rng); stats.nobori += 1
							end
						end
					end
					if rng:NextNumber() < 0.18 then
						local top = base:PointToObjectSpace(face.Position).Y + h / 2
						local cf = base * CFrame.new(0, top + 0.75, 0)
						K.ledStrip(sf, cf, math.min(10, w * 0.6), rng); stats.led += 1
					end
				end
			end
		end
	end
	return stats
end

------------------------------------------------------------------ upper-floor signs and rooftop boards
-- The generated buildings carry plain "Part" signs with one SurfaceGui: wall signs on lit floors and
-- billboards on the roof (HollowCityBuilder.building).
function D.buildingSigns(root, rng)
	local st = { wallbox = 0, window = 0, rooftop = 0 }
	local list = {}
	for _, g in ipairs(root:GetDescendants()) do
		if g:IsA("SurfaceGui") and g.Parent and g.Parent.Name == "Part" and g.Face == Enum.NormalId.Front then
			local m = g.Parent.Parent
			if m and m:IsA("Model") and m:FindFirstChild("Body") then table.insert(list, g.Parent) end
		end
	end
	for _, p in ipairs(list) do
		local m = p.Parent
		local body = m.Body
		local top = body.Position.Y + body.Size.Y / 2
		local bottom = body.Position.Y - body.Size.Y / 2
		local rot = p.CFrame - p.Position
		if p.Position.Y > top then
			-- rooftop board: remove its two old posts, build the lattice billboard in the same spot
			local bw, bh = p.Size.X, p.Size.Y
			for _, q in ipairs(m:GetChildren()) do
				if q:IsA("BasePart") and q ~= p and math.abs(q.Size.X - 0.6) < 0.01 and math.abs(q.Size.Z - 0.6) < 0.01
					and q.Position.Y > top and q.Position.Y < p.Position.Y
					and (Vector3.new(q.Position.X, 0, q.Position.Z) - Vector3.new(p.Position.X, 0, p.Position.Z)).Magnitude < bw / 2 + 1 then
					q:Destroy()
				end
			end
			local cf = (CFrame.new(p.Position.X, top, p.Position.Z) * rot) * CFrame.new(0, 0, -0.95)
			p:Destroy()
			K.rooftop(m, cf, bw, bh, rng):SetAttribute("Sign2", true)
			st.rooftop += 1
		else
			local floorN = math.max(2, math.floor((p.Position.Y - bottom - 14) / 11) + 2)
			local t = K.tenant(rng, (p.Position.Y - bottom > 14) and (floorN .. "F") or nil)
			local back = p.CFrame * CFrame.new(0, 0, p.Size.Z / 2)
			local cf = CFrame.lookAt(back.Position, back.Position + p.CFrame.LookVector)
			local w, h = p.Size.X, p.Size.Y
			p:Destroy()
			if rng:NextNumber() < 0.6 then
				K.fascia(m, cf, w, h, t, "lightbox", rng):SetAttribute("Sign2", true)
				st.wallbox += 1
			else
				K.windowLettering(m, cf, math.min(w * 1.5, 12), h * 0.9, t):SetAttribute("Sign2", true)
				st.window += 1
			end
		end
	end
	return st
end

------------------------------------------------------------------ hero towers: re-face the stacked box signs
-- HeroBarTower "SignBox" and HeroZakkyo "KPanel" are already real 3D boxes with brackets; only their
-- faces were a single word. Keep the geometry, redraw both faces with the tenant panel layout.
function D.heroes(root, rng)
	local n = 0
	for _, tower in ipairs(root:GetChildren()) do
		local boxes = {}
		for _, p in ipairs(tower:GetDescendants()) do
			if p:IsA("BasePart") and (p.Name == "SignBox" or p.Name == "KPanel") and not p:GetAttribute("Sign2") then table.insert(boxes, p) end
		end
		table.sort(boxes, function(a, b) return a.Position.Y < b.Position.Y end)
		for i, p in ipairs(boxes) do
			local word = textOf(p) or K.pick(K.TENANTS, rng)[2]
			local c, nm = splitWord(word)
			local t = K.tenant(rng, (i + 1) .. "F")
			t.cat, t.name = c, nm
			local faces = {}
			for _, g in ipairs(p:GetChildren()) do
				if g:IsA("SurfaceGui") then table.insert(faces, g.Face); g:Destroy() end
			end
			if #faces == 0 then faces = { Enum.NormalId.Left, Enum.NormalId.Right } end
			local wS = (faces[1] == Enum.NormalId.Left or faces[1] == Enum.NormalId.Right) and p.Size.Z or p.Size.X
			local ppsu = 18
			t.px = Vector2.new(wS * ppsu, p.Size.Y * ppsu)
			p.Color = t.color
			for _, fc in ipairs(faces) do
				local g = K.gui(p, fc, ppsu, true, 450)
				local f = K.frame(g, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), K.WHITE)
				K.drawTenantVertical(f, t)
			end
			p:SetAttribute("Sign2", true)
			n += 1
		end
	end
	return n
end

function D.all(root, seed)
	local rng = Random.new(seed or 1)
	local a = D.blades(root, rng)
	local b = D.shopfronts(root, rng)
	local c = D.buildingSigns(root, rng)
	return a, b, c
end

return D
