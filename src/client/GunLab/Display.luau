--!strict
-- The gun display: all guns alone on stands, and one R6 dummy per gun holding it. Only on
-- the tester's screen. The dummies are held by client/Gun/View, exactly like a player:
-- this only says what they're doing (stance, reload, shots) and plays the Survivor's own
-- movement clips under it. Slider changes show at once, since they change the same gun.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GunConfig = require(Shared:WaitForChild("GunConfig"))
local GunMath = require(Shared:WaitForChild("GunMath"))
local GunModel = require(Shared:WaitForChild("GunModel"))
local GunTuning = require(Shared:WaitForChild("GunTuning"))
local LabConfig = require(Shared:WaitForChild("GunLabConfig"))
local UiConfig = require(Shared:WaitForChild("UiConfig"))
local Loop = require(script.Parent.Parent.Gun.Loop)
local View = require(script.Parent.Parent.Gun.View)
local Anims = require(script.Parent.Parent.SurvivorMovement.Anims)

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
	againAt: number?, -- when a repeated move starts again
}
type Stand = { gun: GunConfig.Gun, root: BasePart, place: CFrame }
export type Item = { name: string, kind: string, at: () -> CFrame?, hands: () -> CFrame? }

local Display = {
	stance = "Hold", -- "Hold", "Aim", "Walk", "Sprint" or "Crouch"
	firing = false,
	looped = false, -- the last single move over and over
	paused = false,
	turning = false,
	hidden = { Flash = false, Casings = false, Sounds = false } :: { [string]: boolean },
	only = nil :: number?, -- one gun at a time
	heldReload = nil :: number?, -- 0 to 1: all of them stay at this share of a reload
}

local CLIPS = { "Idle", "Walk", "Sprint", "CrouchIdle" }
local LOOPS = { Hold = "Idle", Aim = "Idle", Walk = "Walk", Sprint = "Sprint", Crouch = "CrouchIdle" }
local STATES = { Hold = "Walk", Aim = "Walk", Walk = "Walk", Sprint = "Sprint", Crouch = "Crouch" }
local FRAME = 1 / 60

local folder: Folder? = nil
local floor = CFrame.identity
local dummies: { Dummy } = {}
local stands: { Stand } = {}
local building = 0 -- a newer build ends an older one that's still waiting
local clock = 0
local rate = 1 -- of this frame, for everything
local stepOnce = false
local lastMove: string? = nil
local clipRate = -1
local turned = 0

local function part(size: Vector3, place: CFrame, color: Color3): Part
	local new = Instance.new("Part")
	new.Anchored = true
	new.CanTouch = false
	new.CastShadow = false
	new.Material = Enum.Material.SmoothPlastic
	new.TopSurface = Enum.SurfaceType.Smooth
	new.Color = color
	new.Size = size
	new.CFrame = place
	new.Parent = folder
	return new
end

local function label(at: BasePart, height: number, text: string)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(130, 24)
	gui.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
	gui.MaxDistance = 90
	gui.LightInfluence = 0
	gui.Adornee = at
	local words = Instance.new("TextLabel")
	words.BackgroundTransparency = 1
	words.Size = UDim2.fromScale(1, 1)
	words.Font = UiConfig.Fonts.Body
	words.TextSize = 19
	words.TextColor3 = UiConfig.Colors.Text
	words.TextStrokeColor3 = Color3.new(0, 0, 0)
	words.TextStrokeTransparency = 0
	words.Text = text
	words.Parent = gui
	gui.Parent = at
end

-- A plain R6 body; our own copied if Roblox won't make one.
local function makeBody(): Model?
	local ok, made = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R6)
	end)
	local body: Model? = if ok then made else nil
	local own = Players.LocalPlayer.Character
	if not body and own and own:FindFirstChild("Torso") then
		local could = own.Archivable
		own.Archivable = true
		body = own:Clone()
		own.Archivable = could
		local held = body and body:FindFirstChild("HeldGun")
		if held then
			held:Destroy()
		end
	end
	if not body then
		return nil
	end
	for name in body:GetAttributes() do
		body:SetAttribute(name, nil)
	end
	for _, object in body:GetDescendants() do
		if object:IsA("LuaSourceContainer") then
			object:Destroy()
		elseif object:IsA("BasePart") then
			object.CanCollide = false
			object.CanTouch = false
			object.CastShadow = false
			if ok then
				object.Color = D.Body
			end
		end
	end
	return body
end

local function reloadSeconds(gun: GunConfig.Gun): number
	return GunMath.reloadSeconds(gun, math.min(gun.Mag, 3))
end

local function readFor(dummy: Dummy): (aim: View.Aim) -> ()
	return function(aim)
		aim.pitch, aim.yaw = 0, 0
		aim.aiming = Display.stance == "Aim"
		aim.state = (STATES :: any)[Display.stance]
		aim.still = true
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
	local body = makeBody()
	local humanoid = body and body:FindFirstChildOfClass("Humanoid")
	local root = body and body:FindFirstChild("HumanoidRootPart")
	if not (body and humanoid and root and root:IsA("BasePart")) or build ~= building then
		if body then
			body:Destroy()
		end
		return
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.EvaluateStateMachine = false -- stands where it's put
	body.Name = "Dummy" .. gun.Id
	root.Anchored = true
	body:PivotTo(place * CFrame.new(0, 3, 0) * root.CFrame:ToObjectSpace(body:GetPivot()))
	body.Parent = folder
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	local dummy: Dummy = {
		gun = gun,
		body = body,
		root = root,
		anims = Anims.new(animator :: Animator, CLIPS),
		place = place,
		reloadAt = nil,
		reloads = 0,
		shotAt = 0,
		againAt = nil,
	}
	dummy.anims:setLoop((LOOPS :: any)[Display.stance])
	label(root, 4, gun.Name)
	table.insert(dummies, dummy)
	clipRate = -1
	give(dummy)
