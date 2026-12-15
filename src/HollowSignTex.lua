-- HollowSignTex: puts printed sign-face artwork on every sign in the city.
--
-- The artwork is rendered outside Roblox by tools/signtex (real Japanese sign typefaces,
-- backlight banding from the tubes behind the acrylic, small print, grime, dead bugs in the
-- bottom of the box). It ships as 1024x1024 atlases; HollowSignTexData lists every face's
-- rectangle. This module swaps the old text-built SurfaceGui contents for one ImageLabel
-- showing that rectangle. Geometry is untouched.
--
-- Usage (edit mode):
--   local T = require(game.ServerStorage.HollowSignTex:Clone())
--   T.all(workspace, 4242)
-- Each changed face gets attribute "Sign3" so running again skips it (pass force=true to redo).

local CS = game:GetService("CollectionService")
local DATA = require(game:GetService("ServerStorage").HollowSignTexData:Clone())

local T = {}
T.IDS = {
	blade_a = "rbxassetid://88914323215019",
	blade_b = "rbxassetid://126355933949653",
	blade_c = "rbxassetid://88016193932125",
	fascia_a = "rbxassetid://87686188332868",
	fascia_b = "rbxassetid://112053946426485",
	fascia_c = "rbxassetid://123401257591453",
	fascia_d = "rbxassetid://80410655049684",
	fascia_e = "rbxassetid://135862699917098",
	stand_a = "rbxassetid://125080212059962",
	nobori_a = "rbxassetid://109464285066521",
	wallbox_a = "rbxassetid://111063178222933",
	billboard_a = "rbxassetid://130694080370191",
	billboard_b = "rbxassetid://139217364044292",
	billboard_c = "rbxassetid://71844928983846",
	billboard_d = "rbxassetid://129949008633932",
}
-- v2 sheets uploaded 2026-12-15 (no phone or licence numbers; all passed moderation)

