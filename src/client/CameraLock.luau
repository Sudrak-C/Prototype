--!strict
-- Our own shift lock, and the only thing that turns your character.
--   Free (default): orbit freely; the body faces the way it moves.
--   Locked (Ctrl, or the button on phones): mouse held in the centre; the body
--   faces the camera, which looks over its shoulder. Paused while a menu, chat
--   or text box is open.
-- In free mode attacks go where the body faces, unless FaceCameraOnM1 or
-- FaceCameraOnAbility is on in CameraConfig. A click can also turn the body to
-- its target for a moment (turnTo).
-- With a gun out (client/Gun: setGun) it's always locked, whatever they chose, and the
-- camera is where GunConfig.Camera says: always over the right shoulder, so that the own
-- body is never in the crosshair. Aiming narrows the view, with the own body as big as ever
-- (GunMath.camera). Shots make the aim climb (climb, Gun/Climb; the Warden's: kick).
-- setHeight moves it down with a body that crouches or crawls (client/SurvivorMovement).
-- A menu made by this game should call setMenuOpen("Name", true / false).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("CameraConfig"))
local GunConfig = require(Shared:WaitForChild("GunConfig"))
local GunMath = require(Shared:WaitForChild("GunMath"))
local Registry = require(Shared:WaitForChild("CharacterRegistry"))
local Targets = require(Shared:WaitForChild("Targets"))
local Types = require(Shared:WaitForChild("CombatTypes"))
local CameraShake = require(script.Parent.CameraShake)
local AimScreen = require(script.Parent.Gun.AimScreen)
local Climb = require(script.Parent.Gun.Climb)
local LocalState = require(script.Parent.LocalState)
local PlayerCamera = require(script.Parent.PlayerCamera)

type Body = {
	humanoid: Humanoid,
	root: BasePart,
	align: AlignOrientation,
	baseOffset: Vector3,
}

local CameraLock = {}

local FLAT = Vector3.new(1, 0, 1)
local MOST_PITCH = 1.35 -- radians up or down a shot can bring the aim

local body: Body? = nil
local wanted = false -- what the player chose
local locked = false -- wanted (or a gun is out), and nothing is pausing it
local firstPerson = false
local holdingMouse = false
local hidingCursor = false
local easeStart = -math.huge -- when lock was last entered or left
local lastLook: Vector3? = nil -- camera direction on the last frame
local yaw: number? = nil -- smoothed body yaw while held to the camera
local yawVelocity = 0 -- radians/s, left = +
-- The shoulder offset.
local blend = 0 -- 0 = none, 1 = all of it
local side: number? = nil -- 1 = right, -1 = left, in between while it changes
local room = 1 -- the share of it that fits before a wall...
local roomUp = 1 -- ...and with a gun, of the way up before it goes to the side
local shift = Vector3.zero -- in the world, as last given to the camera
local focusFromRoot: Vector3? = nil -- what the camera orbits without it
local focusUp = 1.5 -- how far that is above the body's middle, standing
-- How far up the body's posture moves the camera, on its way from one to the other.
local height, heightFrom, heightGoal = 0, 0, 0
local heightAt, heightSeconds = 0, 0
local attackUntil = 0
local bodyFree = false -- something else turns the body (client/SurvivorMovement)
-- With a gun. The blends go from 0 to 1.
local gunOut, gunAiming = false, false
local gunBlend, aimBlend = 0, 0
local aimIn = false -- into aiming, or out of it...
local aimFrom, aimSince = 0, -math.huge -- ...from here, since then
local kickGoal, kickShown = 0, 0 -- degrees up
local kickRecover = 8 -- GunConfig's Recoil.Recover of the last shot
local firingUntil = 0
local mouseFree = false -- setMouseFree
local away = false -- setAway
local heldLook: Vector3? = nil -- holdLook
local zoomedFov: { before: number, set: number }? = nil
-- Turning to a target, in free mode.
local aimTurn: {
	target: BasePart,
	from: number, -- yaw it started at
	difference: number, -- how far round the target is from there
	startedAt: number,
	turnTime: number,
	endsAt: number,
	maxAngle: number,
}? = nil
local openMenus: { [string]: boolean } = {}

