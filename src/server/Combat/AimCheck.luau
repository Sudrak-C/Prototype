--!strict
-- Checks the camera direction sent with a click or ability against the one the client
-- last reported (client/AimReport). A direction too far off is pulled back
-- towards that one instead of refusing the attack.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.CombatConfig).AimCheck
local Targets = require(ReplicatedStorage.Shared.Targets)
local Types = require(ReplicatedStorage.Shared.CombatTypes)

local AimCheck = {}

local lastSeen: { [Player]: Vector3 } = {}

-- A flat unit vector, or nil if it isn't a usable direction.
local function clean(value: any): Vector3?
	if typeof(value) ~= "Vector3" then
		return nil
	end
	local flat = value * Vector3.new(1, 0, 1)
	if flat.Magnitude > 0.1 and flat.Magnitude < 2 then -- also refuses NaN
		return flat.Unit
	end
	return nil
end

local function yawOf(look: Vector3): number
	return math.atan2(-look.X, -look.Z)
end

function AimCheck.accept(player: Player, reported: any): Vector3?
	local look = clean(reported)
	local seen = lastSeen[player]
	if not (look and seen) then
		return look
	end
	local from = yawOf(seen)
	local difference = (yawOf(look) - from + math.pi) % (2 * math.pi) - math.pi -- shortest way
	local most = math.rad(Config.MaxDifference)
	return CFrame.Angles(0, from + math.clamp(difference, -most, most), 0).LookVector
end

-- The aim of an attack with this `Aim` config, from the direction the client
-- sent. nil = it goes where the body faces.
function AimCheck.start(
	player: Player,
	char: Model,
	root: BasePart,
	config: Types.AimDef?,
	reported: any
): Types.AimState?
	local look = AimCheck.accept(player, reported)
	if not (config and look) then
		return nil
	end
	local aim: Types.AimState = { look = look, config = config, target = nil }
	Targets.aimed(char, root.Position, aim) -- keeps who was aimed at now
	return aim
end

function AimCheck.init()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CameraLook") :: RemoteEvent
	remote.OnServerEvent:Connect(function(player, look: any)
		lastSeen[player] = clean(look) or lastSeen[player]
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastSeen[player] = nil
	end)
end

return AimCheck
