--!strict
-- The joints of an R6 body, for what turns them after the animations: the lean (Lean) and
-- the guns (Gun/View). Both work on the same frame here: the first to ask gets what the
-- clips did, the next what the one before made of it.
-- A joint no clip has touched since still has what we wrote; that never counts as a clip,
-- or it would add up from frame to frame.

local Loop = require(script.Parent.Gun.Loop)

export type Joint = { C0: CFrame, C1: CFrame, Transform: CFrame }
export type Name = "root" | "neck" | "rightArm" | "leftArm" | "rightLeg" | "leftLeg"
export type Body = {
	now: { [Name]: Joint }, -- Transform is this frame's
	joints: { [Name]: any },
	clip: { [Name]: CFrame }, -- what the clips last did
	wrote: { [Name]: CFrame },
	frame: number,
}

local BodyJoints = {}

local PLACES: { [Name]: { string } } = {
	root = { "HumanoidRootPart", "RootJoint" },
	neck = { "Torso", "Neck" },
	rightArm = { "Torso", "Right Shoulder" },
	leftArm = { "Torso", "Left Shoulder" },
	rightLeg = { "Torso", "Right Hip" },
	leftLeg = { "Torso", "Left Hip" },
}

local SAME = 1e-5 -- a joint may keep what it's given a little less exactly

local bodies: { [Model]: Body } = setmetatable({}, { __mode = "k" }) :: any

-- Nil while a part of it is still missing, or if it isn't R6.
function BodyJoints.of(char: Model): Body?
	local known = bodies[char]
	if known then
		return known
	end
	local joints: { [Name]: any }, now: { [Name]: Joint }, clip: { [Name]: CFrame } = {}, {}, {}
	for name, path in PLACES do
		local parent = char:FindFirstChild(path[1])
		local joint: any = parent and parent:FindFirstChild(path[2])
		-- A Motor6D, or an AnimationConstraint on newer avatars.
		if joint and joint:IsA("Motor6D") then
			now[name] = { C0 = joint.C0, C1 = joint.C1, Transform = joint.Transform }
		elseif joint and joint:IsA("AnimationConstraint") then
			local first, second = joint.Attachment0, joint.Attachment1
			now[name] = {
				C0 = if first then first.CFrame else CFrame.identity,
				C1 = if second then second.CFrame else CFrame.identity,
				Transform = joint.Transform,
			}
		else
			return nil
		end
		joints[name], clip[name] = joint, joint.Transform
	end
	local body = { now = now, joints = joints, clip = clip, wrote = {}, frame = -1 }
	bodies[char] = body
	return body
end

-- False once it came apart.
function BodyJoints.isWhole(body: Body): boolean
	return body.joints.root.Parent ~= nil and body.joints.neck.Parent ~= nil
end

-- The joints as they are in this frame so far.
function BodyJoints.read(body: Body): { [Name]: Joint }
	if body.frame ~= Loop.frame then
		body.frame = Loop.frame
		for name, joint in body.joints do
			local transform = joint.Transform
			local ours = body.wrote[name]
			if not (ours and transform:FuzzyEq(ours, SAME)) then
				body.clip[name] = transform
			end
			body.now[name].Transform = body.clip[name]
		end
	end
	return body.now
end

function BodyJoints.write(body: Body, name: Name, transform: CFrame)
	body.now[name].Transform = transform
	body.wrote[name] = transform
	body.joints[name].Transform = transform
end

return BodyJoints
