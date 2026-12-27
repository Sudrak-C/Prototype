--!strict
-- The sums of the Survivor's lean: only numbers in and frames out, no instances. They are
-- the ones of the "Turning" script of "Ultimate R6 Movement System", in the same order,
-- so the joints end up exactly where that script puts them. client/Lean gives it what a
-- body does and puts the result on the joints. Numbers: SurvivorMovementConfig.Lean.

local Config = require(script.Parent.SurvivorMovementConfig).Lean

-- The joints it turns, as they are at rest (their C0).
export type Rest = { root: CFrame, neck: CFrame, rightLeg: CFrame, leftLeg: CFrame }
export type Kind = "Walk" | "Sprint" | "Crouch"
export type Input = {
	kind: Kind?, -- nil = no lean now: it fades out
	velocity: Vector3, -- both from where the body faces
	move: Vector3,
	walkSpeed: number,
}
export type State = {
	x: number, -- the tilt, radians
	y: number,
	factor: number,
	lunge: number,
	kind: Kind?, -- of the last step
	joints: Rest, -- the leaned joints, in place of Rest
	tilt: CFrame, -- only the tilt and the lunge, of the body itself
}

local LeanMath = {}

function LeanMath.new(rest: Rest): State
	return {
		x = 0,
		y = 0,
		factor = Config.Tilt.Walk,
		lunge = 0,
		kind = nil,
		joints = table.clone(rest),
		tilt = CFrame.identity,
	}
end

function LeanMath.step(state: State, rest: Rest, input: Input, dt: number)
	local kind = input.kind
	-- Out of a slide or a vault they are sprinting already.
	if kind == "Sprint" and (state.kind == "Walk" or state.kind == "Crouch") then
		state.lunge = Config.Lunge
	elseif kind ~= "Sprint" then
		state.lunge = 0
	end
	state.kind = kind
	state.lunge -= state.lunge * math.min(dt * Config.LungeFade, 1)
	if math.abs(state.lunge) < 0.0005 then
		state.lunge = 0
	end

	-- Turning: the legs and the torso towards the way they go, the head back again.
	local legs, torso, shift = 0, 0, 0
	if kind and input.walkSpeed > 0.1 then
		local x, z = input.velocity.X / input.walkSpeed, input.velocity.Z / input.walkSpeed
		local share = x * (1 - math.abs(z) / 2) * (if z > 0.1 then -1 else 1) -- the other way backwards
		legs = math.rad(Config.LegTurn) * share
		torso = math.rad(Config.TorsoTurn) * share
		shift = Config.LegShift * share
	end

	-- Tilting: with the speed, towards where they want to go.
	local goalX, goalY = 0, 0
	if kind then
		state.factor += (Config.Tilt[kind] - state.factor) * math.min(dt * Config.StateSpeed, 1)
		goalX = -input.move.Z * math.abs(input.velocity.Z) * state.factor
		goalY = -input.move.X * math.abs(input.velocity.X) * state.factor
	end
	local follow = math.min(dt * Config.TiltSpeed, 1)
	state.x += (goalX - state.x) * follow
	state.y += (goalY - state.y) * follow

	local joints = state.joints
	local blend = 1 - Config.Smoothing ^ dt
	local tilt = CFrame.Angles(state.x + state.lunge, state.y, 0)
	local hip = CFrame.new(-shift, 0, 0) * CFrame.Angles(0, -legs, 0)
	joints.root = joints.root:Lerp(rest.root * CFrame.Angles(0, 0, -torso) * tilt, blend)
	joints.neck = joints.neck:Lerp(
		rest.neck * CFrame.Angles(0, 0, torso) * CFrame.Angles(-state.x - state.lunge * Config.HeadShare, 0, 0),
		blend
	)
	joints.rightLeg = joints.rightLeg:Lerp(rest.rightLeg * hip, blend)
	joints.leftLeg = joints.leftLeg:Lerp(rest.leftLeg * hip, blend)
	state.tilt = state.tilt:Lerp(rest.root * tilt * rest.root:Inverse(), blend)
end

return LeanMath
