--!strict
-- How an R6 body holds a gun: only sums, no instances. Given what the movement clips do
-- to the joints this frame, it works out the joints with the gun in the hands: the
-- upper body turns behind the gun, the head looks along it, both hands are put on their
-- grips, and the legs stay exactly where the clip has them.
-- An arm is a block one stud thick. The gun lies on top of the END of it (GunConfig's
-- Stance says where on it); the arm turns so that its upper side is always under the gun.
-- The end of the stock is fixed to the shoulder: the gun turns around it, and goes along
-- with everything the upper body does, so it never leaves it.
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
	leap: number, -- in a sprint jump: the body and both arms go with the clip, the gun in the right hand
	leftFree: number, -- the left arm goes with the clip (vaults, wall runs)
	kick: number, -- what a shot does to it: studs back, ...
	tilt: number, -- ...radians up...
	roll: number, -- ...and over to a side
	stock: Vector3?, -- the end of the gun's stock, from its Root; nil = it has none
	level: number, -- 0 to 1: how much of the stance's Turn is gone, for a shot from the hip
	sway: CFrame, -- of the upper body, under a heavy gun
	-- The reload (Moves).
	load: number, -- how much of it there is; then from Up to Out to Front
	out: number,
	front: number,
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
	middle: Vector3, -- of the chest, in the body's space: what aimAt's places are from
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
	cheek: number,
}

local Pose = {}

local BELT = Vector3.new(-1.1, -1.15, -0.5)
local BELT_IN = 0.6 -- how firmly the left arm's upper side looks inwards down there
local HEAD_PITCH = 0.7 -- share of the looking up and down the head does...
local LEAN = 0.45 -- ...and the upper body
-- Aiming up or down it turns further behind a long gun, by these shares of it, or the left
-- arm wouldn't reach the front.
local REACH_UP, REACH_DOWN = 0.27, 0.12
local HEAD_LOAD = math.rad(9) -- it looks down at the gun a little during a reload
local PIVOT = Vector3.new(0, 0.5, 0) -- a gun without a stock goes up and down around here
local TRIES = 4 -- of aimAt, each one closer
-- Lying down the chest comes up with the aim. Further down the gun would be in the floor,
-- further up the head in whatever they lie under.
local PRONE_LEAN = 0.9
local LOWEST_PRONE, HIGHEST_PRONE = math.rad(-6), math.rad(15)
-- Crawling along: flat on its side in the hand, beside the body.
local CARRIED = CFrame.fromOrientation(math.rad(4), math.rad(50), math.rad(-80))
local CARRIED_ON = Vector3.new(0.5, 0.03, -0.1) -- where on the end of the right arm

local LEAP_TURN = CFrame.fromOrientation(math.rad(Config.Leap.Turn.X), math.rad(Config.Leap.Turn.Y), math.rad(Config.Leap.Turn.Z))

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
		cheek = stance.Cheek,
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
	grip.cheek += (to.cheek - grip.cheek) * share
end

-- The place on the end of an arm, in the arm's own space. side: 1 right, -1 left.
local function placeOnArm(side: number, hand: Vector3): Vector3
	return Vector3.new(hand.X * side, -1 - hand.Y, -hand.Z)
end

-- The part of `up` that's across `way`, one stud long.
local function across(way: Vector3, up: Vector3): Vector3
	local flat = up - way * way:Dot(up)
	if flat.Magnitude < 0.05 then
		flat = Vector3.zAxis - way * way.Z -- pointing right along it
	end
	return flat.Unit
end

-- An arm with this place of it on `grip`, in the torso's space, and how far it had to
-- leave its shoulder for that (- = pushed back into it). It turns around the shoulder the
-- way the joint does, by its inner edge. Its upper side looks `up`, but for `roll`.
local function arm(side: number, grip: Vector3, hand: Vector3, roll: number, up: Vector3): (CFrame, number)
	local shoulder = Vector3.new(side, 0.5, 0)
	local place = placeOnArm(side, hand)
	local own = place - Vector3.new(-0.5 * side, 0.5, 0)
	local way = grip - shoulder
	local distance = way.Magnitude
	local goal = if distance > 0.01 then way / distance else -Vector3.yAxis
	local from = own.Unit
	-- From the arm's own two directions to where they should go.
	local ownUp, goalUp = across(from, -Vector3.zAxis), across(goal, up)
	local turn = CFrame.fromMatrix(Vector3.zero, goal, goalUp)
		* CFrame.fromMatrix(Vector3.zero, from, ownUp):Inverse()
	if roll ~= 0 then
		turn = CFrame.fromAxisAngle(goal, math.rad(roll) * side) * turn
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

