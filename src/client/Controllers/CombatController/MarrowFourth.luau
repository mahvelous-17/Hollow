-- Marrow Lash / fourth hit only. Client visuals, no combat state.
local Layers = {
	Core = true,
	Body = true,
	DarkTwin = true,
	DirectionalFragments = true,
	ContactBurst = true,
	ContactFlipbook = true, -- M4 only, requires ContactBurst
	GroundPressure = true,
	ErodingAftermath = true,
	LightPulse = true,
	Windup = true, -- existing pre-hit hook glow
}
local FragmentCount = 18 -- includes thin slivers, 0–32

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Tendrils = require(script.Parent.Tendrils)
local M4 = {}
local Y = Vector3.yAxis
local function unit(t)
	return math.clamp(t, 0, 1)
end

local marrowRed = Color3.fromRGB(104, 2, 19)
local marrowInk = Color3.fromRGB(25, 0, 7)
local marrowDark = Color3.fromRGB(57, 1, 12)
local vein = Color3.fromRGB(149, 5, 26)
local black = Color3.new(0, 0, 0)
local function marrowHost(fxFolder: Folder, name: string, cf: CFrame, life: number): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one * 0.1
	p.CFrame = cf
	p.Parent = fxFolder
	game:GetService("Debris"):AddItem(p, life)
	return p
end

-- The Marrow rig also flings pooled drops independently of impact VFX.
-- Mask this side locally during M4. Restore each slot before its next use.
local function maskDrops(folder, attacker, side, duration)
	local rig = folder:FindFirstChild("Marrow_" .. attacker.Name)
	if not rig then return end
	for _,drop in rig:GetChildren() do
		if not drop:IsA("BasePart") or not drop.Name:match("^Drop"..side.."%d+$") then continue end
		local previous = drop.LocalTransparencyModifier
		if previous == 1 then continue end
		drop.LocalTransparencyModifier = 1
		task.delay(duration, function()
			local limit = os.clock()+1.15
			while drop.Parent and rig.Parent and drop.Transparency<1 and os.clock()<limit do
				RunService.Heartbeat:Wait()
			end
			if drop.Parent and drop.LocalTransparencyModifier==1 then
				drop.LocalTransparencyModifier = previous
			end
		end)
	end
end

-- Follow the real hook. No shared white ribbon core or contact boost.
function M4.streak(fxFolder: Folder, attacker: Model, side: "L" | "R", duration: number)
	maskDrops(fxFolder, attacker, side, duration)
	local host = marrowHost(fxFolder, "Marrow4Streak", CFrame.identity, duration + 0.2)
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Parent, b.Parent = host, host
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a, b
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, marrowRed),
		ColorSequenceKeypoint.new(0.64, marrowRed),
		ColorSequenceKeypoint.new(0.76, marrowInk),
		ColorSequenceKeypoint.new(0.83, if Layers.Core then vein else marrowDark),
		ColorSequenceKeypoint.new(0.89, black),
		ColorSequenceKeypoint.new(1, marrowDark),
	})
	trail.LightInfluence, trail.LightEmission = 0, 0
	trail.FaceCamera = true
	trail.Lifetime = 0.088
	trail.Enabled = Layers.Body
	trail.MinLength = 0.02
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Transparency = NumberSequence.new(0.18, 1)
	-- The existing attachment follows the hook. Lighting only, no pose edits.
	local glow: PointLight? = nil
	if Layers.Windup then
		local light = Instance.new("PointLight")
		light.Name = "HookCharge"
		light.Color = vein
		light.Range, light.Brightness, light.Shadows = 6, 0, false
		light.Parent = a
		glow = light
	end
	local start = os.clock()
	repeat
		local tip = Tendrils.tip(attacker, side)
		if not tip or not attacker.Parent or not host.Parent then break end
		-- Near-camera overhead travel gets only a fine thread. Open on descent.
		local age = os.clock()-start
		local half = attacker:GetPivot().RightVector * (0.115 + 0.32*unit((age-0.105)/0.075))
		a.Position, b.Position = tip - half, tip + half
		if glow then
			local power = math.clamp(age/0.115,0,1)*math.clamp((0.19-age)/0.075,0,1)
			glow.Brightness = 3.2*power
		end
		if not trail.Parent then trail.Parent = host end
		RunService.RenderStepped:Wait()
	until os.clock() - start >= duration
	if glow then glow:Destroy() end
	trail.Enabled = false
end

