--!strict
--[[
	Server side of the Lantern Moth's flight (T).
	  client -> Movement.Fly("Fly" | "Glide" | "Land")
	The client flies its own body (CharacterController.Flight). The server says whether it may,
	takes the stamina, and writes the character attribute Flight, which other clients draw from.
	Out of stamina, or in combat with another player, the wings only glide; anything in FlightRules.mayFly ends the flight.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Hollow = ReplicatedStorage:WaitForChild("Hollow")
local Config = require(Hollow:WaitForChild("Config"))
local FlightRules = require(Hollow:WaitForChild("Combat"):WaitForChild("FlightRules"))
local SkillTrees = require(Hollow:WaitForChild("Combat"):WaitForChild("SkillTrees"))
local Net = require(Hollow:WaitForChild("Net"))
local Movement = require(script.Parent:WaitForChild("Movement"))
local PlayerState = require(script.Parent:WaitForChild("PlayerState"))

local F = Config.Flight

local FlightService = {}

local airborne: { [Player]: Model } = {}

local function setMode(player: Player, char: Model, mode: FlightRules.Mode?)
	airborne[player] = if mode then char else nil
	char:SetAttribute("Flight", mode)
end

local function onFly(player: Player, want: any)
	local char = player.Character
	if not char or type(want) ~= "string" then
		return
	end
	if want == "Land" then -- always allowed, and before the rate limit: a lost landing would go on costing
		setMode(player, char, nil)
		return
	end
	if not Net.allow(player, "Movement.Fly", 5) or not FlightRules.mayFly(char, player) then
		return -- the client sees that the attribute never came
	end
	if want == "Glide" then
		if FlightRules.modeOf(char) then
			setMode(player, char, "Glide")
		end
	elseif want == "Fly" then
		if FlightRules.mayBeat(player) and player:GetAttribute("Exhausted") ~= true and PlayerState.get(player, "Stamina") >= F.MinStamina then
			setMode(player, char, "Fly")
		end
	end
end

local function step(dt: number)
	for player, char in airborne do
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if player.Character ~= char or not root or not FlightRules.mayFly(char, player) then
			setMode(player, char, nil)
		elseif FlightRules.modeOf(char) == "Fly" then
			local v = root.AssemblyLinearVelocity
			local fast = Vector2.new(v.X, v.Z).Magnitude > (F.Speed + F.FastSpeed) / 2
			local breath = Movement.spend(player, (if fast then F.FastDrain else F.Drain) * (1 - SkillTrees.trait(char, "flight")) * dt)
			if not breath or not FlightRules.mayBeat(player) then
				setMode(player, char, "Glide")
			end
		else
			Movement.spend(player, 0) -- no getting your breath back before you land
		end
	end
end

function FlightService.init()
	Net.event("Movement", "Fly").OnServerEvent:Connect(onFly)
end

function FlightService.start()
	RunService.Heartbeat:Connect(step)
	Players.PlayerRemoving:Connect(function(player)
		airborne[player] = nil
	end)
end

return FlightService