end

local function addStand(gun: GunConfig.Gun, place: CFrame)
	part(Vector3.new(0.35, D.GunHeight - 0.5, 0.35), place * CFrame.new(0, (D.GunHeight - 0.5) / 2, 0), D.Stand)
	part(Vector3.new(1.6, 0.2, 1.6), place * CFrame.new(0, 0.1, 0), D.Stand)
	local model = GunModel.make(gun)
	local root = model.PrimaryPart
	if not root then
		return
	end
	root.Anchored = true
	-- Side on: the barrel to the right as you see it.
	local at = place * CFrame.new(0, D.GunHeight, 0) * CFrame.Angles(0, math.rad(-90), 0)
	model:PivotTo(at * root.CFrame:ToObjectSpace(model:GetPivot()))
	model.Parent = folder
	label(root, 1.6, gun.Name)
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

-- The top of the ground under all of it, so nothing sticks out of the floor.
local function height(size: Vector2): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { Players.LocalPlayer.Character :: Instance, folder :: Instance }
	params.RespectCanCollide = true
	local top = floor.Position.Y
	for x = -1, 1 do
		for z = -1, 1 do
			local at = (floor * CFrame.new(x * size.X / 2, 12, z * size.Y / 2)).Position
			local hit = workspace:Raycast(at, Vector3.new(0, -30, 0), params)
			if hit then
				top = math.max(top, hit.Position.Y)
			end
		end
	end
	return top
end

local function build()
	clear()
	local build = building
	local list: { GunConfig.Gun } = {}
	for i, gun in GunConfig.Guns do
		if not Display.only or Display.only == i then
			table.insert(list, gun)
		end
	end
	local wide = math.max(#list * D.Spacing + 4, 16)
	local deep = D.RowGap + 10
	local top = height(Vector2.new(wide, deep))
	local base = floor.Rotation + Vector3.new(floor.X, top + 0.5, floor.Z)
	local ground = part(Vector3.new(wide, 0.5, deep), base * CFrame.new(0, -0.25, 0), D.Floor)
	ground.Name = "Floor"
	for i = 1, math.max(math.ceil(wide / 20), 1) do
		local lamp = part(Vector3.one * 0.2, base * CFrame.new((i - 0.5) * 20 - math.ceil(wide / 20) * 10, 13, 7), D.Floor)
		lamp.Transparency = 1
		lamp.CanCollide = false
		lamp.CanQuery = false
		local light = Instance.new("PointLight")
		light.Range = D.LightRange
		light.Brightness = D.LightBrightness
		light.Parent = lamp
	end
	for i, gun in list do
		local x = (i - (#list + 1) / 2) * D.Spacing
		addStand(gun, base * CFrame.new(x, 0, D.RowGap / 2))
		-- They face you.
		task.spawn(addDummy, gun, base * CFrame.new(x, 0, -D.RowGap / 2) * CFrame.Angles(0, math.pi, 0), build)
	end
end

-- How long a single move takes, before a repeated one starts again.
local function secondsOf(move: string, gun: GunConfig.Gun): number
	if move == "Reload" then
		return reloadSeconds(gun)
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
	elseif move == "Pump" then
		View.action(dummy.body)
	elseif move == "Equip" then
		dummy.reloadAt = nil
		View.drop(dummy.body)
		give(dummy)
	end
	dummy.againAt = if Display.looped then clock + secondsOf(move, dummy.gun) + D.LoopPause else nil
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
					track.TimePosition += FRAME * GunTuning.slow
				end
			end
		end
	end
	clock += dt * rate
	local clips = if Display.paused then 0 else GunTuning.slow
	for _, dummy in dummies do
		dummy.anims:update()
		if clips ~= clipRate then
			for _, name in CLIPS do
				local track = dummy.anims.tracks[name]
				if track then
					track:AdjustSpeed(clips)
				end
			end
		end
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
	clipRate = clips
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

-- Builds it in front of the player.
function Display.show()
	Display.remove()
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local new = Instance.new("Folder")
	new.Name = "GunLabDisplay"
	new.Parent = workspace
	folder = new
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.01 then look.Unit else -Vector3.zAxis
	floor = CFrame.lookAlong(root.Position - Vector3.new(0, 3, 0), look) * CFrame.new(0, 0, -D.Forward)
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
	clipRate = -1
	for _, dummy in dummies do
		dummy.anims:setLoop((LOOPS :: any)[stance])
	end
end

-- "Fire", "Reload", "Pump" or "Equip", on all of them.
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
				local held = dummy.body:FindFirstChild("HeldGun")
				local grip = held and held:IsA("Model") and held.PrimaryPart
				if grip and root.Parent then
					return root.CFrame.Rotation + (grip.CFrame * CFrame.new(0, 0, -0.5)).Position
				end
				return nil
			end,
		})
	end
	return list
end

return Display
