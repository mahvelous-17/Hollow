-- HollowDetail: a close-up detail pass that post-processes existing lab models by part name.
-- Every function is idempotent (it marks what it touched with an attribute).
--   roofs:      kawara tile rows (round ribs down the slope), eave tile ends, layered ridge with
--               onigawara end blocks, barge boards on the gables; tin roofs get standing seams
--   windows:    paper shoji with a kumiko grid behind the upper glass (warm when lit)
--   doors:      mid rail, frosted lower panel, pull handles, threshold rail
--   ac:         round fan guard with spokes, side fins, a refrigerant duct down the wall
--   wear:       base grime band, rain streaks under sills and AC, a few plaster patches
--   wiring:     service drop from the street side to a meter and a ceramic insulator
--   lamps:      Japanese street lamp (tapered pole, arm, flat LED head, base, number plate)
--   vending:    header panel, button row, coin slot/return, take-out flap, side ads, stickers
--   benches:    slatted seat and backrest
local CS = game:GetService("CollectionService")
local X = {}

local function P(parent, name, size, cf, col, mat, props)
	local p = Instance.new("Part")
	p.Name = name; p.Size = size; p.CFrame = cf; p.Color = col
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = true; p.CanTouch = false; p.CanQuery = false; p.CanCollide = false
	p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
	if size.Magnitude < 2 then p.CastShadow = false end
	if props then for k, v in pairs(props) do p[k] = v end end
	p.Parent = parent
	return p