-- From one place of it to another, around the joint.
local function around(joint: Joint, from: CFrame, to: CFrame, share: number): CFrame
	return joint.C0 * transformFor(joint, from):Lerp(transformFor(joint, to), share) * joint.C1:Inverse()
end

-- What the gun's own place needs to know.
type Where = {
	lean: CFrame,
	sway: CFrame,
	facing: CFrame, -- where it's aimed, flat
	pitch: number,
	kick: number,
	tilt: number,
	roll: number,
	stock: Vector3?,
}

-- The upper body turned sideways behind the gun; it leans a little with the aim. It keeps
-- the lean's tilt, or the hips would come apart from the legs.
local function behind(grip: Grip, w: Where): CFrame
	local twist = math.rad(grip.twist)
	if w.stock then
		twist += math.max(w.pitch * REACH_UP, -w.pitch * REACH_DOWN)
	end
	return w.lean * w.facing * CFrame.Angles(w.pitch * LEAN, 0, 0) * w.sway * CFrame.Angles(0, -twist, 0)
end

-- The gun along the aim, from the middle of the chest in the body's space, standing. Where
-- it's fixed to the shoulder is where the stance has it with a level aim; from there it
-- goes with the body. Only its place: it keeps pointing where it's aimed.
local function ready(grip: Grip, w: Where): CFrame
	local stock = w.stock
	local fixed = if stock then grip.at + grip.turn * stock else PIVOT
	local at = behind(grip, w) * (CFrame.Angles(0, math.rad(grip.twist), 0) * fixed)
	local aimed = w.facing * CFrame.Angles(w.pitch, 0, 0)
	local gun = aimed * CFrame.Angles(w.tilt, 0, w.roll) * grip.turn
	local back = aimed * Vector3.new(0, 0, w.kick)
	return gun + at + back + (if stock then gun * -stock else aimed * (grip.at - PIVOT))
end

-- The same lying down.
local function readyProne(grip: Grip, w: Where): CFrame
	local gun = w.facing
		* CFrame.Angles(w.pitch, 0, 0)
		* CFrame.new(grip.at + Vector3.new(0, 0, w.kick))
		* CFrame.Angles(w.tilt, 0, w.roll)
		* grip.turn
	return gun.Rotation + w.lean * gun.Position
end

local function clampProne(pitch: number, prone: number): number
	return pitch + (math.clamp(pitch, LOWEST_PRONE, HIGHEST_PRONE) - pitch) * prone
end

-- The pitch and yaw (radians) with which the barrel points exactly at `goal`, a place from
-- the middle of the chest in the body's space. The gun is beside the chest, so for close
-- goals that's quite different from where the chest would point. `barrel` = any point of the
-- barrel's line, from Root. Without the Turn of the stance: that's gone when it fires.
function Pose.aimAt(pose: Config.Pose, goal: Vector3, barrel: Vector3, lean: CFrame, stock: Vector3?, aim: number, prone: number): (number, number)
	local grip = gripOf(pose.Hold)
	mix(grip, gripOf(pose.Aim), aim)
	mix(grip, gripOf(pose.Crawl), prone)
	grip.turn = CFrame.identity
	local w: Where = {
		lean = lean,
		sway = CFrame.identity,
		facing = CFrame.identity,
		pitch = 0,
		kick = 0,
		tilt = 0,
		roll = 0,
		stock = stock,
	}
	local from = PIVOT
	local pitch, yaw = 0, 0
	for _ = 0, TRIES do
		local way = goal - from
		pitch = math.atan2(way.Y, math.sqrt(way.X * way.X + way.Z * way.Z))
		yaw = math.atan2(-way.X, -way.Z)
		w.facing, w.pitch = CFrame.Angles(0, yaw, 0), clampProne(pitch, prone)
		local gun = ready(grip, w)
		if prone > 0 then
			gun = gun:Lerp(readyProne(grip, w), prone)
		end
		from = gun * Vector3.new(barrel.X, barrel.Y, 0)
	end
	return pitch, yaw
end

