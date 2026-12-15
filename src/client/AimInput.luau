--!strict
-- Aim assist for any attack with an `Aim` table (CombatTypes.AimDef): picks
-- the best target near where the camera looked and, in free camera, turns the
-- body to it. Never moves the camera or enters lock mode.
-- The server picks for itself (server/Combat/AimCheck).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Targets = require(Shared:WaitForChild("Targets"))
local Types = require(Shared:WaitForChild("CombatTypes"))
local CameraLock = require(script.Parent.CameraLock)

local AimInput = {}

-- `look` is the camera's direction at the input. `speed` shortens how long the
-- body keeps facing the target (2 = half as long).
function AimInput.start(
	char: Model,
	root: BasePart,
	config: Types.AimDef?,
	look: Vector3?,
	turnBody: boolean,
	speed: number
): Types.AimState?
	if not (config and look) then
		return nil
	end
	local aim: Types.AimState = { look = look, config = config, target = nil }
	local target = Targets.aimed(char, root.Position, aim)
	CameraLock.stopTurn() -- an earlier attack's
	if target and turnBody then
		CameraLock.turnTo(target.root, config, config.AimHoldTime / speed)
	end
	return aim
end

return AimInput
