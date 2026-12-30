--!strict
-- The only server Script. Loads every ModuleScript in Services, runs init() on all, then start().
local Services = script.Parent:WaitForChild("Services")

local loaded: { [string]: any } = {}
for _, child in Services:GetChildren() do
	if child:IsA("ModuleScript") then
		local ok, mod = pcall(require, child)
		if ok then
			loaded[child.Name] = mod
		else
			warn(`[Hollow] failed to load service {child.Name}: {mod}`)
		end
	end
end

for name, mod in loaded do
	if type(mod) == "table" and type(mod.init) == "function" then
		local ok, err = pcall(mod.init)
		if not ok then
			warn(`[Hollow] {name}.init failed: {err}`)
		end
	end
end

for name, mod in loaded do
	if type(mod) == "table" and type(mod.start) == "function" then
		task.spawn(function()
			local ok, err = pcall(mod.start)
			if not ok then
				warn(`[Hollow] {name}.start failed: {err}`)
			end
		end)
	end
end

script:SetAttribute("Ready", true)
