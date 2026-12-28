--!strict
-- What the hands and the moving parts of a gun do over time: reloads, the pump, the bolt
-- after a shot. Only sums; client/Gun/View puts them on the model, Pose on the body.
-- When what happens in a reload is GunConfig.Reload, the poses it goes through are the
-- gun's Up, Out and Front. Places are from the gun's Root (right, up, back).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GunConfig"))

export type Shape = {
	left: Vector3, -- the left hand's own grip
	mag: Vector3?, -- the middle of the magazine; nil = it has none
	magHeight: number,
	bolt: Vector3?,
	boltTravel: number,
	pump: boolean,
	pumpTravel: number,
	scale: number,
}
export type Step = {
	-- The body (Pose.Hold says more).
	load: number,
	out: number,
	front: number,
	left: Vector3, -- where the left hand is...
	along: number, -- ...1 = on its own grip, 0 = on something else...
	belt: number, -- ...and how far on its way to the belt, 0 to 1
	-- The gun.
	mag: "In" | "Hand" | "Gone",
	magHold: Vector3, -- where the hand has the magazine when it's in its place
	bolt: number, -- 0 to 1 back
	pump: number,
}

local Moves = {}

local R = Config.Reload

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- How far `t` is on its way through this part of the reload.
local function part(t: number, span: { number }): number
	return smooth((t - span[1]) / (span[2] - span[1]))
end

-- There and back.
local function bump(t: number, from: number, to: number): number
	if t <= from or t >= to then
		return 0
	end
	return math.sin((t - from) / (to - from) * math.pi)
end

function Moves.rest(shape: Shape): Step
	return {
		load = 0,
		out = 0,
		front = 0,
		left = shape.left,
		along = 1,
		belt = 0,
		mag = "In",
		magHold = Vector3.zero,
		bolt = 0,
		pump = 0,
	}
end

-- A magazine, t from 0 to 1: the muzzle goes up with the hand on the magazine, the gun leans
-- over to the side while it comes out, and back; a new one from the belt goes in, then the
-- bolt. The upper body stays as it was: only arms, gun and head do all this. Without a magazine or for "Tilt" the hand only
-- goes to the belt and back.
function Moves.reload(shape: Shape, gun: Config.Gun, t: number): Step
	local step = Moves.rest(shape)
	step.load = part(t, R.Up) * (1 - part(t, R.Home))
	step.out = part(t, R.ToSide)
	step.front = part(t, R.ToFront)
	step.belt = part(t, R.ToBelt) - part(t, R.FromBelt)

	local mag = shape.mag
	local bolt = shape.bolt
	local hold = if gun.Reload == "Tilt" or not mag then shape.left else mag - Vector3.new(0, shape.magHeight * 0.35, 0)
	step.magHold = hold
	local pulled = part(t, R.Pull) - part(t, R.Push)
	local out = if t > R.ToBelt[2] then R.NewOut else R.Out
	step.left = shape.left:Lerp(hold, part(t, R.ToMag)) + out * pulled * shape.scale
	step.along = 1 - part(t, R.ToMag)
	if t >= R.Pull[1] and t < R.Push[2] then
		-- The old one is dropped at the belt, where the new one comes from.
		step.mag = if t > R.ToBelt[2] and t < R.FromBelt[1] then "Gone" else "Hand"
	end
	local home = part(t, R.LeftHome)
	if bolt then
		-- To the bolt, back with it, and to the grip again.
		step.bolt = part(t, R.Bolt) - part(t, R.BoltHome)
		-- (from the side, and where it's neither in the way of the other hand nor out of reach)
		local at = math.clamp(bolt.Z, R.BoltFront * shape.scale, R.BoltBack * shape.scale)
		local beside = Vector3.new(bolt.X - 0.12, bolt.Y, at + step.bolt * shape.boltTravel)
		step.left = step.left:Lerp(beside, part(t, R.ToBolt))
	end
	step.left = step.left:Lerp(shape.left, home)
	step.along = math.max(step.along, home)
	return step
end

-- One shell, t from 0 to 1: from the belt up into the gun and back down. `into` = how
-- much of the reload pose there is yet.
function Moves.shell(shape: Shape, t: number, into: number): Step
	local step = Moves.rest(shape)
	local share = smooth(into)
	local S = R.Shell
	step.load = share
	step.along = 1 - share
	local port = (S.Port + Vector3.new(0, 0, -0.12 * part(t, S.In))) * shape.scale
	step.left = shape.left:Lerp(port, share)
	step.belt = (1 - (part(t, S.FromBelt) - part(t, S.ToBelt))) * share
	return step
end

-- After a shot or the last shell; the left hand goes along.
function Moves.pump(step: Step, shape: Shape, t: number)
	if shape.pump and t > 0 and t < 1 then
		step.pump = bump(t, 0, 1)
		step.bolt = math.max(step.bolt, step.pump)
		step.left += Vector3.new(0, 0, step.pump * shape.pumpTravel) * step.along * (1 - step.belt)
	end
end

-- From one step to another, `share` from 0 to 1: into a reload and out of one, wherever it
-- is by then, without a jump.
function Moves.blend(from: Step, to: Step, share: number): Step
	local s = smooth(share)
	local function between(a: number, b: number): number
		return a + (b - a) * s
	end
	-- Which reload pose counts only as much as it's there.
	local old, new = from.load * (1 - s), to.load * s
	local which = if old + new > 1e-6 then new / (old + new) else s
	return {
		load = old + new,
		out = from.out + (to.out - from.out) * which,
		front = from.front + (to.front - from.front) * which,
		left = from.left:Lerp(to.left, s),
		along = between(from.along, to.along),
		belt = between(from.belt, to.belt),
		mag = to.mag,
		magHold = to.magHold,
		bolt = between(from.bolt, to.bolt),
		pump = to.pump,
	}
end

return Moves