local crosshair: ImageLabel
local button: TextButton

-- The camera's direction, flat and without any camera shake, so shaking never
-- changes where an attack goes.
function CameraLock.cameraLook(): Vector3?
	local camera = workspace.CurrentCamera
	local look = if camera then CameraShake.steady(camera).LookVector * FLAT else Vector3.zero
	return if look.Magnitude > 0.01 then look.Unit else nil
end

-- The flat direction an attack should go. Locked: from the body to whoever the
-- dot is on, because the camera is beside the body, so its own direction would
-- pass next to them. Otherwise the camera's direction.
function CameraLock.aimLook(): Vector3?
	local look = CameraLock.cameraLook()
	return CameraLock.dotLook() or look
end

-- Only the first part of aimLook: nil when not locked or the dot is on nobody.
function CameraLock.dotLook(): Vector3?
	local b, look, camera = body, CameraLock.cameraLook(), workspace.CurrentCamera
	if not (locked and b and look and camera) then
		return nil
	end
	local right = look:Cross(Vector3.yAxis)
	local best: BasePart? = nil
	local nearest = Config.Lock.LockAimRange
	for _, target in Targets.hittable(b.root.Parent :: Model) do
		-- The focus is on the dot's line, next to the body.
		local away = target.root.Position - camera.Focus.Position
		local ahead = away:Dot(look)
		if ahead > 0 and ahead < nearest and math.abs(away:Dot(right)) <= Config.Lock.LockAimWidth then
			best, nearest = target.root, ahead
		end
	end
	local direction = if best then (best.Position - b.root.Position) * FLAT else Vector3.zero
	return if direction.Magnitude > 0.01 then direction.Unit else nil
end

local function isFirstPerson(): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil
		and (camera.CFrame.Position - camera.Focus.Position).Magnitude < Config.FirstPersonDistance
end

local function uiOpen(): boolean
	if next(openMenus) or GuiService.MenuIsOpen or GuiService.SelectedObject then
		return true
	end
	return LocalState.isTyping()
end

local function canTurn(b: Body): boolean
	return not bodyFree
		and b.humanoid.Health > 0
		and not b.humanoid.Sit
		and not b.humanoid.PlatformStand
		and not b.root.Anchored -- being carried
end

-- True while the body is held to the camera, so it can strafe and back up.
function CameraLock.isFacingCamera(): boolean
	return locked or firstPerson
end

-- How fast the body is turning with the camera, degrees/s. Right = +.
-- 0 in free mode.
function CameraLock.turnRate(): number
	return -math.deg(yawVelocity)
end

-- Call when a menu opens or closes. The lock comes back once all are closed.
function CameraLock.setMenuOpen(name: string, isOpen: boolean)
	openMenus[name] = if isOpen then true else nil
end

-- Whether the camera is held over the shoulder and the gun may be used: not while a menu is
-- open. Also with a free mouse (setMouseFree): the gun works beside the test panel.
function CameraLock.isLocked(): boolean
	return locked
end

-- Lets go of the mouse while the camera stays over the shoulder (client/GunLab).
function CameraLock.setMouseFree(free: boolean)
	mouseFree = free
end

-- While something else has the camera and the body has to stay as it is (client/GunLab).
function CameraLock.setAway(on: boolean)
	away = on
end

-- Keeps the camera looking this way; nil lets go of it (client/GunLab).
function CameraLock.holdLook(look: Vector3?)
	heldLook = look
end

-- Moves the camera to `studs` above its normal place, in `seconds`: fast first, then
-- slower (Quad Out).
function CameraLock.setHeight(studs: number, seconds: number)
	heightFrom, heightGoal = height, studs
	heightAt, heightSeconds = os.clock(), seconds
end

function CameraLock.setGun(out: boolean, aiming: boolean)
	gunOut, gunAiming = out, out and aiming
end

