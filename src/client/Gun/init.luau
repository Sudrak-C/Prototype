--!strict
-- The Survivor's guns on this client: the keys, aiming, where a shot goes, and showing it
-- at once. The server decides what really happened (server/Round/Guns, which lists the
-- remotes). Which gun is out is up to the hotbar (Survivor/ItemInput).
--   Pose, Moves   how the body holds it, and what the hands do; only sums
--   View          puts that on every Survivor, on every screen
--   Effects       tracer, flash, casing, puffs, sounds
--   Crosshair     crosshair, hit marker, reload bar
--   Picture       a gun's picture for the hotbar and the loadout menu
-- The camera part is in CameraLock (setGun, kick), the numbers in shared/GunConfig.
--
-- A shot goes from the muzzle to what the crosshair is on, looked for from beside the
-- body on, so nothing behind the shoulder counts. A wall between those two stops it.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GunConfig"))
local GunMath = require(Shared:WaitForChild("GunMath"))
local GunRay = require(Shared:WaitForChild("GunRay"))
local MoveRules = require(Shared:WaitForChild("MoveRules"))
local CameraLock = require(script.Parent.CameraLock)
local CameraShake = require(script.Parent.CameraShake)
local HitFeedback = require(script.Parent.HitFeedback)
local LocalState = require(script.Parent.LocalState)
local PlayerCamera = require(script.Parent.PlayerCamera)
local SprintInput = require(script.Parent.SprintInput)
local SurvivorMovement = require(script.Parent.SurvivorMovement)
local Crosshair = require(script.Crosshair)
local Effects = require(script.Effects)
local View = require(script.View)

local Gun = {}

local FIRE, AIM, RELOAD = "GunFire", "GunAim", "GunReload" -- the buttons on phones
local STEADY = { Walk = true, Crouch = true }
local CAN_FIRE = { Walk = true, Crouch = true, Slide = true }
local ANSWER_SECONDS = 1 -- how long we believe our own reload before the server says so
local MAX_WAITING = 1.5 -- seconds after which an unanswered shot is forgotten
local UP = Vector3.new(0, 1, 0)

local player = Players.LocalPlayer
local request: RemoteEvent
local aimRemote: UnreliableRemoteEvent

-- What's held down.
local trigger, aimHeld = false, false
local clickUntil = 0 -- a click that hasn't become a shot yet

-- For the gun that's out.
local model: Instance? = nil -- a new one is a new gun
local readyAt = 0
local raisedAt = 0 -- when it came up from being lowered
local lowered = true
local bloom = 0
local sentAim = false
local reload: { at: number, answered: boolean }? = nil
local dryClick = false -- already clicked on empty with this press

-- Shots the server hasn't dealt with: their bullets are gone from our count already.
local shotId = 0
local waiting: { { id: number, at: number } } = {}

-- The last thing told to the others.
local toldAt, toldPitch, toldYaw = 0, 0, 0
local touchShown = false

