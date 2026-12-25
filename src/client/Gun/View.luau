--!strict
-- The gun in a Survivor's hands, on every screen: each frame, after the movement clips,
-- the body's joints are set so both hands hold it (Pose), and its magazine, bolt and
-- pump move (Moves). No animations are played, and the legs keep theirs.
-- For someone else it goes by what the server passes on: their GunPitch, GunYaw,
-- GunAiming, GunReloadAt and MoveState, and their shots (shot()). For ourselves client/Gun
-- fills in `View.mine`, so there's no delay.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GunConfig"))
local GunMath = require(Shared:WaitForChild("GunMath"))
local GunModel = require(Shared:WaitForChild("GunModel"))
local MoveRules = require(Shared:WaitForChild("MoveRules"))
local Effects = require(script.Parent.Effects)
local Moves = require(script.Parent.Moves)
local Pose = require(script.Parent.Pose)

export type Aim = {
	pitch: number, -- degrees, up is +
	yaw: number, -- degrees from where the body faces, left is +
	aiming: boolean,
	state: string, -- MoveState
	reloadAt: number?, -- server time it began
}

type Rig = {
	model: Model,
	root: BasePart,
	gun: Config.Gun,
	shape: Moves.Shape,
	muzzle: Vector3,
	eject: Vector3,
	holder: Motor6D, -- GunJoint
	mag: Motor6D?,
	bolt: Motor6D?,
	pump: Motor6D?,
	magParts: { BasePart },
	-- Eased from frame to frame.
	hold: number,
	aim: number,
	lowered: number,
	leftFree: number,
	pitch: number,
	yaw: number,
	kick: number,
	left: Vector3,
	belt: number,
	tilt: number,
	-- os.clock() times.
	shotAt: number,
	pumpAt: number,
	reload: number?, -- its GunReloadAt; nil = not reloading
	progress: number, -- how far the last frame was, for the sounds
}

local View = {
	mine = nil :: Aim?, -- while we have a gun out
}

local LOWERED = { Sprint = true, Vault = true, WallRun = true, WallJump = true, Blocked = true }
-- The movement clip needs the left hand itself (on the edge, or on the wall).
local LEFT_FREE = { Vault = true, WallRun = true, WallJump = true }
local BOLT_SECONDS = 0.09
local FAST, SLOW = 26, 14 -- how fast the eased things follow

local rigs: { [Model]: Rig } = setmetatable({}, { __mode = "k" }) :: any

-- What's fixed to this part and further down, with the part itself.
local function attached(model: Model, first: BasePart): { BasePart }
	local list = { first }
	local i = 1
	while list[i] do
		for _, joint in model:GetDescendants() do
			if (joint:IsA("Weld") or joint:IsA("Motor6D")) and joint.Part0 == list[i] and joint.Part1 then
				table.insert(list, joint.Part1)
			end
		end
		i += 1
	end
	return list
end

local function heightOf(part: BasePart, root: BasePart): number
	local place = root.CFrame:ToObjectSpace(part.CFrame)
	return math.abs(place.XVector.Y * part.Size.X)
		+ math.abs(place.YVector.Y * part.Size.Y)
		+ math.abs(place.ZVector.Y * part.Size.Z)
end

local function newRig(model: Model): Rig?
	local gun = GunMath.get(model:GetAttribute("Gun"))
	local root = model.PrimaryPart
	local holder = root and root:FindFirstChild("GunJoint")
	local pieces = (model:GetAttribute("Pieces") :: number?) or 0
	if not (gun and root and holder and holder:IsA("Motor6D")) or #model:GetDescendants() < pieces then
		return nil -- still arriving
	end
	local mag = GunModel.joint(model, "Mag")
	local bolt = GunModel.joint(model, "Bolt")
	local pump = GunModel.joint(model, "Pump")
	local magPart = if mag then mag.Part1 else nil
	local left = GunModel.point(model, "LeftGrip")
	Effects.sound(root, gun.Sounds.Equip, true)
	return {
		model = model,
		root = root,
		gun = gun,
		shape = {
			left = left,
			mag = if mag then mag.C0.Position else nil,
			magHeight = if magPart then heightOf(magPart, root) else 0,
			bolt = if bolt then bolt.C0.Position else nil,
			pump = pump ~= nil,
		},
		muzzle = GunModel.point(model, "Muzzle"),
		eject = GunModel.point(model, "Eject"),
		holder = holder,
		mag = mag,
		bolt = bolt,
		pump = pump,
		magParts = if magPart then attached(model, magPart) else {},
		hold = 0,
		aim = 0,
		lowered = 1, -- comes up from below
		leftFree = 0,
		pitch = 0,
		yaw = 0,
		kick = 0,
		left = left,
		belt = 0,
		tilt = 0,
		shotAt = -math.huge,
		pumpAt = -math.huge,
		reload = nil,
		progress = 0,
	}