-- One shot of a gun whose aim climbs steadily. `interval` = seconds until the next one,
-- `share` = x the climb, `speed` = slow motion.
function CameraLock.climb(gun: GunConfig.Gun, interval: number, share: number, speed: number)
	local camera = workspace.CurrentCamera
	if camera then
		local look = CameraShake.steady(camera).LookVector
		Climb.shot(gun, interval, share, speed, math.deg(math.asin(math.clamp(look.Y, -1, 1))))
	end
end

-- One shot that makes the aim jump a little, in degrees. It settles back by itself, slower while more shots follow, so
-- holding the trigger climbs, but never more than `climb`. `interval` = seconds between
-- two shots. (The punch of a shot, which doesn't move the aim, is CameraShake's.)
function CameraLock.kick(up: number, recover: number, climb: number, interval: number)
	kickGoal = math.max(math.min(kickGoal + up, climb), kickGoal)
	kickRecover = recover
	firingUntil = os.clock() + math.min(interval * 1.5, 0.2)
end

-- Lets go of the body while a move turns it (a slide, vault or wall run). Afterwards
-- it's turned from where it faces then, smoothly.
function CameraLock.setBodyFree(free: boolean)
	bodyFree = free
	if free and body then
		body.align.Enabled = false
	end
end

-- Free mode: turns the body to the camera at once, and keeps it there for
-- `seconds` (at least AttackFaceTime). Does nothing while locked, where the
-- body already follows the camera.
function CameraLock.faceCamera(seconds: number?)
	local b = body
	local look = CameraLock.cameraLook()
	if not (b and look) or not canTurn(b) or CameraLock.isFacingCamera() then
		return
	end
	aimTurn = nil
	attackUntil = math.max(attackUntil, os.clock() + math.max(Config.AttackFaceTime, seconds or 0))
	b.align.CFrame = CFrame.lookAlong(Vector3.zero, look)
	b.root.CFrame = CFrame.lookAlong(b.root.Position, look)
end

local function yawOf(look: Vector3): number
	return math.atan2(-look.X, -look.Z)
end

