--!strict
-- The gun in a Survivor's hands, on every screen. Each client builds the model of the gun
-- that's out by itself (from GunPack) and hangs it on the body; nothing of it exists on
-- the server, and only the gun that's held exists at all. Each frame, after the movement
-- clips, the body's joints are set so both hands hold it (Pose), and its magazine, bolt
-- and pump move (Moves). No animations are played, and the legs keep theirs.
--   hold()    a body gets a gun, or none. How it's aimed comes from a function: for the
--             other players what the server passes on (HeldGun, GunLook, GunAiming,
--             GunReloadAt, GunLeap, MoveState), for ourselves client/Gun, for the test panel's
--             dummies the panel.
--   shot()    everything that happens when it fires
--   still()   one moment of a shot, for the test panel's pictures
-- Runs in client/Gun/Loop, and only while someone has a gun out.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GunConfig"))
local GunMath = require(Shared:WaitForChild("GunMath"))
local GunModel = require(Shared:WaitForChild("GunModel"))
local MoveRules = require(Shared:WaitForChild("MoveRules"))
local Quality = require(Shared:WaitForChild("GunQuality"))
local BodyJoints = require(script.Parent.Parent.BodyJoints)
local Lean = require(script.Parent.Parent.Lean)
local Effects = require(script.Parent.Effects)
local Loop = require(script.Parent.Loop)
local Moves = require(script.Parent.Moves)
local Pose = require(script.Parent.Pose)

export type Aim = {
	pitch: number, -- degrees, up is +
	yaw: number, -- degrees from where the body faces, left is +
	goal: Vector3?, -- instead of those two: the barrel points exactly at this place
	aiming: boolean,
	state: string, -- MoveState
	still: boolean, -- in a crawl: not going anywhere
	leap: boolean, -- in the air after a jump out of a sprint, and not firing or aiming
	reload: number?, -- seconds into it; nil = not reloading
	reloadKey: any, -- another one for every reload
	shot: number?, -- held this many seconds after a shot (the test panel)
	frozen: boolean?, -- the same for the movement clip: it stays as it is
}
type Jolt = { kick: number, tilt: number, roll: number } -- studs back, degrees up and over
export type Options = {
	own: boolean?, -- our own: follows the aim at once, and its sounds are everywhere
	speed: (() -> number)?, -- of everything it does; nil = 1
	hidden: { [string]: boolean }?, -- "Flash", "Casings" or "Sounds" = true: without them
}

type Rig = {
	char: Model,
	gun: Config.Gun,
	read: (aim: Aim) -> (),
	options: Options,
	aim: Aim,
	body: BodyJoints.Body,
	joints: any, -- as they were when they were frozen
	-- The gun. `out` = it's in the hands; otherwise only the arms go back.
	out: boolean,
	model: Model,
	root: BasePart,
	barrel: Effects.Barrel?,
	shape: Moves.Shape,
	muzzle: Vector3,
	eject: Vector3,
	holder: Motor6D,
	mag: Motor6D?,
	bolt: Motor6D?,
	pump: Motor6D?,
	magParts: { BasePart },
	magHidden: boolean,
	-- For aiming: the middle of the chest in the body's space, as it was last, and the end
	-- of the stock from Root.
	middle: Vector3,
	stock: Vector3?,
	-- Eased from frame to frame.
	hold: number,
	aimed: number,
	lowered: number,
	soft: boolean, -- up for a reload in a sprint, or down after it: slower
	prone: number,
	carried: number,
	leap: number,
	leftFree: number,
	pitch: number,
	yaw: number,
	level: number, -- the barrel is brought up to where the shots go
	moving: number, -- how much a heavy gun sways: 0 standing, 1 walking...
	swung: number, -- ...and how far it is in its swaying, seconds
	-- What the hands did last, and what they did when a reload began or ended: from there it
	-- goes over to the new one, `mixed` from 0 to 1.
	moves: Moves.Step,
	before: Moves.Step,
	mixed: number,
	-- What the last shot does to it right now...
	jolt: Jolt,
	-- ...at most, and what the one before had left.
	joltMost: Jolt,
	joltBefore: Jolt,
	-- Its own clock, which slow motion slows down.
	time: number,
	shotAt: number,
	burst: number, -- shots without a break
	pumpAt: number,
	pumped: number, -- how much of the pump has had its sound and casing
	reload: any, -- the reloadKey of the last frame
	progress: number, -- how far it was then, for the sounds
}