end

-- A Motor6D, or an AnimationConstraint on newer avatars.
local function jointOf(parent: Instance?, name: string): any
	local joint = parent and parent:FindFirstChild(name)
	return if joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then joint else nil
end

local function read(joint: any): Pose.Joint
	if joint:IsA("Motor6D") then
		return { C0 = joint.C0, C1 = joint.C1, Transform = joint.Transform }
	end
	local first, second = joint.Attachment0, joint.Attachment1
	return {
		C0 = if first then first.CFrame else CFrame.identity,
		C1 = if second then second.CFrame else CFrame.identity,
		Transform = joint.Transform,
	}
end

local function readAim(player: Player, char: Model): Aim
	if player == Players.LocalPlayer and View.mine then
		return View.mine
	end
	return {
		pitch = (char:GetAttribute("GunPitch") :: number?) or 0,
		yaw = (char:GetAttribute("GunYaw") :: number?) or 0,
		aiming = char:GetAttribute("GunAiming") == true,
		state = (char:GetAttribute(MoveRules.ATTRIBUTE) :: string?) or "Blocked",
		reloadAt = char:GetAttribute("GunReloadAt") :: number?,
	}
end

local function approach(value: number, goal: number, step: number): number
	return if value < goal then math.min(value + step, goal) else math.max(value - step, goal)
end

-- Plays a sound of the reload once its moment has passed.
local function moment(rig: Rig, progress: number, at: number, id: string?)
	if rig.progress < at and progress >= at then
		Effects.sound(rig.root, id, true)
	end
end

-- What the hands and the moving parts do this frame.
local function handle(rig: Rig, aim: Aim): Moves.Step
	local gun, shape = rig.gun, rig.shape
	local now = os.clock()
	local sounds = gun.Sounds
	local moves: Moves.Step
	if aim.reloadAt ~= rig.reload then
		if rig.reload and not aim.reloadAt and gun.Mode == "Pump" and now - rig.shotAt > 0.3 and not LOWERED[aim.state] then
			rig.pumpAt = now -- the last shell is in
		end
		rig.reload = aim.reloadAt
		rig.progress = 0
	end
	local reloadAt = aim.reloadAt
	if not reloadAt then
		moves = Moves.rest(shape)
	else
		local elapsed = math.max(workspace:GetServerTimeNow() - reloadAt, 0)
		if gun.Reload == "Shell" then
			local shells = math.max(elapsed - Config.ShellStart, 0) / (gun.ShellSeconds or 1)
			moves = Moves.shell(shape, shells % 1, elapsed / Config.ShellStart)
			moment(rig, shells, math.floor(shells) + 0.6, sounds.Shell)
			rig.progress = shells
		else
			local t = math.min(elapsed / gun.ReloadSeconds, 1)
			moves = Moves.reload(shape, gun, t)
			moment(rig, t, 0.18, sounds.MagOut)
			moment(rig, t, 0.68, sounds.MagIn)
			moment(rig, t, 0.84, sounds.Bolt)
			rig.progress = t
		end
	end

	local since = now - rig.shotAt
	if gun.Mode ~= "Pump" and since < BOLT_SECONDS then
		moves.bolt = math.max(moves.bolt, math.sin(since / BOLT_SECONDS * math.pi))
	end
	if rig.pumpAt > 0 and now >= rig.pumpAt then
		local t = (now - rig.pumpAt) / Config.PumpSeconds
		if t < 1 then
			Moves.pump(moves, shape, gun, t)
		else
			rig.pumpAt = -math.huge
		end
	end
	return moves
end

