--!strict
--[[
	Small line icons for controls; abilities have paintings, see Art. Drawn with Path2D, so they
	stay sharp at every size and need no uploads.
	Each icon is a list of strokes on a 24 x 24 grid; a stroke is x, y pairs.
	Icons.new(parent, "Dash", color, thickness) -> icon; icon.setColor(c), icon.setAlpha(transparency)
]]
local Theme = require(script.Parent:WaitForChild("Theme"))

export type Icon = { frame: Frame, setColor: (Color3) -> (), setAlpha: (number) -> () }

local Icons = {}

local function arc(cx: number, cy: number, r: number, from: number, to: number, steps: number): { number }
	local out = {}
	for i = 0, steps do
		local a = math.rad(from + (to - from) * i / steps)
		table.insert(out, cx + math.cos(a) * r)
		table.insert(out, cy + math.sin(a) * r)
	end
	return out
end

local ICONS: { [string]: { { number } } } = {
	Form = { arc(12, 12, 8.5, 200, 340, 9), { 20.4, 3.6, 20, 9, 14.8, 8.2 }, arc(12, 12, 8.5, 20, 160, 9), { 3.6, 20.4, 4, 15, 9.2, 15.8 } },
	Sprint = { { 4, 5, 11, 12, 4, 19 }, { 12, 5, 19, 12, 12, 19 } },
	Dash = { { 13, 4.5, 21, 12, 13, 19.5 }, { 5, 7, 11, 7 }, { 2, 12, 14, 12 }, { 5, 17, 11, 17 } },
	Fly = { { 12, 19, 12, 8 }, { 12, 9, 7, 3.5, 2, 4.5, 4, 11, 12, 13.5 }, { 12, 9, 17, 3.5, 22, 4.5, 20, 11, 12, 13.5 }, { 12, 13.5, 6, 15, 7.5, 20, 12, 16.5, 16.5, 20, 18, 15, 12, 13.5 } },
	Lock = { arc(12, 12, 6.5, 0, 360, 18), { 12, 1.5, 12, 7 }, { 12, 17, 12, 22.5 }, { 1.5, 12, 7, 12 }, { 17, 12, 22.5, 12 } },
	Close = { { 5, 5, 19, 19 }, { 19, 5, 5, 19 } },
	Menu = { { 4, 7, 20, 7 }, { 4, 12, 20, 12 }, { 4, 17, 20, 17 } },
	Left = { { 15, 5, 8, 12, 15, 19 } },
	Right = { { 9, 5, 16, 12, 9, 19 } },
}

function Icons.new(parent: Instance, name: string, color: Color3, thickness: number?): Icon
	local frame = Instance.new("Frame")
	frame.Name = "Icon"
	frame.BackgroundTransparency = 1
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(0.5, 0.5)
	local square = Instance.new("UIAspectRatioConstraint")
	square.Parent = frame
	local paths: { Path2D } = {}
	for _, stroke in ICONS[name] or ICONS.Menu do
		local points = {}
		for i = 1, #stroke, 2 do
			table.insert(points, Path2DControlPoint.new(UDim2.fromScale(stroke[i] / 24, stroke[i + 1] / 24)))
		end
		local path = Instance.new("Path2D")
		path.Color3 = color
		path.Thickness = thickness or 2.5
		path.Parent = frame
		path:SetControlPoints(points)
		table.insert(paths, path)
	end
	frame.Parent = parent
	local tint, alpha = color, 0
	local function paint() -- scripts may not write Path2D.Transparency, so fade toward the panel
		for _, p in paths do
			p.Color3 = tint:Lerp(Theme.Color.Ink, alpha)
		end
	end
	return {
		frame = frame,
		setColor = function(c)
			tint = c
			paint()
		end,
		setAlpha = function(a)
			if a ~= alpha then
				alpha = a
				paint()
			end
		end,
	}
end

return Icons
