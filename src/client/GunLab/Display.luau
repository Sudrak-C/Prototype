--!strict
-- The gun display: all guns alone on stands, and one R6 dummy per gun holding it. Only on
-- the tester's screen. The dummies are held by client/Gun/View, exactly like a player:
-- this only says what they're doing (stance, reload, shots) and plays the Survivor's own
-- movement clips under it. Slider changes show at once, since they change the same gun.
-- setOnly shows one gun alone, and one() is what a camera close to it looks at.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GunConfig = require(Shared:WaitForChild("GunConfig"))
local GunMath = require(Shared:WaitForChild("GunMath"))
local GunModel = require(Shared:WaitForChild("GunModel"))
local GunTuning = require(Shared:WaitForChild("GunTuning"))
local LabConfig = require(Shared:WaitForChild("GunLabConfig"))
local Playback = require(Shared:WaitForChild("SurvivorMovementConfig")).Playback
local Loop = require(script.Parent.Parent.Gun.Loop)
local View = require(script.Parent.Parent.Gun.View)
local Anims = require(script.Parent.Parent.SurvivorMovement.Anims)
local Props = require(script.Parent.Props)

local D = LabConfig.Display

type Dummy = {
	gun: GunConfig.Gun,
	body: Model,
	root: BasePart,
	anims: Anims.Anims,
	place: CFrame,
	reloadAt: number?,
	reloads: number,
	shotAt: number, -- the next one, while it keeps firing
	leapAt: number?, -- a sprint jump: when it began...
	landedAt: number?, -- ...and when it was over
	againAt: number?, -- when a repeated move starts again
}
type Stand = { gun: GunConfig.Gun, root: BasePart, place: CFrame }
export type Item = { name: string, kind: string, at: () -> CFrame?, hands: () -> CFrame? }

local Display = {
	stance = "Hold", -- one of LOOPS
	firing = false,
	looped = false, -- the last single move over and over
	paused = false,
	turning = false,
	hidden = { Flash = false, Casings = false, Sounds = false } :: { [string]: boolean },
	only = nil :: number?, -- one gun at a time
	heldReload = nil :: number?, -- 0 to 1: all of them stay at this share of a reload
}

-- Their clips...
local LOOPS = {
	Hold = "Idle",
	Aim = "Idle",
	Walk = "Walk",
	Sprint = "Sprint",
	Crouch = "CrouchIdle",
	CrawlIdle = "CrawlIdle",
	Crawl = "Crawl",
}
local LANDINGS = { "LandSoft", "LandShort", "LandLong" } -- ...these play once...
local CLIPS = { "Idle", "Walk", "Sprint", "CrouchIdle", "CrawlIdle", "Crawl", "LandSoft", "LandShort", "LandLong", "Jump", "Fall" }
-- ...and the MoveState their gun sees.
local STATES = { Sprint = "Sprint", Crouch = "Crouch", CrawlIdle = "Crawl", Crawl = "Crawl" }
local FADE = 0.25
local FALL_SECONDS = 0.5 -- of a sprint jump, after its jump clip
local LAND_SECONDS = 0.1 -- until the sprint goes on, as in the game
local FRAME = 1 / 60

local folder: Folder? = nil
local floor = CFrame.identity
local dummies: { Dummy } = {}
local stands: { Stand } = {}
local oneAt = CFrame.identity -- the chest of the only dummy, as last seen
local building = 0 -- a newer build ends an older one that's still waiting
local clock = 0
local rate = 1 -- of this frame, for everything
local stepOnce = false
local lastMove: string? = nil
local turned = 0

local function reloadSeconds(gun: GunConfig.Gun): number
	return GunMath.reloadSeconds(gun, math.min(gun.Mag, 3))
end

local function readFor(dummy: Dummy): (aim: View.Aim) -> ()
	return function(aim)
		aim.pitch, aim.yaw, aim.goal = 0, 0, nil
		aim.aiming = Display.stance == "Aim"
		aim.state = (STATES :: any)[Display.stance] or "Walk"
		aim.still = Display.stance ~= "Crawl"
		aim.leap = dummy.leapAt ~= nil
		aim.reload = if Display.heldReload
			then Display.heldReload * reloadSeconds(dummy.gun)
			elseif dummy.reloadAt then clock - dummy.reloadAt
			else nil
		aim.reloadKey = if Display.heldReload then "held" else dummy.reloads
	end
end

local function speed(): number
	return rate
end

local function give(dummy: Dummy)
	View.hold(dummy.body, dummy.gun, readFor(dummy), { speed = speed, hidden = Display.hidden })
end

local function addDummy(gun: GunConfig.Gun, place: CFrame, build: number)
	local made = Props.body(place)
	local into = folder
	if not made or not into or build ~= building then
		if made then
			made.model:Destroy()
		end
		return
	end
	local body, root = made.model, made.root
	body.Name = "Dummy" .. gun.Id
	body.Parent = into
	local dummy: Dummy = {
		gun = gun,
		body = body,
		root = root,
		anims = Anims.new(made.animator, CLIPS),
		place = place,
		reloadAt = nil,
		reloads = 0,
		shotAt = 0,
		leapAt = nil,
		landedAt = nil,
		againAt = nil,
	}
	dummy.anims:setLoop((LOOPS :: any)[Display.stance], 0)
	Props.label(root, 4, gun.Name)
	table.insert(dummies, dummy)
	give(dummy)
