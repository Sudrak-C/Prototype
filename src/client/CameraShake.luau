--!strict
-- The one place that shakes the camera and changes its field of view.
--   kick: one hit that dies down by itself
--   punch: one shot of the player's own gun (GunConfig.Punch)
--   hold: a steady rumble, until release() with the same name
-- It's added after Roblox's camera script and CameraLock have placed the camera,
-- and taken off again before they run on the next frame, so it never builds up,
-- fights the lock or changes where you aim (CameraLock reads steady()).
-- Does nothing with Roblox's "Reduce Motion" setting on.
-- Numbers are in shared/VfxConfig.Shake. An amount of 1 moves the camera by
-- exactly the sizes given there.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("VfxConfig")).Shake
local GunConfig = require(Shared:WaitForChild("GunConfig"))
local GunMath = require(Shared:WaitForChild("GunMath"))

-- Degrees: up, to the left, over to the left, and wider.
type Jolt = { up: number, side: number, roll: number, fov: number }
type Hold = { move: number, turn: number, fov: number }
type Applied = { camera: Camera, before: CFrame, after: CFrame, fovBefore: number, fovAfter: number }

local CameraShake = {
	fovShare = 1, -- x how much wider a shot makes the view: less in a narrow one (CameraLock)
}

local UNDO, SHAKE = "CameraShakeUndo", "CameraShake"

local running = false
local time = 0 -- since it started, for the noise
local holds: { [string]: Hold } = {}
local held: Hold = { move = 0, turn = 0, fov = 0 } -- what they add up to, eased
-- Left over from kicks: shaking, and the push back with its wider view. The
-- last two ease in over a few frames.
local kickMove, kickTurn = 0, 0
local push, shownPush = 0, 0
local punch, shownPunch = 0, 0
-- The last shot: what it does at most, what the one before had left, and when.
local shot: { at: number, recoil: GunConfig.Recoil, most: Jolt, before: Jolt }? = nil
local shotShown: Jolt = { up = 0, side = 0, roll = 0, fov = 0 }
local shotHeld: number? = nil -- seconds after a shot, for the test panel
local applied: Applied? = nil

local function fading(value: number, halfLife: number, dt: number): number
	local left = value * 0.5 ^ (dt / math.max(halfLife, 0.001))
	return if left < 0.001 then 0 else left
end

local function towards(value: number, goal: number, speed: number, dt: number): number
	local new = value + (goal - value) * (1 - math.exp(-speed * dt))
	return if math.abs(goal - new) < 0.001 then goal else new
end

-- Several speeds of noise on top of each other, about -1 to 1.
local function noise(channel: number): number
	local sum, weights = 0, 0
	for i, layer in Config.Layers do
		sum += math.noise(time * layer.Rate, channel * 7.31, i * 3.17) * 2 * layer.Weight
		weights += layer.Weight
	end
	return sum / weights
end

local function isStill(last: Applied): boolean
	local now = last.camera.CFrame
	return now.Position:FuzzyEq(last.after.Position, 1e-3) and now.LookVector:FuzzyEq(last.after.LookVector, 1e-4)
end

-- Where this camera is without the shake.
function CameraShake.steady(camera: Camera): CFrame
	local last = applied
	return if last and last.camera == camera and isStill(last) then last.before else camera.CFrame
end

local function undo()
	local last = applied
	applied = nil
	if not last then
		return
	end
	-- Unless something else has moved it since.
	if isStill(last) then
		last.camera.CFrame = last.before
	end
	if math.abs(last.camera.FieldOfView - last.fovAfter) < 0.01 then
		last.camera.FieldOfView = last.fovBefore
	end
end

-- What the last shot does right now. nil = nothing any more.
local function shotNow(): Jolt?
	local last = shot
	if not last then
		return nil
	end
	local age = shotHeld or os.clock() - last.at
	local up, rest = GunMath.punch(age, last.recoil)
	-- Goes on from where the one before had got to.
	local before = GunMath.leftOver(age, GunConfig.Punch.Peak, last.recoil)
	if up == 0 and rest == 0 and before == 0 then
		shot = nil
	end
	local most, was = last.most, last.before
	shotShown = {
		up = most.up * up + was.up * before,
		side = most.side * rest + was.side * before,
		roll = most.roll * rest + was.roll * before,
		fov = most.fov * rest + was.fov * before,
	}
	return if shot then shotShown else nil
end

local function stop()
	running = false
	RunService:UnbindFromRenderStep(UNDO)
	RunService:UnbindFromRenderStep(SHAKE)
end