-- Local XY of the attachment sets the beam's tangent and width axis.
local function point(parent, pos, across)
	local a = Instance.new("Attachment")
	a.CFrame = CFrame.fromMatrix(pos, across:Cross(Y), across)
	a.Parent = parent
	return a
end

local function strip(parent, name, a, b, color, width, tip, brightness, alpha)
	local line = Instance.new("Beam")
	line.Name = name
	line.Attachment0, line.Attachment1 = a, b
	line.LightInfluence, line.LightEmission = 0, 0
	line.Segments = 1
	line.Width0, line.Width1 = width, tip
	line.Color = ColorSequence.new(color)
	line.Brightness = brightness
	line.Transparency = NumberSequence.new(alpha)
	line.Enabled = false
	line.Parent = parent
	return line
end

-- Tint the existing sheet's baked white and pink down to oxblood.
-- Keep the directional cuts visible even if the image is unavailable.
local function contactSheet(host)
	local e = Instance.new("ParticleEmitter")
	e.Name = "M4ContactFlipbook"
	e.Enabled, e.Rate = false, 0
	e.Texture = "rbxassetid://78451027963438"
	e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	e.FlipbookStartRandom = false
	e.Lifetime = NumberRange.new(0.16)
	e.Size = NumberSequence.new(1.7)
	e.Speed = NumberRange.new(0)
	e.Color = ColorSequence.new(vein, marrowDark)
	e.LightInfluence, e.LightEmission, e.Brightness = 0, 0, 1
	e.ZOffset = 1.05
	e.Parent = host
	e:Emit(1)
end

-- Only called by the server-confirmed hit path, once per victim.
function M4.contact(folder, pos, aim)
	if not Layers.ContactBurst then return end
	local dir = Vector3.new(aim.X, 0, aim.Z)
	if dir.Magnitude < 0.001 then dir = -Vector3.zAxis end
	local host = marrowHost(folder, "Marrow4Contact", CFrame.lookAt(pos, pos+dir), 0.24)
	local center = point(host, Vector3.zero, Vector3.zAxis)
	local strokes = {}
	-- A single short white nick, lifted in front of the target's torso.
	local flash = strip(host, "ContactFlash", point(host,Vector3.new(-0.19,0,0),Y),
		point(host,Vector3.new(0.23,0,0),Y),Color3.new(1,1,1),0.12,0,1,0)
	flash.FaceCamera, flash.ZOffset, flash.Enabled = true, 1.2, true
	if Layers.ContactFlipbook then task.defer(contactSheet,host) end
	for i,angle in {-1.54,-1.04,-0.48,0.22,0.83,1.46} do
		local ray = Vector3.new(math.sin(angle), if i%2==0 then 0.17 else -0.14, -math.cos(angle))
		local length = if i%2==0 then 2.24 else 1.38
		local b = point(host, ray*length, Vector3.zAxis)
		local line = strip(host, "ContactBurst", center, b, if i==3 then vein else marrowRed, 0.36, 0, 1.04, 0)
		line.FaceCamera, line.Enabled = true, true
		line.ZOffset = 0.85
		table.insert(strokes, line)
	end
	local start = os.clock()
	while host.Parent do
		local t = unit((os.clock()-start)/0.115)
		flash.Enabled = t<0.31
		if t>=1 then break end
		for _,line in strokes do line.Width0 = 0.36*(1-t*t) end
		RunService.RenderStepped:Wait()
	end
	for _,line in strokes do line.Enabled = false end
	-- Debris keeps the host alive for the final sheet frames.
end

