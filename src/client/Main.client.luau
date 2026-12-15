--!strict
-- The only LocalScript. Loads every ModuleScript in Controllers, runs init() on all, then start().
local Controllers = script.Parent:WaitForChild("Controllers")

local loaded: { [string]: any } = {}
for _, child in Controllers:GetChildren() do
	if child:IsA("ModuleScript") then
		local ok, mod = pcall(require, child)
		if ok then
			loaded[child.Name] = mod
		else
			warn(`[Hollow] failed to load controller {child.Name}: {mod}`)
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