function Pose.solve(joints: Joints, pose: Config.Pose, input: Hold): Result
	local weight, prone = input.hold, input.prone
	local steady = weight * (1 - input.lowered) * (1 - input.carried) * (1 - input.leap)
	local before = played(joints.root) -- the torso in the body's space
	local middle = before.Position

	-- How it's held: a mix of the stances.
	local grip = gripOf(pose.Hold)
	mix(grip, gripOf(pose.Aim), input.aim)
	if input.level > 0 then
		grip.turn = grip.turn:Lerp(CFrame.identity, input.level)
	end
	if input.load > 0 and prone < 1 then
		local loading = gripOf(pose.Up)
		if input.out ~= 0 then
			mix(loading, gripOf(pose.Out), input.out)
		end
		if input.front ~= 0 then
			mix(loading, gripOf(pose.Front), input.front)
		end
		loading.twist = grip.twist -- the upper body doesn't turn for it
		mix(grip, loading, input.load)
	end
	if prone > 0 then
		mix(grip, gripOf(pose.Crawl), prone)
	end

	local pitch = clampProne(input.pitch, prone)
	local facing = CFrame.Angles(0, input.yaw, 0)
	local where: Where = {
		lean = input.lean,
		sway = input.sway,
		facing = facing,
		pitch = pitch,
		kick = input.kick,
		tilt = input.tilt,
		roll = input.roll,
		stock = input.stock,
	}

	local turned = behind(grip, where)
	local held = ready(grip, where)
	if prone > 0 then
		local lying = facing * CFrame.Angles(pitch * PRONE_LEAN, 0, 0) * CFrame.Angles(0, -math.rad(grip.twist), 0)
		turned = turned:Lerp(lying * before.Rotation, prone)
		held = held:Lerp(readyProne(grip, where), prone)
	end
	local torso = CFrame.new(middle) * before.Rotation:Lerp(turned, steady)
	held += middle
	if input.lowered > 0 then
		local low = gripOf(pose.Sprint)
		held = held:Lerp(torso * CFrame.new(low.at) * low.turn, input.lowered)
		mix(grip, low, input.lowered)
	end
	local rightClip = played(joints.rightArm)
	if input.carried > 0 then
		local hand = rightClip * placeOnArm(1, CARRIED_ON)
		held = held:Lerp(CFrame.new(torso * hand) * CFrame.Angles(0, input.yaw, 0) * CARRIED, input.carried)
	end
	local gun = torso:ToObjectSpace(held)

	local onGun = input.left + Vector3.new(0, 0, grip.along * input.along)
	local leftGrip = (gun * onGun):Lerp(BELT, input.belt)
	-- The hands lie under the gun, however it's turned (but not with the muzzle straight up).
	local up = gun.YVector + torso:VectorToObjectSpace(Vector3.yAxis)
	local rightPlace, rightStretch = arm(1, gun.Position, grip.right, grip.rightRoll, up)
	-- Down at the belt the arm points almost straight against `up`, and the least lean would spin
	-- it around: its upper side looks inwards there, as it does without this standing still.
	local leftUp = up + Vector3.xAxis * (BELT_IN * input.belt)
	local leftPlace, leftStretch = arm(-1, leftGrip, grip.left, grip.leftRoll, leftUp)
	rightPlace = rightClip:Lerp(rightPlace, weight * (1 - input.carried))
	local leftClip = played(joints.leftArm)
	leftPlace = leftClip:Lerp(leftPlace, weight * (1 - math.max(input.leftFree, input.carried)))
	local leftEnd = gun:PointToObjectSpace(leftGrip)
	if input.leap > 0 then
		-- The gun never leaves the right hand, but turns in it.
		local inHand = rightPlace:PointToObjectSpace(gun.Position):Lerp(placeOnArm(1, Config.Leap.On), input.leap)
		rightPlace = around(joints.rightArm, rightPlace, rightClip, input.leap)
		leftPlace = around(joints.leftArm, leftPlace, leftClip, input.leap)
		-- Forward, but further to the right with a chest that's turned that way (a slide jump), or
		-- it would go through it.
		local chest = torso.LookVector
		local right = math.min(math.atan2(-chest.X, -chest.Z), 0)
		local way = torso.Rotation:Inverse() * CFrame.Angles(0, right, 0) * LEAP_TURN
		gun = gun.Rotation:Lerp(way, input.leap) + rightPlace * inHand
		leftEnd = gun:PointToObjectSpace(leftPlace * placeOnArm(-1, grip.left))
	end

	-- The head looks along the gun, from its own place on the neck, and leans to the stock.
	local look = facing
		* CFrame.Angles(pitch * HEAD_PITCH - HEAD_LOAD * input.load * (1 - prone), 0, 0)
		* CFrame.Angles(0, 0, -math.rad(grip.cheek))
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
		middle = middle,
		left = leftEnd,
		rightStretch = rightStretch,
		leftStretch = leftStretch,
	}
end

return Pose