-- A single irregular outline. Short highlights pick out only the leading cuts.
local function outline(host)
	local rng = Random.new(479)
	local nodes, edges = {}, {}
	for i=1,24 do
		local angle = i*math.pi/12 + rng:NextNumber(-0.055,0.055)
		local ray = Vector3.new(9.6*math.cos(angle),0,4.85*math.sin(angle))*rng:NextNumber(0.87,1.1)
		local width = if i%2==0 then rng:NextNumber(1.13,1.63) else rng:NextNumber(0.24,0.59)
		nodes[i] = {ray=ray, width=width}
	end
	local function edge(i, name, tint, scale, bright, opacity, delay, cut, radius, height, taper)
		local a,b = nodes[i], nodes[i%24+1]
		local p = point(host, Vector3.zero, a.ray.Unit)
		local q = point(host, Vector3.zero, b.ray.Unit)
		local w,v = a.width*scale, b.width*scale*taper
		local line = strip(host,name,p,q,tint,w,v,bright,1-opacity)
		table.insert(edges,{line=line,p=p,q=q,from=a.ray,to=b.ray,w=w,v=v,
			delay=delay,cut=cut,radius=radius,y=height,reverse=i%2==1})
	end
	for i=1,24 do
		local cut = rng:NextNumber(0.157,0.256)
		if Layers.Body then
			edge(i,"Body",if i%5==0 then marrowDark else marrowRed,1,1.06,1,0.018,cut,1,0.035,1)
		end
		if Layers.DarkTwin and i%4~=1 then
			edge(i,"DarkTwin",if i%4==0 then black else marrowInk,1.23,1,0.95,0.036,cut+0.056,0.925,0,0.84)
		end
		if Layers.Core and (i%6==0 or i%6==5) then
			edge(i,"Core",vein,0.135,1.05,0.89,0.018,0.088,1,0.075,0.5)
		end
		if Layers.GroundPressure and i%3~=1 then
			edge(i,"GroundPressure",Color3.fromRGB(97,3,17),0.37,1,0.56,0.041,cut*0.94,1.31,0.012,0)
		end
	end
	return function(t)
		for _,e in edges do
			local age = t-e.delay
			local line = e.line
			if age<0 or not line.Parent then continue end
			if line.Enabled and t<e.cut and age>=0.23 then continue end
			local tail = if e.line.Name=="Core" then 0.034 else 0.083
			local u = unit((t-e.cut)/tail)
			if u>=1 then
				line:Destroy()
				e.p:Destroy()
				e.q:Destroy()
				continue
			end
			local r = e.radius*(1-0.88*(1-unit(age/0.23))^3)
			local a,b = e.from*r+Y*e.y,e.to*r+Y*e.y
			if Layers.ErodingAftermath then
				if e.reverse then a=a:Lerp(b,u*u) else b=b:Lerp(a,u*u) end
			end
			e.p.Position,e.q.Position = a,b
			line.Width0,line.Width1 = e.w*(1-u),e.v*(1-u)^2
			line.Enabled = true
		end
	end
end

-- Low torn triangles and needles travel away from the hook midpoint.
local function fragments(host)
	local rng = Random.new(624)
	local pieces = {}
	local count = math.clamp(math.floor(FragmentCount),0,32)
	for i=1,count do
		local angle = i*2*math.pi/count + rng:NextNumber(-0.105,0.105)
		local dir = Vector3.new(math.cos(angle),0,math.sin(angle)*0.71-0.21)
		local side = dir.Unit:Cross(Y)
		local a,b = point(host,Vector3.zero,side),point(host,Vector3.zero,side)
		local needle = i%3==0
		local width = if needle then 0.095 else rng:NextNumber(0.24,0.52)
		local tint = if i%4==0 then marrowDark else Color3.fromRGB(127,3,23)
		local line = strip(host,"DirectionalFragments",a,b,tint,width,0,1.05,0)
		line.FaceCamera = true
		table.insert(pieces,{a=a,b=b,line=line,dir=dir,side=side,
			width=width,length=if needle then 2.1 else rng:NextNumber(0.74,1.63),
			delay=rng:NextNumber(0.062,0.145),life=rng:NextNumber(0.26,0.53),
			height=rng:NextNumber(0.28,1.12),reach=rng:NextNumber(6.4,12.3),
			skew=rng:NextNumber(-0.38,0.38)})
	end
	return function(t)
		for _,s in pieces do
			local u = unit((t-s.delay)/s.life)
			if u<=0 or not s.line.Parent then continue end
			if u>=1 then
				s.line:Destroy()
				s.a:Destroy()
				s.b:Destroy()
				continue
			end
			local tip = s.dir*(1.5+s.reach*(1-(1-u)^3))+Y*(0.12+s.height*4*u*(1-u))
			s.a.Position = tip-(s.dir.Unit*s.length+s.side*s.skew)*(1-u*u)
			s.b.Position = tip
			s.line.Width0 = s.width*(1-u^1.6)
			s.line.Enabled = true
		end
	end
end

