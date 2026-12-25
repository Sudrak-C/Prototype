--!strict
-- What the hands and the moving parts of a gun do over time: reloads, the pump, the bolt
-- after a shot. Only sums; client/Gun/View puts them on the model.
-- Places are from the gun's Root (right, up, back).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GunConfig"))

export type Shape = {
	left: Vector3, -- the left hand's own grip
	mag: Vector3?, -- the middle of the magazine; nil = it has none
	magHeight: number,
	bolt: Vector3?,
	pump: boolean,
}
export type Step = {
	left: Vector3, -- where the left hand is...
	belt: number, -- ...and how far on its way to the belt, 0 to 1
	tilt: number,
	mag: Vector3, -- how far the magazine is from its place
	magHidden: boolean,
	bolt: number, -- 0 to 1 back
	pump: number,
}

local Moves = {}

local MAG_OUT = Vector3.new(-0.15, -0.75, 0.1)
local PORT = Vector3.new(0, 0.12, -0.6) -- where shells go in

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- How far `t` is on its way from `from` to `to`.
local function part(t: number, from: number, to: number): number
	return smooth((t - from) / (to - from))
end

-- There and back.
local function bump(t: number, from: number, to: number): number
	if t <= from or t >= to then
		return 0
	end
	return math.sin((t - from) / (to - from) * math.pi)
end

function Moves.rest(shape: Shape): Step
	return { left = shape.left, belt = 0, tilt = 0, mag = Vector3.zero, magHidden = false, bolt = 0, pump = 0 }
end

-- t from 0 to 1: the hand goes to the magazine, pulls it out, takes a new one from the
-- belt, puts it in and works the bolt. Without a magazine or for "Tilt" the gun is only
-- turned over while the hand goes to the belt and back.
function Moves.reload(shape: Shape, gun: Config.Gun, t: number): Step
	local step = Moves.rest(shape)
	step.tilt = part(t, 0, 0.12) - part(t, 0.86, 1)
	local mag = shape.mag
	if gun.Reload == "Tilt" or not mag then
		step.belt = part(t, 0.12, 0.38) - part(t, 0.5, 0.78)
		return step
	end

	local hold = mag - Vector3.new(0, shape.magHeight * 0.35, 0)
	local out = part(t, 0.16, 0.32) - part(t, 0.56, 0.7)
	step.mag = MAG_OUT * out
	step.magHidden = t > 0.36 and t < 0.5 -- the old one is dropped, the new one still at the belt
	step.left = shape.left:Lerp(hold, part(t, 0.02, 0.14)) + step.mag
	step.belt = part(t, 0.32, 0.42) - part(t, 0.46, 0.56)
	local bolt = shape.bolt
	if bolt then
		-- Then to the bolt, back with it, and to the grip again.
		step.bolt = part(t, 0.8, 0.87) - part(t, 0.87, 0.9)
		-- (not further back than the other hand)
		local beside = Vector3.new(bolt.X - 0.12, bolt.Y, math.min(bolt.Z, -0.1) + step.bolt * gun.Pose.Bolt)
		step.left = step.left:Lerp(beside, part(t, 0.71, 0.79))
		step.left = step.left:Lerp(shape.left, part(t, 0.9, 1))
	else
		step.left = step.left:Lerp(shape.left, part(t, 0.74, 0.95))
	end
	return step
end

-- One shell, t from 0 to 1: from the belt up into the gun and back down. `into` = how
-- much of the reload pose there is yet.
function Moves.shell(shape: Shape, t: number, into: number): Step
	local step = Moves.rest(shape)
	step.tilt = smooth(into) * 0.9
	step.left = shape.left:Lerp(PORT + Vector3.new(0, 0, -0.12 * part(t, 0.55, 0.7)), smooth(into))
	step.belt = (1 - (part(t, 0.15, 0.55) - part(t, 0.72, 1))) * smooth(into)
	return step
end

-- After a shot or the last shell; the left hand goes along.
function Moves.pump(step: Step, shape: Shape, gun: Config.Gun, t: number)
	if shape.pump and t > 0 and t < 1 then
		step.pump = bump(t, 0, 1)
		step.bolt = math.max(step.bolt, step.pump)
		step.left += Vector3.new(0, 0, step.pump * (gun.Pose.Pump or 0)) * (1 - step.belt)
	end
end

return Moves
