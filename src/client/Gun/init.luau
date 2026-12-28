--!strict
-- The Survivor's guns on this client: the keys, aiming, where a shot goes, and showing it
-- at once. The server decides what really happened (server/Round/Guns, which lists the
-- remotes). Which gun is out is up to the hotbar (Survivor/ItemInput).
--   Loop          the one update loop of all of this; nothing runs with no gun out
--   Pose, Moves   how the body holds it, and what the hands do; only sums
--   View          the gun's model, and puts that on every Survivor, on every screen
--   Effects       tracer, flash, casing, puffs, smoke, sounds
--   Crosshair     crosshair, hit marker, reload bar
--   AimScreen     what aiming does to the screen
--   Picture       a gun's picture for the hotbar and the loadout menu
-- The camera part is in CameraLock (setGun, kick) and CameraShake (punch), the numbers in
-- shared/GunConfig.
--
-- A shot always goes to exactly what the crosshair is on, looked for from beside the body
-- on, so nothing behind the shoulder counts. It starts at the muzzle; where that's in a
-- wall or behind a corner, as close as possible to it (startOf). The barrel points at the
-- same place (View's goal).
-- Everything about a shot is shown in the frame of the click; the server's answer only
-- brings the hit marker, the number and the ammo.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("GunConfig"))
local GunMath = require(Shared:WaitForChild("GunMath"))
local GunPacket = require(Shared:WaitForChild("GunPacket"))
local GunRay = require(Shared:WaitForChild("GunRay"))
local GunTuning = require(Shared:WaitForChild("GunTuning"))
local MoveRules = require(Shared:WaitForChild("MoveRules"))
local Quality = require(Shared:WaitForChild("GunQuality"))
local Targets = require(Shared:WaitForChild("Targets"))
local CameraLock = require(script.Parent.CameraLock)
local CameraShake = require(script.Parent.CameraShake)
local HitFeedback = require(script.Parent.HitFeedback)
local LocalState = require(script.Parent.LocalState)
local PlayerCamera = require(script.Parent.PlayerCamera)
local SoundPool = require(script.Parent.SoundPool)
local SprintInput = require(script.Parent.SprintInput)
local SurvivorMovement = require(script.Parent.SurvivorMovement)
local Crosshair = require(script.Crosshair)
local Effects = require(script.Effects)
local Loop = require(script.Loop)
local View = require(script.View)

local Gun = {
	-- For the test panel (client/GunLab): what it holds down for us. Reloading over and
	-- over is only shown; it doesn't touch the ammo.
	force = { fire = false, reload = false, aim = false, sprint = false },
	-- Also the panel's: held in one moment. `reload` = 0 to 1 of a reload, `shot` = seconds
	-- after a shot, `still` = standing there with nothing else going on.
	held = nil :: { reload: number?, shot: number?, aiming: boolean?, still: boolean? }?,
	keepsAmmo = false, -- its "no reload": bullets aren't counted here either
	sent = 0, -- messages to the server so far
}

local FIRE, AIM, RELOAD = "GunFire", "GunAim", "GunReload" -- the buttons on phones
-- (And in a crawl, but only lying still.)
local STEADY = { Walk = true, Crouch = true }
local CAN_FIRE = { Walk = true, Crouch = true, Slide = true }
local ANSWER_SECONDS = 1 -- how long we believe our own reload before the server says so
local MAX_WAITING = 1.5 -- seconds after which an unanswered shot is forgotten
local UP = Vector3.new(0, 1, 0)
local TARGET_SECONDS = 0.25
local BODY = 4 -- studs around a root that count as someone, for where the gun points
-- The barrel isn't turned to anything closer than this, or it would point across the body.
local LEAST_GOAL = 6
local GOAL_SPEED = 18 -- how fast it goes along from something near to something far
local EDGE = 0.1 -- studs before what the crosshair is on that may be covered
local LAB_SHELLS = 3 -- shells of the test panel's endless reload

local player = Players.LocalPlayer
local request: RemoteEvent
local aimRemote: UnreliableRemoteEvent

