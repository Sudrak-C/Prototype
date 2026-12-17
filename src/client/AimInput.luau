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

-- Where a hit or leap starts and which way it goes: towards the aimed target,
-- or in lock mode whoever the dot is on right now, or else where the body faces.
function AimInput.frame(char: Model, root: BasePart, aim: Types.AimState?): CFrame
	local look = if aim then nil else CameraLock.dotLook()
	return if look then CFrame.lookAlong(root.Position, look) else Targets.hitFrame(char, root, aim)
end

-- `look` is CameraLock.aimLook() at the input. `speed` shortens how long the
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
