-- StarterPlayerScripts.HollowDayNight (LocalScript)
-- Tube-neon signs and neon edge strips glow at night and read as coloured tubes by day; lightbox
-- signs and screens stay lit all day (S256 correction). Local lights only run at night.
-- Aviation lights on rooftops blink. Research note 12 (S255): signs need a daytime state.
local CS = game:GetService("CollectionService")
local L = game:GetService("Lighting")

local function isNight()
	local t = L.ClockTime
	return t >= 17.8 or t < 6.3
end

local last
local function applyOne(inst, night)
	if inst:IsA("SurfaceGui") then
		-- lightboxes and screens stay lit by day (S256 correction); only tube-neon signs dim
		local host = inst.Parent
		local tube = host and (host.Name == "NeonSign" or host:GetAttribute("SignType") == "neon")
		if not tube then return end
		if inst:GetAttribute("NightBrightness") == nil then inst:SetAttribute("NightBrightness", inst.Brightness) end
		inst.LightInfluence = night and 0 or 1
		inst.Brightness = night and inst:GetAttribute("NightBrightness") or 1
	elseif inst:IsA("BasePart") then
		-- neon edge strips and lanterns: glowing tubes at night, coloured tubes by day
		inst.Material = night and Enum.Material.Neon or Enum.Material.SmoothPlastic
	elseif inst:IsA("Light") then
		inst.Enabled = night
	end
end
-- night skybox (uploaded 2026-12-09): faces stored as Day_/Night_ attributes on the Sky
local FACES = { "Bk", "Dn", "Ft", "Lf", "Rt", "Up" }
local function applySky(night)
	local sky = L:FindFirstChildOfClass("Sky")
	if not sky or not sky:GetAttribute("Night_Bk") then return end
	for _, f in ipairs(FACES) do
		sky["Skybox" .. f] = sky:GetAttribute((night and "Night_" or "Day_") .. f)
	end
end
local function applyAll(force)
	local night = isNight()
	if night == last and not force then return end
	last = night
	applySky(night)
	for _, g in ipairs(CS:GetTagged("HollowSign")) do applyOne(g, night) end
	for _, l in ipairs(CS:GetTagged("HollowNightLight")) do applyOne(l, night) end
	for _, p in ipairs(CS:GetTagged("HollowNeon")) do applyOne(p, night) end
end
applyAll(true)
L:GetPropertyChangedSignal("ClockTime"):Connect(function() applyAll(false) end)
CS:GetInstanceAddedSignal("HollowSign"):Connect(function(i) applyOne(i, isNight()) end)
CS:GetInstanceAddedSignal("HollowNightLight"):Connect(function(i) applyOne(i, isNight()) end)
CS:GetInstanceAddedSignal("HollowNeon"):Connect(function(i) applyOne(i, isNight()) end)

task.spawn(function()
	while true do
		local on = (os.clock() % 1.6) < 0.3
		for _, p in ipairs(CS:GetTagged("HollowBlink")) do
			p.Transparency = on and 0 or 0.75
			local pl = p:FindFirstChildOfClass("PointLight")
			if pl then pl.Enabled = on end
		end
		task.wait(0.1)
	end
end)

-- LED message boards (HollowSignKit.ledStrip): the text runs in from the right and out to the left
task.spawn(function()
	while true do
		local x = 1 - ((os.clock() * 0.15) % 5)
		for _, t in ipairs(CS:GetTagged("HollowLED")) do
			t.Position = UDim2.new(x, 0, t.Position.Y.Scale, 0)
		end
		task.wait(1 / 30)
	end
end)