local function update(player: Player, char: Model, dt: number)
	local held = char:FindFirstChild("HeldGun") -- server/Round/Guns
	local rig: Rig? = rigs[char]
	if held and held:IsA("Model") and (not rig or rig.model ~= held) then
		local new = newRig(held)
		if new and rig then
			new.hold = rig.hold -- from one gun to the other
		end
		rig = new
		rigs[char] = new :: any
	end
	if not rig then
		return
	end
	local out = held == rig.model
	local torso = char:FindFirstChild("Torso")
	local joints: { [string]: any } = {
		root = jointOf(char:FindFirstChild("HumanoidRootPart"), "RootJoint"),
		neck = jointOf(torso, "Neck"),
		rightArm = jointOf(torso, "Right Shoulder"),
		leftArm = jointOf(torso, "Left Shoulder"),
		rightLeg = jointOf(torso, "Right Hip"),
		leftLeg = jointOf(torso, "Left Hip"),
	}
	local now: { [string]: Pose.Joint } = {}
	for _, name in { "root", "neck", "rightArm", "leftArm", "rightLeg", "leftLeg" } do
		local joint = joints[name]
		if not joint then
			return -- came apart
		end
		now[name] = read(joint)
	end

	local aim = readAim(player, char)
	local fast, slow = 1 - math.exp(-FAST * dt), 1 - math.exp(-SLOW * dt)
	local mine = player == Players.LocalPlayer
	local raise = dt / Config.RaiseSeconds
	rig.hold = approach(rig.hold, if out then 1 else 0, raise)
	if rig.hold == 0 and not out then
		rigs[char] = nil
		return
	end
	rig.lowered = approach(rig.lowered, if LOWERED[aim.state] then 1 else 0, raise)
	rig.leftFree = approach(rig.leftFree, if LEFT_FREE[aim.state] then 1 else 0, raise)
	rig.aim = approach(rig.aim, if aim.aiming then 1 else 0, dt / Config.AimSeconds)
	-- The others' come a few times a second.
	local follow = if mine then 1 else slow
	rig.pitch += (math.clamp(aim.pitch, -Config.MaxPitch, Config.MaxPitch) - rig.pitch) * follow
	rig.yaw += (math.clamp(aim.yaw, -Config.MaxYaw, Config.MaxYaw) - rig.yaw) * follow
	rig.kick *= math.exp(-SLOW * dt)

	local moves = handle(rig, aim)
	rig.left = rig.left:Lerp(moves.left, fast)
	rig.belt += (moves.belt - rig.belt) * fast
	rig.tilt += (moves.tilt - rig.tilt) * fast

	local result = Pose.solve(now :: any, rig.gun.Pose, {
		pitch = math.rad(rig.pitch),
		yaw = math.rad(rig.yaw),
		hold = rig.hold,
		aim = rig.aim * rig.aim * (3 - 2 * rig.aim),
		lowered = rig.lowered * rig.lowered * (3 - 2 * rig.lowered),
		leftFree = rig.leftFree,
		twist = 1,
		kick = rig.kick,
		tilt = rig.tilt,
		left = rig.left,
		belt = rig.belt,
	})
	for name, joint in joints do
		joint.Transform = (result :: any)[name]
	end
	if not out then
		return -- only the arms still go back
	end
	rig.holder.Transform = rig.holder.C0:Inverse() * result.gun * rig.holder.C1
	if rig.mag then
		rig.mag.Transform = CFrame.new(moves.mag)
		for _, part in rig.magParts do
			part.LocalTransparencyModifier = if moves.magHidden then 1 else 0
		end
	end
	if rig.bolt then
		rig.bolt.Transform = CFrame.new(0, 0, moves.bolt * rig.gun.Pose.Bolt)
	end
	if rig.pump then
		rig.pump.Transform = CFrame.new(0, 0, moves.pump * (rig.gun.Pose.Pump or 0))
	end
end

-- The gun jumps, its bolt moves, and it flashes, throws out the casing and bangs.
function View.shot(char: Model)
	local rig = rigs[char]
	if not rig or not rig.root:IsDescendantOf(workspace) then
		return
	end
	local gun = rig.gun
	rig.shotAt = os.clock()
	rig.kick = math.min(rig.kick + gun.Recoil.Kick * 2, 0.9)
	Effects.sound(rig.root, gun.Sounds.Fire, false)
	Effects.flash(rig.root, rig.muzzle, gun)
	local function eject()
		if rig.root:IsDescendantOf(workspace) then
			Effects.casing(rig.root.CFrame * CFrame.new(rig.eject), gun)
		end
	end
	if gun.Mode == "Pump" then
		rig.pumpAt = rig.shotAt + Config.PumpDelay
		task.delay(Config.PumpDelay, Effects.sound, rig.root, gun.Sounds.Pump, true)
		task.delay(Config.PumpDelay + Config.PumpSeconds * 0.45, eject)
	else
		eject()
	end
end

-- Where the muzzle of this body's gun is now; nil without one.
function View.muzzle(char: Model): Vector3?
	local rig = rigs[char]
	return if rig and rig.root:IsDescendantOf(workspace) then rig.root.CFrame:PointToWorldSpace(rig.muzzle) else nil
end

-- The trigger on an empty gun.
function View.click(char: Model)
	local rig = rigs[char]
	if rig then
		Effects.sound(rig.root, rig.gun.Sounds.Empty, true)
	end
end

function View.step(dt: number)
	for _, player in Players:GetPlayers() do
		local char = player.Character
		if char and MoveRules.isSurvivorBody(char) then
			update(player, char, dt)
		end
	end
end

function View.init()
	RunService.PreSimulation:Connect(View.step) -- after the animations have been applied
end

return View
