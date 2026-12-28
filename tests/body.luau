--!nocheck
-- An R6 body for the tests: its joints, a few moments of the movement clips, and the real
-- Pose put on it, so that what's checked is where the parts end up.
local roblox = require("@lune/roblox")
local GUNS = require("./guns")
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3

local CLIPS = require("./clips")

local Body = {}

-- C0 and C1 of the R6 joints.
Body.REST = {
	root = { CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0), CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0) },
	neck = { CFrame.new(0, 1, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0), CFrame.new(0, -0.5, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0) },
	rightArm = { CFrame.new(1, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), CFrame.new(-0.5, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0) },
	leftArm = { CFrame.new(-1, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), CFrame.new(0.5, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0) },
	rightLeg = { CFrame.new(1, -1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0), CFrame.new(0.5, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0) },
	leftLeg = { CFrame.new(-1, -1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0), CFrame.new(-0.5, 1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0) },
}

-- One moment each of the survivor's clips: place, axis, radians.
Body.CLIPS = {
	Stand = {},
	Walk = { rightArm = { 0.227, -0.276, 0.009, -0.198, 0.584, 0.787, 0.5949 }, leftArm = { 0.248, -0.237, -0.077, -0.274, 0.665, 0.695, 0.5285 }, root = { -0.024, -0.095, -0.255, 0.682, 0.015, 0.732, 0.2054 }, neck = { 0, 0, 0.017, 0.160, -0.110, -0.981, 0.1427 }, rightLeg = { -0.150, -0.213, 0.026, 0.073, -0.291, -0.954, 0.6593 }, leftLeg = { -0.431, 0.136, -0.033, 0.056, -0.136, -0.989, 0.5665 } },
	Crouch = { rightArm = { 0.238, -0.244, 0.063, -0.050, 0.488, 0.871, 0.6666 }, leftArm = { -0.069, -0.164, 0.015, -0.484, -0.147, -0.863, 0.5687 }, root = { 0.186, 0.122, -0.741, 0.926, 0.227, -0.302, 0.4156 }, neck = { 0, 0, 0, -0.818, -0.143, 0.558, 0.2665 }, rightLeg = { 1.070, 0.158, 0.040, -0.169, 0.071, -0.983, 0.6554 }, leftLeg = { -0.490, 1.021, -0.024, -0.294, 0.299, -0.908, 0.6927 } },
	CrouchWalk = { rightArm = { -0.204, -0.070, -0.162, -0.449, -0.894, -0.008, 0.7004 }, leftArm = { -0.235, -0.252, -0.123, -0.280, -0.438, -0.854, 1.7790 }, root = { -0.085, -0.303, -1.121, 0.886, -0.172, -0.430, 0.7958 }, neck = { 0, 0, 0, -0.683, 0.408, 0.605, 0.5148 }, rightLeg = { 0.242, 1.168, 0.019, 0.039, 0.213, 0.976, 1.1303 }, leftLeg = { -0.145, 0.124, 0.133, 0.443, 0.693, 0.569, 0.5322 } },
}

-- Not a real moment of the sprint clip: the walk's, swinging further.
Body.CLIPS.Sprint = {}
for name, k in Body.CLIPS.Walk do
	Body.CLIPS.Sprint[name] = { k[1], k[2], k[3], k[4], k[5], k[6], k[7] * 1.5 }
end

function Body.joints(clip)
	local joints = {}
	for name, pair in Body.REST do
		local k = clip and clip[name]
		joints[name] = {
			C0 = pair[1],
			C1 = pair[2],
			Transform = if k then CFrame.fromAxisAngle(Vector3.new(k[4], k[5], k[6]), k[7]) + Vector3.new(k[1], k[2], k[3]) else CFrame.identity,
		}
	end
	return joints
end

local function transformOf(k)
	return CFrame.fromAxisAngle(Vector3.new(k[4], k[5], k[6]), k[7]) + Vector3.new(k[1], k[2], k[3])
end

-- The joints' Transforms in one of tests/clips, this many seconds into it; Sprint and Fall go
-- round and round, the others stop at their end.
function Body.moment(clip, time)
	local list = CLIPS[clip]
	local seconds = list[#list].at
	time = if clip == "Sprint" or clip == "Fall" then time % seconds else math.min(time, seconds)
	local i = 1
	while i < #list - 1 and list[i + 1].at <= time do
		i += 1
	end
	local a, b = list[i], list[i + 1]
	local share = math.clamp((time - a.at) / (b.at - a.at), 0, 1)
	local all = {}
	for name in Body.REST do
		all[name] = transformOf(a[name]):Lerp(transformOf(b[name]), share)
	end
	return all, seconds
end

function Body.shape(gun)
	local known = GUNS[gun.Id]
	local scale = gun.Scale
	return {
		left = known.left * scale,
		mag = known.mag and known.mag * scale,
		magHeight = (known.magHeight or 0) * scale,
		bolt = known.bolt and known.bolt * scale,
		boltTravel = gun.Pose.Bolt * scale,
		pump = known.pump == true,
		pumpTravel = (gun.Pose.Pump or 0) * scale,
		scale = scale,
	}
end

function Body.muzzle(gun)
	return GUNS[gun.Id].muzzle * gun.Scale
end

function Body.stock(gun)
	return if gun.Pose.Stock then gun.Pose.Stock * gun.Scale else nil
end

-- What goes into Pose.solve; `own` = whatever is different from standing there.
function Body.hold(gun, moves, own)
	local input = {
		lean = CFrame.identity, pitch = 0, yaw = 0, hold = 1, aim = 0, lowered = 0, prone = 0, carried = 0, leap = 0, leftFree = 0,
		kick = 0, tilt = 0, roll = 0, stock = Body.stock(gun), level = 0, sway = CFrame.identity,
		load = moves.load, out = moves.out, front = moves.front,
		left = moves.left, along = moves.along, belt = moves.belt,
	}
	for key, value in own or {} do
		input[key] = value
	end
	return input
end

-- Where everything is with these Transforms, in the body's space.
function Body.parts(result)
	local function place(name, from)
		return from * Body.REST[name][1] * result[name] * Body.REST[name][2]:Inverse()
	end
	local torso = place("root", CFrame.identity)
	return {
		torso = torso,
		head = place("neck", torso),
		rightArm = place("rightArm", torso),
		leftArm = place("leftArm", torso),
		rightLeg = place("rightLeg", torso),
		leftLeg = place("leftLeg", torso),
		gun = torso * result.gun,
	}
end

return Body