local View = {}

local LOWERED = { Sprint = true, Vault = true, WallRun = true, WallJump = true, Blocked = true }
-- The movement clip needs the left hand itself (on the edge, or on the wall).
local LEFT_FREE = { Vault = true, WallRun = true, WallJump = true }
local BOLT_SECONDS = 0.09
local FOLLOW = 14 -- how fast the others' aim is followed
local PRONE_SECONDS = 0.3 -- into lying down and out of it
local MOVING = 0.5 -- studs/second; slower counts as lying still
-- A shot from the hip brings the barrel level at once, and it stays there for a moment.
local LEVEL_FOR = 0.35
local LEVEL_UP, LEVEL_DOWN = 0.05, 0.25 -- seconds
-- How a heavy gun sways (Gun.Sway): standing it's this share of what it is while walking.
local SWAY_STILL = 0.35
local SWAY_SECONDS = 0.4 -- from one to the other
local SWAY_SPEED = Vector3.new(1.7, 1.1, 2.3) -- radians/second: up and down, sideways, over
local NO_JOLT: Jolt = { kick = 0, tilt = 0, roll = 0 }

local NAMES: { BodyJoints.Name } = { "root", "neck", "rightArm", "leftArm", "rightLeg", "leftLeg" }

local rigs: { [Model]: Rig } = {}

-- What's fixed to this part and further down, with the part itself.
local function attached(model: Model, first: BasePart): { BasePart }
	local list = { first }
	local i = 1
	local all = model:GetDescendants()
	while list[i] do
		for _, joint in all do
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

local function approach(value: number, goal: number, step: number): number
	return if value < goal then math.min(value + step, goal) else math.max(value - step, goal)
end

local function smooth(t: number): number
	return t * t * (3 - 2 * t)
end

local function hides(rig: Rig, what: string): boolean
	local hidden = rig.options.hidden
	return hidden ~= nil and hidden[what] == true
end