-- What's held down.
local trigger, aimHeld = false, false
local aimPresses = 0 -- how often the sprint key had been pressed when the aim button was
local clickUntil = 0 -- a click that hasn't become a shot yet

-- For the gun that's out.
local holding = false -- one is
local shownSlot = 0
local shownBody: Model? = nil
local targets: { Targets.Target } = {} -- who could be aimed at, looked up a few times a second
local targetsAt = -math.huge
local readyAt = 0
local raisedAt = 0 -- when it came up from being lowered
local lowered = true
local upUntil = 0 -- after a shot the gun stays up this long, also in a sprint
local bloom = 0
local sentAim = false
-- sliding: begun in this slide; seconds: how long it slows them
local reload: { at: number, answered: boolean, sliding: boolean, seconds: number }? = nil
local dryClick = false -- already clicked on empty with this press

-- Shots the server hasn't dealt with: their bullets are gone from our count already.
local shotId = 0
local waiting: { { id: number, at: number } } = {}

-- The last thing told to the others.
local toldAt, toldPitch, toldYaw = 0, 0, 0
local nearness = 0 -- 1 / the studs to where the barrel points
local touchShown = false

-- How it's held right now, for View.
local mine: View.Aim = {
	pitch = 0,
	yaw = 0,
	goal = nil,
	aiming = false,
	state = "Walk",
	still = true,
	reload = nil,
	reloadKey = nil,
	shot = nil,
	frozen = nil,
}

local function readMine(aim: View.Aim)
	aim.goal, aim.aiming, aim.state = mine.goal, mine.aiming, mine.state
	aim.still, aim.shot, aim.frozen = mine.still, mine.shot, mine.frozen
	aim.reload, aim.reloadKey = mine.reload, mine.reloadKey
end

local function slowness(): number
	return GunTuning.slow
end

local function tell(...: any)
	Gun.sent += 1
	request:FireServer(...)
end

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

local function stateNow(): string
	return SurvivorMovement.state()
end

-- Whether the gun is up in this state. Crawling along takes both hands.
local function isReady(state: string): boolean
	return CAN_FIRE[state] == true or (state == "Crawl" and SurvivorMovement.isLyingStill())
end

