--!strict
-- How an R6 body holds a gun: only sums, no instances. Given what the movement clips do
-- to the joints this frame, it works out the joints with the gun in the hands: the
-- upper body turns behind the gun, the head looks along it, both hands are put on their
-- grips, and the legs stay exactly where the clip has them.
-- "Body" is the space of the HumanoidRootPart, "torso" that of the Torso.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GunConfig"))

export type Joint = { C0: CFrame, C1: CFrame, Transform: CFrame }
export type Joints = {
	root: Joint,
	neck: Joint,
	rightArm: Joint,
	leftArm: Joint,
	rightLeg: Joint,
	leftLeg: Joint,
}
export type Hold = {
	lean: CFrame, -- how the body tilts with the way it moves, in its own space (client/Lean)
	pitch: number, -- radians, up is +
	yaw: number, -- radians from where the body faces, left is +
	hold: number, -- all of these 0 to 1: how much of the pose there is at all
	aim: number,
	lowered: number,
	leftFree: number, -- the left arm goes with the clip (vaults, wall runs)
	twist: number, -- how much the upper body goes along with the aim
	kick: number,
	roll: number, -- radians a shot has twisted it
	tilt: number, -- turned over a bit, for a reload
	left: Vector3, -- where the left hand is on the gun, from its Root...
	belt: number, -- ...and how far on its way from there to the belt
}
export type Result = {
	root: CFrame,
	neck: CFrame,
	rightArm: CFrame,
	leftArm: CFrame,
	rightLeg: CFrame,
	leftLeg: CFrame,
	gun: CFrame, -- the gun's Root in the torso's space
	rightStretch: number, -- studs each arm had to leave its shoulder, for the tests
	leftStretch: number,
}

local Pose = {}

local SHOULDER = Vector3.new(1.5, 0.5, 0) -- the middle of the arm's top; -X for the left one
local HAND_IN = 0.25 -- the grip is this far up from the end of the arm
local REACH = 1.5 - HAND_IN -- from the shoulder to the grip with the arm in its place
local BELT = Vector3.new(-1.05, -0.75, -0.55)
local HEAD_PITCH = 0.7 -- share of the looking up and down the head does...
local LEAN = 0.45 -- ...and the upper body
local PIVOT = Vector3.new(0, 0.5, 0) -- the gun goes up and down around here

-- Lowered: across the front of the body, pointing down to the left.
local LOW = CFrame.new(0.7, 0.2, -0.65) * CFrame.Angles(0, math.rad(60), 0) * CFrame.Angles(math.rad(-25), 0, 0)
-- A short gun in both hands: down in front.
local LOW_PISTOL = CFrame.new(0.08, -0.05, -0.75) * CFrame.Angles(math.rad(-48), 0, 0)
local TILT = CFrame.Angles(math.rad(16), 0, math.rad(-24))

-- An arm with its hand on `grip`, in the torso's space.
local function arm(side: number, grip: Vector3): (CFrame, number)
	local shoulder = SHOULDER * Vector3.new(side, 1, 1)
	local offset = grip - shoulder
	local distance = offset.Magnitude
	local up = if distance > 0.01 then -offset / distance else Vector3.yAxis
	-- The back of the arm: as near to the body's own back as it can be.
	local back = Vector3.zAxis - up * up.Z
	if back.Magnitude < 0.2 then
		back = -Vector3.yAxis + up * up.Y -- held straight out: its back is up
		back = -back
	end
	back = back.Unit
	local center = grip + up * (1 - HAND_IN)
	return CFrame.fromMatrix(center, up:Cross(back), up, back), distance - REACH
end

-- Where the clip has a joint's second part, in the space of its first.
local function played(joint: Joint): CFrame
	return joint.C0 * joint.Transform * joint.C1:Inverse()
end

-- The Transform that puts it at `place` instead.
local function transformFor(joint: Joint, place: CFrame): CFrame
	return joint.C0:Inverse() * place * joint.C1
end