-- The same angle, as the shortest way round.
local function wrap(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

-- Free mode: turns the body smoothly to `target` and keeps it facing there
-- until `holdTime` is over. Never moves the camera or enters lock mode.
function CameraLock.turnTo(target: BasePart, config: Types.AimDef, holdTime: number)
	local b = body
	if not b or not canTurn(b) or CameraLock.isFacingCamera() then
		return
	end
	local from = yawOf(b.root.CFrame.LookVector)
	local now = os.clock()
	aimTurn = {
		target = target,
		from = from,
		difference = wrap(yawOf(target.Position - b.root.Position) - from),
		startedAt = now,
		turnTime = math.max(config.AimTurnTime, 0.001),
		endsAt = now + math.max(config.AimTurnTime, holdTime),
		maxAngle = math.rad(config.AimTurnMaxAngle),
	}
end

function CameraLock.stopTurn()
	aimTurn = nil
end

-- Returns false when there's no target to turn to (any more).
local function followTarget(b: Body): boolean
	local turn = aimTurn
	if not turn then
		return false
	end
	local now = os.clock()
	-- Once it's carried it follows the body instead (server/Combat/Grab).
	local model = turn.target.Parent
	local carried = model ~= nil and model:FindFirstChild("HeldBy") ~= nil
	local char = b.root.Parent
	local stunned = char ~= nil and char:GetAttribute("Stunned") == true -- which ends the attack
	if now >= turn.endsAt or carried or stunned or not turn.target:IsDescendantOf(workspace) then
		aimTurn = nil
		return false
	end
	local offset = (turn.target.Position - b.root.Position) * FLAT
	if offset.Magnitude > 0.01 then
		-- Keep going the same way round if it passes behind.
		turn.difference += wrap(yawOf(offset) - turn.from - turn.difference)
	end
	local t = math.clamp((now - turn.startedAt) / turn.turnTime, 0, 1)
	local angle = math.clamp(turn.difference, -turn.maxAngle, turn.maxAngle) * t * t * (3 - 2 * t)
	b.align.Responsiveness = 200 -- the line above does the smoothing
	b.align.CFrame = CFrame.Angles(0, turn.from + angle, 0)
	return true
end

-- Held to the camera: follow its yaw on a spring.
local function followCamera(b: Body, dt: number)
	local look = CameraLock.cameraLook()
	if not look then
		return
	end
	local from = yaw or yawOf(b.root.CFrame.LookVector)
	local difference = wrap(yawOf(look) - from)
	local value, velocity = TweenService:SmoothDamp(
		from,
		from + difference,
		yawVelocity,
		Config.Turn.LockedTime,
		math.rad(Config.Turn.LockedMaxSpeed),
		dt
	)
	yaw, yawVelocity = value, velocity
	b.align.Responsiveness = 200 -- the spring above does the smoothing
	b.align.CFrame = CFrame.Angles(0, value, 0)
end

local function updateBody(b: Body, dt: number)
	local turning = canTurn(b)
	if turning and not b.align.Enabled then
		-- Start again from where it faces now.
		b.align.CFrame = CFrame.Angles(0, yawOf(b.root.CFrame.LookVector), 0)
	end
	b.align.Enabled = turning

	if turning and CameraLock.isFacingCamera() then
		aimTurn = nil
		followCamera(b, dt)
		return
	end
	yaw, yawVelocity = nil, 0
	if not turning then
		aimTurn = nil
		return
	end
	if followTarget(b) then
		return
	end

	local direction: Vector3?
	if os.clock() < attackUntil then
		direction = CameraLock.cameraLook()
	else
		local move = b.humanoid.MoveDirection * FLAT
		direction = if move.Magnitude > 0.01 then move.Unit else nil -- idle: stay as it is
	end
	b.align.Responsiveness = Config.Turn.Free
	if direction then
		b.align.CFrame = CFrame.lookAlong(Vector3.zero, direction)
	end
end

-- Catching or freeing the mouse can make it jump, which would twist the camera.
-- So mouse look eases from nothing to full strength after each change.
local function easeCamera()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local look = camera.CFrame.LookVector
	local t = (os.clock() - easeStart) / Config.Lock.EaseTime
	if t < 1 and lastLook and camera.CameraType == Enum.CameraType.Custom then
		local eased = lastLook:Lerp(look, t * t * (3 - 2 * t))
		if eased.Magnitude > 0.1 then
			look = eased.Unit
			local focus = camera.Focus.Position
			local distance = (camera.CFrame.Position - focus).Magnitude
			camera.CFrame = CFrame.lookAlong(focus - look * distance, look)
		end
	end
	lastLook = look
end

local function approach(value: number, goal: number, step: number): number
	return if value < goal then math.min(value + step, goal) else math.max(value - step, goal)
end

local function smooth(t: number): number
	return t * t * (3 - 2 * t)
end

local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- The gun's part of the camera, just after Roblox's script: how far away it is and how
-- wide it looks, and the climb of the shots.
local function updateGun(dt: number)
	local camera = workspace.CurrentCamera
	if not camera or camera.CameraType ~= Enum.CameraType.Custom then
		kickGoal, kickShown = 0, 0
		Climb.reset()
		CameraShake.fovShare = 1
		zoomedFov = nil -- whoever has the camera now also has its view
		AimScreen.set(0)
		return
	end
	local turn = 0
	if kickGoal ~= 0 or kickShown ~= 0 then
		local recover = kickRecover * (if os.clock() < firingUntil then GunConfig.RecoilFiring else 1)
		kickGoal *= math.exp(-recover * dt)
		local shown = mix(kickShown, kickGoal, 1 - math.exp(-GunConfig.RecoilSnap * dt))
		if math.abs(kickGoal) < 0.002 and math.abs(shown) < 0.002 then
			kickGoal, shown = 0, 0
		end
		turn = shown - kickShown
		kickShown = shown
	end
	local look = camera.CFrame.LookVector
	local pitch = math.asin(math.clamp(look.Y, -1, 1))
	local up, side = Climb.step(math.deg(pitch))
	turn += up

	-- Roblox's camera is further away than the gun's and has looked for walls on the way
	-- there, so this one never gets into any.
	local focus = camera.Focus.Position
	local distance = (camera.CFrame.Position - focus).Magnitude
	PlayerCamera.measure(distance)
	local settings = GunConfig.Camera
	local out = smooth(gunBlend)
	local closer = distance
	local view = zoomedFov
	local before = if view then view.before else camera.FieldOfView
	local wide = before
	if out > 0 then
		local hold = mix(PlayerCamera.wanted(), PlayerCamera.wantedWithGun(), out)
		local back
		back, wide = GunMath.camera(hold, mix(before, settings.Hold.Fov, out), aimBlend)
		closer = math.min(distance, back)
	end
	-- It goes on from where it's turned to, so only the change of the climb is added.
	if turn ~= 0 or side ~= 0 or closer < distance then
		if turn ~= 0 or side ~= 0 then
			-- (Further than the limit only if they've already turned there themselves.)
			local newPitch = math.clamp(pitch + math.rad(turn), math.min(pitch, -MOST_PITCH), math.max(pitch, MOST_PITCH))
			look = (CFrame.Angles(0, math.atan2(-look.X, -look.Z) + math.rad(side), 0) * CFrame.Angles(newPitch, 0, 0)).LookVector
		end
		camera.CFrame = CFrame.lookAlong(focus - look * closer, look)
		lastLook = look
	end

	AimScreen.set(aimBlend)
	CameraShake.fovShare = mix(1, settings.Aim.Fov / settings.Aim.BackFov, aimBlend)
	if out > 0 then
		camera.FieldOfView = wide
		zoomedFov = { before = before, set = camera.FieldOfView }
	elseif zoomedFov then
		if math.abs(camera.FieldOfView - zoomedFov.set) < 0.01 then
			camera.FieldOfView = zoomedFov.before
		end
		zoomedFov = nil
	end
end

-- 1 = right, -1 = left. /lockside (server/LockSideDev) sets the attribute.
local function wantedSide(): number
	local name = Players.LocalPlayer:GetAttribute("LockSide") or Config.Lock.LockShoulderSide
	return if name == "Left" then -1 else 1
end

-- How much of `move` fits before something solid, 0 to 1. Roblox's camera only
-- keeps walls out from between its focus and itself, so the focus must never be
-- moved into or through one.
local roomParams = RaycastParams.new()
roomParams.FilterType = Enum.RaycastFilterType.Exclude
roomParams.RespectCanCollide = true
local roomChecked = -math.huge -- when the bodies to look through were last listed

local function roomFor(b: Body, move: Vector3, start: Vector3?): number
	if move.Magnitude < 0.01 then
		return 1
	end
	local now = os.clock()
	if now - roomChecked > 0.5 then
		roomChecked = now
		local ignore: { Instance } = { b.root.Parent :: Instance }
		for _, target in Targets.list() do
			table.insert(ignore, target.model)
		end
		roomParams.FilterDescendantsInstances = ignore
	end
	local from = b.root.Position + (focusFromRoot or b.root.CFrame:VectorToWorldSpace(b.baseOffset)) + (start or Vector3.zero)
	local wall = workspace:Spherecast(from, Config.Lock.LockWallGap, move, roomParams)
	return if wall then math.clamp(wall.Distance / move.Magnitude, 0, 1) else 1
end

-- Gives way to a wall at once, and comes back smoothly.
local function giveWay(now: number, free: number, step: number): number
	return if free < now then free else now + (free - now) * (1 - math.exp(-step))
end

-- True if it moved.
local function updateHeight(): boolean
	if height == heightGoal then
		return false
	end
	local t = if heightSeconds > 0 then math.clamp((os.clock() - heightAt) / heightSeconds, 0, 1) else 1
	height = mix(heightFrom, heightGoal, 1 - (1 - t) ^ 2)
	if t == 1 then
		height = heightGoal
	end
	return true
end

local function updateAim()
	local wants = gunAiming and locked
	local now = os.clock()
	if wants ~= aimIn then
		aimIn, aimFrom, aimSince = wants, aimBlend, now
	end
	local goal = if wants then 1 else 0
	if aimBlend ~= goal then
		local span = if wants then GunConfig.Camera.In else GunConfig.Camera.Out
		aimBlend = mix(aimFrom, goal, GunMath.arrive(now - aimSince, span))
	end
end

-- Slides the camera over the shoulder. Runs just before Roblox's camera script,
-- which then orbits the shifted point with its usual distance and collision.
local function updateOffset(dt: number)
	local b, camera = body, workspace.CurrentCamera
	if not (b and camera) then
		return
	end
	local settings = Config.Lock
	local step = dt / math.max(settings.LockOffsetBlendTime, 0.001)
	local newSide = approach(side or wantedSide(), wantedSide(), step * 2)
	side = newSide
	-- (With a gun Roblox's camera is only ever that close because of a wall.)
	blend = approach(blend, if locked and (gunOut or not firstPerson) then 1 else 0, step)
	gunBlend = approach(gunBlend, if gunOut then 1 else 0, step)
	updateAim()
	local moved = updateHeight()
	local low = Vector3.new(0, height, 0)
	if blend == 0 then
		if moved or shift ~= Vector3.zero then
			shift, room, roomUp = Vector3.zero, 1, 1
			b.humanoid.CameraOffset = b.baseOffset + low
		end
		return
	end

	local scale = Registry.get(Players.LocalPlayer:GetAttribute("Character")).LockOffsetScale or 1
	local sideways = smooth((newSide + 1) / 2) * 2 - 1
	local plain = Vector3.new(settings.LockShoulderOffsetX * sideways, settings.LockShoulderOffsetY, 0) * scale
	local hold, aim = GunConfig.Camera.Hold, GunConfig.Camera.Aim
	-- Always over the right shoulder, where the gun is.
	local withGun = Vector3.new(mix(hold.Right, aim.Right, aimBlend), mix(hold.Up, aim.Up, aimBlend) - focusUp, 0)
	local place = plain:Lerp(withGun, smooth(gunBlend)) * smooth(blend)
	local move = camera.CFrame:VectorToWorldSpace(place)
	if gunBlend > 0 then
		-- Up first and then to the side: with a wall there it's still above the head.
		local up = camera.CFrame.UpVector * place.Y
		roomUp = giveWay(roomUp, roomFor(b, up), step)
		up *= roomUp
		local across = camera.CFrame.RightVector * place.X
		room = giveWay(room, roomFor(b, across, up), step)
		move = up + across * room
	elseif move.Magnitude > 0.01 then
		room = giveWay(room, roomFor(b, move), step)
		roomUp = room
		move *= room
	end
	shift = move
	-- CameraOffset is relative to the body. Converted, so the camera doesn't
	-- swing while the body is still turning.
	b.humanoid.CameraOffset = b.baseOffset + low + b.root.CFrame:VectorToObjectSpace(move)
end

-- Runs after Roblox's camera script: where its focus is without our shift.
local function rememberFocus(b: Body)
	local camera = workspace.CurrentCamera
	if camera and camera.CameraType == Enum.CameraType.Custom and camera.CameraSubject == b.humanoid then
		local from = camera.Focus.Position - b.root.Position - shift
		focusFromRoot, focusUp = from, from.Y - height
	end
end

local function updateMouse()
	-- Phones have no mouse to hold.
	local held = locked and not mouseFree
	if held and UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
		holdingMouse = true
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	elseif holdingMouse then
		holdingMouse = false
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end

	if held then
		hidingCursor = true
		UserInputService.MouseIconEnabled = false
	elseif hidingCursor then
		hidingCursor = false
		UserInputService.MouseIconEnabled = true
	end
end

-- Runs just after Roblox's camera script, so our settings win.
local function update(dt: number)
	local b = body
	local wasLocked = locked
	locked = (wanted or gunOut) and not away and b ~= nil and b.humanoid.Health > 0 and not uiOpen()
	firstPerson = not away and isFirstPerson()
	if locked ~= wasLocked then
		easeStart = os.clock()
	end

	local held, camera = heldLook, workspace.CurrentCamera
	if held and camera and camera.CameraType == Enum.CameraType.Custom then
		local focus = camera.Focus.Position
		camera.CFrame = CFrame.lookAlong(focus - held * (camera.CFrame.Position - focus).Magnitude, held)
	end
	easeCamera()
	updateGun(dt)
	updateMouse()

	crosshair.Visible = locked and not gunOut -- a gun has its own
	button.Visible = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	button.Text = if wanted then Config.TouchButton.TextOn else Config.TouchButton.TextOff

	if b then
		rememberFocus(b)
		updateBody(b, dt)
	end
end

local function onCharacter(char: Model)
	body = nil
	roomChecked = -math.huge
	bodyFree = false
	attackUntil = 0
	aimTurn = nil
	yaw, yawVelocity = nil, 0
	blend, shift, focusFromRoot, focusUp = 0, Vector3.zero, nil, 1.5
	room, roomUp = 1, 1
	height, heightFrom, heightGoal = 0, 0, 0
	gunOut, gunAiming = false, false
	Climb.reset()
	local humanoid = char:WaitForChild("Humanoid", 10)
	local root = char:WaitForChild("HumanoidRootPart", 10)
	if not (humanoid and humanoid:IsA("Humanoid") and root and root:IsA("BasePart")) then
		return
	end
	if Players.LocalPlayer.Character ~= char then
		return -- already replaced (e.g. swapped for a custom body)
	end

	humanoid.AutoRotate = false -- turned here instead

	local attachment = Instance.new("Attachment")
	attachment.Name = "FacingAttachment"
	attachment.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Name = "Facing"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = math.huge
	align.Enabled = false -- updateBody turns it on
	align.Parent = root

	body = {
		humanoid = humanoid,
		root = root,
		align = align,
		baseOffset = humanoid.CameraOffset,
	}
end

local function makeGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CameraLock"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false

	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)

	local look = Config.Crosshair
	crosshair = Instance.new("ImageLabel")
	crosshair.Name = "Crosshair"
	crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshair.Position = UDim2.fromScale(0.5, 0.5)
	crosshair.Size = UDim2.fromOffset(look.Size, look.Size)
	crosshair.BorderSizePixel = 0
	crosshair.Visible = false
	if look.Image ~= "" then
		crosshair.Image = look.Image
		crosshair.ImageColor3 = look.Color
		crosshair.ImageTransparency = look.Transparency
		crosshair.BackgroundTransparency = 1
	else
		crosshair.BackgroundColor3 = look.Color
		crosshair.BackgroundTransparency = look.Transparency
		round:Clone().Parent = crosshair
	end
	crosshair.Parent = gui

	local touch = Config.TouchButton
	button = Instance.new("TextButton")
	button.Name = "LockButton"
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = touch.Position
	button.Size = UDim2.fromOffset(touch.Size, touch.Size)
	button.BackgroundColor3 = touch.Color
	button.BackgroundTransparency = touch.Transparency
	button.BorderSizePixel = 0
	button.TextColor3 = touch.TextColor
	button.TextSize = touch.TextSize
	button.Font = Enum.Font.GothamMedium
	button.Visible = false
	round.Parent = button
	button.Activated:Connect(function()
		wanted = not wanted
	end)
	button.Parent = gui

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function CameraLock.init()
	makeGui()

	-- Keep the cursor hidden if another script turns it back on while locked.
	UserInputService:GetPropertyChangedSignal("MouseIconEnabled"):Connect(function()
		if hidingCursor and UserInputService.MouseIconEnabled then
			UserInputService.MouseIconEnabled = false
		end
	end)

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and table.find(Config.Lock.Keys, input.KeyCode) then
			wanted = not wanted
		end
	end)

	local player = Players.LocalPlayer
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end

	RunService:BindToRenderStep("CameraLockOffset", Enum.RenderPriority.Camera.Value - 1, updateOffset)
	RunService:BindToRenderStep("CameraLock", Enum.RenderPriority.Camera.Value + 1, update)
end

return CameraLock
