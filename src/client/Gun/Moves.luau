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
	turn: number, -- 0 to 1 of the gun's ReloadTurn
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

-- The same with a snap: fast off, a tiny bit too far, and back.
local function snap(t: number, span: { number }): number
	local x = (t - span[1]) / (span[2] - span[1])
	if x <= 0 then
		return 0
	elseif x >= 1 + R.Settle then
		return 1
	end
	-- Past the end it swings back over the Settle share.
	if x <= 1 then
		return (1 - (1 - x) ^ 2) * (1 + R.Overshoot)
	end
	return 1 + R.Overshoot * (1 - smooth((x - 1) / R.Settle))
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
		turn = 0,
		left = shape.left,
		along = 1,
		belt = 0,
		mag = "In",
		magHold = Vector3.zero,
		bolt = 0,
		pump = 0,
	}
end

-- A magazine, t from 0 to 1: the muzzle goes up beside the head with the hand on the
-- magazine, the whole upper body snaps to the side while it comes out, and back; a new one
-- from the belt goes in, then the bolt. Without a magazine or for "Tilt" the hand only
-- goes to the belt and back.
function Moves.reload(shape: Shape, gun: Config.Gun, t: number): Step
	local step = Moves.rest(shape)
	step.load = part(t, R.Up) * (1 - part(t, R.Home))
	step.turn = snap(t, R.Turn) - snap(t, R.Back)
	step.out = snap(t, R.Turn)
	step.front = snap(t, R.Back)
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

-- `step` with only this share of it left: how a reload that's stopped goes back.
function Moves.fade(step: Step, shape: Shape, share: number): Step
	local rest = Moves.rest(shape)
	share = smooth(share)
	rest.load = step.load * share
	rest.out, rest.front = step.out, step.front
	rest.turn = step.turn * share
	rest.left = shape.left:Lerp(step.left, share)
	rest.along = 1 + (step.along - 1) * share
	rest.belt = step.belt * share
	return rest
end

return Moves