end

local function addStand(into: Folder, gun: GunConfig.Gun, place: CFrame)
	Props.part(into, Vector3.new(0.35, D.GunHeight - 0.5, 0.35), place * CFrame.new(0, (D.GunHeight - 0.5) / 2, 0), D.Stand)
	Props.part(into, Vector3.new(1.6, 0.2, 1.6), place * CFrame.new(0, 0.1, 0), D.Stand)
	local model = GunModel.make(gun)
	local root = model.PrimaryPart
	if not root then
		return
	end
	root.Anchored = true
	-- Side on: the barrel to the right as you see it.
	local at = place * CFrame.new(0, D.GunHeight, 0) * CFrame.Angles(0, math.rad(-90), 0)
	model:PivotTo(at * root.CFrame:ToObjectSpace(model:GetPivot()))
	model.Parent = into
	Props.label(root, 1.6, gun.Name)
	table.insert(stands, { gun = gun, root = root, place = at })
end

local function clear()
	building += 1
	for _, dummy in dummies do
		dummy.anims:destroy()
		View.drop(dummy.body)
	end
	table.clear(dummies)
	table.clear(stands)
	if folder then
		folder:ClearAllChildren()
	end
end

local function build()
	clear()
	local into = folder
	if not into then
		return
	end
	local build = building
	local list: { GunConfig.Gun } = {}
	for i, gun in GunConfig.Guns do
		if not Display.only or Display.only == i then
			table.insert(list, gun)
		end
	end
	local wide = math.max(#list * D.Spacing + 4, 16)
	local size = Vector2.new(wide, D.RowGap + 10)
	local top = Props.height(floor, size, into)
	local base = floor.Rotation + Vector3.new(floor.X, top + 0.5, floor.Z)
	Props.stage(into, size, base, -D.RowGap / 2)
	for i, gun in list do
		local x = (i - (#list + 1) / 2) * D.Spacing
		addStand(into, gun, base * CFrame.new(x, 0, D.RowGap / 2))
		-- They face you.
		local place = base * CFrame.new(x, 0, -D.RowGap / 2) * CFrame.Angles(0, math.pi, 0)
		oneAt = place * CFrame.new(0, 3, 0)
		task.spawn(addDummy, gun, place, build)
	end
end

local function jumpSeconds(dummy: Dummy): number
	local track = dummy.anims.tracks.Jump
	return if track and track.Length > 0 then track.Length else 0.6
end

-- How long a single move takes, before a repeated one starts again.
local function secondsOf(move: string, dummy: Dummy): number
	local clip = dummy.anims.tracks[move]
	if clip then
		return clip.Length
	elseif move == "Reload" then
		return reloadSeconds(dummy.gun)
	elseif move == "Leap" then
		return jumpSeconds(dummy) + FALL_SECONDS + LAND_SECONDS
	elseif move == "Equip" then
		return GunConfig.EquipSeconds
	end
	return GunConfig.PumpSeconds
end

local function start(dummy: Dummy, move: string)
	if move == "Reload" then
		dummy.reloadAt = clock
		dummy.reloads += 1
	elseif move == "Fire" then
		View.shot(dummy.body)
	elseif move == "Leap" then
		dummy.leapAt, dummy.landedAt = clock, nil
		dummy.anims:stop("LandSoft", 0.1)
		dummy.anims:setLoop("Jump", Playback.FadeTo.Jump)
	elseif move == "Pump" then
		View.action(dummy.body)
	elseif move == "Equip" then
		dummy.reloadAt = nil
		View.drop(dummy.body)
		give(dummy)
	elseif table.find(LANDINGS, move) then
		dummy.anims:play(move, 0.1, rate)
	end
	dummy.againAt = if Display.looped then clock + secondsOf(move, dummy) + D.LoopPause else nil
end

-- The clips of a sprint jump, one after the other like client/SurvivorMovement/Locomotion.
local function followLeap(dummy: Dummy)
	local at = dummy.leapAt
	if not at then
		if dummy.landedAt and clock - dummy.landedAt > LAND_SECONDS then
			dummy.landedAt = nil
			dummy.anims:stop("LandSoft", FADE)
		end
		return
	end
	local fallAt = jumpSeconds(dummy)
	local age = clock - at
	if age >= fallAt + FALL_SECONDS then
		dummy.leapAt, dummy.landedAt = nil, clock
		dummy.anims:play("LandSoft", LAND_SECONDS, rate)
		dummy.anims:setLoop((LOOPS :: any)[Display.stance], Playback.FadeElse)
	elseif age >= fallAt then
		dummy.anims:setLoop("Fall", Playback.FadeTo.Fall)
	end
end

-- Every frame while it's shown.
local function update(dt: number)
	rate = if Display.paused then 0 else GunTuning.slow
	if stepOnce then
		stepOnce = false
		rate = FRAME * GunTuning.slow / math.max(dt, 1e-4)
		for _, dummy in dummies do
			for _, name in CLIPS do
				local track = dummy.anims.tracks[name]
				if track and track.IsPlaying then
					track.TimePosition += FRAME * GunTuning.slow * Props.rateOf(name)
				end
			end
		end
	end
	clock += dt * rate
	local clips = if Display.paused then 0 else GunTuning.slow
	for _, dummy in dummies do
		dummy.anims:update()
		for _, name in CLIPS do
			local track = dummy.anims.tracks[name]
			if track and track.WeightTarget > 0 then -- (one that's going stands still)
				dummy.anims:setSpeed(name, clips * Props.rateOf(name))
			end
		end
		followLeap(dummy)
		local gun = dummy.gun
		if dummy.reloadAt and clock - dummy.reloadAt >= reloadSeconds(gun) then
			dummy.reloadAt = nil
		end
		if Display.firing and not Display.paused and clock >= dummy.shotAt then
			dummy.shotAt = math.max(dummy.shotAt, clock - dt * rate) + GunMath.interval(gun)
			View.shot(dummy.body)
		end
		if dummy.againAt and clock >= dummy.againAt and lastMove then
			start(dummy, lastMove)
		end
	end
	if Display.turning then
		turned += D.TurnSpeed * dt
		for _, stand in stands do
			stand.root.CFrame = stand.place * CFrame.Angles(0, math.rad(turned), 0)
		end
	end
end

function Display.isShown(): boolean
	return folder ~= nil
end

-- Builds it in front of the player; `only` = with this one gun.
function Display.show(only: number?)
	Display.remove()
	local place = Props.before(D.Forward)
	if not place then
		return
	end
	local new = Instance.new("Folder")
	new.Name = "GunLabDisplay"
	new.Parent = workspace
	folder = new
	floor = place
	Display.only = only
	build()
	Loop.add("Render", "GunLabDisplay", update)
end

function Display.remove()
	Loop.remove("Render", "GunLabDisplay")
	clear()
	if folder then
		folder:Destroy()
		folder = nil
	end
	lastMove = nil
	Display.firing, Display.looped, Display.paused, Display.turning, Display.only = false, false, false, false, nil
	Display.stance = "Hold"
	Display.heldReload = nil
end

function Display.setOnly(index: number?)
	Display.only = index
	if folder then
		build()
	end
end

function Display.setStance(stance: string)
	Display.stance = stance
	for _, dummy in dummies do
		dummy.leapAt = nil
		dummy.anims:setLoop((LOOPS :: any)[stance], FADE)
	end
end

-- "Fire", "Reload", "Leap" (a sprint jump), "Pump", "Equip" or one of LANDINGS, on all of them.
function Display.play(move: string)
	lastMove = move
	for _, dummy in dummies do
		start(dummy, move)
	end
end

function Display.setLooped(on: boolean)
	Display.looped = on
	for _, dummy in dummies do
		dummy.againAt = if on and lastMove then clock else nil
	end
end

function Display.setTurning(on: boolean)
	Display.turning = on
	if not on then
		turned = 0
		for _, stand in stands do
			stand.root.CFrame = stand.place
		end
	end
end

-- One frame further while it's paused.
function Display.step()
	stepOnce = true
end

-- Where a dummy's right hand is, a little further on along the gun.
local function handsOf(dummy: Dummy): CFrame?
	local held = dummy.body:FindFirstChild("HeldGun")
	local grip = held and held:IsA("Model") and held.PrimaryPart
	if grip and dummy.root.Parent then
		return dummy.root.CFrame.Rotation + (grip.CFrame * CFrame.new(0, 0, -0.5)).Position
	end
	return nil
end

-- The one gun of setOnly, on its dummy. It stays the same thing to look at when another gun
-- is picked, also while the new dummy is still being made.
local function oneChest(): CFrame?
	if not (folder and Display.only) then
		return nil
	end
	local dummy = dummies[1]
	local torso = dummy and dummy.body:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		oneAt = dummy.root.CFrame.Rotation + torso.Position
	end
	return oneAt * CFrame.new(D.CloseUp.Look)
end

local function oneHands(): CFrame?
	local dummy = dummies[1]
	return dummy and handsOf(dummy) or oneChest()
end

function Display.one(): Item?
	local gun = Display.only and GunConfig.Guns[Display.only]
	return if folder and gun then { name = gun.Name, kind = "one", at = oneChest, hands = oneHands } else nil
end

-- Everything that can be looked at closely.
function Display.items(): { Item }
	local list: { Item } = {}
	for _, stand in stands do
		local function at(): CFrame?
			return if stand.root.Parent then stand.place else nil
		end
		table.insert(list, { name = stand.gun.Name, kind = "gun", at = at, hands = at })
	end
	for _, dummy in dummies do
		local root = dummy.root
		table.insert(list, {
			name = dummy.gun.Name,
			kind = "dummy",
			at = function()
				return if root.Parent then root.CFrame * CFrame.new(0, 0.4, 0) else nil
			end,
			hands = function()
				return handsOf(dummy)
			end,
		})
	end
	return list
end

return Display