local function rngPick(list, rng, used)
	for _ = 1, 12 do
		local i = rng:NextInteger(1, #list)
		if not used or not used[i] then
			if used then used[i] = true; used.n = (used.n or 0) + 1 end
			return list[i], i
		end
	end
	local i = rng:NextInteger(1, #list)
	return list[i], i
end

local function c3(t) return Color3.fromRGB(t[1], t[2], t[3]) end

-- One image rectangle inside a container, stretched at most 25% before the rest is filled
-- with the face's own edge colour (so a wider box reads as the same lightbox, just longer).
local function image(parent, e, pos, size, faceAspect)
	local holder = Instance.new("Frame")
	holder.Name = "Face"
	holder.BorderSizePixel = 0
	holder.Position, holder.Size = pos, size
	local a = e.w / e.h
	local r = faceAspect / a
	local img = Instance.new("ImageLabel")
	img.Name = "Print"
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.Image = T.IDS[e.atlas] or ""
	img.ImageRectOffset = Vector2.new(e.x, e.y)
	img.ImageRectSize = Vector2.new(e.w, e.h)
	img.ScaleType = Enum.ScaleType.Stretch
	img.ResampleMode = Enum.ResamplerMode.Default
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	if r > 1.25 then
		img.Size = UDim2.fromScale(1.25 / r, 1)
		holder.BackgroundColor3 = c3(e.lr)
	elseif r < 0.8 then
		img.Size = UDim2.fromScale(1, r / 0.8)
		holder.BackgroundColor3 = c3(e.tb)
	else
		img.Size = UDim2.fromScale(1, 1)
		holder.BackgroundColor3 = c3(e.lr)
	end
	img.Parent = holder
	holder.Parent = parent
	return holder
end

-- A fresh SurfaceGui on a face, replacing whatever text was there.
local function surface(part, face, lit, maxd, ppsu)
	for _, g in ipairs(part:GetChildren()) do
		if g:IsA("SurfaceGui") and g.Face == face then g:Destroy() end
	end
	local g = Instance.new("SurfaceGui")
	g.Name = "Print"
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = ppsu or 20
	g.MaxDistance = maxd or 300
	g.LightInfluence = lit == true and 0 or (lit or 1)
	g.Brightness = 1
	g.ClipsDescendants = true
	g.ResetOnSpawn = false
	g.Parent = part
	if lit == true then CS:AddTag(g, "HollowSign") end
	return g
end

local function faceSize(part, face)
	local s = part.Size
	if face == Enum.NormalId.Left or face == Enum.NormalId.Right then return s.Z, s.Y end
	if face == Enum.NormalId.Top or face == Enum.NormalId.Bottom then return s.X, s.Z end
	return s.X, s.Y
end

local function whole(part, face, e, lit, maxd)
	local w, h = faceSize(part, face)
	local g = surface(part, face, lit, maxd, math.clamp(math.floor(1024 / math.max(w, 1)), 8, 64))
	image(g, e, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), w / h)
	return g
end

local function done(inst, force)
	if inst:GetAttribute("Sign3") and not force then return true end
	inst:SetAttribute("Sign3", true)
	return false
end

------------------------------------------------------------------ tenant blades
-- One acrylic panel per tenant, split where the aluminium dividers are.
function T.blades(root, rng, force)
	local n = 0
	local tenants = {}
	local vacant = {}
	for _, e in ipairs(DATA.blade) do
		if e.vacant then table.insert(vacant, e) else table.insert(tenants, e) end
	end
	for _, m in ipairs(root:GetDescendants()) do
		if m:IsA("Model") and m.Name == "TenantBlade" and not done(m, force) then
			local body = m:FindFirstChild("Body")
			if body then
				local cut = {}
				for _, d in ipairs(m:GetChildren()) do
					if d.Name == "Divider" then
						table.insert(cut, body.CFrame:PointToObjectSpace(d.Position).Y)
					end
				end
				table.sort(cut)
				local H = body.Size.Y
				local edges = { -H / 2 }
				for _, y in ipairs(cut) do table.insert(edges, y) end
				table.insert(edges, H / 2)
				local used = {}
				local hasVacant = false
				local picks = {}
				for i = 1, #edges - 1 do
					local e
					if not hasVacant and #edges > 4 and rng:NextNumber() < 0.12 then
						e = vacant[rng:NextInteger(1, #vacant)]; hasVacant = true
					else
						e = rngPick(tenants, rng, used)
					end
					picks[i] = e
				end
				for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
					local g = surface(body, face, true, 450, math.clamp(math.floor(256 / body.Size.Z), 16, 64))
					for i = 1, #edges - 1 do
						-- GUI y runs top-down; edges run bottom-up
						local top = (H / 2 - edges[i + 1]) / H
						local hgt = (edges[i + 1] - edges[i]) / H
						image(g, picks[i], UDim2.fromScale(0, top), UDim2.fromScale(1, hgt), body.Size.Z / (hgt * H))
					end
				end
				n += 1
			end
		end
	end
	return n
end

------------------------------------------------------------------ shop fascias
function T.fascias(root, rng, force)
	local lit, wood = {}, {}
	for _, e in ipairs(DATA.fascia) do
		if e.wood then table.insert(wood, e) else table.insert(lit, e) end
	end
	local n = 0
	local usedLit, usedWood = {}, {}
	local function pickLit()
		if (usedLit.n or 0) >= #lit then usedLit = {} end
		return (rngPick(lit, rng, usedLit))
	end
	local function pickWood()
		if (usedWood.n or 0) >= #wood then usedWood = {} end
		return (rngPick(wood, rng, usedWood))
	end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == "Shopfront__FasciaFace" and not done(d, force) then
			local fc = Enum.NormalId.Front
			for _, g in ipairs(d:GetChildren()) do if g:IsA("SurfaceGui") then fc = g.Face end end
			whole(d, fc, pickLit(), true, 260)
			n += 1
		elseif d:IsA("Model") and d.Name == "FasciaSign" and d.Parent and d.Parent.Name == "Shopfront" and not done(d, force) then
			local board = d:FindFirstChild("Board")
			local backer = d:FindFirstChild("Backer")
			if board then
				whole(board, Enum.NormalId.Front, pickWood(), 0.35, 220)
			elseif backer then
				-- channel-letter fascias become printed lightbox panels on the backer
				for _, c in ipairs(d:GetChildren()) do
					if c.Name:match("^Letters%d") or c.Name == "SubLine" then c:Destroy() end
				end
				whole(backer, Enum.NormalId.Front, pickLit(), true, 260)
			end
			n += 1
		end
	end
	return n
end

------------------------------------------------------------------ upper-floor wall boxes
function T.wallboxes(root, rng, force)
	local n = 0
	for _, m in ipairs(root:GetDescendants()) do
		if m:IsA("Model") and m.Name == "FasciaSign" and m.Parent and m.Parent.Name ~= "Shopfront" and not done(m, force) then
			local face = m:FindFirstChild("Face")
			if face then
				local w, h = face.Size.X, face.Size.Y
				local e
				if w / h < 3 then e = DATA.wallbox[rng:NextInteger(1, #DATA.wallbox)]
				else e = DATA.fascia[rng:NextInteger(1, #DATA.fascia)] end
				whole(face, Enum.NormalId.Front, e, true, 300)
				n += 1
			end
		end
	end
	return n
end

------------------------------------------------------------------ street furniture
function T.street(root, rng, force)
	local n = 0
	for _, m in ipairs(root:GetDescendants()) do
		if m:IsA("Model") and m.Name == "StandSign" and not done(m, force) then
			local body = m:FindFirstChild("Body")
			if body then
				local e = DATA.stand[rng:NextInteger(1, #DATA.stand)]
				whole(body, Enum.NormalId.Front, e, true, 120)
				whole(body, Enum.NormalId.Back, e, true, 120)
				n += 1
			end
		elseif m:IsA("Model") and m.Name == "Nobori" and not done(m, force) then
			local flag = m:FindFirstChild("Flag")
			if flag then
				local e = DATA.nobori[rng:NextInteger(1, #DATA.nobori)]
				whole(flag, Enum.NormalId.Front, e, 1, 150)
				whole(flag, Enum.NormalId.Back, e, 1, 150)
				n += 1
			end
		end
	end
	return n
end

------------------------------------------------------------------ rooftop billboards
function T.billboards(root, rng, force)
	local n = 0
	for _, m in ipairs(root:GetDescendants()) do
		if m:IsA("Model") and m.Name == "RooftopBillboard" and not done(m, force) then
			local face = m:FindFirstChild("Face")
			if face then
				whole(face, Enum.NormalId.Front, DATA.billboard[rng:NextInteger(1, #DATA.billboard)], true, 0)
				n += 1
			end
		end
	end
	return n
end

------------------------------------------------------------------ hero tower box signs
function T.heroes(root, rng, force)
	local n = 0
	local list = {}
	for _, e in ipairs(DATA.blade) do if not e.vacant then table.insert(list, e) end end
	local used = {}
	for _, p in ipairs(root:GetDescendants()) do
		if p:IsA("BasePart") and (p.Name == "SignBox" or p.Name == "KPanel") and not done(p, force) then
			local faces = {}
			for _, g in ipairs(p:GetChildren()) do if g:IsA("SurfaceGui") then table.insert(faces, g.Face) end end
			if #faces == 0 then faces = { Enum.NormalId.Left, Enum.NormalId.Right } end
			if (used.n or 0) >= #list then used = {} end
			local e = rngPick(list, rng, used)
			for _, fc in ipairs(faces) do whole(p, fc, e, true, 450) end
			n += 1
		end
	end
	return n
end

function T.all(root, seed, force)
	local rng = Random.new(seed or 4242)
	local r = {}
	r.blades = T.blades(root, rng, force)
	task.wait()
	r.fascias = T.fascias(root, rng, force)
	task.wait()
	r.wallboxes = T.wallboxes(root, rng, force)
	task.wait()
	r.street = T.street(root, rng, force)
	task.wait()
	r.billboards = T.billboards(root, rng, force)
	r.heroes = T.heroes(root, rng, force)
	return r
end

T.DATA = DATA
return T