-- The same branching cuts carry the second pulse, then cool from ember to ash.
local function aftermath(host)
	local rng = Random.new(479)
	local cracks = {}
	local function cut(start,finish,width,tip,stage)
		local across = (finish-start).Unit:Cross(Y)
		local a,b = point(host,start,across),point(host,finish,across)
		local line = strip(host,"ErodingAftermath",a,b,marrowRed,width,tip,1.04,0)
		table.insert(cracks,{line=line,a=a,b=b,finish=finish,delay=0.052+stage*0.025,
			coolAt=0.94-stage*0.13+rng:NextNumber(0,0.28),width=width,tip=tip})
	end
	for k,angle in {0.16,1.26,2.63,3.49,4.69,5.82} do
		local dir = Vector3.new(math.cos(angle),0,math.sin(angle)*0.64)
		local across = dir.Unit:Cross(Y)
		local prev = dir*0.06
		local reach = rng:NextNumber(6.6,8.9)
		for j=1,3 do
			local at = dir*(j*reach/3)+across*rng:NextNumber(-0.65,0.65)
			cut(prev,at,0.153*(4-j),0.153*(3-j),j)
			if j==2 then
				cut(at,at+dir*1.45+across*(if k%2==0 then 1.65 else -1.65),0.21,0,3)
			end
			prev=at
		end
	end
	local ember = Color3.fromRGB(151,9,19)
	return function(t)
		local pulse = 1-unit(math.abs(t-0.225)/0.038)
		local hot = marrowRed:Lerp(ember,math.max(pulse,unit((t-0.29)/0.14)))
		local cooled = hot:Lerp(marrowInk,unit((t-0.49)/1.16))
		local tint = ColorSequence.new(cooled,cooled:Lerp(marrowInk,0.45))
		local charred = ColorSequence.new(cooled,black)
		local alpha = NumberSequence.new(0.19*unit((t-0.35)/0.2)+0.81*unit((t-0.84)/1.04))
		for _,s in cracks do
			local line = s.line
			if t<s.delay then continue end
			local u = unit((t-s.coolAt)/0.72)
			line.Enabled = u<1
			if u>=1 then continue end
			line.Color = if s.tip==0 then charred else tint
			line.Transparency = alpha
			line.Width0,line.Width1 = s.width*(1-u),s.tip*(1-u)
			s.b.Position = s.a.Position:Lerp(s.finish,unit((t-s.delay)/0.045)*(1-u*u))
		end
	end
end

local function lighting(host)
	local source = Instance.new("Attachment")
	source.Position = Y*1.25
	source.Parent = host
	local light = Instance.new("PointLight")
	light.Name = "LightPulse"
	light.Color = Color3.fromRGB(157,2,21)
	light.Range,light.Brightness,light.Shadows = 11,2.85,false
	light.Parent = source
	return function(t)
		light.Brightness = 2.85*(1-unit(t/0.145))^2
	end
end

function M4.rupture(fxFolder: Folder, pos: Vector3, aim: Vector3, attacker: Model)
	local left, right = Tendrils.tip(attacker, "L"), Tendrils.tip(attacker, "R")
	if left and right then
		local mid = (left + right) * 0.5
		local delta = Vector3.new(mid.X - pos.X, 0, mid.Z - pos.Z)
		if delta.Magnitude < 5 then pos += delta end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { fxFolder, attacker }
	local floor: RaycastResult? = nil
	for _ = 1, 5 do
		params.FilterDescendantsInstances = ignore
		local hit = Workspace:Raycast(pos + Vector3.yAxis * 4, -Vector3.yAxis * 14, params)
		if not hit then return end
		local model = hit.Instance:FindFirstAncestorOfClass("Model")
		if model and model:FindFirstChildOfClass("Humanoid") then
			table.insert(ignore, model)
		else
			floor = hit
			break
		end
	end
	if not floor then return end
	local up = floor.Normal
	local forward = aim - up * aim:Dot(up)
	if forward.Magnitude < 0.001 then return end
	if up.Y < 0.65 then return end
	local center = floor.Position + up * 0.135
	local frame = CFrame.lookAt(center, center + forward, up)
	local ground = marrowHost(fxFolder,"Marrow4Rupture",frame,2.15)
	local start = os.clock()
	local front = outline(ground)
	local debris = Layers.DirectionalFragments and fragments(ground)
	local residual = Layers.ErodingAftermath and aftermath(ground)
	local light = Layers.LightPulse and lighting(ground)
	while ground.Parent do
		local age = os.clock()-start
		if light then
			light(age)
			if age>=0.145 then light=nil end
		end
		if front then
			front(age)
			if age>=0.40 then front=nil end
		end
		if debris then
			debris(age)
			if age>=0.68 then debris=nil end
		end
		if residual then residual(age) end
		if age>=0.68 then
			if not residual or age>=1.95 then break end
			task.wait(0.055)
		else
			RunService.RenderStepped:Wait()
		end
	end
	ground:Destroy()
end

return M4