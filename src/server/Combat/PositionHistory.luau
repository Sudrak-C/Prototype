--!strict
-- Where everyone was during the last moments, so a hit still counts if the target
-- was in reach a moment ago (as the attacker saw it): HitLatencyForgiveness seconds
-- for melee, GunConfig.Server.LagSeconds for the guns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.CombatConfig).Melee
local GunConfig = require(ReplicatedStorage.Shared.GunConfig)
local Targets = require(ReplicatedStorage.Shared.Targets)

type Sample = { at: number, position: Vector3 }

local PositionHistory = {}

local KEEP = math.max(Config.HitLatencyForgiveness, GunConfig.Server.LagSeconds)

local samples: { [Model]: { Sample } } = {}

local function record()
	local now = os.clock()
	local old = samples
	samples = {} -- forgets everyone who died or left
	for _, target in Targets.list() do
		local list = old[target.model] or {}
		table.insert(list, { at = now, position = target.root.Position })
		while now - list[1].at > KEEP do
			table.remove(list, 1)
		end
		samples[target.model] = list
	end
end

-- Its position now and those of the last `seconds` (melee's, if left out).
function PositionHistory.of(model: Model, root: BasePart, seconds: number?): { Vector3 }
	local positions = { root.Position }
	local now = os.clock()
	local back = seconds or Config.HitLatencyForgiveness
	for _, sample in samples[model] or {} do
		if now - sample.at <= back then
			table.insert(positions, sample.position)
		end
	end
	return positions
end

function PositionHistory.init()
	RunService.Heartbeat:Connect(record)
end

return PositionHistory
