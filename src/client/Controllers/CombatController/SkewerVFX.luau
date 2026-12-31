-- Marrow Lash only. Read the rendered tips so the thrust and return follow hitstop.
local Run = game:GetService("RunService")
local Tips = require(script.Parent.Tendrils)
local Skewer = {}
local ink = Color3.new(0,0,0)
local blood = Color3.fromRGB(111,1,19)
local edge = Color3.fromRGB(159,4,26)
local function sat(t) return math.clamp(t,0,1) end

-- Invisible world anchors. Own every instance for the lifetime of this cast.
local function ribbon(set,name,color,z)
	local a,b=Instance.new("Attachment"),Instance.new("Attachment")
	a.Parent,b.Parent=workspace.Terrain,workspace.Terrain
	local beam=Instance.new("Beam")
	beam.Name=name
	beam.Enabled=false
	beam.Attachment0,beam.Attachment1=a,b
	beam.FaceCamera=true
	beam.Color=ColorSequence.new(color)
	beam.Transparency=NumberSequence.new(0)
	beam.LightInfluence,beam.LightEmission=0,0
	beam.Segments=7
	beam.Width1=0
	beam.ZOffset=z
	beam.Parent=a
	table.insert(set,{a,b,beam})
	return function(p,q,bend,width)
		local d=q-p
		beam.Enabled=width>0.005 and d.Magnitude>0.04
		if not beam.Enabled then return end
		local left,right=d/3+bend,d/3-bend
		a.WorldCFrame=CFrame.lookAlong(p,left)*CFrame.Angles(0,math.pi/2,0)
		b.WorldCFrame=CFrame.lookAlong(q,right)*CFrame.Angles(0,math.pi/2,0)
		beam.CurveSize0,beam.CurveSize1=left.Magnitude,right.Magnitude
		beam.Width0=width
	end
end
local function clear(set)
	for _,s in set do s[1]:Destroy() s[2]:Destroy() end
end

function Skewer.cast(actor,hitAt)
	local root=actor:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local set,arms,cone={},{},{}
	for _,side in {"L","R"} do
		arms[side]={
			border=ribbon(set,"SkewerInk",ink,0.32),
			body=ribbon(set,"SkewerThrust",blood,0.35),
			ridge=ribbon(set,"SkewerPulse",edge,0.38),
			vein=ribbon(set,"SkewerVein",ink,0.41),
			wisp=ribbon(set,"SkewerWisp",ink,0.34),
		}
	end
	for i=1,6 do
		cone[i]=ribbon(set,"SkewerPressure",if i==2 or i==5 then ink else edge,0.82)
	end
	local start=os.clock()
	local up=Vector3.yAxis
	local peak,peakAt=0,nil
	while root.Parent do
		local t=os.clock()-start
		if t>0.94 then break end
		local cf=root.CFrame
		local f,r=cf.LookVector,cf.RightVector
		local lft,rgt=Tips.tip(actor,"L"),Tips.tip(actor,"R")
		if not lft or not rgt then break end
		local center=(lft+rgt)*0.5
		local reach=(center-root.Position):Dot(f)
		if reach>peak then peak=reach end
		if not peakAt and reach>12 then peakAt=t end
		local gather=sat(t/(hitAt*0.62))
		local thrust=sat((reach+3)/13)
		local fall=if peakAt then sat((peak-reach)/14) else 0
		local power=sat(t/0.055)*(1-sat((t-0.65)/0.18))
		local curl=math.sin(t*28)
		for side,arm in arms do
			local tip=if side=="L" then lft else rgt
			local wing=r*(if side=="L" then -1 else 1)
			local flare=(wing+up*0.52)*(1-gather)^2
			local tail=tip-f*(0.8+thrust*9)+flare*3.1
			if fall>0 then
				tail=tip+f*math.min(peak-reach,8)+wing*fall
			end
			local bend=wing*(0.19+0.85*(1-thrust))+up*curl*0.32
			local w=power*(0.72+0.28*thrust)*(1-fall*0.62)
			arm.border(tip,tail,bend,0.56*w)
			arm.body(tip,tail,bend,0.33*w)
			arm.ridge(tip,tail:Lerp(tip,0.38),bend*0.36,0.10*w)
			arm.vein(tip,tail,bend+up*0.085*curl,0.065*w*(1+0.45*curl))
			arm.wisp(tip+wing*0.07,tail+wing*(0.48+fall)+up*(fall+0.36),-bend*0.62,0.14*w)
		end
		local q=if peakAt then sat((t-peakAt)/0.145) else 0
		if peakAt then
			for i,stroke in cone do
				local theta=(i-0.5)*math.pi/3+q*0.14
				local radial=r*math.cos(theta)+up*math.sin(theta)
				local apex=center+up*0.42
				stroke(apex+radial*1.05,apex-f*(4.6+q*2)+radial*(3.65+q*2.15),
					radial*0.83,0.38*(1-q*q))
			end
		end
		if power<=0 and t>0.65 then break end
		Run.RenderStepped:Wait()
	end
	clear(set)
end

function Skewer.contact(pos,aim)
	local set,rays={},{}
	local right=aim:Cross(Vector3.yAxis)
	for i=1,7 do
		rays[i]=ribbon(set,"SkewerContact",if i==2 or i==5 or i==7 then ink else edge,1.45)
	end
	local spark=ribbon(set,"SkewerSpark",Color3.new(1,1,1),0.74)
	local start=os.clock()
	while true do
		local t=(os.clock()-start)/0.19
		if t>=1 then break end
		spark(pos-right*0.13,pos+right*0.18,Vector3.zero,if t<0.18 then 0.117 else 0)
		for i,ray in rays do
			local a=({0.37,0.60,2.73,3.55,3.80,5.87,1.60})[i]
			local wing=right*math.cos(a)+Vector3.yAxis*math.sin(a)
			local q=sat(t*(1+i%3*0.18))
			local d=wing*(4.30+i%3*0.72)-aim*0.95
			local origin=pos+Vector3.yAxis*0.85-aim*0.65
			ray(origin+d*(0.19+0.81*q*q),origin+d*(0.56+0.44*(1-(1-q)^3)),wing*0.42,0.46*(1-q*q))
		end
		Run.RenderStepped:Wait()
	end
	clear(set)
end
return Skewer