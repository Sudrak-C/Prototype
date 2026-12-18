--!strict
-- The one place that shakes the camera and changes its field of view.
--   kick: one hit that dies down by itself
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

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("VfxConfig")).Shake

type Hold = { move: number, turn: number, fov: number }
type Applied = { camera: Camera, before: CFrame, after: CFrame, fovBefore: number, fovAfter: number }

local CameraShake = {}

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
	if next(holds) == nil and move == 0 and turn == 0 and shownPush == 0 and fov == 0 then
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

-- Shakes this much until it's called again or released.
function CameraShake.hold(name: string, amount: number, turnShare: number, fov: number)
	holds[name] = { move = amount, turn = amount * turnShare, fov = fov }
	start()
end

function CameraShake.release(name: string)
	holds[name] = nil
end

return CameraShake