-- The gun that's out, its slot, magazine (as we show it) and spare ammo.
local function current(): (Config.Gun?, number, number, number)
	local slot = LocalState.heldWeapon
	local gun = if slot then GunMath.get(player:GetAttribute("Gun" .. slot)) else nil
	if not (slot and gun) then
		return nil, 0, 0, 0
	end
	local mag = (player:GetAttribute("GunMag" .. slot) :: number?) or 0
	local spare = (player:GetAttribute("GunSpare" .. slot) :: number?) or 0
	return gun, slot, math.max(mag - #waiting, 0), spare
end

local function forgetAnswered()
	local done = (player:GetAttribute("GunShotId") :: number?) or 0
	local now = os.clock()
	while waiting[1] and (waiting[1].id <= done or now - waiting[1].at > MAX_WAITING) do
		table.remove(waiting, 1)
	end
	LocalState.shotsWaiting = #waiting
end

-- What they're doing, a sprint that has just been let go left out.
local function stateNow(): string
	local state = SurvivorMovement.state() :: string
	return if state == "Sprint" and SprintInput.isPaused() then "Walk" else state
end

-- Where the crosshair is, and the camera's own direction.
local function aimPoint(char: Model, root: BasePart, gun: Config.Gun): (Vector3, Vector3)
	local camera = workspace.CurrentCamera :: Camera
	local view = CameraShake.steady(camera)
	local look = view.LookVector
	local start = view.Position + look * math.max((root.Position - view.Position):Dot(look), 0)
	local wall = GunRay.caster(char)(start, look * gun.Range)
	local nearest = if wall then (wall.Position - start).Magnitude else gun.Range
	for _, target in GunRay.targets(char) do
		local hit = GunRay.body(target.model, target.root, start, look, nearest)
		if hit then
			nearest = hit.distance
		end
	end
	return start + look * nearest, look
end

local function spreadNow(gun: Config.Gun, state: string, aiming: boolean, humanoid: Humanoid): number
	local moving = humanoid.MoveDirection.Magnitude > 0.1 or humanoid.FloorMaterial == Enum.Material.Air
	return GunMath.spread(gun, state, aiming, moving, bloom)
end

local function shoot(char: Model, root: BasePart, humanoid: Humanoid, gun: Config.Gun, state: string, aiming: boolean)
	local muzzle = View.muzzle(char) or (root.CFrame * CFrame.new(1, 1, -2)).Position
	local chest = root.Position + UP
	local cast = GunRay.caster(char)
	local goal, look = aimPoint(char, root, gun)
	local offset = goal - muzzle
	-- Closer than the muzzle reaches: straight on.
	local direction = if offset.Magnitude > 0.5 and offset.Unit:Dot(look) > 0.3 then offset.Unit else look
	local spread = spreadNow(gun, state, aiming, humanoid)

	shotId = math.max(shotId, (player:GetAttribute("GunShotId") :: number?) or 0) + 1
	table.insert(waiting, { id = shotId, at = os.clock() })
	LocalState.shotsWaiting = #waiting

	local covered = cast(chest, muzzle - chest) -- the muzzle is in a wall
	local targets = if covered then {} else GunRay.targets(char)
	local ends, onBody, hits = {}, {}, {}
	for i, way in GunMath.pellets(gun, direction, spread, shotId) do
		local wall = if covered then covered else cast(muzzle, way * gun.Range)
		local nearest = if covered then 0 elseif wall then (wall.Position - muzzle).Magnitude else gun.Range
		local victim: Model? = nil
		local head = false
		for _, target in targets do
			local hit = GunRay.body(target.model, target.root, muzzle, way, nearest)
			if hit then
				nearest, victim, head = hit.distance, target.model, hit.head
			end
		end
		ends[i] = if covered then covered.Position else muzzle + way * nearest
		onBody[i] = victim ~= nil
		if victim then
			table.insert(hits, { victim, i, head } :: { any })
		end
	end
	request:FireServer("Fire", shotId, muzzle, direction, spread, hits)

	View.shot(char)
	Effects.ends(muzzle, ends, onBody, gun.Range)
	bloom = math.min(bloom + gun.Spread.PerShot, gun.Spread.Max)
	local force = (if aiming then Config.AimRecoil else 1) * (if state == "Crouch" then Config.CrouchRecoil else 1)
	CameraLock.kick(gun.Recoil.Up * force, (math.random() * 2 - 1) * gun.Recoil.Side * force)
end

local function stopReload()
	if reload then
		reload = nil
		request:FireServer("StopReload")
	end
end

local function startReload(state: string)
	local gun, _, mag, spare = current()
	if gun and not reload and mag < gun.Mag and spare > 0 and (CAN_FIRE[state] or state == "Sprint") then
		SprintInput.pause(Config.SprintDelay)
		reload = { at = workspace:GetServerTimeNow(), answered = false }
		request:FireServer("Reload")
	end
end

-- Our own reload until the server has it, then the server's.
local function followReload(char: Model, state: string)
	local mine = reload
	if not mine then
		return
	end
	local at = char:GetAttribute("GunReloadAt") :: number?
	if at then
		mine.answered = true
	elseif mine.answered or workspace:GetServerTimeNow() - mine.at > ANSWER_SECONDS then
		reload = nil -- done, or it wouldn't
		return
	end
	-- Asking to sprint again ends it, like any move that needs the hands.
	local begun = os.clock() - (workspace:GetServerTimeNow() - mine.at)
	if not (CAN_FIRE[state] or state == "Sprint") or SprintInput.pressedAt > begun + 0.02 then
		stopReload()
	else
		SprintInput.pause(0.1)
	end
end

local function tellAim(pitch: number, yaw: number)
	local now = os.clock()
	local change = math.max(math.abs(pitch - toldPitch), math.abs(yaw - toldYaw))
	local report = Config.AimReport
	-- The last bit, once they hold still, a little later.
	if now - toldAt >= report.Interval and (change >= report.MinChange or (change >= 1 and now - toldAt >= 0.5)) then
		toldAt, toldPitch, toldYaw = now, pitch, yaw
		aimRemote:FireServer(pitch, yaw)
	end
end

-- Buttons for fingers, only while a gun is out.
local function showTouch(on: boolean)
	if on == touchShown then
		return
	end
	touchShown = on
	if not on then
		for _, name in { FIRE, AIM, RELOAD } do
			ContextActionService:UnbindAction(name)
		end
		return
	end
	ContextActionService:BindAction(FIRE, function(_, state)
		trigger = state == Enum.UserInputState.Begin
		if trigger then
			clickUntil, dryClick = os.clock() + Config.ClickBuffer, false
		end
	end, true)
	ContextActionService:BindAction(AIM, function(_, state)
		if state == Enum.UserInputState.Begin then
			aimHeld = not aimHeld
		end
	end, true)
	ContextActionService:BindAction(RELOAD, function(_, state)
		if state == Enum.UserInputState.Begin then
			startReload(stateNow())
		end
	end, true)
	for name, title in { [FIRE] = "Fire", [AIM] = "Aim", [RELOAD] = "Reload" } do
		ContextActionService:SetTitle(name, title)
	end
end

local function putAway()
	trigger, aimHeld, clickUntil = false, false, 0
	model, reload, sentAim, lowered, bloom = nil, nil, false, true, 0
	CameraLock.setGun(false, false)
	PlayerCamera.holdZoom(false)
	View.mine = nil
	Crosshair.update(false, 0, true, nil)
	showTouch(false)
end

-- Every frame, after the camera.
function Gun.update(dt: number)
	forgetAnswered()
	local char, humanoid, root = LocalState.character()
	local gun, _, mag, spare = current()
	if not (char and humanoid and root and gun) or not MoveRules.isSurvivorBody(char) or player:GetAttribute("InHeli") then
		if model or View.mine or touchShown then
			putAway()
		end
		return
	end
	local now = os.clock()
	local held = char:FindFirstChild("HeldGun")
	local isOut = held ~= nil and held:GetAttribute("Gun") == gun.Id
	if isOut and held ~= model then
		model = held
		readyAt = now + Config.EquipSeconds
		bloom, reload, sentAim = 0, nil, false
	end
	-- A menu or the chat: nothing stays pressed.
	local listening = CameraLock.isLocked() and not LocalState.menuOpen
	if not listening then
		trigger, clickUntil = false, 0
		aimHeld = false
	end

	local state = stateNow()
	local wantsShot = trigger and gun.Mode == "Auto" or now <= clickUntil
	if (wantsShot or aimHeld) and state == "Sprint" then
		SprintInput.pause(Config.SprintDelay)
		state = stateNow()
	elseif aimHeld or wantsShot then
		SprintInput.pause(Config.SprintDelay)
	end
	followReload(char, state)

	local wasLowered = lowered
	lowered = not CAN_FIRE[state]
	if wasLowered and not lowered then
		raisedAt = now
	end
	-- Aiming.
	if aimHeld ~= sentAim and isOut then
		sentAim = aimHeld
		request:FireServer("Aim", aimHeld)
	end
	local aiming = aimHeld and isOut and STEADY[state] == true
	CameraLock.setGun(true, aiming)
	PlayerCamera.holdZoom(aiming)
	bloom = math.max(bloom - gun.Spread.Recover * dt, 0)

	-- Shooting. A click waits for the gun to come up.
	local up = isOut and not lowered and now - raisedAt >= Config.RaiseSeconds
	if clickUntil > 0 and now <= clickUntil and not up and not lowered then
		clickUntil = now + Config.ClickBuffer
	end
	local loading = reload ~= nil and gun.Reload ~= "Shell"
	if wantsShot and up and not loading then
		if mag <= 0 then
			if spare > 0 then
				startReload(state)
			elseif not dryClick then
				dryClick = true
				View.click(char)
			end
			clickUntil = 0
		elseif now >= readyAt then
			if reload then
				reload = nil -- between two shells; the server stops it by itself
			end
			clickUntil = 0
			local rate = char:GetAttribute("Buff_FireRate") :: number?
			readyAt = math.max(readyAt, now - dt) + GunMath.interval(gun, rate)
			shoot(char, root, humanoid, gun, state, aiming)
		end
	end

	-- How the body holds it.
	local goal = aimPoint(char, root, gun)
	local from = root.Position + UP
	local way = goal - from
	local camera = workspace.CurrentCamera :: Camera
	local look = if way.Magnitude > 5 then way.Unit else CameraShake.steady(camera).LookVector
	local inBody = root.CFrame:VectorToObjectSpace(look)
	local pitch = math.deg(math.asin(math.clamp(inBody.Y, -1, 1)))
	local yaw = math.deg(math.atan2(-inBody.X, -inBody.Z))
	local loadingNow = reload
	View.mine = {
		pitch = pitch,
		yaw = yaw,
		aiming = aiming,
		state = state,
		reloadAt = if loadingNow then loadingNow.at else nil,
	}
	tellAim(pitch, yaw)

	local progress: number? = nil
	if loadingNow then
		local elapsed = workspace:GetServerTimeNow() - loadingNow.at
		progress = if gun.Reload == "Shell"
			then math.max(elapsed - Config.ShellStart, 0) / (gun.ShellSeconds or 1) % 1
			else elapsed / gun.ReloadSeconds
	end
	Crosshair.update(listening, spreadNow(gun, state, aiming, humanoid), not up or loading, progress)
	showTouch(UserInputService.PreferredInput == Enum.PreferredInput.Touch)
end

local function onInput(input: InputObject, gameProcessed: boolean)
	if gameProcessed or not View.mine or not CameraLock.isLocked() then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or table.find(Config.Keys.Fire, input.KeyCode) then
		trigger, dryClick = true, false
		clickUntil = os.clock() + Config.ClickBuffer
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 or table.find(Config.Keys.Aim, input.KeyCode) then
		aimHeld = true
	elseif table.find(Config.Keys.Reload, input.KeyCode) then
		startReload(stateNow())
	end
end

local function onRelease(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or table.find(Config.Keys.Fire, input.KeyCode) then
		trigger = false
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 or table.find(Config.Keys.Aim, input.KeyCode) then
		aimHeld = false
	end
end

-- Someone else's shot.
local function onShown(char: any, id: any, origin: Vector3, ends: { Vector3 }, onBody: { boolean })
	local gun = GunMath.get(id)
	if typeof(char) == "Instance" and char:IsA("Model") and gun then
		View.shot(char)
		Effects.ends(View.muzzle(char) or origin, ends, onBody, gun.Range)
	end
end

function Gun.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	request = remotes:WaitForChild("GunRequest") :: RemoteEvent
	aimRemote = remotes:WaitForChild("GunAim") :: UnreliableRemoteEvent
	local shown = remotes:WaitForChild("GunShot") :: UnreliableRemoteEvent
	shown.OnClientEvent:Connect(onShown)

	Crosshair.init()
	Effects.init()
	View.init()
	HitFeedback.onMarker = Crosshair.hit

	UserInputService.InputBegan:Connect(onInput)
	UserInputService.InputEnded:Connect(onRelease)
	UserInputService.WindowFocusReleased:Connect(function()
		trigger, aimHeld, clickUntil = false, false, 0
	end)
	RunService:BindToRenderStep("Gun", Enum.RenderPriority.Camera.Value + 3, Gun.update)
end

return Gun
