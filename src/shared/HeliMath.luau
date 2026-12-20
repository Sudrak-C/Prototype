--!strict
-- Where the heli is while it flies away, and how far someone is from it. The
-- server only says when it lifts off; every client works out the same flight
-- from that, so it's smooth. Numbers: RoundConfig.Heli.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RoundConfig")).Heli

local HeliMath = {}

-- 0 to 1: how much of its speed it has, `seconds` after it started to move.
local function share(seconds: number): number
	return 1 - math.exp(-math.max(seconds, 0) / Config.RampSeconds)
end

-- How far that took it.
local function travel(seconds: number, speed: number): number
	return speed * (math.max(seconds, 0) - Config.RampSeconds * share(seconds))
end

-- Its pivot `seconds` after lifting off from `rest`: straight up, then forward
-- too, with its nose down.
function HeliMath.pose(rest: CFrame, seconds: number): CFrame
	local flying = seconds - Config.FlyDelay
	return rest
		* CFrame.new(0, travel(seconds, Config.ClimbSpeed), -travel(flying, Config.FlySpeed))
		* CFrame.Angles(-math.rad(Config.Tilt) * share(flying), 0, 0)
end

-- From a point to the nearest side of a part; 0 inside it.
function HeliMath.distance(part: BasePart, point: Vector3): number
	local at = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	local x = math.max(math.abs(at.X) - half.X, 0)
	local y = math.max(math.abs(at.Y) - half.Y, 0)
	local z = math.max(math.abs(at.Z) - half.Z, 0)
	return Vector3.new(x, y, z).Magnitude
end

return HeliMath
