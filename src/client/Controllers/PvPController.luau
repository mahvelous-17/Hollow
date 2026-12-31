--!strict
--[[
	What a player sees of PvP besides the fight itself: the kill feed (top left), a banner when
	they beat someone or are beaten, and a line above stamina while they are in combat, safe
	after spawning, or able to break out of a combo. Everything comes from the server (PvPService); nothing here decides anything.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Net = require(Hollow:WaitForChild("Net"))
local PvP = require(Hollow:WaitForChild("Combat"):WaitForChild("PvP"))
local CharacterState = require(Hollow:WaitForChild("CharacterState"))
local Ui = script.Parent.Parent:WaitForChild("Ui")
local Art = require(Ui:WaitForChild("Art"))
local Kit = require(Ui:WaitForChild("Kit"))
local State = require(Ui:WaitForChild("State"))
local Theme = require(Ui:WaitForChild("Theme"))

local player = Players.LocalPlayer
local C = Theme.Color
local FEED_ROWS, FEED_ROWS_TOUCH, FEED_TIME = 5, 3, 6 -- fewer on touch, to stay off the thumbstick
local BANNER_TIME = 2.6
-- on touch the banner is smaller and starts right of the vitals and the menu button
local BANNER_TOUCH = { scale = 0.6, left = 555, y = 72, note = 27 }

local PvPController = {}

local rows: { Frame } = {}
local feed: Frame
local gui: ScreenGui
local root: Frame
local banner: Frame
local bannerScale: UIScale
local bannerSplash: ImageLabel
local bannerTitle: TextLabel
local bannerNote: TextLabel
local bannerToken = 0
local status: TextLabel

local function build()
	gui = Kit.gui("HollowPvP", 7)
	root = Kit.root(gui, 0.72, true)

	feed = Kit.box({ Name = "Feed", Position = UDim2.fromOffset(28, 14), Size = UDim2.fromOffset(360, 160) }, root)
	Kit.column(feed, 4)
	Kit.onDevice(function(device)
		feed.Position = UDim2.fromOffset(28, if device == "Touch" then 176 else 14) -- under the vitals on touch
	end)

	banner = Kit.box({ Name = "Banner", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.26), Size = UDim2.fromOffset(620, 110), Visible = false }, root)
	bannerScale = Kit.make("UIScale", {}, banner)
	bannerSplash = Art.sprite("Bar", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(600, 74), ImageColor3 = C.Ink, ImageTransparency = 0.2 }, banner)
	bannerTitle = Kit.title("", 38, { Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 50), TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 2 }, banner)
	bannerNote = Kit.text("", { Position = UDim2.fromOffset(0, 82), Size = UDim2.new(1, 0, 0, 22), TextXAlignment = Enum.TextXAlignment.Center, FontFace = Theme.Font.Bold, TextStrokeTransparency = 0.5, ZIndex = 2 }, banner)

	status = Kit.text("", { Name = "Status", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -100), Size = UDim2.fromOffset(300, 20), TextXAlignment = Enum.TextXAlignment.Center, FontFace = Theme.Font.Bold, TextStrokeColor3 = C.Ink, TextStrokeTransparency = 0.4 }, root)

	State.menuChanged:Connect(function(open)
		root.Visible = not open
	end)
end

--- Puts the banner where nothing is covered on this device, and returns its size there.
local function placeBanner(): number
	if Kit.device() ~= "Touch" then
		bannerNote.TextSize = Theme.Text.Body
		banner.Position = UDim2.fromScale(0.5, 0.26)
		return 1
	end
	local width = root.Size.X.Scale * gui.AbsoluteSize.X -- of the screen, in layout points
	local half = banner.Size.X.Offset / 2 * BANNER_TOUCH.scale
	banner.Position = UDim2.fromOffset(math.max(width / 2, BANNER_TOUCH.left + half), BANNER_TOUCH.y)
	bannerNote.TextSize = BANNER_TOUCH.note -- the smaller banner would make it unreadable
	return BANNER_TOUCH.scale
