-- Severance | Marrow Lash M4. Only confirmed contact draws the full X.
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local Tendrils = require(script.Parent.Tendrils)
local Severance = {}
local tracks = setmetatable({}, {__mode="k"})
local red = Color3.fromRGB(112, 2, 21)
local vein = Color3.fromRGB(167, 6, 31)
local ink = Color3.new(0,0,0)
local function fraction(t)
	return math.clamp(t,0,1)
end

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


-- Sample the actual rig during the existing swoosh window. No trail on a miss.
local function node(parent,offset,tangent)
	local a = Instance.new("Attachment")
	a.CFrame = CFrame.lookAlong(offset,tangent)*CFrame.Angles(0,math.pi/2,0)
	a.Parent = parent
	return a
end

local function thread(parent,name,a,b,color,width,depth)
	local beam = Instance.new("Beam")
	beam.Name=name
	beam.Attachment0,beam.Attachment1=a,b
	beam.FaceCamera=true
	beam.Segments=6
	beam.LightInfluence,beam.LightEmission=0,0
	beam.ZOffset=depth
	beam.Color=ColorSequence.new(color)
	beam.Width0,beam.Width1=width,0
	beam.Transparency=NumberSequence.new(0)
	beam.Parent=parent
	return beam
end

-- Short tip-bound veins, followed by separate falling strokes only without contact.
local function gather(tip,side)
	local sign=if side=="L" then -1 else 1
	local strands={}
	for i=1,4 do
		local a=node(tip,Vector3.zero,Vector3.xAxis)
		local b=node(tip,Vector3.zero,Vector3.xAxis)
		local beam=thread(a,if i<=2 then "HookVein" else "InkPull",a,b,
			if i==2 then Color3.fromRGB(223,9,40) else ink,0,0.28+i*0.015)
		table.insert(strands,{a=a,b=b,beam=beam})
	end
	local start=os.clock()
	while tip.Parent do
		local t=(os.clock()-start)/0.19
		if t>=1 then break end
		local pulse=math.sin(t*math.pi)
		local axis=Vector3.xAxis*sign
		for i,s in strands do
			local k=if i<=2 then 0 else (i-2.6)*2.2
			local reach=if i<=2 then 2.6+1.45*pulse else 3.6*(1-t)+0.4
			local out=axis*(0.48+k)+Vector3.yAxis*(-1+0.38*k)
			local at=tip.Position
			s.a.WorldCFrame=CFrame.lookAlong(at+out*(if i<=2 then 0 else reach*0.27),out+axis)*CFrame.Angles(0,math.pi/2,0)
			s.b.WorldCFrame=CFrame.lookAlong(at+out*reach,out-axis)*CFrame.Angles(0,math.pi/2,0)
			s.beam.CurveSize0=reach*0.58
			s.beam.CurveSize1=reach*0.42
			s.beam.Width0=pulse*({0.51,0.32,0.22,0.16})[i]
		end
		RunService.RenderStepped:Wait()
	end
	for _,s in strands do s.a:Destroy() s.b:Destroy() end
end

