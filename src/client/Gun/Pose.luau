--!strict
-- How an R6 body holds a gun: only sums, no instances. Given what the movement clips do
-- to the joints this frame, it works out the joints with the gun in the hands: the
-- upper body turns behind the gun, the head looks along it, both hands are put on their
-- grips, and the legs stay exactly where the clip has them.
-- An arm is a block one stud thick. The grip is always on the END of it (GunConfig's
-- Stance says where on it), never inside, or the arms would hide the gun.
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
	prone: number, -- lying down: the upper body stays as the clip has it
	carried: number, -- crawling along: in the right hand, which goes with the clip
	leftFree: number, -- the left arm goes with the clip (vaults, wall runs)
	kick: number, -- what a shot does to it: studs back, ...
	tilt: number, -- ...radians up...
	roll: number, -- ...and over to a side
	-- The reload (Moves).
	load: number, -- how much of it there is; then from Up to Out to Front
	out: number,
	front: number,
	turn: number, -- radians the whole upper body is turned to the right
	left: Vector3, -- where the left hand is on the gun, from its Root...
	along: number, -- ...how much of the stance's Along comes on top...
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
	left: Vector3, -- where the left hand ends up, from the gun's Root
	rightStretch: number, -- studs each arm had to leave its shoulder, for the tests
	leftStretch: number,
}
-- A Stance while it's mixed with others.
type Grip = {
	at: Vector3,
	turn: CFrame,
	twist: number,
	along: number,
	right: Vector3,
	rightRoll: number,
	left: Vector3,
	leftRoll: number,
}

local Pose = {}

local BELT = Vector3.new(-1.1, -1.15, -0.5)
local HEAD_PITCH = 0.7 -- share of the looking up and down the head does...
local LEAN = 0.45 -- ...and the upper body
local HEAD_TURN = 0.5 -- share of the reload's turn the head goes along with
local PIVOT = Vector3.new(0, 0.5, 0) -- the gun goes up and down around here
-- Lying down the chest comes up with the aim. Further down the gun would be in the floor,
-- further up the head in whatever they lie under.
local PRONE_LEAN = 0.9
local LOWEST_PRONE, HIGHEST_PRONE = math.rad(-6), math.rad(15)
-- Crawling along: flat on its side in the hand, beside the body.
local CARRIED = CFrame.fromOrientation(math.rad(4), math.rad(50), math.rad(-80))
local CARRIED_ON = Vector3.new(0.5, 0.03, -0.1) -- where on the end of the right arm

local function gripOf(stance: Config.Stance): Grip
	local turn = stance.Turn
	return {
		at = stance.At,
		turn = CFrame.fromOrientation(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z)),
		twist = stance.Twist,
		along = stance.Along,
		right = stance.Right,
		rightRoll = stance.RightRoll,
		left = stance.Left,
		leftRoll = stance.LeftRoll,
	}
end

-- Changes `grip` into `to` by this share. (Over 1 = a little too far, for a moment.)
local function mix(grip: Grip, to: Grip, share: number)
	if share == 0 then
		return
	end
	grip.at = grip.at:Lerp(to.at, share)
	grip.turn = grip.turn:Lerp(to.turn, share)
	grip.twist += (to.twist - grip.twist) * share
	grip.along += (to.along - grip.along) * share
	grip.right = grip.right:Lerp(to.right, share)
	grip.rightRoll += (to.rightRoll - grip.rightRoll) * share
	grip.left = grip.left:Lerp(to.left, share)
	grip.leftRoll += (to.leftRoll - grip.leftRoll) * share
end

-- The place on the end of an arm, in the arm's own space. side: 1 right, -1 left.
local function placeOnArm(side: number, hand: Vector3): Vector3
	return Vector3.new(hand.X * side, -1 - hand.Y, -hand.Z)
end

-- An arm with this place of it on `grip`, in the torso's space, and how far it had to
-- leave its shoulder for that (- = pushed back into it). It turns around the shoulder the
-- way the joint does, by its inner edge.
local function arm(side: number, grip: Vector3, hand: Vector3, roll: number): (CFrame, number)
	local shoulder = Vector3.new(side, 0.5, 0)
	local place = placeOnArm(side, hand)
	local own = place - Vector3.new(-0.5 * side, 0.5, 0)
	local way = grip - shoulder
	local distance = way.Magnitude
	local goal = if distance > 0.01 then way / distance else -Vector3.yAxis
	local from = own.Unit
	local axis = from:Cross(goal)
	local turn = CFrame.fromAxisAngle(goal, math.rad(roll) * side)
	if axis.Magnitude > 1e-4 then
		turn *= CFrame.fromAxisAngle(axis.Unit, math.atan2(axis.Magnitude, from:Dot(goal)))
	end
	return turn + (grip - turn * place), distance - own.Magnitude
