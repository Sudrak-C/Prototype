--!strict
-- Developer-only hitbox visualizer, toggled with /hitboxes. The on/off state
-- is the ReplicatedStorage attribute "HitboxDebug": clients draw the hitboxes
-- they run, and Hitbox.lua draws server-run (NPC) hitboxes through show().

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.CombatConfig).Debug
local HitboxVisual = require(ReplicatedStorage.Shared.HitboxVisual)
local Types = require(ReplicatedStorage.Shared.CombatTypes)
local Commands = require(script.Parent.Parent.Commands)

local HitboxDebug = {}

local function isEnabled(): boolean
	return ReplicatedStorage:GetAttribute("HitboxDebug") == true
end

local function display(shape: Instance)
	shape.Parent = workspace
	Debris:AddItem(shape, Config.HitboxShowTime)
end

function HitboxDebug.show(cframe: CFrame, size: Vector3)
	if isEnabled() then
		display(HitboxVisual.make(size, cframe))
	end
end

function HitboxDebug.showSphere(center: Vector3, radius: number)
	if isEnabled() then
		display(HitboxVisual.makeSphere(radius, center))
	end
end

function HitboxDebug.showCone(frame: CFrame, cone: Types.ConeDef)
	if isEnabled() then
		display(HitboxVisual.makeCone(cone, frame))
	end
end

-- Prints while /hitboxes is on.
function HitboxDebug.log(text: string)
	if isEnabled() then
		print(text)
	end
end

function HitboxDebug.init()
	ReplicatedStorage:SetAttribute("HitboxDebug", false)
	Commands.register(Config.Commands.Hitboxes, function(player)
		local on = not isEnabled()
		ReplicatedStorage:SetAttribute("HitboxDebug", on)
		print(`[HitboxDebug] {on and "ON" or "OFF"} (by {player.Name})`)
	end)
end

return HitboxDebug