end
local function cyl(parent, name, len, dia, cf, col, mat, props)
	-- cylinder whose axis runs along cf's X axis
	local p = P(parent, name, Vector3.new(len, dia, dia), cf, col, mat, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end
local function done(inst, key)
	if inst:GetAttribute(key) then return true end
	inst:SetAttribute(key, true)
	return false
end

---------------------------------------------------------------------------------------------- roofs
function X.roof(model)
	if done(model, "DetailRoof") then return 0 end
	local n = 0
	local slabs, ridge, gables = {}, nil, {}
	for _, c in ipairs(model:GetChildren()) do
		if c.Name == "Roof" or c.Name == "Hisashi" then table.insert(slabs, c)
		elseif c.Name == "Ridge" then ridge = c
		elseif c.Name == "Gable" then table.insert(gables, c) end
	end
	for _, s in ipairs(slabs) do
		local tin = s.Material == Enum.Material.CorrodedMetal
		-- remove the old painted course lines that sat on this slab
		for _, c in ipairs(model:GetChildren()) do
			if c.Name == "TileCourse" and (c.Position - s.Position).Magnitude < s.Size.Magnitude / 2 + 0.5 then c:Destroy() end
		end
		local Wd, L = s.Size.X, s.Size.Z
		local top = s.CFrame * CFrame.new(0, s.Size.Y / 2, 0)
		if tin then
			-- standing seams every 1.3 studs, running down the slope
			for k = 0, math.floor(Wd / 1.3) do
				P(model, "Seam", Vector3.new(0.12, 0.18, L), top * CFrame.new(-Wd / 2 + 0.3 + k * 1.3, 0.09, 0), s.Color:Lerp(Color3.fromRGB(60, 40, 30), 0.3), Enum.Material.CorrodedMetal)
				n += 1
			end
			-- rust bleed at the eave
			P(model, "RustEdge", Vector3.new(Wd, 0.04, 0.8), top * CFrame.new(0, 0.02, (s.CFrame.LookVector.Y > 0) and L / 2 - 0.4 or -L / 2 + 0.4), Color3.fromRGB(110, 54, 30), Enum.Material.CorrodedMetal)
		else
			-- kawara: convex round tiles (ribs) every 0.95 studs down the slope
			local pitch = 0.95
			for k = 0, math.floor((Wd - 0.4) / pitch) do
				local x = -Wd / 2 + 0.35 + k * pitch
				cyl(model, "Kawara", L, 0.42, top * CFrame.new(x, 0.1, 0) * CFrame.Angles(0, math.pi / 2, 0), s.Color:Lerp(Color3.new(), 0.12), Enum.Material.Slate)
				n += 1
			end
			-- round tile ends along the eave edge (lower end of the slab)
			local lowZ = (s.CFrame.LookVector.Y < 0) and -L / 2 or L / 2
			-- the end whose world height is lower is the eave
			local a = (s.CFrame * CFrame.new(0, 0, -L / 2)).Position.Y
			local b = (s.CFrame * CFrame.new(0, 0, L / 2)).Position.Y
			lowZ = (a < b) and -L / 2 or L / 2
			P(model, "EaveTileRow", Vector3.new(Wd, 0.35, 0.35), top * CFrame.new(0, 0.05, lowZ), s.Color:Lerp(Color3.new(), 0.3), Enum.Material.Slate)
			for k = 0, math.floor((Wd - 0.4) / pitch) do
				local x = -Wd / 2 + 0.35 + k * pitch
				local disc = cyl(model, "TileEnd", 0.12, 0.5, top * CFrame.new(x, 0.12, lowZ + (lowZ > 0 and 0.05 or -0.05)) * CFrame.Angles(0, math.pi / 2, 0), s.Color:Lerp(Color3.new(), 0.35), Enum.Material.Slate)
				n += 1
			end
		end
	end
	if ridge then
		-- layered ridge: two noshi courses + a round cap, onigawara blocks at both ends
		local r = ridge
		P(model, "RidgeNoshi", Vector3.new(r.Size.X, 0.25, r.Size.Z + 0.25), r.CFrame * CFrame.new(0, -0.15, 0), r.Color:Lerp(Color3.new(1, 1, 1), 0.05), Enum.Material.Slate)
		cyl(model, "RidgeCap", r.Size.X, 0.6, r.CFrame * CFrame.new(0, 0.4, 0), r.Color, Enum.Material.Slate)
		for sx = -1, 1, 2 do
			local oni = P(model, "Onigawara", Vector3.new(0.4, 1.4, 1.2), r.CFrame * CFrame.new(sx * (r.Size.X / 2 + 0.1), 0.4, 0), r.Color:Lerp(Color3.new(), 0.2), Enum.Material.Slate)
			P(model, "OniFin", Vector3.new(0.3, 0.7, 1.6), oni.CFrame * CFrame.new(0, 0.6, 0), r.Color:Lerp(Color3.new(), 0.2), Enum.Material.Slate)
		end
		n += 6
	end
	-- barge boards (hafu) along each gable's sloped edge
	for _, g in ipairs(gables) do
		local sz = g.Size
		local len = math.sqrt(sz.Y ^ 2 + sz.Z ^ 2)
		local ang = math.atan2(sz.Y, sz.Z)
		-- the wedge slope runs from (y=-h/2, z=-d/2) up to (y=+h/2, z=+d/2) in wedge space
		local side = (g.Position - model.WorldPivot.Position):Dot(model.WorldPivot.RightVector) > 0 and 1 or -1
		local hcf = g.CFrame * CFrame.Angles(-ang, 0, 0)
		hcf = hcf + model.WorldPivot.RightVector * side * 0.32 + Vector3.new(0, 0.3, 0)
		P(model, "Hafu", Vector3.new(0.25, 0.6, len + 1.2), hcf, Color3.fromRGB(56, 42, 32), Enum.Material.WoodPlanks)
		n += 1
	end
	return n
end

---------------------------------------------------------------------------------------------- windows
function X.windows(model)
	if done(model, "DetailWin") then return 0 end
	local n = 0
	for _, w in ipairs(model:GetChildren()) do
		if w.Name == "UpperWin" then
			local lit = w.Material == Enum.Material.Neon or CS:HasTag(w, "HollowNeon")
			-- glass in front, paper screen 0.35 behind it, kumiko grid on the paper
			w.Material = Enum.Material.Glass; w.Color = Color3.fromRGB(150, 170, 180); w.Transparency = 0.7
			CS:RemoveTag(w, "HollowNeon")
			local back = w.CFrame * CFrame.new(0, 0, 0.45)
			local paper = P(model, "ShojiPaper", Vector3.new(w.Size.X - 0.2, w.Size.Y - 0.2, 0.06), back, lit and Color3.fromRGB(255, 226, 180) or Color3.fromRGB(232, 224, 206), lit and Enum.Material.Neon or Enum.Material.SmoothPlastic)
			if lit then CS:AddTag(paper, "HollowNeon"); paper:SetAttribute("DayColor", Color3.fromRGB(240, 232, 214)) end
			for k = 1, math.floor(w.Size.X / 0.8) do
				P(model, "Kumiko", Vector3.new(0.05, w.Size.Y - 0.2, 0.08), back * CFrame.new(-w.Size.X / 2 + k * 0.8, 0, -0.06), Color3.fromRGB(120, 90, 60), Enum.Material.Wood)
				n += 1
			end
			for k = 1, 3 do
				P(model, "Kumiko", Vector3.new(w.Size.X - 0.2, 0.05, 0.08), back * CFrame.new(0, -w.Size.Y / 2 + k * w.Size.Y / 4, -0.06), Color3.fromRGB(120, 90, 60), Enum.Material.Wood)
			end
			-- one screen slid half open on some windows: a dark gap reveals the room
			if (w.Position.X + w.Position.Z) % 3 < 1 then
				P(model, "RoomGap", Vector3.new(w.Size.X / 3, w.Size.Y - 0.3, 0.05), back * CFrame.new(w.Size.X / 3, 0, -0.1), lit and Color3.fromRGB(120, 80, 50) or Color3.fromRGB(30, 26, 22))
			end
			-- sill flashing + rain streak under it
			P(model, "SillFlash", Vector3.new(w.Size.X + 0.6, 0.08, 0.5), w.CFrame * CFrame.new(0, -w.Size.Y / 2 - 0.3, -0.35), Color3.fromRGB(120, 118, 112), Enum.Material.Metal)
			n += 6
		end
	end
	return n
end

---------------------------------------------------------------------------------------------- doors
function X.doors(model)
	if done(model, "DetailDoor") then return 0 end
	local n = 0
	for _, g in ipairs(model:GetChildren()) do
		if g.Name == "DoorGlass" then
			local cf, s = g.CFrame, g.Size
			-- two sliding leaves: frames, mid rail, frosted lower panel, pull handles
			for leaf = -1, 1, 2 do
				local lc = cf * CFrame.new(leaf * s.X / 4, 0, leaf * 0.06)
				for sx = -1, 1, 2 do P(model, "LeafStile", Vector3.new(0.16, s.Y, 0.14), lc * CFrame.new(sx * (s.X / 4 - 0.08), 0, -0.05), Color3.fromRGB(90, 66, 46), Enum.Material.Wood) end
				P(model, "LeafRail", Vector3.new(s.X / 2, 0.16, 0.14), lc * CFrame.new(0, s.Y / 2 - 0.08, -0.05), Color3.fromRGB(90, 66, 46), Enum.Material.Wood)
				P(model, "LeafRail", Vector3.new(s.X / 2, 0.16, 0.14), lc * CFrame.new(0, -s.Y / 2 + 0.08, -0.05), Color3.fromRGB(90, 66, 46), Enum.Material.Wood)
				P(model, "LeafMid", Vector3.new(s.X / 2, 0.14, 0.14), lc * CFrame.new(0, -s.Y / 2 + 2.2, -0.05), Color3.fromRGB(90, 66, 46), Enum.Material.Wood)
				P(model, "Frosted", Vector3.new(s.X / 2 - 0.3, 2.1, 0.05), lc * CFrame.new(0, -s.Y / 2 + 1.15, -0.02), Color3.fromRGB(226, 230, 228), Enum.Material.Glass, { Transparency = 0.25 })
				P(model, "Pull", Vector3.new(0.08, 0.6, 0.1), lc * CFrame.new(-leaf * (s.X / 4 - 0.35), 0, -0.13), Color3.fromRGB(180, 160, 110), Enum.Material.Metal)
				n += 8
			end
			P(model, "Threshold", Vector3.new(s.X + 0.4, 0.1, 0.5), cf * CFrame.new(0, -s.Y / 2 - 0.05, 0), Color3.fromRGB(150, 150, 146), Enum.Material.Metal)
			-- a small paper notice taped to the glass
			local note = P(model, "Notice", Vector3.new(0.7, 0.9, 0.02), cf * CFrame.new(s.X / 4 - 0.6, 0.6, -0.08), Color3.fromRGB(250, 248, 236))
			local sg = Instance.new("SurfaceGui"); sg.Face = Enum.NormalId.Front; sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; sg.PixelsPerStud = 60
			local t = Instance.new("TextLabel"); t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = 1; t.TextScaled = true
			t.Font = Enum.Font.Antique; t.TextColor3 = Color3.fromRGB(40, 40, 40); t.Text = "営業中\n11:00\n|\n21:00"; t.Parent = sg; sg.Parent = note
			n += 2
		end
	end
	return n
end

---------------------------------------------------------------------------------------------- AC units
function X.ac(model)
	if done(model, "DetailAC") then return 0 end
	local n = 0
	for _, a in ipairs(model:GetDescendants()) do
		if a:IsA("BasePart") and (a.Name == "AC" or a.Name == "ACBody") and a.Size.X > 1.5 then
			local s = a.Size
			-- which face is the grille? the face pointing away from the model's interior: use -Z (front) by convention
			local front = a.CFrame * CFrame.new(0, 0, -s.Z / 2 - 0.02)
			local fx = -s.X * 0.15
			local d = math.min(s.Y, s.X * 0.6) - 0.2
			cyl(model, "FanGuard", 0.06, d, front * CFrame.new(fx, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(46, 46, 48), Enum.Material.Metal, { Transparency = 0.35 })
			cyl(model, "FanHub", 0.1, d * 0.22, front * CFrame.new(fx, 0, -0.04) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(200, 200, 196), Enum.Material.Metal)
			for k = 0, 3 do
				P(model, "GuardSpoke", Vector3.new(d, 0.05, 0.05), front * CFrame.new(fx, 0, -0.05) * CFrame.Angles(0, 0, k * math.pi / 4), Color3.fromRGB(150, 150, 150), Enum.Material.Metal)
			end
			-- side fins on the other half
			for k = 0, 5 do
				P(model, "Fin", Vector3.new(0.04, s.Y - 0.4, 0.05), front * CFrame.new(s.X * 0.3 + (k - 2.5) * 0.12, 0, 0), Color3.fromRGB(170, 170, 166), Enum.Material.Metal)
			end
			P(model, "Badge", Vector3.new(0.4, 0.12, 0.02), front * CFrame.new(s.X / 2 - 0.35, -s.Y / 2 + 0.2, 0), Color3.fromRGB(60, 90, 160))
			-- refrigerant duct: short run to the wall then down
			local base = a.CFrame * CFrame.new(s.X / 2 + 0.15, -s.Y / 2 + 0.3, s.Z / 2 - 0.2)
			local drop = math.min(6, base.Position.Y - 1)
			if drop > 1.5 then
				P(model, "DuctCover", Vector3.new(0.3, drop, 0.3), base * CFrame.new(0, -drop / 2, 0), Color3.fromRGB(226, 222, 212), Enum.Material.SmoothPlastic)
			end
			n += 14
		end
	end
	return n
end

---------------------------------------------------------------------------------------------- wear
function X.wear(model, seed)
	if done(model, "DetailWear") then return 0 end
	local rng = Random.new(seed or 1)
	local n = 0
	for _, w in ipairs(model:GetChildren()) do
		if (w.Name == "SideWall" or w.Name == "UpperFront" or w.Name == "BackWall") and w:IsA("BasePart") then
			local s = w.Size
			-- outer face: SideWalls face +-X, Upper/Back face -Z / +Z
			local faces
			if w.Name == "SideWall" then
				local sign = (w.Position - model.WorldPivot.Position):Dot(model.WorldPivot.RightVector) > 0 and 1 or -1
				faces = { { CFrame.new(sign * (s.X / 2 + 0.02), 0, 0) * CFrame.Angles(0, sign * math.pi / 2, 0), s.Z } }
			elseif w.Name == "UpperFront" then
				faces = { { CFrame.new(0, 0, -s.Z / 2 - 0.02), s.X } }
			else
				faces = { { CFrame.new(0, 0, s.Z / 2 + 0.02) * CFrame.Angles(0, math.pi, 0), s.X } }
			end
			for _, f in ipairs(faces) do
				local fc = w.CFrame * f[1]
				local fw = f[2]
				-- grime band at the base of tall walls
				if s.Y > 10 then
					P(model, "BaseGrime", Vector3.new(fw - 0.1, 1.6, 0.02), fc * CFrame.new(0, -s.Y / 2 + 0.8, 0), Color3.fromRGB(40, 36, 30), nil, { Transparency = 0.55 })
				end
				-- 2-4 rain streaks from the top
				for k = 1, rng:NextInteger(2, 4) do
					local len = rng:NextNumber(2, 6)
					P(model, "Streak", Vector3.new(rng:NextNumber(0.15, 0.4), len, 0.02), fc * CFrame.new(rng:NextNumber(-fw / 2 + 0.6, fw / 2 - 0.6), s.Y / 2 - len / 2 - 0.2, -0.01), Color3.fromRGB(60, 56, 50), nil, { Transparency = rng:NextNumber(0.6, 0.8) })
					n += 1
				end
				-- a plaster patch (repair) on some walls
				if w.Material == Enum.Material.Plaster and rng:NextNumber() < 0.6 then
					P(model, "Patch", Vector3.new(rng:NextNumber(1, 2.5), rng:NextNumber(0.8, 1.8), 0.02), fc * CFrame.new(rng:NextNumber(-fw / 3, fw / 3), rng:NextNumber(-s.Y / 4, s.Y / 4), -0.015), w.Color:Lerp(Color3.new(1, 1, 1), 0.12), Enum.Material.Plaster)
					n += 1
				end
				n += 1
			end
		end
	end
	return n
end

---------------------------------------------------------------------------------------------- wiring
function X.wiring(model)
	if done(model, "DetailWire") then return 0 end
	local meter
	for _, c in ipairs(model:GetChildren()) do if c.Name == "Meter" then meter = c end end
	if not meter then return 0 end
	local O = model.WorldPivot
	local mtop = meter.Position + Vector3.new(0, meter.Size.Y / 2, 0)
	-- insulator bracket under the eave, cable from the bracket to the meter, and a drop toward the street
	local bracket = (O * CFrame.new(O:PointToObjectSpace(meter.Position).X, 16.5, -0.3)).Position
	P(model, "Insulator", Vector3.new(0.25, 0.35, 0.25), CFrame.new(bracket), Color3.fromRGB(236, 236, 228))
	P(model, "Bracket", Vector3.new(0.1, 0.1, 0.6), CFrame.lookAt(bracket + O.LookVector * 0.3, bracket), Color3.fromRGB(60, 60, 60), Enum.Material.Metal)
	local function wire(a, b)
		local mid = (a + b) / 2
		P(model, "Wire", Vector3.new(0.07, 0.07, (b - a).Magnitude), CFrame.lookAt(mid, b), Color3.fromRGB(20, 20, 20))
	end
	wire(bracket, mtop + Vector3.new(0, 0.1, 0))
	return 5
end

---------------------------------------------------------------------------------------------- lamps
function X.lamp(lampModel)
	if done(lampModel, "DetailLamp") then return 0 end
	local post = lampModel:FindFirstChild("Post")
	local head = lampModel:FindFirstChild("Head")
	if not post or not head then return 0 end
	local base = post.Position - Vector3.new(0, post.Size.Y / 2, 0)
	local light = head:FindFirstChildOfClass("PointLight")
	-- rebuild: base plinth, tapered two-section pole, arm, flat LED head, number plate
	for _, c in ipairs(lampModel:GetChildren()) do if c:IsA("BasePart") and c ~= head then c:Destroy() end end
	local GREY = Color3.fromRGB(120, 124, 128)
	cyl(lampModel, "Plinth", 0.5, 0.9, CFrame.new(base + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(90, 92, 94), Enum.Material.Metal)
	cyl(lampModel, "PoleLow", 5, 0.5, CFrame.new(base + Vector3.new(0, 3, 0)) * CFrame.Angles(0, 0, math.pi / 2), GREY, Enum.Material.Metal)
	cyl(lampModel, "PoleHigh", 5, 0.36, CFrame.new(base + Vector3.new(0, 7.8, 0)) * CFrame.Angles(0, 0, math.pi / 2), GREY, Enum.Material.Metal)
	P(lampModel, "Collar", Vector3.new(0.6, 0.2, 0.6), CFrame.new(base + Vector3.new(0, 5.5, 0)), Color3.fromRGB(90, 92, 94), Enum.Material.Metal)
	local lk = lampModel:GetPivot().LookVector
	local dir = Vector3.new(lk.X, 0, lk.Z).Unit
	P(lampModel, "Door", Vector3.new(0.3, 0.9, 0.05), CFrame.lookAt(base + Vector3.new(0, 1.4, 0) - dir * 0.26, base - dir * 2 + Vector3.new(0, 1.4, 0)), Color3.fromRGB(100, 104, 108), Enum.Material.Metal)
	local armEnd = base + Vector3.new(0, 10.1, 0) + dir * 2
	P(lampModel, "Arm", Vector3.new(0.22, 0.22, 2.2), CFrame.lookAt(base + Vector3.new(0, 10.1, 0) + dir * 1, base + Vector3.new(0, 10.1, 0) + dir * 3), GREY, Enum.Material.Metal)
	head.Size = Vector3.new(0.7, 0.18, 1.7); head.CFrame = CFrame.lookAt(armEnd + dir * 0.3 + Vector3.new(0, -0.18, 0), armEnd + dir * 2 + Vector3.new(0, -0.18, 0))
	head.Color = Color3.fromRGB(255, 240, 220)
	P(lampModel, "Housing", Vector3.new(0.9, 0.3, 1.9), CFrame.lookAt(armEnd + dir * 0.3 + Vector3.new(0, 0.06, 0), armEnd + dir * 2 + Vector3.new(0, 0.06, 0)), Color3.fromRGB(70, 72, 76), Enum.Material.Metal)
	local plate = P(lampModel, "NumberPlate", Vector3.new(0.5, 0.8, 0.04), CFrame.lookAt(base + Vector3.new(0, 4.5, 0) + dir * 0.27, base + Vector3.new(0, 4.5, 0) + dir * 2), Color3.fromRGB(240, 240, 232))
	local sg = Instance.new("SurfaceGui"); sg.Face = Enum.NormalId.Front; sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; sg.PixelsPerStud = 60
	local t = Instance.new("TextLabel"); t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = 1; t.TextScaled = true
	t.Font = Enum.Font.GothamBold; t.TextColor3 = Color3.fromRGB(30, 30, 30); t.Text = "夜霧\n" .. tostring(math.floor(math.abs(base.X * 7 + base.Z) % 90 + 10)); t.Parent = sg; sg.Parent = plate
	if light then
		light:Destroy()
		local s = Instance.new("SpotLight"); s.Face = Enum.NormalId.Bottom; s.Angle = 110; s.Range = 18; s.Brightness = 1.6
		s.Color = Color3.fromRGB(255, 226, 190); s.Shadows = false; s.Parent = head
		CS:AddTag(s, "HollowNightLight")
	end
	return 10
end

---------------------------------------------------------------------------------------------- vending machines
function X.vending(v)
	if done(v, "DetailVend") then return 0 end
	local body = v:FindFirstChild("Body")
	if not body then return 0 end
	local s = body.Size
	local col = body.Color
	-- y values below are heights above the ground; front face is the body's -Z face
	local function at(x, y, dz) return body.CFrame * CFrame.new(x, y - s.Y / 2, -s.Z / 2 - (dz or 0.02)) end
	local rng = Random.new(math.floor(body.Position.X * 13 + body.Position.Z))
	P(v, "Header", Vector3.new(s.X - 0.3, 0.3, 0.05), at(0, s.Y - 0.2), col:Lerp(Color3.new(1, 1, 1), 0.35), Enum.Material.Neon)
	P(v, "DisplayFrame", Vector3.new(3.2, 3.2, 0.04), at(0, 4.3, 0.005), Color3.fromRGB(190, 190, 186), Enum.Material.Metal)
	-- selection buttons in a strip under the display
	for c = 0, 5 do
		P(v, "Button", Vector3.new(0.24, 0.12, 0.05), at(-1.3 + c * 0.36, 2.55, 0.03), (rng:NextNumber() < 0.2) and Color3.fromRGB(255, 70, 60) or Color3.fromRGB(90, 220, 255), Enum.Material.Neon)
		P(v, "Price", Vector3.new(0.28, 0.1, 0.04), at(-1.3 + c * 0.36, 2.38, 0.03), Color3.fromRGB(245, 245, 240))
	end
	-- control column: coin slot, IC reader, bill slot, coin return
	local cx = s.X / 2 - 0.5
	P(v, "ControlPanel", Vector3.new(0.7, 1.25, 0.05), at(cx, 1.9), Color3.fromRGB(205, 205, 200), Enum.Material.Metal)
	P(v, "ICReader", Vector3.new(0.5, 0.3, 0.06), at(cx, 2.3, 0.05), Color3.fromRGB(40, 130, 210), Enum.Material.Neon)
	P(v, "CoinSlot", Vector3.new(0.06, 0.22, 0.06), at(cx - 0.12, 1.95, 0.05), Color3.fromRGB(20, 20, 20))
	P(v, "BillSlot", Vector3.new(0.4, 0.05, 0.06), at(cx, 1.72, 0.05), Color3.fromRGB(20, 20, 20))
	P(v, "CoinReturn", Vector3.new(0.35, 0.22, 0.1), at(cx, 1.45, 0.06), Color3.fromRGB(60, 60, 60), Enum.Material.Metal)
	P(v, "SlotFrame", Vector3.new(2.8, 0.9, 0.04), at(0, 0.9, 0.005), Color3.fromRGB(160, 160, 158), Enum.Material.Metal)
	P(v, "Sticker", Vector3.new(0.35, 0.35, 0.02), at(-s.X / 2 + 0.4, 1.9, 0.03), Color3.fromRGB(250, 230, 60))
	-- side ad wrap, base plinth
	P(v, "SideWrap", Vector3.new(0.03, s.Y - 2, s.Z - 0.4), body.CFrame * CFrame.new(s.X / 2 + 0.02, 0.5, 0), col:Lerp(Color3.new(1, 1, 1), 0.3))
	P(v, "SideWrap", Vector3.new(0.03, s.Y - 2, s.Z - 0.4), body.CFrame * CFrame.new(-s.X / 2 - 0.02, 0.5, 0), col:Lerp(Color3.new(1, 1, 1), 0.3))
	P(v, "BasePlinth", Vector3.new(s.X + 0.1, 0.25, s.Z + 0.1), body.CFrame * CFrame.new(0, -s.Y / 2 + 0.12, 0), Color3.fromRGB(34, 34, 34), Enum.Material.Metal)
	return 24
end

---------------------------------------------------------------------------------------------- benches
function X.bench(b)
	if done(b, "DetailBench") then return 0 end
	local seat = b:FindFirstChild("Seat")
	if not seat then return 0 end
	local cf = seat.CFrame
	seat.Transparency = 1
	for k = -2, 2 do
		P(b, "Slat", Vector3.new(seat.Size.X, 0.18, 0.24), cf * CFrame.new(0, 0, k * 0.3), seat.Color:Lerp(Color3.new(), (k % 2) * 0.06), Enum.Material.WoodPlanks)
	end
	for k = 0, 2 do
		P(b, "BackSlat", Vector3.new(seat.Size.X, 0.22, 0.12), cf * CFrame.new(0, 0.6 + k * 0.35, 0.72) * CFrame.Angles(math.rad(-12), 0, 0), seat.Color, Enum.Material.WoodPlanks)
	end
	for sx = -1, 1, 2 do
		P(b, "BackPost", Vector3.new(0.2, 1.5, 0.2), cf * CFrame.new(sx * 2, 0.7, 0.75) * CFrame.Angles(math.rad(-12), 0, 0), Color3.fromRGB(60, 60, 62), Enum.Material.Metal)
		P(b, "Armrest", Vector3.new(0.2, 0.15, 1.3), cf * CFrame.new(sx * 2.3, 0.7, 0.05), Color3.fromRGB(60, 60, 62), Enum.Material.Metal)
	end
	return 12
end

---------------------------------------------------------------------------------------------- run on a folder
function X.run(root)
	local total = 0
	for _, m in ipairs(root:GetDescendants()) do
		if m:IsA("Model") then
			if m.Name == "Shophouse" then
				total += X.roof(m) + X.windows(m) + X.doors(m) + X.ac(m) + X.wear(m, math.floor(m.WorldPivot.Position.X * 3)) + X.wiring(m)
			elseif m.Name == "LaneLamp" then total += X.lamp(m)
			elseif m.Name == "Vending" then total += X.vending(m)
			elseif m.Name == "Bench" then total += X.bench(m)
			end
		end
	end
	return total
end

return X