end

-- Where the clip has a joint's second part, in the space of its first.
local function played(joint: Joint): CFrame
	return joint.C0 * joint.Transform * joint.C1:Inverse()
end

-- The Transform that puts it at `place` instead.
local function transformFor(joint: Joint, place: CFrame): CFrame
	return joint.C0:Inverse() * place * joint.C1
end

function Pose.solve(joints: Joints, pose: Config.Pose, input: Hold): Result
	local weight, prone = input.hold, input.prone
	local steady = weight * (1 - input.lowered) * (1 - input.carried)
	local before = played(joints.root) -- the torso in the body's space
	local middle = before.Position

	-- How it's held: a mix of the stances.
	local grip = gripOf(pose.Hold)
	mix(grip, gripOf(pose.Aim), input.aim)
	if input.load > 0 and prone < 1 then
		local loading = gripOf(pose.Up)
		if input.out ~= 0 then
			mix(loading, gripOf(pose.Out), input.out)
		end
		if input.front ~= 0 then
			mix(loading, gripOf(pose.Front), input.front)
		end
		mix(grip, loading, input.load)
	end
	if prone > 0 then
		mix(grip, gripOf(pose.Crawl), prone)
	end

	local turn = input.turn * (1 - prone)
	local pitch = input.pitch
	if prone > 0 then
		pitch += (math.clamp(pitch, LOWEST_PRONE, HIGHEST_PRONE) - pitch) * prone
	end
	local facing = CFrame.Angles(0, input.yaw - turn, 0)

	-- The upper body turns sideways behind the gun and leans a little with it.
	-- It keeps the lean's tilt, or the hips would come apart from the legs.
	local twist = CFrame.Angles(0, -math.rad(grip.twist), 0)
	local turned = input.lean * facing * CFrame.Angles(pitch * LEAN, 0, 0) * twist
	if prone > 0 then
		turned = turned:Lerp(facing * CFrame.Angles(pitch * PRONE_LEAN, 0, 0) * twist * before.Rotation, prone)
	end
	local torso = CFrame.new(middle) * before.Rotation:Lerp(turned, steady)

	-- The gun: along the aim, or lowered. The lean moves it with the shoulders, but it
	-- keeps pointing where it's aimed.
	local pivot = PIVOT * (1 - prone)
	local ready = CFrame.new(pivot)
		* facing
		* CFrame.Angles(pitch, 0, 0)
		* CFrame.new(grip.at - pivot + Vector3.new(0, 0, input.kick))
		* CFrame.Angles(input.tilt, 0, input.roll)
		* grip.turn
	ready = ready.Rotation + middle + input.lean * ready.Position
	if input.lowered > 0 then
		local low = gripOf(pose.Sprint)
		ready = ready:Lerp(torso * CFrame.new(low.at) * low.turn, input.lowered)
		mix(grip, low, input.lowered)
	end
	local rightClip = played(joints.rightArm)
	if input.carried > 0 then
		local hand = rightClip * placeOnArm(1, CARRIED_ON)
		ready = ready:Lerp(CFrame.new(torso * hand) * CFrame.Angles(0, input.yaw, 0) * CARRIED, input.carried)
	end
	local gun = torso:ToObjectSpace(ready)

	local onGun = input.left + Vector3.new(0, 0, grip.along * input.along)
	local leftGrip = (gun * onGun):Lerp(BELT, input.belt)
	local rightPlace, rightStretch = arm(1, gun.Position, grip.right, grip.rightRoll)
	local leftPlace, leftStretch = arm(-1, leftGrip, grip.left, grip.leftRoll)
	rightPlace = rightClip:Lerp(rightPlace, weight * (1 - input.carried))
	leftPlace = played(joints.leftArm):Lerp(leftPlace, weight * (1 - math.max(input.leftFree, input.carried)))

	-- The head looks along the gun, from its own place on the neck.
	local look = CFrame.Angles(0, input.yaw - turn * HEAD_TURN, 0) * CFrame.Angles(pitch * HEAD_PITCH, 0, 0)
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
		left = gun:PointToObjectSpace(leftGrip),
		rightStretch = rightStretch,
		leftStretch = leftStretch,
	}
end

return Pose