local function miss(trace,attacker)
	if trace.confirmed or tracks[attacker]~=trace or not attacker.Parent then return end
	local strands={}
	for _,side in {"L","R"} do
		local samples=trace[side]
		if #samples<2 then continue end
		local wing=trace.right*(if side=="L" then -1 else 1)
		local foot=samples[#samples]+wing*0.91
		local delta=samples[math.ceil(#samples*0.73)]-samples[#samples]
		local height=math.clamp(delta.Y*1.35,5.65,7.2)
		for i=1,4 do
			local a=node(workspace.Terrain,foot,Vector3.yAxis)
			local b=node(workspace.Terrain,foot,Vector3.yAxis)
			local beam=thread(a,if i==2 then "WhiffSlash" else "WhiffFiber",a,b,if i==2 then Color3.fromRGB(201,6,36) else ink,0,if i==2 then 0.29 else 0.21)
			table.insert(strands,{a=a,b=b,beam=beam,foot=foot,wing=wing,h=height,i=i})
		end
	end
	local start=os.clock()
	while not trace.confirmed and attacker.Parent do
		local t=(os.clock()-start)/0.375
		if t>=1 then break end
		for _,s in strands do
			local k=s.i-2
			local q=fraction(t*(if k==0 then 1.54 else 1.10+0.10*k))
			local u=s.wing
			local base=s.foot+u*(0.1+q*q*(0.94+k*0.73))
			local top=base+Vector3.yAxis*s.h*(1-q*q)+u*(1.28+k*(0.24+t*0.72))
			s.a.WorldCFrame=CFrame.lookAlong(base,Vector3.yAxis-u*0.4)*CFrame.Angles(0,math.pi/2,0)
			s.b.WorldCFrame=CFrame.lookAlong(top,Vector3.yAxis+u*(1+k*t))*CFrame.Angles(0,math.pi/2,0)
			s.beam.CurveSize0=s.h*0.44*(1-q)
			s.beam.CurveSize1=s.h*0.3*(1-q)
			s.beam.Width0=(if k==0 then 0.33 elseif k<0 then 0.53 elseif k==1 then 0.175 else 0.1)*(1-q*q)
		end
		RunService.RenderStepped:Wait()
	end
	for _,s in strands do s.a:Destroy() s.b:Destroy() end
end

function Severance.streak(folder,attacker,side,duration)
	local start = os.clock()
	local trace = tracks[attacker]
	if not trace or start-trace.start>0.1 then
		trace = {start=start,right=attacker:GetPivot().RightVector,L={},R={}}
		tracks[attacker] = trace
		task.delay(0.28,miss,trace,attacker)
		task.delay(1,function()
			if tracks[attacker]==trace then tracks[attacker]=nil end
		end)
	end
	maskDrops(folder,attacker,side,duration)
	local rig = folder:FindFirstChild("Marrow_"..attacker.Name)
	local tipHost = rig and rig:FindFirstChild("Tip"..side)
	local light
	if tipHost then
		task.defer(gather,tipHost,side)
		light = Instance.new("PointLight")
		light.Name = "SeveranceWindup"
		light.Color,light.Range,light.Brightness = red,5,0
		light.Parent = tipHost
		Debris:AddItem(light,0.24)
	end
	repeat
		local tip = Tendrils.tip(attacker,side)
		local age = os.clock()-start
		if tip then table.insert(trace[side],tip) end
		if light then light.Brightness = 3*math.sin(math.pi*fraction(age/0.19)) end
		RunService.RenderStepped:Wait()
	until os.clock()-start>=0.205 or not attacker.Parent
	if light then light:Destroy() end
end

-- Project the last descending sweep onto the attack plane. The real hooks
-- straddle the target, so bring only the VFX to the reported impact.
local function path(trace,side,right)
	local samples = trace[side]
	if #samples<2 then return end
	local last = samples[#samples]
	local high,mid = last,last
	for i=#samples-1,1,-1 do
		local v = samples[i]
		if math.abs(v.Y-last.Y-3)<math.abs(mid.Y-last.Y-3) then mid=v end
		if v.Y>high.Y then high=v end
		if v.Y-last.Y>=6 then break end
	end
	local sign = if side=="R" then 1 else -1
	local base = (trace.L[#trace.L]+trace.R[#trace.R])*0.5
	local x = math.clamp(math.abs((high-base):Dot(right)),1.55,3.25)
	local y = math.clamp((high-last).Y*0.65,2.2,4.25)
	local bow = math.clamp((mid-last):Dot(right)*sign,-0.32,0.74)
	-- Keep a little of the forward sweep in depth without bringing it up to the lens.
	local back = right:Cross(Vector3.yAxis)
	local sweep = math.clamp((high-last):Dot(back)*0.36,-0.75,1.1)
	local wing = right*sign
	local upper = wing*x+Vector3.yAxis*y+back*sweep
	-- Widen the lower exits and carry them farther along the strike.
	local lower = -wing*(x*1.14+1.12)-Vector3.yAxis*math.min(y*0.61,2.38)-back*0.82
	return upper,lower,wing*(0.56+bow*0.78)+back*math.clamp((mid-last):Dot(back)*0.3,-0.4,0.4)
end


local function half(host,arms,ray,bow,index)
	local a=node(host,Vector3.zero,(ray+bow*1.6).Unit)
	local b=node(host,ray,(ray-bow*2).Unit)
	local edge=thread(host,"Ink",a,b,ink,0.215,0.96)
	local cut=thread(host,"Cut",a,b,red,0.128,0.985)
	local rim=thread(host,"CutTipRim",a,b,red,0.034,0.998)
	rim.LightEmission=0.24
	rim.Color=ColorSequence.new({
		ColorSequenceKeypoint.new(0,Color3.fromRGB(104,5,23)),
		ColorSequenceKeypoint.new(0.66,Color3.fromRGB(127,12,31)),
		ColorSequenceKeypoint.new(1,Color3.fromRGB(187,28,49)),
	})
	local fibers={}
	for j=1,3 do
		local normal=Vector3.new(-ray.Y,ray.X,0).Unit
		local twist=normal*(if j==1 then -1.12 elseif j==2 then 0.42 else 1.05)
		local p=node(host,Vector3.zero,(ray.Unit+twist).Unit)
		local q=node(host,ray,(ray.Unit+twist*0.72).Unit)
		local line=thread(host,"Fiber",p,q,if j==2 then red else vein,0,1)
		line.Enabled=false
		table.insert(fibers,{p=p,q=q,line=line,delay=0.18+0.013*((index+j*2)%5),
			life=0.26+0.046*((index*2+j)%4),curl=(if j==1 then -1 else 1)*(0.17+j*0.104)})
	end
	table.insert(arms,{a=a,b=b,edge=edge,cut=cut,rim=rim,ray=ray,bow=bow,fibers=fibers,
		normal=Vector3.new(-ray.Y,ray.X,0).Unit,offset=index*0.009})
end

local function draw(arm,t)
	local ray=arm.ray
	local reveal=1-(1-fraction((t-arm.offset*0.36)/0.055))^3
	local tear=fraction((t-0.183-arm.offset)/0.108)
	local keep=1-tear
	arm.b.Position=ray*reveal
	arm.a.Position=ray*tear*0.74
	local w=keep*(1+0.42*(1-fraction(t/0.07)))
	arm.edge.Width0,arm.cut.Width0=0.215*w,0.134*w
	arm.cut.Color=ColorSequence.new(vein:Lerp(red,fraction(t/0.09)),red)
	arm.edge.CurveSize0,arm.edge.CurveSize1=ray.Magnitude*0.32*keep,ray.Magnitude*0.38*keep
	arm.cut.CurveSize0,arm.cut.CurveSize1=arm.edge.CurveSize0,arm.edge.CurveSize1
	arm.rim.CurveSize0,arm.rim.CurveSize1=arm.edge.CurveSize0,arm.edge.CurveSize1
	arm.rim.Width0,arm.rim.Width1=0.034*keep,0.025*keep
	arm.rim.Transparency=NumberSequence.new(1-0.86*keep)
	for j,f in arm.fibers do
		local u=fraction((t-f.delay)/f.life)
		local line=f.line
		line.Enabled=u>0 and u<1
		if not line.Enabled then continue end
		local bend=arm.normal*f.curl*1.35*math.sin(math.pi*u*0.8)
		local head=ray*(0.025*j+u*(0.24+0.11*j))+bend-Vector3.yAxis*(0.92*u*u)
		local tip=ray*(1-0.045*j+u*0.08)-bend*0.46
		f.p.Position=head
		f.q.Position=tip:Lerp(head,u*u)
		local tension=(0.34+math.sin(math.pi*u))*math.min(1,(1-u)*3)
		line.CurveSize0,line.CurveSize1=1.82*tension,1.4*tension
		line.Width0=(0.095-j*0.008)*(1-u*u)
		line.Transparency=NumberSequence.new(0.08+0.92*u*u)
	end
end

function Severance.contact(folder,pos,aim,attacker)
	local trace=tracks[attacker]
	if not trace then return end
	trace.confirmed=true
	-- Remote spectators can receive confirmation before the final tip sample.
	local waitFor=0.197-(os.clock()-trace.start)
	if waitFor>0 then task.wait(waitFor) end
	if #trace.L<2 or #trace.R<2 then return end
	local right=Vector3.new(trace.right.X,0,trace.right.Z).Unit
	local cam=workspace.CurrentCamera
	if not cam then return end
	local depth=cam.CFrame:PointToObjectSpace(pos)
	if -depth.Z<4 then return end
	local scale=math.min(1,-depth.Z/14)
	local host=Instance.new("Part")
	host.Name="SeveranceCut"
	host.Anchored=true
	host.CanCollide,host.CanTouch,host.CanQuery,host.CastShadow=false,false,false,false
	host.Transparency=1
	host.Size=Vector3.one*0.1
	-- Both cuts meet just above the reported hit, independent of camera yaw.
	host.CFrame=CFrame.fromMatrix(pos+Vector3.yAxis*(0.55*scale),right,Vector3.yAxis)
	local arms={}
	for i,side in {"L","R"} do
		local top,bottom,bow=path(trace,side,right)
		local function localRay(v)
			return host.CFrame:VectorToObjectSpace(v)*scale
		end
		half(host,arms,localRay(top),localRay(bow),2*i-2)
		half(host,arms,localRay(bottom),-localRay(bow),2*i-1)
	end
	local flash=thread(host,"Contact",node(host,-Vector3.xAxis*0.14,Vector3.xAxis),
		node(host,Vector3.xAxis*0.17,Vector3.xAxis),Color3.new(1,1,1),0.115,1.03)
	host.Parent=folder
	Debris:AddItem(host,0.8)
	local start=os.clock()
	while host.Parent do
		local t=os.clock()-start
		if t>0.65 or cam.CFrame:PointToObjectSpace(pos).Z>-3.5 then break end
		flash.Enabled=t<0.035
		-- Pull only the inner beam anchors along the sightline if the
		-- attacker's upper body overlaps the crossing. Keep tip positions fixed.
		local sight=cam.CFrame.Position-host.Position
		local chest=attacker:GetPivot().Position+Vector3.yAxis*1.35
		local gap=chest-host.Position
		local along=gap:Dot(sight.Unit)
		local overlap=fraction((2.65-(gap-sight.Unit*along).Magnitude)/0.95)
		local pull=math.clamp(along+0.82,0,math.min(5.5,sight.Magnitude*0.35))*overlap
		local shift=host.CFrame:VectorToObjectSpace(sight.Unit*pull)
		for _,arm in arms do
			draw(arm,t)
			arm.a.Position+=shift*fraction((0.285+arm.offset-t)/0.102)
		end
		RunService.RenderStepped:Wait()
	end
	host:Destroy()
end

return Severance