local function update(dt: number)
	undo()
	time += dt

	local goal: Hold = { move = 0, turn = 0, fov = 0 }
	for _, hold in holds do
		goal.move += hold.move
		goal.turn += hold.turn
		goal.fov += hold.fov
	end
	held.move = towards(held.move, goal.move, Config.HoldSpeed, dt)
	held.turn = towards(held.turn, goal.turn, Config.HoldSpeed, dt)
	held.fov = towards(held.fov, goal.fov, Config.HoldSpeed, dt)
	kickMove = fading(kickMove, Config.KickHalfLife, dt)
	kickTurn = fading(kickTurn, Config.KickHalfLife, dt)
	push = fading(push, Config.PushHalfLife, dt)
	punch = fading(punch, Config.FovHalfLife, dt)
	shownPush = towards(shownPush, push, Config.PunchSpeed, dt)
	shownPunch = towards(shownPunch, punch, Config.PunchSpeed, dt)

	local move = math.min(kickMove + held.move, Config.MaxAmount)
	local turn = math.min(kickTurn + held.turn, Config.MaxAmount)
	local fov = math.min(shownPunch + held.fov, Config.MaxFov)
	local jolt = shotNow()
	if next(holds) == nil and move == 0 and turn == 0 and shownPush == 0 and fov == 0 and not jolt then
		stop()
		return
	end

	local camera = workspace.CurrentCamera
	if not camera or camera.CameraType ~= Enum.CameraType.Custom or GuiService.ReducedMotionEnabled then
		return
	end
	local size, angle = Config.Move, Config.Turn
	local offset = CFrame.new(
		noise(1) * size.X * move,
		noise(2) * size.Y * move,
		noise(3) * size.Z * move + shownPush * Config.PushBack
	) * CFrame.Angles(
		math.rad(noise(4) * angle.X * turn + shownPush * Config.PushUp),
		math.rad(noise(5) * angle.Y * turn),
		math.rad(noise(6) * angle.Z * turn)
	)
	if jolt then
		offset *= CFrame.Angles(math.rad(jolt.up), math.rad(jolt.side), math.rad(jolt.roll))
		fov += jolt.fov * CameraShake.fovShare
	end
	local before, fovBefore = camera.CFrame, camera.FieldOfView
	camera.CFrame = before * offset
	camera.FieldOfView = math.clamp(fovBefore + fov, 1, 120)
	applied = {
		camera = camera,
		before = before,
		after = camera.CFrame,
		fovBefore = fovBefore,
		fovAfter = camera.FieldOfView,
	}
end

local function start()
	if running then
		return
	end
	running = true
	time = math.random() * 100 -- never the same shake twice
	RunService:BindToRenderStep(UNDO, Enum.RenderPriority.First.Value, undo)
	RunService:BindToRenderStep(SHAKE, Enum.RenderPriority.Camera.Value + 2, update)
end

-- One hit. `turnShare` is how much of it also turns the view (0 = it only moves
-- the camera), `fov` the degrees the view gets wider for a moment.
function CameraShake.kick(amount: number, turnShare: number, fov: number)
	if amount <= 0 and fov <= 0 then
		return
	end
	kickMove = math.min(kickMove + amount, Config.MaxAmount)
	kickTurn = math.min(kickTurn + amount * turnShare, Config.MaxAmount)
	push = math.min(push + amount * turnShare, Config.MaxAmount)
	punch = math.min(punch + fov, Config.MaxFov)
	start()
end

local function either(most: number, least: number): number
	return (least + math.random() * (most - least)) * (if math.random() < 0.5 then -1 else 1)
end

-- One shot of a gun with this Recoil, `share` of it.
function CameraShake.punch(recoil: GunConfig.Recoil, share: number)
	local P = GunConfig.Punch
	local size = recoil.Punch * share * P.Share
	local shake = size * (recoil.Shake or 1)
	if size <= 0 then
		return
	end
	shot = {
		at = os.clock(),
		recoil = recoil,
		most = {
			up = P.Up * size,
			side = either(P.Side, 0) * shake,
			roll = either(P.Roll, P.RollLeast) * shake,
			fov = P.Fov * size,
		},
		before = if shot then shotShown else { up = 0, side = 0, roll = 0, fov = 0 },
	}
	start()
end

-- Holds the view as it is `age` seconds after a shot; nil lets go of it (client/GunLab).
function CameraShake.holdPunch(age: number?, recoil: GunConfig.Recoil?)
	shotHeld = age
	shot = nil
	if age and recoil then
		CameraShake.punch(recoil, 1)
	end
end

-- Shakes this much until it's called again or released.
function CameraShake.hold(name: string, amount: number, turnShare: number, fov: number)
	holds[name] = { move = amount, turn = amount * turnShare, fov = fov }
	start()
end

function CameraShake.release(name: string)
	holds[name] = nil
end

return CameraShake