-- The upper body under a heavy gun.
local function swayOf(rig: Rig, dt: number): CFrame
	local most = rig.gun.Sway
	if not most then
		return CFrame.identity
	end
	local base = rig.body.joints.root.Parent :: BasePart
	local walks = (base.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude > MOVING
	rig.moving = approach(rig.moving, if walks then 1 else 0, dt / SWAY_SECONDS)
	rig.swung += dt * (1 + rig.moving)
	local size = math.rad(most) * (SWAY_STILL + (1 - SWAY_STILL) * rig.moving)
	local t = SWAY_SPEED * rig.swung
	return CFrame.Angles(math.sin(t.X) * size, math.sin(t.Y) * size, math.sin(t.Z) * size * 0.6)
end

-- For the sounds: nil = our own, not in the world.
local function placeOf(rig: Rig): Vector3?
	return if rig.options.own then nil else rig.root.Position
end

local function sound(rig: Rig, id: string?)
	if not hides(rig, "Sounds") then
		Effects.sound(id, placeOf(rig))
	end
end

local function newRig(char: Model, gun: Config.Gun, read: (aim: Aim) -> (), options: Options, last: Rig?): Rig?
	local torso = char:FindFirstChild("Torso")
	local body = BodyJoints.of(char)
	if not (body and torso and torso:IsA("BasePart")) then
		return nil
	end
	local model = GunModel.make(gun)
	local root = model.PrimaryPart
	if not root then
		return nil
	end
	model.Name = "HeldGun"
	local holder = Instance.new("Motor6D")
	holder.Name = "GunJoint"
	holder.Part0 = torso
	holder.Part1 = root
	holder.Transform = CFrame.new(gun.Pose.Hold.At)
	holder.Parent = root
	model:PivotTo(torso.CFrame * holder.Transform)

	local mag = GunModel.joint(model, "Mag")
	local bolt = GunModel.joint(model, "Bolt")
	local pump = GunModel.joint(model, "Pump")
	local magPart = if mag then mag.Part1 else nil
	local left = GunModel.point(model, "LeftGrip")
	local muzzle = root:FindFirstChild("Muzzle")
	local shape: Moves.Shape = {
		left = left,
		mag = if mag then mag.C0.Position else nil,
		magHeight = if magPart then heightOf(magPart, root) else 0,
		bolt = if bolt then bolt.C0.Position else nil,
		boltTravel = gun.Pose.Bolt * gun.Scale,
		pump = pump ~= nil,
		pumpTravel = (gun.Pose.Pump or 0) * gun.Scale,
		scale = gun.Scale,
	}
	return {
		char = char,
		gun = gun,
		read = read,
		options = options,
		aim = {
			pitch = 0,
			yaw = 0,
			goal = nil,
			aiming = false,
			state = "Walk",
			still = true,
			leap = false,
			reload = nil,
			reloadKey = nil,
			shot = nil,
			frozen = nil,
		},
		body = body,
		joints = nil,
		out = true,
		model = model,
		root = root,
		barrel = if muzzle then Effects.barrel(muzzle) else nil,
		shape = shape,
		muzzle = GunModel.point(model, "Muzzle"),
		eject = GunModel.point(model, "Eject"),
		holder = holder,
		mag = mag,
		bolt = bolt,
		pump = pump,
		magParts = if magPart then attached(model, magPart) else {},
		magHidden = false,
		middle = Vector3.zero,
		stock = if gun.Pose.Stock then gun.Pose.Stock * gun.Scale else nil,
		hold = if last then last.hold else 0, -- from one gun to the other
		aimed = 0,
		lowered = 1, -- comes up from below
		soft = false,
		prone = if last then last.prone else 0,
		carried = 0,
		leap = 0,
		leftFree = 0,
		pitch = 0,
		yaw = 0,
		level = 0,
		moving = 0,
		swung = 0,
		moves = Moves.rest(shape),
		before = Moves.rest(shape),
		mixed = 1,
		jolt = NO_JOLT,
		joltMost = NO_JOLT,
		joltBefore = NO_JOLT,
		time = 0,
		shotAt = -math.huge,
		burst = 0,
		pumpAt = -math.huge,
		pumped = 1,
		reload = nil,
		progress = 0,
	}
end

local function forget(char: Model)
	local rig = rigs[char]
	if rig then
		rigs[char] = nil
		rig.model:Destroy()
	end
	if next(rigs) == nil then
		Loop.remove("Pose", "View")
		Effects.clear()
	end
end

-- Lets go of this body's gun at once, without putting it away first.
View.drop = forget

-- Plays a sound of the reload once its moment has passed.
local function moment(rig: Rig, progress: number, at: number, id: string?)
	if rig.progress < at and progress >= at then
		sound(rig, id)
	end
end

local function casing(rig: Rig)
	if not hides(rig, "Casings") and Effects.detail(rig.root.Position) == 2 then
		Effects.casing(rig.root.CFrame * CFrame.new(rig.eject), rig.gun, rig.char)
	end
end

-- Works the pump or the bolt once, after `delay` seconds.
local function work(rig: Rig, delay: number)
	rig.pumpAt, rig.pumped = rig.time + delay, 0
end

-- What the hands and the moving parts do this frame.
local function handle(rig: Rig, aim: Aim, dt: number): Moves.Step
	local gun, shape, now = rig.gun, rig.shape, rig.time
	local sounds = gun.Sounds
	local moves: Moves.Step
	local elapsed = aim.reload
	local key = if elapsed then aim.reloadKey else nil
	if key ~= rig.reload then
		if rig.reload ~= nil and key == nil and gun.Mode == "Pump" and now - rig.shotAt > 0.3 and (aim.state == "Sprint" or not LOWERED[aim.state]) then
			work(rig, 0) -- the last shell is in
		end
		rig.reload = key
		rig.progress = 0
		rig.before, rig.mixed = rig.moves, 0
	end
	local R = Config.Reload
	if not elapsed then
		moves = Moves.rest(shape)
	else
		if gun.Reload == "Shell" then
			local shells = math.max(elapsed - Config.ShellStart, 0) / (gun.ShellSeconds or 1)
			moves = Moves.shell(shape, shells % 1, elapsed / Config.ShellStart)
			moment(rig, shells, math.floor(shells) + R.Shell.Sound, sounds.Shell)
			rig.progress = shells
		else
			local t = math.clamp(elapsed / gun.ReloadSeconds, 0, 1)
			moves = Moves.reload(shape, gun, t)
			moment(rig, t, R.Sounds.Click, sounds.Release)
			moment(rig, t, R.Sounds.MagOut, sounds.MagOut)
			moment(rig, t, R.Sounds.MagIn, sounds.MagIn)
			moment(rig, t, R.Sounds.Bolt, sounds.Bolt)
			moment(rig, t, R.Sounds.BoltHome, sounds.BoltHome)
			rig.progress = t
		end
	end
	rig.mixed = approach(rig.mixed, 1, dt / R.MixSeconds)
	if rig.mixed < 1 then
		moves = Moves.blend(rig.before, moves, rig.mixed)
	end
	rig.moves = table.clone(moves) -- (the bolt and the pump come on top)

	local since = aim.shot or now - rig.shotAt
	-- (and home again before the next one)
	local working = math.min(BOLT_SECONDS, GunMath.interval(gun) * 0.9)
	if gun.Mode ~= "Pump" and since < working then
		moves.bolt = math.max(moves.bolt, math.sin(since / working * math.pi))
	end
	if now >= rig.pumpAt and rig.pumped < 1 then
		local t = (now - rig.pumpAt) / Config.PumpSeconds
		if rig.pumped == 0 then
			sound(rig, sounds.Pump or sounds.Bolt)
			rig.pumped = 0.01
		end
		if t >= 0.45 and rig.pumped < 0.45 then
			rig.pumped = 0.45
			sound(rig, sounds.PumpHome or sounds.BoltHome)
			if gun.Mode == "Pump" and rig.burst > 0 then
				casing(rig)
			end
		end
		if t >= 1 then
			rig.pumped = 1
		elseif gun.Mode == "Pump" then
			Moves.pump(moves, shape, t)
		else
			moves.bolt = math.max(moves.bolt, math.sin(t * math.pi))
		end
	end
	if rig.burst > 0 and since > Config.Effects.Smoke.Delay and rig.pumped >= 0.45 then
		if rig.burst >= gun.Fx.SmokeAfter and rig.barrel and Effects.detail(rig.root.Position) == 2 then
			Effects.smoke(rig.barrel)
		end
		rig.burst = 0
	end
	return moves
end

-- How far the last shot has thrown the gun, `since` seconds after it. It goes on from
-- where the one before had got to.
local function settle(rig: Rig, since: number)
	local share = GunMath.kick(since, rig.gun.Recoil.Slower)
	local before = math.clamp(1 - since / Config.Kick.Peak, 0, 1)
	if share == 0 and before == 0 then
		rig.jolt = NO_JOLT
		return
	end
	local most, was = rig.joltMost, rig.joltBefore
	rig.jolt = {
		kick = most.kick * share + was.kick * before,
		tilt = most.tilt * share + was.tilt * before,
		roll = most.roll * share + was.roll * before,
	}
end

local function throw(rig: Rig)
	local K, size = Config.Kick, rig.gun.Recoil.Punch
	rig.joltBefore = rig.jolt
	rig.joltMost = {
		kick = K.Back * size,
		tilt = (K.UpLeast + math.random() * (K.Up - K.UpLeast)) * size,
		roll = (math.random() * 2 - 1) * K.Roll * size,
	}
end

local function update(rig: Rig, dt: number)
	local body = rig.body
	if not rig.char:IsDescendantOf(workspace) or not BodyJoints.isWhole(body) then
		forget(rig.char) -- came apart, or went away
		return
	end
	if rig.options.speed then
		dt *= rig.options.speed()
	end
	rig.time += dt
	local heavy = rig.gun.Raise or 1
	local raise = dt / (Config.RaiseSeconds * heavy)
	rig.hold = approach(rig.hold, if rig.out then 1 else 0, raise)
	if rig.hold == 0 and not rig.out then
		forget(rig.char)
		return
	end

	local aim = rig.aim
	if rig.out then
		rig.read(aim)
	else
		aim.reload = nil
	end
	local moves = handle(rig, aim, dt)
	local sinceShot = aim.shot or rig.time - rig.shotAt
	settle(rig, sinceShot)
	if not Quality.On.Poses or (not rig.options.own and Effects.detail(rig.root.Position) == 0) then
		return
	end

	local lying = aim.state == "Crawl"
	-- A reload brings it up in a sprint too, as softly as the hands go over to it and back.
	-- (It goes down again once the left hand is halfway back.)
	local loading = aim.state == "Sprint" and (aim.reload ~= nil or (rig.soft and rig.mixed < 0.5))
	local low = if LOWERED[aim.state] and not loading then 1 else 0
	if loading then
		rig.soft = true
	elseif rig.lowered == low then
		rig.soft = false
	end
	rig.lowered = approach(rig.lowered, low, if rig.soft then dt / Config.Reload.MixSeconds else raise)
	rig.prone = approach(rig.prone, if lying then 1 else 0, dt / PRONE_SECONDS)
	-- Getting up it comes back as slowly as the body, or it would whip around.
	rig.carried = approach(rig.carried, if lying and not aim.still then 1 else 0, if lying then raise else dt / PRONE_SECONDS)
	-- A reload in the air keeps the gun in both hands, and one that's over lets go of it softly.
	local leaps = aim.leap and aim.reload == nil and (rig.mixed >= 0.5 or rig.leap > 0)
	local leapSeconds = if aim.reload or rig.mixed < 1
		then Config.Reload.MixSeconds
		elseif leaps then Config.Leap.In
		elseif aim.leap then Config.RaiseSeconds * heavy -- a shot, or aiming
		else Config.Leap.Out
	rig.leap = approach(rig.leap, if leaps then 1 else 0, dt / leapSeconds)
	rig.leftFree = approach(rig.leftFree, if LEFT_FREE[aim.state] then 1 else 0, raise)
	rig.aimed = approach(rig.aimed, if aim.aiming then 1 else 0, dt / (Config.AimSeconds * heavy))
	local leveled = sinceShot < LEVEL_FOR
	rig.level = approach(rig.level, if leveled then 1 else 0, dt / (if leveled then LEVEL_UP else LEVEL_DOWN))
	local lean = Lean.tiltOf(rig.char)
	local wantedPitch, wantedYaw = aim.pitch, aim.yaw
	if aim.goal then
		local base = rig.body.joints.root.Parent :: BasePart
		local place = base.CFrame:PointToObjectSpace(aim.goal) - rig.middle
		local pitch, yaw = Pose.aimAt(rig.gun.Pose, place, rig.muzzle, lean, rig.stock, smooth(rig.aimed), smooth(rig.prone))
		wantedPitch, wantedYaw = math.deg(pitch), math.deg(yaw)
	end
	-- The others' come a few times a second.
	local follow = if rig.options.own then 1 else 1 - math.exp(-FOLLOW * dt)
	rig.pitch += (math.clamp(wantedPitch, -Config.MaxPitch, Config.MaxPitch) - rig.pitch) * follow
	rig.yaw += (math.clamp(wantedYaw, -Config.MaxYaw, Config.MaxYaw) - rig.yaw) * follow

	-- The clips, with the lean on top.
	local joints = BodyJoints.read(body) :: any
	if not aim.frozen then
		rig.joints = nil
	else
		if not rig.joints then
			rig.joints = {}
			for name, joint in joints do
				rig.joints[name] = table.clone(joint)
			end
		end
		joints = rig.joints
	end
	local result = Pose.solve(joints, rig.gun.Pose, {
		lean = lean,
		pitch = math.rad(rig.pitch),
		yaw = math.rad(rig.yaw),
		hold = rig.hold,
		aim = smooth(rig.aimed),
		lowered = smooth(rig.lowered),
		prone = smooth(rig.prone),
		carried = smooth(rig.carried),
		leap = smooth(rig.leap),
		leftFree = rig.leftFree,
		kick = rig.jolt.kick,
		tilt = math.rad(rig.jolt.tilt),
		roll = math.rad(rig.jolt.roll),
		stock = rig.stock,
		level = smooth(rig.level),
		sway = swayOf(rig, dt),
		load = moves.load,
		out = moves.out,
		front = moves.front,
		left = moves.left,
		along = moves.along,
		belt = moves.belt,
	})
	rig.middle = result.middle
	for _, name in NAMES do
		BodyJoints.write(body, name, (result :: any)[name])
	end
	if not rig.out then
		return -- only the arms still go back
	end
	rig.holder.Transform = result.gun
	if rig.mag then
		-- In the hand it goes where the hand is.
		rig.mag.Transform = if moves.mag == "Hand" then CFrame.new(result.left - moves.magHold) else CFrame.identity
		local gone = moves.mag == "Gone"
		if gone ~= rig.magHidden then
			rig.magHidden = gone
			for _, part in rig.magParts do
				part.LocalTransparencyModifier = if gone then 1 else 0
			end
		end
	end
	if rig.bolt then
		rig.bolt.Transform = CFrame.new(0, 0, moves.bolt * rig.shape.boltTravel)
	end
	if rig.pump then
		rig.pump.Transform = CFrame.new(0, 0, moves.pump * rig.shape.pumpTravel)
	end
end

function View.step(dt: number)
	for _, rig in rigs do
		update(rig, dt)
	end
end

-- Puts a gun in the hands of this body, or takes it away (nil). `read` fills in how it's
-- held right now, once per frame. False if the body can't hold one (yet).
function View.hold(char: Model, gun: Config.Gun?, read: ((aim: Aim) -> ())?, options: Options?): boolean
	local last = rigs[char]
	if not (gun and read) then
		if last and last.out then
			last.out = false
			last.model:Destroy()
		end
		return true
	end
	local rig = newRig(char, gun, read, options or {}, last)
	if not rig then
		return false
	end
	if last then
		last.model:Destroy()
	end
	rigs[char] = rig
	rig.model.Parent = char
	sound(rig, gun.Sounds.Equip)
	Loop.add("Pose", "View", View.step)
	return true
end

-- The gun jumps, its bolt moves, and it flashes, throws out the casing and bangs.
function View.shot(char: Model)
	local rig = rigs[char]
	if not (rig and rig.out) then
		return
	end
	local gun = rig.gun
	local detail = if rig.options.own then 2 else Effects.detail(rig.root.Position)
	if detail == 0 then
		return
	end
	if not hides(rig, "Sounds") then
		Effects.shotSound(gun, placeOf(rig))
	end
	if rig.barrel and not hides(rig, "Flash") then
		Effects.flash(rig.barrel, gun.Fx.Flash, detail)
	end
	rig.shotAt = rig.time
	rig.burst += 1
	throw(rig)
	if gun.Mode == "Pump" then
		work(rig, Config.PumpDelay)
	else
		casing(rig)
	end
end

-- Shows the flash, the light, the streak and the hit as they are `age` seconds after a
-- shot straight ahead, and leaves them there until it's called without one.
function View.still(char: Model, age: number?, distance: number?)
	local rig = rigs[char]
	if not (age and rig and rig.barrel) then
		Effects.still(nil, rig and rig.gun, nil, nil, 0)
		return
	end
	throw(rig)
	rig.joltBefore = NO_JOLT
	local from = rig.root.CFrame:PointToWorldSpace(rig.muzzle)
	local to = from + rig.root.CFrame.LookVector * (distance or 0)
	Effects.still(rig.barrel, rig.gun, from, to, age)
end

-- Works the pump or the bolt once.
function View.action(char: Model)
	local rig = rigs[char]
	if rig then
		work(rig, 0)
	end
end

-- Where the muzzle of this body's gun is now; nil without one.
function View.muzzle(char: Model): Vector3?
	local rig = rigs[char]
	return if rig and rig.out then rig.root.CFrame:PointToWorldSpace(rig.muzzle) else nil
end

-- Where its gun is aimed: degrees up, and to the left of where the body faces.
function View.aimOf(char: Model): (number, number)
	local rig = rigs[char]
	if rig then
		return rig.pitch, rig.yaw
	end
	return 0, 0
end

-- The gun this body shows; nil = none.
function View.gunOf(char: Model): Config.Gun?
	local rig = rigs[char]
	return if rig and rig.out then rig.gun else nil
end

-- The trigger on an empty gun.
function View.click(char: Model)
	local rig = rigs[char]
	if rig then
		sound(rig, rig.gun.Sounds.Empty)
	end
end

-- The other players: what the server passes on.
local function readOther(char: Model): (aim: Aim) -> ()
	local root = char:FindFirstChild("HumanoidRootPart")
	return function(aim)
		local look = char:GetAttribute("GunLook") :: Vector2?
		aim.goal = nil
		aim.pitch, aim.yaw = if look then look.X else 0, if look then look.Y else 0
		aim.aiming = char:GetAttribute("GunAiming") == true
		aim.state = (char:GetAttribute(MoveRules.ATTRIBUTE) :: string?) or "Blocked"
		root = root or char:FindFirstChild("HumanoidRootPart")
		aim.still = not (root and root:IsA("BasePart")) or root.AssemblyLinearVelocity.Magnitude < MOVING
		local at = char:GetAttribute("GunReloadAt") :: number?
		aim.reloadKey = at
		aim.reload = if at then math.max(workspace:GetServerTimeNow() - at, 0) else nil
		aim.shot = nil
		aim.leap = char:GetAttribute("GunLeap") == true
	end
end

local function follow(player: Player)
	local watching: { RBXScriptConnection } = {}
	local shown: Model? = nil
	local function drop()
		for _, connection in watching do
			connection:Disconnect()
		end
		table.clear(watching)
		if shown then
			forget(shown)
			shown = nil
		end
	end
	local function onCharacter(char: Model)
		drop()
		shown = char
		local read = readOther(char)
		local function show()
			local gun = GunMath.get(char:GetAttribute("HeldGun"))
			if gun and gun == View.gunOf(char) then
				return
			elseif not View.hold(char, gun, read) and gun then
				-- Its body is still arriving.
				task.delay(0.25, function()
					if shown == char and GunMath.get(char:GetAttribute("HeldGun")) == gun and not View.gunOf(char) then
						View.hold(char, gun, read)
					end
				end)
			end
		end
		table.insert(watching, char:GetAttributeChangedSignal("HeldGun"):Connect(show))
		show()
	end
	player.CharacterAdded:Connect(onCharacter)
	player.CharacterRemoving:Connect(drop)
	if player.Character then
		onCharacter(player.Character)
	end
end

function View.init()
	Players.PlayerAdded:Connect(follow)
	for _, player in Players:GetPlayers() do
		if player ~= Players.LocalPlayer then -- our own is client/Gun's
			follow(player)
		end
	end
end

return View