-- The line the crosshair is on, from beside the body on. With a camera that isn't behind
-- the body (the test panel's), straight ahead.
local function sight(root: BasePart): (Vector3, Vector3)
	local camera = workspace.CurrentCamera
	if not camera or camera.CameraType ~= Enum.CameraType.Custom then
		return root.Position + UP, root.CFrame.LookVector
	end
	local view = CameraShake.steady(camera)
	local look = view.LookVector
	return view.Position + look * math.max((root.Position - view.Position):Dot(look), 0), look
end

-- Roughly what the crosshair is on, for where the barrel points: cheap enough for every
-- frame.
local function glance(char: Model, root: BasePart, gun: Config.Gun, dt: number): Vector3
	local start, look = sight(root)
	local wall = GunRay.caster(char)(start, look * gun.Range)
	local nearest = if wall then (wall.Position - start).Magnitude else gun.Range
	for _, target in targets do
		local away = target.root.Position - start
		local ahead = away:Dot(look)
		if ahead > 0 and ahead < nearest and (away - look * ahead).Magnitude < BODY then
			nearest = ahead
		end
	end
	nearness += (1 / math.max(nearest, LEAST_GOAL) - nearness) * (1 - math.exp(-GOAL_SPEED * dt))
	return start + look / math.max(nearness, 1 / gun.Range)
end

-- Where a shot at `goal` starts: at the muzzle, if it gets there from there. Else, with the
-- muzzle in a wall, past the goal or behind a corner, on the crosshair's own line beside
-- the body, or at the chest. The server lets a shot start wherever the way from the chest is
-- free. The second one: what's in the way of all of them, so nothing is hit at all.
local function startOf(
	cast: (Vector3, Vector3) -> RaycastResult?,
	chest: Vector3,
	muzzle: Vector3,
	line: Vector3,
	goal: Vector3,
	look: Vector3
): (Vector3, RaycastResult?)
	local function reaches(from: Vector3): boolean
		local way = goal - from
		local distance = way.Magnitude
		return distance < EDGE or not cast(from, way * (1 - EDGE / distance))
	end
	local covered = cast(chest, muzzle - chest)
	local way = goal - muzzle
	if not covered and way.Magnitude > 0.5 and way.Unit:Dot(look) > 0.3 and reaches(muzzle) then
		return muzzle, nil
	elseif not cast(chest, line - chest) then
		return line, nil
	elseif reaches(chest) then
		return chest, nil
	end
	return muzzle, covered
end

type Near = { model: Model, shape: GunRay.Shape }

-- Everyone this shot could hit, each read once.
local function bodiesNear(char: Model, start: Vector3, look: Vector3, gun: Config.Gun, spread: number): { Near }
	local list: { Near } = {}
	local more = 5 + math.tan(math.rad(math.min(spread, 45))) * gun.Range
	for _, target in GunRay.targets(char) do
		if GunRay.passes(target.root.Position, start, look, gun.Range, more) then
			table.insert(list, { model = target.model, shape = GunRay.read(target.model, target.root) })
		end
	end
	return list
end

local function spreadNow(gun: Config.Gun, state: string, aiming: boolean, humanoid: Humanoid): number
	local moving = humanoid.MoveDirection.Magnitude > 0.1 or humanoid.FloorMaterial == Enum.Material.Air
	return GunMath.spread(gun, state, aiming, moving, bloom)
end

local function shoot(char: Model, root: BasePart, humanoid: Humanoid, gun: Config.Gun, state: string, aiming: boolean)
	local chest = GunMath.chest(root.Position, state)
	local muzzle = View.muzzle(char) or chest + root.CFrame:VectorToWorldSpace(Vector3.new(1, 0, -2))
	local cast = GunRay.caster(char)
	local spread = spreadNow(gun, state, aiming, humanoid)
	local start, look = sight(root)
	local near = bodiesNear(char, start, look, gun, spread)

	-- What the crosshair is on.
	local seen = cast(start, look * gun.Range)
	local ahead = if seen then (seen.Position - start).Magnitude else gun.Range
	for _, body in near do
		local hit = GunRay.hits(body.shape, start, look, ahead)
		if hit then
			ahead = hit.distance
		end
	end
	local goal = start + look * ahead
	local origin, covered = startOf(cast, chest, muzzle, start, goal, look)
	if covered then
		table.clear(near)
	end
	local offset = goal - origin
	local direction = if offset.Magnitude > EDGE then offset.Unit else look

	shotId = math.max(shotId, (player:GetAttribute("GunShotId") :: number?) or 0) + 1
	if not Gun.keepsAmmo then
		table.insert(waiting, { id = shotId, at = os.clock() })
		LocalState.shotsWaiting = #waiting
	end

	local ends, onBody, hits = {}, {}, {}
	local struck: { [Model]: boolean } = {} -- true = in the head
	for i, way in GunMath.pellets(gun, direction, spread, shotId) do
		local wall = if covered then covered else cast(origin, way * gun.Range)
		local nearest = if covered then 0 elseif wall then (wall.Position - origin).Magnitude else gun.Range
		local victim: Model? = nil
		local head = false
		for _, body in near do
			local hit = GunRay.hits(body.shape, origin, way, nearest)
			if hit then
				nearest, victim, head = hit.distance, body.model, hit.head
			end
		end
		ends[i] = if covered then covered.Position else origin + way * nearest
		onBody[i] = victim ~= nil
		if victim then
			table.insert(hits, { victim, i, head } :: { any })
			struck[victim] = struck[victim] or head
		end
	end
	tell("Fire", shotId, origin, direction, spread, hits)
	Crosshair.shot(spread)

	View.shot(char)
	Effects.ends(muzzle, ends, onBody, gun)
	for victim, head in struck do
		Effects.flinch(victim, direction, head)
	end
	bloom = math.min(bloom + gun.Spread.PerShot, gun.Spread.Max)
	if Quality.On.Camera then
		local recoil, low = gun.Recoil, Config.LowRecoil[state] or 1
		local up = recoil.Up * low * (if aiming then Config.AimRecoil else 1)
		CameraLock.kick(up, recoil.Recover, recoil.Climb, GunMath.interval(gun))
		CameraShake.punch(recoil.Punch * low, recoil.Slower)
	end
end

local function stopReload()
	if reload then
		reload = nil
		tell("StopReload")
	end
end

local function startReload(state: string)
	local gun, _, mag, spare = current()
	if gun and not reload and mag < gun.Mag and spare > 0 and (isReady(state) or state == "Sprint") then
		reload = {
			at = workspace:GetServerTimeNow(),
			answered = false,
			sliding = state == "Slide",
			seconds = GunMath.reloadSeconds(gun, math.min(gun.Mag - mag, spare)) / GunTuning.slow,
		}
		tell("Reload")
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
	-- It goes on through a sprint, but any move that needs the hands ends it.
	mine.sliding = mine.sliding and state == "Slide"
	if not (isReady(state) or state == "Sprint") or (state == "Slide" and not mine.sliding) then
		stopReload()
	end
end

local function tellAim(pitch: number, yaw: number)
	local now = os.clock()
	local change = math.max(math.abs(pitch - toldPitch), math.abs(yaw - toldYaw))
	local net = Quality.Network
	-- The last bit, once they hold still, a little later.
	if now - toldAt >= net.AimSeconds and (change >= net.AimChange or (change >= 1 and now - toldAt >= 0.5)) then
		toldAt, toldPitch, toldYaw = now, pitch, yaw
		Gun.sent += 1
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
			aimHeld, aimPresses = not aimHeld, SprintInput.presses()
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
	reload, sentAim, lowered, bloom, upUntil = nil, false, true, 0, 0
	SprintInput.hold(false)
	LocalState.gunSlow = 1
	holding, shownSlot = false, 0
	if shownBody then
		View.hold(shownBody, nil)
		shownBody = nil
	end
	table.clear(targets)
	targetsAt = -math.huge
	CameraLock.setGun(false, false)
	PlayerCamera.setGun(false, false)
	Crosshair.update(nil, 0, true, nil, false, 0)
	showTouch(false)
end

-- How far a reload is, in seconds, or the panel's endless one.
local function reloadNow(gun: Config.Gun): (number?, any)
	local held = Gun.held
	if held then
		local seconds = GunMath.reloadSeconds(gun, LAB_SHELLS)
		return if held.reload then held.reload * seconds else nil, "held"
	elseif reload then
		return math.max(workspace:GetServerTimeNow() - reload.at, 0) * GunTuning.slow, reload.at
	elseif Gun.force.reload then
		local seconds = GunMath.reloadSeconds(gun, LAB_SHELLS)
		local time = os.clock() * GunTuning.slow
		local turn = seconds + 0.6 -- a moment in between
		if time % turn < seconds then
			return time % turn, math.floor(time / turn)
		end
	end
	return nil, nil
end

-- What the gun leaves of the walk speed. The server slows them by the same (Round/Guns).
local function slowOf(gun: Config.Gun, aiming: boolean): number
	local slow = gun.HoldWalk * (if aiming then gun.AimWalk else 1)
	if reload and workspace:GetServerTimeNow() - reload.at < reload.seconds then
		slow *= gun.ReloadWalk
	end
	return slow
end

-- Every frame while a gun is out, after the camera.
function Gun.update(dt: number)
	forgetAnswered()
	local char, humanoid, root = LocalState.character()
	local gun, slot, mag, spare = current()
	local force = Gun.force
	if not (char and humanoid and root and gun) or not MoveRules.isSurvivorBody(char) or player:GetAttribute("InHeli") then
		if holding or touchShown then
			putAway()
		end
		if LocalState.heldWeapon == nil then
			Loop.remove("Render", "Gun")
		end
		return
	end
	local now = os.clock()
	if shownBody ~= char or shownSlot ~= slot or View.gunOf(char) ~= gun then
		if not View.hold(char, gun, readMine, { own = true, speed = slowness }) then
			return -- the body is still arriving
		end
		shownBody, shownSlot, holding = char, slot, true
		readyAt, upUntil = now + Config.EquipSeconds, 0
		bloom, reload, sentAim = 0, nil, false
	end
	if now - targetsAt > TARGET_SECONDS then
		targetsAt = now
		targets = GunRay.targets(char)
	end
	-- A menu or the chat: nothing stays pressed.
	local listening = CameraLock.isLocked() and not LocalState.menuOpen
	if not listening then
		trigger, clickUntil = false, 0
		aimHeld = false
	end
	local held = Gun.held
	if aimHeld and SprintInput.presses() ~= aimPresses and SurvivorMovement.canSprint() then
		aimHeld = false -- the sprint key came after it
	end
	local wantsAim = aimHeld or force.aim
	local auto = trigger and gun.Mode == "Auto" or force.fire
	local wantsShot = auto or now <= clickUntil
	local loading = reload ~= nil and gun.Reload ~= "Shell"
	-- Aiming and firing keep a sprint back, for exactly as long as they last. A click while
	-- the gun is still up from the last shot doesn't need to.
	local keepsBack = wantsAim or (wantsShot and mag > 0 and not loading and (auto or lowered or now >= upUntil))
	SprintInput.hold(keepsBack and not held and not force.sprint)
	local state = if force.sprint then "Sprint" else stateNow()
	if held then
		wantsShot, wantsAim = false, held.aiming == true
		state = if held.still then "Walk" else state
	elseif force.sprint then
		wantsShot = false
	end
	followReload(char, state)

	local wasLowered = lowered
	lowered = not isReady(state) and not (state == "Sprint" and now < upUntil)
	if wasLowered and not lowered then
		raisedAt = now
	end
	-- Aiming.
	if wantsAim ~= sentAim then
		sentAim = wantsAim
		tell("Aim", wantsAim)
	end
	-- (A reload is seen from behind, whatever they hold.)
	local aiming = wantsAim and reload == nil and (STEADY[state] == true or (state == "Crawl" and not lowered))
	CameraLock.setGun(true, aiming)
	PlayerCamera.setGun(true, aiming)
	bloom = math.max(bloom - gun.Spread.Recover * dt, 0)

	-- Shooting. A click waits for the gun to come up.
	local up = not lowered and now - raisedAt >= Config.RaiseSeconds
	if clickUntil > 0 and now <= clickUntil and not up and not lowered then
		clickUntil = now + Config.ClickBuffer
	end
	loading = reload ~= nil and gun.Reload ~= "Shell"
	-- (On empty there's nothing to raise it for.)
	if wantsShot and (up or (mag <= 0 and state == "Sprint")) and not loading then
		if mag <= 0 then
			if spare > 0 then
				startReload(state)
			elseif not dryClick then
				dryClick = true
				View.click(char)
			end
			clickUntil = 0
		elseif now >= readyAt - dt / 2 then -- (in the frame that's closest to it)
			if reload then
				reload = nil -- between two shells; the server stops it by itself
			end
			clickUntil = 0
			local rate = char:GetAttribute("Buff_FireRate") :: number?
			-- Counted from when it should have been, so holding the trigger is even.
			local from = if now - readyAt > dt * 1.5 then now else readyAt
			readyAt = from + GunMath.interval(gun, rate) / GunTuning.slow
			upUntil = readyAt + Config.StayUp
			-- The server allows no shot in a sprint: it ends for this one, and goes on right after.
			SprintInput.hold(true)
			state = stateNow()
			shoot(char, root, humanoid, gun, state, aiming)
			SprintInput.hold(wantsAim or auto)
		end
	end

	LocalState.gunSlow = slowOf(gun, aiming)

	-- How the body holds it.
	local elapsed, key = reloadNow(gun)
	mine.goal, mine.aiming, mine.state = glance(char, root, gun, dt), aiming, state
	mine.still = not lowered
	mine.reload, mine.reloadKey = elapsed, key
	mine.shot = if held then held.shot else nil
	mine.frozen = held ~= nil and held.still
	tellAim(View.aimOf(char)) -- the last frame's

	local progress: number? = nil
	if elapsed then
		progress = if held
			then held.reload
			elseif gun.Reload == "Shell" then math.max(elapsed - Config.ShellStart, 0) / (gun.ShellSeconds or 1) % 1
			else elapsed / gun.ReloadSeconds
	end
	local camera = workspace.CurrentCamera
	local inView = CameraLock.isFacingCamera()
		and not LocalState.menuOpen
		and camera ~= nil
		and camera.CameraType == Enum.CameraType.Custom
	local blocked = not up or loading
	Crosshair.update(if inView then gun else nil, spreadNow(gun, state, aiming, humanoid), blocked, progress, aiming, dt)
	Crosshair.stay(if camera then CameraShake.steady(camera).LookVector else nil)
	showTouch(UserInputService.PreferredInput == Enum.PreferredInput.Touch)
end

local function onInput(input: InputObject, gameProcessed: boolean)
	if gameProcessed or not holding or not CameraLock.isLocked() then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or table.find(Config.Keys.Fire, input.KeyCode) then
		trigger, dryClick = true, false
		clickUntil = os.clock() + Config.ClickBuffer
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 or table.find(Config.Keys.Aim, input.KeyCode) then
		aimHeld, aimPresses = true, SprintInput.presses()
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

local function showShot(char: Model, gun: Config.Gun, from: Vector3, shot: GunPacket.Shot)
	if char.Parent and Quality.On.Others then
		View.shot(char)
		Effects.ends(View.muzzle(char) or from + UP, shot.ends, shot.onBody, gun)
	end
end

-- Someone else's shots: of a fast gun a few at once, shown as far apart as they were.
local function onShown(char: any, data: any)
	if not (typeof(char) == "Instance" and char:IsA("Model") and typeof(data) == "buffer") then
		return -- not streamed in here
	end
	local index, from, shots = GunPacket.readShots(data)
	local gun = Config.Guns[index]
	if not gun or not Quality.On.Others or Effects.detail(from) == 0 then
		return
	end
	for _, shot in shots do
		if shot.after < 0.01 then
			showShot(char, gun, from, shot)
		else
			task.delay(shot.after, showShot, char, gun, from, shot)
		end
	end
end

-- Our ammo, as the server has it. Kept as attributes of our player, only on this screen,
-- for the hotbar.
local function onAnswer(kind: any, id: any, slot: any, mag: any, spare: any)
	if kind == "Ammo" and type(slot) == "number" then
		player:SetAttribute("GunShotId", id)
		player:SetAttribute("GunMag" .. slot, mag)
		player:SetAttribute("GunSpare" .. slot, spare)
	end
end

function Gun.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	request = remotes:WaitForChild("GunRequest") :: RemoteEvent
	aimRemote = remotes:WaitForChild("GunAim") :: UnreliableRemoteEvent
	local shown = remotes:WaitForChild("GunShot") :: UnreliableRemoteEvent
	shown.OnClientEvent:Connect(onShown)
	request.OnClientEvent:Connect(onAnswer)

	Crosshair.init()
	View.init()
	HitFeedback.onMarker = Crosshair.hit
	LocalState.onWeapon = function()
		if LocalState.heldWeapon then
			Loop.add("Render", "Gun", Gun.update)
		end -- without one it puts itself away, and ends
	end
	local ids = {}
	for _, gun in Config.Guns do
		for _, id in gun.Sounds :: any do
			table.insert(ids, id)
		end
	end
	SoundPool.load(ids)

	UserInputService.InputBegan:Connect(onInput)
	UserInputService.InputEnded:Connect(onRelease)
	UserInputService.WindowFocusReleased:Connect(function()
		trigger, aimHeld, clickUntil = false, false, 0
	end)
end

return Gun