end

local function show(title: string, note: string, color: Color3)
	bannerToken += 1
	local token = bannerToken
	bannerTitle.Text = string.upper(title)
	bannerTitle.TextColor3 = C.Paper
	bannerNote.Text = note
	bannerSplash.ImageColor3 = color
	banner.Visible = true
	local size = placeBanner()
	bannerScale.Scale = size * 1.25
	Kit.tween(bannerScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = size })
	task.delay(BANNER_TIME, function()
		if token == bannerToken then
			banner.Visible = false
		end
	end)
end

local function addRow(killer: string, victim: string, mine: boolean, how: string)
	local row = Kit.box({ Name = "Row", LayoutOrder = math.floor(os.clock() * 1000), Size = UDim2.fromOffset(360, 26) }, feed)
	Art.sprite("Panel", { Position = UDim2.fromOffset(-14, -3), Size = UDim2.fromOffset(380, 32), ImageColor3 = if mine then C.Red else C.Ink, ImageTransparency = 0.3 }, row)
	local line = Kit.box({ Position = UDim2.fromOffset(4, 0), Size = UDim2.fromScale(1, 1), ZIndex = 2 }, row)
	Kit.row(line, 6)
	for i, part in { killer, how, victim } do
		Kit.text(part, { LayoutOrder = i, TextSize = 16, FontFace = if i == 2 then Theme.Font.Medium else Theme.Font.Heavy, TextColor3 = if i == 2 then C.Mute else C.Paper, TextStrokeTransparency = 0.6 }, line)
	end
	table.insert(rows, row)
	if #rows > (if Kit.device() == "Touch" then FEED_ROWS_TOUCH else FEED_ROWS) then
		(table.remove(rows, 1) :: Frame):Destroy()
	end
	task.delay(FEED_TIME, function()
		local i = table.find(rows, row)
		if i then
			table.remove(rows, i)
			row:Destroy()
		end
	end)
end

local function onFeed(killer: string, victim: string, killerId: number, victimId: number, streak: number, left: boolean, devoured: boolean?)
	local me = player.UserId
	addRow(killer, victim, killerId == me or victimId == me, if left then "chased off" elseif devoured then "devoured" else "beat")
	if killerId == me then
		show(
			if left then `{victim} ran` elseif devoured then `{victim} devoured` else `{victim} is dead`,
			if streak > 1 then `{streak} in a row` elseif left then "Leaving a fight counts as a loss." else "",
			C.Red
		)
	elseif victimId == me then
		show(if devoured then "Devoured" else "You died", if devoured then `By {killer}` else `Beaten by {killer}`, C.Ink)
	end
end

local function secondsLeft(holder: Instance?, name: string): number
	local t = holder and holder:GetAttribute(name)
	return if type(t) == "number" then t - Workspace:GetServerTimeNow() else 0
end

local function refreshStatus()
	local safe = secondsLeft(player.Character, "SafeUntil")
	local text, color = "", C.Paper
	if safe > 0 then
		text = `Safe for {math.ceil(safe)} s, or until you attack`
	elseif PvP.inCombat(player) then
		text, color = `In combat  {math.ceil(secondsLeft(player, "InFightUntil"))}`, C.RedSoft
	end
	local char = player.Character
	local meter = char and char:GetAttribute("Breakout")
	if type(meter) == "number" and meter >= 1 and safe <= 0 then
		local device = Kit.device()
		local key = if device == "Touch" then "Dash" elseif device == "Gamepad" then "B" else "Q"
		if CharacterState.isStunned(char) then
			text, color = `{key}  Break out!`, C.Paper
		else
			text = if text == "" then "Breakout ready" else `{text}   ·   Breakout ready`
		end
	end
	if status.Text ~= text then
		status.Text, status.TextColor3 = text, color
	end
end

function PvPController.init()
	build()
end

function PvPController.start()
	Net.event("PvP", "Feed").OnClientEvent:Connect(onFeed)
	RunService.Heartbeat:Connect(refreshStatus)
end

return PvPController