-- The fine tuning of the pose (GunConfig's Offset): the gun's own, and both hands'.
local function fineTuning(pose: Config.Pose, input: Hold): (CFrame, Vector3, Vector3)
	local gun, right, left = CFrame.identity, Vector3.zero, Vector3.zero
	local ready = 1 - input.lowered
	for _, entry in
		{
			{ pose.Hold, ready * (1 - input.aim) },
			{ pose.AimOffset, ready * input.aim },
			{ pose.Sprint, input.lowered },
		} :: { any }
	do
		local offset: Config.Offset?, share = entry[1], entry[2]
		if offset and share > 0 then
			local turn = offset.Turn * math.rad(share)
			gun *= CFrame.new(offset.Move * share) * CFrame.Angles(turn.X, turn.Y, turn.Z)
			right += offset.Right * share
			left += offset.Left * share
		end
	end
	return gun, right, left
end

function Pose.solve(joints: Joints, pose: Config.Pose, input: Hold): Result
	local weight = input.hold
	local steady = weight * (1 - input.lowered)
	local before = played(joints.root) -- the torso in the body's space
	local middle = before.Position

	local aim = CFrame.Angles(0, input.yaw, 0) * CFrame.Angles(input.pitch, 0, 0)

	-- The upper body turns sideways behind the gun and leans a little with it.
	-- It keeps the lean's tilt, or the hips would come apart from the legs.
	local turned = input.lean
		* CFrame.Angles(0, input.yaw, 0)
		* CFrame.Angles(input.pitch * LEAN, 0, 0)
		* CFrame.Angles(0, -math.rad(pose.Twist), 0)
	local torso = CFrame.new(middle) * before.Rotation:Lerp(turned, steady * input.twist)

	-- The gun: along the aim, or across the body when lowered.
	local at = pose.Hip:Lerp(pose.Aim, input.aim)
	local ready = CFrame.new(middle + PIVOT)
		* aim
		* CFrame.new(at - PIVOT + Vector3.new(0, 0, input.kick * 0.5))
		* CFrame.Angles(math.rad(6) * input.kick, 0, input.roll)
	ready *= CFrame.identity:Lerp(TILT, input.tilt)
	local low = torso * (if pose.Pistol then LOW_PISTOL else LOW)
	local gun = torso:ToObjectSpace(ready:Lerp(low, input.lowered))

	local rightGrip, left = gun.Position, input.left
	if pose.Hold or pose.AimOffset or pose.Sprint then
		local change, right, more = fineTuning(pose, input)
		gun *= change
		rightGrip = (gun * CFrame.new(right)).Position
		left += more
	end

	local leftGrip = (gun * CFrame.new(left)).Position:Lerp(BELT, input.belt)
	local rightPlace, rightStretch = arm(1, rightGrip)
	local leftPlace, leftStretch = arm(-1, leftGrip)
	rightPlace = played(joints.rightArm):Lerp(rightPlace, weight)
	leftPlace = played(joints.leftArm):Lerp(leftPlace, weight * (1 - input.leftFree))

	-- The head looks along the gun, from its own place on the neck.
	local look = CFrame.Angles(0, input.yaw, 0) * CFrame.Angles(input.pitch * HEAD_PITCH, 0, 0)
	local headBefore = (before * played(joints.neck)).Rotation
	local head = headBefore:Lerp(look, steady)
	local neck = joints.neck.C0.Rotation:Inverse() * torso.Rotation:Inverse() * head * joints.neck.C1.Rotation

	-- The legs don't notice.
	local undo = torso:Inverse() * before

	return {
		root = transformFor(joints.root, torso),
		neck = neck,
		rightArm = transformFor(joints.rightArm, rightPlace),
		leftArm = transformFor(joints.leftArm, leftPlace),
		rightLeg = transformFor(joints.rightLeg, undo * played(joints.rightLeg)),
		leftLeg = transformFor(joints.leftLeg, undo * played(joints.leftLeg)),
		gun = gun,
		rightStretch = rightStretch,
		leftStretch = leftStretch,
	}
end

return Pose
